# Ark Arena, a fork. Drive a rover in an arena of sand with two sticks:
# the left stick moves it, and the right stick aims and fires while you
# hold it. A shake of the phone sends a shockwave. Waves of hordes come
# in from the sides, and herds of goats graze. Touch a goat to save it.
# The third hit on the rover ends the game. On a computer: W, A, S and D
# move, the mouse aims, the mouse button fires, and Space sends a
# shockwave (hold it longer for a larger one). Change a weight, then
# press Run.

# The waves: the packs of hordes, in the order in which they come, and
# the goats of the herd of the wave. A splitter starts with the size 3.
plan = [
  {[grunts: 4, grunts: 4, grunts: 5], 5},
  {[grunts: 4, runners: 3, grunts: 5, runners: 3], 5},
  {[grunts: 5, splitters: 1, runners: 4, grunts: 5, splitters: 1], 6},
  {[grunts: 6, runners: 4, splitters: 2, grunts: 6, runners: 4], 6},
  {[grunts: 6, splitters: 2, runners: 5, grunts: 7, splitters: 1, runners: 5], 6},
  {[grunts: 7, runners: 5, splitters: 2, grunts: 7, runners: 6, splitters: 2, grunts: 8], 6}
]

hordes = [:grunts, :runners, :splitters]
# The points of each kind of horde.
points = %{grunts: 10, runners: 25, splitters: 20}

# The distance from the middle of a boid to its edge, for a touch.
reach = fn
  :grunts, _ -> 1.5
  :runners, _ -> 1.3
  :splitters, %{size: s} -> 0.7 + 0.5 * s
  :rover, _ -> 1.8
  _, _ -> 1.0
end

horde? = fn group -> group in hordes end
dir = fn a -> {:math.cos(a), :math.sin(a)} end

speed = fn
  :grunts, w -> 10.0 + 0.5 * (w - 1)
  :runners, w -> 14.0 + 0.5 * (w - 1)
  :splitters, w -> 5.5 + 0.3 * (w - 1)
end

# The rules of each kind. A grunt hunts the rover in a pack (pursue, with
# separation and cohesion), and takes the goats on its way. A runner is
# fast, and evades the sight of the rover: it comes from a flank. A
# splitter hunts alone, or follows the splitter that made it (follow).
# A goat flees each kind of horde, and keeps with its herd.
apart = fn w, r -> {:separation, w, %{radius: r, groups: hordes}} end

rules = fn
  :grunts ->
    [
      {:pursue, 3.0, %{target: {:boid, :rover}}},
      {{:pursue, :goats}, 3.5, %{target: {:group, :goats}}},
      apart.(1.5, 2.6),
      {:cohesion, 0.6, %{radius: 12}},
      {:contain, 3.0, %{margin: 4}}
    ]

  :runners ->
    [
      {:pursue, 2.0, %{target: {:boid, :rover}}},
      {:evade, 4.0, %{target: {:boid, :sight}, radius: 12, max_time: 0.5}},
      {:wander, 1.5},
      apart.(2.0, 3.0),
      {:contain, 3.0, %{margin: 4}}
    ]

  :hunt ->
    [{:pursue, 1.5, %{target: {:boid, :rover}}}, {:wander, 0.8}, apart.(1.5, 3.0), {:contain, 3.0, %{margin: 5}}]

  :follow ->
    [
      {:leader, 4.0, %{target: {:related, :made_by}, distance: 3.5, slow_radius: 4.0}},
      apart.(1.5, 3.0),
      {:contain, 3.0, %{margin: 5}}
    ]

  :goats ->
    [
      {{:flee, :grunts}, 3.0, %{target: {:group, :grunts}, radius: 12}},
      {{:flee, :runners}, 3.0, %{target: {:group, :runners}, radius: 12}},
      {{:flee, :splitters}, 3.0, %{target: {:group, :splitters}, radius: 12}},
      {:separation, 1.5, %{radius: 2.6, groups: [:goats]}},
      {:alignment, 0.8},
      {:cohesion, 1.0},
      {:wander, 0.5},
      {:contain, 4.0, %{margin: 10}}
    ]
end

# Your rover. Its rule is a fn: the force to the velocity of the left
# stick (20 in a second at a full stick).
drive = fn %{vel: v}, _near, %{sense: %{sticks: %{left: %{x: x, y: y}}}, dt: dt} ->
  :boids_vec.scale(:boids_vec.sub({x * 20.0, y * 20.0}, v), min(8.0, 0.9 / max(dt, 0.02)))
