<!-- notebook: {"language": "elixir", "ground": "snow", "keys": true,
     "draw": {"sea": "none"},
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3},
               {"name": "home", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "seals", "shape": "seal", "color": "rock", "size": 3.5},
               {"name": "chicks", "shape": "chick", "color": "rock", "size": 1.8},
               {"name": "alone", "shape": "chick", "color": "gold", "size": 1.8},
               {"name": "chicks_home", "shape": "chick", "color": "rock", "size": 1.8},
               {"name": "elephants", "shape": "seal", "color": "fur", "size": 5.5},
               {"name": "skuas", "shape": "bird", "color": "fur", "size": 2.4}]} -->

# Penguin Trek, chapter 11: Birds from the sky

Two skuas fly over the ice. A skua is a bird: its body is high in the
air. A skua takes a chick that has no grown penguin near it. Keep the
chicks near the grown penguins.

This page is a notebook: press **Run** below a cell, or **Run all**. You
can change each cell, and add a cell below each cell. Your changes stay
in this browser.

## The rocks are 3 high

The rocks have a height now: `top: 3.0`. A rock stops each boid that is
not over it, and it hides a penguin from a leopard seal in the water,
but not from a bird above it.

```elixir
Mix.install([{:boids, "~> 0.1"}])

{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}}, wrap: false)

# A blocked terrain stops each boid that is not over it: a rock is 3 high.
rock = %{blocked: true, top: 3.0}

rocks = [
  {45, 20, 4, rock},
  {50, 66, 5, rock},
  {70, 42, 6, rock},
  {112, 16, 4, rock},
  {124, 46, 4, rock},
  {132, 24, 3, rock},
  {136, 76, 4, rock}
]

for {{x, y, radius, terrain}, n} <- Enum.with_index(rocks, 1) do
  :ok = :boids.set_obstacle(world, {:rock, n}, {x, y}, radius, terrain)
end

length(:boids.obstacles(world))
```

The next cell makes the two maps of chapter 7.

```elixir
map = [
  ".................~~~............",
  "................~~~.............",
  "................~~~....sss......",
  ".................~~~..sssss.....",
  ".................iii..sssss.....",
  ".................~~~...sss......",
  "..................~~~...........",
  "..................~~~...........",
  ".................~~~............",
  "................~~~.............",
  "................~~~.............",
  ".................~~~............",
  ".................~~~............",
  "................................",
  "................................",
  ".................~~~............",
  ".................~~~............",
  "................~~~............."
]

water = %{blocked: true, opacity: 0.0, data: :cool}
deep_snow = %{speed: 0.5, data: :rock}
ice = %{traction: 0.15, data: :cool}
shore = %{blocked: true, opacity: 0.0}
rows = Enum.reverse(map)

land = :boids_grid.from_rows(rows, %{cell_size: 5.0, terrains: %{?~ => water, ?s => deep_snow, ?i => ice}})
sea = :boids_grid.from_rows(rows, %{cell_size: 5.0, terrains: %{?. => shore, ?s => shore, ?i => shore, ?~ => %{}}})

:ok = :boids.set_grid(world, :land, land)
:boids.set_grid(world, :sea, sea)
```

## The leader, the penguins and the chicks of chapter 10

```elixir
wind = fn _boid, _near, %{game: game} ->
  if Map.get(game, :storm, false), do: {0.0, -5.0}, else: {0.0, 0.0}
end

slow_in_storm = fn %{game: game}, boid ->
  storm = Map.get(game, :storm, false)
  :boids_boid.update(boid, %{max_speed: if(storm, do: 4.0, else: 7.0)})
end

walk = fn %{vel: vel}, _near, seen ->
  keys = Map.get(seen, :keys, [])
  x = if(:right in keys, do: 1.0, else: 0.0) - if(:left in keys, do: 1.0, else: 0.0)
  y = if(:up in keys, do: 1.0, else: 0.0) - if(:down in keys, do: 1.0, else: 0.0)
  want = :boids_vec.set_norm({x, y}, 6.0)
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end

:boids.remove(world, :leader)

{:ok, leader} =
  :boids.add(world, %{
    id: :leader,
    group: :leader,
    pos: {20.0, 45.0},
    max_speed: 6.0,
    max_force: 40.0,
    grid: :land,
    body: %{radius: 1.0, top: 1.2},
    rules: [{walk, 1.0}, {wind, 0.5}]
  })
```

```elixir
penguin = fn pos ->
  %{
    group: :penguins,
    pos: pos,
    vel: :boids_vec.random_unit(2),
    max_speed: 7.0,
    perception: 15.0,
    grid: :land,
    body: %{radius: 0.8, top: 1.0},
    rules: [
      {:avoid, 3.0},
      {:walls, 2.0, %{margin: 1.5}},
      {:separation, 2.0, %{radius: 1.5}},
      {:dodge, 1.0},
      {:alignment, 0.5},
      {:cohesion, 0.5},
      {:leader, 1.5, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
      {:evade, 1.0, %{target: {:group, :seals}, radius: 5.0}},
      {wind, 1.0},
      {:wander, 0.3}
    ],
    decide: slow_in_storm
  }
end

places = for _ <- 1..20, do: {10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70}

for {pos, n} <- Enum.with_index(places, 1) do
  :boids.remove(world, {:penguin, n})
  {:ok, _id} = :boids.add(world, Map.put(penguin.(pos), :id, {:penguin, n}))
end

:boids.count(world)
```

