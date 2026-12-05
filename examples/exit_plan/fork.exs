# Exit Plan, a fork. A hall is full of people. Before the alarm, make a
# plan: point in the hall, then press A for a pillar (A on a pillar or
# a sign removes it), or an arrow for a sign. Press B to sound the
# alarm: each person goes to a door. Too many people in a small place
# make a crush, and people get hurt. Change a rule or a weight, then
# press Run.

# The hall, the half side of a sign, the radius of a pillar, and the
# distance from a wall where the walls push a person.
{wide, high} = {110, 66}
sign = 7
pillar = 2.5
margin = 2.0

# The levels: the doors ({wall, from, to}), the people and the area
# where they start, the most pillars and signs, the good time and the
# limit of the time in seconds.
levels = [
  %{
    name: "One door",
    doors: [{:right, 32, 34.5}],
    people: 36,
    area: {55, 10, 98, 56},
    pillars: 2,
    signs: 0,
    good: 18,
    limit: 45,
    hint: "All the people go to one door. A pillar about 10 units in front of the door divides the crowd."
  },
  %{
    name: "The far door",
    doors: [{:right, 31.5, 34.5}, {:left, 31.5, 34.5}],
    people: 40,
    area: {60, 8, 102, 58},
    pillars: 1,
    signs: 2,
    good: 22,
    limit: 60,
    hint: "The other door is empty. A sign sends people to the doors in its direction."
  },
  %{
    name: "Three doors",
    doors: [{:right, 31.5, 34.5}, {:top, 15, 18}, {:bottom, 85, 88}],
    people: 44,
    area: {50, 10, 100, 56},
    pillars: 2,
    signs: 3,
    good: 20,
    limit: 60,
    hint: "Use the signs to share the crowd, and a pillar where the crowd is thick."
  },
  %{
    name: "The narrow door",
    doors: [{:right, 32, 34.5}, {:left, 10, 18}],
    people: 46,
    area: {58, 8, 104, 58},
    pillars: 2,
    signs: 2,
    good: 22,
    limit: 60,
    hint: "The narrow door is near, and the wide door is far. Where do two signs help most?"
  },
  %{
    name: "Full hall",
    doors: [{:right, 31, 35}, {:top, 54, 58}, {:left, 31, 35}],
    people: 46,
    area: {60, 4, 106, 50},
    pillars: 3,
    signs: 3,
    good: 22,
    limit: 60,
    hint: "Three doors, and the crowd is near one of them. Share the crowd between all the doors."
  }
]

arrows = %{left: {-1.0, 0.0}, right: {1.0, 0.0}, up: {0.0, 1.0}, down: {0.0, -1.0}}
out = %{left: {-1.0, 0.0}, right: {1.0, 0.0}, top: {0.0, 1.0}, bottom: {0.0, -1.0}}

door_point = fn
  {:right, a, b} -> {wide * 1.0, (a + b) / 2}
  {:left, a, b} -> {0.0, (a + b) / 2}
  {:top, a, b} -> {(a + b) / 2, high * 1.0}
  {:bottom, a, b} -> {(a + b) / 2, 0.0}
end

in_sign = fn {x, y}, {sx, sy, _arrow} -> abs(x - sx) <= sign and abs(y - sy) <= sign end

# The rules that are funs. They read the doors and the signs of the game
# from what the person sees.
# The walls: a person near a wall goes away from it, but in front of a door.
push = fn doors, wall, along, inside, dir, speed, v ->
  cond do
    inside >= margin -> 0.0
    Enum.any?(doors, fn {side, a, b, _, _} -> side == wall and along >= a - 0.5 and along <= b + 0.5 end) -> 0.0
    true -> dir * speed * (1 + (margin - inside) / margin) - v * 0.5
  end
end

walls = fn %{pos: {x, y}, vel: {vx, vy}, max_speed: s}, _near, %{game: %{doors: doors}} ->
  {push.(doors, :left, y, x, 1.0, s, vx) + push.(doors, :right, y, wide - x, -1.0, s, vx),
   push.(doors, :bottom, x, y, 1.0, s, vy) + push.(doors, :top, x, high - y, -1.0, s, vy)}
