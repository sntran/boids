# Hill Fort, a fork. Squads of tanks come in waves through a maze of
# hexagons to the keep of your fort. Left and right turn your tank, up
# and down drive it, and A shoots. A shell breaks timber, and stone at
# the second hit. The squads shoot the walls on their way, then the
# keep. One player (the game has two). Change a weight, then press Run.

cell = 6.0
# The map, the top row first: . ground, # rock, t timber (1 hit), s stone
# (2 hits), ~ water, K the keep, P your tank, E the camp of the enemy.
rows = [
  ~c"........t........s..#.....",
  ~c"........t........s..#.....",
  ~c".....####..#~~#..####...E.",
  ~c".....#.....#~~#...........",
  ~c"###ss#.....#~~#...........",
  ~c".....#..#ss#~~####..#.....",
  ~c"...P.t..t...~~...s..t..t..",
  ~c"#t...t..t........s..t.....",
  ~c"#Kt..t###......tt###t...E.",
  ~c"#t...t..t........s..t.....",
  ~c".....t..t...~~...s..t..t..",
  ~c".....#..#ss#~~####..#.....",
  ~c"###ss#.....#~~#...........",
  ~c".....#.....#~~#...........",
  ~c".....####..#~~#..####...E.",
  ~c"........t........s..#.....",
  ~c"........t........s..#....."
]

# The waves: the squads of each wave. ram goes to the fort, flank goes
# around the middle, and hunt hunts your tank.
plan = [
  [:ram, :ram],
  [:ram, :flank, :flank],
  [:hunt, :ram, :flank],
  [:flank, :hunt, :ram, :flank],
  [:ram, :hunt, :flank, :hunt]
]

# The cells of some characters, {column, row}, the row 0 at the bottom.
cells = fn chars ->
  for {row, j} <- Enum.with_index(Enum.reverse(rows)), {c, i} <- Enum.with_index(row), c in chars, do: {i, j}
end

