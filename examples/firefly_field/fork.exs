# Firefly Field, a fork. It is night, and groups of fireflies fly over
# the field. Each firefly has a clock, and it flashes at the end of its
# clock. A firefly that sees a neighbor flash moves its own clock a
# little forward: so the fireflies that see each other come to flash
# together. Move the lantern with the arrows, or point at the field: the
# fireflies in its light follow it. Hold A to move it fast and leave
# them. Make all the fireflies flash together, three times in a row,
# before the dawn. Change a rule or a weight, then press Run.

# The levels. A group is {{x, y}, count, factor}: the fireflies start
# near the point, and their clock is factor times 2 seconds. A group
# with a factor of 1.25 or more has slow clocks.
levels = [
  %{title: "Two groups", dawn: 90, windy: false, groups: [{{42, 46}, 6, 1.0}, {{118, 44}, 6, 1.18}]},
  %{
    title: "Three groups",
    dawn: 110,
    windy: false,
    groups: [{{30, 24}, 6, 1.0}, {{82, 70}, 6, 1.16}, {{132, 26}, 6, 0.88}]
  },
  %{title: "Wind", dawn: 110, windy: true, groups: [{{34, 66}, 6, 1.0}, {{86, 22}, 6, 0.86}, {{130, 64}, 6, 1.14}]},
  %{
    title: "Slow clocks",
    dawn: 120,
    windy: false,
    groups: [{{30, 46}, 6, 1.0}, {{80, 18}, 5, 1.3}, {{130, 60}, 6, 0.9}]
  },
  %{
    title: "Far apart",
    dawn: 150,
    windy: true,
    groups: [{{22, 18}, 5, 1.0}, {{138, 18}, 5, 1.15}, {{22, 74}, 5, 0.88}, {{138, 74}, 5, 1.28}]
  }
]

radius = 24.0
now = fn -> :erlang.monotonic_time(:millisecond) end

# The clock of a firefly, from 0 to 1, after dt seconds. Each flash of
# a neighbor multiplies it by 1.1 (5 flashes at most), but just after
# its own flash (0.2). At 1 the firefly flashes, and its clock starts
# again: {clock, flashed}.
clock = fn c, dt, period, flashes ->
  c = c + dt / period
  nudged = c * (1 + 0.1 * min(flashes, 5))

  cond do
    c >= 1.0 -> {c - 1.0, true}
    c > 0.2 and nudged >= 1.0 -> {0.0, true}
    c > 0.2 -> {nudged, false}
    true -> {c, false}
  end
end

# The new flashes of the neighbors: a flash that the firefly did not see
# before, or a recent flash (500 ms) of a firefly that it did not know.
# (In a fork, Map.get costs less than map.key or a map pattern: the
# funs that run for each neighbor use it.)
new_flashes = fn near, known, t ->
  flashes =
    for n <- near,
        Map.get(n, :group) == :fireflies,
        f = Map.get(Map.get(n, :data), :flash),
        is_integer(f),
        do: {Map.get(n, :id), f}

  new =
    Enum.count(flashes, fn {id, f} ->
      case Map.get(known, id) do
        ^f -> false
        nil -> t - f <= 500
        _ -> true
      end
    end)

  {new, Map.new(flashes)}
end

# The rules that are funs. home: back to the place where the lantern
# left the firefly. lantern: to the lantern, in its light. wind: in the
# direction of the wind (the steer flow of the library).
home = fn boid, _near, _seen ->
  h = Map.get(Map.get(boid, :state), :home)
  if :boids_vec.dist(Map.get(boid, :pos), h) > 3, do: :boids_steer.arrive(boid, h, 10), else: {0.0, 0.0}
end

lantern = fn boid, _near, seen ->
  l = Map.get(Map.get(seen, :game), :lantern)
  if :boids_vec.dist(Map.get(boid, :pos), l) <= radius, do: :boids_steer.arrive(boid, l, 8), else: {0.0, 0.0}
end

wind = fn boid, _near, seen -> :boids_steer.flow(boid, Map.get(Map.get(seen, :game), :wind)) end

# Decide: the new flashes move the clock forward, and the firefly
# flashes at the end of its clock. Its data has the time of its flash
# (the signal for its neighbors) and its light for the page. In the
# light of the lantern, its home goes with it.
# The light for the page: 10 at the flash, and 0 after 0.7 second.
light = fn
  flash, t when is_integer(flash) -> round(10 * max(0.0, 1.0 - (t - flash) / 700))
  _, _ -> 0
