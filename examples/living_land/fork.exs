# Living Land, a fork. Grazers eat the food, have young, and die. A young
# gets the genes of its parent with small changes: the weights of its
# rules, its speed and the distance that it sees. Hunters do the same.
# You do not control an animal: you change the land, and see what
# evolves. Up and down: more or less food. Left: a drought. Point, then
# right: a rock. A: 5 grazers. B: 3 hunters. Change a gene or a rule,
# then press Run.

{wide, high} = {140, 80}
# The most animals and the most food of the land: 115 boids at most.
cap = 60
most_food = 55

# The genes of each species: for each gene, its first value and its limits.
genes = %{
  grazers: %{
    speed: {8.0, 3.0, 16.0},
    perception: {10.0, 5.0, 24.0},
    separation: {1.5, 0.0, 5.0},
    cohesion: {0.6, 0.0, 5.0},
    alignment: {0.6, 0.0, 5.0},
    flee: {2.0, 0.0, 6.0},
    food: {1.5, 0.0, 6.0}
  },
  hunters: %{
    speed: {12.0, 4.0, 20.0},
    perception: {16.0, 6.0, 30.0},
    separation: {1.0, 0.0, 5.0},
    chase: {1.5, 0.0, 6.0},
    wander: {0.8, 0.0, 5.0}
  }
}

first = fn species -> Map.new(genes[species], fn {gene, {value, _, _}} -> {gene, value} end) end

# The genes of a young: each gene of its parent with a random change of
# 8 percent of its range at most, in its limits.
mutate = fn species, parent ->
  Map.new(genes[species], fn {gene, {_, min, max}} ->
    {gene, min(max(parent[gene] + (:rand.uniform() * 2 - 1) * 0.08 * (max - min), min), max)}
  end)
end

# The energy that an animal uses in each second: more for a fast animal,
# and for an animal that sees far: this is the cost of a gene.
cost = fn
  :grazers, %{speed: s, perception: p} -> 0.8 + 0.015 * s * s + 0.05 * p
  :hunters, %{speed: s, perception: p} -> 1.2 + 0.012 * s * s + 0.04 * p
end

# The energy of each species: at the start, at most, for a young, and
# from a meal. A hunter also gets a quarter of the energy of its grazer.
energy = %{
  grazers: %{start: 40.0, max: 100.0, birth: 70.0, meal: 20.0},
  hunters: %{start: 80.0, max: 150.0, birth: 110.0, meal: 30.0}
}

# An animal: its genes give its speed, the distance that it sees and
# the weights of its rules. Its data has its genes, its generation, its
# energy, and what it wants of the game: :none, :die, :young (a birth)
# or {:bite, id} (a food or a grazer that it touches).
animal = fn species, pos, g, gen, e, rules, decide ->
  %{
    group: species,
    pos: pos,
    vel: :boids_vec.scale(:boids_vec.random_unit(2), g.speed / 2),
    max_speed: g.speed,
    min_speed: 1.0,
    perception: g.perception,
    max_force: 30,
    rules: rules,
    data: %{genes: g, gen: gen, energy: e, want: :none},
    state: %{cost: cost.(species, g), birth: energy[species].birth, aim: nil, mode: :hunts},
    decide: decide
  }
end

# What an animal wants: each step uses energy, and with no energy it
# dies. It bites what it touches, and keeps the bite until the game
# gives it. With enough energy, it wants a young when the land has a
# place for one (the game tells it).
want = fn e, bite, birth, room, before ->
  cond do
    e <= 0 -> :die
    match?({:bite, _}, before) -> before
    bite != nil -> {:bite, bite}
    e >= birth and room > 0 -> :young
    true -> :none
  end
end

# A grazer goes to the food that it sees (the rule forage), stays with
# the herd, and flees from the hunters.
forage = fn
  %{state: %{aim: {_, _} = aim}} = boid, _near, _seen -> :boids_steer.seek(boid, aim)
  _boid, _near, _seen -> {0.0, 0.0}
