<!-- notebook: {"language": "elixir", "ground": "snow",
     "draw": {"sea": "none"},
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "leader", "shape": "penguin", "color": "warm", "size": 3},
               {"name": "home", "shape": "penguin", "color": "ink", "size": 2.5},
               {"name": "seals", "shape": "seal", "color": "rock", "size": 3.5}]} -->

# Penguin Trek, chapter 12: Your own project

In the chapters before, a boid is a map, and a step of the game is a
function. In a program, each kind of boid is a module with the behavior
`gen_boid`, and the game is a process. Here, the leader is a computer
player: your code plays.

This notebook makes modules and processes. It runs only in the VM of
your browser, on GitHub Pages: on a computer, a cell cannot make a
module. The same modules are a Mix project, with tests, in the folder
`examples/tutorial/penguin_trek` of the repository.

This page is a notebook: press **Run** below a cell, or **Run all**. You
can change each cell, and add a cell below each cell. Your changes stay
in this browser.

## The ice of chapter 7

These cells make the world, the rocks and the two maps.

```elixir
Mix.install([{:boids, "~> 0.1"}])

{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}}, wrap: false)

rocks = [{45, 20, 4}, {50, 66, 5}, {70, 42, 6}, {112, 16, 4}, {124, 46, 4}, {132, 24, 3}, {136, 76, 4}]

for {{x, y, radius}, n} <- Enum.with_index(rocks, 1) do
  :ok = :boids.set_obstacle(world, {:rock, n}, {x, y}, radius, %{blocked: true})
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

## A penguin is a module

A module with `@behaviour :gen_boid` tells what a kind of boid is. Its
function `init/1` gives the options of the boid: the map of the
chapters before. The library calls the other functions of the module at
each step: `handle_sense` after the boid finds what is near it, and
`handle_decide` before the pushes of its rules.

```elixir
defmodule PenguinTrek.Penguin do
  @behaviour :gen_boid

  # The nest: a part of the world, from {X0, Y0} to {X1, Y1}.
  @nest {140, 30, 158, 60}

  # The penguin starts: its options. Its id is {:penguin, N}.
  @impl true
  def init({n, pos}) do
    {:ok,
     %{
       id: {:penguin, n},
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
         {:wander, 0.3}
       ]
     }}
  end

  # Before the forces of each step: a penguin that comes into the nest
  # goes into the group home, with the rules of a penguin that rests.
  @impl true
  def handle_decide(_seen, %{group: :penguins, pos: pos} = boid) do
    if in_nest?(pos) do
      {:ok, :boids_boid.update(boid, %{group: :home, rules: rest()})}
    else
      {:ok, boid}
    end
  end

  def handle_decide(_seen, boid), do: {:ok, boid}

  # True when the place {X, Y} is in the nest.
  def in_nest?({x, y}) do
    {x0, y0, x1, y1} = @nest
    x > x0 and x < x1 and y > y0 and y < y1
  end

  # The rules of a penguin in the nest: it stays in the nest, and rests.
  defp rest do
    {x0, y0, x1, y1} = @nest

    [
      {:contain, 4.0, %{bounds: {{x0 + 2, y0 + 2}, {x1 - 2, y1 - 2}}, margin: 3.0}},
      {:separation, 2.0, %{radius: 2.5}},
      {:wander, 0.2}
    ]
  end
end

# The functions of a module run as all functions do.
{PenguinTrek.Penguin.in_nest?({150, 45}), PenguinTrek.Penguin.in_nest?({100, 45})}
```

- A cell that makes a module gives a value with the code of the module:
  the last line of the cell gives a smaller value.
- `:boids_boid.update(boid, options)` gives the boid with new options, as
  in chapter 8.

## A leopard seal tells the game

A seal catches a penguin nearer than 2. It sends a message to the
process of the game, which removes the penguin. Then the seal is full
for 5 seconds, and does not hunt.

```elixir
defmodule PenguinTrek.Seal do
  @behaviour :gen_boid

  # The seal starts: its options. The key state is for this module: the
  # game to tell, and the seconds that the seal stays full.
  @impl true
  def init({pos, game}) do
    {:ok,
     %{
       group: :seals,
       pos: pos,
       vel: {0.0, 1.0},
       max_speed: 5.0,
       perception: 20.0,
       grid: :sea,
       rules: hunt(),
       state: %{game: game, full: 0.0}
     }}
  end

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

  # Before the forces: a full seal swims slowly, and does not hunt.
  @impl true
  def handle_decide(%{dt: dt}, %{state: %{full: full} = state} = boid) when full > 0 do
    rules = [{:walls, 1.0}, {:wander, 0.5}]
    {:ok, :boids_boid.update(%{boid | state: %{state | full: full - dt}}, %{rules: rules, max_speed: 2.0})}
  end

  def handle_decide(_seen, boid), do: {:ok, :boids_boid.update(boid, %{rules: hunt(), max_speed: 5.0})}

  defp hunt do
    [{:pursue, 2.0, %{target: {:group, :penguins}}}, {:walls, 1.0}, {:wander, 0.5}]
  end
