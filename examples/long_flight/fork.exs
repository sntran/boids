# Long Flight, a fork. Lead a flock of birds to the exit of each land,
# past rocks and hawks. You never control a bird: you give the flock
# its rules. After each land, take one card with Left, Up or Right: a
# card adds a rule, or changes the birds. B puts the last rule first (the
# first rule uses the force first). A flies to the next land. Change a
# rule, a weight or a card, then press Run.

exit = 150
time = 90.0

# The ids of the boids of a group near a point. A small fun with few
# variables runs fast in a fork.
near = fn world, pos, radius, group ->
  for b <- :boids.near(world, pos, radius), Map.get(b, :group) == group, do: Map.get(b, :id)
end

sees = fn neighbors, group -> for(n <- neighbors, Map.get(n, :group) == group, do: n) != [] end

# The deck of a new run: the rules of each bird, in their order (with
# combine: :priority, the first rule uses the force first), and what
# the cards change.
deck = %{
  rules: [
    {:flow, 1.0, %{field: {1, 0}}},
    {:separation, 1.5, %{radius: 3}},
    {:alignment, 1.0, %{}},
    {:cohesion, 1.0, %{}}
  ],
  speed: 10,
  perception: 10,
  birds: 30,
  scatter: false,
  elders: false
}

# A card for a rule: a rule that the deck has gets 0.5 more weight, and
# a new rule goes at the end of the deck.
rule = fn {name, _, _} = new ->
  fn %{rules: rules} = d ->
    case List.keyfind(rules, name, 0) do
      {^name, weight, options} -> %{d | rules: List.keyreplace(rules, name, 0, {name, weight + 0.5, options})}
      nil -> %{d | rules: rules ++ [new]}
    end
  end
end

# The cards: a title, and a fun that changes the deck. Add a card of
# your own here.
cards = [
  {"Avoid the rocks", rule.({:avoid, 4.0, %{lookahead: 1.5}})},
  {"Evade the hawks", rule.({:evade, 3.0, %{target: {:group, :hawks}, radius: 16}})},
  {"Dodge", rule.({:dodge, 2.0, %{}})},
  {"Stay together", rule.({:cohesion, 1.0, %{}})},
  {"Keep a distance", rule.({:separation, 1.5, %{radius: 3}})},
  {"One direction", rule.({:alignment, 1.0, %{}})},
  {"Go to the exit", rule.({:flow, 1.0, %{field: {1, 0}}})},
  {"Fast wings", fn d -> %{d | speed: d.speed + 2} end},
  {"Sharp eyes", fn d -> %{d | perception: d.perception + 4} end},
  {"New chicks", fn d -> %{d | birds: d.birds + 5} end},
  {"Scatter", fn d -> %{d | scatter: true} end},
  {"Elders", fn d -> %{d | elders: true, rules: d.rules ++ [{:leader, 1.5, %{target: {:related, :follows}}}]} end}
]

# Three cards. Scatter and Elders come one time only. While the deck has
# no rule for the rocks, the offer has that card: without it, the rocks
# take a third of the flock.
offer = fn %{rules: rules, scatter: scatter, elders: elders} ->
  can = for {title, _} = c <- cards, not (scatter and title == "Scatter"), not (elders and title == "Elders"), do: c

  if List.keymember?(rules, :avoid, 0),
    do: Enum.take(Enum.shuffle(can), 3),
    else: Enum.shuffle([hd(cards) | Enum.take(Enum.shuffle(tl(can)), 2)])
end

# Decide, with the card Scatter: while a bird sees a hawk, the rules of
# the scatter go before its deck. Its state is {mode, deck}.
fright = [{:evade, 4.0, %{target: {:group, :hawks}}}, {{:separation, :scatter}, 3.0, %{}}]

startle = fn seen, boid ->
  {mode, rules} = Map.get(boid, :state)

  case {sees.(Map.get(seen, :neighbors), :hawks), mode} do
    {true, :deck} -> :boids_boid.update(boid, %{rules: fright ++ rules, state: {:scatter, rules}})
    {false, :scatter} -> :boids_boid.update(boid, %{rules: rules, state: {:deck, rules}})
    _ -> boid
  end
end

bird = fn id, pos, elder, %{rules: rules, speed: speed, perception: eyes, scatter: scatter} ->
  b = %{
    id: id,
    kind: if(elder, do: :elders, else: :birds),
    group: :birds,
    pos: pos,
    vel: {speed / 2, 0.0},
    max_speed: speed,
    min_speed: 4,
    perception: eyes,
    combine: :priority,
    rules: rules,
    state: {:deck, rules}
  }

  if scatter, do: Map.put(b, :decide, startle), else: b
end

# A hawk wanders, and hunts a bird that it sees. After a catch it rests
# for 3 seconds: the game tells it (rest has the end of the rest of each
# hawk). Its state is its mode.
resting = [{:avoid, 4.0, %{lookahead: 1.5}}, {:wander, 1.0}, {:cruise, 0.5, %{speed: 4.0}}]
hunting = [{:avoid, 4.0, %{lookahead: 1.5}}, {:pursue, 1.0, %{target: {:group, :birds}}}]