end

# The signs: in the zone of a sign, a person goes in the direction of its arrow.
signs = fn %{pos: pos, vel: vel, max_speed: speed}, _near, %{game: %{signs: signs}} ->
  case Enum.find(signs, &in_sign.(pos, &1)) do
    {_, _, arrow} -> :boids_vec.sub(:boids_vec.scale(arrows[arrow], speed), vel)
    nil -> {0.0, 0.0}
  end
end

# The doors: a person goes to the nearest door, to a point 3 units out
# of the hall. After a sign, it goes to the nearest door in the
# direction of the arrow.
to_door = fn %{pos: pos, state: %{hint: hint}} = boid, _near, %{game: %{doors: doors}} ->
  ahead =
    if hint == :none,
      do: doors,
      else: for({_, _, _, p, _} = d <- doors, :boids_vec.dot(:boids_vec.sub(p, pos), arrows[hint]) > 0, do: d)

  {_, target} =
    Enum.min(for {_, _, _, p, t} <- if(ahead == [], do: doors, else: ahead), do: {:boids_vec.dist(pos, p), t})

  :boids_steer.seek(boid, target)
end

waiting = [{walls, 3.0}, {:avoid, 3.0, %{lookahead: 1.0}}, {:separation, 1.0, %{radius: 2.0}}, {:wander, 0.6}]

leaving = [
  {walls, 3.0},
  {:avoid, 3.0, %{lookahead: 0.8}},
  {signs, 2.0},
  {to_door, 2.0},
  {:separation, 0.6, %{radius: 1.2}}
]

# Decide: at the alarm, a person goes out. A person that passes a sign
# keeps its arrow. In a dense crowd, a person walks slowly: this makes
# the jam at a door. A person in a crush (5 people or more at 1.5 or
# less) for 1 second is hurt: it stops, and stays on the floor.
decide = fn
  %{game: %{phase: :leaving, signs: signs}, neighbors: near, dt: dt}, %{pos: pos, state: %{mode: mode} = state} = boid
  when mode != :hurt ->
    boid = if mode == :waiting, do: :boids_boid.update(boid, %{rules: leaving}), else: boid
    hint = Enum.find_value(signs, state.hint, fn {_, _, arrow} = s -> if in_sign.(pos, s), do: arrow end)
    # The neighbors come in the order of their distance.
    close = Enum.take_while(near, &(&1.dist <= 2.0))
    crowd = Enum.count(close, &(&1.group == :people and &1.dist <= 1.5))
    crush = if crowd >= 5, do: state.crush + dt, else: max(state.crush - dt, 0.0)

    if crush >= 1.0 do
      :boids_boid.update(
        %{boid | state: %{state | mode: :hurt}},
        %{rules: [], max_speed: 0.0, vel: {0.0, 0.0}, group: :hurt, data: %{kind: :hurt}}
      )
    else
      %{
        boid
        | max_speed: max(1.0, 6.0 - 0.8 * length(close)),
          state: %{state | mode: :leaving, hint: hint, crush: crush}
      }
    end

  _seen, boid ->
    boid
end

person = fn {x0, y0, x1, y1} ->
  %{
    kind: :people,
    group: :people,
    pos: {x0 + :rand.uniform() * (x1 - x0), y0 + :rand.uniform() * (y1 - y0)},
    perception: 6,
    max_speed: 1.2,
    max_force: 30,
    rules: waiting,
    state: %{mode: :waiting, hint: :none, crush: 0.0},
    decide: decide
  }
end

# A level: its state of the game, with a plan or with no plan, and its
# people.
level = fn n, pillars, signs ->
  %{doors: doors, people: people} = Enum.at(levels, n - 1)

  %{
    number: n,
    phase: :planning,
    doors:
      for(
        {wall, a, b} = d <- doors,
        do: {wall, a, b, door_point.(d), :boids_vec.add(door_point.(d), :boids_vec.scale(out[wall], 3.0))}
      ),
    pillars: pillars,
    signs: signs,
    inside: people,
    safe: 0,
    hurt: 0,
    start: 0.0,
    time: 0.0,
    result: :none
  }