```elixir
chick_rules = [
  {:avoid, 3.0},
  {:walls, 2.0, %{margin: 1.5}},
  {:separation, 1.5, %{radius: 0.8}},
  {{:leader, :parent}, 2.0, %{target: {:related, :parent}, distance: 2.0, slow_radius: 3.0}},
  {{:leader, :you}, 0.8, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
  {:evade, 1.0, %{target: {:group, :seals}, radius: 5.0}},
  {wind, 1.0},
  {:wander, 0.2}
]

chick = fn n, {x, y} ->
  %{
    id: {:chick, n},
    group: :chicks,
    pos: {x - 2.0, y},
    max_speed: 7.0,
    perception: 12.0,
    grid: :land,
    body: %{radius: 0.5, top: 0.6},
    rules: chick_rules,
    decide: slow_in_storm
  }
end

chicks = 1..6

for n <- chicks do
  :boids.remove(world, {:chick, n})
  {:ok, _id} = :boids.add(world, chick.(n, Enum.at(places, n - 1)))
  :boids.relate(world, {:chick, n}, :parent, {:penguin, n})
end

:boids.count(world)
```

```elixir
seal = fn pos ->
  %{
    group: :seals,
    pos: pos,
    vel: {0.0, 1.0},
    max_speed: 5.0,
    perception: 20.0,
    grid: :sea,
    rules: [{:pursue, 2.0, %{target: {:group, :penguins}}}, {:walls, 1.0}, {:wander, 0.5}]
  }
end

for {pos, n} <- Enum.with_index([{87.5, 80.0}, {92.5, 45.0}, {87.5, 10.0}], 1) do
  :boids.remove(world, {:seal, n})
  {:ok, _id} = :boids.add(world, Map.put(seal.(pos), :id, {:seal, n}))
end

:boids.count(world)
```

## The seals and the elephant seal of chapter 10

```elixir
elephant = %{
  id: :elephant,
  group: :elephants,
  pos: {118.0, 32.0},
  max_speed: 0.6,
  grid: :land,
  body: %{radius: 4.0, blocked: true, opacity: 1.0, top: 2.0},
  rules: [
    {:contain, 2.0, %{bounds: {{106, 14}, {134, 60}}, margin: 4.0}},
    {:wander, 0.3}
  ]
}

:boids.remove(world, :elephant)
{:ok, :elephant} = :boids.add(world, elephant)
:boids.count(world)
```

## The skuas

A skua has no grid: it flies over the water, the rocks and the elephant
seal, and it sees over them. Its body is high: from the height 6 to the
height 6.5.

```elixir
# A skua flies high, and hunts the chicks that it sees.
skua = fn pos ->
  %{
    group: :skuas,
    pos: pos,
    vel: {3.0, 0.0},
    max_speed: 9.0,
    perception: 30.0,
    # The body of a bird: from the height 6 to the height 6.5.
    body: %{radius: 0.8, bottom: 6.0, top: 6.5},
    rules: [
      {{:pursue, :chicks}, 1.5, %{target: {:group, :chicks}}},
      {{:pursue, :alone}, 1.5, %{target: {:group, :alone}}},
      {:contain, 2.0, %{margin: 8.0}},
      {:separation, 1.0, %{radius: 8.0}},
      {:wander, 0.8}
    ]
  }
end

for {pos, n} <- Enum.with_index([{40.0, 85.0}, {120.0, 5.0}], 1) do
  :boids.remove(world, {:skua, n})
  {:ok, _id} = :boids.add(world, Map.put(skua.(pos), :id, {:skua, n}))
end

:boids.count(world)
```

**Try this.** Make the skuas fly lower: `bottom: 2.0, top: 2.5`, and run
the cell again. Can a skua see over the rocks now?

## A skua takes a chick

A new step: a skua takes a chick that is alone, with no grown penguin
near it.

```elixir
# A skua takes each chick nearer than 2 to it, when no grown penguin is
# nearer than 4 to the chick: the grown penguins keep the chicks safe.
snatch = fn %{world: world}, game ->
  boids = :boids.snapshot(world)
  guards = for %{group: group, pos: pos} <- boids, group in [:penguins, :leader], do: pos

  caught =
    for %{group: :skuas, pos: p} <- boids,
        %{group: group, id: id, pos: q} <- boids,
        group in [:chicks, :alone],
        :boids_vec.dist(p, q) < 2.0,
        not Enum.any?(guards, &(:boids_vec.dist(&1, q) < 4.0)),
        uniq: true,
        do: id

  for id <- caught, do: :boids.remove(world, id)
  %{game | lost: game.lost + length(caught)}
end

# Now no skua is near a chick: the step takes no chick.
snatch.(%{world: world}, %{lost: 0})
```