prowl = fn seen, boid ->
  game = Map.get(seen, :game)
  rests = Map.get(Map.get(game, :rest), Map.get(boid, :id), 0) > Map.get(game, :time)
  mode = if rests or not sees.(Map.get(seen, :neighbors), :birds), do: :rests, else: :hunts

  case Map.get(boid, :state) do
    ^mode -> boid
    _ -> :boids_boid.update(boid, %{rules: if(mode == :rests, do: resting, else: hunting), state: mode})
  end
end

hawk = fn id, pos ->
  %{
    id: id,
    kind: :hawks,
    group: :hawks,
    pos: pos,
    perception: 22,
    max_speed: 13,
    combine: :priority,
    rules: resting,
    state: :rests,
    decide: prowl
  }
end

# Land n: its rocks, its hawks, and the birds of the deck. With the card
# Elders, 3 birds are elders, and each other bird follows the nearest
# elder (the relation follows, for the rule leader).
land = fn n, %{birds: count, elders: elders} = d ->
  rocks = for _ <- 1..(n + 2), do: {45 + :rand.uniform() * 80, 8 + :rand.uniform() * 74, 4 + :rand.uniform() * 4}
  hawks = for k <- 1..(1 + div(n, 2)), do: hawk.({:hawk, n, k}, {60 + :rand.uniform() * 80, :rand.uniform() * 90})

  flock =
    for k <- 1..count, do: {{:bird, n, k}, {5 + :rand.uniform() * 20, 5 + :rand.uniform() * 80}, elders and k <= 3}

  heads = for {id, pos, true} <- flock, do: {id, pos}

  follows =
    for {id, pos, false} <- flock, heads != [] do
      {id, :follows, elem(Enum.min(for {e, at} <- heads, do: {:boids_vec.dist(pos, at), e}), 1)}
    end

  %{rocks: rocks, boids: hawks ++ for({id, pos, elder} <- flock, do: bird.(id, pos, elder, d)), relations: follows}
end

first = land.(1, deck)

# The steps of the game, at each tick.
# The rows of the boids of a group, and the ids of the birds at the
# exit. Small funs with few variables run fast in a fork.
of = fn rows, group -> for r <- rows, Map.get(r, :group) == group, do: r end
home = fn birds -> for b <- birds, elem(Map.get(b, :pos), 0) >= exit, do: Map.get(b, :id) end

# A hawk that rests not and touches a bird catches it: {hawk, bird}.
catches = fn world, t, rests, hawks ->
  for h <- hawks,
      Map.get(rests, Map.get(h, :id), 0) <= t,
      prey <- [near.(world, Map.get(h, :pos), 1.5, :birds)],
      prey != [],
      do: {Map.get(h, :id), hd(prey)}
end

in_rocks = fn world, rocks -> for {x, y, r} <- rocks, b <- near.(world, {x, y}, r, :birds), do: b end

# The message and the zones of the page, for each phase. Between two
# lands, the zones show the three cards and the rules of the deck.
board = fn
  %{phase: :choosing, offer: hand, picked: picked, deck: %{rules: rules, speed: speed, perception: eyes}} ->
    for({{title, _}, {k, key}} <- Enum.zip(hand, [{1, "Left"}, {2, "Up"}, {3, "Right"}])) do
      color =
        cond do
          picked == 0 -> :gold
          picked == k -> :cool
          true -> :rock
        end

      {6 + 47 * (k - 1), 52, 50 + 47 * (k - 1), 80, color, "#{key}: #{title}"}
    end ++
      for({{name, weight, _}, k} <- Enum.with_index(rules, 1)) do
        {6, 46 - 5 * k, 74, 50 - 5 * k, :wool, "#{k}. #{name} #{Float.round(weight * 1.0, 1)}"}
      end ++ [{80, 41, 144, 45, :wool, "Speed #{speed}. The birds see #{eyes}."}]

  _game ->
    []
end

message = fn
  %{phase: :flying, land: n, deck: %{rules: rules}} ->
    names = :erlang.iolist_to_binary(:lists.join(", ", for({name, _, _} <- rules, do: "#{name}")))
    "Land #{n}: the flock flies to the exit. The rules, the first first: #{names}."

  %{phase: :choosing, land: n, safe: safe, lost: lost} ->
    "Land #{n} is done: #{safe} birds are safe, and #{lost} are lost. Take one card with Left, Up or Right. " <>
      "B puts the last rule first. A: fly to land #{n + 1}."

  %{phase: :over, land: n} ->
    "The run is over in land #{n}: no bird is left. Press A to start again."
end

show = fn game ->
  Map.merge(game, %{message: message.(game), zones: [{exit, 0, 160, 90, :cool, "Exit"} | board.(game)]})
end

