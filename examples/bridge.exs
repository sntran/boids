# Boids that carry things across a river on a bridge.
#
#     mix run examples/bridge.exs MODE BRIDGE_WIDTH [BOIDS] [SECONDS] [SEED]
#
# The land is a grid of cells of 1 x 1, 40 cells wide and 36 cells high.
# The river is the rows 14 to 20. The bridge is the columns from 19, as
# wide as BRIDGE_WIDTH. Each boid goes from the nest to the food, and back
# to the nest: that is one trip. Two fields of directions of the world
# (boids_field, one for each end) lead each boid around the water, to
# the bridge.
#
# MODE:
#   through  - flow only. The boids go through each other.
#   spacing  - flow and separation.
#   blocked  - flow and separation. In handle_act/1, a boid that is in the
#              water goes back to its last position (a hard limit).
#   ways     - as "blocked", but separation sees only the boids that go
#              in the same direction (the group changes at each end).
#   walkable - flow and separation, with the option walkable: the land is
#              a grid of the world (boids:set_grid/3), and the water is
#              a terrain of the grid: blocked, with the opacity 0, thus
#              it does not hide the boids on the other bank. A boid
#              slides along the water.
#   walls    - as "walkable", with the rule walls: a boid moves away from
#              the water before it touches it.
#   streams  - as "walkable", with the two rules for two streams in a
#              narrow way: separation does not see a boid that comes from
#              the front (oncoming => false), and dodge moves each boid to
#              a side of a boid of the other stream that comes to it.
#   pass     - as "streams", with no dodge. The boids of the two streams
#              go through each other.
#
# The result: the trips, the steps that a boid ended in the water, the
# seconds that boids stood (a speed less than 0.4 for 3 s or more), and
# the near pairs: the pairs of a boid that goes to the food and a boid
# that goes to the nest with a distance less than 0.35, in all the steps.
#
# The scene is chaotic: a very small change of the start gives other
# numbers. To compare two modes, use the mean of some runs with different
# values of SEED (1, 2, 3, ...). The default is 1.
[mode, width | rest] = System.argv()
width = String.to_integer(width)
[count, seconds, seed] = Enum.map(rest ++ Enum.drop(["30", "120", "1"], length(rest)), &String.to_integer/1)
{cols, rows, bridge} = {40, 36, 19}
water? = fn i, j -> j in 14..20 and not (i >= bridge and i < bridge + width) end
{nest, food} = {{20, 4}, {12, 29}}

# The land as a grid: the library asks one time for each cell if it is
# water.
water = %{blocked: true, opacity: 0.0}
land = :boids_grid.new(size: {cols, rows}, terrains: [{water, fn {x, y} -> water?.(floor(x), floor(y)) end}])

:persistent_term.put(:bridge, %{mode: mode, water?: water?, ends: %{food: food, nest: nest}})