end

{:ok, %{group: group, grid: grid}} = PenguinTrek.Seal.init({{87.5, 80.0}, self()})
{group, grid}
```

- The key `state` of a boid is for your module. Here, it has the game
  and the seconds that the seal stays full.
- `send(state.game, {:caught, penguin})` sends a message to the process
  of the game. Each boid is a process, and processes talk with
  messages.

## The leader: a computer player

The leader goes to get each penguin that is far from it, on its side of
the river. When all the penguins on its side are near it, it walks
along its route to the nest.

```elixir
defmodule PenguinTrek.Leader do
  @behaviour :gen_boid

  # The route: the places that the leader walks to, in their order. It
  # crosses the river on the lower bridge, and stops in the nest.
  @route [{78, 21}, {100, 21}, {112, 27}, {128, 34}, {145, 45}]

  # A penguin farther than 20 from the leader is far.
  @far 20.0
  # The river is near X 90.
  @river 90

  # The leader starts: its options. The key state is for this module:
  # the world, to find the penguins, and the places of the route that
  # are in front of the leader.
  @impl true
  def init({pos, world}) do
    {:ok,
     %{
       id: :leader,
       group: :leader,
       pos: pos,
       max_speed: 5.0,
       max_force: 40.0,
       perception: 15.0,
       grid: :land,
       rules: [],
       state: %{world: world, route: @route}
     }}
  end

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

  # The side of the river of a place.
  def side({x, _}), do: if(x < @river, do: :west, else: :east)
end

{PenguinTrek.Leader.side({20, 45}), PenguinTrek.Leader.side({150, 45})}
```

- `:boids.snapshot(state.world)` gives all the boids of the world. The
  module of a boid can read the world, as the steps of the chapters
  before do.
- The penguins follow the leader with their rule `leader`, as before.

## The game is a process

The game is a `GenServer`: a process that starts the boids and keeps
the score. Its `handle_info` does the work of the steps of the chapters
before. The game ends when no penguin is on the way, or at the night,
after 180 seconds.

```elixir
defmodule PenguinTrek do
  use GenServer
  alias PenguinTrek.{Leader, Penguin, Seal}

  # The game reads the world 5 times in a second.
  @tick 200
  # The penguins in the nest to win.
  @goal 12

  # Start a game in the world, with the name PenguinTrek. The options are
  # penguins (how many, default 20), seals (the places of the seals), and
  # night (the seconds of the game, default 180). The game of a run
  # before stops first.
  def start(world, options \\ []) do
    if old = Process.whereis(__MODULE__), do: GenServer.stop(old)
    GenServer.start(__MODULE__, {world, options}, name: __MODULE__)
  end

  # The score: the penguins in the nest, the penguins lost, the time, the
  # message, and over at the end of the game.
  def score(game), do: GenServer.call(game, :score)

  @impl true
  def init({world, options}) do
    # The boids of a game before go out of the world.
    for %{id: id} <- :boids.snapshot(world), do: :boids.remove(world, id)
    # The game stops when the world stops.
    Process.monitor(world)

    count = Keyword.get(options, :penguins, 20)
    seals = Keyword.get(options, :seals, [{87.5, 80.0}, {92.5, 45.0}, {87.5, 10.0}])
    # The leader gets the world, to find the penguins.
    {:ok, _} = :gen_boid.start(world, Leader, {{20.0, 45.0}, world})

    for n <- 1..count//1 do
      {:ok, _} = :gen_boid.start(world, Penguin, {n, {10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70}})
    end

    # Each seal gets this process: it sends a message here when it
    # catches a penguin.
    for pos <- seals, do: {:ok, _} = :gen_boid.start(world, Seal, {pos, self()})

    Process.send_after(self(), :tick, @tick)
    start = System.monotonic_time(:millisecond)
    night = Keyword.get(options, :night, 180)
    game = %{world: world, count: count, night: night, start: start, safe: 0, lost: 0, time: 0, over: false}
    {:ok, Map.put(game, :message, message(game))}
  end

  @impl true
  def handle_call(:score, _from, game), do: {:reply, Map.take(game, [:safe, :lost, :time, :message, :over]), game}

  # A seal caught a penguin: remove it from the world. Two seals can
  # catch the same penguin, but the world removes it one time.
  @impl true
  def handle_info({:caught, penguin}, game) do
    case :boids.remove(game.world, penguin) do
      :ok -> {:noreply, %{game | lost: game.lost + 1}}
      {:error, _} -> {:noreply, game}
    end
  end

  # A tick: count the penguins in the nest. The game ends when no
  # penguin is on the way, or at the night. Then the score stops.
  def handle_info(:tick, %{over: true} = game), do: {:noreply, game}

  def handle_info(:tick, game) do
    Process.send_after(self(), :tick, @tick)
    safe = Enum.count(:boids.snapshot(game.world), &(&1.group == :home))
    time = div(System.monotonic_time(:millisecond) - game.start, 1000)
    over = game.count - safe - game.lost == 0 or time >= game.night
    game = %{game | safe: safe, time: time, over: over}
    {:noreply, %{game | message: message(game)}}
  end

  # The world stopped.
  def handle_info({:DOWN, _ref, :process, _world, _reason}, game), do: {:stop, :normal, game}

  defp message(%{over: false} = game), do: "The night comes in #{game.night - game.time} seconds."
  defp message(%{safe: safe}) when safe >= @goal, do: "#{safe} penguins are in the nest. You win!"
  defp message(%{safe: safe}), do: "Only #{safe} penguins are in the nest. Change the code, and try again."