end

people = fn n ->
  %{area: area, people: count} = Enum.at(levels, n - 1)
  for _ <- 1..count, do: person.(area)
end

# The steps of the game, at each tick.
# The pillars are obstacles of the world: the rule avoid sees them at once.
put_pillars = fn world, pillars ->
  for %{id: id} <- :boids.obstacles(world), do: :boids.remove_obstacle(world, id)
  for {p, k} <- Enum.with_index(pillars, 1), do: :boids.set_obstacle(world, {:pillar, k}, p, pillar)
end

inside? = fn {x, y}, m -> x >= m and x <= wide - m and y >= m and y <= high - m end

# Plan: the keys that the person pressed now, at the pointer. A puts a
# pillar, or removes the pillar or the sign there. An arrow puts a sign.
# B sounds the alarm.
plan = fn
  %{world: world, keys: keys, pointer: pointer, time: t}, %{phase: :planning, pillars: pillars, signs: signs} = game ->
    %{pillars: most_pillars, signs: most_signs} = Enum.at(levels, game.number - 1)
    pressed = keys -- game.last
    near = for p <- pillars, pointer != :undefined, :boids_vec.dist(p, pointer) <= pillar + 1, do: p
    on_sign = for s <- signs, pointer != :undefined, in_sign.(pointer, s), do: s
    arrow = Enum.find(pressed, &Map.has_key?(arrows, &1))

    cond do
      :b in pressed ->
        %{game | phase: :leaving, start: t}

      pointer == :undefined ->
        game

      :a in pressed and near != [] ->
        put_pillars.(world, pillars -- near)
        %{game | pillars: pillars -- near}

      :a in pressed and on_sign != [] ->
        %{game | signs: signs -- on_sign}

      :a in pressed and length(pillars) < most_pillars and inside?.(pointer, pillar + 0.5) ->
        put_pillars.(world, pillars ++ [pointer])
        %{game | pillars: pillars ++ [pointer]}

      arrow != nil and length(signs) < most_signs and inside?.(pointer, 0) ->
        {x, y} = pointer
        %{game | signs: signs ++ [{x, y, arrow}]}

      true ->
        game
    end

  _tick, game ->
    game
end

# Leave: a person at a door is out of the hall, and safe. The level
# ends when no person is in the hall, or after its limit of time. The
# stars: one for all out, one for the good time, and one for no person
# hurt.
at_door? = fn
  {x, y}, {:right, a, b, _, _} -> x >= wide - 0.3 and y >= a and y <= b
  {x, y}, {:left, a, b, _, _} -> x <= 0.3 and y >= a and y <= b
  {x, y}, {:top, a, b, _, _} -> y >= high - 0.3 and x >= a and x <= b
  {x, y}, {:bottom, a, b, _, _} -> y <= 0.3 and x >= a and x <= b
end

leave = fn
  %{world: world, time: t}, %{phase: :leaving, number: n} = game ->
    %{good: good, limit: limit} = Enum.at(levels, n - 1)
    rows = :boids.snapshot(world)

    gone =
      Enum.uniq(
        for {_, a, b, p, _} = d <- game.doors,
            %{id: id, group: :people, pos: q} <- :boids.near(world, p, (b - a) / 2 + 1),
            at_door?.(q, d),
            do: id
      )

    for id <- gone, do: :boids.remove(world, id)
    groups = for %{group: group} <- rows, do: group
    inside = Enum.count(groups, &(&1 == :people)) - length(gone)
    hurt = Enum.count(groups, &(&1 == :hurt))
    time = t - game.start
    stars = 1 + if(time <= good, do: 1, else: 0) + if(hurt == 0, do: 1, else: 0)
    game = %{game | inside: inside, safe: game.safe + length(gone), hurt: hurt, time: time}

    cond do
      inside == 0 and stars == 3 ->
        %{game | phase: :done, result: {3, "3 of 3 stars. A safe and fast plan!"}}

      inside == 0 and hurt > 0 ->
        text = "#{stars} of 3 stars. #{hurt} people were hurt in the crush. Try a pillar in front of a door."
        %{game | phase: :done, result: {stars, text}}

      inside == 0 ->
        %{game | phase: :done, result: {stars, "#{stars} of 3 stars. All are safe. Can you be out in #{good} seconds?"}}

      time > limit ->
        for %{id: id, group: :people} <- rows, do: :boids.remove(world, id)
        %{game | phase: :done, result: {0, "The time is over: #{inside} people are still in the hall. Try again."}}

      true ->
        game
    end

  _tick, game ->
    game
