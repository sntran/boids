# Last Seen, a fork. You are a thief in a market: steal purses, then go
# out through a gate. The police know only what witnesses tell them,
# late. Arrows: walk. Hold A: run (each citizen that sees it tells the
# police). Stop next to a gold purse, then B: steal it. B at the Coats
# stall: a new coat. At the end, B: the next level.

# The stalls are obstacles. A level has citizens (some with a purse),
# officers, stalls with a purse, the seconds of a call, the loot that it
# needs, and new coats.
stalls = [
  {"Fish", {38, 24}, 5},
  {"Fruit", {38, 66}, 5},
  {"Bread", {80, 66}, 5},
  {"Coats", {80, 24}, 5},
  {"Spices", {122, 24}, 5},
  {"Pots", {122, 66}, 5},
  {"Cheese", {80, 45}, 4}
]

levels = {
  %{
    citizens: 34,
    purses: 5,
    officers: [{120, 45}, {60, 10}, {100, 80}],
    rich: ["Fish", "Pots"],
    call: {1.5, 3.5},
    need: 3,
    changes: 1
  },
  %{
    citizens: 30,
    purses: 4,
    officers: [{120, 45}, {60, 10}, {100, 80}, {40, 45}],
    rich: ["Fruit", "Spices"],
    call: {1.0, 2.5},
    need: 4,
    changes: 2
  },
  %{
    citizens: 26,
    purses: 4,
    officers: [{120, 45}, {60, 10}, {100, 80}, {40, 45}, {80, 30}],
    rich: ["Bread", "Fish", "Pots"],
    call: {0.7, 1.8},
    need: 5,
    changes: 2
  }
}

gates = [
  {0, 37, 5, 53, "Mill gate"},
  {155, 37, 160, 53, "Bridge gate"},
  {70, 85, 90, 90, "Hill gate"},
  {70, 0, 90, 5, "Port gate"}
]

start = {8.0, 45.0}
colors = %{red: :warm, green: :leaf, blue: :ink}

# The thief: its force is a rule of its own, a fun that reads the keys.
# It walks at 3.8 (the speed of the crowd), and runs at 8.
legs = fn %{vel: vel}, _near, %{keys: keys} ->
  on = fn key -> if key in keys, do: 1.0, else: 0.0 end
  want = :boids_vec.scale(:boids_vec.normalize({on.(:right) - on.(:left), on.(:up) - on.(:down)}), 3.8 + 4.2 * on.(:a))
  :boids_vec.scale(:boids_vec.sub(want, vel), 5.0)
end

# Decide: the data of the thief is what the others see: its coat, the
# time of its last theft (from the game), and if it runs.
shows = fn seen, boid ->
  %{coat: coat, theft_at: at} = Map.get(seen, :game)
  running = :boids_vec.norm(Map.get(boid, :vel)) > 5.5
  %{boid | data: %{kind: coat, coat: coat, theft_at: at, running: running}}
end

# Act: the thief stays in the square.
square = fn %{pos: {x, y}} = boid -> %{boid | pos: {min(max(x, 0.5), 159.5), min(max(y, 0.5), 89.5)}} end

thief = %{
  id: :thief,
  group: :thief,
  pos: start,
  vel: {0.0, 0.0},
  perception: 6,
  max_speed: 8.0,
  max_force: 60,
  combine: :priority,
  rules: [{:avoid, 3.0, %{lookahead: 0.6}}, {legs, 1.0}],
  data: %{kind: :red, coat: :red, theft_at: -10.0, running: false},
  decide: shows,
  act: square
}

# A citizen walks from stall to stall, and stays at a stall for some
# seconds. Its state is {mode, timer, rest}: mode is {:walk, target},
# :shop or {:call, sighting}, and the clocks are in seconds.
front = fn ->
  {_, at, r} = Enum.random(stalls)
  :boids_vec.add(at, :boids_vec.scale(:boids_vec.random_unit(2), r + 3))
end

walk_to = fn target ->
  [
    {:avoid, 3.0, %{lookahead: 1.2}},
    {:arrive, 1.0, %{target: target, slow_radius: 4}},
    {:separation, 1.2, %{radius: 2.2}},
    {:wander, 0.3},
    {:contain, 2.0, %{margin: 4}}
  ]
end

stand = [{:avoid, 3.0, %{lookahead: 1.0}}, {:separation, 1.2, %{radius: 2.2}}]

