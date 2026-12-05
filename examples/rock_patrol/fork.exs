# Rock Patrol, a fork. Fly a ship in a field of rocks. A queen makes
# drones, and the drones hunt your ship and shoot bolts at it. Each hit
# takes a part of the shield, and the third hit blows up the ship. Turn
# with the arrows left and right, push with up, and shoot with A. With
# no key for 5 seconds, the autopilot flies the ship. Change a rule or a
# weight, then press Run.

# The world wraps: a boid that goes out at one side comes in at the
# opposite side.
width = 160.0
height = 90.0
dir = fn a -> {:math.cos(a), :math.sin(a)} end
turn = fn {x, y}, a -> {x * :math.cos(a) - y * :math.sin(a), x * :math.sin(a) + y * :math.cos(a)} end

# The distance at which a shot or the ship touches a boid.
radius = fn
  %{group: :rocks, data: %{size: s}} -> s * 2.2
  %{group: :queen} -> 3.0
  _ -> 1.5
end

threat = fn group -> group in [:rocks, :drones, :queen] end

# A rock moves in a line, and keeps away from the other rocks. Its size
# is 3, 2 or 1: a shot breaks a rock into two smaller rocks.
rock = fn pos, vel, size ->
  speed = :boids_vec.norm(vel)

  %{
    kind: :rocks,
    group: :rocks,
    pos: pos,
    vel: vel,
    perception: 12,
    min_speed: speed * 0.6,
    max_speed: speed * 1.4,
    data: %{kind: :rocks, size: size},
    rules: [{:cruise, 1.0, %{speed: speed}}, {:separation, 2.0, %{radius: size * 3.0, groups: [:rocks]}}]
  }
end

# A drone stays near its queen: it has the relation guards to the
# queen, and the rule leader follows that relation. A drone that sees
# the ship hunts it.
swarm = [
  {{:separation, :rocks}, 3.0, %{radius: 7, groups: [:rocks]}},
  {:separation, 1.5, %{radius: 3}},
  {:alignment, 0.8},
  {:cohesion, 0.8}
]

escort = [{:leader, 1.5, %{target: {:related, :guards}, distance: 6}} | swarm]
hunt = [{:pursue, 2.5, %{target: {:group, :ship}}} | swarm]

# Decide: hunt the ship while the drone sees it. A ship near the drone
# (25 or less) and in front of it (0.35 radians) is its aim: the game
# shoots a bolt from the drone.
guard = fn %{neighbors: near}, %{vel: v, data: %{mode: mode} = d} = boid ->
  ship = Enum.filter(near, &(&1.group == :ship))

  aim =
    case ship do
      [%{offset: o, dist: dist} | _] when dist > 0 and dist <= 25 ->
        if :boids_vec.dot(v, o) >= :math.cos(0.35) * :boids_vec.norm(v) * dist,
          do: :boids_vec.scale(o, 1 / dist),
          else: :none

      _ ->
        :none
    end

  new = if ship == [], do: :escorts, else: :hunts

  boid =
    cond do
      new == mode -> boid
      new == :hunts -> :boids_boid.update(boid, %{rules: hunt})
      true -> :boids_boid.update(boid, %{rules: escort})
    end

  %{boid | data: %{d | mode: new, aim: aim}}
end

drone = fn id, {x, y} ->
  %{
    kind: :drones,
    id: id,
    group: :drones,
    pos: {x + :rand.uniform() * 4 - 2, y + :rand.uniform() * 4 - 2},
    perception: 26,
    max_speed: 13,
    min_speed: 4,
    rules: escort,
    data: %{kind: :drones, mode: :escorts, aim: :none},
    decide: guard
  }
end

# The queen moves slowly. Its size is the hits that it can take: 5.
queen = fn pos ->
  %{
    kind: :queen,
    id: :queen,
    group: :queen,
    pos: pos,
    perception: 16,
    max_speed: 6,
    rules: [
      {{:separation, :rocks}, 3.0, %{radius: 10, groups: [:rocks]}},
      {:wander, 1.0},
      {:cruise, 1.0, %{speed: 5.0}}
    ],
    data: %{kind: :queen, size: 5}
  }
end

# A shot, a bolt or a piece lives for a short time: its decide counts
# the seconds that are left, and the game removes it at 0. The size of
# a piece is the tenths of its life that are left: the page fades it.
age = fn %{dt: dt}, %{data: %{life: life, full: full} = d} = boid ->
  %{boid | data: Map.merge(d, %{life: life - dt, size: max(0, round(10 * (life - dt) / full))})}
end