end

# Decide: the aim and the trigger. The right stick aims and fires while
# it is held; on a computer, the aim follows the mouse. The hordes that
# touch the rover go into its data (hits), for the game. The size of the
# rover on the page is its hull, and 10 more while it is safe.
steer = fn %{sense: %{sticks: %{right: r}, device: device}, pointer: pointer, neighbors: near, game: g},
           %{pos: {x0, y0}, data: d} = b ->
  aim =
    case {r, device, pointer} do
      {%{down: true, x: x, y: y}, _, _} when x * x + y * y > 0.04 -> :math.atan2(y, x)
      {%{down: false}, :computer, {px, py}} when abs(px - x0) + abs(py - y0) > 1 -> :math.atan2(py - y0, px - x0)
      _ -> d.aim
    end

  touching =
    for %{id: id, group: grp, data: hd, dist: dist} <- near, horde?.(grp), dist <= 1.8 + reach.(grp, hd), do: id

  safe = if g.time < g.safe, do: 10, else: 0
  %{b | data: Map.merge(d, %{aim: aim, angle: aim, fire: r.down, hits: touching, size: g.hull + safe})}
end

# Act: the rover stays in the arena. It stops at a side.
side = fn
  p, v, _ when p < 1.5 -> {1.5, max(v, 0.0)}
  p, v, size when p > size - 1.5 -> {size - 1.5, min(v, 0.0)}
  p, v, _ -> {p, v}
end

inside = fn %{pos: {x, y}, vel: {vx, vy}} = b ->
  {x1, vx1} = side.(x, vx, 160.0)
  {y1, vy1} = side.(y, vy, 90.0)
  %{b | pos: {x1, y1}, vel: {vx1, vy1}}
end

# The sight: a boid 12 in front of the rover, along the aim. Its rule
# moves it to that place in one step, so it has the velocity of the aim,
# and the runners evade it.
keep = fn
  %{pos: pos, vel: v}, _near, %{dt: dt, lookup: lookup} when dt > 0 ->
    case lookup.(:rover) do
      {:ok, %{pos: r, data: %{aim: a}}} ->
        want = :boids_vec.scale(:boids_vec.sub(:boids_vec.add(r, :boids_vec.scale(dir.(a), 12.0)), pos), 1 / dt)
        :boids_vec.scale(:boids_vec.sub(want, v), 1 / dt)

      _ ->
        :boids_vec.scale(v, -1 / dt)
    end

  _, _, _ ->
    {0.0, 0.0}
end

# A shot flies in a line for 0.65 seconds. Decide: it looks for a horde
# near the line of its move in this step (a fast shot does not jump over
# a horde), and keeps it in its data (hit) for the game.
aimed = fn
  %{neighbors: near, dt: dt}, %{vel: v, data: %{hit: :none} = d} = b ->
    s2 = max(:boids_vec.dot(v, v), 0.01)

    found =
      for %{id: id, group: grp, data: hd, offset: o} <- near,
          horde?.(grp),
          :boids_vec.dist(o, :boids_vec.scale(v, min(max(:boids_vec.dot(o, v) / s2, 0.0), dt))) <= reach.(grp, hd) + 0.5,
          do: id

    case found do
      [id | _] -> %{b | data: %{d | hit: id}}
      [] -> b
    end

  _, b ->
    b
end

shot = fn pos, a, t ->
  %{
    group: :shots,
    pos: :boids_vec.add(pos, :boids_vec.scale(dir.(a), 2.2)),
    vel: :boids_vec.scale(dir.(a), 50.0),
    min_speed: 50.0,
    max_speed: 50.0,
    perception: 9.0,
    rules: [],
    decide: aimed,
    data: %{hit: :none, until: t + 0.65}
  }
end

# A shockwave: a ring that grows from the rover for 0.45 seconds, to a
# radius of 12 to 28 (the strength of the shake). Decide: the hordes that
# the ring reaches go into its data (hits). Its size on the page is half
# its radius now (its kind has the size 2).
grow = fn %{neighbors: near, game: %{time: t}}, %{data: %{born: born, radius: r, hits: hits} = d} = b ->
  now = r * max(0.0, min((t - born) / 0.45, 1.0))

  new =
    for %{id: id, group: grp, data: hd, dist: dist} <- near,
        horde?.(grp),
        dist <= now + reach.(grp, hd),
        id not in hits,
        do: id

  %{b | data: %{d | size: round(now / 2), hits: new ++ hits}}