become = fn boid, mode, timer, rest ->
  data = Map.get(boid, :data)
  {rules, speed} = if match?({:walk, _}, mode), do: {walk_to.(elem(mode, 1)), 3.4}, else: {stand, 0.6}

  kind =
    cond do
      match?({:call, _}, mode) -> :witnesses
      Map.get(data, :purse) -> :purses
      true -> :citizens
    end

  :boids_boid.update(boid, %{rules: rules, max_speed: speed, state: {mode, timer, rest}, data: %{data | kind: kind}})
end

# What a citizen notices of the thief near it: a theft, a person that
# runs, or a person in front of it with the coat that the police want
# (for 20 seconds). After a call, it reports nothing for some seconds.
notice = fn seen, boid, rest, %{pos: at, data: data}, dist ->
  %{time: now, wanted: {wanted, since}} = Map.get(seen, :game)
  coat = Map.get(data, :coat)

  cond do
    now - Map.get(data, :theft_at) < 0.7 -> {at, coat}
    rest > 0 -> :none
    Map.get(data, :running) -> {at, coat}
    wanted != coat or now - since > 20.0 -> :none
    dist <= 2.5 -> {at, coat}
    dist <= 4.5 and :boids_vec.dot(Map.get(boid, :vel), :boids_vec.sub(at, Map.get(boid, :pos))) > 0 -> {at, coat}
    true -> :none
  end
end

# Decide: a witness stands, and calls the police for some seconds. Then
# its sighting (said, in its data) has the place, the coat and the time
# of the moment that it saw the thief: the thief is far from there now.
citizen = fn seen, boid ->
  {mode, timer, rest} = Map.get(boid, :state)
  dt = Map.get(seen, :dt)
  {timer, rest} = {timer - dt, max(0.0, rest - dt)}
  {:ok, thief} = Map.get(seen, :lookup).(:thief)
  dist = :boids_vec.dist(Map.get(boid, :pos), Map.get(thief, :pos))

  what =
    case mode do
      {:call, _} -> :none
      _ when dist > 10 -> :none
      _ -> notice.(seen, boid, rest, thief, dist)
    end

  case {mode, what} do
    {_, {at, coat}} ->
      %{call: {low, high}, time: now} = Map.get(seen, :game)
      become.(boid, {:call, {at, coat, now}}, low + :rand.uniform() * (high - low), rest)

    {{:call, {at, coat, time}}, _} when timer <= 0 ->
      said = {{Map.get(boid, :id), time}, at, coat, time}
      become.(%{boid | data: %{Map.get(boid, :data) | said: said}}, {:walk, front.()}, 0.0, 5.0)

    {:shop, _} when timer <= 0 ->
      become.(boid, {:walk, front.()}, 0.0, rest)

    {{:walk, target}, _} ->
      if :boids_vec.dist(Map.get(boid, :pos), target) < 2.0,
        do: become.(boid, :shop, 2.0 + :rand.uniform() * 3.0, rest),
        else: %{boid | state: {mode, timer, rest}}

    _ ->
      %{boid | state: {mode, timer, rest}}
  end
end

person = fn purse ->
  target = front.()
  # A place in one of the 4 free columns between the stalls.
  pos = {elem({20, 59, 101, 140}, :rand.uniform(4) - 1) + :rand.uniform() * 16 - 8, 8 + :rand.uniform() * 74}

  %{
    group: :citizens,
    pos: pos,
    vel: :boids_vec.scale(:boids_vec.random_unit(2), 1.7),
    perception: 14,
    max_speed: 3.4,
    rules: walk_to.(target),
    state: {{:walk, target}, 0.0, 0.0},
    decide: citizen,
    data: %{kind: if(purse, do: :purses, else: :citizens), purse: purse, said: :none}
  }
end

# An officer knows sightings {id, place, coat, time}: from the radio, its
# own, and the newest of each officer that it sees (in their data). Its
# state is {mode, known, checked, lost, since, tired}: checked is the time
# of the last sighting that it checked.
duty = fn
  :patrol ->
    {[
       {:avoid, 3.0, %{lookahead: 1.2}},
       {:contain, 2.0, %{margin: 8}},
       {:separation, 1.0, %{radius: 2.5}},
       {:wander, 1.0},
       {:cruise, 0.5, %{speed: 2.4}}
     ], 2.6}

  {:search, at} ->
    {[
       {:avoid, 3.0, %{lookahead: 1.0}},
       {:arrive, 1.0, %{target: at, slow_radius: 3}},
       {:separation, 1.0, %{radius: 2.5}}
     ], 7.0}

  :chase ->
    {[{:avoid, 2.0, %{lookahead: 0.5}}, {:pursue, 1.0, %{target: {:boid, :thief}}}], 9.0}
