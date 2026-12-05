# Flock Lab, a fork. Puzzles for young programmers: the program of each
# level is a list of blocks, and each block is a rule of the sheep (or
# of the dog). Change a program, or a level, then press Run. Left and
# Right: choose a level. A: start the level that you chose. B: show the
# program, or the goal again.

# The level at the start.
first = 1

# The levels. A program is a list of blocks {name, strength}: the
# strength (1 to 5) is the weight of the rule, and the first block is
# the first rule. The block {:sees, group, blocks} gives other blocks
# while a sheep sees that group. These programs win with 3 stars:
# finish in good seconds, with blocks blocks or fewer.
levels = {
  %{
    title: "First steps",
    goal: "Bring all the sheep to the pen.",
    program: [{:flag, 3}],
    sheep: 8,
    start: {6, 12, 30, 78},
    pens: [{136, 28, 158, 62}],
    time: 35,
    good: 22,
    blocks: 1,
    need: 8
  },
  %{
    title: "Strong and weak",
    goal: "Bring all the sheep to the pen, against the wind.",
    program: [{:flag, 5}],
    sheep: 8,
    start: {6, 30, 50, 82},
    pens: [{136, 50, 158, 84}],
    wind: 1.5,
    time: 35,
    good: 25,
    blocks: 1,
    need: 8
  },
  %{
    title: "Two teams",
    goal: "Bring each team to its pen, with 3 bumps or fewer.",
    program: [{:flag, 3}, {:space, 3}],
    sheep: 14,
    teams: true,
    start: {8, 30, 30, 60},
    pens: [{136, 25, 158, 65}, {2, 25, 24, 65}],
    time: 35,
    good: 26,
    blocks: 2,
    need: 14,
    bumps: 3
  },
  %{
    title: "One flock",
    goal: "Make one flock, for 3 seconds.",
    program: [{:friends, 3}, {:wander, 2}],
    sheep: 16,
    start: {30, 130, 15, 75},
    pens: [],
    perception: 40,
    time: 40,
    good: 20,
    blocks: 2,
    flock: 3
  },
  %{
    title: "First things first",
    goal: "Bring 8 of 10 sheep to the pen. A sheep that goes into a rock is lost.",
    program: [{:rocks, 5}, {:flag, 3}],
    sheep: 10,
    start: {6, 26, 25, 65},
    pens: [{136, 28, 158, 62}],
    rocks: [{60, 45, 9}, {88, 30, 7}, {88, 60, 7}, {112, 45, 7}],
    combine: :priority,
    time: 40,
    good: 26,
    blocks: 2,
    need: 8
  },
  %{
    title: "When",
    goal: "Bring 7 of 8 sheep to the pen. The wolf catches the sheep that it touches.",
    program: [{:flag, 3}, {:sees, :wolf, [{:wolf, 5}]}],
    sheep: 8,
    start: {6, 26, 25, 65},
    pens: [{136, 28, 158, 62}],
    wolf: {80, 45},
    perception: 18,
    time: 40,
    good: 34,
    blocks: 3,
    need: 7
  },
  %{
    title: "Follow the leader",
    goal: "Bring 8 of 10 sheep to the pen, past the rocks.",
    program: [{:leader, 4}],
    sheep: 9,
    leader: true,
    start: {6, 24, 35, 55},
    pens: [{136, 28, 158, 62}],
    rocks: [{70, 21, 10}, {70, 71, 10}, {104, 38, 8}],
    path: [{40, 46}, {70, 46}, {88, 50}, {104, 60}, {124, 52}, {147, 45}],
    time: 40,
    good: 28,
    blocks: 2,
    need: 8
  },
  %{
    title: "The dog",
    goal: "Bring 8 of 10 sheep to the pen. The program is for the dog.",
    program: [{:behind, 3}],
    sheep: 10,
    dog: {8, 45},
    perception: 20,
    start: {40, 70, 25, 65},
    pens: [{122, 15, 158, 75}],
    time: 45,
    good: 28,
    blocks: 1,
    need: 8
  }
}

center = fn {x0, y0, x1, y1} -> {(x0 + x1) / 2, (y0 + y1) / 2} end

unpenned = fn rows ->
  for r <- rows, Map.get(r, :group) == :sheep, Map.get(Map.get(r, :data), :kind) != :penned, do: r
