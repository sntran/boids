<!-- notebook: {"language": "elixir", "ground": "snow", "keys": true,
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3},
               {"name": "home", "shape": "penguin", "color": "ink", "size": 2.5}]} -->

# Penguin Trek, chapter 6: The ice map

The world has a map now: a grid of cells, each 5 wide. Each letter of
the map is one cell, and each letter has a terrain. Water stops a
penguin, deep snow makes it slow, and on ice it slides.

This page is a notebook: press **Run** below a cell, or **Run all**. You
can change each cell, and add a cell below each cell. Your changes stay
in this browser.

## The world and the rocks

This cell gets the library, makes the world, and puts the rocks of
chapter 4 in it.

```elixir
Mix.install([{:boids, "~> 0.1"}])

{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}}, wrap: false)

rock = %{blocked: true}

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

## The map

The map is a list of texts: one letter for each cell. The first text is
the row at the top of the world.

```elixir
# A dot is snow, ~ is water, s is deep snow, and i is ice.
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

# The size of the map: its columns and its rows.
{String.length(hd(map)), length(map)}
```

The map has 32 columns and 18 rows of cells. Each cell is 5 wide, so
the map is 160 by 90: the size of the world.

## The terrains

Each letter has a terrain. The data of a terrain is its color on the
page. `?~` is the letter `~`.

```elixir
water = %{blocked: true, opacity: 0.0, data: :cool}
deep_snow = %{speed: 0.5, data: :rock}
ice = %{traction: 0.15, data: :cool}

# The grid of the map, with cells of 5. The grid has its first row at
# the bottom, so the map goes in from its last row.
land =
  :boids_grid.from_rows(Enum.reverse(map), %{
    cell_size: 5.0,
    terrains: %{?~ => water, ?s => deep_snow, ?i => ice}
  })

# The grid goes into the world, with the name land.
:boids.set_grid(world, :land, land)
```

- Water stops a penguin, but a penguin sees across it (`opacity: 0.0`).
- Deep snow makes a penguin slow (`speed: 0.5`).
- On ice, a penguin slides (`traction: 0.15`): it turns, starts and
  stops slowly.
- A letter with no terrain (here, the dot) is open snow.

## The leader and the penguins walk on the map

A boid with `grid: :land` walks on the map. The leader does not need
`act` now: the edges of the map stop it.

```elixir
walk = fn %{vel: vel}, _near, seen ->
  keys = Map.get(seen, :keys, [])
  x = if(:right in keys, do: 1.0, else: 0.0) - if(:left in keys, do: 1.0, else: 0.0)
  y = if(:up in keys, do: 1.0, else: 0.0) - if(:down in keys, do: 1.0, else: 0.0)
  want = :boids_vec.set_norm({x, y}, 6.0)
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end

# The leader of a run before goes first: you can run this cell again.
:boids.remove(world, :leader)

{:ok, leader} =
  :boids.add(world, %{
    id: :leader,
    group: :leader,
    pos: {20.0, 45.0},
    max_speed: 6.0,
    max_force: 40.0,
    # The leader walks on the map: the water and the edges stop it.
    grid: :land,
    rules: [{walk, 1.0}]
  })
```

The rule `walls` of a penguin keeps it away from the water and from the
edges of the map. It takes the place of `contain`.

```elixir
penguin = fn pos ->
  %{
    group: :penguins,
    pos: pos,
    vel: :boids_vec.random_unit(2),
    max_speed: 7.0,
    perception: 15.0,
    grid: :land,
    rules: [
      {:avoid, 3.0},
      # Stay away from the water and from the edges of the map.
      {:walls, 2.0, %{margin: 1.5}},
      {:separation, 2.0, %{radius: 3.0}},
      {:alignment, 0.5},
      {:cohesion, 0.5},
      {:leader, 1.5, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
      {:wander, 0.3}
    ]
  }
end

for n <- 1..20 do
  :boids.remove(world, {:penguin, n})
  pos = {10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70}
  {:ok, _id} = :boids.add(world, Map.put(penguin.(pos), :id, {:penguin, n}))
end

:boids.count(world)
```

Walk to the river. Cross it on a bridge: the bridge of snow in the
middle, or the bridge of ice at the top.

## The nest and the game of chapter 5

```elixir
{x0, y0, x1, y1} = {140, 30, 158, 60}
in_nest = fn {x, y} -> x > x0 and x < x1 and y > y0 and y < y1 end

rest = [
  {:contain, 4.0, %{bounds: {{x0 + 2, y0 + 2}, {x1 - 2, y1 - 2}}, margin: 3.0}},
  {:separation, 2.0, %{radius: 2.5}},
  {:wander, 0.2}
]

home = fn %{world: world, time: time}, game ->
  for %{group: :penguins, id: id, pos: pos} <- :boids.snapshot(world), in_nest.(pos) do
    :boids.update(world, id, %{group: :home, rules: rest})
  end

  safe = Enum.count(:boids.snapshot(world), &(&1.group == :home))
  clock = if safe == 20, do: game.clock, else: round(time)

  message =
    if safe == 20,
      do: "All the penguins are in the nest. You win!",
      else: "Lead the penguins to the nest."

  %{game | clock: clock}
  |> Map.merge(%{readings: [{"In the nest", safe}, {"Time", clock}], message: message})
end

Notebook.game(world, %{clock: 0, zones: [{x0, y0, x1, y1, :gold, "Nest"}]}, home)
```

**Try this.** Make a new bridge: change three `~` of one row of the map
to dots, and run the cell of the map. Then run the cell of the
terrains again (it says "A value above changed"): the world gets the
new map, and the page draws it.

## Your turn

Write the function `terrain_at`. It gets a place `{x, y}`, and gives the
letter of the map at that place.

```elixir
terrain_at = fn {x, y} ->
  # Each cell is 5 wide and 5 high. The text at the top of the map is
  # the row 0, and the text at the bottom (y from 0 to 5) is the row 17.
  # Enum.at(list, n) and String.at(text, n) count from 0.
  "."
end
```

Then run this cell. It tries your function, and tells where the leader
walks now.

```elixir
names = %{"." => "snow", "~" => "water", "s" => "deep snow", "i" => "ice"}

case Enum.map([{87.5, 2.5}, {87.5, 67.5}, {122.5, 72.5}, {10.0, 10.0}], terrain_at) do
  ["~", "i", "s", "."] ->
    {:ok, me} = :boids.lookup(world, :leader)
    "Well done! The leader walks on #{names[terrain_at.(me.pos)]} now."

  other ->
    "For {87.5, 2.5}, {87.5, 67.5}, {122.5, 72.5} and {10.0, 10.0}, your terrain_at gives #{inspect(other)}. It must give [\"~\", \"i\", \"s\", \".\"]."
end
```

In the next chapter, leopard seals swim in the river.