end

# Add a sighting, the newest first (6 at most), in place of one with the
# same id (the sighting of an officer that chases).
learn = fn {id, _, _, _} = s, known ->
  Enum.take(Enum.sort_by([s | List.keydelete(known, id, 0)], &elem(&1, 3), :desc), 6)
end

shared = fn near ->
  for n <- near, Map.get(n, :group) == :officers, s = Map.get(Map.get(n, :data), :newest), s != :none, do: s
end

# A new mode changes the rules. The data shows the mode and the newest.
post = fn boid, {mode, known, _, _, _, _} = state ->
  data = %{kind: :officers, mode: mode, newest: List.first(known, :none)}

  if elem(Map.get(boid, :state), 0) == mode do
    %{boid | state: state, data: data}
  else
    {rules, speed} = duty.(mode)
    :boids_boid.update(boid, %{rules: rules, max_speed: speed, state: state, data: data})
  end
end

# Decide: an officer chases the thief that it sees (12 at most) when the
# thief steals now, runs near it, or has a coat of a sighting that it
# knows. After 6 seconds of a chase, it rests 3 seconds. A thief that it
# no longer sees: it goes to where it saw it last. Else it goes to its
# newest sighting; there it finds nothing, and forgets the sightings to
# that time. Else it patrols.
officer = fn seen, boid ->
  %{time: now, radio: radio} = Map.get(seen, :game)
  {mode, known, checked, lost, since, tired} = Map.get(boid, :state)
  told = Map.get(radio, Map.get(boid, :id), []) ++ shared.(Map.get(seen, :neighbors))
  heard = for s <- told, elem(s, 3) > checked, s not in known, do: s
  known = for s <- Enum.reduce(heard, known, learn), now - elem(s, 3) < 40.0, do: s
  {:ok, %{pos: at, data: data}} = Map.get(seen, :lookup).(:thief)
  dist = :boids_vec.dist(Map.get(boid, :pos), at)

  knows =
    dist <= 12 and now >= tired and
      (now - Map.get(data, :theft_at) < 0.7 or (Map.get(data, :running) and dist <= 9) or
         List.keymember?(known, Map.get(data, :coat), 2))

  cond do
    knows ->
      from = if mode == :chase, do: since, else: now
      mine = learn.({{:officer, Map.get(boid, :id)}, at, Map.get(data, :coat), now}, known)

      if now - from > 6.0,
        do: post.(boid, {{:search, at}, mine, checked, :none, from, now + 3.0}),
        else: post.(boid, {:chase, mine, checked, at, from, tired})

    mode == :chase ->
      post.(boid, {{:search, lost}, known, checked, :none, since, tired})

    known != [] ->
      [{_, place, _, time} | _] = known

      if mode == {:search, place} and :boids_vec.dist(Map.get(boid, :pos), place) < 4.0,
        do: post.(boid, {:patrol, [], time, lost, since, tired}),
        else: post.(boid, {{:search, place}, known, checked, lost, since, tired})

    true ->
      post.(boid, {:patrol, known, checked, lost, since, tired})
  end
end

cop = fn pos ->
  {rules, speed} = duty.(:patrol)

  %{
    group: :officers,
    pos: pos,
    perception: 30,
    max_force: 40,
    max_speed: speed,
    rules: rules,
    decide: officer,
    state: {:patrol, [], -1.0, :none, 0.0, 0.0},
    data: %{kind: :officers, mode: :patrol, newest: :none}
  }
end

people = fn n ->
  %{citizens: count, purses: purses, officers: posts} = elem(levels, n - 1)
  for(k <- 1..count, do: person.(k <= purses)) ++ for(p <- posts, do: cop.(p))
end