end

# The block :behind of the dog is a rule that is a fun: go to a point
# behind the sheep that the dog sees, on the side away from the pen (the
# state of the dog).
behind = fn dog, near, _seen ->
  case for(n <- unpenned.(near), do: Map.get(n, :pos)) do
    [] ->
      {0.0, 0.0}

    points ->
      sum = Enum.reduce(points, {0.0, 0.0}, fn p, sum -> :boids_vec.add(p, sum) end)
      middle = :boids_vec.scale(sum, 1 / length(points))
      away = :boids_vec.normalize(:boids_vec.sub(middle, Map.get(dog, :state)))
      :boids_steer.arrive(dog, :boids_vec.add(middle, :boids_vec.scale(away, 5)), 4)
  end
end

# The blocks: each one is a rule of the library. Flag (and pen, for the
# dog) is the center of the pen of the sheep.
block = fn
  :flag, s, flag -> {:seek, s, %{target: flag}}
  :friends, s, _ -> {:cohesion, s, %{}}
  :space, s, _ -> {:separation, s, %{radius: 5}}
  :align, s, _ -> {:alignment, s, %{}}
  :rocks, s, _ -> {:avoid, s, %{lookahead: 1.5}}
  :wolf, s, _ -> {:flee, s, %{target: {:group, :wolf}}}
  :leader, s, _ -> {:leader, s, %{target: {:related, :follows}, distance: 3}}
  :wander, s, _ -> {:wander, s, %{}}
  :sheep, s, _ -> {:pursue, s, %{target: {:group, :sheep}}}
  :behind, s, _ -> {behind, s, %{}}
  :pen, s, flag -> {:seek, s, %{target: flag}}
end

# The rules of a program: first the rules of the level (the fence, and
# the wind of level 2), then a rule for each block. The second part is
# the rules of each block :sees.
fixed = fn
  %{wind: wind} -> [{:contain, 3, %{margin: 4}}, {:flow, wind, %{field: {0, -1}}}]
  _ -> [{:contain, 3, %{margin: 4}}]
end

rules = fn l, program, flag ->
  {fixed.(l) ++ for({name, s} <- program, do: block.(name, s, flag)),
   for({:sees, group, inner} <- program, do: {group, fixed.(l) ++ for({name, s} <- inner, do: block.(name, s, flag))})}
end

size = fn program ->
  for b <- program, reduce: 0 do
    n ->
      case b do
        {:sees, _, inner} -> n + 1 + length(inner)
        _ -> n + 1
      end
  end
end

# Decide: a sheep in its pen stays in the pen. While a sheep sees the
# group of a block :sees, it has the rules of that block. Its state is
# {mode, rules, sees, pen}.
sheep = fn seen, boid ->
  case Map.get(boid, :state) do
    :penned ->
      boid

    {mode, main, sees, pen} ->
      {x, y} = Map.get(boid, :pos)

      case pen do
        {x0, y0, x1, y1} when x >= x0 and x <= x1 and y >= y0 and y <= y1 ->
          :boids_boid.update(boid, %{
            rules: [{:contain, 5, %{bounds: {{x0, y0}, {x1, y1}}, margin: 1.5}}, {:separation, 1, %{radius: 2}}],
            max_speed: 3,
            combine: :sum,
            state: :penned,
            data: %{kind: :penned}
          })

        _ ->
          {mode1, rules1} =
            case for({g, _} = s <- sees, g in for(n <- Map.get(seen, :neighbors), do: Map.get(n, :group)), do: s) do
              [s | _] -> s
              [] -> {:main, main}
            end

          if mode1 == mode, do: boid, else: :boids_boid.update(boid, %{rules: rules1, state: {mode1, main, sees, pen}})
      end
  end
end

# The sheep of level 8 run from the dog, and stay together.
herd = fn l ->
  [{:flee, 4, %{target: {:group, :dog}, radius: 20}} | fixed.(l)] ++
    [{:separation, 2, %{radius: 3}}, {:cohesion, 3, %{}}, {:alignment, 1, %{}}]
end