end

# Decide: the nearest food is the aim, and a grazer bites the food that
# it touches. The neighbors come in the order of their distance.
graze = fn %{neighbors: near, dt: dt, game: %{room: room}}, %{data: data, state: state} = boid ->
  e = data.energy - state.cost * dt

  {aim, bite} =
    case Enum.find(near, &(&1.group == :food)) do
      %{id: id, pos: p, dist: d} when d <= 1.5 -> {p, id}
      %{pos: p} -> {p, nil}
      nil -> {nil, nil}
    end

  %{boid | data: %{data | energy: e, want: want.(e, bite, state.birth, room, data.want)}, state: %{state | aim: aim}}
end

grazer = fn pos, g, gen, e ->
  animal.(
    :grazers,
    pos,
    g,
    gen,
    e,
    [
      {:avoid, 3.0, %{lookahead: 1.0}},
      {:evade, g.flee, %{target: {:group, :hunters}, radius: g.perception}},
      {forage, g.food},
      {:separation, g.separation, %{radius: 2.5, groups: :same}},
      {:alignment, g.alignment, %{groups: :same}},
      {:cohesion, g.cohesion, %{groups: :same}},
      {:wander, 0.6},
      {:contain, 2.0, %{margin: 6}}
    ],
    graze
  )
end

# A hunter pursues the grazers that it sees. A full hunter does not
# hunt: it walks slowly, at a distance from the other hunters.
hunting = fn
  g, :hunts ->
    [
      {:avoid, 3.0, %{lookahead: 1.0}},
      {:pursue, g.chase, %{target: {:group, :grazers}, max_time: 1.0}},
      {:separation, g.separation, %{radius: 6, groups: [:hunters]}},
      {:wander, g.wander},
      {:contain, 2.0, %{margin: 6}}
    ]

  g, :full ->
    [
      {:avoid, 3.0, %{lookahead: 1.0}},
      {:separation, g.separation, %{radius: 6, groups: [:hunters]}},
      {:wander, g.wander + 0.5},
      {:cruise, 0.5, %{speed: g.speed / 3}},
      {:contain, 2.0, %{margin: 6}}
    ]
end

# Decide: a hunter that is not full bites the grazer that it touches.
# A hunter with 120 energy or more is full. A hunter needs prey for a
# young: the land has 5 grazers or more for each hunter (3 hunters at
# least).
hunt = fn %{neighbors: near, dt: dt, game: %{room: room, prey: prey}}, %{data: data, state: state} = boid ->
  e = data.energy - state.cost * dt

  bite =
    case e < 120.0 and Enum.find(near, &(&1.group == :grazers)) do
      %{id: id, dist: d} when d <= 1.5 -> id
      _ -> nil
    end

  mode = if e >= 120.0, do: :full, else: :hunts
  want = want.(e, bite, state.birth, if(prey, do: room, else: 0), data.want)
  boid = %{boid | data: %{data | energy: e, want: want}, state: %{state | mode: mode}}
  if mode == state.mode, do: boid, else: :boids_boid.update(boid, %{rules: hunting.(data.genes, mode)})
end

young = fn
  :grazers, pos, g, gen, e -> grazer.(pos, g, gen, e)
  :hunters, pos, g, gen, e -> animal.(:hunters, pos, g, gen, e, hunting.(g, :hunts), hunt)
end

spot = fn m -> {m + :rand.uniform() * (wide - 2 * m), m + :rand.uniform() * (high - 2 * m)} end
founder = fn species -> young.(species, spot.(8), first.(species), 0, energy[species].start) end

# A food is a boid with no step (tick manual): it does not move. It
# grows out of the rocks.
in_rock? = fn {x, y}, rocks ->
  Enum.any?(rocks, fn {rx, ry, r} -> (rx - x) * (rx - x) + (ry - y) * (ry - y) < (r + 1) * (r + 1) end)