# The end of a land: the hawks go. With safe birds, the person takes a
# card, and the next land has the safe birds. With no safe bird, the run
# is over.
over = fn world, %{safe: safe, deck: d} = game ->
  for h <- of.(:boids.snapshot(world), :hawks), do: :boids.remove(world, Map.get(h, :id))

  if safe == 0,
    do: show.(%{game | phase: :over}),
    else: show.(%{game | phase: :choosing, offer: offer.(d), picked: 0, deck: %{d | birds: safe}})
end

# A land: a hawk that touches a bird catches it, a bird in a rock is
# lost, and a bird at the exit is safe. The world removes them. After 90
# seconds, the birds that are still in the land are lost.
fly = fn
  %{world: world, time: t}, %{phase: :flying} = game ->
    rows = :boids.snapshot(world)
    birds = of.(rows, :birds)
    safe = home.(birds)
    late = if t > Map.get(game, :deadline), do: for(b <- birds, do: Map.get(b, :id)), else: []
    caught = catches.(world, t, Map.get(game, :rest), of.(rows, :hawks))
    lost = Enum.uniq(for({_, b} <- caught, do: b) ++ in_rocks.(world, Map.get(game, :rocks)) ++ late) -- safe
    for b <- safe ++ lost, do: :boids.remove(world, b)

    game =
      Map.merge(game, %{
        safe: Map.get(game, :safe) + length(safe),
        lost: Map.get(game, :lost) + length(lost),
        alive: length(birds) - length(safe) - length(lost),
        rest: Map.merge(Map.get(game, :rest), Map.new(for {h, _} <- caught, do: {h, t + 3.0}))
      })

    if Map.get(game, :alive) == 0, do: over.(world, game), else: game

  _tick, game ->
    game
end

# A new land: its rocks in place of the rocks before, its hawks, its
# birds and their relations.
start = fn world, n, d, t, game ->
  %{rocks: rocks, boids: boids, relations: follows} = land.(n, d)
  for k <- 0..(length(game.rocks) - 1)//1, do: :boids.remove_obstacle(world, {:rock, k})
  for {{x, y, r}, k} <- Enum.with_index(rocks), do: :boids.set_obstacle(world, {:rock, k}, {x, y}, r)
  for b <- boids, do: {:ok, _} = :boids.add(world, b)
  for {from, :follows, to} <- follows, do: :boids.relate(world, from, :follows, to)

  show.(%{
    game
    | phase: :flying,
      land: n,
      deck: d,
      rocks: rocks,
      safe: 0,
      lost: 0,
      alive: d.birds,
      offer: [],
      picked: 0,
      deadline: t + time
  })
end

# Between two lands: Left, Up and Right take the first, the second or
# the third card (one card for each land). B puts the last rule first.
# A flies to the next land. After the end of a run, A starts again.
pressed = fn %{keys: keys}, %{was: was} -> keys -- was end

choose = fn
  _tick, %{phase: :flying} = game ->
    game

  %{world: world, time: t} = tick, %{phase: :choosing, offer: hand, picked: picked, land: n, deck: d} = game ->
    keys = pressed.(tick, game)
    pick = for {key, k} <- [left: 1, up: 2, right: 3], key in keys, do: k

    cond do
      pick != [] and picked == 0 ->
        {_, take} = Enum.at(hand, hd(pick) - 1)
        show.(%{game | deck: take.(d), picked: hd(pick)})

      :b in keys ->
        show.(%{game | deck: %{d | rules: [List.last(d.rules) | Enum.drop(d.rules, -1)]}})

      :a in keys ->
        start.(world, n + 1, d, t, game)

      true ->
        game
    end

  %{world: world, time: t} = tick, %{phase: :over} = game ->
    if :a in pressed.(tick, game), do: start.(world, 1, deck, t, game), else: game
end

# The readings of the page, the time of the game (for the hawks) and
# the keys (to see a new press at the next tick).
view = fn %{keys: keys, time: t}, game ->
  left = if Map.get(game, :phase) == :flying, do: max(0, round(Map.get(game, :deadline) - t)), else: 0

  Map.merge(game, %{
    was: keys,
    time: t,
    readings: [
      {"Land", Map.get(game, :land)},
      {"Birds", Map.get(game, :alive)},
      {"Safe", Map.get(game, :safe)},
      {"Lost", Map.get(game, :lost)},
      {"Seconds", left}
    ]
  })
end

%{
  box: {160, 90},
  ground: :grass,
  kinds: [
    %{name: :birds, shape: :bird, color: :ink, size: 1.4},
    %{name: :hawks, shape: :bird, color: :warm, size: 2.8},
    %{name: :elders, shape: :bird, color: :plum, size: 1.8}
  ],
  obstacles: first.rocks,
  boids: first.boids,
  relations: first.relations,
  keys: %{a: "Fly", b: "Order"},
  game:
    show.(%{
      phase: :flying,
      land: 1,
      deck: deck,
      rocks: first.rocks,
      alive: deck.birds,
      safe: 0,
      lost: 0,
      rest: %{},
      offer: [],
      picked: 0,
      deadline: time,
      time: 0.0,
      was: []
    }),
  step: [fly, choose, view]
}