# Sheep k of a try. In level 3, the brown team starts at the other side.
ewe = fn %{start: {x0, x1, y0, y1}, pens: pens, program: program} = l, attempt, k ->
  team = if Map.has_key?(l, :teams), do: rem(k, 2), else: 0
  pen = if pens == [], do: :none, else: Enum.at(pens, team)
  flag = if pen == :none, do: {80, 45}, else: center.(pen)
  {main, sees} = if Map.has_key?(l, :dog), do: {herd.(l), []}, else: rules.(l, program, flag)
  x = x0 + :rand.uniform() * (x1 - x0)

  %{
    id: {:sheep, attempt, k},
    group: :sheep,
    kind: elem({:sheep, :brown}, team),
    max_speed: 8,
    rules: main,
    pos: {abs(160 * team - x), y0 + :rand.uniform() * (y1 - y0)},
    perception: Map.get(l, :perception, 10),
    combine: Map.get(l, :combine, :sum),
    state: {:main, main, sees, pen},
    decide: sheep
  }
end

# The wolf of level 6 wanders in the middle, and hunts a sheep that it
# sees. After a catch, it rests 1 second (the game tells it).
middle = {:contain, 4, %{bounds: {{50, 12}, {110, 78}}, margin: 6}}

wolf = fn seen, boid ->
  game = Map.get(seen, :game)
  hunts = Map.get(game, :time) >= Map.get(game, :rest) and unpenned.(Map.get(seen, :neighbors)) != []
  mode = if hunts, do: :hunts, else: :rests

  case Map.get(boid, :state) do
    ^mode ->
      boid

    _ ->
      moves =
        if hunts,
          do: [middle, {:pursue, 1.5, %{target: {:group, :sheep}}}],
          else: [middle, {:wander, 1}, {:cruise, 0.5, %{speed: 4.0}}]

      :boids_boid.update(boid, %{state: mode, rules: moves})
  end
end

# The boids of level n: the sheep, the leader of level 7 (it follows the
# path; each sheep has the relation :follows to it), the wolf of level 6,
# and the dog of level 8, with the program.
boids = fn n, attempt ->
  %{sheep: count, pens: pens, program: program} = l = elem(levels, n - 1)
  flock = for k <- 1..count, do: ewe.(l, attempt, k)

  leader =
    for p <- [Map.get(l, :path)], p != nil do
      %{
        id: {:leader, attempt},
        group: :sheep,
        kind: :leader,
        pos: {14, 45},
        max_speed: 6,
        rules: [hd(fixed.(l)), {:avoid, 4, %{lookahead: 1.5}}, {:follow, 2, %{path: p}}],
        state: {:main, [], [], hd(pens)},
        decide: sheep
      }
    end

  wolves =
    for p <- [Map.get(l, :wolf)], p != nil do
      %{
        id: {:wolf, attempt},
        group: :wolf,
        kind: :wolf,
        pos: p,
        perception: 16,
        max_speed: 11,
        combine: :priority,
        rules: [middle],
        state: :none,
        decide: wolf
      }
    end

  dog =
    for p <- [Map.get(l, :dog)], p != nil do
      flag = center.(hd(pens))

      %{
        group: :dog,
        kind: :dog,
        pos: p,
        max_speed: 12,
        perception: 90,
        state: flag,
        rules: elem(rules.(l, program, flag), 0)
      }
    end

  {flock ++ leader ++ wolves ++ dog, for(s <- flock, leader != [], do: {s.id, :follows, {:leader, attempt}})}
end

# The game of a try of level n at the time t, and the pens and the path
# for the page.
new_try = fn n, attempt, t ->
  %{sheep: count, pens: pens} = l = elem(levels, n - 1)
  names = [{:cool, "Pen"}, {:warm, "Brown pen"}]

  %{
    level: n,
    attempt: attempt,
    start: t,
    time: t,
    seconds: 0.0,
    result: :running,
    stars: 0,
    penned: 0,
    lost: 0,
    bumps: 0,
    close: [],
    flocks: 0,
    together: nil,
    rest: 0.0,
    was: [],
    shown: nil,
    code: false,
    chosen: n,
    total: count + if(Map.has_key?(l, :leader), do: 1, else: 0),
    others: length(for k <- [:wolf, :dog], Map.has_key?(l, k), do: k),
    zones: for({{x0, y0, x1, y1}, {color, label}} <- Enum.zip(pens, names), do: {x0, y0, x1, y1, color, label}),
    marks: for({x, y} <- Map.get(l, :path, []), do: {x, y, :cool, 0.6})
  }