# The game of level n at the time t, and the zones of the page: the
# gates, and the stalls (gold: a purse, plum: new coats).
zones = fn %{rich: rich} = game ->
  color = fn stall -> if stall == "Coats", do: :plum, else: if(stall in rich, do: :gold, else: :rock) end

  Map.put(
    game,
    :zones,
    for({x0, y0, x1, y1, gate} <- gates, do: {x0, y0, x1, y1, :cool, gate}) ++
      for({stall, {x, y}, r} <- stalls, do: {x - r - 1, y - r - 1, x + r + 1, y + r + 4, color.(stall), stall})
  )
end

new_level = fn n, t ->
  level = elem(levels, n - 1)

  zones.(%{
    level: n,
    state: :sneaking,
    start: t,
    time: t,
    rich: level.rich,
    call: level.call,
    need: level.need,
    changes: level.changes,
    loot: 0,
    coat: :red,
    theft_at: -10.0,
    wanted: {:none, -100.0},
    sightings: [],
    radio: %{},
    chasing: 0,
    note: {"", 0.0},
    was: [],
    shown: :none,
    marked: :none
  })
end

# The steps of the game, at each tick.
# The radio: each new sighting of a witness goes to the nearest officer,
# and its coat to the citizens. Small funs with few variables run fast.
news = fn rows, old ->
  for r <- rows,
      s = Map.get(Map.get(r, :data), :said, :none),
      s != :none,
      not List.keymember?(old, elem(s, 0), 0),
      do: {s, Map.get(r, :pos)}
end

of = fn rows, group -> for r <- rows, Map.get(r, :group) == group, do: r end

tell = fn {s, from}, officers, t, %{radio: radio, sightings: old} = game ->
  {_, o} = Enum.min(for r <- officers, do: {:boids_vec.dist(Map.get(r, :pos), from), Map.get(r, :id)})
  radio = Map.put(radio, o, Enum.take([s | Map.get(radio, o, [])], 6))
  %{game | radio: radio, sightings: [s | old], wanted: {elem(s, 2), t}}
end

police = fn
  %{world: world, time: t}, %{state: :sneaking} = game ->
    rows = :boids.snapshot(world)
    officers = of.(rows, :officers)
    game = Enum.reduce(news.(rows, Map.get(game, :sightings)), %{game | time: t}, &tell.(&1, officers, t, &2))
    %{game | chasing: length(for o <- officers, Map.get(Map.get(o, :data), :mode) == :chase, do: o)}

  %{time: t}, game ->
    %{game | time: t}
end

# B: steal the nearest purse of a citizen or of a stall (3 from you at
# most; you must stop), or a new coat at the Coats stall (not the coat
# now, and not the coat that the police want).
note = fn game, t, say -> %{game | note: {say <> " ", t + 2.5}} end

coat = fn
  t, %{changes: 0} = game ->
    note.(game, t, "You have no more new coats.")

  t, %{coat: old, wanted: {wanted, _}, changes: changes} = game ->
    new = hd(([:red, :green, :blue] -- [old, wanted]) ++ ([:red, :green, :blue] -- [old]))
    note.(%{game | coat: new, changes: changes - 1}, t, "A new coat: #{new}.")
end

steal = fn world, t, %{rich: rich, loot: loot} = game ->
  {:ok, %{pos: at, vel: vel}} = :boids.lookup(world, :thief)

  purses =
    for(
      r <- :boids.near(world, at, 3.0),
      Map.get(r, :group) == :citizens and Map.get(Map.get(r, :data), :purse),
      do: {:boids_vec.dist(at, Map.get(r, :pos)), r}
    ) ++
      for {stall, p, r} <- stalls,
          stall in rich,
          :boids_vec.dist(at, p) - r <= 3.0,
          do: {:boids_vec.dist(at, p) - r, stall}

  at_coats = :boids_vec.dist(at, elem(List.keyfind(stalls, "Coats", 0), 1)) < 9.0

  case {Enum.sort(purses), :boids_vec.norm(vel) > 1.0} do
    {[], _} when at_coats ->
      coat.(t, game)

    {[], _} ->
      note.(game, t, "No purse is near you.")

    {_, true} ->
      note.(game, t, "Stop next to the purse.")

    {[{_, stall} | _], false} when is_binary(stall) ->
      zones.(%{game | rich: rich -- [stall], loot: loot + 1, theft_at: t})

    {[{_, row} | _], false} ->
      data = Map.get(row, :data)
      kind = if Map.get(data, :kind) == :purses, do: :citizens, else: Map.get(data, :kind)
      :boids.update(world, Map.get(row, :id), %{data: %{data | purse: false, kind: kind}})
      %{game | loot: loot + 1, theft_at: t}
  end