shot = fn kind, pos, vel, life ->
  speed = :boids_vec.norm(vel)

  %{
    kind: kind,
    group: kind,
    pos: pos,
    vel: vel,
    min_speed: speed,
    max_speed: speed,
    perception: 0,
    rules: [],
    data: %{kind: kind, life: life, full: life},
    decide: age
  }
end

# A piece of a ship that blew up. Its rule is a function: a force
# against its movement, so that the piece becomes slower.
drag = fn %{vel: v}, _near, _seen -> :boids_vec.scale(v, -1.5) end

piece = fn pos, vel, life ->
  %{
    kind: :pieces,
    group: :pieces,
    pos: pos,
    vel: vel,
    perception: 0,
    max_speed: :boids_vec.norm(vel),
    max_force: 60,
    rules: [{drag, 1.0}],
    data: %{kind: :pieces, life: life, full: life, size: 10},
    decide: age
  }
end

# The ship. Its force is a rule of its own, a fun that reads the keys:
# a thrust in its direction with up, and a small force against its
# movement.
engine = fn %{vel: v, state: %{heading: h}}, _near, %{keys: keys} ->
  thrust = if :up in keys, do: 32.0, else: 0.0
  :boids_vec.add(:boids_vec.scale(dir.(h), thrust), :boids_vec.scale(v, -0.5))
end

# The autopilot is a list of rules of the library: away from the rocks,
# and to the drones. It turns the ship to the nearest rock, drone or
# queen, and shoots when that target is in front of the ship.
autopilot = [
  {{:separation, :rocks}, 5.0, %{radius: 16, groups: [:rocks]}},
  {:dodge, 3.0, %{radius: 6, horizon: 1.5}},
  {:pursue, 0.8, %{target: {:group, :drones}}},
  {:wander, 0.6},
  {:cruise, 0.6, %{speed: 12.0}}
]

aim = fn
  h, [], _dt ->
    {h, false}

  h, [%{offset: {x, y}, dist: d} | _], dt ->
    e = :math.atan2(:math.sin(:math.atan2(y, x) - h), :math.cos(:math.atan2(y, x) - h))
    {h + max(min(e, 5.0 * dt), -5.0 * dt), abs(e) < 0.15 and d < 30}
end

# Decide: the ship follows the state of the game. While the game counts
# down a wreck, the ship is in the group wreck, with no rule: no drone
# sees a ship, and the page does not show it. Then the new ship comes at
# the place of the game. Else the keys give the direction and the
# trigger, or the autopilot after 5 seconds with no key. The size of
# the ship is its shield, with 4 more while it is safe and 8 more while
# its engine pushes: the page draws it so.
pilot = fn %{game: game, keys: keys, neighbors: near, dt: dt},
           %{group: group, state: %{heading: h, idle: idle, auto: was} = s} = boid ->
  cond do
    game.down > 0 and group == :ship ->
      boid = :boids_boid.update(boid, %{group: :wreck, rules: [], vel: {0.0, 0.0}})
      %{boid | state: %{s | auto: :none}, data: %{kind: :ship, angle: h, size: 0}}

    game.down > 0 ->
      boid

    true ->
      boid = if group == :wreck, do: :boids_boid.update(boid, %{group: :ship, pos: game.spawn}), else: boid
      idle = if Enum.any?(keys, &(&1 in [:up, :left, :right, :a])), do: 0.0, else: idle + dt
      auto = idle >= 5.0
      key = fn k -> if k in keys, do: 1.0, else: 0.0 end

      {h, fire} =
        if auto,
          do: aim.(h, Enum.filter(near, &threat.(&1.group)), dt),
          else: {h + (key.(:left) - key.(:right)) * 3.5 * dt, :a in keys}

      boid =
        if auto == was,
          do: boid,
          else: :boids_boid.update(boid, %{rules: if(auto, do: autopilot, else: [{engine, 1.0}])})

      size = game.shield + if(game.time < game.safe, do: 4, else: 0) + if(not auto and :up in keys, do: 8, else: 0)

      %{
        boid
        | state: %{s | heading: h, idle: idle, auto: auto},
          data: %{kind: :ship, angle: h, size: size, fire: fire, auto: auto}
      }
  end
end

ship = %{
  kind: :ship,
  id: :ship,
  group: :ship,
  pos: {width / 2, height / 2},
  perception: 34,
  max_speed: 28,
  max_force: 40,
  rules: [{engine, 1.0}],
  state: %{heading: 0.0, idle: 0.0, auto: false},
  data: %{kind: :ship, angle: 0.0, size: 7, fire: false, auto: false},
  decide: pilot
}

# The steps of the game, at each tick.
# Look: the time, and the boids for the other steps.
look = fn %{world: world, time: time}, game -> Map.merge(game, %{time: time, boids: :boids.snapshot(world)}) end

