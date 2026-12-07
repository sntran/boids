<!-- notebook: {"language": "elixir", "ground": "snow", "keys": true,
     "draw": {"sea": "none"},
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3},
               {"name": "home", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "seals", "shape": "seal", "color": "rock", "size": 3.5},
               {"name": "chicks", "shape": "chick", "color": "rock", "size": 1.8},
               {"name": "alone", "shape": "chick", "color": "gold", "size": 1.8},
               {"name": "chicks_home", "shape": "chick", "color": "rock", "size": 1.8}]} -->

# Penguin Trek, chapter 9: Chicks

Six penguins have a chick. A chick walks behind its parent: the two have
a relation. When a seal catches a parent, its chick is alone, and it
finds the way to the nest by itself.

This page is a notebook: press **Run** below a cell, or **Run all**. You
can change each cell, and add a cell below each cell. Your changes stay
in this browser.

## The world of chapter 8

These cells make the world of chapter 8: the rocks, the two maps, and
the leader with the wind.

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
    rules: [{walk, 1.0}, {wind, 0.5}]
  })
```

## The penguins

Each penguin has an id: `{:penguin, 1}` to `{:penguin, 20}`. The list
`places` keeps their places at the start, for the chicks.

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

## A chick

A chick walks behind the boid that it has the relation `parent` to. A
rule can have a name with a tag, `{Name, Tag}`: here, the chick has two
rules `leader`.

```elixir
chick_rules = [
  {:avoid, 3.0},
  {:walls, 2.0, %{margin: 1.5}},
  {:separation, 1.5, %{radius: 1.5}},
  # Walk 2 behind the parent. With no parent, this rule gives no push.
  {{:leader, :parent}, 2.0, %{target: {:related, :parent}, distance: 2.0, slow_radius: 3.0}},
  # Follow the leader too, but less.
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
    rules: chick_rules,
    decide: slow_in_storm
  }
end

# A chick starts 2 to the left of its parent.
chick.(1, {50.0, 40.0}).pos
```

- The target `{:related, :parent}` is the boid that the chick has the
  relation `parent` to. The chick walks 2 behind it.

## The chicks and their parents

A relation joins two boids: `{From, Label, To}`. Each chick has the
relation `parent` to a penguin.

```elixir
# The chicks of the penguins 1 to 6, beside their parents.
chicks = 1..6

for n <- chicks do
  :boids.remove(world, {:chick, n})
  {:ok, _id} = :boids.add(world, chick.(n, Enum.at(places, n - 1)))
  # The relation {From, Label, To}: the chick has the parent penguin N.
  :boids.relate(world, {:chick, n}, :parent, {:penguin, n})
end

# :boids.related/3 gives the list of the boids that a boid has a relation to.
[parent] = :boids.related(world, {:chick, 1}, :parent)
parent
```

**Try this.** Make the chicks 12: `chicks = 1..12`. Run the cell, then
the cells below it that say "A value above changed".

## The seals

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

## The way home

When a seal catches a parent, the chick is alone. A chick alone knows
the way to the nest: a field of directions points along the shortest
way, around the water.

```elixir
# The goals of the field are the cells of the nest: the columns 28 to 31
# and the rows 6 to 11 of the grid.
goals = for i <- 28..31, j <- 6..11, do: {i, j}
way_home = :boids_field.new(land, goals)
:ok = :boids.set_field(world, :home, way_home)

# A chick alone also walks on the way to the nest: the field home of
# the world.
alone_rules = [{:flow, 0.6, %{field: {:named, :home}}} | chick_rules]

# The way from the start of the leader to the nest. The field gives its
# cost in cells (one cell of snow costs 1), and a cell is 5 wide.
round(:boids_field.distance(way_home, {20.0, 45.0}) * 5)
```

The line from the start of the leader to the nest is 120 long. The way
is longer: it goes around the water, on a bridge.

## The steps of chapter 8

The step `hunt` catches the chicks too.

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

{in_nest.({150, 45}), in_nest.({100, 45})}
```

## A chick alone

A new step finds the chicks that have lost their parent.

```elixir
# A chick that has lost its parent goes into the group alone, with the
# rules of a chick alone. A boid that goes out of the world loses its
# relations: the chick has no parent now.
find_alone = fn %{world: world}, game ->
  for %{group: :chicks, id: id} <- :boids.snapshot(world), :boids.related(world, id, :parent) == [] do
    :boids.update(world, id, %{group: :alone, rules: alone_rules})
  end

  game
end

# The chicks alone now.
Enum.count(:boids.snapshot(world), &(&1.group == :alone))
```

A chick alone is gold on the page, so that you can find it.

## The game

The step `home` counts the chicks in the nest too.

```elixir
# All the penguins and the chicks.
total = 20 + Enum.count(chicks)

home = fn %{world: world, time: time}, game ->
  # A penguin that comes into the nest goes into the group home, and a
  # chick into the group chicks_home.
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

Write the function `parent_of`. It gets the world and the id of a chick,
and gives the id of its parent, or `nil` when it has no parent.

```elixir
parent_of = fn world, chick ->
  # :boids.related(world, chick, :parent) gives the list of the boids
  # that the chick has the relation parent to: [] when it has no parent.
  nil
end
```

Then run this cell. It tries your function on each chick.

```elixir
want = for n <- chicks, do: List.first(:boids.related(world, {:chick, n}, :parent))
mine = for n <- chicks, do: parent_of.(world, {:chick, n})

cond do
  Enum.all?(want, &is_nil/1) ->
    "No chick has a parent now: run the cells of the penguins and of the chicks again, then this cell."

  mine == want ->
    "Well done! #{Enum.count(want, &(&1 != nil))} of the #{length(want)} chicks have a parent now."

  true ->
    "For the chicks, your parent_of gives #{inspect(mine)}. It must give #{inspect(want)}."
end
```

In the next chapter, an elephant seal sleeps on the ice.