end

wave = fn pos, s, t ->
  %{
    group: :shockwaves,
    pos: pos,
    vel: {0.0, 0.0},
    max_speed: 0.0,
    perception: 31.0,
    rules: [],
    decide: grow,
    data: %{born: t, radius: 12.0 + 16.0 * s, size: 0, hits: []}
  }
end

# A splitter. Decide: a splitter that follows its maker hunts alone when
# the maker is gone (its relations went with it).
orphan = fn
  %{related: related}, %{id: id, data: %{mode: :follow, speed: s} = d} = b ->
    if related.(id, :made_by) == [],
      do: :boids_boid.update(b, %{rules: rules.(:hunt), max_speed: s, data: %{d | mode: :hunt}}),
      else: b

  _, b ->
    b
end

# A horde: a grunt, a runner, or a splitter (its size, and its mode).
horde = fn
  :splitters, pos, v, s, size, mode ->
    %{
      group: :splitters,
      pos: pos,
      vel: v,
      perception: 12.0,
      max_force: 30,
      rules: rules.(mode),
      decide: orphan,
      max_speed: if(mode == :follow, do: s * 1.5, else: s),
      data: %{size: size, mode: mode, speed: s}
    }

  kind, pos, v, s, _, _ ->
    %{
      group: kind,
      pos: pos,
      vel: v,
      max_speed: s,
      rules: rules.(kind),
      perception: if(kind == :runners, do: 16.0, else: 14.0),
      max_force: if(kind == :runners, do: 45, else: 30)
    }
end

# A goat. Decide: the rover that touches it saves it, and a horde that
# touches it takes it. Its fate stays in its data, for the game.
fate = fn
  %{neighbors: near}, %{data: %{fate: :none} = d} = b ->
    meets = fn groups ->
      Enum.any?(near, fn %{group: grp, data: hd, dist: dist} -> grp in groups and dist <= 1.0 + reach.(grp, hd) end)
    end

    cond do
      meets.([:rover]) -> %{b | data: %{d | fate: :saved}}
      meets.(hordes) -> %{b | data: %{d | fate: :taken}}
      true -> b
    end

  _, b ->
    b
end

# A herd of goats at a place far from the rover.
herd = fn count, rover ->
  places = for _ <- 1..12, do: {30.0 + :rand.uniform() * 100.0, 22.0 + :rand.uniform() * 46.0}
  center = Enum.max_by(places, &:boids_vec.dist(&1, rover))

  for _ <- 1..count//1 do
    %{
      group: :goats,
      pos: :boids_vec.add(center, {(:rand.uniform() - 0.5) * 8.0, (:rand.uniform() - 0.5) * 8.0}),
      vel: :boids_vec.scale(:boids_vec.random_unit(2), 2.0),
      perception: 13.0,
      max_speed: 8.5,
      max_force: 25,
      rules: rules.(:goats),
      decide: fate,
      data: %{fate: :none}
    }
  end
end

# A pack comes in just out of the arena, at one of the 3 sides farthest
# from the rover. The rule contain brings it in.
pack = fn w, kind, count, rover, wave1 ->
  sides = [
    {{-2.0, 45.0}, {0.0, 1.0}, {1.0, 0.0}},
    {{162.0, 45.0}, {0.0, 1.0}, {-1.0, 0.0}},
    {{80.0, -2.0}, {1.0, 0.0}, {0.0, 1.0}},
    {{80.0, 92.0}, {1.0, 0.0}, {0.0, -1.0}}
  ]

  {at, along, into} = sides |> Enum.sort_by(&(-:boids_vec.dist(elem(&1, 0), rover))) |> Enum.take(3) |> Enum.random()
  span = if elem(along, 0) > 0, do: 56.0, else: 31.5
  center = :boids_vec.add(at, :boids_vec.scale(along, (:rand.uniform() - 0.5) * 2 * span))
  s = speed.(kind, wave1)

  for k <- 1..count do
    offset =
      :boids_vec.add(:boids_vec.scale(along, (k - (count + 1) / 2) * 2.5), :boids_vec.scale(into, -:rand.uniform() * 3))

    :boids.add(w, horde.(kind, :boids_vec.add(center, offset), :boids_vec.scale(into, s * 0.8), s, 3, :hunt))
  end
end

