# Caterpillar Drop, a fork. A caterpillar crawls down through a garden
# of stones and leaves to your bed. Walk in the bed with the arrows, and
# hold A to spray drops of water up at the caterpillar. A hit removes a
# segment and cuts the caterpillar in two: each part crawls on with a
# head of its own. Push B for the next garden. Change a rule or a
# weight, then press Run.

# The garden: the box of the segments. The bed of the gardener is at
# the bottom of the garden.
garden = {{2.0, 3.0}, {158.0, 88.0}}
bed = {{3.0, 2.0}, {157.0, 20.0}}

# The gardens: the speed of the heads, the chains ({length, side,
# row}), the stones and the leaves ({x, y, radius}).
gardens = [
  {"Lettuce bed", 20.0, [{10, :left, 0}], [{30, 70, 2.5}, {118, 56, 3}, {66, 42, 2.5}, {136, 35, 2.5}],
   [{92, 77, 3.5}, {46, 56, 3.5}, {100, 31, 3}, {22, 35, 3}]},
  {"Bean rows", 21.0, [{12, :right, 0}], [{40, 74, 2.5}, {120, 74, 2.5}, {80, 46, 2.5}, {40, 32, 2.5}, {120, 32, 2.5}],
   [{80, 67, 3}, {40, 53, 3}, {120, 53, 3}, {80, 28, 3}, {140, 63, 3}]},
  {"Herb spiral", 22.0, [{14, :left, 0}], [{80, 52, 4}, {94, 60, 2.5}, {66, 44, 2.5}, {98, 40, 2.5}, {58, 66, 2.5}],
   [{80, 72, 3.5}, {108, 50, 3}, {52, 52, 3}, {78, 33, 3.5}, {24, 70, 3}, {136, 34, 3}]},
  {"Cabbage patch", 23.0, [{16, :right, 0}], [{20, 60, 3}, {140, 44, 3}, {100, 77, 2.5}],
   [{40, 70, 4}, {80, 70, 4}, {120, 66, 4}, {60, 52, 4}, {100, 50, 4}, {40, 34, 4}, {80, 33, 4}, {120, 30, 4}]},
  {"Old orchard", 24.0, [{12, :left, 0}, {10, :right, 1}],
   [{18, 62, 3}, {142, 62, 3}, {62, 48, 2.5}, {98, 48, 2.5}, {80, 30, 3}],
   [{40, 72, 3.5}, {120, 72, 3.5}, {80, 60, 4}, {36, 34, 3.5}, {124, 34, 3.5}, {80, 77, 3}]}
]

# The rows of a head: the top row is at 84, and each row is 7 lower. A
# head goes down to the row at 7, then up to the row at 21 (the top of
# the bed), then down again.
row = fn y -> min(max(84.0 - round((84.0 - y) / 7.0) * 7.0, 7.0), 84.0) end

next_row = fn
  r, -1 when r - 7.0 < 6.99 -> {r + 7.0, 1}
  r, 1 when r + 7.0 > 21.01 -> {r - 7.0, -1}
  r, way -> {r + way * 7.0, way}
end

# A head turns at 7 from a side of the garden, or at a stone or a leaf
# just in front of it.
turn = fn {x, y}, dir, obstacles ->
  (dir > 0 and x >= 151.0) or (dir < 0 and x <= 9.0) or
    Enum.any?(obstacles, fn %{pos: {ox, oy}, radius: r} ->
      ahead = (ox - x) * dir
      ahead > 0 and ahead - r < 2.5 and abs(oy - y) < r + 1.3
    end)
end

# The rule of a head is a fun: a force to the velocity across its row,
# in its direction, and to the height of its row.
crawl = fn %{pos: {_, y}, vel: v, state: %{dir: dir, row: r, speed: s}}, _near, _seen ->
  :boids_vec.scale(:boids_vec.sub({dir * s, min(max((r - y) * 3.0, -s), s)}, v), 5.0)
end

# A head crawls, avoid moves it around the stones and the leaves, and
# contain keeps it in the garden.
head = fn speed ->
  %{
    max_speed: speed * 1.15,
    rules: [
      {:avoid, 4.0, %{lookahead: 0.5, clearance: 1.2}},
      {:contain, 3.0, %{bounds: garden, margin: 2.0}},
      {crawl, 1.0},
      {:separation, 1.0, %{radius: 1.6, groups: [:segments]}}
    ]
  }
