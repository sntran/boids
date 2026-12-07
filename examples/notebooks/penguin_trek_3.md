<!-- notebook: {"language": "elixir", "ground": "snow", "keys": true,
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3}]} -->

# Penguin Trek, chapter 3: The group

Now there are 20 penguins. Each penguin stays near the penguins that it
sees, and follows the leader when it sees the leader. Walk near a
penguin to get it into your group.

This page is a notebook, as in the chapters 1 and 2: press **Run**
below a cell (or **Shift** and **Enter** in the cell) to run it. You can
change each cell, and add a cell below each cell (**Add a cell**). Your
changes stay in this browser.

## The leader of chapter 2

This cell gets the library, makes the world, and puts the leader in it,
with the rule `walk` of chapter 2. Use the arrow keys (not in a cell)
to move it.

```elixir
Mix.install([{:boids, "~> 0.1"}])

{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}}, wrap: true)

walk = fn %{vel: vel}, _near, seen ->
  keys = Map.get(seen, :keys, [])
  x = if(:right in keys, do: 1.0, else: 0.0) - if(:left in keys, do: 1.0, else: 0.0)
  y = if(:up in keys, do: 1.0, else: 0.0) - if(:down in keys, do: 1.0, else: 0.0)
  want = :boids_vec.set_norm({x, y}, 6.0)
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end

{:ok, leader} =
  :boids.add(world, %{
    id: :leader,
    group: :leader,
    pos: {20.0, 45.0},
    max_speed: 6.0,
    max_force: 40.0,
    rules: [{walk, 1.0}]
  })
```

## The rules of a flock

A penguin of the group has four rules of the library, and a little
`wander`. Each rule has a weight: how strong it is. Here are the
weights:

```elixir
# Keep a small space from the other penguins.
separation = 2.0
# Walk in the direction of the penguins near it.
alignment = 0.5
# Stay near the penguins that it sees.
cohesion = 0.5
# Walk behind the leader, when it sees the leader.
follow = 1.5
```

- `separation`, `alignment` and `cohesion` are the three rules of a
  flock. Together, they make a group that walks as one.
- `follow` is the weight of the rule `leader`: walk 4 behind the
  leader.

## A penguin of the group

`penguin` is a function that makes the options of a penguin at a place.
A rule is `{name, weight}`, or `{name, weight, options}`.

```elixir
penguin = fn pos ->
  %{
    group: :penguins,
    pos: pos,
    vel: :boids_vec.random_unit(2),
    max_speed: 7.0,
    # A penguin sees 15 around it.
    perception: 15.0,
    rules: [
      {:separation, separation, %{radius: 3.0}},
      {:alignment, alignment},
      {:cohesion, cohesion},
      {:leader, follow, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
      {:wander, 0.3}
    ]
  }
end
```

- `perception` is how far a penguin sees. A penguin far from the leader
  does not follow it.
- `separation` keeps a space of 3 (`radius`) around a penguin.

A function gives a value, so you can look at the rules of a penguin
before you add it:

```elixir
for rule <- penguin.({50.0, 40.0}).rules, do: {elem(rule, 0), elem(rule, 1)}
```

## The group

This cell adds 20 penguins, at random places in the left half of the
world. Each one has the id `{:penguin, N}`.

```elixir
for n <- 1..20 do
  pos = {10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70}
  {:ok, _id} = :boids.add(world, Map.put(penguin.(pos), :id, {:penguin, n}))
end

:boids.count(world)
```

Now walk near a penguin: it follows you, and the penguins near it
follow it.

## Who follows you?

`:boids.near/3` gives the boids near a place. This cell counts the
penguins in 15 of the leader: the penguins that see you.

```elixir
{:ok, me} = :boids.lookup(world, :leader)
group = for boid <- :boids.near(world, me.pos, 15.0), boid.group == :penguins, do: boid
"#{length(group)} penguins see you."
```

Walk near more penguins, and run the cell again.

## Change the weights

This cell gives each penguin the rules of `penguin` again, with the
weights now. The world does not start again: the group changes while
it walks.

```elixir
Enum.each(1..20, fn n ->
  :boids.update(world, {:penguin, n}, %{rules: penguin.({0.0, 0.0}).rules})
end)
```

**Try this.** Make `cohesion` 0.0 in the cell of the weights, and run
that cell. The cells that use the weights then say "A value above
changed". Run the cell of `penguin`, then this cell. What does the group
do now? Then make `separation` 0.0.

The cell that adds the penguins says it too: its penguins have the old
weights. Do not run it again (the penguins are there already): this
cell gives them the new rules.

## Your turn

`cohesion` pushes a penguin to the center of the penguins that it sees.
The center of some places is their mean: add the places, then divide by
the number of places.

Write the function `center`. It gets a list of places `[{x, y}, ...]`,
and gives their center.

```elixir
center = fn places ->
  # Add the places, then divide each part by length(places).
  {0.0, 0.0}
end
```

Then run this cell. It tries your function, and gives the center of
the penguins that see you.

```elixir
case center.([{0.0, 0.0}, {4.0, 2.0}, {2.0, 4.0}]) do
  {x, y} when abs(x - 2.0) < 0.01 and abs(y - 2.0) < 0.01 ->
    {:ok, me} = :boids.lookup(world, :leader)
    places = for boid <- :boids.near(world, me.pos, 15.0), boid.group == :penguins, do: boid.pos

    if places == [] do
      "Well done! No penguin sees you now: walk near the group, and run this cell again."
    else
      {cx, cy} = center.(places)
      "Well done! #{length(places)} penguins see you, and their center is at {#{round(cx)}, #{round(cy)}}."
    end

  other ->
    "For [{0, 0}, {4, 2}, {2, 4}], your center is #{inspect(other)}. The center is {2.0, 2.0}."
end
```

In the next chapter, there are rocks on the ice.