end

# The steps of the game, at each tick.
# What the sheep did: in the pen, lost (in a rock, or caught by the
# wolf), the bumps of level 3 (two sheep nearer than 1: a pair that stays
# near is one bump), and the flocks of level 4.
watch = fn
  %{world: w, time: t}, %{result: :running} = g ->
    l = elem(levels, Map.get(g, :level) - 1)
    rows = :boids.snapshot(w)

    in_rock =
      for {x, y, radius} <- Map.get(l, :rocks, []), r <- unpenned.(:boids.near(w, {x, y}, radius)), do: Map.get(r, :id)

    caught =
      with true <- t >= Map.get(g, :rest), {:ok, %{pos: p}} <- :boids.lookup(w, {:wolf, Map.get(g, :attempt)}) do
        for r <- Enum.take(unpenned.(:boids.near(w, p, 2.0)), 1), do: Map.get(r, :id)
      else
        _ -> []
      end

    for id <- in_rock ++ caught, do: :boids.remove(w, id)

    close =
      if Map.has_key?(l, :bumps) do
        for r <- unpenned.(rows),
            a = Map.get(r, :id),
            o <- unpenned.(:boids.near(w, Map.get(r, :pos), 1.0)),
            b = Map.get(o, :id),
            a < b,
            do: {a, b}
      else
        []
      end

    flocks = if Map.has_key?(l, :flock), do: length(:boids.flocks(w, 14)), else: 0
    kinds = for r <- rows, do: Map.get(Map.get(r, :data), :kind)

    %{
      g
      | time: t,
        seconds: t - Map.get(g, :start),
        close: close,
        flocks: flocks,
        penned: length(for :penned <- kinds, do: 1),
        lost: Map.get(g, :total) + Map.get(g, :others) - length(rows) + length(in_rock ++ caught),
        bumps: Map.get(g, :bumps) + length(close -- Map.get(g, :close)),
        rest: if(caught == [], do: Map.get(g, :rest), else: t + 1.0),
        together: if(flocks == 1, do: Map.get(g, :together) || t, else: nil)
    }

  _tick, g ->
    g
end

# The result: a win, with its stars (1, one more for good seconds, and
# one more for blocks blocks or fewer), or a loss with a reason. Then the
# time of the world stops.
judge = fn
  %{world: w, time: t}, %{result: :running} = g ->
    l = elem(levels, Map.get(g, :level) - 1)
    seconds = Map.get(g, :seconds)
    need = Map.get(l, :need, 0)
    penned = Map.get(g, :penned)
    together = Map.get(g, :together)

    over =
      cond do
        Map.get(g, :bumps) > Map.get(l, :bumps, 1000) -> "Too many bumps. Try a block that keeps the sheep apart."
        need > 0 and penned >= need -> :won
        together != nil and t - together >= Map.get(l, :flock, 0) -> :won
        Map.get(g, :total) - Map.get(g, :lost) < need -> "Too many sheep are lost. Look at your blocks again."
        seconds < Map.get(l, :time) -> :running
        need == 0 -> "Time is up. The sheep are not one flock yet."
        true -> "Time is up. #{penned} of #{need} sheep are in the pen."
      end

    case over do
      :running ->
        g

      :won ->
        :boids.set_time_scale(w, 0.0)
        stars = 1 + length(for true <- [seconds <= l.good, size.(l.program) <= l.blocks], do: 1)
        %{g | result: :won, code: false, chosen: rem(g.level, 8) + 1, stars: stars}

      reason ->
        :boids.set_time_scale(w, 0.0)
        %{g | result: reason, code: false}
    end

  _tick, g ->
    g
end

# Left and Right: choose the level before or after. A: start the level
# that you chose: a new try clears the world, then adds the rocks and the
# boids. B: show the program in the message, or the goal again.
begin = fn w, n, t, attempt ->
  for r <- :boids.snapshot(w), do: :boids.remove(w, Map.get(r, :id))
  for %{id: id} <- :boids.obstacles(w), do: :boids.remove_obstacle(w, id)
  rocks = Map.get(elem(levels, n - 1), :rocks, [])
  for {{x, y, r}, k} <- Enum.with_index(rocks), do: :boids.set_obstacle(w, {:rock, k}, {x, y}, r)
  {list, follows} = boids.(n, attempt)
  for b <- list, do: {:ok, _} = :boids.add(w, b)
  for {from, :follows, to} <- follows, do: :boids.relate(w, from, :follows, to)
  :boids.set_time_scale(w, 1.0)
  new_try.(n, attempt, t)