# A grid of pointy hexagons, with the cells of some characters blocked.
grid = fn blocked ->
  :boids_grid.from_rows(for(row <- Enum.reverse(rows), do: for(c <- row, do: if(c in blocked, do: ?#, else: ?.))), %{
    cell_size: cell,
    shape: {:hex, :pointy, :odd}
  })
end

# The grids. land: tanks do not go into walls, rock, water or the keep.
# shots: a shell flies over water. costs: a way of the enemy goes through
# a wall at a cost, about the time to break it (timber 4, stone 7).
# flank.(costs): the middle costs 5 more, for the squads that go around.
land = grid.(~c"ts#~K")

costs =
  Enum.reduce([{?t, 4}, {?s, 7}, {?#, :blocked}, {?~, :blocked}, {?K, :blocked}], grid.(~c""), fn {c, cost}, g ->
    :boids_grid.set_cost(g, cells.([c]), cost)
  end)

middle = for {i, j} = c <- cells.(~c".tsPE"), i in 5..21, j in 5..11, do: c
flank = fn g -> Enum.reduce(middle, g, fn c, f -> :boids_grid.set_cost(f, [c], :boids_grid.cost(g, c) + 5) end) end
center = fn c -> :boids_grid.center(land, c) end
[keep] = cells.(~c"K")
[start] = cells.(~c"P")
[low, mid, high] = cells.(~c"E")
keep_at = center.(keep)
# The goals of the fields: the cells around the keep that are not rock.
hex = :boids_hex.layout(:pointy, :odd, cell, {0.0, 0.0})
goals = for c <- :boids_hex.neighbors(hex, keep), not :boids_grid.blocked(costs, c), do: c
dir = fn a -> {:math.cos(a), :math.sin(a)} end
wrap = fn a -> :math.atan2(:math.sin(a), :math.cos(a)) end
has = fn key, keys, value -> if key in keys, do: value, else: 0.0 end

# The cell behind the point where a line meets a wall.
wall = fn
  g, {at, n} -> :boids_grid.cell(g, :boids_vec.add(at, :boids_vec.scale(n, 0.5)))
  _, _ -> :none
end

# Your tank. Its rule is a fun: up drives it forward, down back.
tracks = fn %{vel: v, data: %{heading: h}}, _near, %{keys: keys, dt: dt} ->
  want = :boids_vec.scale(dir.(h), has.(:up, keys, 11.0) - has.(:down, keys, 6.0))
  :boids_vec.scale(:boids_vec.sub(want, v), 1 / max(dt, 0.02))
end

# Decide: left and right turn the tank. The game tells its armor: at 0
# the tank is a wreck, and later a new tank comes at the start. Its size
# on the page is its armor, and 4 more while it is safe.
driver = fn %{keys: keys, dt: dt, game: %{armor: armor, safe: safe, time: t}}, %{group: group, data: d} = b ->
  case {group, armor} do
    {:player, 0} ->
      :boids_boid.update(b, %{group: :wreck, rules: [], vel: {0.0, 0.0}, data: Map.merge(d, %{kind: :wreck, size: 0})})

    {:player, _} ->
      h = wrap.(d.heading + (has.(:left, keys, 2.8) - has.(:right, keys, 2.8)) * dt)
      %{b | data: Map.merge(d, %{heading: h, angle: h, size: armor + if(t < safe, do: 4, else: 0)})}

    {:wreck, 0} ->
      b

    _ ->
      :boids_boid.update(b, %{
        group: :player,
        rules: [{tracks, 1.0}],
        pos: center.(start),
        vel: {0.0, 0.0},
        data: Map.merge(d, %{kind: :player, heading: 0.0})
      })
  end
end

# The rules of a tank of the enemy in each mode. lead: the leader follows
# the field of its squad. follow: the other tanks follow the leader.
# rejoin: a tank that does not see its leader follows the field. chase:
# a squad that hunts chases your tank when it sees it. breach: at a wall,
# the field pushes the tank to the wall (no rule walls), and it shoots.
walls = {:walls, 1.0, %{margin: 2.5}}
apart = fn w, r -> {:separation, w, %{radius: r, groups: [:enemies]}} end
flow = fn w, f -> {:flow, w, %{field: {:named, f}}} end

rules = fn
  :lead, f ->
    [flow.(3.0, f), {:separation, 1.5, %{radius: 5.0}}, walls]

  :follow, f ->
    [
      {:leader, 3.0, %{target: {:related, :follows}, distance: 4.0, slow_radius: 2.0}},
      apart.(2.0, 4.5),
      flow.(0.5, f),
      walls
    ]

  :rejoin, f ->
    [flow.(3.0, f), apart.(2.0, 4.5), walls]

  :chase, _ ->
    [{:pursue, 3.0, %{target: {:boid, :player}}}, apart.(1.5, 5.0), walls]

  :breach, f ->
    [flow.(1.0, f), apart.(1.5, 4.5)]
end

# The leader is slower: the other tanks keep up with it.
speed = fn role -> if role == :lead, do: 7.0, else: 9.1 end

# The wall in front of a tank: a wall next to its cell, 60 degrees or
# less from the way of the field, with a cost to the fort of not much
# more than here. Rock has no cost in a field: no shot breaks it.
ahead = fn l, f, pos ->
  own = :boids_grid.cell(l, pos)

  case {:boids_field.direction(f, pos), :boids_field.distance(f, center.(own))} do
    {{dx, dy}, here} when dx * dx + dy * dy > 0 and is_number(here) ->
      fronts =
        for c <- :boids_hex.neighbors(hex, own),
            :boids_grid.blocked(l, c) and :boids_field.distance(f, center.(c)) < here + 12,
            to = :boids_vec.sub(center.(c), pos),
            :boids_vec.norm(to) <= 4.5,
            cos = :boids_vec.dot(to, {dx, dy}) / :boids_vec.norm(to),
            cos >= 0.5,
            do: {cos, c}

      if fronts == [], do: :none, else: elem(Enum.max(fronts), 1)

    _ ->
      :none
  end
end

# Decide: the mode and the turret. The game tells the leader and the
# field of each squad. The turret turns to your tank when it sees it,
# else to the wall in front, else to the keep. On its target, it fires.
enemy = fn %{neighbors: near, dt: dt, grids: %{land: l}, fields: fs, game: %{squads: squads, hurt: hurt}},
           %{id: id, pos: pos, vel: {vx, vy}, data: %{squad: s, kind: kind, aim: aim} = d} = b ->
  {leader, _, field} = Map.get(squads, s, {id, kind, d.field})
  role = if leader == id, do: :lead, else: :follow
  clear = fn at -> :boids_grid.hit(l, pos, at) == :none end
  prey = for %{group: :player, pos: at} = p <- near, clear.(at), do: p

  front =
    case Map.fetch(fs, field) do
      {:ok, f} when kind != :hunt or prey == [] -> ahead.(l, f, pos)
      _ -> :none
    end

  mode =
    cond do
      kind == :hunt and prey != [] -> :chase
      front != :none -> :breach
      role == :lead -> :lead
      Enum.any?(near, &(&1.id == leader and clear.(&1.pos))) -> :follow
      true -> :rejoin
    end

  target =
    case {prey, front} do
      {[%{dist: dist, offset: o} | _], _} when dist <= 24.0 ->
        o

      {_, :none} ->
        if :boids_vec.dist(pos, keep_at) < 28 and wall.(l, :boids_grid.hit(l, pos, keep_at)) == keep,
          do: :boids_vec.sub(keep_at, pos),
          else: :none

      {_, c} ->
        :boids_vec.sub(center.(c), pos)
    end

  want =
    case target do
      {x, y} -> :math.atan2(y, x)
      :none when vx * vx + vy * vy > 0.25 -> :math.atan2(vy, vx)
      :none -> aim
    end

  turn = wrap.(aim + max(min(wrap.(want - aim), 3.0 * dt), -3.0 * dt))
  size = if role == :follow, do: 0, else: if(id in hurt, do: 2, else: 1)
  fire = target != :none and abs(wrap.(want - turn)) < 0.12
  data = Map.merge(d, %{mode: mode, role: role, field: field, aim: turn, angle: turn, fire: fire, size: size})

  if Map.take(data, [:mode, :role, :field]) == Map.take(d, [:mode, :role, :field]),
    do: %{b | data: data},
    else: :boids_boid.update(b, %{rules: rules.(mode, field), max_speed: speed.(role), data: data})
end

tank = fn {:enemy, s, k} = id, kind, pos, field ->
  role = if k == 0, do: :lead, else: :follow

  %{
    id: id,
    group: :enemies,
    pos: pos,
    vel: {-1.0, 0.0},
    perception: 24.0,
    search: 3,
    max_speed: speed.(role),
    max_force: 30,
    walkable: {:named, :land},
    rules: rules.(role, field),
    decide: enemy,
    data: %{kind: kind, squad: s, role: role, mode: role, field: field, aim: 3.14}
  }
end

# The steps of the game, at each tick.
# look: the time, and the boids for the other steps.
look = fn %{world: w, time: t}, g -> Map.merge(g, %{time: t, boids: :boids.snapshot(w)}) end

# strike: a shell hits a wall. A shell of the enemy takes a hit from the
# keep. Stone cracks (it then costs as timber), and timber breaks: its
# cell is open in each grid, and the fields are made again.
strike = fn w, at, kind, %{fort: fort} = g ->
  {:ok, c} = :boids.grid(w, :costs)

  case :boids_grid.cost(c, at) do
    _ when at == keep and kind == :shell ->
      %{g | fort: fort - 1}

    :infinity ->
      g

    cost when cost > 5 ->
      :boids.set_grid(w, :costs, :boids_grid.set_cost(c, [at], 4))
      g

    cost when cost > 1.5 ->
      for name <- [:land, :shots],
          do: :boids.set_grid(w, name, :boids_grid.set_cost(elem(:boids.grid(w, name), 1), [at], 1))

      open = :boids_grid.set_cost(c, [at], 1)
      :boids.set_grid(w, :costs, open)
      :boids.set_field(w, :fort, :boids_field.new(open, goals))
      :boids.set_field(w, :flank, :boids_field.new(flank.(open), goals))
      %{g | hunted: {:none, 0.0}}

    _ ->
      g
  end
end

# back: a new tank 2.5 seconds after a wreck, while you have tanks.
back = fn
  %{time: t}, %{back: at} = g when t >= at -> %{g | armor: 3, safe: t + 2.0, back: :never}
  _, g -> g
end

# fire: your tank shoots each 0.45 seconds while A is down, a tank of the
# enemy each 2.4 seconds while its turret is on a target. A shell flies
# in a line, and a wall just in front of the gun takes it at once.
fire = fn %{world: w, keys: keys, time: t}, %{boids: boids, reload: reload} = g0 ->
  {:ok, shots} = :boids.grid(w, :shots)

  shoot = fn kind, pos, angle, v, life, g ->
    gun = :boids_vec.add(pos, :boids_vec.scale(dir.(angle), 2.6))

    case wall.(shots, :boids_grid.hit(shots, pos, gun)) do
      :none ->
        data = %{kind: kind, from: gun, until: t + life}
        vel = :boids_vec.scale(dir.(angle), v)

        :boids.add(w, %{
          group: :shells,
          pos: gun,
          vel: vel,
          min_speed: v,
          max_speed: v,
          perception: 1.0,
          rules: [],
          data: data
        })

        g

      at ->
        strike.(w, at, kind, g)
    end
  end

  g1 =
    case {:a in keys and t >= reload, for(%{group: :player} = b <- boids, do: b)} do
      {true, [%{pos: p, data: %{heading: h}}]} -> %{shoot.(:shot, p, h, 40.0, 1.4, g0) | reload: t + 0.45}
      _ -> g0
    end

  Enum.reduce(for(%{group: :enemies, data: %{fire: true}} = b <- boids, do: b), g1, fn %{
                                                                                         id: id,
                                                                                         pos: p,
                                                                                         data: %{aim: a}
                                                                                       },
                                                                                       g ->
    if t >= Map.get(g.reloads, id, 0.0),
      do: %{shoot.(:shell, p, a, 26.0, 1.6, g) | reloads: Map.put(g.reloads, id, t + 2.4)},
      else: g
  end)
end

# hits: a shell that passes near a tank of the other side hits it, else
# a wall on its way takes it, else it flies until its time ends. A
# leader takes 2 hits. Your tank is safe for 2 seconds after a hit.
hit = fn
  _w, %{group: :player}, %{time: t, safe: safe, armor: a, tanks: n} = g ->
    cond do
      a == 0 or t < safe -> g
      a > 1 -> %{g | armor: a - 1, safe: t + 2.0}
      true -> %{g | armor: 0, tanks: n - 1, back: if(n > 1, do: t + 2.5, else: :never)}
    end

  w, %{id: id, data: %{role: role}}, %{hurt: hurt, downs: downs} = g ->
    if role == :lead and id not in hurt do
      %{g | hurt: [id | hurt]}
    else
      :boids.remove(w, id)
      %{g | downs: downs + 1, hurt: hurt -- [id]}
    end
end

hits = fn %{world: w, time: t, dt: dt}, %{boids: boids} = g0 ->
  {:ok, shots} = :boids.grid(w, :shots)

  Enum.reduce(for(%{group: :shells} = b <- boids, do: b), g0, fn
    %{id: id, pos: pos, vel: v, data: %{kind: kind, from: from, until: until}}, g ->
      before = :boids_vec.sub(pos, :boids_vec.scale(v, 1.5 * dt))
      a = if :boids_vec.dist(pos, from) < :boids_vec.dist(pos, before), do: from, else: before

      {to, at} =
        case :boids_grid.hit(shots, a, pos) do
          {point, _} = contact -> {point, wall.(shots, contact)}
          _ -> {pos, :none}
        end

      side = if kind == :shot, do: :enemies, else: :player

      on = fn p ->
        Enum.min(for x <- [a, to, :boids_vec.scale(:boids_vec.add(a, to), 0.5)], do: :boids_vec.dist(p, x)) < 2.4
      end

      case {for(%{group: ^side, pos: p} = b <- boids, on.(p), do: b), at} do
        {[target | _], _} -> :boids.remove(w, id) && hit.(w, target, g)
        {[], :none} when t < until -> g
        {[], :none} -> :boids.remove(w, id) && g
        {[], _} -> :boids.remove(w, id) && strike.(w, at, kind, g)
      end
  end)
end

# squads: a squad whose leader is down forms again under its tank
# nearest to the fort. A squad with no tank is gone.
squads = fn %{world: w}, %{boids: boids, squads: sq} = g ->
  {:ok, fort} = :boids.field(w, :fort)

  lead = fn leader, tanks ->
    if List.keymember?(tanks, leader, 0) do
      leader
    else
      {_, new} = Enum.min(for {id, p} <- tanks, do: {:boids_field.distance(fort, p), id})
      for {id, _} <- tanks, id != new, do: :boids.relate(w, id, :follows, new)
      new
    end
  end

  tanks = fn s -> for %{group: :enemies, id: id, pos: p, data: %{squad: ^s}} <- boids, do: {id, p} end

  %{
    g
    | squads:
        Map.new(for {s, {leader, kind, field}} <- sq, tanks.(s) != [], do: {s, {lead.(leader, tanks.(s)), kind, field}})
  }
end

# hunts: the field to your tank, with a limit of 10, made again when
# your tank is in another cell, at most once in 1.5 seconds. A squad
# that hunts follows it when it smells you, else the field to the fort.
hunts = fn %{world: w, time: t}, %{boids: boids, squads: sq, hunted: {old, last}} = g ->
  {:ok, c} = :boids.grid(w, :costs)
  me = for %{group: :player, pos: p} <- boids, do: :boids_grid.cell(c, p)

  g1 =
    case {me, Enum.any?(sq, &match?({_, {_, :hunt, _}}, &1))} do
      {[goal], true} when goal != old and t >= last + 1.5 ->
        :boids.set_field(w, :hunt, :boids_field.new(c, [goal], %{limit: 10}))
        %{g | hunted: {goal, t}}

      _ ->
        g
    end

  way = fn l ->
    me != [] and
      Enum.any?(boids, &(&1.id == l and :boids_field.distance(elem(:boids.field(w, :hunt), 1), &1.pos) <= 10))
  end

  %{
    g1
    | squads:
        Map.new(sq, fn {s, {l, k, f}} ->
          {s, {l, k, if(k == :hunt, do: if(way.(l), do: :hunt, else: :fort), else: f)}}
        end)
  }
end

# waves: the squads of a wave come 5 seconds apart, at the camp of the
# enemy. When no tank is left, the next wave comes 4 seconds later. A
# squad: a leader, and 2 tanks behind it that follow it.
waves = fn %{world: w, time: t},
           %{phase: phase, boids: boids, queue: queue, waves: rest, wave: wave, next: next, number: n} = g ->
  case {phase, queue, rest, Enum.any?(boids, &(&1.group == :enemies))} do
    {:play, [kind | more], _, _} when t >= next ->
      s = n + 1
      place = %{ram: mid, flank: elem({high, low}, rem(s, 2)), hunt: elem({high, mid, low}, rem(s, 3))}[kind]

      [{_, one}, {_, two} | _] =
        Enum.reverse(Enum.sort(for {c, _} <- :boids_grid.steps(land, place), do: {elem(center.(c), 0), c}))

      field = if kind == :flank, do: :flank, else: :fort
      for {k, c} <- [{0, place}, {1, one}, {2, two}], do: :boids.add(w, tank.({:enemy, s, k}, kind, center.(c), field))
      for k <- [1, 2], do: :boids.relate(w, {:enemy, s, k}, :follows, {:enemy, s, 0})
      %{g | queue: more, next: t + 5.0, number: s, squads: Map.put(g.squads, s, {{:enemy, s, 0}, kind, field})}

    {:play, [], [kinds | more], false} ->
      %{g | queue: kinds, waves: more, wave: wave + 1, next: t + if(wave == 0, do: 1.0, else: 4.0)}

    {:play, [], [], false} ->
      %{g | phase: :won}

    _ ->
      g
  end
end

# finish: the fort falls, or you have no tank: you lose. All the waves
# are gone: you win. The readings.
finish = fn %{world: w}, %{boids: boids, phase: phase, fort: fort, tanks: tanks, wave: wave, downs: downs} = g ->
  phase = if fort <= 0 or tanks <= 0, do: :lost, else: phase
  phase != :play and :boids.set_time_scale(w, 0.0)

  message =
    cond do
      phase == :won -> "All the waves are gone. You win!"
      fort <= 0 -> "The fort fell."
      phase == :lost -> "No tanks are left."
      true -> "Stop the squads. A leader has a flag."
    end

  enemies = Enum.count(boids, &(&1.group == :enemies))
  readings = [{"Wave", wave}, {"Fort", max(fort, 0)}, {"Tanks", max(tanks, 0)}, {"Enemy", enemies}, {"Downs", downs}]
  Map.merge(Map.delete(g, :boids), %{phase: phase, message: message, readings: readings})
end

%{
  box: {159, 91},
  ground: :grass,
  kinds: [
    %{name: :player, shape: :tank, color: :cool, size: 2.6},
    %{name: :wreck, shape: :tank, color: :rock, size: 2.6},
    %{name: :ram, shape: :tank, color: :warm, size: 2.4},
    %{name: :flank, shape: :tank, color: :plum, size: 2.4},
    %{name: :hunt, shape: :tank, color: :gold, size: 2.4},
    %{name: :shot, shape: :shell, color: :cool, size: 0.7},
    %{name: :shell, shape: :shell, color: :warm, size: 0.7}
  ],
  grids: %{land: land, shots: grid.(~c"ts#K"), costs: costs, water: grid.(~c"~")},
  draw: %{land: :none, shots: :none, costs: :rock, water: :cool},
  fields: %{fort: :boids_field.new(costs, goals), flank: :boids_field.new(flank.(costs), goals)},
  boids: [
    %{
      id: :player,
      kind: :player,
      group: :player,
      pos: center.(start),
      perception: 1.0,
      max_speed: 11.0,
      max_force: 400,
      walkable: {:named, :land},
      rules: [{tracks, 1.0}],
      decide: driver,
      data: %{heading: 0.0}
    }
  ],
  keys: %{a: "Shoot", up: "Forward", down: "Back"},
  game: %{
    time: 0.0,
    phase: :play,
    fort: 12,
    armor: 3,
    tanks: 3,
    safe: 2.0,
    back: :never,
    reload: 0.0,
    reloads: %{},
    downs: 0,
    hurt: [],
    wave: 0,
    waves: plan,
    queue: [],
    next: 0.0,
    number: 0,
    squads: %{},
    hunted: {:none, -9.0}
  },
  step: [look, back, fire, hits, squads, hunts, waves, finish]
}