## The steps and the game of chapter 10

```elixir
{x0, y0, x1, y1} = {140, 30, 158, 60}
in_nest = fn {x, y} -> x > x0 and x < x1 and y > y0 and y < y1 end

rest = [
  {:contain, 4.0, %{bounds: {{x0 + 2, y0 + 2}, {x1 - 2, y1 - 2}}, margin: 3.0}},
  {:separation, 2.0, %{radius: 2.5}},
  {:wander, 0.2}
]

hunt = fn %{world: world}, game ->
  boids = :boids.snapshot(world)

  caught =
    for %{group: :seals, pos: p} <- boids,
        %{group: group, id: id, pos: q} <- boids,
        group in [:penguins, :chicks, :alone],
        :boids_vec.dist(p, q) < 2.0,
        uniq: true,
        do: id

  for id <- caught, do: :boids.remove(world, id)
  %{game | lost: game.lost + length(caught)}
end

weather = fn %{time: time}, game ->
  storm = rem(trunc(time), 30) >= 22
  soon = rem(trunc(time), 30) >= 19 and not storm
  sky = if storm, do: [{0, 0, 160, 90, :rock}], else: []
  %{game | storm: storm, soon: soon, zones: [{x0, y0, x1, y1, :gold, "Nest"} | sky]}
end

goals = for i <- 28..31, j <- 6..11, do: {i, j}
:ok = :boids.set_field(world, :home, :boids_field.new(land, goals))
alone_rules = [{:flow, 0.6, %{field: {:named, :home}}} | chick_rules]

find_alone = fn %{world: world}, game ->
  for %{group: :chicks, id: id} <- :boids.snapshot(world), :boids.related(world, id, :parent) == [] do
    :boids.update(world, id, %{group: :alone, rules: alone_rules})
  end

  game
end

{in_nest.({150, 45}), in_nest.({100, 45})}
```

```elixir
total = 20 + Enum.count(chicks)

home = fn %{world: world, time: time}, game ->
  for %{group: group, id: id, pos: pos} <- :boids.snapshot(world),
      group in [:penguins, :chicks, :alone],
      in_nest.(pos) do
    :boids.update(world, id, %{group: if(group == :penguins, do: :home, else: :chicks_home), rules: rest})
  end

  boids = :boids.snapshot(world)
  safe = Enum.count(boids, &(&1.group == :home))
  safe_chicks = Enum.count(boids, &(&1.group == :chicks_home))
  left = total - safe - safe_chicks - game.lost
  clock = if left == 0, do: game.clock, else: round(time)

  message =
    cond do
      left > 0 and game.storm -> "A storm! Keep the penguins together."
      left > 0 and game.soon -> "A storm comes! Do not cross a bridge now."
      left > 0 -> "Lead the penguins and the chicks to the nest."
      safe >= 12 -> "#{safe} penguins and #{safe_chicks} chicks are in the nest. You win!"
      true -> "Only #{safe} penguins are in the nest. Press Run all to try again."
    end

  %{game | clock: clock}
  |> Map.merge(%{
    readings: [{"Penguins", safe}, {"Chicks", safe_chicks}, {"Lost", game.lost}, {"Time", clock}],
    message: message
  })
end

game = %{clock: 0, lost: 0, storm: false, soon: false, zones: [{x0, y0, x1, y1, :gold, "Nest"}]}
Notebook.game(world, game, [hunt, snatch, find_alone, weather, home])
```

Keep the chicks near the grown penguins: the grown penguins keep them
safe.

## Your turn

A body has a bottom and a top: its heights. Write the function `over`.
It gets two bodies, and gives `true` when the first body is all above
the second: its bottom is higher than the top of the second.

```elixir
over = fn a, b ->
  # a.bottom and a.top are the heights of the body a.
  false
end
```

Then run this cell. It tries your function, and tells if the skuas fly
over the rocks.

```elixir
high = %{bottom: 6.0, top: 6.5}
low = %{bottom: 2.0, top: 2.5}
stone = %{bottom: 0.0, top: 3.0}

case {over.(high, stone), over.(low, stone), over.(stone, low)} do
  {true, false, false} ->
    {:ok, %{body: body}} = :boids.lookup(world, {:skua, 1})

    if over.(body, stone),
      do: "Well done! The skuas fly over the rocks: a rock does not hide a chick from a skua.",
      else: "Well done! The skuas fly lower than the top of the rocks now: a rock hides a chick from a skua."

  other ->
    "For the three tries, your over gives #{inspect(other)}. It must give {true, false, false}."
end
```

This is the last chapter of the game in the playground. In chapter 12,
the game is a program of your own: each kind of boid is a module.