end

firefly = fn seen, boid ->
  s = Map.get(boid, :state)
  t = now.()
  {count, known} = new_flashes.(Map.get(seen, :neighbors), Map.get(s, :known), t)
  {c, flashed} = clock.(Map.get(s, :clock), (t - Map.get(s, :time)) / 1000, Map.get(s, :period), count)
  data = Map.get(boid, :data)
  flash = if flashed, do: t, else: Map.get(data, :flash)
  pos = Map.get(boid, :pos)
  home = if :boids_vec.dist(pos, Map.get(Map.get(seen, :game), :lantern)) <= radius, do: pos, else: Map.get(s, :home)

  %{
    boid
    | data: %{data | flash: flash, size: light.(flash, t)},
      state: %{s | clock: c, known: known, time: t, home: home}
  }
end

fireflies = fn %{groups: groups, windy: windy} ->
  for {{cx, cy}, count, f} <- groups, _ <- 1..count do
    pos = {cx + :rand.uniform() * 8 - 4, cy + :rand.uniform() * 8 - 4}
    kind = if f >= 1.25, do: :slow, else: :fireflies

    %{
      kind: kind,
      group: :fireflies,
      pos: pos,
      vel: :boids_vec.scale(:boids_vec.random_unit(2), 1.0 + :rand.uniform()),
      perception: 12,
      max_speed: 6.0,
      min_speed: 0.6,
      rules:
        [
          {:separation, 1.6, %{radius: 2.6}},
          {:cohesion, 0.7},
          {:alignment, 0.3},
          {:wander, 0.7, %{jitter: 1.5}},
          {:contain, 2.5, %{margin: 8}},
          {home, 0.6},
          {lantern, 1.6}
        ] ++ if(windy, do: [{wind, 0.6}], else: []),
      data: %{kind: kind, flash: nil, size: 0},
      state: %{
        clock: :rand.uniform(),
        period: 2.0 * f * (0.97 + :rand.uniform() * 0.06),
        known: %{},
        time: now.(),
        home: pos
      },
      decide: firefly
    }
  end
end

# A level: the lantern starts at the point of a grid that is the
# farthest from the groups.
away = fn points ->
  spots = for x <- 10..150//10, y <- 10..80//10, do: {x * 1.0, y * 1.0}
  Enum.max_by(spots, fn spot -> Enum.min(for p <- points, do: :boids_vec.dist(spot, p)) end)
end

start = fn number, time ->
  %{groups: groups} = level = Enum.at(levels, number - 1)

  Map.merge(level, %{
    level: number,
    phase: :night,
    start: time,
    time: 0,
    lantern: away.(for({p, _, _} <- groups, do: p)),
    target: nil,
    pointer: nil,
    wind: {0.0, 0.0},
    total: Enum.sum(for {_, n, _} <- groups, do: n),
    burst: nil,
    last: 0,
    best: 0,
    streak: 0,
    known: %{},
    count: length(groups),
    second: 0
  })
end

# The steps of the game, at each tick.
# Move: the lantern goes with the arrows, or to a new point of the
# pointer. An arrow stops a move to a point. A makes it fast.
move = fn %{keys: keys, pointer: pointer, dt: dt}, %{lantern: l} = game ->
  axis = fn plus, minus -> if(plus in keys, do: 1.0, else: 0.0) - if(minus in keys, do: 1.0, else: 0.0) end
  dir = {axis.(:right, :left), axis.(:up, :down)}
  speed = if :a in keys, do: 13.0, else: 5.0
  pointer = if pointer == :undefined, do: nil, else: pointer

  target =
    cond do
      dir != {0.0, 0.0} -> nil
      pointer != game.pointer and pointer != nil -> pointer
      true -> game.target
    end

  {l, target} =
    cond do
      dir != {0.0, 0.0} ->
        {:boids_vec.add(l, :boids_vec.scale(:boids_vec.normalize(dir), speed * dt)), nil}

      target == nil ->
        {l, nil}

      :boids_vec.norm(:boids_vec.sub(target, l)) <= speed * dt ->
        {target, nil}

      true ->
        {:boids_vec.add(l, :boids_vec.scale(:boids_vec.normalize(:boids_vec.sub(target, l)), speed * dt)), target}
    end

  {x, y} = l
  %{game | lantern: {min(max(x, 2.0), 158.0), min(max(y, 2.0), 88.0)}, target: target, pointer: pointer}
end