end

# Next: after a level, B starts the next level, or the same level again
# with the same plan when the level has no star.
next = fn
  %{world: world, keys: keys}, %{phase: :done, number: n, result: {stars, _}} = game ->
    if :b in (keys -- game.last) do
      {n, pillars, signs} =
        if stars > 0 and n < length(levels), do: {n + 1, [], []}, else: {n, game.pillars, game.signs}

      for %{id: id} <- :boids.snapshot(world), do: :boids.remove(world, id)
      put_pillars.(world, pillars)
      for p <- people.(n), do: {:ok, _} = :boids.add(world, p)
      Map.merge(game, level.(n, pillars, signs))
    else
      game
    end

  _tick, game ->
    game
end

# The end: the readings, the message, the doors and the signs for the
# page, the pillars at once, and the pointer.
labels = %{left: "←", right: "→", up: "↑", down: "↓"}

door_zone = fn
  :right, a, b -> {wide - 6, a, wide, b, :cool, "Exit"}
  :left, a, b -> {0, a, 6, b, :cool, "Exit"}
  :top, a, b -> {a, high - 6, b, high, :cool, "Exit"}
  :bottom, a, b -> {a, 0, b, 6, :cool, "Exit"}
end

finish = fn %{keys: keys, pointer: pointer}, %{number: n, phase: phase, pillars: pillars, signs: signs} = game ->
  %{name: name, hint: hint, good: good} = lv = Enum.at(levels, n - 1)

  message =
    case {phase, game.result} do
      {:planning, _} ->
        "Level #{n}, #{name}. #{hint} Goal: all out in #{good} seconds, with no one hurt. B sounds the alarm."

      {:leaving, _} ->
        "The alarm sounds. The people go out."

      {:done, {0, result}} ->
        result <> " Press B to try again with this plan."

      {:done, {_, result}} ->
        result <> if(n < length(levels), do: " Press B for the next level.", else: " Press B to play this level again.")
    end

  zones =
    for({wall, a, b, _, _} <- game.doors, do: door_zone.(wall, a, b)) ++
      for {x, y, arrow} <- signs, do: {x - sign, y - sign, x + sign, y + sign, :warm, labels[arrow]}

  Map.merge(game, %{
    last: keys,
    message: message,
    zones: zones,
    marks:
      for({x, y} <- pillars, do: {x, y, :rock, pillar}) ++
        for({x, y} <- [pointer], phase == :planning, do: {x, y, :ink, 0.6}),
    readings: [
      {"Level", n},
      {"In the hall", game.inside},
      {"Safe", game.safe},
      {"Hurt", game.hurt},
      {"Time", round(game.time)},
      {"Pillars", "#{length(pillars)} of #{lv.pillars}"},
      {"Signs", "#{length(signs)} of #{lv.signs}"}
    ]
  })
end

%{
  box: {wide, high},
  ground: :floor,
  kinds: [
    %{name: :people, shape: :person, color: :cool, size: 1.1},
    %{name: :hurt, shape: :person, color: :warm, size: 1.1}
  ],
  boids: people.(1),
  keys: %{a: "Pillar", b: "Alarm"},
  game: Map.put(level.(1, [], []), :last, []),
  step: [plan, leave, next, finish]
}
