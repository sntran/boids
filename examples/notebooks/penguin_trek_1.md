<!-- notebook: {"language": "elixir", "ground": "snow",
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5}]} -->

# Penguin Trek, chapter 1: One penguin

In this tutorial, you make a game with boids: you lead a group of
penguins across the ice to their nest. In this first chapter, you make a
world, and you put penguins in it.

This page is a notebook. Each box of code is a cell. Press **Run** below
a cell (or **Shift** and **Enter** in the cell) to run it, and see what
it does in the world beside the text. Run the cells in
their order. Then change a cell, and run it again: the world changes
while it moves.

## The library

The first cell gets the library `boids`.

```elixir
Mix.install([{:boids, "~> 0.1"}])
```

The library is already on this page, so here this cell does nothing. On
your computer, the same cell gets the library in Livebook, or in `iex`.

## A world

A world is a box where the boids move. This world is 160 wide and 90
high.

```elixir
{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}})
```

The ice shows beside the text. The variable `world` is the process of
the world: the next cells use it.

## One penguin

A boid is a thing that moves by its rules. Put a penguin at the center
of the world. It has no rules (`rules: []`), so it stands still.

```elixir
{:ok, pingu} = :boids.add(world, %{id: :pingu, group: :penguins, pos: {80, 45}, rules: []})
```

- `id` is the name of the boid. `pingu` is now `:pingu`.
- `group` tells what the boid is. The page draws each boid of the group
  `:penguins` as a penguin.
- `pos` is the place of the boid: `{X, Y}`. `{0, 0}` is the bottom left
  corner of the world.

## Make it walk

The rule `wander` makes a boid walk, and change its direction a little at
a time. Give the rule to the penguin.

```elixir
:boids.update(world, pingu, %{rules: [{:wander, 1.0}]})
```

The world does not start again: the penguin starts to walk from where it
stands. The number `1.0` is the weight of the rule: how strongly the rule
pushes the boid.

## Faster

`max_speed` is the largest distance that a boid walks in one second. It
is `10.0` when you do not give it.

```elixir
:boids.update(world, pingu, %{max_speed: 20.0})
```

**Try this.** Make the weight of `wander` 3.0 in the cell above this
one, and run it again. Then make `max_speed` 2.0. What changes?

## More penguins

A `for` runs its code one time for each number. This cell puts 19 more
penguins in the world, each at a random place.

```elixir
for n <- 1..19 do
  x = 10 + :rand.uniform() * 140
  y = 10 + :rand.uniform() * 70
  {:ok, _id} = :boids.add(world, %{id: {:penguin, n}, group: :penguins, pos: {x, y}, rules: [{:wander, 1.0}]})
end

:boids.count(world)
```

The value of the cell is its last line: the number of boids in the world.

## Read the world

`:boids.lookup/2` gives what the world knows about a boid now: its place
(`pos`) and its velocity (`vel`, how far it goes in one second, in X and
in Y).

```elixir
{:ok, me} = :boids.lookup(world, pingu)
me.pos
```

Run this cell some times: the place changes, because the penguin walks.

## Your turn

Make all the penguins slow: give each one a `max_speed` of 2.0.
`:boids.snapshot(world)` gives a list with each boid of the world, and
`boid.id` is the id of a boid. Write your code in this cell, and run it.

```elixir
for boid <- :boids.snapshot(world) do
  # Change the speed of the boid here.
  boid.id
end
```

Then run this cell. It tells you when all the penguins walk slowly.
`:boids.boid/2` gives all the options of one boid.

```elixir
speeds =
  for boid <- :boids.snapshot(world) do
    {:ok, options} = :boids.boid(world, boid.id)
    options.max_speed
  end

case Enum.max(speeds) do
  fastest when fastest <= 2.0 -> "Well done! All the penguins walk slowly."
  fastest -> "One penguin has a max_speed of #{fastest}. Make each one slower."
end
```

In the next chapter, you lead the penguins: a second penguin is the leader,
and you move it with the arrow keys.