end

# A body segment has the relation follows to the segment before it. The
# rule leader with the target {related, follows} keeps it behind that
# segment: it does not know the chain, only its leader.
body = fn speed ->
  %{
    max_speed: speed * 1.8,
    rules: [
      {:avoid, 3.0, %{lookahead: 0.4, clearance: 1.0}},
      {:contain, 3.0, %{bounds: garden, margin: 1.0}},
      {:leader, 10.0, %{target: {:related, :follows}, distance: 2.0, slow_radius: speed * 0.15}},
      {:separation, 1.0, %{radius: 1.5, groups: [:segments]}}
    ]
  }
end

# Decide: a head turns at a side or at an obstacle, and goes to the next
# row. A body segment with no leader (a drop hit the segment before it)
# becomes a head, with the rules of a head.
decide = fn %{related: related} = seen,
            %{id: id, pos: {_, y} = pos, vel: {vx, _}, data: %{kind: kind}, state: %{linked: linked} = s} = boid ->
  case {kind, related.(id, :follows)} do
    {:heads, _} ->
      if turn.(pos, s.dir, Map.get(seen, :obstacles, [])) do
        {r, way} = next_row.(s.row, s.way)
        %{boid | state: %{s | dir: -s.dir, row: r, way: way}}
      else
        boid
      end

    {_, [_ | _]} when not linked ->
      %{boid | state: %{s | linked: true}}

    {_, []} when linked ->
      boid = :boids_boid.update(boid, head.(s.speed))
      %{boid | data: %{kind: :heads}, state: %{s | dir: if(vx < 0, do: -1, else: 1), row: row.(y), way: -1}}

    _ ->
      boid
  end
end

segment = fn id, {_, y} = pos, dir, kind, speed ->
  Map.merge(
    %{
      id: id,
      group: :segments,
      pos: pos,
      vel: {dir * speed, 0.0},
      perception: 6,
      max_force: 600,
      data: %{kind: kind},
      decide: decide,
      state: %{dir: dir, row: row.(y), way: -1, speed: speed, linked: false}
    },
    if(kind == :heads, do: head.(speed), else: body.(speed))
  )
end