end

press = fn %{world: w, time: t}, %{chosen: c, attempt: a} = g, pressed ->
  case for(k <- [:left, :right, :a, :b], k in pressed, do: k) do
    [:left | _] -> %{g | chosen: rem(c + 6, 8) + 1, code: false}
    [:right | _] -> %{g | chosen: rem(c, 8) + 1, code: false}
    [:a | _] -> begin.(w, c, t, a + 1)
    [:b | _] -> %{g | code: not g.code}
    [] -> g
  end
end

keys = fn tick, g ->
  down = Map.get(tick, :keys)
  was = Map.get(g, :was)
  if down == was, do: g, else: %{press.(tick, g, down -- was) | was: down}
end

# The program as text: "flag 3, when I see a wolf (wolf 5)".
plain = fn blocks -> :lists.join(", ", for({name, s} <- blocks, do: "#{name} #{s}")) end

words = fn program ->
  parts =
    for b <- program do
      case b do
        {:sees, group, inner} -> ["when I see a #{group} (", plain.(inner), ")"]
        _ -> plain.([b])
      end
    end

  :lists.join(", ", parts)
end

# The message of the program, of the level that you chose, or of the
# result. After a win, the next level is the chosen level.
goal = fn n ->
  l = elem(levels, n - 1)
  "Level #{n}: #{l.title}. #{l.goal}"
end

say = fn
  %{level: n}, true ->
    l = elem(levels, n - 1)
    blocks = "Number of blocks: #{size.(l.program)}. With #{l.blocks} or fewer, you get a star. B: the goal."
    ["The program of level #{n}: ", words.(l.program), ". ", blocks]

  %{level: n, result: result, chosen: c} = g, false ->
    l = elem(levels, n - 1)

    case {result, c} do
      {:running, ^n} ->
        [goal.(n), " Left, Right: choose a level. A: start again. B: the program."]

      {:won, _} when c == rem(n, 8) + 1 ->
        fast = if g.seconds > l.good, do: "Try to finish in #{l.good} seconds. ", else: ""
        short = if size.(l.program) > l.blocks, do: "Use fewer blocks. ", else: ""
        ["#{g.stars} of 3 stars. ", fast, short, "A: the next level. Left: this level again."]

      {:won, _} ->
        [goal.(c), " A: start this level."]

      {_, ^n} ->
        [result, " Change the program, then press Run. A: start again."]

      _ ->
        [goal.(c), " A: start this level."]
    end
end

# The page: the readings, and the message when it changes.
labels = ["Level", "Time", "In the pen", "Lost", "Bumps", "Flocks", "Stars"]

view = fn _tick, %{level: n, result: result, code: code, chosen: c} = g ->
  g =
    if {n, result, code, c} == Map.get(g, :shown),
      do: g,
      else: Map.merge(g, %{shown: {n, result, code, c}, message: :erlang.iolist_to_binary(say.(g, code))})

  values = [n, trunc(Map.get(g, :seconds)) | for(k <- [:penned, :lost, :bumps, :flocks, :stars], do: Map.get(g, k))]
  Map.put(g, :readings, Enum.zip(labels, values))
end

{flock, follows} = boids.(first, 0)

%{
  box: {160, 90},
  ground: :grass,
  kinds: [
    %{name: :sheep, shape: :sheep, color: :wool, size: 1.8},
    %{name: :penned, shape: :sheep, color: :gold, size: 1.8},
    %{name: :brown, shape: :sheep, color: :fur, size: 1.8},
    %{name: :leader, shape: :sheep, color: :plum, size: 2.0},
    %{name: :wolf, shape: :wolf, color: :rock, size: 2.6},
    %{name: :dog, shape: :dog, color: :fur, size: 2.2}
  ],
  obstacles: Map.get(elem(levels, first - 1), :rocks, []),
  boids: flock,
  relations: follows,
  keys: %{a: "Start", b: "Program"},
  game: new_try.(first, 0, 0.0),
  step: [watch, judge, keys, view]
}