defmodule Carrier do
  @behaviour :gen_boid

  def init({pos, seed}) do
    %{mode: mode} = :persistent_term.get(:bridge)

    {:ok,
     %{
       pos: pos,
       tick: :manual,
       seed: seed,
       max_speed: 4.0,
       max_force: 24.0,
       perception: 2.0,
       walkable: if(mode in ["walkable", "walls", "streams", "pass"], do: {:named, :land}, else: :all),
       group: :food,
       rules: rules(:food),
       data: %{trips: 0},
       state: %{last: pos}
     }}
  end

  # The rules to go to the end Goal (food or nest): the field of the
  # world with the name of that end.
  def rules(goal) do
    %{mode: mode} = :persistent_term.get(:bridge)
    flow = [{:flow, 1.0, %{field: {:named, goal}}}]
    # The group of a boid is its goal, thus its stream. dodge sees only the
    # boids of the other stream: in a crowd, the boids of its own stream
    # are 75 % of the threats of dodge, and each of them pushes the boid to
    # a side. With 150 boids, that costs 15 % of the trips. With brake =>
    # false, dodge does not brake: a boid that brakes on the bridge stops
    # the boids behind it.
    dodge = {:dodge, 4.0, %{groups: [other(goal)], brake: false}}

    case mode do
      "through" -> flow
      "ways" -> flow ++ [{:separation, 1.5, %{radius: 0.7, groups: [goal]}}]
      "walls" -> flow ++ [{:separation, 1.5, %{radius: 0.7}}, {:walls, 1.0}]
      "streams" -> flow ++ [{:separation, 1.5, %{radius: 0.7, oncoming: false}}, dodge]
      "pass" -> flow ++ [{:separation, 1.5, %{radius: 0.7, oncoming: false}}]
      _ -> flow ++ [{:separation, 1.5, %{radius: 0.7}}]
    end
  end

  defp other(:food), do: :nest
  defp other(:nest), do: :food

  def handle_act(boid = %{pos: {x, y}, group: goal, data: %{trips: trips}, state: %{last: last}}) do
    %{mode: mode, water?: water?, ends: ends} = :persistent_term.get(:bridge)

    boid =
      if mode in ["blocked", "ways"] and water?.(floor(x), floor(y)),
        do: %{boid | pos: last, vel: {0.0, 0.0}},
        else: boid

    {px, py} = boid.pos
    {ex, ey} = ends[goal]

    if :math.sqrt((ex + 0.5 - px) ** 2 + (ey + 0.5 - py) ** 2) < 1.0 do
      next = if goal == :food, do: :nest, else: :food
      trips = if goal == :nest, do: trips + 1, else: trips
      boid = :boids_boid.update(boid, %{group: next, rules: rules(next)})
      {:ok, %{boid | data: %{trips: trips}, state: %{last: boid.pos}}}
    else
      {:ok, %{boid | state: %{last: boid.pos}}}
    end
  end
end

:rand.seed(:exsss, {seed, 2, 3})
{:ok, world} = :boids.start_world(%{bounds: {{0.0, 0.0}, {cols * 1.0, rows * 1.0}}, cell_size: 2.0})
:ok = :boids.set_grid(world, :land, land)
# The ways to each end: one field for all the boids that go there. The
# margin makes a cell near the water cost more (3 times beside it, 2
# times at two cells): the ways keep away from the water where they
# can, and the boids do not all go around the same corner at the ends
# of the bridge.
:ok = :boids.set_field(world, :food, :boids_field.new(land, [food], margin: [3, 2]))
:ok = :boids.set_field(world, :nest, :boids_field.new(land, [nest], margin: [3, 2]))

for n <- 1..count do
  pos = {16 + :rand.uniform() * 8, 2 + :rand.uniform() * 5}
  {:ok, _} = :gen_boid.start(world, Carrier, {pos, (seed - 1) * 1000 + n})
end

dt = 0.1

{wet, stood, near, _} =
  Enum.reduce(1..round(seconds / dt), {0, 0, 0, %{}}, fn _, {wet, stood, near, slow} ->
    :ok = :boids.step(world, dt)
    rows = :boids.snapshot(world)
    wet = wet + Enum.count(rows, fn %{pos: {x, y}} -> water?.(floor(x), floor(y)) end)
    out = for %{pos: pos, group: :food} <- rows, do: pos
    back = for %{pos: pos, group: :nest} <- rows, do: pos
    near = near + Enum.count(for(a <- out, b <- back, do: :boids_vec.dist(a, b)), &(&1 < 0.35))

    slow =
      Map.new(rows, fn %{id: id, vel: {vx, vy}} ->
        {id, if(vx * vx + vy * vy < 0.16, do: Map.get(slow, id, 0) + 1, else: 0)}
      end)

    {wet, stood + Enum.count(slow, fn {_, steps} -> steps >= 30 end), near, slow}
  end)

trips = Enum.sum(for %{data: %{trips: trips}} <- :boids.snapshot(world), do: trips)

IO.puts(
  "#{mode}, bridge #{width} wide, #{count} boids, #{seconds} s: #{trips} trips, " <>
    "#{wet} steps in the water, #{Float.round(stood * dt, 1)} s stood, #{near} near pairs"
)