# A chain lies along its row, with its tail at its side. The result is
# the boids (the head first) and their relations.
chain = fn round, c, count, side, row0, speed ->
  {from, dir} = if side == :left, do: {4.0, 1}, else: {156.0, -1}
  id = fn n -> {:seg, round, c, n} end

  {for(
     n <- 0..(count - 1)//1,
     do:
       segment.(
         id.(n),
         {from + dir * (count - 1 - n) * 2.8, 84.0 - row0 * 7.0},
         dir,
         if(n == 0, do: :heads, else: :segments),
         speed
       )
   ), for(n <- 1..(count - 1)//1, do: {id.(n), :follows, id.(n - 1)})}
end

# A drop flies up in a line. Its decide looks along its way for this
# step: a segment near that way is its hit, and a stone or a leaf on
# that way stops it. The game removes the drop and the segment.
pass = fn o, path ->
  case :boids_vec.dot(path, path) do
    l when l > 0 -> :boids_vec.dist(o, :boids_vec.scale(path, min(max(:boids_vec.dot(o, path) / l, 0.0), 1.0)))
    _ -> :boids_vec.norm(o)
  end
end

aim = fn %{neighbors: near, dt: dt} = seen, %{pos: p, vel: v, data: d} = boid ->
  path = :boids_vec.scale(v, dt)

  hit =
    case for(%{group: :segments, id: id, offset: o} <- near, pass.(o, path) <= 2.0, do: id) do
      [id | _] ->
        id

      [] ->
        blocked =
          Enum.any?(Map.get(seen, :obstacles, []), fn %{pos: at, radius: r} ->
            pass.(:boids_vec.sub(at, p), path) <= r
          end)

        if blocked, do: :stone, else: :none
    end

  %{boid | data: %{d | hit: hit}}
end

drop = fn pos ->
  %{
    group: :drops,
    pos: pos,
    vel: {0.0, 70.0},
    min_speed: 70,
    max_speed: 70,
    perception: 9,
    rules: [],
    data: %{kind: :drops, hit: :none},
    decide: aim
  }
end

# The gardener. Its force is a rule of its own, a fun that reads the
# keys, and contain keeps it in the bed. It blinks (size 1) while it is
# safe after a bite.
walk = fn %{vel: v}, _near, %{keys: keys, game: game} ->
  k = fn key -> if game.state == :playing and key in keys, do: 1.0, else: 0.0 end

  :boids_vec.scale(
    :boids_vec.sub(:boids_vec.scale(:boids_vec.normalize({k.(:right) - k.(:left), k.(:up) - k.(:down)}), 24.0), v),
    8.0
  )
end

gardener = %{
  id: :gardener,
  group: :gardener,
  pos: {80.0, 6.0},
  perception: 0,
  max_speed: 24,
  max_force: 300,
  rules: [{walk, 1.0}, {:contain, 2.0, %{bounds: bed, margin: 1.0}}],
  data: %{kind: :gardener, angle: :math.pi() / 2, size: 0},
  decide: fn %{game: game}, %{data: d} = boid ->
    %{boid | data: %{d | size: if(game.time < game.safe, do: 1, else: 0)}}
  end,
  act: fn %{pos: {x, y}} = boid -> %{boid | pos: {min(max(x, 3.0), 157.0), min(max(y, 2.0), 20.0)}} end
}

# The steps of the game, at each tick.
# Look: the time, and the boids for the other steps.
look = fn %{world: world, time: time}, game -> Map.merge(game, %{time: time, boids: :boids.snapshot(world)}) end

# Start a chain while the game runs: add its boids, then relate them.
start = fn world, round, c, {count, side, row0}, speed ->
  {boids, links} = chain.(round, c, count, side, row0, speed)
  for b <- boids, do: {:ok, _} = :boids.add(world, b)
  for {from, label, to} <- links, do: :boids.relate(world, from, label, to)
end

# Start a garden: its stones and leaves are the obstacles, and its
# chains crawl in at the top.
plant = fn world, n, game ->
  {_, speed, chains, stones, leaves} = Enum.at(gardens, n - 1)
  for %{id: id, group: g} <- :boids.snapshot(world), g != :gardener, do: :boids.remove(world, id)
  for %{id: id} <- :boids.obstacles(world), do: :boids.remove_obstacle(world, id)
  for {{x, y, r}, k} <- Enum.with_index(stones ++ leaves, 1), do: :boids.set_obstacle(world, {:rock, k}, {x, y}, r)
  for {one, c} <- Enum.with_index(chains, 1), do: start.(world, game.round + 1, c, one, speed)

  %{
    game
    | number: n,
      state: :playing,
      round: game.round + 1,
      speed: speed,
      leaves: leaves,
      left: Enum.sum(for {count, _, _} <- chains, do: count)
  }
end

# Spray: a drop each 0.25 seconds while you hold A.
spray = fn
  %{world: world, keys: keys, time: time}, %{state: :playing, boids: boids} = game ->
    if :a in keys and time >= game.reload do
      [p] = for %{id: :gardener, pos: p} <- boids, do: p
      {:ok, _} = :boids.add(world, drop.(:boids_vec.add(p, {0.0, 2.0})))
      %{game | reload: time + 0.25}
    else
      game
    end

  _tick, game ->
    game
end

# Hits: a drop that hit a segment removes it: 10 points, or 50 for a
# head. A drop that hit a stone or a leaf, or that left the garden,
# goes. With no segment left, the garden is clear (or the game is won
# after the last garden).
hits = fn %{world: world, time: time}, %{boids: boids} = game ->
  alive = for %{id: id, group: :segments, data: %{kind: k}} <- boids, into: %{}, do: {id, k}

  {game, _} =
    for %{group: :drops, id: id, pos: {x, y}, data: %{hit: hit}} <- boids, reduce: {game, alive} do
      {game, alive} ->
        case alive do
          %{^hit => kind} ->
            :boids.remove(world, id)
            :boids.remove(world, hit)
            {points, color} = if kind == :heads, do: {50, :plum}, else: {10, :leaf}
            pops = [{x, y, color, time} | game.pops]
            {%{game | score: game.score + points, left: game.left - 1, pops: pops}, Map.delete(alive, hit)}

          _ when hit == :stone ->
            :boids.remove(world, id)
            {%{game | pops: [{x, y, :cool, time} | game.pops]}, alive}

          _ when y >= 89 ->
            :boids.remove(world, id)
            {game, alive}

          _ ->
            {game, alive}
        end
    end

  if game.state == :playing and game.left <= 0,
    do: %{game | state: if(game.number >= length(gardens), do: :won, else: :clear)},
    else: game
end

# Bite: a head that touches the gardener (2.6 or less) takes one of the
# lives. The rest of the caterpillar climbs back to the top as one
# chain, or the game is lost. The gardener is then safe for 2.5 seconds.
bite = fn
  %{world: world, time: time}, %{state: :playing, safe: safe, boids: boids} = game when time >= safe ->
    [{x, y} = p] = for %{id: :gardener, pos: p} <- boids, do: p
    heads = for %{data: %{kind: :heads}, dist: d} <- :boids.near(world, p, 3), d <= 2.6, do: d
    pops = [{x, y, :warm, time} | game.pops]

    cond do
      heads == [] ->
        game

      game.lives <= 1 ->
        %{game | lives: 0, state: :lost, safe: time + 2.5, pops: pops}

      true ->
        for %{id: id, group: g} <- boids, g != :gardener, do: :boids.remove(world, id)
        start.(world, game.round + 1, 1, {game.left, Enum.random([:left, :right]), 0}, game.speed)
        %{game | lives: game.lives - 1, safe: time + 2.5, round: game.round + 1, pops: pops}
    end

  _tick, game ->
    game
end

# The key B: the next garden after a clear garden, or a new game (the
# first garden, a score of 0 and 3 lives) after a win or a loss.
next = fn %{world: world, keys: keys}, game ->
  cond do
    :b not in keys -> game
    game.state == :clear -> plant.(world, game.number + 1, game)
    game.state in [:won, :lost] -> plant.(world, 1, %{game | score: 0, lives: 3})
    true -> game
  end
end

# The readings, the message and the marks for the page: the leaves, and
# a short pop where a drop hit.
show = fn %{time: time}, %{boids: boids} = game ->
  kinds = for %{group: :segments, data: %{kind: k}} <- boids, do: k
  fresh = for {_, _, _, at} = pop <- game.pops, time - at < 0.4, do: pop

  message =
    case game.state do
      :playing -> "Walk with the arrows, and hold A to spray the caterpillar."
      :clear -> "The garden is clear. Push B for the next garden."
      :won -> "You saved all the gardens. Push B for a new game."
      :lost -> "The caterpillar took your last life. Push B for a new game."
    end

  marks =
    for({x, y, r} <- game.leaves, do: {x, y, :leaf, r * 1.2}) ++
      for {x, y, c, at} <- fresh, do: {x, y, c, 0.6 + (time - at) * 4}

  readings = [
    {"Garden", "#{game.number} of #{length(gardens)}"},
    {"Score", game.score},
    {"Lives", game.lives},
    {"Segments", length(kinds)},
    {"Chains", Enum.count(kinds, &(&1 == :heads))}
  ]

  game |> Map.delete(:boids) |> Map.merge(%{pops: fresh, message: message, marks: marks, readings: readings})
end

# The start: the first garden, its chain, and the gardener in the bed.
{_, speed1, [{count1, side1, row1}], stones1, leaves1} = hd(gardens)
{boids1, links1} = chain.(1, 1, count1, side1, row1, speed1)

%{
  box: {160, 90},
  ground: :grass,
  kinds: [
    %{name: :gardener, shape: :gardener, color: :warm, size: 2.8},
    %{name: :heads, shape: :caterpillar, color: :plum, size: 1.5},
    %{name: :segments, shape: :caterpillar, color: :leaf, size: 1.5},
    %{name: :drops, shape: :drop, color: :cool, size: 0.85}
  ],
  obstacles: stones1 ++ leaves1,
  boids: [gardener | boids1],
  relations: links1,
  keys: %{a: "Spray", b: "Go"},
  game: %{
    time: 0.0,
    number: 1,
    state: :playing,
    round: 1,
    score: 0,
    lives: 3,
    left: count1,
    safe: 0.0,
    reload: 0.0,
    speed: speed1,
    leaves: leaves1,
    pops: [],
    zones: [{3, 2, 157, 20, :fur}]
  },
  step: [look, spray, hits, bite, next, show]
}