end

food = fn rocks ->
  p = spot.(4)
  %{kind: :food, group: :food, tick: :manual, pos: if(in_rock?.(p, rocks), do: spot.(4), else: p)}
end

# The steps of the game, at each tick.
# Change: the keys that the person pressed now. Up and down change the
# rate of the food, left starts a drought of 20 seconds, right puts a
# rock at the pointer (the food under it goes), A adds 5 grazers and B
# adds 3 hunters, in the places that the land has.
add = fn world, species, n, room ->
  Enum.count(1..max(min(n, room), 0)//1, fn _ -> match?({:ok, _}, :boids.add(world, founder.(species))) end)
end

change = fn %{world: world, keys: keys, pointer: pointer}, game ->
  game =
    Enum.reduce(keys -- game.last, game, fn
      :up, g ->
        %{g | rate: min(g.rate + 2.0, 20.0)}

      :down, g ->
        %{g | rate: max(g.rate - 2.0, 0.0)}

      :left, g ->
        %{g | drought: 20.0}

      :right, %{rocks: rocks} = g when pointer != :undefined and length(rocks) < 12 ->
        {x, y} = pointer
        :boids.set_obstacle(world, {:rock, length(rocks) + 1}, pointer, 5.0)
        under = for %{id: id, group: :food} <- :boids.near(world, pointer, 5.5), do: :boids.remove(world, id)
        %{g | rocks: rocks ++ [{x, y, 5.0}], food: g.food - length(under)}

      :a, g ->
        k = add.(world, :grazers, 5, g.room)
        %{g | room: g.room - k, grazers: g.grazers + k}

      :b, g ->
        k = add.(world, :hunters, 3, g.room)
        %{g | room: g.room - k, hunters: g.hunters + k}

      _, g ->
        g
    end)

  %{game | last: keys}
end

# Life: the game does what the animals want. A bite of a grazer takes
# its food, and a bite of a hunter takes its grazer. An animal with no
# energy dies. A young gets the genes of its parent with small changes,
# and half of its energy. At each tick, the game reads a quarter of
# the boids: each animal in 0.2 seconds.
event = fn
  world, %{id: id, group: species, data: %{want: :die}}, game ->
    :boids.remove(world, id)
    %{game | :starved => game.starved + 1, species => game[species] - 1}

  world, %{id: id, group: species, data: %{want: {:bite, b}} = data}, game ->
    case :boids.lookup(world, b) do
      {:ok, %{group: prey, data: prey_data}} ->
        :boids.remove(world, b)
        %{meal: meal, max: max} = energy[species]
        e = min(data.energy + meal + Map.get(prey_data, :energy, 0.0) / 4, max)
        :boids.update(world, id, %{data: %{data | energy: e, want: :none}})

        if prey == :food,
          do: %{game | food: game.food - 1},
          else: %{game | eaten: game.eaten + 1, grazers: game.grazers - 1}

      :error ->
        :boids.update(world, id, %{data: %{data | want: :none}})
        game
    end

  world, %{id: id, group: species, pos: pos, data: %{want: :young} = data}, %{room: room} = game when room > 0 ->
    place = :boids_vec.add(pos, :boids_vec.scale(:boids_vec.random_unit(2), 1.5))

    case :boids.add(world, young.(species, place, mutate.(species, data.genes), data.gen + 1, data.energy / 2)) do
      {:ok, _} ->
        :boids.update(world, id, %{data: %{data | energy: data.energy / 2, want: :none}})
        %{game | :born => game.born + 1, :room => room - 1, species => game[species] + 1}

      _ ->
        game
    end

  _world, _row, game ->
    game
end

# Count: after the 4 quarters, the newest generation and the mean
# speed of each species. The speed changes when the genes evolve. The
# game counts the animals at each birth and death.
mean = fn
  [] -> "none"
  speeds -> Float.round(Enum.sum(speeds) / length(speeds), 1)
end

count = fn %{seen: seen, grazers: ng, hunters: nh} = game ->
  alone =
    case {ng, nh} do
      {0, _} -> "No grazer is left: press A. "
      {_, 0} -> "No hunter is left: press B. "
      _ -> ""
    end

  %{
    game
    | seen: [],
      prey: nh < max(3, div(ng, 5)),
      generation: Enum.max([0 | for({_, _, gen} <- seen, do: gen)]),
      speeds: {mean.(for {:grazers, s, _} <- seen, do: s), mean.(for {:hunters, s, _} <- seen, do: s)},
      message:
        alone <>
          "Up or down: more or less food. Left: a drought. Point, then right: a rock. " <>
          "Born #{game.born}, eaten #{game.eaten}, starved #{game.starved}."
  }
end

life = fn %{world: world}, %{turn: turn} = game ->
  rows = Enum.slice(:boids.snapshot(world), turn * 30, 30)
  animals = for %{group: species, data: data} = r <- rows, species != :food, do: {r, species, data}
  game = Enum.reduce(for({r, _, %{want: wish}} <- animals, wish != :none, do: r), game, &event.(world, &1, &2))
  seen = for {_, species, %{genes: %{speed: s}, gen: gen}} <- animals, do: {species, s, gen}
  game = %{game | turn: rem(turn + 1, 4), room: cap + game.food - :boids.count(world), seen: seen ++ game.seen}
  if turn == 3, do: count.(game), else: game
end

# Grow: new food grows at the rate, up to the most food of the land.
# In a drought, no food grows.
grow = fn
  %{dt: dt}, %{drought: dry} = game when dry > 0 ->
    %{game | drought: max(dry - dt, 0.0)}

  %{world: world, dt: dt}, game ->
    new = game.grown + game.rate * dt
    n = max(min(trunc(new), most_food - game.food), 0)
    grew = Enum.count(1..n//1, fn _ -> match?({:ok, _}, :boids.add(world, food.(game.rocks))) end)
    %{game | grown: new - trunc(new), food: game.food + grew}
end

# The end: the readings, and the rocks and the pointer for the page.
finish = fn %{time: t, pointer: pointer}, %{speeds: {sg, sh}} = game ->
  Map.merge(game, %{
    marks: for({x, y, r} <- game.rocks, do: {x, y, :rock, r}) ++ for({x, y} <- [pointer], do: {x, y, :gold, 0.8}),
    readings: [
      {"Time", "#{trunc(t)} s"},
      {"Grazers", game.grazers},
      {"Hunters", game.hunters},
      {"Generation", game.generation},
      {"Food", game.food},
      {"Food rate", if(game.drought > 0, do: "drought #{ceil(game.drought)} s", else: "#{round(game.rate)} a second")},
      {"Grazer speed", sg},
      {"Hunter speed", sh}
    ]
  })
end

%{
  box: {wide, high},
  ground: :grass,
  kinds: [
    %{name: :food, shape: :leaf, color: :leaf, size: 1.2},
    %{name: :grazers, shape: :deer, color: :fur, size: 1.5},
    %{name: :hunters, shape: :wolf, color: :warm, size: 2.4}
  ],
  boids:
    for(_ <- 1..26, do: founder.(:grazers)) ++ for(_ <- 1..4, do: founder.(:hunters)) ++ for(_ <- 1..40, do: food.([])),
  keys: %{a: "5 grazers", b: "3 hunters"},
  game: %{
    grazers: 26,
    hunters: 4,
    food: 40,
    room: cap - 30,
    prey: true,
    rate: 6.0,
    drought: 0.0,
    grown: 0.0,
    rocks: [],
    last: [],
    turn: 0,
    seen: [],
    born: 0,
    eaten: 0,
    starved: 0,
    generation: 0,
    speeds: {8.0, 12.0},
    message: ""
  },
  step: [change, life, grow, finish]
}
