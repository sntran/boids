<!-- notebook: {"language": "elixir", "ground": "snow", "keys": true,
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3}]} -->

# Penguin Trek, chapter 2: You lead

A second penguin is the leader, and you move it with the arrow keys. Its
rule is a function that you write.

This page is a notebook, as in chapter 1: press **Run** below a cell (or
**Shift** and **Enter** in the cell) to run it. **Run** on a cell first
runs the cells above it that did not run.

## The world of chapter 1

This cell gets the library, makes the world, and puts 10 penguins in
it, as in chapter 1. With `wrap: true`, a penguin that goes out at one
side of the world comes in at the other side.

```elixir
Mix.install([{:boids, "~> 0.1"}])

{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}}, wrap: true)

for n <- 1..10 do
  pos = {60 + :rand.uniform() * 40, 30 + :rand.uniform() * 30}
  {:ok, _id} = :boids.add(world, %{id: {:penguin, n}, group: :penguins, pos: pos, max_speed: 4.0, rules: [{:wander, 1.0}]})
end

:boids.count(world)
```

## A rule of your own

A rule of a boid can be a function of yours: `fn boid, near, seen ->
push end`. Each step, the boid calls it with three values:

- `boid`: the boid itself, with its place (`pos`) and its velocity
  (`vel`).
- `near`: the boids that it sees.
- `seen`: what the boid knows. On this page, `seen` has the arrow keys
  that are down (`keys`).

The function gives a push: a vector `{X, Y}` that changes the velocity
of the boid. This function reads the arrow keys:

```elixir
speed = 6.0

walk = fn %{vel: vel}, _near, seen ->
  # The arrow keys that are down. On a computer, seen has no keys: none are down.
  keys = Map.get(seen, :keys, [])
  x = if(:right in keys, do: 1.0, else: 0.0) - if(:left in keys, do: 1.0, else: 0.0)
  y = if(:up in keys, do: 1.0, else: 0.0) - if(:down in keys, do: 1.0, else: 0.0)
  # The velocity that the arrows ask for: the speed, in their direction.
  want = :boids_vec.set_norm({x, y}, speed)
  # The push changes the velocity now into the velocity that the arrows ask for.
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end
```

- `want` is the velocity that the arrows ask for: a length of `speed`,
  in the direction of the arrows. With no arrow down, `want` is
  `{0, 0}`: stop.
- The push is the difference between `want` and the velocity now, four
  times. So the leader turns, starts and stops quickly.

## Try the rule

A rule is a function, so you can call it before a boid uses it. Here,
the rule gets a boid that stands still, with the right arrow down; then
a boid that walks to the right at a speed of 6, with no arrow down.

```elixir
[
  walk.(%{vel: {0.0, 0.0}}, [], %{keys: [:right]}),
  walk.(%{vel: {6.0, 0.0}}, [], %{keys: []})
]
```

The first push is to the right: the boid starts to walk. The second push
is to the left: the boid stops.

## The leader

The leader is a penguin of the group `:leader`, which the page draws in
red. Its id is the name `:leader`.

```elixir
{:ok, leader} =
  :boids.add(world, %{
    id: :leader,
    group: :leader,
    pos: {20.0, 45.0},
    max_speed: speed,
    max_force: 40.0,
    rules: [{walk, 1.0}]
  })
```

Now press the arrow keys (not in a cell): the leader walks. On a phone,
use the arrows on the world.

- `max_force` is the largest push that the boid takes in one second. A
  large `max_force` lets the leader turn quickly.
- The other penguins do not follow the leader yet. That is chapter 3.

**Try this.** Make `speed` 12 in the cell of `walk`, and run that cell.
Then run the next cell: it gives the leader the new rule, and a
`max_speed` of the new speed.

```elixir
:boids.update(world, leader, %{rules: [{walk, 1.0}], max_speed: speed})
```

The world does not start again: the leader walks faster from where it
is.

## Your turn

Write a rule that makes a penguin walk in a circle. The push of the rule
is to the left of the velocity of the penguin: the penguin turns left
all the time, and its speed does not change.

To get the left of a vector, turn it a quarter of a circle: the left of
`{1, 0}` is `{0, 1}`, and the left of `{0, 1}` is `{-1, 0}`.

```elixir
circle = fn %{vel: {vx, vy}}, _near, _seen ->
  # Give a push to the left of the velocity {vx, vy}.
  {0.0, 0.0}
end
```

Then run this cell. It tries your rule, and gives it to the penguin
`{:penguin, 1}`.

```elixir
{x, y} = circle.(%{vel: {2.0, 0.0}}, [], %{})

if abs(x) < 0.01 and y > 0 do
  :boids.update(world, {:penguin, 1}, %{vel: {4.0, 0.0}, rules: [{circle, 0.3}]})
  "Well done! The penguin {:penguin, 1} walks in a circle."
else
  "For a velocity of {2.0, 0.0}, your push is #{inspect({x, y})}. The left of {2.0, 0.0} is {0.0, 2.0}."
end
```

The weight `0.3` makes the push smaller: the circle is larger. Make it
1.0, and run the cell again.

In the next chapter, the penguins follow the leader.
