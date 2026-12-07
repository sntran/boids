<!-- notebook: {"language": "elixir", "ground": "snow", "keys": true,
     "draw": {"sea": "none"},
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3},
               {"name": "home", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "seals", "shape": "seal", "color": "rock", "size": 3.5}]} -->

# Penguin Trek, chapter 7: Leopard seals

Leopard seals swim in the river, and they hunt the penguins. A seal has a
map of its own: for a seal, the water is open and the land is blocked.
Bring 12 penguins or more to the nest.

This page is a notebook: press **Run** below a cell, or **Run all**. You
can change each cell, and add a cell below each cell. Your changes stay
in this browser.

## The world of chapter 6

These cells make the world of chapter 6: the rocks, the map, the leader
and the penguins.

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

water = %{blocked: true, opacity: 0.0, data: :cool}
deep_snow = %{speed: 0.5, data: :rock}
ice = %{traction: 0.15, data: :cool}

land =
  :boids_grid.from_rows(Enum.reverse(map), %{
    cell_size: 5.0,
    terrains: %{?~ => water, ?s => deep_snow, ?i => ice}
  })

:boids.set_grid(world, :land, land)
```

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
    rules: [{walk, 1.0}]
  })
```

A penguin has one more rule now: `evade`. It runs away from a seal
nearer than 5.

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
      # Run away from a seal nearer than 5.
      {:evade, 1.0, %{target: {:group, :seals}, radius: 5.0}},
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

## The map of the seals

A seal has a map of its own: the same letters, with other terrains. For
a seal, the land and the bridges are blocked, but a seal sees across
them. The water is open. The page does not draw this map: the header of
this notebook has `"draw": {"sea": "none"}`.

```elixir
shore = %{blocked: true, opacity: 0.0}

sea =
  :boids_grid.from_rows(Enum.reverse(map), %{
    cell_size: 5.0,
    terrains: %{?. => shore, ?s => shore, ?i => shore, ?~ => %{}}
  })

:boids.set_grid(world, :sea, sea)
```

## The seals

A leopard seal swims on the map of the sea. The rule `pursue` makes a
seal swim to where a penguin will be.

```elixir
seal = fn pos ->
  %{
    group: :seals,
    pos: pos,
    vel: {0.0, 1.0},
    max_speed: 5.0,
    perception: 20.0,
    grid: :sea,
    rules: [
      {:pursue, 2.0, %{target: {:group, :penguins}}},
      {:walls, 1.0},
      {:wander, 0.5}
    ]
  }
end

# One seal in each part of the river.
places = [{87.5, 80.0}, {92.5, 45.0}, {87.5, 10.0}]

for {pos, n} <- Enum.with_index(places, 1) do
  :boids.remove(world, {:seal, n})
  {:ok, _id} = :boids.add(world, Map.put(seal.(pos), :id, {:seal, n}))
end

:boids.count(world)
```

**Try this.** Make the seals faster: `max_speed` 7. Then run the cell
again. Is the game too hard now?

## The seals catch the penguins

A step of the game catches each penguin that is too near a seal:

```elixir
# A seal catches each penguin nearer than 2: the penguin goes out of
# the world.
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

# Now no seal is near a penguin: the step catches no penguin.
hunt.(%{world: world}, %{lost: 0})
```

- `:boids.remove(world, id)` takes a boid out of the world.
- `uniq: true` keeps each penguin one time: two seals can be near the
  same penguin.

## The nest and the game

The step `home` of chapter 5 counts the penguins that the seals caught,
too. The game has two steps now: a list of steps runs in its order.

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
  # The penguins that are not in the nest, and not lost.
  left = 20 - safe - game.lost
  # The clock stops at the end of the game.
  clock = if left == 0, do: game.clock, else: round(time)

  message =
    cond do
      left > 0 -> "Lead the penguins to the nest. Keep them away from the seals."
      safe >= 12 -> "#{safe} penguins are in the nest. You win!"
      true -> "Only #{safe} penguins are in the nest. Press Run all to try again."
    end

  %{game | clock: clock}
  |> Map.merge(%{readings: [{"In the nest", safe}, {"Lost", game.lost}, {"Time", clock}], message: message})
end

Notebook.game(world, %{clock: 0, lost: 0, zones: [{x0, y0, x1, y1, :gold, "Nest"}]}, [hunt, home])
```

Keep the penguins away from the water near a seal: cross the river
when the seals are far.

## Your turn

Write the function `in_danger`. It gets the place of a penguin and a
list of places of seals. It gives `true` when a seal is nearer than 8 to
the penguin.

```elixir
in_danger = fn pos, seals ->
  # seals is a list of places {x, y}. :boids_vec.dist(a, b) is the
  # distance from a to b.
  false
end
```

Then run this cell. It tries your function, and counts the penguins
near a seal.

```elixir
tries = {
  in_danger.({0.0, 0.0}, [{20.0, 0.0}, {5.0, 3.0}]),
  in_danger.({0.0, 0.0}, [{9.0, 0.0}]),
  in_danger.({0.0, 0.0}, [])
}

case tries do
  {true, false, false} ->
    boids = :boids.snapshot(world)
    seals = for %{group: :seals, pos: pos} <- boids, do: pos
    near = for %{group: :penguins, pos: pos} <- boids, in_danger.(pos, seals), do: pos
    "Well done! #{length(near)} penguins are near a seal now."

  other ->
    "For the three tries, your in_danger gives #{inspect(other)}. It must give {true, false, false}."
end
```

In the next chapter, a storm comes.