end

# After the end: the next level after an escape, or the same level
# again. The thief goes back to the start.
next = fn world, t, %{state: state, level: n} ->
  new = if state == :escaped, do: rem(n, tuple_size(levels)) + 1, else: n
  for r <- :boids.snapshot(world), Map.get(r, :id) != :thief, do: :boids.remove(world, Map.get(r, :id))
  for b <- people.(new), do: {:ok, _} = :boids.add(world, b)
  :boids.update(world, :thief, %{pos: start, vel: {0.0, 0.0}})
  :boids.set_time_scale(world, 1.0)
  new_level.(new, t)
end

keys = fn %{world: world, time: t, keys: down}, %{state: state, was: was} = game ->
  cond do
    :b not in (down -- was) -> game
    state == :sneaking -> steal.(world, t, game)
    true -> next.(world, t, game)
  end
end

# The end: the thief in a gate with the loot escapes, and an officer that
# chases the thief and touches it catches it. Then the time stops.
finish = fn
  %{world: world, time: t}, %{state: :sneaking, loot: loot, need: need} = game ->
    {:ok, %{pos: {x, y} = at}} = :boids.lookup(world, :thief)
    out = loot >= need and Enum.any?(gates, fn {x0, y0, x1, y1, _} -> x >= x0 and x <= x1 and y >= y0 and y <= y1 end)

    caught =
      Enum.any?(:boids.near(world, at, 1.6), &(Map.get(&1, :group) == :officers and Map.get(&1.data, :mode) == :chase))

    cond do
      out -> :boids.set_time_scale(world, 0.0) && %{game | state: :escaped, start: t - game.start}
      caught -> :boids.set_time_scale(world, 0.0) && %{game | state: :caught}
      true -> game
    end

  _tick, game ->
    game
end

# The page: the readings and the message when they change, and the
# sightings of the last 30 seconds as marks, in the color of the coat.
message = fn
  %{state: :sneaking, level: n, loot: loot, need: need, wanted: {wanted, _}} ->
    todo = if loot >= need, do: "Go out through a gate.", else: "Steal purses."
    police = if wanted == :none, do: "The police know nothing.", else: "The police look for a #{wanted} coat."
    "Level #{n}. #{todo} #{police}"

  %{state: :escaped, start: took} ->
    "You escaped in #{Float.round(took * 1.0, 1)} seconds. B: the next level."

  %{state: :caught} ->
    "An officer caught you. Walk with the crowd. B: try again."
end

view = fn %{keys: down, time: t}, game ->
  {say, until} = Map.get(game, :note)
  say = if t < until, do: say, else: ""
  sightings = Map.get(game, :sightings)
  shown = {Map.take(game, [:state, :loot, :wanted, :changes, :coat, :chasing, :sightings]), say}

  game =
    if Map.get(game, :shown) == shown do
      game
    else
      Map.merge(game, %{
        shown: shown,
        message: say <> message.(game),
        readings: [
          {"Level", game.level},
          {"Loot", "#{game.loot} of #{game.need}"},
          {"Sightings", length(sightings)},
          {"Chasing", game.chasing},
          {"Coat", "#{game.coat}"},
          {"New coats", game.changes}
        ]
      })
    end

  marked = {length(sightings), trunc(t)}

  game =
    if Map.get(game, :marked) == marked do
      game
    else
      marks = for {_, {x, y}, c, time} <- sightings, t - time < 30.0, do: {x, y, colors[c], 1.2}
      Map.merge(game, %{marked: marked, marks: marks})
    end

  %{game | was: down}
end

%{
  box: {160, 90},
  ground: :sand,
  kinds:
    [
      %{name: :citizens, shape: :person, color: :rock, size: 1.7},
      %{name: :purses, shape: :person, color: :gold, size: 1.7},
      %{name: :witnesses, shape: :person, color: :plum, size: 1.7},
      %{name: :officers, shape: :person, color: :cool, size: 2.0}
    ] ++ for(c <- [:red, :green, :blue], do: %{name: c, shape: :person, color: colors[c], size: 2.2}),
  obstacles: for({_, {x, y}, r} <- stalls, do: {x, y, r}),
  boids: [thief | people.(1)],
  keys: %{a: "Run", b: "Steal"},
  game: new_level.(1, 0.0),
  step: [police, keys, finish, view]
}
