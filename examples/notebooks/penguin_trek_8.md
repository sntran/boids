<!-- notebook: {"language": "elixir", "ground": "snow", "keys": true,
     "draw": {"sea": "none"},
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3},
               {"name": "home", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "seals", "shape": "seal", "color": "rock", "size": 3.5}]} -->

# Penguin Trek, chapter 8: The storm

A storm comes each 30 seconds, for 8 seconds. In the storm, the wind
pushes each penguin to the south, and the penguins walk slowly. The
penguins know the state of the game.

This page is a notebook: press **Run** below a cell, or **Run all**. You
can change each cell, and add a cell below each cell. Your changes stay
in this browser.

## The ice of chapter 7

This cell gets the library, makes the world, and puts the rocks in it.
The next cell makes the map of the land and the map of the seals.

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

## The wind

The third value of a rule, `seen`, has the game in it: a rule can read
the state of the game. Here, the game has the key `storm`. Before the
game starts, the game is an empty map: `Map.get(game, :storm, false)`
then gives `false`.

```elixir
# The wind: a rule of your own that reads the game. In the storm, it
# pushes to the south.
wind = fn _boid, _near, %{game: game} ->
  if Map.get(game, :storm, false), do: {0.0, -5.0}, else: {0.0, 0.0}
end

# Decide: a function of what the penguin sees and of the penguin, before
# its rules, at each step. The penguin sees the game: in the storm, it
# walks slowly.
slow_in_storm = fn %{game: game}, boid ->
  storm = Map.get(game, :storm, false)
  :boids_boid.update(boid, %{max_speed: if(storm, do: 4.0, else: 7.0)})
end

# A rule is a function: try it with a game in the storm.
wind.(nil, [], %{game: %{storm: true}})
```

- A boid can have a `decide` function. It runs before the rules, at
  each step, and it can change the boid: here, its `max_speed`.
- `:boids_boid.update(boid, options)` gives the boid with new options.

## The leader and the penguins

The wind pushes the leader too, but less: its weight is 0.5.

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
    grid: :land,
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
    rules: [
      {:avoid, 3.0},
      {:walls, 2.0, %{margin: 1.5}},
      {:separation, 2.0, %{radius: 3.0}},
      {:alignment, 0.5},
      {:cohesion, 0.5},
      {:leader, 1.5, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
      {:evade, 1.0, %{target: {:group, :seals}, radius: 5.0}},
      # The wind pushes the penguin.
      {wind, 1.0},
      {:wander, 0.3}
    ],
    decide: slow_in_storm
  }
end

for n <- 1..20 do
  :boids.remove(world, {:penguin, n})
  pos = {10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70}
  {:ok, _id} = :boids.add(world, Map.put(penguin.(pos), :id, {:penguin, n}))
end

:boids.count(world)
```

## The seals, the nest and the hunt of chapter 7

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
        %{group: :penguins, id: id, pos: q} <- boids,
        :boids_vec.dist(p, q) < 2.0,
        uniq: true,
        do: id

  for id <- caught, do: :boids.remove(world, id)
  %{game | lost: game.lost + length(caught)}
end

{in_nest.({150, 45}), in_nest.({100, 45})}
```

## The weather

A new step of the game sets `storm` and `soon` in the game. In the
storm, a grey zone covers the world: the snow of the storm.

```elixir
# The weather: a storm in the last 8 seconds of each 30, and a warning
# 3 seconds before it.
weather = fn %{time: time}, game ->
  storm = rem(trunc(time), 30) >= 22
  soon = rem(trunc(time), 30) >= 19 and not storm
  # In the storm, the snow makes the world grey.
  sky = if storm, do: [{0, 0, 160, 90, :rock}], else: []
  %{game | storm: storm, soon: soon, zones: [{x0, y0, x1, y1, :gold, "Nest"} | sky]}
end

# Try the step at the times 10, 20 and 25: storm, soon, and storm.
calm = %{storm: false, soon: false, zones: []}
{weather.(%{time: 10.0}, calm).storm, weather.(%{time: 20.0}, calm).soon, weather.(%{time: 25.0}, calm).storm}
```

## The game

The step `home` tells you when a storm comes. The game has three steps
now, and the game at the start has `storm` and `soon`.

```elixir
home = fn %{world: world, time: time}, game ->
  for %{group: :penguins, id: id, pos: pos} <- :boids.snapshot(world), in_nest.(pos) do
    :boids.update(world, id, %{group: :home, rules: rest})
  end

  safe = Enum.count(:boids.snapshot(world), &(&1.group == :home))
  left = 20 - safe - game.lost
  clock = if left == 0, do: game.clock, else: round(time)

  message =
    cond do
      left > 0 and game.storm -> "A storm! Keep the penguins together."
      left > 0 and game.soon -> "A storm comes! Do not cross a bridge now."
      left > 0 -> "Lead the penguins to the nest. Keep them away from the seals."
      safe >= 12 -> "#{safe} penguins are in the nest. You win!"
      true -> "Only #{safe} penguins are in the nest. Press Run all to try again."
    end

  %{game | clock: clock}
  |> Map.merge(%{readings: [{"In the nest", safe}, {"Lost", game.lost}, {"Time", clock}], message: message})
end

game = %{clock: 0, lost: 0, storm: false, soon: false, zones: [{x0, y0, x1, y1, :gold, "Nest"}]}
Notebook.game(world, game, [hunt, weather, home])
```

**Try this.** Change the direction of the wind: make it push to the
east, `{5.0, 0.0}`. Run the cell of the wind, then the cells of the
leader and of the penguins again (they say "A value above changed").

## Your turn

Write the function `seconds_to_storm`. It gets the time in seconds, and
gives the seconds to the next storm: 0 in a storm.

```elixir
seconds_to_storm = fn time ->
  # The storm comes at the second 22 of each 30. rem(trunc(time), 30)
  # is the second in the 30 now.
  0
end
```

Then run this cell. It tries your function, and adds a step that shows
the seconds to the storm.

```elixir
case Enum.map([0.0, 10.5, 25.0, 31.0], seconds_to_storm) do
  [22, 12, 0, 21] ->
    storm_in = fn %{time: time}, game ->
      %{game | readings: game.readings ++ [{"Storm in", seconds_to_storm.(time)}]}
    end

    :ok = Notebook.game(world, game, [hunt, weather, home, storm_in])
    "Well done! The readings show the seconds to the next storm."

  other ->
    "For the times 0.0, 10.5, 25.0 and 31.0, your function gives #{inspect(other)}. It must give [22, 12, 0, 21]."
end
```

In the next chapter, six penguins have a chick.
