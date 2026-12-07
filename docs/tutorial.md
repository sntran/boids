# Tutorial: Penguin Trek

Build a complete game with boids, one part at a time. In Penguin Trek,
you lead a group of penguins across the ice to their nest. Leopard
seals, a storm and birds are on the way.

This tutorial is for a young person who starts to write code, and for a
developer who is new to boids. Each chapter adds one part to the game,
and shows one part of the library. The code is Elixir, but you do not
have to know Elixir: the comments in the code tell what each part does.

## Before you start

You need a browser for the chapters 1 to 11. Each chapter has a link
that opens its script in the playground, on the site of GitHub Pages
(<https://sntran.github.io/boids/>). There, your code runs in a virtual
machine in your browser, and not on a server.

1. Open the link of the chapter. The world starts at once.
2. Read the script in the box below the world. A line that starts with
   `#` is a comment: it is for you, and the computer does not read it.
3. Move the leader with the arrow keys. On a phone, use the arrows at
   the bottom of the world.
4. Change a part of the script, then press **Run**. The world starts
   again with your change.
5. To get the script of the chapter again, choose the chapter in the
   list of the playground.

A script that has an error does not start. The playground shows the
line of the error. Read the text of the error, correct the line, and
press **Run** again.

Each chapter is also a notebook. Open the notebook of a chapter:
[1](https://sntran.github.io/boids/#/notebooks/penguin-trek-1),
[2](https://sntran.github.io/boids/#/notebooks/penguin-trek-2),
[3](https://sntran.github.io/boids/#/notebooks/penguin-trek-3),
[4](https://sntran.github.io/boids/#/notebooks/penguin-trek-4),
[5](https://sntran.github.io/boids/#/notebooks/penguin-trek-5),
[6](https://sntran.github.io/boids/#/notebooks/penguin-trek-6),
[7](https://sntran.github.io/boids/#/notebooks/penguin-trek-7),
[8](https://sntran.github.io/boids/#/notebooks/penguin-trek-8),
[9](https://sntran.github.io/boids/#/notebooks/penguin-trek-9),
[10](https://sntran.github.io/boids/#/notebooks/penguin-trek-10),
[11](https://sntran.github.io/boids/#/notebooks/penguin-trek-11) or
[12](https://sntran.github.io/boids/#/notebooks/penguin-trek-12).
In a notebook, the text and the code are on one page, beside the world,
and you run the code one small cell at a time. You can change each
cell, and add your own cells: your changes stay in your browser.

The project of chapter 12 is for your computer: you need Erlang/OTP 29
and Elixir 1.18 or later. Its notebook makes the same modules in the
VM of your browser.

## The words of the tutorial

| Word | What it is |
|---|---|
| boid | A thing that moves by its rules: here, a penguin, a seal or a bird. |
| rule | A push on a boid at each step, for example "stay near the others". A rule has a weight: a rule with a larger weight pushes more. |
| world | The box where the boids move. The world of Penguin Trek is 160 wide and 90 high. `{X, Y}` is a place in it: X goes to the right, and Y goes up. |
| group | A name for a set of boids, for example `:penguins`. A rule can look for the boids of a group. |
| step | A short time, a part of a second. At each step, each boid looks around it, adds the pushes of its rules, and moves. |
| map | A grid of cells on the world. Each cell has a terrain: snow, water, deep snow or ice. |

## 1. One penguin

The first script makes a world with one penguin in it. The penguin is a
boid. Its only rule is `wander`: walk, and change the direction a
little at a time.

[Open chapter 1 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-1).

```elixir
# The penguin: its group, where it starts, how fast it can walk, and
# its rules.
penguin = %{
  group: :penguins,
  pos: {80.0, 45.0},
  vel: {2.0, 0.0},
  max_speed: 4.0,
  rules: [{:wander, 1.0}]
}
```

The script is a list of things, and its last thing is the world:

```elixir
# The value of the script is the world of the game.
%{
  # The world is 160 wide and 90 high.
  box: {160, 90},
  # A penguin that walks off one side comes back at the other side.
  wrap: true,
  ground: :snow,
  # How the page draws each group of boids.
  kinds: [%{name: :penguins, shape: :penguin, color: :ink, size: 2.0}],
  boids: [penguin]
}
```

- `%{...}` is a map: a set of keys, each with a value. The penguin is a
  map, and the world is a map too.
- `pos` is the place where the penguin starts, and `vel` is its
  velocity: how fast it moves, and in which direction.
- `kinds` tells the page how to draw each group: the shape, the color
  and the size.

**Try this.** Make `max_speed` 12. Make the weight of `wander` 3.0.
Then add a second penguin: copy the map of the penguin, give it a new
name, and put it in the list `boids`.

## 2. You lead

A second penguin is the leader, and you move it with the arrow keys.
Its rule is a function of yours:

[Open chapter 2 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-2).

```elixir
# A rule of your own: a function of the boid, the boids that it sees,
# and what it knows (here, the keys that are down). It gives a push.
walk = fn %{vel: vel}, _near, %{keys: keys} ->
  x = if(:right in keys, do: 1.0, else: 0.0) - if(:left in keys, do: 1.0, else: 0.0)
  y = if(:up in keys, do: 1.0, else: 0.0) - if(:down in keys, do: 1.0, else: 0.0)
  # The arrows ask for a speed of 6 in their direction. No arrow: stop.
  want = :boids_vec.set_norm({x, y}, 6.0)
  # The push changes the velocity to what the arrows ask for.
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end
```

- A rule is a function: `fn boid, near, seen -> push end`. It gets the
  boid, the boids near it, and what the boid knows (here, the keys that
  are down). It gives a push: a vector `{X, Y}`.
- `want` is the velocity that the arrows ask for: a length of 6 in
  their direction. With no arrow down, `want` is `{0, 0}`: stop.
- The push is the difference between `want` and the velocity now. So
  the leader turns, starts and stops quickly.

```elixir
# The leader. Its id is a name: the other parts of the script can find it.
leader = %{
  id: :leader,
  group: :leader,
  pos: {20.0, 45.0},
  max_speed: 6.0,
  max_force: 40.0,
  rules: [{walk, 1.0}]
}
```

The id `:leader` is a name: the other parts of the script can find the
leader by it.

**Try this.** Make the speed of `want` 12, and `max_speed` 12. Then make
the multiplier 4.0 smaller: the leader starts and stops slowly.

## 3. The group

Now there are 20 penguins. Each penguin has the three rules of a flock,
and it follows the leader when it sees the leader:

[Open chapter 3 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-3).

```elixir
# A penguin of the group. A rule has a name, a weight (how strong it
# is), and its options.
penguin = fn pos ->
  %{
    group: :penguins,
    pos: pos,
    vel: :boids_vec.random_unit(2),
    max_speed: 7.0,
    # A penguin sees 15 around it.
    perception: 15.0,
    rules: [
      # Keep a space of 3 from the other penguins.
      {:separation, 2.0, %{radius: 3.0}},
      # Walk in the direction of the penguins near it.
      {:alignment, 0.5},
      # Stay near the penguins that it sees.
      {:cohesion, 0.5},
      # Walk behind the leader, when it sees the leader.
      {:leader, 1.5, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
      {:wander, 0.3}
    ]
  }
end
```

- `separation` keeps a small space around a penguin, `alignment` makes
  it walk in the direction of the penguins near it, and `cohesion`
  keeps it near them. These three rules make a flock.
- `leader` makes a penguin walk 4 behind the leader. A penguin sees 15
  around it (`perception`): a penguin far from the leader does not
  follow it. Walk near a penguin to get it into your group.
- `penguin` is a function that makes a penguin at a place. `for` calls
  it 20 times, each time with a new random place:

```elixir
# 20 penguins, at random places in the left half of the world.
penguins = for _ <- 1..20, do: penguin.({10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70})
```

**Try this.** Make the weight of `cohesion` 0, and then the weight of
`separation` 0. What does the group do now?

## 4. Rocks

The world has rocks now, and it does not wrap: a penguin that walks off
one side does not come back at the other side.

[Open chapter 4 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-4).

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
```

- A rock is an obstacle: `{X, Y, Radius, Terrain}`. The terrain
  `%{blocked: true}` stops each boid. A boid that touches a rock slides
  around it.
- The rule `avoid` makes a penguin walk around a rock before it touches
  it, and the rule `contain` keeps the penguins away from the edges.
- The leader has no such rules. A function of the leader, `act`, keeps
  it in the world after each step:

```elixir
# After each step, the leader stays in the world.
stay_in = fn %{pos: {x, y}} = boid ->
  %{boid | pos: {min(max(x, 1.0), 159.0), min(max(y, 1.0), 89.0)}}
end
```

**Try this.** Add a rock to the list, at `{100, 45}`, with a radius of 8.

## 5. The nest

Now the game has a goal: lead the penguins to the nest at the right
side of the world.

[Open chapter 5 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-5).

```elixir
# The nest: a part of the world, from {X0, Y0} to {X1, Y1}.
{x0, y0, x1, y1} = {140, 30, 158, 60}
in_nest = fn {x, y} -> x > x0 and x < x1 and y > y0 and y < y1 end
```

A step of the game is a function. The game runs it at each tick, with
the world and the game. It gives the game back, with the changes:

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
```

- `:boids.snapshot(world)` is a list of all the boids now.
- `:boids.update(world, id, ...)` changes a boid: here, a penguin in the
  nest goes into the group `home`, and it gets the rules `rest`.
- The keys `readings`, `message` and `zones` of the game go to the page:
  the numbers at the top of the world, the text of the game, and the
  gold part of the nest.

```elixir
  # The game at the start.
  game: %{clock: 0, zones: [{x0, y0, x1, y1, :gold, "Nest"}]},
  step: home
```

**Try this.** Move the nest to the top right corner of the world.

## 6. The ice map

The world has a map now: a grid of cells, each 5 wide. Each letter of
the map is one cell, and each letter has a terrain.

[Open chapter 6 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-6).

```elixir
# The map: one letter for each cell. The first row is the top of the
# world. A dot is snow, ~ is water, s is deep snow, and i is ice.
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
```

```elixir
# The terrain of each letter. The data of a terrain is its color on the
# page. ?~ is the letter ~.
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
```

- Water stops a penguin, but a penguin sees across it (`opacity: 0.0`).
  Deep snow makes a penguin slow (`speed: 0.5`). On ice, a penguin
  slides (`traction: 0.15`): it turns, starts and stops slowly.
- The data of a terrain is its color on the page.
- A boid with `grid: :land` walks on the map. The rule `walls` keeps the
  penguins away from the water and from the edges of the map.

**Try this.** Make a new bridge: change three `~` of one row to dots.

## 7. Leopard seals

Leopard seals swim in the river, and they hunt the penguins.

[Open chapter 7 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-7).

A seal has a map of its own: the same letters, with other terrains. For
a seal, the water is open, and the land and the bridges are blocked:

```elixir
# The map of the seals: the same letters, with other terrains. For a
# seal, the land and the bridges are blocked, but a seal sees across
# them. The water is open.
shore = %{blocked: true, opacity: 0.0}

sea =
  :boids_grid.from_rows(Enum.reverse(map), %{
    cell_size: 5.0,
    terrains: %{?. => shore, ?s => shore, ?i => shore, ?~ => %{}}
  })
```

```elixir
# A leopard seal swims on the map of the sea, and hunts the penguins.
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
```

The rule `pursue` makes a seal swim to where a penguin will be. A step
of the game catches each penguin that is too near a seal:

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
```

- `:boids.remove(world, id)` takes a boid out of the world.
- `step` is now a list: `[hunt, home]`. The game runs the steps in their
  order.
- Each penguin has the rule `evade`: it runs away from a seal nearer
  than 5. Bring 12 penguins or more to the nest to win.

**Try this.** Make the seals faster: `max_speed` 7. Is the game too
hard now?

## 8. The storm

A storm comes each 30 seconds, for 8 seconds. In the storm, the wind
pushes each penguin to the south, and the penguins walk slowly.

[Open chapter 8 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-8).

```elixir
# The wind: a rule of your own that reads the game. In the storm, it
# pushes to the south.
wind = fn _boid, _near, %{game: game} ->
  if game.storm, do: {0.0, -5.0}, else: {0.0, 0.0}
end
```

The third value of a rule, `seen`, has the game in it: a rule can read
the state of the game. A boid can also have a `decide` function. It
runs before the rules, at each step, and it can change the boid:

```elixir
# Decide: a function of what the penguin sees and of the penguin, before
# its rules, at each step. The penguin sees the game: in the storm, it
# walks slowly.
slow_in_storm = fn %{game: %{storm: storm}}, boid ->
  :boids_boid.update(boid, %{max_speed: if(storm, do: 4.0, else: 7.0)})
end
```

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
```

**Try this.** Change the direction of the wind: make it push to the
east, `{5.0, 0.0}`.

## 9. Chicks

Six penguins have a chick. A chick walks behind its parent.

[Open chapter 9 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-9).

A relation joins two boids: `{From, Label, To}`. Here, each chick has
the relation `parent` to a penguin:

```elixir
# The relations: {From, Label, To}.
parents = for n <- 1..6, do: {{:chick, n}, :parent, {:penguin, n}}
```

```elixir
# The rules of a chick: it walks behind the boid that it has the
# relation parent to. A rule can have a name with a tag, {Name, Tag}:
# here, two rules leader.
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
```

- The target `{:related, :parent}` is the boid that the chick has the
  relation `parent` to. The chick walks 2 behind it.
- A rule can have a name with a tag, `{Name, Tag}`: here, the chick has
  two rules `leader`.

When a seal catches a parent, the chick is alone. A chick alone knows
the way to the nest: a field of directions points along the shortest
way, around the water.

```elixir
# The way home: a field of directions on the map. At each place, it
# points along the shortest way to the nest. Its goals are the cells of
# the nest: the columns 28 to 31 and the rows 6 to 11 of the grid.
goals = for i <- 28..31, j <- 6..11, do: {i, j}
way_home = :boids_field.new(land, goals)
```

```elixir
# A chick alone also walks on the way to the nest: the field home of
# the world.
alone_rules = [{:flow, 0.6, %{field: {:named, :home}}} | chick_rules]
```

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
```

**Try this.** Make the chicks 12: change `1..6` to `1..12` in the two
places.

## 10. Big bodies

An elephant seal sleeps on the ice, on the way to the nest. Its body is
big and blocked: no boid walks through it.

[Open chapter 10 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-10).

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
```

- A body is a circle with a radius, and a height (`top`). A blocked body
  stops the other boids, as a rock that moves.
- `opacity: 1.0` hides all that is behind the body: a leopard seal does
  not see a penguin behind the elephant seal.
- The penguins have small bodies now. The rule `separation` keeps a
  space between the edges of the bodies, and the rule `dodge` moves a
  penguin out of the way of a penguin that comes at it.

**Try this.** Make the elephant seal bigger: a radius of 8 in its body,
and a size of 9 in its kind, so that the page draws it bigger too.

## 11. Birds from the sky

Two skuas fly over the ice. A skua is a bird: its body is high in the
air.

[Open chapter 11 in the playground](https://sntran.github.io/boids/#/examples/playground?fork=tutorial-11).

```elixir
# A skua flies high, and hunts the chicks that it sees.
skua = fn pos ->
  %{
    group: :skuas,
    pos: pos,
    vel: {3.0, 0.0},
    max_speed: 9.0,
    perception: 30.0,
    # The body of a bird: from the height 6 to the height 6.5.
    body: %{radius: 0.8, bottom: 6.0, top: 6.5},
    rules: [
      {{:pursue, :chicks}, 1.5, %{target: {:group, :chicks}}},
      {{:pursue, :alone}, 1.5, %{target: {:group, :alone}}},
      {:contain, 2.0, %{margin: 8.0}},
      {:separation, 1.0, %{radius: 8.0}},
      {:wander, 0.8}
    ]
  }
end
```

- A skua has no grid: it flies over the water, the rocks and the
  elephant seal, and it sees over them.
- The rocks are 3 high now: `%{blocked: true, top: 3.0}`. A rock hides a
  penguin from a leopard seal in the water, but not from a skua.

```elixir
# A skua takes each chick nearer than 2 to it, when no grown penguin is
# nearer than 4 to the chick: the grown penguins keep the chicks safe.
snatch = fn %{world: world}, game ->
  boids = :boids.snapshot(world)
  guards = for %{group: group, pos: pos} <- boids, group in [:penguins, :leader], do: pos

  caught =
    for %{group: :skuas, pos: p} <- boids,
        %{group: group, id: id, pos: q} <- boids,
        group in [:chicks, :alone],
        :boids_vec.dist(p, q) < 2.0,
        not Enum.any?(guards, &(:boids_vec.dist(&1, q) < 4.0)),
        uniq: true,
        do: id

  for id <- caught, do: :boids.remove(world, id)
  %{game | lost: game.lost + length(caught)}
end
```

Keep the chicks near the grown penguins: the grown penguins keep them
safe.

**Try this.** Make the skuas fly lower: `bottom: 2.0, top: 2.5`. Can a
skua see over the rocks now?

## 12. Your own project

Now make the game a program of your own, on your computer. The project
is in the folder `examples/tutorial/penguin_trek` of the repository.

```sh
git clone https://github.com/sntran/boids.git
cd boids/examples/tutorial/penguin_trek
mix deps.get
mix test
mix run -e "PenguinTrek.Terminal.watch()"
```

The last command shows the game in the terminal. In the project, your
code plays: the leader is a computer player. The game ends when no
penguin is on the way, or at the night, after 180 seconds.

| File | What it has |
|---|---|
| `lib/penguin_trek/ice.ex` | The map, the rocks and the nest. |
| `lib/penguin_trek/leader.ex` | The leader: a computer player. |
| `lib/penguin_trek/penguin.ex` | A penguin. |
| `lib/penguin_trek/seal.ex` | A leopard seal. |
| `lib/penguin_trek.ex` | The game: a process that starts the world and keeps the score. |
| `lib/penguin_trek/terminal.ex` | The game in the terminal, as text. |
| `test/penguin_trek_test.exs` | The tests. |

In the playground, a boid is a map in the script. In the project, each
kind of boid is a module with the behavior `gen_boid`
([A boid](boid.md)). The library calls the functions of the module at
each step: `handle_sense` after the boid finds what is near it, and
`handle_decide` before the pushes of its rules.

```elixir
  # After the library found the neighbors: a seal that is not full
  # catches the nearest penguin nearer than 2. The seal sends a message
  # to the game, and it is full now.
  @impl true
  def handle_sense(%{neighbors: neighbors} = seen, %{state: %{full: full} = state} = boid) when full <= 0 do
    case for(%{group: :penguins, dist: dist, id: id} <- neighbors, dist < 2.0, do: id) do
      [penguin | _] ->
        send(state.game, {:caught, penguin})
        {:ok, seen, %{boid | state: %{state | full: 5.0}}}

      [] ->
        {:ok, seen, boid}
    end
  end

  def handle_sense(seen, boid), do: {:ok, seen, boid}
```

- The key `state` of a boid is for your module. Here, it has the game
  and the seconds that the seal stays full.
- `send(state.game, {:caught, penguin})` sends a message to the process
  of the game. Each boid is a process, and processes talk with
  messages.

The game is a `GenServer`. Its `handle_info` does the work of the steps
of the playground:

```elixir
  # A seal caught a penguin: remove it from the world. Two seals can
  # catch the same penguin, but the world removes it one time.
  @impl true
  def handle_info({:caught, penguin}, game) do
    case :boids.remove(game.world, penguin) do
      :ok -> {:noreply, %{game | lost: game.lost + 1}}
      {:error, _} -> {:noreply, game}
    end
  end
```

The leader is a computer player. It goes to get the penguins that are
far from it. When all the penguins on its side of the river are near
it, it walks along its route to the nest:

```elixir
  # The route: the places that the leader walks to, in their order. It
  # crosses the river on the lower bridge, and stops in the nest.
  @route [{78, 21}, {100, 21}, {112, 27}, {128, 34}, {145, 45}]

  # A penguin farther than 20 from the leader is far.
  @far 20.0
  # The river is near X 90.
  @river 90
```

```elixir
  # Before the forces: go to the nearest penguin that is far, or to the
  # next place of the route.
  @impl true
  def handle_decide(_seen, %{pos: pos, state: state} = boid) do
    # The penguins on the way (not in the nest) on the side of the leader.
    far =
      for %{group: :penguins, pos: place} <- :boids.snapshot(state.world),
          side(place) == side(pos),
          :boids_vec.dist(place, pos) > @far,
          do: place

    # At the next place of the route, the place after it is the next one.
    route =
      case state.route do
        [next | rest] -> if :boids_vec.dist(pos, next) < 3.0, do: rest, else: state.route
        [] -> []
      end

    place =
      cond do
        far != [] -> Enum.min_by(far, &:boids_vec.dist(&1, pos))
        route != [] -> hd(route)
        true -> pos
      end

    rules = [{:arrive, 1.0, %{target: place, slow_radius: 3.0}}]
    {:ok, :boids_boid.update(%{boid | state: %{state | route: route}}, %{rules: rules})}
  end
```

- `:boids.snapshot(state.world)` gives all the boids of the world. The
  module of a boid can read the world, as the steps of the playground
  do.
- `side/1` is a function of the module. It tells the side of the river
  of a place. The leader does not go to get a penguin on the other side.
- The penguins follow the leader with their rule `leader`, as in the
  playground.

**Try this.**

- Change the route of the leader: cross the river on the ice bridge at
  the top.
- Make the night come sooner:
  `mix run -e "PenguinTrek.Terminal.watch(night: 60)"`. Does the leader
  win? Make the leader faster, or change `@far`.
- Add the storm of chapter 8: a `Process.send_after` for the weather in
  the game, and a wind rule.
- Add the chicks of chapter 9, with a module `PenguinTrek.Chick`.
- Write a test for each change in `test/penguin_trek_test.exs`, and run
  `mix test`.

## What next

- [The rules](../README.md#the-rules): all the rules of a boid.
- [A boid](boid.md): `gen_boid`, the order of the rules, the bodies, and
  a rule of your own.
- [The walls of a world](walls.md): the grids, the terrains and the
  sight.
- [The fields of directions](fields.md): the ways to a goal around the
  walls.
- [The examples](https://boids.mkfifo.workers.dev/examples): more games,
  each with its code.
