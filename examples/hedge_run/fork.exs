# Hedge Run, a fork. You are a mouse in a maze of hedges: eat all the
# seeds. Four cats hunt you, each in its own way. After a berry, the
# cats run from you, and you can send a cat back to its den. Run with
# the arrows. Change a rule or a weight, then press Run.

# The maze: # is a hedge, . a seed, o a berry, M the nest of the mouse,
# and T, A, P and W the dens of the tracker, the ambusher, the prowler
# and the warden. The first row of the text is the top of the world.
cell = 6.0

rows = [
  "###########################",
  "#T.......................A#",
  "#.###.#####.###.#####.###.#",
  "#o#...#...#.....#...#...#o#",
  "#.#.###.#.###.###.#.###.#.#",
  "#...#...#.........#...#...#",
  "#.###.#####.#.#.#####.###.#",
  "#.###.......#M#.......###.#",
  "#.###.#####.#.#.#####.###.#",
  "#...#...#.........#...#...#",
  "#.#.###.#.###.###.#.###.#.#",
  "#o#...#...#.....#...#...#o#",
  "#.###.#####.###.#####.###.#",
  "#W.......................P#",
  "###########################"
]

top = length(rows) - 1
hedge_rows = for row <- Enum.reverse(rows), do: for(<<c <- row>>, do: if(c == ?#, do: ?#, else: ?.))
hedges = :boids_grid.from_rows(hedge_rows, %{cell_size: cell})

cells = fn chars ->
  for {row, j} <- Enum.with_index(rows), {c, i} <- Enum.with_index(String.graphemes(row)), c in chars, do: {i, top - j}
end

center = fn {i, j} -> {(i + 0.5) * cell, (j + 0.5) * cell} end
cell_of = fn {x, y} -> {floor(x / cell), floor(y / cell)} end
open = fn c -> not :boids_grid.blocked(hedges, c) end
dirs = %{left: {-1, 0}, right: {1, 0}, up: {0, 1}, down: {0, -1}}

next = fn {i, j}, d ->
  {di, dj} = dirs[d]
  {i + di, j + dj}
end

back = %{left: :right, right: :left, up: :down, down: :up}
[nest] = cells.(["M"])
dens = %{tracker: hd(cells.(["T"])), ambusher: hd(cells.(["A"])), prowler: hd(cells.(["P"])), warden: hd(cells.(["W"]))}

# The loop of the warden, and the fields that do not move: to each den,
# and to the cells of the loop.
corners = [{1, 1}, {1, 13}, {25, 13}, {25, 1}]
loop = Enum.map(corners, center)

beat =
  for {{i0, j0}, {i1, j1}} <- Enum.zip(corners, tl(corners) ++ [hd(corners)]),
      i <- i0..i1//if(i1 < i0, do: -1, else: 1),
      j <- j0..j1//if(j1 < j0, do: -1, else: 1),
      uniq: true,
      do: {i, j}

fields =
  Map.new([
    {:beat, :boids_field.new(hedges, beat)} | for({k, d} <- dens, do: {{:den, k}, :boids_field.new(hedges, [d])})
  ])

# The mouse. Its force is a rule of its own: along the path at its
# speed, back to the middle of the path, and a stop before a hedge.
clamp = fn v, most -> max(-most, min(most, v)) end

run = fn
  _pos, nil, _speed ->
    {0.0, 0.0}

  {x, y} = pos, dir, speed ->
    c = cell_of.(pos)
    {cx, cy} = center.(c)
    {di, dj} = dirs[dir]
    along = if open.(next.(c, dir)), do: speed, else: clamp.(((cx - x) * di + (cy - y) * dj) * 6.0, speed)

    {di * along + if(di == 0, do: clamp.((cx - x) * 6.0, speed), else: 0.0),
     dj * along + if(dj == 0, do: clamp.((cy - y) * 6.0, speed), else: 0.0)}
end

legs = fn %{pos: pos, vel: vel, state: %{dir: dir}}, _near, %{dt: dt} ->
  :boids_vec.scale(:boids_vec.sub(run.(pos, dir, 13.0), vel), 1 / max(dt, 0.02))
end

# Decide: the last arrow that the person pressed. The mouse turns back
# at once, and to a side at the next crossing.
angles = %{right: 0.0, up: :math.pi() / 2, left: :math.pi(), down: -:math.pi() / 2}

turn = fn %{keys: keys, dt: dt}, %{pos: {x, y} = pos, state: %{dir: dir, want: want}} = boid ->
  want = keys |> Enum.filter(&Map.has_key?(dirs, &1)) |> List.last(want)
  c = cell_of.(pos)
  {cx, cy} = center.(c)
  off = if dir in [:left, :right], do: abs(x - cx), else: abs(y - cy)

  new =
    cond do
      want == nil or want == dir -> dir
      dir != nil and want == back[dir] -> want
      not open.(next.(c, want)) -> dir
      dir == nil or off <= max(1.8, 13.0 * dt) -> want
      true -> dir
    end

  %{boid | state: %{dir: new, want: want}, data: %{kind: :mouse, dir: new, angle: Map.get(angles, new, 0.0)}}
end

mouse = %{
  kind: :mouse,
  id: :mouse,
  group: :mouse,
  pos: center.(nest),
  perception: 1.0,
  max_speed: 13.0,
  max_force: 600,
  walkable: {:named, :hedges},
  rules: [{legs, 1.0}],
  state: %{dir: nil, want: nil},
  decide: turn
}

# The cats. The mode of a cat gives its rules and its speed.
wander = %{distance: 4.0, radius: 2.0, jitter: 3.0}
speeds = %{tracker: 11.0, ambusher: 11.0, prowler: 9.5, warden: 9.0}
smell = %{tracker: :scent, ambusher: :ahead}

rules = fn
  :scent, k ->
    {[{:flow, 4.0, %{field: {:named, smell[k]}, predict: 0.2}}], speeds[k]}

  :roam, k ->
    {[{:flow, 4.0, %{field: {:named, smell[k]}, predict: 0.2}}, {:wander, 2.0, wander}, {:walls, 1.5, %{margin: 3.0}}],
     speeds[k] * 0.8}

  :wander, k ->
    {[{:wander, 2.0, wander}, {:walls, 1.5, %{margin: 3.0}}], speeds[k]}

  :chase, _k ->
    {[{:pursue, 4.0, %{target: {:boid, :mouse}}}, {:walls, 1.0, %{margin: 3.0}}], 12.0}

  :patrol, k ->
    {[{:follow, 4.0, %{path: loop, loop: true, ahead: 4.0, predict: 0.3}}], speeds[k]}

  :back, k ->
    {[{:flow, 4.0, %{field: {:named, :beat}}}], speeds[k]}

  :flee, _k ->
    {[{:evade, 4.0, %{target: {:boid, :mouse}}}, {:wander, 1.0, wander}, {:walls, 1.5, %{margin: 3.0}}], 7.0}

  :home, k ->
    {[{:flow, 4.0, %{field: {:named, {:den, k}}}}], 20.0}
end

# A cat sees the mouse near it, with no hedge between them. With front,
# only in front of the cat, or very near.
sees = fn %{neighbors: near, grids: %{hedges: grid}}, %{pos: pos, vel: vel}, far, front ->
  case Enum.filter(near, &(&1.group == :mouse)) do
    [%{pos: at, dist: d}] when d <= far ->
      speed = :boids_vec.norm(vel)

      :boids_grid.hit(grid, pos, at) == :none and
        (not front or d < 9.0 or speed < 0.5 or :boids_vec.dot(vel, :boids_vec.sub(at, pos)) / (speed * d) >= 0.25)

    _ ->
      false
  end
end

# Decide: the mode of the cat. The game tells it when the mouse ate a
# berry (fright), and when the mouse sent it back to its den (home).
hunt = fn %{game: game, fields: fs} = seen, %{pos: pos, data: %{cat: k, mode: mode}} = boid ->
  new =
    cond do
      Map.has_key?(Map.get(game, :home, %{}), k) ->
        :home

      Map.get(game, :fright, 0) > 0 ->
        :flee

      k in [:tracker, :ambusher] ->
        field = Map.get(fs, smell[k])
        if field == nil or :boids_field.has_way(field, pos), do: :scent, else: :roam

      k == :prowler ->
        if sees.(seen, boid, 24.0, false), do: :chase, else: :wander

      sees.(seen, boid, 42.0, mode != :chase) ->
        :chase

      mode == :chase ->
        :back

      mode == :back ->
        if :boids_field.distance(fs.beat, pos) < 0.5, do: :patrol, else: :back

      true ->
        :patrol
    end

  if new == mode do
    boid
  else
    {r, speed} = rules.(new, k)
    look = Map.get(%{flee: :afraid, home: :home}, new, k)
    # The size 1 shows a cat that chases the mouse.
    size = if new == :chase, do: 1, else: 0
    :boids_boid.update(boid, %{rules: r, max_speed: speed, data: %{kind: look, cat: k, mode: new, size: size}})
  end
end

cat = fn k, mode ->
  {r, speed} = rules.(mode, k)

  %{
    kind: k,
    id: {:cat, k},
    group: :cats,
    pos: center.(dens[k]),
    perception: if(k == :warden, do: 42.0, else: 24.0),
    max_speed: speed,
    max_force: 80,
    walkable: {:named, :hedges},
    rules: r,
    data: %{kind: k, cat: k, mode: mode},
    decide: hunt
  }
end

# The steps of the game, at each tick.
# Where the mouse is: its cell and its direction, for the other steps.
where = fn %{world: world}, game ->
  {:ok, %{pos: pos, data: data}} = :boids.lookup(world, :mouse)
  %{game | mouse: cell_of.(pos), dir: Map.get(data, :dir)}
end

# The seeds and the berries for the page, made again only when they change.
marks = fn seeds, berries ->
  for({x, y} <- Enum.map(seeds, center), do: {x, y, :gold, 0.55}) ++
    for({x, y} <- Enum.map(berries, center), do: {x, y, :warm, 1.2})
end

# Eat: the mouse eats the seed or the berry of its cell.
eat = fn _tick, %{mouse: c, seeds: seeds, berries: berries} = game ->
  cond do
    c in seeds -> %{game | seeds: seeds -- [c], marks: marks.(seeds -- [c], berries)}
    c in berries -> %{game | berries: berries -- [c], fright: 6.0, marks: marks.(seeds, berries -- [c])}
    true -> game
  end
end

# The fields that move: to the cell of the mouse (the tracker), and to
# the cell 4 cells in front of it (the ambusher), each with a limit, the
# nose of its cat. A field is made again only when its goal changes.
ahead = fn
  c, _d, 0, _ahead ->
    c

  c, nil, _n, _ahead ->
    c

  c, d, n, ahead ->
    if open.(next.(c, d)) do
      ahead.(next.(c, d), d, n - 1, ahead)
    else
      case for t <- Map.keys(dirs), t != d, t != back[d], open.(next.(c, t)), do: t do
        [t] -> ahead.(next.(c, t), t, n - 1, ahead)
        _ -> c
      end
    end
end

smells = fn %{world: world}, %{mouse: c, dir: d, goals: goals} = game ->
  new = %{scent: c, ahead: ahead.(c, d, 4, ahead)}

  for {name, limit} <- [scent: 16, ahead: 12], new[name] != goals[name] do
    :boids.set_field(world, name, :boids_field.new(hedges, [new[name]], %{limit: limit}))
  end

  %{game | goals: new}
end

# A cat at the mouse: a cat that runs goes home, and another cat catches
# the mouse. After a catch, all go back to their places.
catch_mouse = fn %{world: world, time: time}, %{home: home, lives: lives, grace: grace} = game ->
  rows = :boids.snapshot(world)
  [%{pos: at}] = Enum.filter(rows, &(&1.group == :mouse))
  near = Enum.filter(rows, &(&1.group == :cats and :boids_vec.dist(&1.pos, at) <= 3.4))
  sent = for %{data: %{cat: k, mode: :flee}} <- near, into: %{}, do: {k, time + 5.0}
  caught = time >= grace and Enum.any?(near, &(&1.data.mode not in [:flee, :home]))

  if caught do
    :boids.update(world, :mouse, %{pos: center.(nest), vel: {0.0, 0.0}, state: %{dir: nil, want: nil}})
    for {k, d} <- dens, do: :boids.update(world, {:cat, k}, %{pos: center.(d), vel: {0.0, 0.0}})
    %{game | lives: lives - 1, home: %{}, fright: 0.0, grace: time + 1.0}
  else
    %{game | home: home |> Map.merge(sent) |> Map.filter(fn {_k, until} -> until > time end)}
  end
end

# The end: all the seeds, or no life. The readings for the page.
finish = fn %{world: world, dt: dt}, %{seeds: seeds, lives: lives, fright: fright} = game ->
  phase =
    cond do
      seeds == [] -> :won
      lives <= 0 -> :lost
      true -> :play
    end

  if phase != :play, do: :boids.set_time_scale(world, 0.0)

  message =
    cond do
      phase == :won -> "You ate all the seeds. The cats go hungry today."
      phase == :lost -> "The cats caught you 3 times."
      fright > 0 -> "The cats are afraid of you: catch them before the berry ends."
      true -> "Eat all the seeds of the maze."
    end

  Map.merge(%{game | fright: max(0.0, fright - dt)}, %{
    message: message,
    readings: [{"Seeds", length(seeds)}, {"Lives", lives}, {"Berry", ceil(fright)}]
  })
end

%{
  box: {27 * cell, 15 * cell},
  ground: :grass,
  grids: %{hedges: hedges},
  fields: fields,
  paths: [loop],
  kinds: [
    %{name: :mouse, shape: :mouse, color: :fur, size: 2.8},
    %{name: :tracker, shape: :cat, color: :warm, size: 3.8},
    %{name: :ambusher, shape: :cat, color: :plum, size: 3.8},
    %{name: :prowler, shape: :cat, color: :gold, size: 3.8},
    %{name: :warden, shape: :cat, color: :cool, size: 3.8},
    %{name: :afraid, shape: :cat, color: :rock, size: 3.6},
    %{name: :home, shape: :cat, color: :rock, size: 3.2}
  ],
  boids: [mouse, cat.(:tracker, :scent), cat.(:ambusher, :scent), cat.(:prowler, :wander), cat.(:warden, :back)],
  game: %{
    seeds: cells.(["."]),
    berries: cells.(["o"]),
    marks: marks.(cells.(["."]), cells.(["o"])),
    lives: 3,
    fright: 0.0,
    home: %{},
    grace: 0.0,
    mouse: nest,
    dir: nil,
    goals: %{}
  },
  step: [where, eat, smells, catch_mouse, finish]
}
