defmodule BoidsHexFieldTest do
  # A field of directions on a grid of hexagons: the march on the
  # triangles between the centers of three neighbors, the directions, the
  # ways against the shortest ways, the margin, the limit, and the rest of
  # the library with such a field.
  use ExUnit.Case, async: true
  use ExUnitProperties
  import Boids.Helpers
  require Record

  # The record of a field on hexagons: some tests read its window.
  Record.defrecordp(
    :boids_hex_field,
    Record.extract(:boids_hex_field, from: Path.expand("../src/boids_hex_field.erl", __DIR__))
  )

  @layouts [{:hex, :pointy, :odd}, {:hex, :pointy, :even}, {:hex, :flat, :odd}, {:hex, :flat, :even}]
  @sqrt3 :math.sqrt(3)

  defp hexes(rows, shape \\ {:hex, :pointy, :odd}, opts \\ []),
    do: :boids_grid.from_rows(rows, Keyword.merge([shape: shape], opts))

  defp open(cols, rows, shape, opts \\ []),
    do: :boids_grid.new(Keyword.merge([size: {cols, rows}, shape: shape], opts))

  defp center(grid, cell), do: :boids_grid.center(grid, cell)

  defp length_of(points) do
    points
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [a, b] -> :boids_vec.dist(a, b) end)
    |> Enum.sum()
  end

  defp angle({ax, ay}, {bx, by}), do: :math.acos(max(-1.0, min(1.0, ax * bx + ay * by))) * 180 / :math.pi()

  # The 6 cells around a cell, in the order of their angles from the
  # cell: the cells whose center is at the width of a hexagon.
  defp around(grid, {i, j}) do
    c = center(grid, {i, j})
    w = :boids_grid.cell_size(grid)

    for(
      di <- -1..1,
      dj <- -1..1,
      {di, dj} != {0, 0},
      n = {i + di, j + dj},
      abs(:boids_vec.dist(center(grid, n), c) - w) < 1.0e-3 * w,
      do: n
    )
    |> Enum.sort_by(fn n ->
      {x, y} = :boids_vec.sub(center(grid, n), c)
      a = :math.atan2(y, x) * 180 / :math.pi()
      if a < -1.0e-6, do: a + 360, else: a
    end)
  end

  # True when a segment is in open hexagons: its points at each tenth of
  # a width.
  defp open_line?(grid, {ax, ay}, {bx, by}) do
    parts = max(1, ceil(10 * :boids_vec.dist({ax, ay}, {bx, by}) / :boids_grid.cell_size(grid)))

    Enum.all?(0..parts, fn n ->
      :boids_grid.walkable(grid, {ax + (bx - ax) * n / parts, ay + (by - ay) * n / parts})
    end)
  end

  # --- The shortest ways ---------------------------------------------------
  #
  # The shortest way in the plane around the blocked hexagons (and the
  # hexagons outside the grid) is a line of straight parts from corner to
  # corner of the blocked hexagons. A way turns only at a corner of one
  # blocked hexagon of its three: so the search is in a graph of the goal
  # and of these corners, with an edge between two of them that see each
  # other (the algorithm of Dijkstra).

  # The blocked hexagons of a grid: its blocked cells, and the ring of the
  # cells outside it.
  defp walls(grid) do
    {cols, rows} = :boids_grid.size(grid)
    for i <- -1..cols, j <- -1..rows, :boids_grid.blocked(grid, {i, j}), do: {i, j}
  end

  # The corner of three cells that touch: the mean of their centers.
  defp corner(grid, a, b, c) do
    [p, q, r] = for x <- [a, b, c], do: center(grid, x)
    :boids_vec.scale(:boids_vec.add(:boids_vec.add(p, q), r), 1 / 3)
  end

  # The corners where a shortest way can turn.
  defp corners(grid) do
    for cell <- walls(grid),
        ns = around(grid, cell),
        {a, b} <- Enum.zip(ns, tl(ns) ++ [hd(ns)]),
        not :boids_grid.blocked(grid, a) and not :boids_grid.blocked(grid, b) do
      corner(grid, cell, a, b)
    end
    |> Enum.uniq_by(fn {x, y} -> {round(x * 1.0e6), round(y * 1.0e6)} end)
  end

  # The obstacles: convex polygons, each with a circle around it. Each
  # blocked hexagon, and between two blocked neighbors the rhombus of
  # their centers and of the two ends of their edge: a way does not go
  # along that edge, which is in neither hexagon.
  defp obstacles(grid) do
    w = :boids_grid.cell_size(grid)

    for cell <- walls(grid), ns = around(grid, cell) do
      hexagon = for {a, b} <- Enum.zip(ns, tl(ns) ++ [hd(ns)]), do: corner(grid, cell, a, b)

      rhombi =
        for {before, n, later} <-
              Enum.zip([[List.last(ns) | ns], ns, tl(ns) ++ [hd(ns)]]),
            :boids_grid.blocked(grid, n),
            cell < n do
          mid = :boids_vec.scale(:boids_vec.add(center(grid, cell), center(grid, n)), 0.5)

          {mid, w / 2,
           [center(grid, cell), corner(grid, cell, before, n), center(grid, n), corner(grid, cell, n, later)]}
        end

      [{center(grid, cell), w / @sqrt3, hexagon} | rhombi]
    end
    |> List.flatten()
    |> Enum.map(fn {c, r, points} -> {c, r, counterclockwise(points)} end)
  end

  defp counterclockwise(points) do
    area =
      Enum.sum(
        for {{x1, y1}, {x2, y2}} <- Enum.zip(points, tl(points) ++ [hd(points)]), do: x1 * y2 - x2 * y1
      )

    if area > 0, do: points, else: Enum.reverse(points)
  end

  # True when the segment from A to B does not go through the inside of an
  # obstacle, less 1.0e-9 at its edges.
  defp sees?(obstacles, {ax, ay} = a, b) do
    {dx, dy} = :boids_vec.sub(b, a)
    length = :boids_vec.norm({dx, dy})

    not Enum.any?(obstacles, fn {{cx, cy}, r, points} ->
      abs((cx - ax) * dy - (cy - ay) * dx) / max(length, 1.0e-12) < r and
        through?(a, {dx, dy}, length, points)
    end)
  end

  defp through?({ax, ay}, {dx, dy}, length, points) do
    Enum.zip(points, tl(points) ++ [hd(points)])
    |> Enum.reduce_while({0.0, 1.0}, fn {{px, py}, {qx, qy}}, {low, high} ->
      # The normal out of the polygon.
      {nx, ny} = :boids_vec.normalize({qy - py, px - qx})
      s = nx * (ax - px) + ny * (ay - py) + 1.0e-9
      m = nx * dx + ny * dy

      cond do
        abs(m) < 1.0e-12 and s < 0 -> {:cont, {low, high}}
        abs(m) < 1.0e-12 -> {:halt, :out}
        m > 0 -> {:cont, {low, min(high, -s / m)}}
        true -> {:cont, {max(low, -s / m), high}}
      end
    end)
    |> case do
      :out -> false
      {low, high} -> (high - low) * length > 1.0e-7
    end
  end

  # The length of the shortest way from each place to the center of the
  # goal: a function of a place.
  defp shortest(grid, goal) do
    obstacles = obstacles(grid)
    g = center(grid, goal)
    points = [g | corners(grid)]
    costs = dijkstra(%{g => 0.0}, :gb_sets.singleton({0.0, g}), points, obstacles, MapSet.new())

    fn place ->
      Enum.min(for {p, cost} <- costs, sees?(obstacles, place, p), do: cost + :boids_vec.dist(place, p))
    end
  end

  defp dijkstra(costs, queue, points, obstacles, done) do
    if :gb_sets.is_empty(queue) do
      costs
    else
      {{cost, p}, queue} = :gb_sets.take_smallest(queue)

      if MapSet.member?(done, p) do
        dijkstra(costs, queue, points, obstacles, done)
      else
        {costs, queue} =
          for q <- points,
              not MapSet.member?(done, q),
              through = cost + :boids_vec.dist(p, q),
              through < Map.get(costs, q, :infinity),
              sees?(obstacles, p, q),
              reduce: {costs, queue} do
            {costs, queue} -> {Map.put(costs, q, through), :gb_sets.add({through, q}, queue)}
          end

        dijkstra(costs, queue, points, obstacles, MapSet.put(done, p))
      end
    end
  end

  # Random walls: rectangles of offset cells, 2 cells or more from each
  # other and from the sides.
  defp blocks(shape, seed) do
    :rand.seed(:exsss, {seed, 5, 9})
    {cols, rows} = {16 + :rand.uniform(10), 16 + :rand.uniform(10)}

    rects =
      Enum.reduce(1..30, [], fn _, rects ->
        {w, h} = {1 + :rand.uniform(5), 1 + :rand.uniform(5)}
        {x, y} = {1 + :rand.uniform(cols - w - 2), 1 + :rand.uniform(rows - h - 2)}

        apart? =
          Enum.all?(rects, fn {a, b, c, d} -> x >= c + 2 or x + w + 2 <= a or y >= d + 2 or y + h + 2 <= b end)

        if length(rects) < 6 and apart?, do: [{x, y, x + w, y + h} | rects], else: rects
      end)

    blocked = for {a, b, c, d} <- rects, i <- a..(c - 1), j <- b..(d - 1), do: {i, j}
    :boids_grid.new(size: {cols, rows}, shape: shape, blocked: blocked)
  end

  test "the shortest ways: around one blocked hexagon, and not along the edge of two" do
    grid = :boids_grid.set_cost(open(9, 5, {:hex, :pointy, :odd}), [{4, 2}], :blocked)
    to = shortest(grid, {2, 2})
    # Across the hexagon {4, 2}: two lines to its corner.
    assert_in_delta to.(center(grid, {6, 2})), 2 * :math.sqrt(4 + 1 / 3), 1.0e-9
    assert_in_delta to.(center(grid, {5, 2})), :math.sqrt(4 + 1 / 3) + :math.sqrt(1 + 1 / 3), 1.0e-9
    assert_in_delta to.(center(grid, {2, 4})), @sqrt3, 1.0e-9
    # Two blocked hexagons with an edge between them: the line along that
    # edge goes around their two corners.
    wall = :boids_grid.set_cost(open(9, 5, {:hex, :pointy, :odd}), [{4, 2}, {5, 2}], :blocked)
    to = shortest(wall, {4, 1})
    assert to.(center(wall, {4, 3})) > 1.5 * @sqrt3
  end

  # --- A field on hexagons -------------------------------------------------

  describe "new/2 on a grid of hexagons" do
    test "makes the field of the example of the module documentation" do
      map = hexes(["..........", "...####...", "......#...", ".........."])
      ways = :boids_field.new(map, [{8, 2}])
      start = center(map, {1, 2})
      assert :boids_field.distance(ways, start) > 7.0
      assert [^start | _] = :boids_field.path(ways, start)
      # The way goes below the wall.
      assert Enum.any?(:boids_field.path(ways, start), fn p -> elem(:boids_grid.cell(map, p), 1) == 3 end)
    end

    test "makes a field on each layout: what it is, its cells and its goals" do
      for shape <- @layouts do
        grid = hexes(["........", "..#.....", "..#.....", "........"], shape, cell_size: 2.0, origin: {1, -3})
        field = :boids_field.new(grid, [{6, 2}, {0, 0}, {6, 2}])
        assert :boids_field.is_field(field)
        assert :boids_field.size(field) == {8, 4}
        assert :boids_field.cell_size(field) == 2.0
        assert :boids_field.origin(field) == {1.0, -3.0}
        assert :boids_field.goals(field) == [{0, 0}, {6, 2}]
        goal = center(grid, {6, 2})
        assert :boids_field.direction(field, goal) == {0.0, 0.0}
        assert_in_delta :boids_field.distance(field, goal), 0.0, 1.0e-12
        assert :boids_field.path(field, goal) == [goal]
        # A neighbor of the goal goes to it, and costs 1: one cell.
        for n <- around(grid, {6, 2}) do
          assert_vec(
            :boids_field.direction(field, center(grid, n)),
            :boids_vec.normalize(:boids_vec.sub(goal, center(grid, n))),
            0.01
          )

          assert_in_delta :boids_field.distance(field, center(grid, n)), 1.0, 1.0e-4
          assert :boids_field.path(field, center(grid, n)) == [center(grid, n), goal]
        end
      end

      refute :boids_field.is_field(:boids_grid.new(size: {2, 2}, shape: {:hex, :flat, :odd}))
    end

    test "refuses bad goals and bad options, as on squares" do
      grid = hexes(["....", ".#..", "...."])

      for goal <- [{1, 1}, {4, 0}, {-1, 0}, {0.0, 0}, :goal] do
        assert catch_error(:boids_field.new(grid, [goal])) == {:bad_option, {:goals, goal}}
      end

      assert catch_error(:boids_field.new(grid, [{0, 0}], exact: -1)) == {:bad_option, {:exact, -1}}
      assert catch_error(:boids_field.new(grid, [{0, 0}], margin: [0.5])) == {:bad_option, {:margin, [0.5]}}
      assert catch_error(:boids_field.new(grid, [{0, 0}], limit: 0)) == {:bad_option, {:limit, 0}}
      assert catch_error(:boids_field.new(grid, [{0, 0}], size: 2)) == {:bad_option, {:size, 2}}
    end
  end

  describe "in open land" do
    test "the value of a cell is the distance to the goal in widths, to 1 %, at each angle" do
      # One goal far away: a straight front at each angle.
      for shape <- @layouts do
        grid = open(80, 80, shape, cell_size: 0.5)
        field = :boids_field.new(grid, [{6, 6}])
        goal = center(grid, {6, 6})

        errors =
          for i <- 0..79, j <- 0..79, place = center(grid, {i, j}), :boids_vec.dist(place, goal) > 5 do
            distance = :boids_vec.dist(place, goal) / 0.5
            (:boids_field.distance(field, place) - distance) / distance
          end

        # 0.76 % at most, and never less.
        assert Enum.max(errors) < 0.01
        assert Enum.min(errors) > -1.0e-5
      end
    end

    test "the direction is the straight line to the goal: 0.3 degrees on average" do
      for shape <- @layouts do
        grid = open(60, 60, shape)
        field = :boids_field.new(grid, [{12, 15}])
        goal = center(grid, {12, 15})
        {{x0, y0}, {x1, y1}} = :boids_grid.bounds(grid)
        :rand.seed(:exsss, {1, 2, 3})

        angles =
          for _ <- 1..1000,
              place = {x0 + 3 + :rand.uniform() * (x1 - x0 - 6), y0 + 3 + :rand.uniform() * (y1 - y0 - 6)},
              :boids_vec.dist(place, goal) > 2 do
            angle(:boids_field.direction(field, place), :boids_vec.normalize(:boids_vec.sub(goal, place)))
          end

        assert Enum.sum(angles) / length(angles) < 0.5
        assert Enum.max(angles) < 3.0
      end
    end

    test "the cells near a goal start with the exact distance, when the option permits" do
      grid = open(30, 30, {:hex, :pointy, :odd})
      goal = {15, 15}
      exact = :boids_field.new(grid, [goal])
      none = :boids_field.new(grid, [goal], exact: 0)
      # 8 rings or less from the goal, the cost is the distance between the
      # centers. With exact => 0, only the neighbors of the goal have it.
      for ring <- 1..8, cell <- ring(grid, goal, ring) do
        d = :boids_vec.dist(center(grid, cell), center(grid, goal))
        assert_in_delta :boids_field.distance(exact, center(grid, cell)), d, 1.0e-4
        if ring == 1, do: assert_in_delta(:boids_field.distance(none, center(grid, cell)), d, 1.0e-4)
      end

      assert Enum.any?(
               ring(grid, goal, 2),
               &(:boids_field.distance(none, center(grid, &1)) >
                   :boids_vec.dist(center(grid, &1), center(grid, goal)) + 0.05)
             )

      # 9 rings from the goal, no cell has its value from the start.
      assert Enum.any?(
               ring(grid, goal, 9),
               &(:boids_field.distance(exact, center(grid, &1)) >
                   :boids_vec.dist(center(grid, &1), center(grid, goal)) + 1.0e-3)
             )
    end

    test "a cell starts with the exact distance only when the cells between it and the goal are open, with the cost of the goal" do
      for shape <- @layouts do
        grid =
          :boids_grid.set_cost(open(20, 20, shape), [{12, 10}], :blocked)
          |> :boids_grid.set_cost([{8, 10}], 2)

        field = :boids_field.new(grid, [{10, 10}])
        goal = center(grid, {10, 10})
        # Each cell at 4 rings or less with all the cells of its
        # parallelogram open and of the cost 1 has the distance.
        exact =
          for cell <- Enum.flat_map(1..4, &ring(grid, {10, 10}, &1)),
              between(grid, {10, 10}, cell) |> Enum.all?(&(:boids_grid.cost(grid, &1) == 1.0)),
              do: cell

        assert length(exact) > 30

        for cell <- exact do
          assert_in_delta :boids_field.distance(field, center(grid, cell)),
                          :boids_vec.dist(center(grid, cell), goal),
                          1.0e-4
        end

        # Behind the blocked cell and behind the cell of the cost 2, the
        # cells along the line have no exact start.
        for {from, k} <- [{{12, 10}, 0}, {{8, 10}, 3}] do
          behind = Enum.at(around(grid, from), k)

          assert :boids_field.distance(field, center(grid, behind)) >
                   :boids_vec.dist(center(grid, behind), goal) + 1.0e-3
        end
      end
    end

    test "with many goals, the exact start is smaller" do
      grid = open(70, 70, {:hex, :pointy, :even})
      # 100 goals: the start has 5 rings around each goal.
      goals = for i <- 0..9, j <- 0..9, do: {5 + 6 * i, 5 + 6 * j}
      field = :boids_field.new(grid, goals)
      one = :boids_field.new(grid, [{5, 5}])
      assert_in_delta :boids_field.distance(field, center(grid, {5, 5})), 0.0, 1.0e-12
      assert_in_delta :boids_field.distance(field, center(grid, {8, 5})), 3.0, 1.0e-4
      # At 3 rings from a goal, the two fields have the same cost.
      for cell <- ring(grid, {5, 5}, 3),
          do:
            assert_in_delta(
              :boids_field.distance(field, center(grid, cell)),
              :boids_field.distance(one, center(grid, cell)),
              1.0e-4
            )
    end
  end

  describe "with walls" do
    test "near a wall, the direction goes to the center of the next cell: a neighbor" do
      for shape <- @layouts do
        # A blocked hexagon in the way to the goal.
        grid = open(20, 20, shape)
        start = {6, 10}
        [e0 | _] = around(grid, start)
        grid = :boids_grid.set_cost(grid, [e0], :blocked)
        far = Enum.reduce(1..8, start, fn _, c -> Enum.at(around(grid, c), 0) end)
        field = :boids_field.new(grid, [far])
        # A place between the cell and the blocked neighbor: its triangle
        # has the blocked cell.
        pos =
          :boids_vec.add(
            center(grid, start),
            :boids_vec.scale(:boids_vec.sub(center(grid, e0), center(grid, start)), 0.3)
          )

        direction = :boids_field.direction(field, pos)
        # The way goes around the blocked neighbor: to the center of one of
        # the two neighbors beside it.
        [_, n1 | _] = around(grid, start)
        n5 = List.last(around(grid, start))

        assert Enum.any?([n1, n5], fn n ->
                 :boids_vec.dist(direction, :boids_vec.normalize(:boids_vec.sub(center(grid, n), pos))) <
                   1.0e-9
               end)
      end
    end

    test "near a wall, the direction goes to the center of the next cell: a cell across a corner" do
      for shape <- @layouts do
        grid = open(30, 30, shape)
        cell = {12, 16}
        ns = around(grid, cell)
        # The goal is at 5 times the vector to the cell across the corner of
        # the neighbors 0 and 1, and the neighbor 3 (the opposite side) is
        # blocked.
        across = Enum.at(around(grid, Enum.at(ns, 0)), 1)
        goal = Enum.reduce(1..5, cell, fn _, c -> Enum.at(around(grid, Enum.at(around(grid, c), 0)), 1) end)
        grid = :boids_grid.set_cost(grid, [Enum.at(ns, 3)], :blocked)
        field = :boids_field.new(grid, [goal])
        # A place between the cell and the blocked neighbor: its triangle
        # has the blocked cell.
        pos =
          :boids_vec.add(
            center(grid, cell),
            :boids_vec.scale(:boids_vec.sub(center(grid, Enum.at(ns, 3)), center(grid, cell)), 0.3)
          )

        assert_vec(
          :boids_field.direction(field, pos),
          :boids_vec.normalize(:boids_vec.sub(center(grid, across), pos))
        )

        # With a blocked cell beside the cell across the corner, the
        # direction goes to a neighbor.
        beside = :boids_grid.set_cost(grid, [Enum.at(ns, 1)], :blocked)
        field = :boids_field.new(beside, [goal])

        assert_vec(
          :boids_field.direction(field, pos),
          :boids_vec.normalize(:boids_vec.sub(center(grid, Enum.at(ns, 0)), pos))
        )
      end
    end

    test "a boid that follows the direction near walls stays in open hexagons" do
      for shape <- @layouts, seed <- 1..3 do
        grid = blocks(shape, seed)
        {cols, rows} = :boids_grid.size(grid)

        goal =
          Enum.find(
            for(i <- 0..(cols - 1), j <- 0..(rows - 1), do: {i, j}),
            &(not :boids_grid.blocked(grid, &1))
          )

        field = :boids_field.new(grid, [goal])
        {{x0, y0}, {x1, y1}} = :boids_grid.bounds(grid)
        :rand.seed(:exsss, {seed, 4, 4})

        for _ <- 1..80,
            pos = {x0 + :rand.uniform() * (x1 - x0), y0 + :rand.uniform() * (y1 - y0)},
            :boids_field.has_way(field, pos) do
          # Steps of a tenth of a width, for a width.
          Enum.reduce(1..10, pos, fn _, p ->
            next = :boids_vec.add(p, :boids_vec.scale(:boids_field.direction(field, p), 0.1))
            assert :boids_grid.walkable(grid, next), "#{inspect(p)} to #{inspect(next)}"
            next
          end)
        end
      end
    end

    test "in a blocked hexagon and out of the grid, the direction goes to the nearest open hexagon with a way" do
      for shape <- @layouts do
        grid = hexes(["..........", "..####....", "..####....", "..........", ".........."], shape)
        field = :boids_field.new(grid, [{8, 4}])
        {{x0, y0}, {x1, y1}} = :boids_grid.bounds(grid)
        :rand.seed(:exsss, {7, 7, 7})

        for _ <- 1..200,
            pos = {x0 - 2 + :rand.uniform() * (x1 - x0 + 4), y0 - 2 + :rand.uniform() * (y1 - y0 + 4)},
            not :boids_grid.walkable(grid, pos) do
          cell = :boids_grid.cell(grid, pos)
          # The centers of the cells with a way at 3 rings or less.
          near =
            for r <- 1..3,
                c <- ring(grid, cell, r),
                :boids_field.has_way(field, center(grid, c)),
                do: center(grid, c)

          case near do
            [] ->
              assert :boids_field.direction(field, pos) == {0.0, 0.0}

            _ ->
              to = Enum.min_by(near, &:boids_vec.dist(&1, pos))

              assert_vec(
                :boids_field.direction(field, pos),
                :boids_vec.normalize(:boids_vec.sub(to, pos)),
                1.0e-6
              )
          end

          refute :boids_field.has_way(field, pos)
          assert :boids_field.distance(field, pos) == :infinity
          assert :boids_field.path(field, pos) == []
        end

        # Far from the grid: no direction.
        assert :boids_field.direction(field, {x0 - 10, y0 - 10}) == {0.0, 0.0}
      end
    end

    test "an open hexagon with no way has no direction, a distance of infinity, and an empty way" do
      for shape <- @layouts do
        # A room with no door, and the goal outside it.
        grid = hexes([".......", ".#####.", ".#...#.", ".#####.", "......."], shape)
        field = :boids_field.new(grid, [{0, 0}])
        pos = center(grid, {3, 2})
        refute :boids_field.has_way(field, pos)
        assert :boids_field.direction(field, pos) == {0.0, 0.0}
        assert :boids_field.distance(field, pos) == :infinity
        assert :boids_field.path(field, pos) == []
        assert :boids_field.has_way(field, center(grid, {6, 4}))
      end
    end

    test "between two goals, the direction is to the goal of the cell" do
      grid = open(10, 6, {:hex, :pointy, :odd})
      field = :boids_field.new(grid, [{2, 2}, {5, 2}])
      # In the middle of the cells {3, 2} and {4, 2}: their directions are
      # opposite, and the mean is zero.
      mid = :boids_vec.scale(:boids_vec.add(center(grid, {3, 2}), center(grid, {4, 2})), 0.5)
      assert_vec(:boids_field.direction(field, :boids_vec.add(mid, {-0.01, 0.0})), {-1.0, 0.0}, 1.0e-9)
      assert_vec(:boids_field.direction(field, :boids_vec.add(mid, {0.01, 0.0})), {1.0, 0.0}, 1.0e-9)
      assert :boids_field.direction(field, mid) in [{-1.0, 0.0}, {1.0, 0.0}]
    end
  end

  describe "with costs" do
    test "the cost of a cell multiplies the distance" do
      grid = open(30, 30, {:hex, :flat, :even}, costs: for(i <- 0..29, j <- 0..29, do: {{i, j}, 2}))
      field = :boids_field.new(grid, [{4, 4}])

      for cell <- [{20, 4}, {4, 25}, {25, 25}] do
        d = :boids_vec.dist(center(grid, cell), center(grid, {4, 4}))
        assert_in_delta :boids_field.distance(field, center(grid, cell)) / (2 * d), 1.0, 0.01
      end
    end

    test "a way goes around a region of high cost when that costs less" do
      for shape <- @layouts do
        region = for i <- 8..12, j <- 4..16, do: {{i, j}, 9}
        grid = open(22, 21, shape, costs: region)
        field = :boids_field.new(grid, [{18, 10}])
        way = :boids_field.path(field, center(grid, {3, 10}))
        assert List.last(way) == center(grid, {18, 10})
        # The points of the way are not in the region: the way goes around it.
        refute Enum.any?(way, fn place -> :boids_grid.cost(grid, :boids_grid.cell(grid, place)) == 9.0 end)
        rows = for place <- way, do: elem(:boids_grid.cell(grid, place), 1)
        assert Enum.min(rows) < 4 or Enum.max(rows) > 16
        # The cost is less than the cost through the region.
        assert :boids_field.distance(field, center(grid, {3, 10})) < 10 + 5 * 9

        # A region with no way around it: the way goes through, straight.
        band = for i <- 8..12, j <- 0..20, do: {{i, j}, 9}
        through = :boids_field.new(open(22, 21, shape, costs: band), [{18, 10}])
        way = :boids_field.path(through, center(grid, {3, 10}))
        assert length_of(way) < 1.01 * :boids_vec.dist(center(grid, {3, 10}), center(grid, {18, 10}))
      end
    end

    test "a very large cost gives the value of its equation" do
      # A cost of 1.0e11 times the least cost: the integer square root of
      # its triangles is larger than 2^100.
      grid = open(10, 10, {:hex, :pointy, :odd}, costs: [{{5, 5}, 1.0e11}])
      field = :boids_field.new(grid, [{0, 0}])
      cost = :boids_field.distance(field, center(grid, {5, 5}))
      beside = Enum.min(for n <- around(grid, {5, 5}), do: :boids_field.distance(field, center(grid, n)))
      assert cost > beside + 0.86e11 and cost < beside + 1.0e11 + 1

      assert_in_delta :boids_field.distance(field, center(grid, {9, 9})),
                      0,
                      1.0e3 + :boids_vec.dist(center(grid, {9, 9}), center(grid, {0, 0})) * 1.05
    end

    # A wall across a grid of 9 x 7 cells in the column 4, with one gate
    # cell {4, 3}, and the goal {8, 3}. A way pays the cost of the gate
    # also when the cells of the wall are blocked: it does not go along the
    # edge between a blocked cell and the gate. The numbers are the costs
    # from {3, 3} less the costs from {5, 3}: with a gate of the cost 1, and
    # with a gate of the cost 7 in a blocked wall and in a wall of the cost
    # 100.
    test "a gate with a cost in a blocked wall costs as much as in a wall of a high cost" do
      gate = fn shape, cost, wall ->
        grid =
          open(9, 7, shape)
          |> :boids_grid.set_cost(for(j <- 0..6, j != 3, do: {4, j}), wall)
          |> :boids_grid.set_cost([{4, 3}], cost)

        field = :boids_field.new(grid, [{8, 3}])
        d = fn cell -> :boids_field.distance(field, center(grid, cell)) end
        {d.({3, 3}) - d.({5, 3}), field, grid}
      end

      numbers = %{
        {:hex, :pointy, :odd} => {2.0, 7.34},
        {:hex, :pointy, :even} => {2.0, 8.0},
        {:hex, :flat, :odd} => {1.73, 7.06},
        {:hex, :flat, :even} => {1.73, 7.06}
      }

      for {shape, {free, stone}} <- numbers do
        {open, _, _} = gate.(shape, 1, :blocked)
        {blocked, field, grid} = gate.(shape, 7, :blocked)
        {high, _, _} = gate.(shape, 7, 100)
        assert_in_delta open, free, 0.01
        assert_in_delta blocked, stone, 0.01
        assert_in_delta high, stone, 0.01
        # The gate adds 5.3 to 6, as the 6 of the gate on squares.
        assert blocked - open > 5.3 and blocked - open < 6.01
        # From the cell before the gate, the direction goes to the gate.
        to = :boids_vec.normalize(:boids_vec.sub(center(grid, {4, 3}), center(grid, {3, 3})))
        assert angle(:boids_field.direction(field, center(grid, {3, 3})), to) < 1.0
      end
    end

    test "costs that are very different give the values of their equation" do
      # A way of one row: the goal, a cell of the cost 500, and cells of
      # the cost 1. The march jumps over the buckets with no cell.
      grid =
        hexes(["######", "......", "######"], {:hex, :pointy, :odd}) |> :boids_grid.set_cost([{1, 1}], 500)

      field = :boids_field.new(grid, [{0, 1}])
      assert_in_delta :boids_field.distance(field, center(grid, {1, 1})), 500.0, 1.0e-3
      assert_in_delta :boids_field.distance(field, center(grid, {5, 1})), 504.0, 1.0e-3
      assert_vec(:boids_field.direction(field, center(grid, {4, 1})), {-1.0, 0.0})
    end
  end

  describe "the margin" do
    # The cells of a grid with their rings from the nearest blocked cell
    # or side of the grid.
    defp rings(grid) do
      {cols, rows} = :boids_grid.size(grid)
      cells = for i <- 0..(cols - 1), j <- 0..(rows - 1), not :boids_grid.blocked(grid, {i, j}), do: {i, j}

      walls =
        for c <- cells, Enum.any?(around(grid, c), &:boids_grid.blocked(grid, &1)), into: %{}, do: {c, 1}

      Enum.reduce(2..10, walls, fn n, seen ->
        next =
          for {c, m} <- seen,
              m == n - 1,
              a <- around(grid, c),
              a in cells,
              not is_map_key(seen, a),
              into: %{},
              do: {a, n}

        Map.merge(seen, next)
      end)
    end

    test "multiplies the cost of each cell by the number of its ring from a wall" do
      for shape <- @layouts do
        grid =
          hexes(
            [
              "................",
              "..##............",
              "..##....5.......",
              "........#.......",
              "................",
              "................",
              "................",
              "................",
              "................",
              "................",
              "................"
            ],
            shape
          )

        margin = [3, 2.5, 2]
        factors = rings(grid)

        costs =
          for {cell, n} <- factors, n <= 3, do: {cell, :boids_grid.cost(grid, cell) * Enum.at(margin, n - 1)}

        same =
          :boids_grid.new(
            size: :boids_grid.size(grid),
            shape: shape,
            blocked: for(i <- 0..15, j <- 0..10, :boids_grid.blocked(grid, {i, j}), do: {i, j}),
            costs: costs
          )

        # The two grids have the least cost 1, at 4 rings or more from the
        # walls, so their values have the same scale.
        field = :boids_field.new(grid, [{8, 5}], margin: margin)
        plain = :boids_field.new(same, [{8, 5}])
        assert :boids_field.new(grid, [{8, 5}], margin: []) == :boids_field.new(grid, [{8, 5}])

        for i <- 0..15, j <- 0..10, pos = center(grid, {i, j}) do
          assert_in_delta_or_infinity(
            :boids_field.distance(field, pos),
            :boids_field.distance(plain, pos),
            1.0e-6
          )
        end
      end
    end

    test "keeps a way away from a wall when the way has room" do
      for shape <- @layouts do
        # A wall in the middle, with the start and the goal below its two ends.
        grid = open(30, 14, shape, blocked: for(i <- 5..24, do: {i, 5}))
        {start, goal} = {center(grid, {2, 6}), center(grid, {27, 6})}
        near = :boids_field.path(:boids_field.new(grid, [{27, 6}]), start)
        away = :boids_field.path(:boids_field.new(grid, [{27, 6}], margin: [3, 2]), start)
        assert hd(away) == start and List.last(away) == goal
        # With the margin, the long part of the way is at 2 rings or more
        # from the wall.
        rings = rings(grid)
        far = Enum.filter(away, fn p -> Map.get(rings, :boids_grid.cell(grid, p), 0) not in [1, 2] end)
        assert length(far) >= 2
        assert length_of(away) > length_of(near) + 1.0
        for [a, b] <- Enum.chunk_every(away, 2, 1, :discard), do: assert(open_line?(grid, a, b))
      end
    end

    test "a way through a door of one cell still exists, and a goal beside a wall has its way" do
      for shape <- @layouts do
        grid = open(21, 11, shape, blocked: for(j <- 0..10, j != 5, do: {10, j}))
        plain = :boids_field.new(grid, [{18, 5}, {11, 0}])
        field = :boids_field.new(grid, [{18, 5}, {11, 0}], margin: [3, 2])

        for place <- [center(grid, {2, 5}), center(grid, {2, 1}), center(grid, {8, 9})] do
          way = :boids_field.path(field, place)
          assert List.last(way) in [center(grid, {18, 5}), center(grid, {11, 0})]
          for [a, b] <- Enum.chunk_every(way, 2, 1, :discard), do: assert(open_line?(grid, a, b))
          assert :boids_field.distance(field, place) > :boids_field.distance(plain, place) + 2
        end

        assert_in_delta :boids_field.distance(field, center(grid, {11, 0})), 0.0, 1.0e-12
      end
    end
  end

  defp assert_in_delta_or_infinity(:infinity, b, _delta), do: assert(b == :infinity)
  defp assert_in_delta_or_infinity(a, b, delta), do: assert_in_delta(a, b, delta)

  describe "a wall along a column of pointy hexagons (a row of flat ones)" do
    # A wall of 20 hexagons: its side is a zigzag, at 0 and at half a
    # width from a straight line along it.
    defp long_wall(shape) do
      frame = fn {a, b} -> if elem(shape, 1) == :pointy, do: {a, b}, else: {b, a} end
      {cols, rows} = frame.({20, 26})
      {open(cols, rows, shape, blocked: for(j <- 2..21, do: frame.({10, j}))), frame}
    end

    test "a way along the wall is at most 2 % longer than the straight line beside it" do
      for shape <- @layouts,
          {start, goal} <- [{{9, 2}, {9, 22}}, {{9, 3}, {9, 22}}, {{9, 2}, {9, 21}}, {{8, 3}, {8, 23}}] do
        {grid, frame} = long_wall(shape)
        {a, b} = {center(grid, frame.(start)), center(grid, frame.(goal))}
        field = :boids_field.new(grid, [frame.(goal)])
        way = :boids_field.path(field, a)
        assert hd(way) == a and List.last(way) == b

        assert length_of(way) <= 1.02 * :boids_vec.dist(a, b),
               "#{inspect({shape, start, length_of(way) / :boids_vec.dist(a, b)})}"

        # The cost too: the values of the cells beside the wall come from
        # the unfolded triangles.
        assert :boids_field.distance(field, a) <= 1.02 * :boids_vec.dist(a, b)
        for [p, q] <- Enum.chunk_every(way, 2, 1, :discard), do: assert(open_line?(grid, p, q))
      end
    end

    test "a boid with the rule flow goes along the wall in a straight way" do
      for shape <- @layouts do
        {grid, frame} = long_wall(shape)
        # The rows not in offset: their cells beside the wall are at half a
        # width from it, on a straight line along it.
        first = if elem(shape, 2) == :odd, do: 2, else: 3
        {a, b} = {center(grid, frame.({9, first})), center(grid, frame.({9, first + 20}))}
        field = :boids_field.new(grid, [frame.({9, first + 20})])
        rules = [{:flow, 1.0, field: {:named, :exit}}]

        boid =
          :boids_boid.new(pos: a, max_speed: 2.0, max_force: 20.0, rules: rules, walkable: {:named, :land})

        seen = %{fields: %{exit: field}, grids: %{land: grid}}

        trail =
          Enum.scan(1..120, boid, fn _, boid -> :boids_boid.step(boid, [], seen, 0.1) end)
          |> Enum.map(& &1.pos)
          |> Enum.take_while(&(:boids_vec.dist(&1, b) > 0.5))

        assert :boids_vec.dist(List.last(trail), b) < 0.7
        # The trail is at a tenth of a width or less from the straight line.
        {dx, dy} = :boids_vec.normalize(:boids_vec.sub(b, a))
        for {x, y} <- trail, do: assert(abs((x - elem(a, 0)) * dy - (y - elem(a, 1)) * dx) < 0.1)
        assert length_of([a | trail]) <= 1.02 * :boids_vec.dist(a, List.last(trail))
      end
    end
  end

  describe "path/2" do
    test "in open land, a way is a straight line to the center of the goal" do
      for shape <- @layouts do
        grid = open(40, 40, shape)
        field = :boids_field.new(grid, [{30, 8}])

        for start <- [{2, 2}, {3, 35}, {38, 38}, {20, 9}] do
          way = :boids_field.path(field, center(grid, start))
          assert hd(way) == center(grid, start) and List.last(way) == center(grid, {30, 8})
          assert length_of(way) / :boids_vec.dist(center(grid, start), center(grid, {30, 8})) < 1.005
        end
      end
    end

    test "around walls, its lines are in open hexagons, and the cost goes down along it" do
      for shape <- @layouts, seed <- 4..6 do
        grid = blocks(shape, seed)
        {cols, rows} = :boids_grid.size(grid)
        goal = {div(cols, 2), 0}
        field = :boids_field.new(grid, [goal])
        :rand.seed(:exsss, {seed, 8, 8})

        for _ <- 1..30,
            start = {:rand.uniform(cols) - 1, :rand.uniform(rows) - 1},
            :boids_field.has_way(field, center(grid, start)) do
          way = :boids_field.path(field, center(grid, start))
          assert List.last(way) == center(grid, goal)
          for [a, b] <- Enum.chunk_every(way, 2, 1, :discard), do: assert(open_line?(grid, a, b))
          costs = Enum.map(way, &:boids_field.distance(field, &1))
          assert costs == Enum.sort(costs, :desc)
        end
      end
    end
  end

  describe "the limit" do
    # A land of 60 x 40 hexagons with a river (the rows 18 to 21) and a
    # bridge of 2 hexagons (the columns 28 and 29). The goal is below the
    # river.
    defp river(shape \\ {:hex, :pointy, :odd}),
      do: open(60, 40, shape, blocked: for(i <- 0..59, i not in [28, 29], j <- 18..21, do: {i, j}))

    test "a place with a larger cost to the goals has no way, and the field has only a window of the grid" do
      for shape <- @layouts do
        grid = open(60, 60, shape)
        field = :boids_field.new(grid, [{10, 10}], limit: 5)
        assert :boids_field.size(field) == {60, 60}
        [n | _] = around(grid, {10, 10})
        two = Enum.at(around(grid, n), 0)
        assert :boids_field.has_way(field, center(grid, two))
        assert_in_delta :boids_field.distance(field, center(grid, two)), 2.0, 1.0e-4

        assert_vec(
          :boids_field.direction(field, center(grid, two)),
          :boids_vec.normalize(:boids_vec.sub(center(grid, {10, 10}), center(grid, two))),
          0.01
        )

        # Out of the limit, out of the window, and far from the goal.
        for cell <- [{18, 10}, {10, 3}, {40, 40}, {59, 0}] do
          refute :boids_field.has_way(field, center(grid, cell))
          assert :boids_field.direction(field, center(grid, cell)) == {0.0, 0.0}
          assert :boids_field.distance(field, center(grid, cell)) == :infinity
          assert :boids_field.path(field, center(grid, cell)) == []
        end

        assert :erlang.external_size(field) < :erlang.external_size(:boids_field.new(grid, [{10, 10}])) / 5
      end
    end

    test "is a cost in the unit of distance/2, and not a distance in the world" do
      # Hexagons of the width 0.25, with the cost 2: a limit of 8 is 4
      # hexagons, 1 unit of the world.
      grid =
        open(40, 40, {:hex, :flat, :odd},
          cell_size: 0.25,
          costs: for(i <- 0..39, j <- 0..39, do: {{i, j}, 2})
        )

      field = :boids_field.new(grid, [{20, 20}], limit: 8)
      line = Enum.scan(1..5, {20, 20}, fn _, c -> Enum.at(around(grid, c), 1) end)
      assert_in_delta :boids_field.distance(field, center(grid, Enum.at(line, 2))), 6.0, 1.0e-4
      assert :boids_field.has_way(field, center(grid, Enum.at(line, 3)))
      refute :boids_field.has_way(field, center(grid, Enum.at(line, 4)))
    end

    test "in a blocked hexagon, the direction goes to a cell in the limit" do
      for shape <- @layouts do
        grid = river(shape)
        field = :boids_field.new(grid, [{28, 30}], limit: 15)
        # In the water, the direction goes to the nearest cell with a way,
        # in the limit, at 3 rings or less. Far from the limit: none.
        for i <- 20..36,
            j <- 18..21,
            not :boids_grid.walkable(grid, center(grid, {i, j})),
            pos = center(grid, {i, j}) do
          case :boids_field.direction(field, pos) do
            {dx, dy} when dx == 0 and dy == 0 ->
              assert Enum.all?(
                       for(r <- 1..3, c <- ring(grid, {i, j}, r), do: c),
                       &(not :boids_field.has_way(field, center(grid, &1)))
                     )

            {dx, dy} ->
              assert Enum.any?(
                       1..40,
                       &:boids_field.has_way(field, :boids_vec.add(pos, {dx * &1 / 10, dy * &1 / 10}))
                     )
          end
        end

        assert :boids_field.direction(field, center(grid, {5, 19})) == {0.0, 0.0}
      end
    end

    test "goals far apart give a large window" do
      grid = open(100, 100, {:hex, :pointy, :even})
      far = :boids_field.new(grid, [{2, 2}, {97, 97}], limit: 10)
      near = :boids_field.new(grid, [{2, 2}, {9, 2}], limit: 10)
      all = :erlang.external_size(:boids_field.new(grid, [{2, 2}]))
      assert :erlang.external_size(far) > all * 0.9
      assert :erlang.external_size(near) < all / 10
      refute :boids_field.has_way(far, center(grid, {50, 50}))
      assert :boids_field.has_way(far, center(grid, {90, 97}))
    end

    test "the window grows at each side that the march comes near, and the field keeps the cells that the march reaches" do
      for shape <- [{:hex, :pointy, :odd}, {:hex, :flat, :even}] do
        # A wall below the goal, and a cell of the cost 30 beside the goal.
        # The march goes to the limit and 2 times 30: 70. The first window
        # has 17 rows on each side of the goal (13 columns), and the march
        # comes near its sides. The wall stops the march.
        goal = {100, 103}
        wall = for i <- 0..199, do: if(elem(shape, 1) == :pointy, do: {i, 105}, else: {105, i})
        beside = if elem(shape, 1) == :pointy, do: {101, 103}, else: {103, 101}
        goal = if elem(shape, 1) == :pointy, do: goal, else: {103, 100}
        grid = open(200, 200, shape, blocked: wall, costs: [{beside, 30}])
        whole = :boids_field.new(grid, [goal])
        field = :boids_field.new(grid, [goal], limit: 10)

        # The window of the field, in the frame of the grid (the columns
        # and the rows of a flat grid change places): the cells at 70 or
        # less, and 5 cells more on each side.
        frame = fn {i, j} -> if elem(shape, 1) == :pointy, do: {i, j}, else: {j, i} end

        {is, js} =
          Enum.unzip(
            for i <- 0..199,
                j <- 0..199,
                :boids_field.distance(whole, center(grid, {i, j})) <= 70,
                do: frame.({i, j})
          )

        assert boids_hex_field(field, :first) == {Enum.min(is) - 5, Enum.min(js) - 5}
        assert boids_hex_field(field, :cols) == Enum.max(is) - Enum.min(is) + 11
        assert boids_hex_field(field, :rows) == Enum.max(js) - Enum.min(js) + 11

        for i <- 80..120,
            j <- 80..120,
            cell = {i, j},
            place <- [center(grid, cell), :boids_vec.add(center(grid, cell), {0.2, -0.1})] do
          # At the center of a cell, distance/2 is the mean of three cells
          # with the weights 1, 0 and 0 to the precision of the floats: a
          # cell with the cost of the limit is in the limit or not.
          cost = :boids_field.distance(whole, center(grid, cell))

          cond do
            cost != :infinity and abs(cost - 10) < 1.0e-6 ->
              :ok

            cost <= 10 ->
              assert :boids_field.has_way(field, place)
              assert :boids_field.direction(field, place) == :boids_field.direction(whole, place)
              assert :boids_field.distance(field, place) == :boids_field.distance(whole, place)
              assert :boids_field.path(field, place) == :boids_field.path(whole, place)

            true ->
              refute :boids_field.has_way(field, place)
          end
        end
      end
    end

    test "with a cheaper cell of the grid out of the window, the values are the same to 1/100,000" do
      :rand.seed(:exsss, {5, 5, 5})
      blocked = for i <- 0..119, j <- 0..119, :rand.uniform() < 0.15, do: {i, j}
      cheap = for i <- 100..119, j <- 100..119, {i, j} not in blocked, do: {{i, j}, 0.5}

      costs =
        cheap ++
          for(
            i <- 0..99,
            j <- 0..119,
            rem(div(i, 5) + div(j, 5), 4) == 0,
            {i, j} not in blocked,
            do: {{i, j}, 2.5}
          )

      grid = open(120, 120, {:hex, :pointy, :odd}, blocked: blocked, costs: costs)
      goal = Enum.find(for(i <- 20..40, do: {i, 20}), &(not :boids_grid.blocked(grid, &1)))
      whole = :boids_field.new(grid, [goal])
      field = :boids_field.new(grid, [goal], limit: 30)

      places =
        for i <- 0..60,
            j <- 0..60,
            place = center(grid, {i, j}),
            :boids_field.has_way(field, place),
            do: place

      for place <- places do
        cost = :boids_field.distance(whole, place)
        assert_in_delta :boids_field.distance(field, place), cost, 1.0e-5 * cost
      end

      # The directions are the same, but where two ways have the same cost:
      # the cell goes to one of them (1 place of 1,657).
      other =
        Enum.count(
          places,
          &(:boids_vec.dist(:boids_field.direction(field, &1), :boids_field.direction(whole, &1)) > 0.02)
        )

      assert other <= length(places) / 200
    end

    test "a boid at the edge of the limit does the same steps as with no limit, and goes into no wall" do
      grid = river()

      for margin <- [[], [3, 2]] do
        whole = :boids_field.new(grid, [{28, 30}], margin: margin)
        field = :boids_field.new(grid, [{28, 30}], margin: margin, limit: 15)

        edge =
          for i <- 0..59,
              j <- 0..39,
              cost = :boids_field.distance(field, center(grid, {i, j})),
              cost != :infinity and cost > 12,
              do: center(grid, {i, j})

        assert length(edge) > 20

        for pos <- edge do
          start =
            :boids_boid.new(
              pos: pos,
              max_speed: 4.0,
              rules: [{:flow, 1.0, field: {:named, :exit}}],
              walkable: {:named, :land}
            )

          Enum.reduce(1..80, {start, start}, fn _, {a, b} ->
            a = :boids_boid.step(a, [], %{fields: %{exit: field}, grids: %{land: grid}}, 0.1)
            b = :boids_boid.step(b, [], %{fields: %{exit: whole}, grids: %{land: grid}}, 0.1)
            assert a.pos == b.pos
            assert :boids_grid.walkable(grid, a.pos)
            {a, b}
          end)
        end
      end
    end
  end

  describe "a world with a field on hexagons" do
    defp world(opts) do
      {:ok, world} = :boids.start_world(opts)
      on_exit(fn -> :boids.stop_world(world) end)
      world
    end

    defp in_open_hexagons?(world, grid),
      do: Enum.all?(:boids.snapshot(world), fn %{pos: pos} -> :boids_grid.walkable(grid, pos) end)

    test "set_field/3, field/2 and the rule flow: boids go over the bridge to the goal, and never into the water" do
      grid = river({:hex, :pointy, :even})
      goal = center(grid, {28, 30})
      world = world(bounds: :boids_grid.bounds(grid), defaults: %{walkable: {:named, :land}, tick: :manual})
      :ok = :boids.set_grid(world, :land, grid)
      field = :boids_field.new(grid, [{28, 30}], margin: [3, 2])
      :ok = :boids.set_field(world, :exit, field)
      assert :boids.field(world, :exit) == {:ok, field}
      rules = [{:flow, 1.0, field: {:named, :exit}}, {:separation, 1.0, radius: 0.7}]
      area = {{5.0, 2.0}, {50.0, 12.0}}

      {:ok, ids} =
        :boids.populate(world, 30,
          area: area,
          rules: rules,
          max_speed: 4.0,
          max_force: 40.0,
          perception: 2.0,
          seed: 3
        )

      for _ <- 1..300 do
        :ok = :boids.step(world, 0.1)
        assert in_open_hexagons?(world, grid)
      end

      near = Enum.count(:boids.snapshot(world), fn %{pos: pos} -> :boids_vec.dist(pos, goal) < 4.0 end)
      assert near >= 0.9 * length(ids)
      :ok = :boids.remove_field(world, :exit)
      assert :boids.field(world, :exit) == :error
    end

    test "a save of a world with a field on hexagons loads again, and its boids go on to the goal" do
      grid = river({:hex, :flat, :odd})
      field = :boids_field.new(grid, [{30, 28}], limit: 60)
      options = [bounds: :boids_grid.bounds(grid), defaults: %{walkable: {:named, :land}, tick: :manual}]
      rules = [{:flow, 1.0, field: {:named, :exit}}, {:separation, 1.0, radius: 0.7}]

      start = fn ->
        :rand.seed(:exsss, 11)
        world = world(options)
        :ok = :boids.set_grid(world, :land, grid)
        :ok = :boids.set_field(world, :exit, field)

        more = [
          area: {{2.0, 2.0}, {30.0, 14.0}},
          rules: rules,
          max_speed: 4.0,
          max_force: 40.0,
          perception: 2.0
        ]

        {:ok, _ids} = :boids.populate(world, 15, [{:seed, 5} | more])
        world
      end

      places = fn world -> Enum.sort(for b <- :boids.snapshot(world), do: b.pos) end
      steps = fn world, n -> for _ <- 1..n, do: :ok = :boids.step(world, 0.1) end
      straight = start.()
      steps.(straight, 200)

      world = start.()
      steps.(world, 20)
      save = :erlang.binary_to_term(:erlang.term_to_binary(:boids.export(world)))
      new = world(options)
      assert {:ok, %{facts: :ok}} = :boids.import(new, save)
      assert :boids.field(new, :exit) == {:ok, field}
      assert :boids.grid(new, :land) == {:ok, grid}
      steps.(new, 180)
      assert in_open_hexagons?(new, grid)
      assert places.(new) == places.(straight)
    end

    test "the scene of issue 19, shorter: boids come to their goals, and no position is in a hexagon of water" do
      # 60 boids for 30 s, each to one of 4 goals, and to the next goal when
      # it comes to its goal (examples/hexes.exs has the scene of 350 boids
      # for 60 s).
      grid = issue_map()
      goals = [{5, 5}, {55, 8}, {5, 40}, {56, 52}]
      world = world(bounds: :boids_grid.bounds(grid), defaults: %{walkable: {:named, :land}, tick: :manual})
      :ok = :boids.set_grid(world, :land, grid)

      for {goal, n} <- Enum.with_index(goals),
          do: :ok = :boids.set_field(world, n, :boids_field.new(grid, [goal]))

      rules = fn n ->
        [{:wander, 0.5}, {:flow, 1.0, field: {:named, n}}, {:separation, 1.5, radius: 0.7}, {:walls, 2.0}]
      end

      :rand.seed(:exsss, {1, 2, 3})

      {:ok, ids} =
        :boids.populate(world, 60, max_speed: 2.0, max_force: 8.0, perception: 2.0, seed: 1, rules: rules.(0))

      targets =
        Map.new(ids, fn id ->
          n = :rand.uniform(4) - 1
          :ok = :boids.update(world, id, %{rules: rules.(n)})
          {id, n}
        end)

      {_, arrived} =
        Enum.reduce(1..300, {targets, MapSet.new()}, fn _, {targets, arrived} ->
          :ok = :boids.step(world, 0.1)
          assert in_open_hexagons?(world, grid)

          Enum.reduce(:boids.snapshot(world), {targets, arrived}, fn %{id: id, pos: pos},
                                                                     {targets, arrived} ->
            n = targets[id]

            if :boids_vec.dist(pos, center(grid, Enum.at(goals, n))) < 1.5 do
              :ok = :boids.update(world, id, %{rules: rules.(rem(n + 1, 4))})
              {Map.put(targets, id, rem(n + 1, 4)), MapSet.put(arrived, id)}
            else
              {targets, arrived}
            end
          end)
        end)

      # 49 of 60.
      assert MapSet.size(arrived) > 0.6 * length(ids)
    end
  end

  describe "the time" do
    # The map of issue 19: 61 x 59 pointy hexagons (odd-r), with a river
    # across it and three bridges, two rivers with a bridge each, and a
    # lake.
    defp issue_map do
      axial = fn {i, j} -> {i - div(j - Bitwise.band(j, 1), 2), j} end

      hex_distance = fn a, b ->
        {q1, r1} = axial.(a)
        {q2, r2} = axial.(b)
        div(abs(q1 - q2) + abs(r1 - r2) + abs(q1 + r1 - q2 - r2), 2)
      end

      water =
        for j <- 0..58,
            i <- 0..60,
            (j in 27..31 and i not in [8, 9, 30, 50, 51, 52]) or
              (j <= 26 and i in 20..22 and j not in [12, 13]) or
              (j >= 32 and i in 14..15 and j not in [44, 45]) or hex_distance.({i, j}, {44, 45}) <= 5,
            do: {i, j}

      open(61, 59, {:hex, :pointy, :odd}, blocked: water)
    end

    defp reductions(fun) do
      {:reductions, before} = Process.info(self(), :reductions)
      value = fun.()
      {:reductions, later} = Process.info(self(), :reductions)
      {later - before, value}
    end

    test "on the map of issue 19, a field on hexagons takes less work than on the squares of the workaround" do
      hexes = issue_map()
      {_, {width, height}} = :boids_grid.bounds(hexes)

      squares =
        :boids_grid.new(
          size: {ceil(width / 0.25), ceil(height / 0.25)},
          cell_size: 0.25,
          blocked: fn c -> not :boids_grid.walkable(hexes, c) end
        )

      goal = center(hexes, {5, 5})
      {hex_work, field} = reductions(fn -> :boids_field.new(hexes, [{5, 5}]) end)
      {square_work, _} = reductions(fn -> :boids_field.new(squares, [:boids_grid.cell(squares, goal)]) end)
      assert :boids_field.has_way(field, center(hexes, {55, 52}))
      # 340,000 reductions against 2.9 million.
      assert hex_work < square_work / 5
    end

    test "is in proportion to the number of the cells" do
      work = fn size ->
        blocked = fn {x, y} -> rem(floor(x), 16) == 7 and rem(floor(y), 11) != 3 end
        grid = open(size, size, {:hex, :pointy, :odd}, blocked: blocked)
        {count, field} = reductions(fn -> :boids_field.new(grid, [{div(size, 5), div(size, 5)}]) end)
        assert :boids_field.has_way(field, center(grid, {size - 2, size - 2}))
        count
      end

      # 200 x 200 hexagons: 4.5 million reductions (squares: 2.5 million).
      large = work.(200)
      assert large < 6_000_000
      assert large < 5 * work.(100)
    end
  end

  # --- The properties ------------------------------------------------------

  property "the ways: distance/2 and path/2 against the shortest ways around the walls, on the 4 layouts" do
    check all(seed <- integer(1..100_000), max_runs: 12) do
      for shape <- @layouts do
        grid = blocks(shape, seed)
        {cols, rows} = :boids_grid.size(grid)
        open = for i <- 0..(cols - 1), j <- 0..(rows - 1), not :boids_grid.blocked(grid, {i, j}), do: {i, j}
        :rand.seed(:exsss, {seed, 1, 1})
        goal = Enum.random(open)
        field = :boids_field.new(grid, [goal])
        to = shortest(grid, goal)

        for start <- Enum.take_random(open, 8),
            pos = center(grid, start),
            :boids_field.has_way(field, pos),
            best = to.(pos),
            best >= 3 do
          cost = :boids_field.distance(field, pos)
          way = :boids_field.path(field, pos)
          # The cost is 1 % or less under the cost of the shortest way, where
          # two ways around a wall meet (0.74 % at most on 1,600 maps), and
          # the way is not shorter. A way loses up to about a width at a
          # corner of a wall: on 3,200 maps, each cost was at most 5 % and
          # 0.56 widths more, and each way 5 % and 1.23 widths
          # (docs/fields.md). The bounds have a margin.
          assert cost >= best * (1 - 0.01)
          assert length_of(way) >= best * (1 - 1.0e-5)
          assert cost <= 1.05 * best + 1.0, "#{inspect({shape, seed, start, goal, cost, best})}"

          assert length_of(way) <= 1.05 * best + 1.5,
                 "#{inspect({shape, seed, start, goal, length_of(way), best})}"
        end
      end
    end
  end

  property "each open cell with a way to a goal has a direction, and its way ends at a goal" do
    check all(
            shape <- member_of(@layouts),
            cols <- integer(2..12),
            rows <- integer(2..12),
            cells <- list_of(member_of([:open, :open, :open, :blocked, :high]), length: cols * rows),
            goal_at <- integer(0..(cols * rows - 1)),
            exact <- member_of([0, 2, 8]),
            uniform <- boolean(),
            max_runs: 150
          ) do
      kinds =
        cells
        |> List.replace_at(goal_at, :open)
        |> Enum.map(fn kind -> if uniform and kind == :high, do: :open, else: kind end)
        |> Enum.with_index(fn kind, at -> {{rem(at, cols), div(at, cols)}, kind} end)

      goal = {rem(goal_at, cols), div(goal_at, cols)}

      grid =
        open(cols, rows, shape,
          blocked: for({cell, :blocked} <- kinds, do: cell),
          costs: for({cell, :high} <- kinds, do: {cell, 4})
        )

      field = :boids_field.new(grid, [goal], exact: exact)
      # The cells with a way: a search from the goal across the open cells.
      reached =
        Enum.reduce_while(1..(cols * rows), MapSet.new([goal]), fn _, seen ->
          next =
            MapSet.union(
              seen,
              MapSet.new(for c <- seen, n <- around(grid, c), not :boids_grid.blocked(grid, n), do: n)
            )

          if next == seen, do: {:halt, seen}, else: {:cont, next}
        end)

      for {cell, _kind} <- kinds, place = center(grid, cell) do
        way = :boids_field.path(field, place)

        cond do
          cell == goal ->
            assert :boids_field.direction(field, place) == {0.0, 0.0}
            assert way == [place]

          MapSet.member?(reached, cell) ->
            {dx, dy} = :boids_field.direction(field, place)
            assert_in_delta :boids_vec.norm({dx, dy}), 1.0, 1.0e-9
            assert :boids_grid.hit(grid, place, :boids_vec.add(place, {dx * 0.5, dy * 0.5})) == :none
            assert :boids_field.distance(field, place) > 0
            assert hd(way) == place and List.last(way) == center(grid, goal)
            costs = Enum.map(way, &:boids_field.distance(field, &1))
            assert costs == Enum.sort(costs, :desc)

          true ->
            refute :boids_field.has_way(field, place)
            {dx, dy} = :boids_field.direction(field, place)

            assert {dx, dy} == {0.0, 0.0} or
                     (:boids_grid.blocked(grid, cell) and abs(:boids_vec.norm({dx, dy}) - 1) < 1.0e-9)

            assert :boids_field.distance(field, place) == :infinity
            assert way == []
        end
      end
    end
  end

  property "the values do not change with the order of the march: a land at another place of a larger grid, and upside down" do
    check all(
            shape <- member_of(@layouts),
            cols <- integer(3..14),
            rows <- integer(3..14),
            cells <- list_of(member_of([:open, :open, :open, :blocked, :high]), length: cols * rows),
            goal_at <- integer(0..(cols * rows - 1)),
            # Along a row in offset, a move of 1 cell; across, of 2 rows.
            {di, dj} <- tuple({integer(1..9), integer(1..4)}),
            margin <- member_of([[], [2]]),
            max_runs: 60
          ) do
      frame = fn {a, b} -> if elem(shape, 1) == :pointy, do: {a, b}, else: {b, a} end
      kinds = Enum.with_index(cells, fn kind, at -> {{rem(at, cols), div(at, cols)}, kind} end)
      goal = {rem(goal_at, cols), div(goal_at, cols)}
      kinds = List.keyreplace(kinds, goal, 0, {goal, :open})
      {ci, cj} = frame.({cols, rows})

      small =
        open(ci, cj, shape,
          blocked: for({c, :blocked} <- kinds, do: frame.(c)),
          costs: for({c, :high} <- kinds, do: {frame.(c), 4})
        )

      # The same land in a larger grid, with all the other cells blocked: the
      # cells have other indexes. With an odd number of rows, a row and the
      # row at the same place from the other end are both in offset or both
      # not, so the land upside down has the same hexagons, and the march
      # takes its cells in another order: the neighbors of a cell come in the
      # opposite order of the directions.
      lj = rows + 2 * dj + 5 - rem(rows, 2)
      li = cols + di + 5
      moved = fn {i, j} -> {i + di, j + 2 * dj} end
      turned = fn {i, j} -> {i + di, lj - 1 - j - 2 * dj} end

      [same, other] =
        for move <- [moved, turned] do
          inside = MapSet.new(for {c, _} <- kinds, do: frame.(move.(c)))
          {gi, gj} = frame.({li, lj})
          others = for i <- 0..(gi - 1), j <- 0..(gj - 1), not MapSet.member?(inside, {i, j}), do: {i, j}

          large =
            open(gi, gj, shape,
              blocked: others ++ for({c, :blocked} <- kinds, do: frame.(move.(c))),
              costs: for({c, :high} <- kinds, do: {frame.(move.(c)), 4})
            )

          :boids_field.new(large, [frame.(move.(goal))], margin: margin)
        end

      field = :boids_field.new(small, [frame.(goal)], margin: margin)

      for {cell, _} <- kinds do
        {cost, dx, dy} = stored(field, frame.(cell))
        assert stored(same, frame.(moved.(cell))) == {cost, dx, dy}
        # Upside down, the same values. Of two triangles with the same value,
        # the direction comes from the first one, so it can be another.
        assert elem(stored(other, frame.(turned.(cell))), 0) == cost
      end
    end
  end

  property "with a limit, a place in the limit has the direction, the cost and the way of a field with no limit" do
    check all(
            shape <- member_of(@layouts),
            cols <- integer(4..40),
            rows <- integer(4..40),
            cells <- list_of(member_of([:open, :open, :open, :blocked, :high]), length: cols * rows),
            goals <- uniq_list_of(integer(0..(cols * rows - 1)), min_length: 1, max_length: 3),
            margin <- member_of([[], [3, 2], [2]]),
            limit <- one_of([float(min: 1.0, max: 25.0), float(min: 1.0, max: 8.0)]),
            walls <-
              list_of(tuple({member_of([:row, :column]), integer(0..39), integer(-1..39)}), max_length: 3),
            near <- member_of([nil, nil, 10, 40]),
            exact <- member_of([8, 8, 0, 30]),
            max_runs: 60
          ) do
      goals = for at <- goals, do: {rem(at, cols), div(at, cols)}

      lines =
        MapSet.new(
          for {axis, at, door} <- walls,
              {count, across} = if(axis == :row, do: {cols, rows}, else: {rows, cols}),
              n <- 0..(count - 1),
              door < 0 or n != rem(door, count),
              do: if(axis == :row, do: {n, rem(at, across)}, else: {rem(at, across), n})
        )

      beside? = fn cell -> Enum.any?(goals, fn goal -> cell in around(open(cols, rows, shape), goal) end) end

      # The goals have the cost 1, the least cost of the grid: the window
      # has the least cost of the grid, and the values are the same.
      kinds =
        Enum.with_index(cells, fn kind, at ->
          cell = {rem(at, cols), div(at, cols)}

          cond do
            cell in goals -> {cell, :open}
            MapSet.member?(lines, cell) -> {cell, :blocked}
            near != nil and kind != :blocked and beside?.(cell) -> {cell, :near}
            true -> {cell, kind}
          end
        end)

      grid =
        open(cols, rows, shape,
          blocked: for({cell, :blocked} <- kinds, do: cell),
          costs: for({cell, :high} <- kinds, do: {cell, 3}) ++ for({cell, :near} <- kinds, do: {cell, near})
        )

      whole = :boids_field.new(grid, goals, margin: margin, exact: exact)
      field = :boids_field.new(grid, goals, margin: margin, exact: exact, limit: limit)

      for {cell, kind} <- kinds,
          c = center(grid, cell),
          place <- [c, :boids_vec.add(c, {0.2, -0.25}), :boids_vec.add(c, {-0.3, 0.1})] do
        cost = :boids_field.distance(whole, c)
        in_cell = :boids_grid.cell(grid, place) == cell

        cond do
          # At the center of a cell, distance/2 is the mean of three cells
          # with the weights 1, 0 and 0 to the precision of the floats.
          cost != :infinity and abs(cost - limit) < 1.0e-6 ->
            :ok

          kind != :blocked and cost != :infinity and cost <= limit and in_cell ->
            assert :boids_field.has_way(field, place)
            assert :boids_field.direction(field, place) == :boids_field.direction(whole, place)
            assert :boids_field.distance(field, place) == :boids_field.distance(whole, place)
            assert :boids_field.path(field, place) == :boids_field.path(whole, place)

          kind != :blocked and in_cell ->
            refute :boids_field.has_way(field, place)
            assert :boids_field.direction(field, place) == {0.0, 0.0}
            assert :boids_field.distance(field, place) == :infinity
            assert :boids_field.path(field, place) == []

          :boids_grid.blocked(grid, :boids_grid.cell(grid, place)) ->
            case :boids_field.direction(field, place) do
              {dx, dy} when dx == 0 and dy == 0 ->
                :ok

              {dx, dy} ->
                assert Enum.any?(
                         0..45,
                         &:boids_field.has_way(field, :boids_vec.add(place, {dx * &1 / 10, dy * &1 / 10}))
                       )
            end

          true ->
            :ok
        end
      end
    end
  end

  # The cost and the direction of a cell, as the binaries of a field have
  # them: the window is in the frame of the grid (a flat grid has its
  # columns as rows).
  defp stored(field, {i, j}) do
    {a, b} = if boids_hex_field(field, :flat), do: {j, i}, else: {i, j}
    {a0, b0} = boids_hex_field(field, :first)
    at = (b - b0) * boids_hex_field(field, :cols) + a - a0
    <<_::binary-size(^at * 4), cost::float-32, _::binary>> = boids_hex_field(field, :costs)
    <<_::binary-size(^at * 2), dx::signed-8, dy::signed-8, _::binary>> = boids_hex_field(field, :dirs)
    {cost, dx, dy}
  end

  # The cells at R rings from a cell.
  defp ring(grid, cell, r) do
    {_seen, last} =
      Enum.reduce(1..r, {MapSet.new([cell]), [cell]}, fn _, {seen, last} ->
        next = for c <- last, n <- around(grid, c), not MapSet.member?(seen, n), uniq: true, do: n
        {MapSet.union(seen, MapSet.new(next)), next}
      end)

    last
  end

  # The cells of the parallelogram between two cells: the cells at A
  # steps in a direction K and B steps in the direction K + 1 from the
  # first one, with A and B not more than those of the second one.
  defp between(grid, from, to) do
    c = center(grid, from)
    units = for n <- around(grid, from), do: :boids_vec.sub(center(grid, n), c)
    {dx, dy} = :boids_vec.sub(center(grid, to), c)

    Enum.find_value(0..5, fn k ->
      {ux, uy} = u = Enum.at(units, k)
      {vx, vy} = v = Enum.at(units, rem(k + 1, 6))
      det = ux * vy - uy * vx
      {i, j} = {(dx * vy - dy * vx) / det, (ux * dy - uy * dx) / det}

      if i > -1.0e-6 and j > -1.0e-6 do
        for a <- 0..round(i),
            b <- 0..round(j),
            do:
              :boids_grid.cell(
                grid,
                :boids_vec.add(c, :boids_vec.add(:boids_vec.scale(u, a), :boids_vec.scale(v, b)))
              )
      end
    end)
  end
end