# Shoot: a shot each 0.25 seconds while the ship fires (the key A, or
# the autopilot). A drone with an aim shoots a bolt each 1.8 seconds.
shoot = fn %{world: world, time: time}, %{boids: boids, reload: reload, next: next} = game ->
  game =
    case Enum.filter(boids, &match?(%{id: :ship, group: :ship, data: %{fire: true}}, &1)) do
      [%{pos: p, vel: v, data: %{angle: h}}] when time >= reload ->
        from = :boids_vec.add(p, :boids_vec.scale(dir.(h), 2.5))
        {:ok, _} = :boids.add(world, shot.(:shots, from, :boids_vec.add(:boids_vec.scale(dir.(h), 45.0), v), 1.2))
        %{game | reload: time + 0.25}

      _ ->
        game
    end

  ready =
    for %{id: id, group: :drones, pos: p, data: %{aim: a}} <- boids,
        a != :none,
        time >= Map.get(next, id, 0.0),
        do: {id, p, a}

  for {_, p, a} <- ready do
    {:ok, _} =
      :boids.add(world, shot.(:bolts, :boids_vec.add(p, :boids_vec.scale(a, 2.0)), :boids_vec.scale(a, 30.0), 1.0))
  end

  alive = for %{id: id, group: :drones} <- boids, do: id
  %{game | next: next |> Map.merge(Map.new(ready, fn {id, _, _} -> {id, time + 1.8} end)) |> Map.take(alive)}
end

# A hit on the ship takes a part of its shield, and the ship is then
# safe for 3 seconds. The hit on the last part blows up the ship: it
# breaks into 10 pieces, and it is a wreck for 3 seconds.
damage = fn world, time, game ->
  cond do
    game.down > 0 or time < game.safe ->
      game

    game.shield > 1 ->
      %{game | shield: game.shield - 1, safe: time + 3.0}

    true ->
      {:ok, %{pos: p, vel: v}} = :boids.lookup(world, :ship)

      for k <- 1..10 do
        out = :boids_vec.scale(dir.(k * 0.63 + :rand.uniform() * 0.3), 10.0 + :rand.uniform() * 14.0)

        {:ok, _} =
          :boids.add(world, piece.(p, :boids_vec.add(:boids_vec.scale(v, 0.5), out), 1.0 + :rand.uniform() * 0.8))
      end

      %{game | shield: 0, down: 3.0, lost: game.lost + 1}
  end
end

# Hits: a shot hits a rock, a drone or the queen, and a bolt hits the
# ship. A rock breaks, a drone goes, and the queen takes 5 hits. A rock,
# a drone or the queen that touches the ship hits it too. A shot, a bolt
# or a piece at the end of its life goes.
points = %{rocks: 10, drones: 25, queen: 50}

hits = fn %{world: world, time: time}, %{boids: boids} = game ->
  touches = fn p, test, more ->
    for %{group: g, dist: d} = r <- :boids.near(world, p, 10), test.(g), d <= radius.(r) + more, do: r
  end

  game =
    for %{group: :shots, id: id, pos: p} <- boids, reduce: game do
      game ->
        case touches.(p, threat, 1.0) do
          [] ->
            game

          [%{id: target, group: g} = r | _] ->
            :boids.remove(world, id)

            case r do
              %{group: :rocks, pos: rp, vel: rv, data: %{size: s}} ->
                :boids.remove(world, target)

                for a <- [-0.7, 0.7],
                    s > 1,
                    do: {:ok, _} = :boids.add(world, rock.(rp, :boids_vec.scale(turn.(rv, a), 1.4), s - 1))

              %{group: :queen, data: %{size: s} = d} when s > 1 ->
                :boids.update(world, target, %{data: %{d | size: s - 1}})

              _ ->
                :boids.remove(world, target)
            end

            %{game | score: game.score + points[g], best: max(game.best, game.score + points[g])}
        end
    end

  struck = for %{group: :bolts, id: id, pos: p} <- boids, touches.(p, &(&1 == :ship), 1.0) != [], do: id
  for id <- struck, do: :boids.remove(world, id)
  touched = for %{id: :ship, group: :ship, pos: p} <- boids, touches.(p, threat, 1.2) != [], do: p
  for %{id: id, data: %{life: life}} <- boids, life <= 0, do: :boids.remove(world, id)
  if struck ++ touched == [], do: game, else: damage.(world, time, game)
end

# The wreck: after 3 seconds, a new ship with a full shield, safe for 3
# seconds, and a new score. Its place: of 20 random places, the place
# with the most room to the nearest rock, drone or queen.
room = fn world, p ->
  Enum.min([40.0 | for(%{group: g, dist: d} = r <- :boids.near(world, p, 40), threat.(g), do: d - radius.(r))])