rover_at = fn boids -> Enum.find_value(boids, {80.0, 45.0}, &(&1.group == :rover && &1.pos)) end

# The steps of the game, at each tick.
# Look: the time, and the boids for the other steps.
look = fn %{world: w, time: t}, g -> %{g | time: t} |> Map.put(:boids, :boids.snapshot(w)) end

# Fire: the rover shoots each 0.12 seconds while the right stick is
# held. A shake sends a shockwave, 3 in a game.
fire = fn
  %{world: w, time: t, events: events}, %{boids: boids, reload: reload, phase: phase} = g0
  when phase in [:between, :play] ->
    case for(%{group: :rover} = b <- boids, do: b) do
      [%{pos: pos, data: %{aim: a, fire: trigger}}] ->
        g1 =
          if trigger and t >= reload do
            :boids.add(w, shot.(pos, a, t))
            %{g0 | reload: max(reload, t - 0.12) + 0.12}
          else
            g0
          end

        Enum.reduce(for(%{kind: :shake, strength: s} <- events, do: s), g1, fn
          s, %{blasts: n} = g when n > 0 ->
            :boids.add(w, wave.(pos, s, t))
            %{g | blasts: n - 1}

          _, g ->
            g
        end)

      _ ->
        g0
    end

  _, g ->
    g
end

# Hits: a horde that a shot or a shockwave found. A hit on a splitter of
# the size 2 or 3 makes it one size smaller, and starts one more
# splitter of that size, with the relation made_by to its maker.
hit = fn w, id, %{boids: boids} = g ->
  case for(%{id: ^id} = b <- boids, do: b) do
    [%{group: :splitters, pos: p, vel: v, data: %{size: s, speed: sp} = d}] when s > 1 ->
      :boids.update(w, id, %{data: %{d | size: s - 1}})
      out = dir.(:rand.uniform() * 2 * :math.pi())

      child =
        horde.(
          :splitters,
          :boids_vec.add(p, :boids_vec.scale(out, 1.5)),
          :boids_vec.add(v, :boids_vec.scale(out, 6.0)),
          sp,
          s - 1,
          :follow
        )

      {:ok, new} = :boids.add(w, child)
      :boids.relate(w, new, :made_by, id)
      %{g | score: g.score + 10}

    [%{group: grp}] ->
      :boids.remove(w, id)
      %{g | score: g.score + points[grp], kills: g.kills + 1}

    [] ->
      g
  end
end

hits = fn %{world: w, time: t}, %{boids: boids} = g ->
  shots = for %{group: :shots, id: id, data: %{hit: h, until: u}} <- boids, h != :none or t >= u, do: {id, h}
  for {id, _} <- shots, do: :boids.remove(w, id)
  for %{group: :shockwaves, id: id, data: %{born: born}} <- boids, t > born + 0.6, do: :boids.remove(w, id)
  waves = for %{group: :shockwaves, data: %{hits: h}} <- boids, id <- h, do: id
  found = Enum.uniq(for({_, h} <- shots, h != :none, do: h) ++ waves)
  Enum.reduce(found, g, fn id, acc -> hit.(w, id, acc) end)
end

# Touch: a horde that touches the rover hits it, and stops with no
# points; the rover is then safe for 2 seconds. A goat that the rover
# touches is saved: each goat of a wave gives 100 points more than the
# goat before it. A horde that touches a goat takes it.
touch = fn %{world: w, time: t}, %{boids: boids} = g0 ->
  g1 =
    case for(%{group: :rover, data: %{hits: h}} <- boids, do: h) do
      [[_ | _] = crash] when t >= g0.safe ->
        for h <- crash, do: :boids.remove(w, h)
        %{g0 | hull: g0.hull - 1, safe: t + 2.0}

      _ ->
        g0
    end

  Enum.reduce(for(%{group: :goats} = b <- boids, do: b), g1, fn
    %{id: id, data: %{fate: :saved}}, g ->
      :boids.remove(w, id)
      %{g | run: g.run + 1, score: g.score + 100 * (g.run + 1), saved: g.saved + 1}

    %{id: id, data: %{fate: :taken}}, g ->
      :boids.remove(w, id)
      %{g | taken: g.taken + 1}

    _, g ->
      g
  end)
end

