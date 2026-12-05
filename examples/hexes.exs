# Boids that walk to goals on a map of hexagons, with water and bridges.
#
#     mix run examples/hexes.exs [MODE] [SEED] [BOIDS] [SECONDS]
#
# The map is that of issue 19: pointy hexagons of the width 1 with the
# odd rows in offset (odd-r), 61 hexagons wide and 59 rows high. The water
# is 491 hexagons: a river of 5 rows across the map with three bridges of
# 1 to 3 hexagons, a river of 3 columns in the upper part and a river of 2
# columns in the lower part (each with a bridge of 2 rows), and a lake.
#
# Each boid goes to one of 12 goals on all the parts of the land, and to
# another goal when it comes to its goal (1.5 or nearer).
# A field of directions for each goal (boids_field) leads the boids around
# the water. The boids have the option walkable, and the rules flow,
# wander, separation and walls. 350 boids walk for 60 s, with 10 steps
# each second.
#
# MODE:
#   hexagons - the grid of hexagons (boids_grid with the option shape), and
#              the fields on it.
#   squares  - the workaround of the issue: a grid of squares of 0.25 of
#              the width of a hexagon (246 x 206), with a terrain for
#              the water (blocked, with the opacity 0: it does not
#              hide). A square is water when its center is in a hexagon
#              of water. The fields are on the squares.
#   both     - the two, one after the other (the default).
#
# The result, for each mode: the part of the positions (of all the boids,
# after each step) that are in a hexagon of water, the part of the boids
# that came to a goal, the trips to a goal, and the time of a field to
# one goal (the least of 9 runs), with no limit and with limit => 40 (40
# widths of a hexagon: 160 squares).
#
# The scene is chaotic: a very small change of the start gives other
# numbers. To compare, use some runs with different values of SEED (1, 2,
# 3, ...). The default is 1.
{mode, rest} =
  case System.argv() do
    [mode | rest] when mode in ["hexagons", "squares", "both"] -> {mode, rest}
    rest -> {"both", rest}
  end

[seed, count, seconds] = Enum.map(rest ++ Enum.drop(["1", "350", "60"], length(rest)), &String.to_integer/1)
{cols, rows} = {61, 59}

# The hex distance of two offset cells (odd-r).
axial = fn {i, j} -> {i - div(j - Bitwise.band(j, 1), 2), j} end

distance = fn a, b ->
  {q1, r1} = axial.(a)
  {q2, r2} = axial.(b)
  div(abs(q1 - q2) + abs(r1 - r2) + abs(q1 + r1 - q2 - r2), 2)
end

water? = fn {i, j} ->
  (j in 27..31 and i not in [8, 9, 30, 50, 51, 52]) or
    (j <= 26 and i in 20..22 and j not in [12, 13]) or
    (j >= 32 and i in 14..15 and j not in [44, 45]) or
    distance.({i, j}, {44, 45}) <= 5
end

water = for j <- 0..(rows - 1), i <- 0..(cols - 1), water?.({i, j}), do: {i, j}
wet = MapSet.new(water)
river = %{blocked: true, opacity: 0.0}
hexes = :boids_grid.new(size: {cols, rows}, shape: {:hex, :pointy, :odd}, terrains: [{river, water}])
bounds = {_, {width, height}} = :boids_grid.bounds(hexes)

squares =
  :boids_grid.new(
    size: {ceil(width / 0.25), ceil(height / 0.25)},
    cell_size: 0.25,
    terrains: [{river, fn center -> not :boids_grid.walkable(hexes, center) end}]
  )

# The goals: open hexagons on all the parts of the land.
goals = [
  {5, 5},
  {30, 6},
  {55, 8},
  {10, 20},
  {40, 20},
  {56, 24},
  {5, 40},
  {25, 38},
  {55, 36},
  {8, 55},
  {30, 54},
  {56, 52}
]

points = for cell <- goals, do: :boids_grid.center(hexes, cell)

least = fn fun -> Enum.min(for _ <- 1..9, do: elem(:timer.tc(fun), 0)) / 1000 end

run = fn mode ->
  {land, cells, limit} =
    case mode do
      "hexagons" -> {hexes, goals, 40}
      "squares" -> {squares, for(p <- points, do: :boids_grid.cell(squares, p)), 160}
    end

  time = least.(fn -> :boids_field.new(land, [hd(cells)]) end)
  near = least.(fn -> :boids_field.new(land, [hd(cells)], limit: limit) end)

  rules = fn goal ->
    [
      {:wander, 0.5},
      {:flow, 1.0, %{field: {:named, goal}}},
      {:separation, 1.5, %{radius: 0.7}},
      {:walls, 2.0}
    ]
  end

  :rand.seed(:exsss, {seed, 2, 3})
  {:ok, world} = :boids.start_world(%{bounds: bounds, cell_size: 2.0})
  :ok = :boids.set_grid(world, :land, land)

  for {cell, goal} <- Enum.with_index(cells) do
    :ok = :boids.set_field(world, goal, :boids_field.new(land, [cell]))
  end

  {:ok, ids} =
    :boids.populate(world, count, %{
      tick: :manual,
      seed: seed * 1000,
      max_speed: 2.0,
      max_force: 8.0,
      perception: 2.0,
      walkable: {:named, :land},
      rules: rules.(0)
    })

  # Each boid goes to a goal, and to another goal when it comes to it.
  targets =
    Map.new(ids, fn id ->
      goal = :rand.uniform(length(goals)) - 1
      :ok = :boids.update(world, id, %{rules: rules.(goal)})
      {id, goal}
    end)

  dt = 0.1
  steps = round(seconds / dt)

  {in_water, trips, came, _} =
    Enum.reduce(1..steps, {0, 0, MapSet.new(), targets}, fn _step, {in_water, trips, came, targets} ->
      :ok = :boids.step(world, dt)
      snapshot = :boids.snapshot(world)

      in_water =
        in_water +
          Enum.count(snapshot, fn %{pos: pos} -> MapSet.member?(wet, :boids_grid.cell(hexes, pos)) end)

      {targets, trips, came} =
        Enum.reduce(snapshot, {targets, trips, came}, fn %{id: id, pos: pos}, {targets, trips, came} ->
          if :boids_vec.dist(pos, Enum.at(points, targets[id])) < 1.5 do
            next = :rand.uniform(length(goals)) - 1
            :ok = :boids.update(world, id, %{rules: rules.(next)})
            {Map.put(targets, id, next), trips + 1, MapSet.put(came, id)}
          else
            {targets, trips, came}
          end
        end)

      {in_water, trips, came, targets}
    end)

  :ok = :boids.stop_world(world)
  {sx, sy} = :boids_grid.size(land)
  positions = steps * length(ids)

  IO.puts(
    "#{mode} (#{sx} x #{sy} cells), seed #{seed}, #{length(ids)} boids, #{seconds} s: " <>
      "#{Float.round(100 * in_water / positions, 2)} % of the positions in a hexagon of water (#{in_water} of #{positions}), " <>
      "#{Float.round(100 * MapSet.size(came) / length(ids), 1)} % of the boids came to a goal, #{trips} trips; " <>
      "a field to one goal: #{time} ms, with limit => #{limit}: #{near} ms"
  )
end

case mode do
  "both" -> Enum.each(["squares", "hexagons"], run)
  _ -> run.(mode)
end