# Blow: on a level with wind, the wind turns slowly, one turn in 40 s.
blow = fn
  %{time: time}, %{windy: true} = game ->
    a = (time - game.start) / 40 * 2 * :math.pi()
    %{game | wind: {:math.cos(a), :math.sin(a)}}

  _tick, game ->
    game
end

# Flashes: the flashes that come one after the other, each 150 ms or
# less after the last one (600 ms at most in all), are one flash of the
# field. When all the fireflies flash in one flash of the field, three
# times in a row, the level is done.
same = fn first, last, t -> t <= last + 150 and t <= first + 600 end

close = fn %{burst: {_, _, ids}, total: total, phase: phase} = game ->
  size = map_size(ids)
  streak = if size >= total and total > 0, do: game.streak + 1, else: 0
  done = phase == :night and streak >= 3

  %{
    game
    | burst: nil,
      last: size,
      best: max(game.best, size),
      streak: streak,
      phase: if(done, do: :done, else: phase)
  }
end

flashes = fn %{world: world, dt: dt}, game ->
  t = now.()
  rows = :boids.snapshot(world)

  pairs = for r <- rows, f = Map.get(Map.get(r, :data), :flash), is_integer(f), do: {Map.get(r, :id), f}
  new = Enum.sort(for {id, f} <- pairs, Map.get(game.known, id) != f, do: {f, id})
  known = Map.new(pairs)

  game =
    Enum.reduce(new, %{game | known: known, total: length(rows)}, fn
      {f, id}, %{burst: {first, last, ids}} = game ->
        if same.(first, last, f),
          do: %{game | burst: {first, f, Map.put(ids, id, true)}},
          else: %{close.(game) | burst: {f, f, %{id => true}}}

      {f, id}, game ->
        %{game | burst: {f, f, %{id => true}}}
    end)

  case game.burst do
    {first, last, _} -> if same.(first, last, t - round(dt * 1000)), do: game, else: close.(game)
    nil -> game
  end
end

# Each second: the groups of fireflies that see each other (flocks).
groups = fn %{world: world, time: time}, game ->
  if floor(time) != game.second,
    do: %{game | second: floor(time), count: length(:boids.flocks(world, 12))},
    else: game
end

# The end: the dawn, the readings, the lantern and its light.
finish = fn %{time: time}, %{level: n, lantern: {x, y}} = game ->
  %{last: last, best: best, total: total, count: count, streak: streak} = game
  left = max(0, game.dawn - floor(time - game.start))
  phase = if game.phase == :night and left <= 0, do: :dawn, else: game.phase
  seconds = if phase == :night, do: floor(time - game.start), else: game.time

  message =
    case phase do
      :night ->
        "Level #{n} of #{length(levels)}: #{game.title}. The field has #{count} groups. Flashes of all, in a row: #{streak} of 3."

      :done ->
        "All #{total} fireflies flashed together, three times in a row, in #{seconds} seconds. Press B for the next level."

      :dawn ->
        "The dawn came. The best flash had #{best} of #{total} fireflies. Press B to try again."
    end

  Map.merge(%{game | phase: phase, time: seconds}, %{
    message: message,
    zones: [{x - radius, y - radius, x + radius, y + radius, :gold}],
    marks: [{x, y, :gold, 1.4}, {x, y, :wool, 0.6}],
    readings: [
      {"Level", n},
      {"Groups", count},
      {"Last flash", "#{last} of #{total}"},
      {"Best", "#{best} of #{total}"},
      {"Dawn in", "#{left} s"}
    ]
  })
end

# Next: B after the level is done starts the next level; after the
# dawn, the same level again.
next = fn
  %{world: world, keys: keys, time: time}, %{phase: phase, level: n} = game when phase != :night ->
    if :b in keys do
      for %{id: id} <- :boids.snapshot(world), do: :boids.remove(world, id)
      new = start.(if(phase == :done, do: rem(n, length(levels)) + 1, else: n), time)
      for b <- fireflies.(new), do: {:ok, _} = :boids.add(world, b)
      new
    else
      game
    end

  _tick, game ->
    game
end

first = start.(1, 0.0)

%{
  box: {160, 90},
  ground: :night,
  kinds: [
    %{name: :fireflies, shape: :firefly, color: :ink, size: 1.4},
    %{name: :slow, shape: :firefly, color: :plum, size: 1.4}
  ],
  boids: fireflies.(first),
  keys: %{a: "Fast", b: "Next level"},
  game: first,
  step: [move, blow, flashes, groups, finish, next]
}
