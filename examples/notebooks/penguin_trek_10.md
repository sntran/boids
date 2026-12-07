<!-- notebook: {"language": "elixir", "ground": "snow", "keys": true,
     "draw": {"sea": "none"},
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3},
               {"name": "home", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "seals", "shape": "seal", "color": "rock", "size": 3.5},
               {"name": "chicks", "shape": "chick", "color": "rock", "size": 1.8},
               {"name": "alone", "shape": "chick", "color": "gold", "size": 1.8},
               {"name": "chicks_home", "shape": "chick", "color": "rock", "size": 1.8},
               {"name": "elephants", "shape": "seal", "color": "fur", "size": 5.5}]} -->

# Penguin Trek, chapter 10: Big bodies

An elephant seal sleeps on the ice, on the way to the nest. Its body is
big and blocked: no boid walks through it. The penguins have small
bodies now too.

This page is a notebook: press **Run** below a cell, or **Run all**. You
can change each cell, and add a cell below each cell. Your changes stay
in this browser.

## The ice of chapter 9

These cells make the rocks and the two maps.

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

## Small bodies

A body is a circle with a radius, and a height (`top`). The leader has a
body with a radius of 1, and 1.2 high.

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
    # A body: a circle with a radius of 1, and 1.2 high.
    body: %{radius: 1.0, top: 1.2},
    rules: [{walk, 1.0}, {wind, 0.5}]
  })
```

With bodies, the rule `separation` keeps a space between the edges of
the bodies, so its radius is smaller now. The rule `dodge` moves a
penguin out of the way of a penguin that comes at it.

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
      # The space is now between the edges of the bodies.
      {:separation, 2.0, %{radius: 1.5}},
      # Move out of the way of a penguin that comes at this one.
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

## The chicks and the seals of chapter 9

A chick has a small body too.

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

## The elephant seal

The elephant seal has a big body that is blocked: it stops the other
boids, as a rock that moves.

```elixir
# The elephant seal: a big body that is blocked, 2 high, and hides all
# that is behind it (opacity 1). It moves a little, slowly, and stays
# in its part of the world.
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
:boids.add(world, elephant)
```

- `blocked: true` stops the other boids at the edge of the body.
- `opacity: 1.0` hides all that is behind the body: a leopard seal does
  not see a penguin behind the elephant seal.

Walk the leader to the elephant seal: it stops at its body.

**Try this.** Make the body not blocked: `blocked: false`. Run the cell
again, and walk the leader into the elephant seal.

## The steps and the game of chapter 9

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
Notebook.game(world, game, [hunt, find_alone, weather, home])
```

## Your turn

Write the function `gap`. It gets two boids with bodies, and gives the
distance between the edges of their bodies: the distance between their
centers, less the two radii.

```elixir
gap = fn a, b ->
  # a.pos is the center of a, and a.body.radius is the radius of its
  # body. :boids_vec.dist(p, q) is the distance from p to q.
  0.0
end
```

Then run this cell. It tries your function, and tells how far the
elephant seal is from you.

```elixir
one = %{pos: {0.0, 0.0}, body: %{radius: 1.0}}
two = %{pos: {5.0, 0.0}, body: %{radius: 2.0}}
three = %{pos: {0.0, 2.5}, body: %{radius: 1.5}}

case {gap.(one, two), gap.(one, three)} do
  {a, b} when abs(a - 2.0) < 0.01 and abs(b) < 0.01 ->
    {:ok, me} = :boids.lookup(world, :leader)
    {:ok, big} = :boids.lookup(world, :elephant)
    "Well done! The edge of the elephant seal is #{round(gap.(me, big))} from your edge."

  other ->
    "For the two tries, your gap gives #{inspect(other)}. It must give {2.0, 0.0}."
end
```

In the next chapter, birds fly over the ice.