end

wreck = fn
  %{world: world, dt: dt, time: time}, %{down: down} = game when down > 0 ->
    if down - dt > 0 do
      %{game | down: down - dt}
    else
      places = for _ <- 1..20, do: {:rand.uniform() * width, :rand.uniform() * height}
      %{game | down: 0.0, shield: 3, safe: time + 3.0, score: 0, spawn: Enum.max_by(places, &room.(world, &1))}
    end

  _tick, game ->
    game
end

# The hive: a new drone each 2.5 seconds, 10 at most, with the relation
# guards to the queen. A new large rock at a side when fewer than 6
# rocks are left, and a new queen with 5 drones when the queen is gone.
hatch = fn world, id, at ->
  {:ok, _} = :boids.add(world, drone.(id, at))
  :boids.relate(world, id, :guards, :queen)
end

hive = fn %{world: world, time: time}, %{boids: boids, hatch: next, made: made} = game ->
  if Enum.count(boids, &(&1.group == :rocks)) < 6 do
    side = Enum.random([{:rand.uniform() * width, 0.0}, {0.0, :rand.uniform() * height}])
    vel = :boids_vec.scale(:boids_vec.random_unit(2), 3.0 + :rand.uniform() * 3.0)
    if not Enum.any?(:boids.near(world, side, 30), &(&1.id == :ship)), do: :boids.add(world, rock.(side, vel, 3))
  end

  case for(%{id: :queen, pos: p} <- boids, do: p) do
    [] ->
      at = {:rand.uniform() * width, :rand.uniform() * 20.0}
      {:ok, _} = :boids.add(world, queen.(at))
      for k <- 1..5, do: hatch.(world, {:drone, made + k}, at)
      %{game | made: made + 5, hatch: time + 2.5}

    [at] when time >= next ->
      if length(:boids.related_to(world, :queen, :guards)) < 10, do: hatch.(world, {:drone, made + 1}, at)
      %{game | made: made + 1, hatch: time + 2.5}

    _ ->
      game
  end
end

# The readings and the message for the page.
show = fn _tick, %{boids: boids, down: down} = game ->
  pilot =
    cond do
      down > 0 -> "none"
      Enum.any?(boids, &match?(%{id: :ship, data: %{auto: true}}, &1)) -> "autopilot"
      true -> "you"
    end

  message =
    if down > 0,
      do: "Your ship blew up. A new ship comes soon.",
      else: "Shoot the rocks, the drones and the queen. Each hit takes a part of your shield."

  readings = [
    {"Score", game.score},
    {"Best", game.best},
    {"Shield", game.shield},
    {"Ships lost", game.lost},
    {"Pilot", pilot}
  ]

  game |> Map.delete(:boids) |> Map.merge(%{message: message, readings: readings})
end

# The start: 5 large rocks, the queen and its 5 drones, and the ship in
# the middle.
queen_at = {40.0, 78.0}

rocks =
  for {x, y, vx, vy} <- [
        {140.0, 48.0, -3.0, 0.5},
        {15.0, 30.0, 3.0, 2.5},
        {120.0, 10.0, -2.0, 3.5},
        {60.0, 12.0, 3.5, -1.0},
        {105.0, 80.0, -2.5, -2.0}
      ],
      do: rock.({x, y}, {vx, vy}, 3)

%{
  box: {width, height},
  wrap: true,
  ground: :night,
  kinds: [
    %{name: :ship, shape: :ship, color: :warm, size: 2.4},
    %{name: :rocks, shape: :rock, color: :rock, size: 2.2},
    %{name: :drones, shape: :dart, color: :cool, size: 1.4},
    %{name: :queen, shape: :hex, color: :cool, size: 3.0},
    %{name: :shots, shape: :spark, color: :warm, size: 0.55},
    %{name: :bolts, shape: :spark, color: :cool, size: 0.5},
    %{name: :pieces, shape: :piece, color: :warm, size: 0.9}
  ],
  boids: [ship, queen.(queen_at) | rocks] ++ for(k <- 1..5, do: drone.({:drone, k}, queen_at)),
  relations: for(k <- 1..5, do: {{:drone, k}, :guards, :queen}),
  keys: %{a: "Shoot"},
  game: %{
    time: 0.0,
    score: 0,
    best: 0,
    shield: 3,
    safe: 3.0,
    down: 0.0,
    lost: 0,
    spawn: {width / 2, height / 2},
    reload: 0.0,
    next: %{},
    hatch: 2.5,
    made: 5
  },
  step: [look, shoot, hits, wreck, hive, show]
}