end

{:ok, game} = PenguinTrek.start(world)
:boids.count(world)
```

- `GenServer.start/3` starts the process: the function `init/1` of the
  module starts the boids. `:gen_boid.start(world, Module, Args)` starts
  a boid of that module: its `init/1` gets `Args`.
- `Process.send_after(self(), :tick, 200)` sends a message to the
  process itself in 200 milliseconds: the clock of the game.

## The score on the page

The page shows the score: at each tick of the page, a step asks the
process of the game.

```elixir
show = fn _tick, page ->
  try do
    score = PenguinTrek.score(PenguinTrek)
    readings = [{"In the nest", score.safe}, {"Lost", score.lost}, {"Time", score.time}]
    Map.merge(page, %{readings: readings, message: score.message})
  catch
    # No game now: the cell of the game starts a new one.
    :exit, _reason -> page
  end
end

Notebook.game(world, %{zones: [{140, 30, 158, 60, :gold, "Nest"}]}, show)
```

`Notebook` is a part of the page only. On a computer, the project shows
the game in the terminal: `mix run -e "PenguinTrek.Terminal.watch()"`.

Watch the leader: it goes to get the penguins that are far from it, then
it walks along its route to the nest.

**Try this.**

- Change the route of the leader: cross the river on the bridge of ice
  at the top, near Y 67. Run the cell of the leader, then the cell of
  the game again: the route is in the state of the leader, and a new
  leader gets it.
- Make the night come sooner: `PenguinTrek.start(world, night: 60)`.
  Does the leader win? Make the leader faster, or change `@far`.

## Your turn

A process answers a message. Add to the module of the seal a function
`handle_call(:full, _from, boid)` that gives `{:reply, Seconds, boid}`:
the seconds that the seal stays full, and 0.0 when it is not full. Then
run the cell of the seal again.

You do not start the game again: each process of a seal gets the new
code of its module at its next step. This is how the BEAM changes a
program that runs.

Then run this cell. It asks each seal.

```elixir
seals = for %{group: :seals, pid: pid} <- :boids.snapshot(world), do: pid

if function_exported?(PenguinTrek.Seal, :handle_call, 3) do
  full = Enum.map(seals, &:gen_boid.call(&1, :full))

  if Enum.all?(full, &(is_number(&1) and &1 >= 0)),
    do: "Well done! The seals stay full for #{inspect(Enum.map(full, &(&1 * 1.0)))} seconds.",
    else: "Your seals give #{inspect(full)}. Each seal must give a number of seconds, 0.0 or more."
else
  "The seal has no handle_call/3 yet. Add it, and run the cell of the seal again."
end
```

This is the end of the tutorial. On a computer, the same game is the
Mix project in `examples/tutorial/penguin_trek`, with tests: add the
storm of chapter 8 with a `Process.send_after` and a wind rule, and the
chicks of chapter 9 with a module `PenguinTrek.Chick`.