# Waves: the packs of a wave come one after the other, when the arena
# has room (36 hordes at most). A later wave has less time between two
# packs, and faster hordes. The wave ends when no pack is left and no
# horde is in the arena; 3 seconds later, the next wave comes, with its
# herd (10 goats at most in the arena).
waves = fn
  %{world: w, time: t}, %{phase: :between, until: u, wave: n, boids: boids} = g when t >= u ->
    {packs, goats} = Enum.at(plan, n)
    gap = max(3.7 - 0.2 * (n + 1), 2.0)
    left = 10 - Enum.count(boids, &(&1.group == :goats))
    if n > 0, do: for(goat <- herd.(min(goats, left), rover_at.(boids)), do: :boids.add(w, goat))
    queue = for {p, k} <- Enum.with_index(packs), do: {t + 0.5 + k * gap, p}
    %{g | phase: :play, wave: n + 1, run: 0, queue: queue}

  %{world: w, time: t}, %{phase: :play, queue: queue, wave: n, boids: boids} = g ->
    count = Enum.count(boids, &horde?.(&1.group))

    case queue do
      [{at, {kind, c}} | rest] when at <= t and count + c <= 36 ->
        pack.(w, kind, c, rover_at.(boids), n)
        %{g | queue: rest}

      [] when count == 0 and n >= length(plan) ->
        %{g | phase: :won}

      [] when count == 0 ->
        %{g | phase: :between, until: t + 3.0}

      _ ->
        g
    end

  _, g ->
    g
end

# The end: the third hit on the rover loses the game, and the world
# stops. The readings and the message.
finish = fn %{world: w, time: t}, %{wave: n, score: s, saved: k} = g ->
  phase = if g.hull <= 0, do: :lost, else: g.phase
  if phase in [:won, :lost], do: :boids.set_time_scale(w, 0.0)
  of = "#{max(n, 1)} of #{length(plan)}"
  tail = " Score #{s}, with #{k} goats saved."
  wait = ceil(max(g.until - t, 0.0))

  message =
    case phase do
      :won -> "You won: the arena is clear after all the waves." <> tail
      :lost -> "The hordes broke your rover in wave #{of}." <> tail
      :between when n == 0 -> "Wave 1 comes in #{wait} s. Save the goats: touch them with your rover."
      :between -> "Wave #{n} is clear. The next wave comes in #{wait} s."
      :play -> "Wave #{of}. The next goat gives #{100 * (g.run + 1)} points."
    end

  readings = [{"Wave", of}, {"Score", s}, {"Hull", max(g.hull, 0)}, {"Shockwaves", g.blasts}, {"Goats saved", k}]
  %{g | phase: phase} |> Map.merge(%{message: message, readings: readings}) |> Map.delete(:boids)
end

%{
  box: {160, 90},
  ground: :sand,
  kinds: [
    %{name: :rover, shape: :rover, color: :cool, size: 2.8},
    %{name: :sight, shape: :rover_sight, color: :cool, size: 1.8},
    %{name: :shots, shape: :spark, color: :gold, size: 0.6},
    %{name: :grunts, shape: :grunt, color: :warm, size: 1.8},
    %{name: :runners, shape: :runner, color: :plum, size: 1.7},
    %{name: :splitters, shape: :splitter, color: :leaf, size: 1.0},
    %{name: :goats, shape: :goat, color: :fur, size: 1.7},
    %{name: :shockwaves, shape: :shockwave, color: :cool, size: 2.0}
  ],
  sense: %{
    use: %{sticks: ["move the rover", "aim and fire"], shake: "send a shockwave"},
    sticks: %{from: :rover},
    codes: %{shake: ["Space"]}
  },
  boids: [
    %{
      id: :rover,
      group: :rover,
      pos: {80.0, 45.0},
      perception: 6.0,
      max_speed: 20.0,
      max_force: 400,
      rules: [{drive, 1.0}],
      decide: steer,
      act: inside,
      data: %{aim: 0.0, fire: false, hits: []}
    },
    %{
      id: :sight,
      group: :sight,
      pos: {92.0, 45.0},
      perception: 0.0,
      max_speed: 500,
      max_force: 1.0e6,
      rules: [{keep, 1.0}]
    }
    | herd.(elem(hd(plan), 1), {80.0, 45.0})
  ],
  game: %{
    time: 0.0,
    phase: :between,
    wave: 0,
    until: 2.5,
    queue: [],
    hull: 3,
    blasts: 3,
    safe: 2.0,
    reload: 0.0,
    score: 0,
    run: 0,
    saved: 0,
    taken: 0,
    kills: 0
  },
  step: [look, fire, hits, touch, waves, finish]
}
