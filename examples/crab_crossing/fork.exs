# Crab Crossing, a fork. A race of crabs across lanes of fish, from the
# beach to the rocks. The game on the site is one world that all the
# visitors share. This fork runs in your own VM: you race 2 crabs of the
# computer. Walk with the arrows. A slow school parts around your crab,
# but a fast school sends it back to the beach. The first crab on the
# rocks wins the round. Change a rule or a weight, then press Run.

# The beach is from 0 to 20, and the rocks from 140. A crab starts at
# the x 9. A round: a count of 3 seconds, a race of 90 seconds at most,
# and a pause of 5 seconds.
start = 9.0
finish = 140.0
count_time = 3.0
race_time = 90.0
pause = 5.0

# The lanes: from, to, the direction of the stream (1 up, -1 down), the
# speed of the fish, and the schools as {y, count}. The fish of a lane
# at a speed of 9 or more are fast.
lanes = [
  {20, 40, 1, 5.0, [{18, 5}, {63, 5}]},
  {40, 60, -1, 11.0, [{25, 5}, {70, 5}]},
  {60, 80, 1, 6.0, [{40, 5}, {85, 5}]},
  {80, 100, -1, 12.5, [{10, 5}, {55, 5}]},
  {100, 120, 1, 5.5, [{30, 5}, {75, 5}]},
  {120, 140, -1, 11.5, [{48, 5}, {88, 5}]}
]

# Each lane is a stream: the fish swim along it (flow), and stay in it
# (contain with the box of the lane). A school stays together with
# alignment and cohesion, which do not see the fish that come from the
# front (oncoming false): the next lanes go the other way. A school
# parts around a crab with dodge and separation. A fast school sees a
# crab only 0.3 seconds ahead (the horizon of dodge): it hits the crab.
fish = fn {from, to, dir, speed, _}, pos ->
  fast = speed >= 9.0

  %{
    group: :fish,
    pos: pos,
    vel: {0.0, dir * speed},
    perception: 8,
    min_speed: speed * 0.4,
    max_speed: speed,
    max_force: if(fast, do: 12, else: 24),
    data: %{kind: if(fast, do: :fast, else: :fish), fast: fast},
    rules: [
      {:flow, 1.0, %{field: {0.0, dir * 1.0}}},
      {:contain, 4.0, %{bounds: {{from * 1.0, -1000.0}, {to * 1.0, 1000.0}}, margin: 3}},
      {:dodge, 3.0, %{groups: [:crab], radius: 3.0, horizon: if(fast, do: 0.3, else: 1.5)}},
      {:separation, 1.5, %{radius: 2.5}},
      {:alignment, 0.6, %{oncoming: false}},
      {:cohesion, 0.8, %{oncoming: false}}
    ]
  }
end

# The fish of a school start in a small group in the middle of the lane.
schools =
  for {from, to, _, _, list} = lane <- lanes, {y, n} <- list, i <- 1..n do
    fish.(lane, {(from + to) / 2 + :math.cos(i * 2.4) * :math.sqrt(i), y + 1.6 * :math.sin(i * 2.4) * :math.sqrt(i)})
  end

# The force of a crab is a rule of its own: to the velocity that its keys
# ask for. Your crab reads the keys of the page, and a crab of the
# computer reads the keys of its plan. A crab stops while the race does
# not run, and while it is dazed.
legs = fn %{vel: v, data: %{kind: kind}, state: s}, _near, %{keys: keys, game: game} ->
  k = if kind == :you, do: keys, else: s.plan
  on = fn key -> if key in k, do: 1.0, else: 0.0 end

  want =
    if game.phase == :race and s.daze <= 0,
      do: :boids_vec.scale(:boids_vec.normalize({on.(:right) - on.(:left), on.(:up) - on.(:down)}), s.speed),
      else: {0.0, 0.0}

  :boids_vec.scale(:boids_vec.sub(want, v), 8.0)
end

# The plan of a crab of the computer: to the rocks, but it waits when a
# fast school comes to the lane ahead, and it goes back when a fast
# school comes in its lane and the lane ahead is not clear. A fish
# comes when it passes the line of the crab in the next 1.4 seconds.
comes = fn %{offset: {_, dy}, vel: {_, vy}} -> dy * vy < 0 and abs(dy) < abs(vy) * 1.4 + 3.0 end

plan = fn near ->
  threats = for %{group: :fish, data: %{fast: true}, offset: {dx, _}} = f <- near, comes.(f), do: dx
  here = Enum.any?(threats, &(abs(&1) < 3.0))
  ahead = Enum.any?(threats, &(&1 >= 3.0 and &1 <= 9.0))

  cond do
    here and ahead -> [:left]
    here -> [:right]
    ahead -> []
    true -> [:right]
  end
end

# Decide: a fast fish that touches the crab (2.0 or less) sends it back
# to the beach, where it waits 0.8 seconds. The data keeps the hits, and
# the place and the time of the last hit. A crab of the computer makes
# its plan again each 0.3 seconds.
decide = fn
  %{neighbors: near, dt: dt, game: %{phase: :race, time: t}}, %{pos: {x, y}, data: d, state: s} = boid ->
    hit = Enum.any?(near, &match?(%{group: :fish, data: %{fast: true}, dist: dist} when dist <= 2.0, &1))

    cond do
      hit and s.daze <= 0 ->
        boid = :boids_boid.update(boid, %{pos: {start, y}, vel: {0.0, 0.0}})
        %{boid | state: %{s | daze: 0.8}, data: Map.merge(d, %{hits: d.hits + 1, splash: {x, y, t}})}

      d.kind == :rival and s.think <= 0 ->
        %{boid | state: %{s | daze: s.daze - dt, plan: plan.(near), think: 0.3}}

      true ->
        %{boid | state: %{s | daze: s.daze - dt, think: s.think - dt}}
    end

  _seen, boid ->
    boid
