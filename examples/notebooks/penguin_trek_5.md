<!-- notebook: {"language": "elixir", "ground": "snow", "keys": true,
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3},
               {"name": "home", "shape": "penguin", "color": "ink", "size": 2.5}]} -->

# Penguin Trek, chapter 5: The nest

Now the game has a goal: lead the penguins to the nest at the right side
of the world. A step of the game runs at each tick: it finds the
penguins in the nest, counts them, and tells you when you win.

This page is a notebook: press **Run** below a cell, or **Run all**. You
can change each cell, and add a cell below each cell. Your changes stay
in this browser.

## The world of chapter 4

These three cells make the world of chapter 4: the leader, the rocks and
the penguins.

```elixir
Mix.install([{:boids, "~> 0.1"}])

{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}}, wrap: false)

walk = fn %{vel: vel}, _near, seen ->
  keys = Map.get(seen, :keys, [])
  x = if(:right in keys, do: 1.0, else: 0.0) - if(:left in keys, do: 1.0, else: 0.0)
  y = if(:up in keys, do: 1.0, else: 0.0) - if(:down in keys, do: 1.0, else: 0.0)
  want = :boids_vec.set_norm({x, y}, 6.0)
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end

# After each step, the leader stays in the world.
stay_in = fn %{pos: {x, y}} = boid ->
  %{boid | pos: {min(max(x, 1.0), 159.0), min(max(y, 1.0), 89.0)}}
end

{:ok, leader} =
  :boids.add(world, %{
    id: :leader,
    group: :leader,
    pos: {20.0, 45.0},
    max_speed: 6.0,
    max_force: 40.0,
    rules: [{walk, 1.0}],
    act: stay_in
  })
```

```elixir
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
penguin = fn pos ->
  %{
    group: :penguins,
    pos: pos,
    vel: :boids_vec.random_unit(2),
    max_speed: 7.0,
    perception: 15.0,
    rules: [
      {:avoid, 3.0},
      {:contain, 2.0, %{margin: 5.0}},
      {:separation, 2.0, %{radius: 3.0}},
      {:alignment, 0.5},
      {:cohesion, 0.5},
      {:leader, 1.5, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
      {:wander, 0.3}
    ]
  }
end

for n <- 1..20 do
  # The penguin of a run before goes first: you can run this cell again.
  :boids.remove(world, {:penguin, n})
  pos = {10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70}
  {:ok, _id} = :boids.add(world, Map.put(penguin.(pos), :id, {:penguin, n}))
end

:boids.count(world)
```

## The nest

The nest is a part of the world, from `{x0, y0}` to `{x1, y1}`. A
penguin in the nest stays there, and rests: it gets the rules `rest`.

```elixir
# The nest: a part of the world, from {X0, Y0} to {X1, Y1}.
{x0, y0, x1, y1} = {140, 30, 158, 60}
in_nest = fn {x, y} -> x > x0 and x < x1 and y > y0 and y < y1 end

# The rules of a penguin in the nest: it stays in the nest, and rests.
rest = [
  {:contain, 4.0, %{bounds: {{x0 + 2, y0 + 2}, {x1 - 2, y1 - 2}}, margin: 3.0}},
  {:separation, 2.0, %{radius: 2.5}},
  {:wander, 0.2}
]

{in_nest.({150, 45}), in_nest.({100, 45})}
```

## A step of the game

A step of the game is a function. The game runs it at each tick, with
the tick and the game. It gives the game back, with the changes:

```elixir
# A step of the game: a function of the tick and of the game. It gives
# the game back, with the changes.
home = fn %{world: world, time: time}, game ->
  # A penguin that comes into the nest goes into the group home.
  for %{group: :penguins, id: id, pos: pos} <- :boids.snapshot(world), in_nest.(pos) do
    :boids.update(world, id, %{group: :home, rules: rest})
  end

  safe = Enum.count(:boids.snapshot(world), &(&1.group == :home))
  # The clock stops when you win.
  clock = if safe == 20, do: game.clock, else: round(time)

  message =
    if safe == 20,
      do: "All the penguins are in the nest. You win!",
      else: "Lead the penguins to the nest."

  # The page shows the readings, the message and the zones of the game.
  %{game | clock: clock}
  |> Map.merge(%{readings: [{"In the nest", safe}, {"Time", clock}], message: message})
end

# A step is a function: you can run it, with a tick of the time 0.
home.(%{world: world, time: 0.0}, %{clock: 0})
```

- `:boids.snapshot(world)` is a list of all the boids now.
- `:boids.update(world, id, ...)` changes a boid: here, a penguin in the
  nest goes into the group `home`, and it gets the rules `rest`.
- The keys `readings`, `message` and `zones` of the game go to the page:
  the numbers below the world, the text of the game, and the gold part
  of the nest.

## The game

`Notebook.game/3` starts the game of the world: the game at the start,
and its step. At each tick, it runs the step with the game.

```elixir
Notebook.game(world, %{clock: 0, zones: [{x0, y0, x1, y1, :gold, "Nest"}]}, home)
```

Now lead the penguins to the nest. To play again, press **Run all**.

`Notebook` is a part of this page only. On your computer, the game is a
process of your own: you make it in chapter 12.

**Try this.** Move the nest to the top right corner of the world: change
the cell of the nest, and run it. The cells below it that use the nest
then say "A value above changed": run them again.

## Your turn

The game can have more than one step: a list of steps runs in its
order, at each tick. Write a second step, `on_the_way`. It counts the
penguins on the way (the boids of the group `:penguins`), and adds
`{"On the way", N}` at the end of the readings.

```elixir
on_the_way = fn %{world: world}, game ->
  # Count the boids of the group :penguins in :boids.snapshot(world),
  # and add {"On the way", N} at the end of game.readings.
  game
end
```

Then run this cell. It tries your step, and starts the game again with
the two steps.

```elixir
n = Enum.count(:boids.snapshot(world), &(&1.group == :penguins))

case on_the_way.(%{world: world, time: 0.0}, %{readings: [{"Time", 0}]}) do
  %{readings: [{"Time", 0}, {"On the way", ^n}]} ->
    :ok = Notebook.game(world, %{clock: 0, zones: [{x0, y0, x1, y1, :gold, "Nest"}]}, [home, on_the_way])
    "Well done! The game has two steps now: look at the readings."

  other ->
    "With #{n} penguins on the way, your step gives #{inspect(other)}. Its readings must be [{\"Time\", 0}, {\"On the way\", #{n}}]."
end
```

In the next chapter, the world has a map: water, deep snow and ice.
