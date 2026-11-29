defmodule BoidsHexTest do
  # A grid of hexagons: boids_grid with the option shape. The cells and
  # the four layouts, the lines across the hexagons, the nearest places,
  # the walls, and the boids that walk on such a grid.
  use ExUnit.Case, async: true
  use ExUnitProperties
  import Boids.Helpers

  @layouts [{:hex, :pointy, :odd}, {:hex, :pointy, :even}, {:hex, :flat, :odd}, {:hex, :flat, :even}]
  @sqrt3 :math.sqrt(3)
  @gap 1.0e-6

  defp hexes(rows, shape \\ {:hex, :pointy, :odd}, opts \\ []),
    do: :boids_grid.from_rows(rows, Keyword.merge([shape: shape], opts))

  defp open(cols, rows, shape, opts \\ []),
    do: :boids_grid.new(Keyword.merge([size: {cols, rows}, shape: shape], opts))

  # The 6 corners of the hexagon of a cell, in the order of their angles.
  defp corners(grid, cell) do
    {cx, cy} = :boids_grid.center(grid, cell)
    s = :boids_grid.cell_size(grid) / @sqrt3

    start =
      case :boids_grid.shape(grid) do
        {:hex, :pointy, _} -> 30
        {:hex, :flat, _} -> 0
      end

    for k <- 0..5 do
      a = (start + 60 * k) * :math.pi() / 180
      {cx + s * :math.cos(a), cy + s * :math.sin(a)}
    end
  end

  defp edges(grid, cell) do
    cs = corners(grid, cell)
    Enum.zip(cs, tl(cs) ++ [hd(cs)])
  end

  # How far a point is into the hexagon of a cell: more than 0 in it, and
  # less than 0 out of it. A test of a point in a polygon.
  defp depth(grid, cell, {x, y}) do
    grid
    |> edges(cell)
    |> Enum.map(fn {{x1, y1}, {x2, y2}} ->
      ((x2 - x1) * (y - y1) - (y2 - y1) * (x - x1)) / :math.sqrt((x2 - x1) ** 2 + (y2 - y1) ** 2)
    end)
    |> Enum.min()
  end

  # The point of the hexagon of a cell nearest to a position, from its 6
  # edges: the position when it is in the hexagon.
  defp polygon_nearest(grid, cell, pos) do
    if depth(grid, cell, pos) >= 0 do
      pos
    else
      grid
      |> edges(cell)
      |> Enum.map(fn {a, b} -> on_segment(pos, a, b) end)
      |> Enum.min_by(&:boids_vec.dist(&1, pos))
    end
  end

  defp on_segment(p, a, b) do
    ab = :boids_vec.sub(b, a)
    t = :boids_vec.dot(:boids_vec.sub(p, a), ab) / :boids_vec.dot(ab, ab)
    :boids_vec.add(a, :boids_vec.scale(ab, min(max(t, 0.0), 1.0)))
  end

  # The 6 cells around a cell, in the order of their angles from the
  # cell: the cells whose center is at the width of a hexagon. In offset
  # coordinates, they are at 1 or less on each axis.
  defp around(grid, {i, j}) do
    c = :boids_grid.center(grid, {i, j})
    w = :boids_grid.cell_size(grid)

    for(
      di <- -1..1,
      dj <- -1..1,
      {di, dj} != {0, 0},
      n = {i + di, j + dj},
      abs(:boids_vec.dist(:boids_grid.center(grid, n), c) - w) < 1.0e-3 * w,
      do: n
    )
    |> Enum.sort_by(fn n ->
      {x, y} = :boids_vec.sub(:boids_grid.center(grid, n), c)
      a = :math.atan2(y, x) * 180 / :math.pi()
      if a < -1.0e-6, do: a + 360, else: a
    end)
  end

  defp unit(degrees) do
    a = degrees * :math.pi() / 180
    {:math.cos(a), :math.sin(a)}
  end

  # The angles of the normals of the edges: the directions of the 6
  # neighbors.
  defp angles({:hex, :pointy, _}), do: [0, 60, 120, 180, 240, 300]
  defp angles({:hex, :flat, _}), do: [30, 90, 150, 210, 270, 330]

  describe "the option shape" do
    test "new/1 and from_rows/2 make a grid of hexagons, with the cells of a grid of squares" do
      rows = ["......", "..##..", ".3...."]

      for shape <- @layouts do
        grid = hexes(rows, shape, cell_size: 2, origin: {1, -1})
        assert :boids_grid.is_grid(grid)
        assert :boids_grid.shape(grid) == shape
        assert :boids_grid.size(grid) == {6, 3}
        assert :boids_grid.cell_size(grid) == 2.0
        assert :boids_grid.origin(grid) == {1.0, -1.0}

        assert grid ==
                 :boids_grid.new(
                   size: {6, 3},
                   shape: shape,
                   cell_size: 2,
                   origin: {1, -1},
                   blocked: [{2, 1}, {3, 1}],
                   costs: %{{1, 2} => 3}
                 )

        # The character I of the row J is the cell {I, J}, as for squares.
        squares = :boids_grid.from_rows(rows, [])
        assert :boids_grid.costs(grid) == :boids_grid.costs(squares)
        assert :boids_grid.blocked(grid, {2, 1}) and :boids_grid.blocked(grid, {3, 1})
        assert :boids_grid.cost(grid, {1, 2}) == 3.0
        assert :boids_grid.cost(grid, {6, 0}) == :infinity
        closed = :boids_grid.set_cost(grid, [{0, 0}], :blocked)
        assert :boids_grid.blocked(closed, {0, 0})
        assert :boids_grid.shape(closed) == shape
        assert :boids_grid.set_cost(closed, [{0, 0}], 1) == grid
        assert_raise ArgumentError, fn -> :boids_grid.set_cost(grid, [{6, 0}], 1) end
      end
    end

    test "a grid of squares is as before: the shape square, and a record of 7 fields" do
      grid = :boids_grid.from_rows(["..", "#."], [])
      assert :boids_grid.shape(grid) == :square
      assert :boids_grid.new(size: {2, 2}, shape: :square) == :boids_grid.new(size: {2, 2})
      # The form of a grid of an older commit, in a save: it is a grid,
      # and the functions read it.
      old =
        {:boids_grid, 1.0, {0.0, 0.0}, 2, 2, <<1.0::float-64, 1.0::float-64, -1.0::float-64, 1.0::float-64>>,
         3}

      assert old == grid
      assert :boids_grid.is_grid(old)
      refute :boids_grid.walkable(old, {0.5, 1.5})
    end

    test "refuse a bad shape" do
      for bad <- [
            :hex,
            :round,
            {:hex, :pointy},
            {:hex, :round, :odd},
            {:hex, :pointy, :all},
            {:hex, :pointy, :odd, 1}
          ] do
        assert catch_error(:boids_grid.new(size: {2, 2}, shape: bad)) == {:bad_option, {:shape, bad}}
        assert catch_error(:boids_grid.from_rows([".."], shape: bad)) == {:bad_option, {:shape, bad}}
      end

      refute :boids_grid.is_grid({:boids_hex, 1})
    end

    test "the option blocked gets the center of each hexagon" do
      me = self()

      for shape <- @layouts do
        grid =
          :boids_grid.new(
            size: {3, 2},
            shape: shape,
            cell_size: 2,
            blocked: fn pos ->
              send(me, pos)
              elem(pos, 0) < 2.5
            end
          )

        centers = for(_ <- 1..6, do: receive(do: (pos -> pos)))
        refute_received _
        assert Enum.sort(centers) == Enum.sort(for j <- 0..1, i <- 0..2, do: :boids_grid.center(grid, {i, j}))

        for j <- 0..1, i <- 0..2 do
          {x, _} = :boids_grid.center(grid, {i, j})
          assert :boids_grid.blocked(grid, {i, j}) == x < 2.5
        end
      end
    end

    test "the module documentation" do
      hexes = hexes(["......", "..##..", "......"])
      assert :boids_grid.shape(hexes) == {:hex, :pointy, :odd}
      assert :boids_grid.cell(hexes, :boids_grid.center(hexes, {3, 1})) == {3, 1}
      refute :boids_grid.walkable(hexes, :boids_grid.center(hexes, {3, 1}))
      assert length(:boids_grid.steps(hexes, {4, 1})) == 5
    end
  end

  describe "the four layouts" do
    test "the centers: the rows (pointy) or the columns (flat) in offset are half a hexagon farther" do
      w = 2.0
      s = w / @sqrt3

      at = fn shape, cell ->
        :boids_vec.sub(
          :boids_grid.center(open(3, 3, shape, cell_size: w, origin: {1, -1}), cell),
          {1.0, -1.0}
        )
      end

      # Pointy, odd-r: the row 1 is in offset along x.
      assert_vec(at.({:hex, :pointy, :odd}, {0, 0}), {w / 2, s})
      assert_vec(at.({:hex, :pointy, :odd}, {1, 0}), {1.5 * w, s})
      assert_vec(at.({:hex, :pointy, :odd}, {0, 1}), {w, 2.5 * s})
      # Pointy, even-r: the row 0 is in offset.
      assert_vec(at.({:hex, :pointy, :even}, {0, 0}), {w, s})
      assert_vec(at.({:hex, :pointy, :even}, {0, 1}), {w / 2, 2.5 * s})
      # Flat, odd-q: the column 1 is in offset along y.
      assert_vec(at.({:hex, :flat, :odd}, {0, 0}), {s, w / 2})
      assert_vec(at.({:hex, :flat, :odd}, {0, 1}), {s, 1.5 * w})
      assert_vec(at.({:hex, :flat, :odd}, {1, 0}), {2.5 * s, w})
      # Flat, even-q: the column 0 is in offset.
      assert_vec(at.({:hex, :flat, :even}, {0, 0}), {s, w})
      assert_vec(at.({:hex, :flat, :even}, {1, 0}), {2.5 * s, w / 2})
    end

    test "cell(center(C)) is C for each cell, also outside the grid" do
      for shape <- @layouts, origin <- [{0, 0}, {-2.5, 7}], w <- [1.0, 0.3, 7.0] do
        grid = open(7, 6, shape, cell_size: w, origin: origin)

        for i <- -3..9, j <- -3..8 do
          assert :boids_grid.cell(grid, :boids_grid.center(grid, {i, j})) == {i, j}
        end
      end
    end

    test "a position near an edge or a corner is in the hexagon that has it" do
      for shape <- @layouts do
        grid = open(6, 6, shape, cell_size: 1.3, origin: {-2, 5})

        checked =
          for i <- 1..4,
              j <- 1..4,
              cell = {i, j},
              candidates = [cell | around(grid, cell)],
              {a, b} <- edges(grid, cell),
              point <- [a, :boids_vec.lerp(a, b, 0.5), :boids_vec.lerp(a, b, 0.1)],
              d <- [1.0e-7, 1.0e-4, 0.01, 0.2],
              k <- 0..11,
              pos = :boids_vec.add(point, :boids_vec.scale(unit(k * 30 + 7), d)),
              [inside] <- [Enum.filter(candidates, &(depth(grid, &1, pos) > 1.0e-12))] do
            assert :boids_grid.cell(grid, pos) == inside, "#{inspect(pos)} is in #{inspect(inside)}"
          end

        assert length(checked) > 10_000
      end
    end

    test "random positions are in the hexagon that has them" do
      for shape <- @layouts do
        grid = open(6, 6, shape, cell_size: 1.3, origin: {-2, 5})

        for _ <- 1..3000 do
          pos = {-4 + :rand.uniform() * 14, 3 + :rand.uniform() * 14}
          assert depth(grid, :boids_grid.cell(grid, pos), pos) >= -1.0e-12
        end
      end
    end

    test "bounds/1 is the rectangle around all the hexagons, from the origin" do
      for shape <- @layouts, size <- [{5, 4}, {4, 5}, {2, 2}] do
        grid = :boids_grid.new(size: size, shape: shape, cell_size: 1.3, origin: {-2, 5})
        {cols, rows} = size
        all = for i <- 0..(cols - 1), j <- 0..(rows - 1), corner <- corners(grid, {i, j}), do: corner
        {xs, ys} = Enum.unzip(all)
        {{x0, y0}, {x1, y1}} = :boids_grid.bounds(grid)
        assert {x0, y0} == {-2.0, 5.0}
        assert_in_delta Enum.min(xs), x0, 1.0e-9
        assert_in_delta Enum.min(ys), y0, 1.0e-9
        assert_in_delta Enum.max(xs), x1, 1.0e-9
        assert_in_delta Enum.max(ys), y1, 1.0e-9
      end

      # Pointy: (C + 0.5) * W wide, and (1.5 * R + 0.5) * W / sqrt(3) high.
      grid = open(61, 59, {:hex, :pointy, :odd})
      {origin, {x, y}} = :boids_grid.bounds(grid)
      assert origin == {0.0, 0.0}
      assert_in_delta x, 61.5, 1.0e-9
      assert_in_delta y, 89.0 / @sqrt3, 1.0e-9
      # One row has the rectangle of two rows, with half a hexagon more
      # along the row.
      {_, {x, y}} = :boids_grid.bounds(open(3, 1, {:hex, :pointy, :odd}))
      assert_in_delta x, 3.5, 1.0e-9
      assert_in_delta y, 2 / @sqrt3, 1.0e-9
    end

    test "steps/2 gives the 6 neighbors, at the width of a hexagon, with the mean of the costs" do
      for shape <- @layouts do
        grid = :boids_grid.new(size: {6, 6}, shape: shape, cell_size: 1.7, costs: [{{2, 2}, 3}])
        steps = :boids_grid.steps(grid, {2, 2})
        assert length(steps) == 6

        for {to, cost} <- steps do
          assert_in_delta :boids_vec.dist(:boids_grid.center(grid, to), :boids_grid.center(grid, {2, 2})),
                          1.7,
                          1.0e-9

          # The mean of the costs, with the length 1.
          assert cost == 2.0
          assert {{2, 2}, 2.0} in :boids_grid.steps(grid, to)
        end

        assert Enum.sort(for {to, _} <- steps, do: to) == Enum.sort(around(grid, {2, 2}))
        # At a side of the grid, fewer steps. A blocked cell has none, and
        # no step goes to it.
        assert length(:boids_grid.steps(grid, {0, 0})) in [2, 3]
        closed = :boids_grid.set_cost(grid, [{2, 2}], :blocked)
        assert :boids_grid.steps(closed, {2, 2}) == []
        assert length(:boids_grid.steps(closed, hd(steps) |> elem(0))) == 5
      end
    end

    test "walkable/2 reads the hexagon of a position, and a place outside all the hexagons is blocked" do
      grid = hexes(["...", ".#.", "..."])
      {cx, cy} = :boids_grid.center(grid, {1, 1})
      refute :boids_grid.walkable(grid, {cx, cy})
      # Near the edge to the east, on each side of it.
      refute :boids_grid.walkable(grid, {cx + 0.5 - 1.0e-9, cy})
      assert :boids_grid.walkable(grid, {cx + 0.5 + 1.0e-9, cy})
      # The rectangle of the grid has places outside the hexagons: at a
      # corner, and at the side of a row that is not in offset.
      refute :boids_grid.walkable(grid, {0.05, 0.05})
      refute :boids_grid.walkable(grid, {0.2, :boids_grid.center(grid, {0, 1}) |> elem(1)})
      assert :boids_grid.walkable(grid, :boids_grid.center(grid, {0, 1}))
    end
  end

  describe "hit/3,4" do
    test "a line in open hexagons" do
      grid = hexes(["......", "......", "......", "......"])
      assert :boids_grid.hit(grid, {1.2, 1.0}, {1.3, 1.1}) == :none
      assert :boids_grid.hit(grid, {0.6, 0.6}, {5.4, 2.9}) == :none
      assert :boids_grid.hit(grid, {2.0, 2.0}, {2.0, 2.0}) == :none
    end

    test "the contact with each of the 6 edges: the normal of the edge, and a point just in the open hexagon" do
      for shape <- @layouts, w <- [1.0, 2.5] do
        grid = open(5, 5, shape, cell_size: w)
        c = :boids_grid.center(grid, {2, 2})

        for {n, degrees} <- Enum.zip(around(grid, {2, 2}), angles(shape)) do
          walled = :boids_grid.set_cost(grid, [n], :blocked)
          # From the center, and from a place beside the line of the
          # centers.
          for side <- [0.0, 0.2] do
            from = :boids_vec.add(c, :boids_vec.scale(unit(degrees + 90), side * w))
            to = :boids_vec.add(from, :boids_vec.scale(unit(degrees), 1.2 * w))
            {at, normal} = :boids_grid.hit(walled, from, to)
            assert_vec(normal, unit(degrees))

            assert_vec(
              at,
              :boids_vec.add(from, :boids_vec.scale(unit(degrees), (0.5 - @gap) * w)),
              1.0e-6 * w
            )

            assert :boids_grid.cell(walled, at) == {2, 2}
          end
        end
      end
    end

    test "at a corner of two blocked hexagons, the normal is between their edges" do
      for shape <- @layouts do
        grid = open(5, 5, shape)
        c = :boids_grid.center(grid, {2, 2})
        ns = around(grid, {2, 2})
        degrees = angles(shape)

        for k <- 0..5 do
          {a, b} = {Enum.at(ns, k), Enum.at(ns, rem(k + 1, 6))}
          corner = Enum.at(degrees, k) + 30
          to = :boids_vec.add(c, :boids_vec.scale(unit(corner), 1.5 / @sqrt3))
          # The two are blocked: the corner.
          {at, normal} = :boids_grid.hit(:boids_grid.set_cost(grid, [a, b], :blocked), c, to)
          assert_vec(normal, unit(corner))
          assert_vec(at, :boids_vec.add(c, :boids_vec.scale(unit(corner), 1 / @sqrt3)), 1.0e-5)
          assert :boids_grid.cell(grid, at) == {2, 2}
          # One of them: the edge of that one.
          {_, normal} = :boids_grid.hit(:boids_grid.set_cost(grid, [a], :blocked), c, to)
          assert_vec(normal, unit(Enum.at(degrees, k)))
          {_, normal} = :boids_grid.hit(:boids_grid.set_cost(grid, [b], :blocked), c, to)
          assert_vec(normal, unit(Enum.at(degrees, rem(k + 1, 6))))
          # None: the line goes on, along the edge between the two.
          assert :boids_grid.hit(grid, c, to) == :none
          # At the end of that edge, the line touches the corner of the
          # hexagon beyond: the normal of one of its two edges there.
          far = :boids_vec.add(c, :boids_vec.scale(unit(corner), 2.5 / @sqrt3))
          {at, normal} = :boids_grid.hit(close_far(grid, c, corner), c, far)
          assert Enum.any?([corner - 30, corner + 30], &(:boids_vec.dist(normal, unit(&1)) < 1.0e-9))
          assert_vec(at, :boids_vec.add(c, :boids_vec.scale(unit(corner), 2 / @sqrt3)), 1.0e-5)
          assert :boids_grid.walkable(grid, at)
        end
      end
    end

    test "a line from a blocked hexagon, or from outside the hexagons, is inside" do
      grid = hexes(["...", ".#.", "..."])
      c = :boids_grid.center(grid, {1, 1})
      assert :boids_grid.hit(grid, c, {0.0, 0.0}) == :inside
      assert :boids_grid.hit(grid, {-1.0, 1.0}, {0.5, 0.6}) == :inside
    end

    test "a line out of the grid touches its side" do
      for shape <- @layouts do
        grid = open(3, 3, shape)
        {_, {x1, _}} = :boids_grid.bounds(grid)
        from = :boids_grid.center(grid, {2, 1})
        {at, normal} = :boids_grid.hit(grid, from, :boids_vec.add(from, {x1, 0.0}))
        assert :boids_grid.cell(grid, at) == {2, 1}
        assert :boids_vec.dot(normal, {1.0, 0.0}) > 0.49
      end
    end

    test "a line goes across the open hexagons to the first blocked hexagon" do
      # The line from the center of {1, 1} to the east goes along a row:
      # it goes through two open hexagons to the wall.
      grid = hexes([".....", "...#.", "....."])
      from = :boids_grid.center(grid, {1, 1})
      {at, normal} = :boids_grid.hit(grid, from, :boids_vec.add(from, {3.0, 0.0}))
      assert_vec(normal, {1.0, 0.0})
      assert_vec(at, :boids_vec.add(:boids_grid.center(grid, {2, 1}), {0.5 - @gap, 0.0}), 1.0e-6)
    end

    test "with a box of the period of the grid, a line continues at the opposite side" do
      for shape <- @layouts do
        grid = open(4, 4, shape)
        {_, {x1, y1}} = box = period(grid)
        # Out at the right side: the cells of the left side. In another
        # box, the side is a wall.
        from = right_cell(grid)
        to = :boids_vec.add(:boids_grid.center(grid, from), {1.2, 0.0})
        assert :boids_grid.hit(grid, :boids_grid.center(grid, from), to, box) == :none
        assert {_, _} = :boids_grid.hit(grid, :boids_grid.center(grid, from), to)
        assert {_, _} = :boids_grid.hit(grid, :boids_grid.center(grid, from), to, :boids_grid.bounds(grid))
        # A wall at the left side: the line touches it across the side.
        walled = :boids_grid.set_cost(grid, for(j <- 0..3, do: {0, j}), :blocked)
        {at, normal} = :boids_grid.hit(walled, :boids_grid.center(grid, from), to, box)
        assert :boids_vec.dot(normal, {1.0, 0.0}) > 0.49
        assert :boids_grid.nearest(walled, at, box) == at
        assert x1 > 0 and y1 > 0
      end
    end

    test "a grid with an odd number of rows (pointy) or of columns (flat) does not repeat" do
      for {shape, size} <- [{{:hex, :pointy, :odd}, {4, 3}}, {{:hex, :flat, :even}, {3, 4}}] do
        grid = :boids_grid.new(size: size, shape: shape)
        from = :boids_grid.center(grid, right_cell(grid))
        to = :boids_vec.add(from, {1.2, 0.0})
        # In a box of the size of the rows, or of the rectangle of the
        # hexagons: the side is a wall.
        for box <- [period(grid), :boids_grid.bounds(grid)] do
          {at, normal} = :boids_grid.hit(grid, from, to, box)
          assert :boids_vec.dot(normal, {1.0, 0.0}) > 0.49
          assert :boids_grid.walkable(grid, at)
        end
      end
    end

    test "when the floats put the contact in a blocked hexagon, the point is the start of the line" do
      # Far from the origin, a very short distance is less than the
      # precision of the floats.
      grid = open(5, 5, {:hex, :pointy, :odd}, origin: {1.0e10, 1.0e10})
      c = :boids_grid.center(grid, {2, 2})
      n = Enum.at(around(grid, {2, 2}), 1)
      walled = :boids_grid.set_cost(grid, [n], :blocked)
      d = :boids_vec.sub(:boids_grid.center(grid, n), c)
      from = :boids_vec.add(c, :boids_vec.scale(d, 0.1))
      {at, normal} = :boids_grid.hit(walled, from, :boids_vec.add(c, :boids_vec.scale(d, 0.9)))
      assert at == from
      assert_vec(normal, unit(60))
    end
  end

  # The cell {2, 2} is open, and the hexagon beyond the corner of two of
  # its neighbors is blocked.
  defp close_far(grid, c, corner) do
    beyond = :boids_grid.cell(grid, :boids_vec.add(c, :boids_vec.scale(unit(corner), 2.0 / @sqrt3 + 0.4)))
    :boids_grid.set_cost(grid, [beyond], :blocked)
  end

  # The box in which a grid of hexagons repeats.
  defp period(grid) do
    {cols, rows} = :boids_grid.size(grid)
    w = :boids_grid.cell_size(grid)

    case :boids_grid.shape(grid) do
      {:hex, :pointy, _} -> {{0.0, 0.0}, {cols * w, rows * w * @sqrt3 / 2}}
      {:hex, :flat, _} -> {{0.0, 0.0}, {cols * w * @sqrt3 / 2, rows * w}}
    end
  end

  # A cell of the grid at its right side, with no cell of the grid to its
  # east.
  defp right_cell(grid) do
    {cols, rows} = :boids_grid.size(grid)
    cells = for i <- 0..(cols - 1), j <- 0..(rows - 1), do: {i, j}
    Enum.max_by(cells, fn cell -> elem(:boids_grid.center(grid, cell), 0) end)
  end

  describe "nearest/2,3" do
    test "a walkable position is the nearest place" do
      grid = hexes(["...", ".#.", "..."])
      assert :boids_grid.nearest(grid, {0.6, 0.6}) == {0.6, 0.6}
    end

    test "in a blocked hexagon, the nearest point of the nearest open hexagon, just in it" do
      for shape <- @layouts do
        grid = :boids_grid.set_cost(open(5, 5, shape), [{2, 2}], :blocked)
        c = :boids_grid.center(grid, {2, 2})

        for degrees <- angles(shape) do
          pos = :boids_vec.add(c, :boids_vec.scale(unit(degrees + 10), 0.3))
          place = :boids_grid.nearest(grid, pos)
          assert :boids_grid.walkable(grid, place)
          # On the edge, a very short distance into the neighbor.
          edge = :boids_vec.dot(:boids_vec.sub(place, c), unit(degrees))
          assert edge > 0.5 and edge < 0.5 + 2.0e-6

          assert_in_delta :boids_vec.dist(place, pos),
                          0.5 - :boids_vec.dot(:boids_vec.sub(pos, c), unit(degrees)),
                          2.0e-6
        end
      end
    end

    test "the search goes on when a hexagon of a later ring is nearer" do
      # A large region of blocked hexagons, and positions in it: the
      # nearest place is the place of the test of each open hexagon.
      for shape <- @layouts do
        grid = open(11, 11, shape)
        c = :boids_grid.center(grid, {5, 5})

        blocked =
          for i <- 0..10, j <- 0..10, :boids_vec.dist(:boids_grid.center(grid, {i, j}), c) < 3.2, do: {i, j}

        walled = :boids_grid.set_cost(grid, blocked, :blocked)

        for pos <- [c, :boids_vec.add(c, {0.3, -0.2}), :boids_vec.add(c, {-1.1, 0.7})] do
          place = :boids_grid.nearest(walled, pos)
          assert :boids_grid.walkable(walled, place)
          assert_in_delta :boids_vec.dist(place, pos), best(walled, pos), 2.0e-6
        end
      end
    end

    test "out of the grid, the nearest place of the grid" do
      for shape <- @layouts do
        grid = :boids_grid.set_cost(open(5, 4, shape), [{0, 0}, {1, 0}], :blocked)

        for pos <- [{-3.0, -2.0}, {-0.5, 1.5}, {2.0, -7.0}, {20.0, 3.0}, {2.0, 0.02}, {0.01, 0.01}] do
          place = :boids_grid.nearest(grid, pos)
          assert :boids_grid.walkable(grid, place)
          assert_in_delta :boids_vec.dist(place, pos), best(grid, pos), 2.0e-6
        end
      end
    end

    test "a grid with no open hexagon has no walkable place" do
      grid = hexes(["##", "##"])
      assert :boids_grid.nearest(grid, {0.5, 0.5}) == :none
      open = :boids_grid.set_cost(grid, [{1, 1}], 1)
      assert :boids_grid.cell(open, :boids_grid.nearest(open, {0.5, 0.5})) == {1, 1}
    end

    test "with a box of the period, an open hexagon across a side" do
      for shape <- @layouts do
        grid = open(4, 4, shape)
        from = right_cell(grid)
        # Only one cell is open: the cell across the right side, at the
        # left side.
        left = :boids_grid.cell(grid, :boids_vec.add(:boids_grid.center(grid, from), {1.0, 0.0}))
        across = {rem(elem(left, 0) + 4, 4), rem(elem(left, 1) + 4, 4)}
        closed = :boids_grid.set_cost(grid, for(i <- 0..3, j <- 0..3, {i, j} != across, do: {i, j}), :blocked)
        box = period(grid)
        place = :boids_grid.nearest(closed, :boids_grid.center(grid, from), box)
        assert :boids_grid.nearest(closed, place, box) == place
        assert_in_delta :boids_vec.dist(place, :boids_grid.center(grid, from)), 0.5, 1.0e-5
        # With no box, the open hexagon of the grid is far.
        assert :boids_vec.dist(
                 :boids_grid.nearest(closed, :boids_grid.center(grid, from)),
                 :boids_grid.center(grid, from)
               ) > 2

        # A box much larger than the grid: no open hexagon near.
        assert :boids_grid.nearest(closed, {300.5, 200.5}, {{0.0, 0.0}, {400.0, 300.0}}) == :none
      end
    end
  end

  # The distance from a position to the nearest point of an open hexagon
  # of the grid, from the 6 edges of each hexagon.
  defp best(grid, pos) do
    {cols, rows} = :boids_grid.size(grid)

    for(
      i <- 0..(cols - 1),
      j <- 0..(rows - 1),
      not :boids_grid.blocked(grid, {i, j}),
      do: :boids_vec.dist(pos, polygon_nearest(grid, {i, j}, pos))
    )
    |> Enum.min()
  end

  describe "walls/3,4" do
    test "gives the nearest point of each blocked hexagon near a position" do
      for shape <- @layouts do
        grid = :boids_grid.set_cost(open(5, 5, shape), [{2, 2}], :blocked)
        c = :boids_grid.center(grid, {2, 2})

        for degrees <- angles(shape) do
          pos = :boids_vec.add(c, :boids_vec.scale(unit(degrees + 5), 0.8))
          [point] = :boids_grid.walls(grid, pos, 0.5)
          assert_vec(point, polygon_nearest(grid, {2, 2}, pos), 1.0e-9)
          assert :boids_grid.walls(grid, pos, 0.2) == []
        end
      end
    end

    test "a row of hexagons gives one point: a thick wall gives the points of a thin wall" do
      for shape <- [{:hex, :pointy, :odd}, {:hex, :pointy, :even}] do
        thin = hexes(["........", "........", "........", "########", "........", "........"], shape)
        thick = hexes(["........", "........", "........", "########", "########", "########"], shape)

        for pos <- [{2.6, 2.3}, {3.1, 1.9}, {4.0, 1.2}, {2.7, 2.5}], distance <- [0.5, 1.0, 2.9] do
          assert :boids_grid.walls(thick, pos, distance) == :boids_grid.walls(thin, pos, distance)
        end

        # The row gives the point of the row nearest to the position.
        pos = {3.6, 1.8}
        row = for i <- 0..7, do: {i, 3}

        nearest =
          Enum.min_by(for(cell <- row, do: polygon_nearest(thin, cell, pos)), &:boids_vec.dist(&1, pos))

        assert [point] = :boids_grid.walls(thin, pos, 1.2)
        assert_vec(point, nearest, 1.0e-9)
      end
    end

    test "a wall behind another wall gives no point" do
      thin = hexes(["......", "......", "######", "......", "......"])
      two = hexes(["......", "......", "######", "......", "######"])
      pos = {2.6, 1.0}
      assert :boids_grid.walls(two, pos, 3.5) == :boids_grid.walls(thin, pos, 3.5)
    end

    test "out of the grid is a wall, but not across a side of the box of the period" do
      grid = open(4, 4, {:hex, :pointy, :odd})
      pos = :boids_vec.add(:boids_grid.center(grid, {0, 2}), {-0.2, 0.0})
      assert [{x, _}] = :boids_grid.walls(grid, pos, 0.5)
      assert_in_delta x, 0.0, 1.0e-9
      assert :boids_grid.walls(grid, pos, 0.5, period(grid)) == []
    end

    test "a position in a blocked hexagon gets no wall" do
      grid = hexes(["...", ".#.", "..."])
      assert :boids_grid.walls(grid, :boids_grid.center(grid, {1, 1}), 5.0) == []
    end
  end

  describe "a boid on a grid of hexagons" do
    defp boid(opts),
      do: :boids_boid.new(Map.merge(%{pos: {0, 0}, rules: [], walkable: {:named, :land}}, Map.new(opts)))

    defp step(boid, grid, dt \\ 1.0, more \\ %{}),
      do: :boids_boid.step(boid, [], Map.merge(%{grids: %{land: grid}}, more), dt)

    test "a boid that goes into an edge at 45 degrees slides along it at 0.71 of its speed" do
      for shape <- @layouts do
        grid = open(5, 5, shape)
        c = :boids_grid.center(grid, {2, 2})

        for {n, degrees} <- Enum.zip(around(grid, {2, 2}), angles(shape)), turn <- [45, -45] do
          walled = :boids_grid.set_cost(grid, [n], :blocked)
          along = unit(degrees + if(turn > 0, do: 90, else: -90))

          pos =
            :boids_vec.add(
              c,
              :boids_vec.add(:boids_vec.scale(unit(degrees), 0.45), :boids_vec.scale(along, -0.1))
            )

          vel = :boids_vec.scale(unit(degrees + turn), 0.1 * :math.sqrt(2))
          moved = step(boid(pos: pos, vel: vel), walled)
          assert_vec(moved.vel, :boids_vec.scale(along, 0.1))
          assert_in_delta :boids_vec.norm(moved.vel) / :boids_vec.norm(vel), 0.71, 0.005
          assert_vec(moved.pos, :boids_vec.add(c, :boids_vec.scale(unit(degrees), 0.5 - @gap)), 1.0e-6)
          assert :boids_grid.walkable(walled, moved.pos)
          # It continues along the edge.
          again = step(moved, walled, 0.5)
          assert_vec(again.pos, :boids_vec.add(moved.pos, :boids_vec.scale(along, 0.05)), 1.0e-6)
        end
      end
    end

    test "a boid that goes into a corner of two blocked hexagons stops" do
      for shape <- @layouts do
        grid = open(5, 5, shape)
        c = :boids_grid.center(grid, {2, 2})
        ns = around(grid, {2, 2})

        for k <- 0..5 do
          walled = :boids_grid.set_cost(grid, [Enum.at(ns, k), Enum.at(ns, rem(k + 1, 6))], :blocked)
          corner = unit(Enum.at(angles(shape), k) + 30)
          moved = step(boid(pos: c, vel: :boids_vec.scale(corner, 2.0), max_speed: 3.0), walled)
          assert_vec(moved.vel, {0.0, 0.0}, 1.0e-9)
          assert_vec(moved.pos, :boids_vec.add(c, :boids_vec.scale(corner, 1 / @sqrt3)), 1.0e-5)
          assert :boids_grid.walkable(walled, moved.pos)
        end
      end
    end

    test "a boid in a blocked hexagon goes to the nearest walkable place" do
      grid = :boids_grid.set_cost(open(5, 5, {:hex, :flat, :even}), [{2, 2}], :blocked)
      c = :boids_grid.center(grid, {2, 2})
      moved = step(boid(pos: :boids_vec.add(c, {0.0, 0.3}), vel: {0.0, 0.0}), grid)
      assert_vec(moved.pos, :boids_vec.add(c, {0.0, 0.5}), 1.0e-5)
      assert :boids_grid.walkable(grid, moved.pos)
    end

    test "the rule walls pushes a boid away from the edge near it" do
      grid = :boids_grid.set_cost(open(5, 5, {:hex, :pointy, :odd}), [{3, 2}], :blocked)
      c = :boids_grid.center(grid, {2, 2})

      walls = fn pos ->
        b = boid(pos: pos, rules: [{:walls, 1.0}], max_speed: 4.0, perception: 2.0, max_force: 1.0e9)
        {[{_, force}], _} = :boids_boid.forces(b, [], %{grids: %{land: grid}})
        force
      end

      # The edge to the east is at 0.5 from the center: the margin is 1.0.
      assert_vec(walls.(c), {-2.0, 0.0})
      assert_vec(walls.(:boids_vec.add(c, {0.4, 0.1})), {-3.6, 0.0})
      assert walls.(:boids_vec.add(c, {-1.0, 0.0})) == {0.0, 0.0}
    end
  end

  describe "a world with a grid of hexagons" do
    defp world(opts) do
      {:ok, world} = :boids.start_world(opts)
      on_exit(fn -> :boids.stop_world(world) end)
      world
    end

    defp walkable?(world, grid) do
      Enum.all?(:boids.snapshot(world), fn %{pos: pos} -> :boids_grid.walkable(grid, pos) end)
    end

    test "populate/3 puts boids only in walkable places, and its boids stay there" do
      grid = hexes(["#####", "#...#", "#.#.#", "#...#", "#####"], {:hex, :flat, :odd}, cell_size: 2.0)
      world = world(bounds: :boids_grid.bounds(grid), defaults: %{walkable: {:named, :land}})
      :ok = :boids.set_grid(world, :land, grid)
      assert :boids.grid(world, :land) == {:ok, grid}
      {:ok, ids} = :boids.populate(world, 40, tick: :manual, rules: [{:wander, 1.0}, {:walls, 1.0}], seed: 1)
      assert length(ids) == 40
      assert walkable?(world, grid)

      for _ <- 1..30 do
        :ok = :boids.step(world, 0.1)
        assert walkable?(world, grid)
      end

      area = {{0, 0}, {1, 1}}
      assert :boids.populate(world, 1, area: area, tick: :manual) == {:error, {:not_walkable, area}}
    end

    test "a door that closes puts a boid in it at the nearest walkable place, at its next step" do
      grid = open(6, 6, {:hex, :pointy, :even})
      world = world(bounds: :boids_grid.bounds(grid), defaults: %{walkable: {:named, :land}, tick: :manual})
      :ok = :boids.set_grid(world, :land, grid)
      pos = :boids_vec.add(:boids_grid.center(grid, {2, 3}), {0.1, 0.05})
      {:ok, id} = :boids.add(world, pos: pos, rules: [])
      closed = :boids_grid.set_cost(grid, [{2, 3}], :blocked)
      :ok = :boids.set_grid(world, :land, closed)
      :ok = :boids.step(world, 0.1)
      {:ok, %{pos: place}} = :boids.lookup(world, id)
      assert :boids_grid.walkable(closed, place)
      assert_in_delta :boids_vec.dist(place, pos), 0.4, 1.0e-5
    end

    test "plan/3 and advance/3 obey the limit" do
      grid = :boids_grid.set_cost(open(6, 6, {:hex, :pointy, :odd}), [{3, 2}], :blocked)
      world = world(bounds: :boids_grid.bounds(grid))
      :ok = :boids.set_grid(world, :land, grid)
      c = :boids_grid.center(grid, {2, 2})
      {:ok, space, boid} = :boids.join(world, pos: c, vel: {1.0, 0.0}, rules: [], walkable: {:named, :land})
      moved = :boids.advance(space, boid, 1.0)
      assert_vec(moved.pos, :boids_vec.add(c, {0.5 - @gap, 0.0}), 1.0e-6)
      assert_vec(moved.vel, {0.0, 0.0})
      back = :boids.plan(space, %{moved | vel: {1.0, 0.0}}, [], 1.0)
      assert_vec(back.pos, moved.pos, 1.0e-9)
      assert :boids.leave(space, back) == :ok
    end

    test "a field of directions needs a grid of squares" do
      grid = open(4, 4, {:hex, :pointy, :odd})
      assert_raise ArgumentError, fn -> :boids_field.new(grid, [{1, 1}]) end
      assert_raise ArgumentError, fn -> :boids_field.new(grid, [{1, 1}], limit: 10) end
    end

    test "a save of a world with a grid of hexagons loads again" do
      grid = hexes(["......", "..##..", "......", "......"], {:hex, :flat, :even}, cell_size: 2.0)
      options = %{bounds: :boids_grid.bounds(grid), defaults: %{walkable: {:named, :land}, tick: :manual}}
      world = world(options)
      :ok = :boids.set_grid(world, :land, grid)

      {:ok, _} =
        :boids.populate(world, 20, rules: [{:wander, 1.0}, {:seek, 1.0, target: {6.0, 4.0}}], seed: 3)

      for _ <- 1..10, do: :ok = :boids.step(world, 0.1)
      save = :erlang.binary_to_term(:erlang.term_to_binary(:boids.export(world)))

      new = world(options)
      assert {:ok, %{not_started: [], facts: :ok}} = :boids.import(new, save)
      assert :boids.grid(new, :land) == {:ok, grid}
      assert :boids_grid.shape(elem(:boids.grid(new, :land), 1)) == {:hex, :flat, :even}

      assert Enum.sort(for b <- :boids.snapshot(new), do: b.pos) ==
               Enum.sort(for b <- :boids.snapshot(world), do: b.pos)

      for _ <- 1..20 do
        :ok = :boids.step(new, 0.1)
        assert walkable?(new, grid)
      end
    end
  end

  # --- The properties: no boid in a blocked hexagon --------------------

  defp weight, do: float(min: 0.0, max: 5.0)

  defp rules do
    list_of(
      one_of([
        tuple({member_of([:separation, :alignment, :cohesion, :wander, :contain, :walls]), weight()}),
        map(tuple({weight(), vec(2, 30.0)}), fn {w, t} -> {:seek, w, %{target: t}} end),
        map(tuple({weight(), vec(2, 30.0)}), fn {w, t} -> {:flee, w, %{target: t}} end),
        map(tuple({weight(), vec(2, 1.0)}), fn {w, f} -> {:flow, w, %{field: f}} end)
      ]),
      max_length: 6
    )
  end

  # A grid of hexagons of a random layout, with random blocked cells, an
  # open cell, and a position in it. With wrap, the number of the rows
  # (pointy) or of the columns (flat) is even.
  defp grid_and_place(wrap \\ false) do
    gen all(
          shape <- member_of(@layouts),
          cols <- integer(2..10),
          rows <- integer(2..10),
          side <- float(min: 0.3, max: 2.0),
          {cols, rows} = even(shape, cols, rows, wrap),
          blocked <-
            list_of(tuple({integer(0..(cols - 1)), integer(0..(rows - 1))}), max_length: div(cols * rows, 2)),
          start <- tuple({integer(0..(cols - 1)), integer(0..(rows - 1))}),
          offset <- vec(2, 0.4)
        ) do
      grid =
        :boids_grid.new(
          size: {cols, rows},
          cell_size: side,
          shape: shape,
          blocked: Enum.reject(blocked, &(&1 == start))
        )

      {grid, start, :boids_vec.add(:boids_grid.center(grid, start), :boids_vec.scale(offset, side))}
    end
  end

  defp even({:hex, :pointy, _}, cols, rows, true), do: {cols, rows + rem(rows, 2)}
  defp even({:hex, :flat, _}, cols, rows, true), do: {cols + rem(cols, 2), rows}
  defp even(_shape, cols, rows, false), do: {cols, rows}

  # A position in an open hexagon: with a box, the hexagons outside the
  # grid are those of the grid.
  defp open?(grid, pos, :none), do: :boids_grid.walkable(grid, pos)
  defp open?(grid, pos, box), do: :boids_grid.nearest(grid, pos, box) == pos

  defp walks?(grid, pos, vel, max_speed, rules, others, dt, more) do
    box = if more[:wrap], do: more.bounds, else: :none

    boid =
      boid(
        pos: pos,
        vel: :boids_vec.limit(vel, max_speed),
        max_speed: max_speed,
        max_force: 50.0,
        rules: rules
      )

    Enum.reduce_while(1..12, boid, fn _, boid ->
      neighbors = for {other, velocity} <- others, do: neighbor(boid.pos, other, velocity)
      {force, boid} = :boids_boid.force(boid, neighbors, Map.merge(%{grids: %{land: grid}, dt: dt}, more))
      moved = :boids_boid.integrate(boid, force, Map.merge(%{grids: %{land: grid}}, more), dt)

      if open?(grid, moved.pos, box),
        do: {:cont, moved},
        else: {:halt, {:in_wall, boid, moved}}
    end)
    |> is_map()
  end

  property "after each step, a boid with a grid of hexagons is in an open hexagon" do
    check all(
            {grid, _start, pos} <- grid_and_place(),
            vel <- vec(2, 30.0),
            max_speed <- float(min: 0.1, max: 30.0),
            rules <- rules(),
            others <- list_of(tuple({vec(2, 12.0), vec(2, 5.0)}), max_length: 6),
            dt <- float(min: 0.01, max: 0.5)
          ) do
      assert walks?(grid, pos, vel, max_speed, rules, others, dt, %{bounds: :boids_grid.bounds(grid)})
    end
  end

  property "the same with wrap, on a grid with an even number of rows or columns" do
    check all(
            {grid, _start, pos} <- grid_and_place(true),
            vel <- vec(2, 30.0),
            max_speed <- float(min: 0.1, max: 30.0),
            rules <- rules(),
            dt <- float(min: 0.01, max: 0.5)
          ) do
      assert walks?(grid, pos, vel, max_speed, rules, [], dt, %{wrap: true, bounds: period(grid)})
    end
  end

  property "a boid that starts at each place of the world is in an open hexagon after one step" do
    check all(
            {grid, _start, _pos} <- grid_and_place(),
            pos <- vec(2, 30.0),
            vel <- vec(2, 30.0),
            dt <- float(min: 0.01, max: 0.5)
          ) do
      moved = step(boid(pos: pos, vel: vel, max_speed: 50.0), grid, dt)
      assert :boids_grid.walkable(grid, moved.pos)
    end
  end

  property "the boids of a world stay in open hexagons, also when doors close, with and without wrap" do
    check all(
            wrap <- boolean(),
            {grid, start, _pos} <- grid_and_place(wrap),
            rules <- rules(),
            max_speed <- float(min: 0.5, max: 20.0),
            seed <- integer(1..1_000_000),
            {cols, rows} = :boids_grid.size(grid),
            doors <-
              list_of(tuple({integer(0..(cols - 1)), integer(0..(rows - 1))}), min_length: 1, max_length: 12),
            close_at <- integer(1..8),
            max_runs: 20
          ) do
      bounds = if wrap, do: period(grid), else: :boids_grid.bounds(grid)
      box = if wrap, do: bounds, else: :none
      {:ok, world} = :boids.start_world(bounds: bounds, wrap: wrap, cell_size: 2.0)
      :ok = :boids.set_grid(world, :land, grid)
      options = [tick: :manual, seed: seed, rules: rules, max_speed: max_speed, walkable: {:named, :land}]

      try do
        {:ok, _} = :boids.populate(world, 12, options)
        assert Enum.all?(:boids.snapshot(world), &open?(grid, &1.pos, box))
        # The doors: cells that become blocked. One cell stays open.
        closed = :boids_grid.set_cost(grid, Enum.reject(doors, &(&1 == start)), :blocked)

        for step <- 1..12 do
          if step == close_at, do: :ok = :boids.set_grid(world, :land, closed)
          :ok = :boids.step(world, 0.1)
          now = if step >= close_at, do: closed, else: grid
          assert Enum.all?(:boids.snapshot(world), &open?(now, &1.pos, box))
        end
      after
        :boids.stop_world(world)
      end
    end
  end
end
