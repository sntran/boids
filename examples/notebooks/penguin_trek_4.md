<!-- notebook: {"language": "elixir", "ground": "snow", "keys": true,
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3}]} -->

# Penguin Trek, chapter 4: Rocks

The world has rocks now, and it does not wrap: a penguin that walks off
one side does not come back at the other side. No penguin can walk into
a rock.

This page is a notebook, as in the chapters 1 to 3: press **Run** below
a cell (or **Shift** and **Enter** in the cell) to run it, or **Run
all**. You can change each cell, and add a cell below each cell. Your
changes stay in this browser.

## The leader stays in the world

This cell gets the library, makes the world, and puts the leader in it.
The world does not wrap now (`wrap: false`), so the leader has a second
function: `act`.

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

- `act` is a function of the boid after each step. It gets the boid,
  and gives it back, with the changes: here, a place in the world.
- `min(max(x, 1.0), 159.0)` is `x`, but 1 at the least and 159 at the
  most.

Walk the leader to an edge of the world (use the arrow keys, not in a
cell): it stops there.

## The rocks

A rock is an obstacle of the world: `{X, Y, Radius, Terrain}`. The
terrain `%{blocked: true}` stops each boid. A boid that touches a rock
slides around it.

```elixir
# A rock: its center {X, Y}, its radius, and its terrain. A blocked
# terrain stops each boid.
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

# Each rock goes into the world, with the id {:rock, N}.
for {{x, y, radius, terrain}, n} <- Enum.with_index(rocks, 1) do
  :ok = :boids.set_obstacle(world, {:rock, n}, {x, y}, radius, terrain)
end

length(:boids.obstacles(world))
```

Walk the leader into a rock: the rock stops it.

**Try this.** Add a rock to the list, at `{100, 45}`, with a radius of
8, and run the cell again. To take a rock out of the world, use
`:boids.remove_obstacle(world, {:rock, 8})`.

## The penguins walk around the rocks

The penguins of chapter 3 have two new rules. The rule `avoid` makes a
penguin walk around a rock before it touches it. The rule `contain`
keeps the penguins away from the edges of the world.

```elixir
penguin = fn pos ->
  %{
    group: :penguins,
    pos: pos,
    vel: :boids_vec.random_unit(2),
    max_speed: 7.0,
    perception: 15.0,
    rules: [
      # Walk around the rocks.
      {:avoid, 3.0},
      # Stay 5 or more from the edges of the world.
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

Walk your group past the rocks. **Try this.** Make the weight of
`avoid` 0.0, and run the cell again. Do the penguins touch the rocks
now?

## Your turn

Write the function `near_rock`. It gets a place `{x, y}`, and gives
`true` when the place is nearer than 2 to the edge of a rock of
`rocks`. The edge of a rock is at its radius from its center.

```elixir
near_rock = fn {x, y} ->
  # Look at each rock {rx, ry, radius, _terrain} of rocks.
  # :boids_vec.dist({x, y}, {rx, ry}) is the distance to its center.
  false
end
```

Then run this cell. It tries your function, and counts the penguins
near a rock.

```elixir
case {near_rock.({45, 25.5}), near_rock.({45, 27}), near_rock.({0, 0})} do
  {true, false, false} ->
    near = for %{group: :penguins, pos: pos} <- :boids.snapshot(world), near_rock.(pos), do: pos
    "Well done! #{length(near)} penguins walk near a rock now."

  other ->
    "For {45, 25.5}, {45, 27} and {0, 0}, your near_rock gives #{inspect(other)}. It must give {true, false, false}."
end
```

In the next chapter, the game has a goal: the nest.