end

# A crab. Its size is its number: the page shows it over the crab. A
# crab of the computer looks farther, to see the schools that come.
crab = fn kind, n, y ->
  %{
    id: {:crab, n},
    group: :crab,
    pos: {start, y},
    perception: if(kind == :you, do: 5, else: 16),
    max_speed: 9.0,
    max_force: 90,
    rules: [{legs, 1.0}],
    data: %{kind: kind, number: n, size: n, angle: 0.0, hits: 0},
    state: %{plan: [], speed: if(kind == :you, do: 9.0, else: 7.0), daze: 0.0, think: 0.0},
    decide: decide,
    act: fn %{pos: {cx, cy}} = c -> %{c | pos: {min(max(cx, 1.0), 159.0), min(max(cy, 1.0), 89.0)}} end
  }
end

crabs = [crab.(:you, 1, 6.0), crab.(:rival, 2, 25.0), crab.(:rival, 3, 44.0)]

# The steps of the game, at each tick.
# Look: the time, and the crabs for the other steps.
look = fn %{world: world, time: time}, game ->
  Map.merge(game, %{time: time, crabs: for(%{group: :crab} = c <- :boids.snapshot(world), do: c)})
end

# The phases of a round: count, race, then over. The first crab on the
# rocks wins the round. After the pause, a new round starts: the crabs
# start again on the beach.
round = fn %{world: world, time: time}, %{phase: phase, crabs: cs} = game ->
  across = for(%{pos: {x, _}, data: %{kind: kind}} <- cs, x >= finish, do: {x, kind}) |> Enum.sort(:desc)
  since = time - game.since

  cond do
    phase == :count and since >= count_time ->
      %{game | phase: :race, since: time}

    phase == :race and across != [] ->
      {_, winner} = hd(across)
      game = %{game | phase: :over, since: time, winner: winner}
      if winner == :you, do: %{game | wins: game.wins + 1}, else: %{game | computer: game.computer + 1}

    phase == :race and since >= race_time ->
      %{game | phase: :over, since: time, winner: :none}

    phase == :over and since >= pause ->
      for %{id: id} <- cs, do: :boids.remove(world, id)
      for c <- crabs, do: {:ok, _} = :boids.add(world, c)
      %{game | phase: :count, since: time, round: game.round + 1, winner: :none}

    true ->
      game
  end
end

# The readings, the message and the marks for the page: a splash where
# a fast fish hit a crab.
show = fn %{time: time}, %{phase: phase, crabs: cs, round: r} = game ->
  hits = Enum.sum(for %{data: %{kind: :you, hits: h}} <- cs, do: h)

  message =
    case {phase, game.winner} do
      {:count, _} ->
        "Round #{r}. The race starts in #{ceil(count_time - (time - game.since))}. Reach the rocks first."

      {:race, _} when hits > 0 ->
        "A fast school sent you back to the beach. Hits: #{hits}. Go again!"

      {:race, _} ->
        "Go! Cross the lanes to the rocks. A slow school parts around you. A fast school sends you back."

      {:over, :you} ->
        "You win round #{r}! The next round starts soon."

      {:over, :rival} ->
        "A crab of the computer wins round #{r}. The next round starts soon."

      {:over, :none} ->
        "No crab reached the rocks in time. The next round starts soon."
    end

  seconds = if phase == :race, do: floor(time - game.since), else: 0
  marks = for %{data: %{splash: {x, y, at}}} <- cs, time - at < 1.0, do: {x, y, :warm, 2.5 * (1 - (time - at))}

  readings = [
    {"Round", r},
    {"Your wins", game.wins},
    {"Computer wins", game.computer},
    {"Hits", hits},
    {"Time", "#{seconds} s"}
  ]

  game |> Map.delete(:crabs) |> Map.merge(%{message: message, marks: marks, readings: readings})
end

%{
  box: {160, 90},
  wrap: true,
  ground: :water,
  kinds: [
    %{name: :fish, shape: :fish, color: :cool, size: 0.9},
    %{name: :fast, shape: :fish, color: :warm, size: 1.0},
    %{name: :you, shape: :crab, color: :gold, size: 1.8},
    %{name: :rival, shape: :crab, color: :fur, size: 1.8}
  ],
  obstacles: [{150, 76, 4}, {154, 46, 5}, {149, 17, 4}],
  paths: for({_, x, _, _, _} <- Enum.drop(lanes, -1), do: [{x, 0}, {x, 90}]),
  boids: crabs ++ schools,
  game: %{
    time: 0.0,
    phase: :count,
    since: 0.0,
    round: 1,
    wins: 0,
    computer: 0,
    winner: :none,
    zones: [{0, 0, 20, 90, :gold, "Beach"}, {finish, 0, 160, 90, :rock, "Rocks"}]
  },
  step: [look, round, show]
}
