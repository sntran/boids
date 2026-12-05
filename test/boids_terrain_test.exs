defmodule BoidsTerrainTest do
  # The terrains of a grid: the properties of the cells, the numbers of
  # the cells, the clearances, and the sight through the cells.
  use ExUnit.Case, async: true
  use ExUnitProperties

  @shapes [:square, {:hex, :pointy, :odd}, {:hex, :pointy, :even}, {:hex, :flat, :odd}, {:hex, :flat, :even}]
  @sqrt3 :math.sqrt(3)

  @water %{blocked: true, opacity: 0.0}
  @glass %{blocked: true, opacity: 0.5}
  @bush %{opacity: 0.3}
  @mud %{speed: 0.5}
  @ice %{traction: 0.1}

  # The grid of the module documentation, "The terrains".
  defp land do
    :boids_grid.from_rows(
      [
        "....#.....",
        "....#..mm.",
        "~~~~~~~mm.",
        "....g....."
      ],
      terrains: %{
        ?~ => %{blocked: true, opacity: 0.0, data: :water},
        ?g => %{blocked: true, opacity: 0.4, data: :glass},
        ?m => %{speed: 0.5, data: :mud}
      }
    )
  end

  defp bad_option(fun) do
    try do
      fun.()
      :no_error
    catch
      :error, {:bad_option, option} -> option
    end
  end

  describe "a terrain" do
    test "the module documentation: the terrains" do
      land = land()
      assert :boids_grid.blocked(land, {2, 2})
      assert :boids_grid.clarity(land, {1.5, 0.5}, {1.5, 3.5}) == 1.0
      assert :boids_grid.clarity(land, {3.5, 0.5}, {5.5, 0.5}) == 0.0
      assert :boids_grid.ground(land, {7.5, 1.5}) == {0.5, 1.0}
      assert :boids_grid.cost(land, {7, 1}) == 2.0
      assert %{data: :mud, speed: 0.5} = :boids_grid.terrain(land, {7, 1})
    end

    test "terrain/2 gives all the keys, and a place outside the grid is a wall" do
      land = land()
      open = %{blocked: false, opacity: 0.0, speed: 1.0, traction: 1.0, cost: 1.0, data: :undefined}
      wall = %{blocked: true, opacity: 1.0, speed: 1.0, traction: 1.0, cost: :infinity, data: :undefined}
      assert :boids_grid.terrain(land, {0, 0}) == open
      assert :boids_grid.terrain(land, {4, 0}) == wall
      assert :boids_grid.terrain(land, {10, 0}) == wall
      assert :boids_grid.terrain(land, {0, -1}) == wall
      assert :boids_grid.terrain(land, {0, 2}) == %{wall | opacity: 0.0, data: :water}
      assert :boids_grid.terrain(land, {4, 3}) == %{wall | opacity: 0.4, data: :glass}
      assert :boids_grid.terrain(land, {7, 1}) == %{open | speed: 0.5, cost: 2.0, data: :mud}
    end

    test "terrains/1 gives each terrain of the grid with the number of its cells" do
      terrains = :boids_grid.terrains(land())
      assert Enum.sum(for {_, count} <- terrains, do: count) == 40

      assert Enum.sort(for {%{data: data}, count} <- terrains, do: {data, count}) ==
               [glass: 1, mud: 4, undefined: 2, undefined: 26, water: 7]

      # A terrain with no cell is not in the list.
      assert :boids_grid.terrains(:boids_grid.new(size: {2, 2}, terrains: [{@mud, []}])) ==
               [{:boids_grid.terrain(:boids_grid.new(size: {1, 1}), {0, 0}), 4}]
    end

    test "the cost is 1 / speed, or the cost of the terrain" do
      grid =
        :boids_grid.new(
          size: {3, 1},
          terrains: [{%{speed: 0.25}, [{0, 0}]}, {%{speed: 2, cost: 3}, [{1, 0}]}]
        )

      assert :boids_grid.cost(grid, {0, 0}) == 4.0
      assert :boids_grid.cost(grid, {1, 0}) == 3.0
      assert :boids_grid.ground(grid, {1.5, 0.5}) == {2.0, 1.0}
      assert :boids_grid.cost(grid, {2, 0}) == 1.0
    end

    test "a blocked terrain has no cost, speed or traction, and hides when it has no opacity" do
      plain = :boids_grid.new(size: {2, 1}, blocked: [{0, 0}])

      assert :boids_grid.new(
               size: {2, 1},
               terrains: [{%{blocked: true, speed: 0.5, cost: 3, traction: 0}, [{0, 0}]}]
             ) == plain

      assert :boids_grid.new(size: {2, 1}, terrains: [{[blocked: true, opacity: 1], [{0, 0}]}]) == plain
      assert :boids_grid.ground(plain, {0.5, 0.5}) == {1.0, 1.0}
    end

    test "numbers that are equal make the same terrain" do
      floats =
        :boids_grid.new(
          size: {2, 1},
          terrains: [{%{opacity: 0.0, speed: 1.0, traction: 2.0, cost: 3.0}, [{0, 0}]}]
        )

      assert :boids_grid.new(
               size: {2, 1},
               terrains: [{%{opacity: -0.0, speed: 1, traction: 2, cost: 3}, [{0, 0}]}]
             ) == floats

      assert :boids_grid.new(size: {2, 1}, terrains: [{[traction: 2, cost: 3], [{0, 0}]}]) == floats
      # The data are exact: 1 and 1.0 are two terrains.
      one = :boids_grid.new(size: {2, 1}, terrains: [{%{data: 1}, [{0, 0}]}, {%{data: 1.0}, [{1, 0}]}])
      assert length(:boids_grid.terrains(one)) == 2
    end

    test "set_terrain/3 and new/1 refuse a bad terrain" do
      grid = :boids_grid.new(size: {2, 2})

      for bad <- [
            :water,
            [1],
            %{depth: 2},
            %{blocked: 1},
            %{speed: 0},
            %{speed: :fast},
            %{cost: 0},
            %{cost: :infinity},
            %{traction: -1},
            %{traction: :none},
            %{opacity: 1.5},
            %{opacity: -0.1},
            %{opacity: :dark}
          ] do
        assert_raise ArgumentError, fn -> :boids_grid.set_terrain(grid, [{0, 0}], bad) end
        entry = {bad, [{0, 0}]}
        assert bad_option(fn -> :boids_grid.new(size: {2, 2}, terrains: [entry]) end) == {:terrains, entry}
        legend = %{?x => bad}
        assert bad_option(fn -> :boids_grid.from_rows(["x"], terrains: legend) end) == {:terrains, legend}
      end

      assert_raise ArgumentError, fn -> :boids_grid.set_terrain(grid, [{2, 0}], @mud) end
      assert_raise ArgumentError, fn -> :boids_grid.set_terrain(grid, {0, 0}, @mud) end
      assert_raise ArgumentError, fn -> :boids_grid.set_terrain(grid, [{0.5, 0}], @mud) end
    end
  end

  describe "new/1 and from_rows/2 with terrains" do
    test "new/1 takes the cells of a terrain as a list or as a function" do
      water? = fn {x, y} -> floor(y) == 2 and x < 7 end

      grid =
        :boids_grid.new(
          size: {10, 4},
          blocked: [{4, 0}, {4, 1}],
          terrains: [
            {%{blocked: true, opacity: 0.0, data: :water}, water?},
            {%{blocked: true, opacity: 0.4, data: :glass}, [{4, 3}]},
            {%{speed: 0.5, data: :mud}, [{7, 1}, {8, 1}, {7, 2}, {8, 2}]}
          ]
        )

      assert grid == land()
    end

    test "new/1: the last of blocked, costs and terrains gives the terrain of a cell" do
      cell = [{0, 0}]
      grid = fn opts -> :boids_grid.new([size: {2, 1}] ++ opts) end
      assert :boids_grid.cost(grid.(blocked: cell, costs: [{{0, 0}, 2}]), {0, 0}) == 2.0
      assert :boids_grid.cost(grid.(costs: [{{0, 0}, 2}, {{0, 0}, 5}]), {0, 0}) == 5.0
      assert :boids_grid.blocked(grid.(costs: [{{0, 0}, 2}], terrains: [{@water, cell}]), {0, 0})
      both = grid.(blocked: cell, terrains: [{@water, cell}, {@mud, cell}])
      assert :boids_grid.ground(both, {0.5, 0.5}) == {0.5, 1.0}
      assert grid.(terrains: [{@mud, cell}, {%{}, cell}]) == grid.([])
    end

    test "new/1 refuses a bad option terrains" do
      bad = fn terrains -> bad_option(fn -> :boids_grid.new(size: {2, 2}, terrains: terrains) end) end
      assert bad.(:water) == {:terrains, :water}
      assert bad.([:water]) == {:terrains, :water}
      assert bad.([{@water, [{2, 0}]}]) == {:terrains, {2, 0}}
      assert bad.([{@water, :all}]) == {:terrains, :all}
    end

    test "from_rows/2 takes the terrain of a character from a map or a list, before its own characters" do
      rows = ["#.~", "3m "]
      legend = %{?~ => @water, ?m => @mud}
      grid = :boids_grid.from_rows(rows, terrains: legend)
      assert grid == :boids_grid.from_rows(rows, terrains: Map.to_list(legend))

      assert grid ==
               :boids_grid.new(
                 size: {3, 2},
                 blocked: [{0, 0}],
                 costs: [{{0, 1}, 3}],
                 terrains: [{@water, [{2, 0}]}, {@mud, [{1, 1}]}]
               )

      # The option gives the terrain of "#", of "." and of a digit.
      own = :boids_grid.from_rows(["#.3"], terrains: %{?# => @mud, ?. => @water, ?3 => %{blocked: true}})

      assert own ==
               :boids_grid.new(
                 size: {3, 1},
                 blocked: [{2, 0}],
                 terrains: [{@mud, [{0, 0}]}, {@water, [{1, 0}]}]
               )
    end

    test "from_rows/2 refuses a bad option terrains, and a character with no terrain" do
      bad = fn terrains -> bad_option(fn -> :boids_grid.from_rows(["."], terrains: terrains) end) end
      assert bad.(:water) == {:terrains, :water}
      assert bad.(%{"~" => @water}) == {:terrains, %{"~" => @water}}
      assert bad.([:water]) == {:terrains, [:water]}
      assert bad_option(fn -> :boids_grid.from_rows(["~"], []) end) == {:rows, ~c"~"}
      assert bad_option(fn -> :boids_grid.from_rows(["~"], terrains: %{?m => @mud}) end) == {:rows, ~c"~"}
    end
  end

  # A grid with Count terrains: the cell number N has the cost
  # rem(N, Count) + 1.
  defp many(cols, rows, count, more \\ []) do
    costs = for j <- 0..(rows - 1), i <- 0..(cols - 1), do: {{i, j}, rem(j * cols + i, count) + 1}
    :boids_grid.new([size: {cols, rows}, costs: costs] ++ more)
  end

  # The binary of the numbers of the cells, in the record of a grid.
  defp numbers(grid), do: grid |> elem(5) |> elem(2)
  # The binary of the clearances.
  defp near(grid), do: grid |> elem(5) |> elem(3)

  describe "the numbers of the cells" do
    test "the bits of a cell are those that the number of the terrains needs" do
      # {terrains, bits}: 1 terrain needs no number.
      for {count, bits} <- [
            {1, 0},
            {2, 1},
            {3, 2},
            {4, 2},
            {5, 4},
            {16, 4},
            {17, 8},
            {256, 8},
            {257, 16},
            {700, 16}
          ] do
        grid = many(35, 20, count)
        assert length(:boids_grid.terrains(grid)) == count
        assert byte_size(numbers(grid)) == ceil(700 * bits / 8)

        for n <- 0..699 do
          assert :boids_grid.cost(grid, {rem(n, 35), div(n, 35)}) == rem(n, count) + 1.0
        end

        costs = for <<cost::float-64 <- :boids_grid.costs(grid)>>, do: cost
        assert costs == for(n <- 0..699, do: rem(n, count) + 1.0)
        # A change of a cell gives the same grid as new/1.
        cost = if count == 1, do: 2, else: 1
        changed = :boids_grid.set_cost(grid, [{3, 7}, {34, 19}], cost)
        assert :boids_grid.cost(changed, {3, 7}) == cost * 1.0
        assert :boids_grid.cost(changed, {4, 7}) == rem(7 * 35 + 4, count) + 1.0

        assert :boids_grid.set_cost(changed, [{3, 7}], rem(7 * 35 + 3, count) + 1) ==
                 :boids_grid.set_cost(grid, [{34, 19}], cost)
      end
    end

    test "a grid with more than 65,536 terrains has 32 bits for each cell" do
      grid = many(257, 256, 65_537)
      assert length(:boids_grid.terrains(grid)) == 65_537
      assert byte_size(numbers(grid)) == 257 * 256 * 4
      assert :boids_grid.cost(grid, {0, 0}) == 1.0
      assert :boids_grid.cost(grid, {256, 255}) == rem(257 * 256 - 1, 65_537) + 1.0
      assert :boids_grid.cost(grid, {1, 255}) == rem(255 * 257 + 1, 65_537) + 1.0
    end

    test "a grid with walls and open cells is 9 bits for each cell" do
      grid = :boids_grid.new(size: {1024, 1024}, blocked: for(i <- 0..1023, do: {i, 500}))
      assert byte_size(numbers(grid)) == div(1024 * 1024, 8)
      assert byte_size(near(grid)) == 1024 * 1024
      assert :erts_debug.flat_size(grid) < 200
    end

    test "a change that changes no cell gives the same grid" do
      land = land()
      assert :boids_grid.set_terrain(land, [], @mud) === land
      assert :boids_grid.set_terrain(land, [{7, 1}, {8, 2}], %{speed: 0.5, data: :mud}) === land
      assert :boids_grid.set_cost(land, [{4, 0}], :blocked) === land
      assert :boids_grid.set_cost(land, [{0, 0}, {9, 3}], 1) === land
    end

    test "a terrain that comes, and a terrain that goes, give the cells new numbers" do
      walls = :boids_grid.from_rows(["..#..", ".....", "....."], [])
      assert byte_size(numbers(walls)) == 2
      # A third terrain: 2 bits for each cell.
      water = :boids_grid.set_terrain(walls, [{2, 1}], @water)
      assert water == :boids_grid.from_rows(["..#..", "..~..", "....."], terrains: %{?~ => @water})
      assert byte_size(numbers(water)) == 4
      # The last cell of the water goes: 1 bit again.
      assert :boids_grid.set_cost(water, [{2, 1}], 1) == walls
      # The last wall goes, and the mud comes: the number of the terrains stays.
      mud = :boids_grid.set_terrain(walls, [{2, 0}], @mud)
      assert mud == :boids_grid.new(size: {5, 3}, terrains: [{@mud, [{2, 0}]}])
      # All the cells get one terrain: no number.
      all = for i <- 0..4, j <- 0..2, do: {i, j}

      assert :boids_grid.set_terrain(water, all, @mud) ==
               :boids_grid.new(size: {5, 3}, terrains: [{@mud, all}])

      assert numbers(:boids_grid.set_terrain(water, all, @mud)) == <<>>
    end

    test "a door closes and opens: the grid is the grid before" do
      for shape <- @shapes do
        grid =
          :boids_grid.new(
            size: {60, 50},
            shape: shape,
            blocked: for(j <- 0..49, j not in 20..23, do: {30, j})
          )

        door = for j <- 20..23, do: {30, j}
        closed = :boids_grid.set_cost(grid, door, :blocked)
        assert closed == :boids_grid.new(size: {60, 50}, shape: shape, blocked: for(j <- 0..49, do: {30, j}))
        assert :boids_grid.set_cost(closed, door, 1) == grid
        # A door at a corner of the grid, and at its last cell.
        corner = :boids_grid.set_cost(grid, [{0, 0}, {59, 49}], :blocked)

        assert corner ==
                 :boids_grid.set_cost(:boids_grid.set_cost(grid, [{59, 49}], :blocked), [{0, 0}], :blocked)

        assert :boids_grid.set_cost(corner, [{59, 49}, {0, 0}], 1) == grid
      end
    end

    test "a change of the cost only does not change the clearances" do
      grid = land()
      costly = :boids_grid.set_terrain(grid, [{0, 0}, {9, 3}], %{cost: 5})
      assert near(costly) == near(grid)
      assert :boids_grid.cost(costly, {9, 3}) == 5.0
    end
  end

  # --- Random grids ----------------------------------------------------

  @terrains [
    {70, %{}},
    {9, %{blocked: true}},
    {5, @water},
    {4, @glass},
    {6, @bush},
    {3, @mud},
    {3, %{opacity: 0.8, cost: 2}}
  ]

  defp terrain_gen, do: frequency(for({weight, terrain} <- @terrains, do: {weight, constant(terrain)}))

  # {Shape, Cols, Rows, a map from each cell to its terrain}.
  defp grid_gen(most \\ 22) do
    gen all(
          shape <- member_of(@shapes),
          cols <- integer(1..most),
          rows <- integer(1..most),
          # Some grids are open, with few cells of another terrain.
          open <- member_of([0, 0, 6, 30]),
          terrains <-
            list_of(frequency([{open * 10 + 1, constant(%{})}, {10, terrain_gen()}]), length: cols * rows)
        ) do
      cells = for j <- 0..(rows - 1), i <- 0..(cols - 1), do: {i, j}
      {shape, cols, rows, Map.new(Enum.zip(cells, terrains))}
    end
  end

  defp build({shape, cols, rows, cells}, more \\ []) do
    groups = Enum.group_by(cells, fn {_cell, terrain} -> terrain end, fn {cell, _terrain} -> cell end)
    :boids_grid.new([size: {cols, rows}, shape: shape, terrains: Map.to_list(groups)] ++ more)
  end

  # The cells around a cell: 8 for a square, and for a hexagon the 6
  # cells whose centers are at one width.
  defp around(grid, {i, j} = cell) do
    near = for di <- -1..1, dj <- -1..1, {di, dj} != {0, 0}, do: {i + di, j + dj}

    case :boids_grid.shape(grid) do
      :square ->
        near

      _hex ->
        center = :boids_grid.center(grid, cell)
        width = :boids_grid.cell_size(grid)
        Enum.filter(near, &(:boids_vec.dist(:boids_grid.center(grid, &1), center) < 1.01 * width))
    end
  end

  # The number of steps from each cell to the nearest seed, to the limit
  # 15: a search from the seeds, ring after ring. The cells outside the
  # grid are seeds.
  defp steps_to_seed(grid, seed?) do
    {cols, rows} = :boids_grid.size(grid)
    inside = for j <- 0..(rows - 1), i <- 0..(cols - 1), do: {i, j}
    outside = for j <- -1..rows, i <- -1..cols, i in [-1, cols] or j in [-1, rows], do: {i, j}
    seeds = outside ++ Enum.filter(inside, seed?)
    spread(grid, seeds, Map.new(seeds, &{&1, 0}), MapSet.new(inside), 1)
  end

  defp spread(_grid, _edge, found, _inside, 15), do: found

  defp spread(grid, edge, found, inside, steps) do
    next =
      for cell <- edge, to <- around(grid, cell), to in inside, not is_map_key(found, to), uniq: true, do: to

    spread(grid, next, Map.merge(found, Map.new(next, &{&1, steps})), inside, steps + 1)
  end

  describe "the clearances" do
    property "each cell has the number of steps to the nearest blocked cell, and to the nearest cell with an opacity" do
      check all(spec = {_shape, cols, rows, cells} <- grid_gen(), max_runs: 60) do
        grid = build(spec)
        walk = steps_to_seed(grid, &(cells[&1][:blocked] == true))
        sight = steps_to_seed(grid, &(:boids_grid.terrain(grid, &1).opacity > 0))

        expected =
          for j <- 0..(rows - 1), i <- 0..(cols - 1), into: <<>> do
            <<Map.get(walk, {i, j}, 15)::4, Map.get(sight, {i, j}, 15)::4>>
          end

        assert near(grid) == expected
      end
    end

    property "after changes, a grid is equal to a new grid with the same cells" do
      check all(
              spec = {shape, cols, rows, cells} <- grid_gen(40),
              changes <-
                list_of(
                  tuple(
                    {terrain_gen(), integer(0..(cols - 1)), integer(0..(rows - 1)), integer(1..6),
                     integer(1..6)}
                  ),
                  max_length: 5
                ),
              max_runs: 60
            ) do
        {grid, cells} =
          Enum.reduce(changes, {build(spec), cells}, fn {terrain, i0, j0, wide, high}, {grid, cells} ->
            door =
              for i <- i0..min(i0 + wide - 1, cols - 1), j <- j0..min(j0 + high - 1, rows - 1), do: {i, j}

            {:boids_grid.set_terrain(grid, door, terrain), Map.merge(cells, Map.new(door, &{&1, terrain}))}
          end)

        assert grid == build({shape, cols, rows, cells})
      end
    end

    # The binary of the clearances from the search of steps_to_seed/2.
    defp expected_near(grid) do
      {cols, rows} = :boids_grid.size(grid)
      walk = steps_to_seed(grid, &:boids_grid.blocked(grid, &1))
      sight = steps_to_seed(grid, &(:boids_grid.terrain(grid, &1).opacity > 0))

      for j <- 0..(rows - 1), i <- 0..(cols - 1), into: <<>> do
        <<Map.get(walk, {i, j}, 15)::4, Map.get(sight, {i, j}, 15)::4>>
      end
    end

    test "in a large grid, the cells that are far from each other have their own rectangles" do
      # Walls that are 30 lines or more from each other, along the rows
      # and along the columns, and walls that are nearer (29 lines).
      walls = [{0, 0}, {5, 5}, {60, 6}, {40, 40}, {69, 40}, {70, 70}, {99, 79}, {5, 35}, {34, 35}]
      glass = [{8, 50}, {38, 50}, {38, 79}]
      bush = for i <- 80..85, j <- 20..22, do: {i, j}

      for shape <- @shapes do
        open = :boids_grid.new(size: {100, 80}, shape: shape)
        assert near(open) == expected_near(open)
        terrains = [{%{blocked: true}, walls}, {@glass, glass}, {@bush, bush}]
        grid = :boids_grid.new(size: {100, 80}, shape: shape, terrains: terrains)
        assert near(grid) == expected_near(grid)
        # One change of cells in many places: some walls go, and new
        # cells come.
        gone = [{5, 5}, {40, 40}, {99, 79}, {8, 50}, {82, 21}]
        mud = [{20, 60}, {50, 20}]

        changed =
          grid |> :boids_grid.set_terrain(gone, %{}) |> :boids_grid.set_terrain([{95, 5}, {3, 76}], @water)

        changed = :boids_grid.set_terrain(changed, mud, @mud)
        assert near(changed) == expected_near(changed)

        new =
          :boids_grid.new(
            size: {100, 80},
            shape: shape,
            terrains: [
              {%{blocked: true}, walls -- gone},
              {@glass, glass -- gone},
              {@bush, bush -- gone},
              {@water, [{95, 5}, {3, 76}]},
              {@mud, mud}
            ]
          )

        assert changed == new
        # All the cells in one change, and back.
        cells = for j <- 0..79, i <- 0..99, do: {i, j}
        assert :boids_grid.set_terrain(changed, cells, %{}) == open

        assert near(:boids_grid.set_terrain(open, cells, @water)) ==
                 near(:boids_grid.set_terrain(changed, cells, @water))
      end
    end

    test "the clearances of a grid with one row, with one column, and with fewer than 30 rows" do
      for shape <- @shapes, size <- [{1, 1}, {1, 40}, {40, 1}, {2, 33}, {33, 2}, {29, 31}, {31, 29}] do
        open = :boids_grid.new(size: size, shape: shape)
        assert near(open) == expected_near(open)
      end
    end

    test "clearance/3 is the distance of the clearance of the cell, less one cell" do
      open = :boids_grid.new(size: {40, 40}, cell_size: 2)
      # 15 steps or more to the outside: 14 cells, less the gap.
      assert_in_delta :boids_grid.clearance(open, {40.0, 40.0}, :walk), 28.0, 1.0e-5
      assert :boids_grid.clearance(open, {40.0, 40.0}, :walk) < 28.0

      assert :boids_grid.clearance(open, {40.0, 40.0}, :sight) ==
               :boids_grid.clearance(open, {40.0, 40.0}, :walk)

      # 3 steps to the outside.
      assert_in_delta :boids_grid.clearance(open, {5.0, 40.0}, :walk), 4.0, 1.0e-5
      # At the side of the grid, in a blocked cell, and outside the grid.
      assert :boids_grid.clearance(open, {1.0, 40.0}, :walk) == 0.0
      assert :boids_grid.clearance(open, {-1.0, 40.0}, :walk) == 0.0
      assert :boids_grid.clearance(open, {-1.0, 40.0}, :sight) == 0.0
      wall = :boids_grid.set_cost(open, [{20, 20}], :blocked)
      assert :boids_grid.clearance(wall, {41.0, 41.0}, :walk) == 0.0
      assert :boids_grid.clearance(wall, {41.0, 41.0}, :sight) == 0.0
      assert_in_delta :boids_grid.clearance(wall, {35.0, 41.0}, :walk), 4.0, 1.0e-5
    end

    test "clearance/3: water stops the walk and not the sight, and a bush dims the sight only" do
      open = :boids_grid.new(size: {40, 40})
      water = :boids_grid.set_terrain(open, [{20, 20}], @water)
      assert_in_delta :boids_grid.clearance(water, {17.5, 20.5}, :walk), 2.0, 1.0e-5
      assert_in_delta :boids_grid.clearance(water, {17.5, 20.5}, :sight), 14.0, 1.0e-5
      bush = :boids_grid.set_terrain(open, [{20, 20}], @bush)
      assert_in_delta :boids_grid.clearance(bush, {17.5, 20.5}, :walk), 14.0, 1.0e-5
      assert_in_delta :boids_grid.clearance(bush, {17.5, 20.5}, :sight), 2.0, 1.0e-5
      assert :boids_grid.clearance(bush, {20.5, 20.5}, :sight) == 0.0
      assert_in_delta :boids_grid.clearance(bush, {20.5, 20.5}, :walk), 14.0, 1.0e-5
    end

    test "clearance/3 on hexagons" do
      for shape <- tl(@shapes) do
        open = :boids_grid.new(size: {40, 40}, shape: shape, cell_size: 2)
        middle = :boids_grid.center(open, {20, 20})
        assert_in_delta :boids_grid.clearance(open, middle, :walk), (15 * @sqrt3 / 2 - 1.155) * 2, 1.0e-9
        wall = :boids_grid.set_cost(open, [{20, 20}], :blocked)
        assert :boids_grid.clearance(wall, middle, :walk) == 0.0
        assert :boids_grid.clearance(wall, :boids_grid.center(open, {21, 20}), :walk) == 0.0
        # 3 steps from the wall.
        assert_in_delta :boids_grid.clearance(wall, :boids_grid.center(open, {23, 20}), :sight),
                        (3 * @sqrt3 / 2 - 1.155) * 2,
                        1.0e-9
      end
    end

    property "each place nearer than the clearance is walkable, or is clear" do
      check all(
              spec <- grid_gen(),
              side <- member_of([1, 0.5, 3]),
              points <- list_of(tuple({float(min: 0.0, max: 1.0), float(min: 0.0, max: 1.0)}), length: 12),
              angles <- list_of(float(min: 0.0, max: 6.2832), length: 6),
              max_runs: 50
            ) do
        grid = build(spec, cell_size: side)
        {{x0, y0}, {x1, y1}} = :boids_grid.bounds(grid)

        for {u, v} <- points,
            pos = {x0 + u * (x1 - x0), y0 + v * (y1 - y0)},
            angle <- angles,
            part <- [0.3, 0.7, 1.0] do
          walk = :boids_grid.clearance(grid, pos, :walk) * part
          to = :boids_vec.add(pos, {walk * :math.cos(angle), walk * :math.sin(angle)})
          assert walk == 0.0 or :boids_grid.walkable(grid, to)
          sight = :boids_grid.clearance(grid, pos, :sight) * part
          to = :boids_vec.add(pos, {sight * :math.cos(angle), sight * :math.sin(angle)})
          assert sight == 0.0 or :boids_grid.terrain(grid, :boids_grid.cell(grid, to)).opacity == 0.0
        end
      end
    end

    test "hit/3 and walls/3 look at no cell when the clearance is large" do
      for shape <- @shapes do
        grid = :boids_grid.new(size: {40, 40}, shape: shape, blocked: [{30, 20}])
        from = :boids_grid.center(grid, {20, 20})
        # A line across some cells, in the clearance.
        assert :boids_grid.hit(grid, from, :boids_vec.add(from, {3.0, 1.0})) == :none
        assert :boids_grid.walls(grid, from, 3.0) == []
        # Out of the clearance: the wall.
        assert {_at, _normal} = :boids_grid.hit(grid, from, :boids_grid.center(grid, {32, 20}))
        assert [_point] = :boids_grid.walls(grid, :boids_grid.center(grid, {28, 20}), 3.0)
      end
    end
  end

  # --- The sight -------------------------------------------------------

  # The corners of a cell, in the order of their angles.
  defp polygon(grid, cell) do
    {cx, cy} = :boids_grid.center(grid, cell)
    size = :boids_grid.cell_size(grid)

    case :boids_grid.shape(grid) do
      :square ->
        for {dx, dy} <- [{-1, -1}, {1, -1}, {1, 1}, {-1, 1}], do: {cx + dx * size / 2, cy + dy * size / 2}

      {:hex, orientation, _} ->
        first = if orientation == :pointy, do: 30, else: 0

        for k <- 0..5 do
          angle = (first + 60 * k) * :math.pi() / 180
          {cx + size / @sqrt3 * :math.cos(angle), cy + size / @sqrt3 * :math.sin(angle)}
        end
    end
  end

  # The length of the part of a line that is in a polygon.
  defp inside_length(corners, {x0, y0} = from, {x1, y1} = to) do
    {dx, dy} = {x1 - x0, y1 - y0}

    {low, high} =
      Enum.zip(corners, tl(corners) ++ [hd(corners)])
      |> Enum.reduce({0.0, 1.0}, fn {{ax, ay}, {bx, by}}, {low, high} ->
        {ex, ey} = {bx - ax, by - ay}
        at = ex * (y0 - ay) - ey * (x0 - ax)
        slope = ex * dy - ey * dx

        cond do
          slope > 0 -> {max(low, -at / slope), high}
          slope < 0 -> {low, min(high, -at / slope)}
          at >= 0 -> {low, high}
          true -> {1.0, 0.0}
        end
      end)

    max(0.0, high - low) * :boids_vec.dist(from, to)
  end

  # A part of the grid that is not on an edge of a cell: the small values
  # of a generator (0, 0.5, 1) are on the edges of small grids, and a line
  # that ends on an edge has its own tests.
  defp off_edge(u), do: 0.0013 + u * 0.9971

  # The clarity of a line from the lengths of the line in each cell:
  # {Clarity, the length in walls or outside the grid}.
  defp reference(grid, from, to) do
    {cols, rows} = :boids_grid.size(grid)
    size = :boids_grid.cell_size(grid)

    lengths =
      for j <- 0..(rows - 1),
          i <- 0..(cols - 1),
          length = inside_length(polygon(grid, {i, j}), from, to),
          length > 0 do
        {:boids_grid.terrain(grid, {i, j}).opacity, length}
      end

    outside = :boids_vec.dist(from, to) - Enum.sum(for {_, length} <- lengths, do: length)
    walls = Enum.sum(for {1.0, length} <- lengths, do: length)

    clarity =
      Enum.product(for {opacity, length} <- lengths, opacity < 1.0, do: :math.pow(1 - opacity, length / size))

    {clarity, max(outside, walls)}
  end

  describe "clarity/3" do
    test "the module documentation: water has a depth" do
      lake = :boids_grid.from_rows(["..~~~~.."], terrains: %{?~ => %{blocked: true, opacity: 0.2}})
      assert_in_delta :boids_grid.clarity(lake, {1.5, 0.5}, {6.5, 0.5}), :math.pow(0.8, 4), 1.0e-9
      assert_in_delta :boids_grid.clarity(lake, {1.5, 0.5}, {3.0, 0.5}), 0.8, 1.0e-9
      # The line starts and ends in the water.
      assert_in_delta :boids_grid.clarity(lake, {2.5, 0.5}, {5.5, 0.5}), :math.pow(0.8, 3), 1.0e-9
      assert_in_delta :boids_grid.clarity(lake, {2.2, 0.2}, {2.7, 0.2}), :math.pow(0.8, 0.5), 1.0e-9
      assert :boids_grid.clarity(lake, {0.2, 0.2}, {1.7, 0.9}) == 1.0
    end

    test "a wall and the outside of the grid stop the line, and water does not" do
      grid = :boids_grid.from_rows(["..#..", "..~..", "....."], terrains: %{?~ => @water})
      assert :boids_grid.clarity(grid, {0.5, 2.5}, {4.5, 2.5}) == 1.0
      assert :boids_grid.clarity(grid, {0.5, 1.5}, {4.5, 1.5}) == 1.0
      assert :boids_grid.clarity(grid, {0.5, 0.5}, {4.5, 0.5}) == 0.0
      # A line that starts or ends in a wall, and a line out of the grid.
      assert :boids_grid.clarity(grid, {2.5, 0.5}, {0.5, 0.5}) == 0.0
      assert :boids_grid.clarity(grid, {0.5, 0.5}, {2.5, 0.5}) == 0.0
      assert :boids_grid.clarity(grid, {4.5, 2.5}, {5.5, 2.5}) == 0.0
      assert :boids_grid.clarity(grid, {-0.5, 2.5}, {0.5, 2.5}) == 0.0
      # A line that starts or ends in the water, a line in one cell, and a
      # line with no length.
      assert :boids_grid.clarity(grid, {2.5, 1.5}, {0.5, 1.5}) == 1.0
      assert :boids_grid.clarity(grid, {0.5, 1.5}, {2.5, 1.5}) == 1.0
      assert :boids_grid.clarity(grid, {0.2, 0.2}, {0.8, 0.8}) == 1.0
      assert :boids_grid.clarity(grid, {0.2, 0.2}, {0.2, 0.2}) == 1.0
      assert :boids_grid.clarity(grid, {2.5, 0.5}, {2.5, 0.5}) == 0.0
      # The water stops the walk.
      {_at, normal} = :boids_grid.hit(grid, {0.5, 1.5}, {4.5, 1.5})
      assert normal == {1.0, 0.0}
    end

    test "glass: a line at an angle is longer in the glass" do
      grid =
        :boids_grid.from_rows([".....", "..g..", "....."], terrains: %{?g => %{blocked: true, opacity: 0.4}})

      assert_in_delta :boids_grid.clarity(grid, {0.5, 1.5}, {4.5, 1.5}), 0.6, 1.0e-9
      # From corner to corner of the cell of the glass.
      assert_in_delta :boids_grid.clarity(grid, {1.5, 0.5}, {3.5, 2.5}), :math.pow(0.6, :math.sqrt(2)), 1.0e-9
      # The line only touches the glass.
      assert :boids_grid.clarity(grid, {0.5, 0.5}, {4.5, 0.5}) == 1.0
    end

    test "a bush hides a boid far in it, and two boids in it see each other when they are near" do
      rows = [String.duplicate(".", 12), ".." <> String.duplicate("b", 8) <> ".."]
      grid = :boids_grid.from_rows(rows, terrains: %{?b => %{opacity: 0.5}})
      assert :boids_grid.walkable(grid, {5.5, 1.5})
      # At the side of the bush, and 6 cells in it.
      assert_in_delta :boids_grid.clarity(grid, {0.5, 1.5}, {2.5, 1.5}), :math.pow(0.5, 0.5), 1.0e-9
      assert_in_delta :boids_grid.clarity(grid, {0.5, 1.5}, {8.0, 1.5}), :math.pow(0.5, 6), 1.0e-9
      assert_in_delta :boids_grid.clarity(grid, {5.0, 1.5}, {5.5, 1.5}), :math.pow(0.5, 0.5), 1.0e-9
    end

    test "at a corner, the line does not go between two walls, and goes between two cells of water" do
      line = fn rows ->
        :boids_grid.clarity(
          :boids_grid.from_rows(rows, terrains: %{?~ => @water, ?g => @glass}),
          {0.5, 0.5},
          {1.5, 1.5}
        )
      end

      assert line.([".#", "#."]) == 0.0
      assert line.([".#", "~."]) == 0.0
      assert line.([".~", "#."]) == 0.0
      assert line.(["..", ".#"]) == 0.0
      assert line.([".~", "~."]) == 1.0
      # The line has no length in the glass beside the corner.
      assert line.([".g", "g."]) == 1.0
      assert_in_delta line.(["..", ".g"]), :math.pow(0.5, :math.sqrt(0.5)), 1.0e-9
    end

    test "the end of a line on an edge of a cell is in one cell only, as with cell/2" do
      # The edge x = 0 and the edge y = 0 are in the grid, and the two
      # other edges are not.
      one = :boids_grid.new(size: {1, 1})
      assert :boids_grid.clarity(one, {0.0, 0.5}, {0.5, 0.0}) == 1.0
      assert :boids_grid.clarity(one, {0.5, 0.0}, {0.0, 0.5}) == 1.0
      assert :boids_grid.clarity(one, {0.5, 0.5}, {0.0, 0.0}) == 1.0
      assert :boids_grid.clarity(one, {0.5, 0.5}, {1.0, 0.5}) == 0.0
      assert :boids_grid.clarity(one, {0.5, 0.5}, {0.5, 1.0}) == 0.0
      # A wall in the cells of the column 10. A boid at x = 11.0 is in
      # the open cell 11, and a boid at x = 10.0 is in the wall.
      wall = :boids_grid.new(size: {20, 3}, blocked: for(j <- 0..2, do: {10, j}))

      for x <- [11.3, 12.6, 13.7, 14.1, 15.9, 17.3, 18.45, 19.9], y <- [0.3, 1.5, 2.9] do
        assert :boids_grid.clarity(wall, {x, 1.5}, {11.0, y}) == 1.0
        assert :boids_grid.clarity(wall, {11.0, y}, {x, 1.5}) == 1.0
        assert :boids_grid.clarity(wall, {20 - x, 1.5}, {10.0, y}) == 0.0
        assert :boids_grid.clarity(wall, {10.0, y}, {20 - x, 1.5}) == 0.0
      end

      # Glass: the line to its edge has no length in it.
      glass = :boids_grid.new(size: {20, 3}, terrains: [{@glass, for(j <- 0..2, do: {10, j})}])

      # With these numbers, the floats put the end of the line a very
      # short distance before the edge x = 10.
      for x <- [0.13, 0.14, 0.23, 0.46, 0.64] do
        assert :boids_grid.clarity(wall, {x, 1.5}, {10.0, 1.5}) == 0.0
        assert :boids_grid.clarity(glass, {x, 1.5}, {10.0, 1.5}) == 1.0
      end

      for x <- [0.3, 1.6, 2.7, 3.1, 4.9, 6.3, 7.45, 8.9] do
        assert_in_delta :boids_grid.clarity(glass, {x, 1.5}, {10.0, 1.5}), 1.0, 1.0e-9
        assert_in_delta :boids_grid.clarity(glass, {20 - x, 1.5}, {10.0, 1.5}), 0.5, 1.0e-9
      end
    end

    test "on hexagons: the end of a line on an edge of a hexagon is in one hexagon only" do
      for shape <- tl(@shapes) do
        open = :boids_grid.new(size: {8, 8}, shape: shape)
        {c, d} = {:boids_grid.center(open, {3, 3}), :boids_grid.center(open, {4, 3})}
        # The middle of the edge between the two hexagons, and points
        # very near it.
        for part <- [0.5, 0.5 - 1.0e-12, 0.5 + 1.0e-12, 0.5 - 1.0e-7, 0.5 + 1.0e-7] do
          to = :boids_vec.lerp(c, d, part)
          last = :boids_grid.cell(open, to)
          assert last in [{3, 3}, {4, 3}]
          [other] = [{3, 3}, {4, 3}] -- [last]
          from = :boids_grid.center(open, {1, 3})
          from = if other == {4, 3}, do: from, else: :boids_grid.center(open, {6, 3})
          # A wall in the hexagon of the end stops the line. A wall in
          # the other hexagon stops it only when the line goes through it.
          assert :boids_grid.clarity(:boids_grid.set_cost(open, [last], :blocked), from, to) == 0.0
          assert :boids_grid.clarity(:boids_grid.set_cost(open, [other], :blocked), from, to) == 1.0
          assert :boids_grid.clarity(open, from, to) == 1.0
        end
      end
    end

    test "with a box, the line continues at the opposite side" do
      box = {{0.0, 0.0}, {4.0, 3.0}}

      grid =
        :boids_grid.from_rows(["#...", "~...", "g...", "...."] |> Enum.take(3),
          terrains: %{?~ => @water, ?g => @glass}
        )

      assert :boids_grid.clarity(grid, {3.5, 0.5}, {4.5, 0.5}, box) == 0.0
      assert :boids_grid.clarity(grid, {3.5, 1.5}, {4.5, 1.5}, box) == 1.0
      assert_in_delta :boids_grid.clarity(grid, {3.5, 2.5}, {4.5, 2.5}, box), :math.pow(0.5, 0.5), 1.0e-9
      assert :boids_grid.clarity(grid, {3.5, 1.5}, {4.5, 1.5}) == 0.0
      assert :boids_grid.clarity(grid, {3.5, 1.5}, {4.5, 1.5}, :none) == 0.0
      # A line from a cell outside the grid, at its place in the box.
      assert :boids_grid.clarity(grid, {5.5, 1.5}, {6.5, 1.5}, box) == 1.0
      assert_in_delta :boids_grid.clarity(grid, {4.5, 2.5}, {5.5, 2.5}, box), :math.pow(0.5, 0.5), 1.0e-9
      assert :boids_grid.clarity(grid, {4.5, 0.5}, {5.5, 0.5}, box) == 0.0
    end

    test "a long line in open land goes many cells in one step, to the same result" do
      for shape <- @shapes do
        open = :boids_grid.new(size: {80, 80}, shape: shape)
        {from, to} = {:boids_grid.center(open, {20, 40}), :boids_grid.center(open, {70, 44})}
        cell = :boids_grid.cell(open, :boids_vec.lerp(from, to, 0.8))
        glass = :boids_grid.set_terrain(open, [cell], @glass)
        {expected, _} = reference(glass, from, to)
        assert expected < 0.9
        assert :boids_grid.clarity(open, from, to) == 1.0
        assert_in_delta :boids_grid.clarity(glass, from, to), expected, 1.0e-6
        assert_in_delta :boids_grid.clarity(glass, to, from), expected, 1.0e-6
        # The line ends in open land after the glass, near it and far.
        assert_in_delta :boids_grid.clarity(glass, from, :boids_vec.lerp(from, to, 0.84)), expected, 1.0e-6
        assert_in_delta :boids_grid.clarity(glass, :boids_vec.lerp(from, to, 0.76), to), expected, 1.0e-6
        wall = :boids_grid.set_cost(open, [cell], :blocked)
        assert :boids_grid.clarity(wall, from, to) == 0.0
        assert :boids_grid.clarity(wall, from, :boids_vec.lerp(from, to, 0.5)) == 1.0
        # A line out of the grid.
        assert :boids_grid.clarity(open, from, {-5.0, 40.0}) == 0.0
      end
    end

    test "on hexagons: water does not stop the line, glass dims it, and a wall stops it" do
      for shape <- tl(@shapes) do
        grid = fn char ->
          :boids_grid.from_rows(["......", "..#{char}...", "......"],
            shape: shape,
            terrains: %{?~ => @water, ?g => @glass}
          )
        end

        {from, to} = {:boids_grid.center(grid.("."), {1, 1}), :boids_grid.center(grid.("."), {2, 1})}
        beyond = :boids_vec.add(to, :boids_vec.scale(:boids_vec.sub(to, from), 0.9))
        assert :boids_grid.clarity(grid.("."), from, beyond) == 1.0
        assert :boids_grid.clarity(grid.("~"), from, beyond) == 1.0
        assert :boids_grid.hit(grid.("~"), from, beyond) != :none
        assert :boids_grid.clarity(grid.("#"), from, beyond) == 0.0
        assert :boids_grid.clarity(grid.("#"), to, from) == 0.0
        # The line crosses the hexagon of the glass from side to side: 1 width.
        assert_in_delta :boids_grid.clarity(grid.("g"), from, beyond), 0.5, 1.0e-6
        # It starts in the glass, and it stays in the glass.
        assert_in_delta :boids_grid.clarity(grid.("g"), to, from), :math.pow(0.5, 0.5), 1.0e-6
        near = :boids_vec.add(to, :boids_vec.scale(:boids_vec.sub(to, from), 0.2))
        assert_in_delta :boids_grid.clarity(grid.("g"), to, near), :math.pow(0.5, 0.2), 1.0e-6
      end
    end

    test "on hexagons: a wall at a corner of the line stops it" do
      for shape = {:hex, orientation, _} <- tl(@shapes) do
        open = :boids_grid.new(size: {7, 7}, shape: shape)
        c = :boids_grid.center(open, {3, 3})
        first = if orientation == :pointy, do: 30, else: 0

        for k <- 0..5 do
          angle = (first + 60 * k) * :math.pi() / 180
          unit = {:math.cos(angle), :math.sin(angle)}
          # The line goes out of the hexagon across a corner: it touches
          # the two hexagons there, and goes on between them.
          to = :boids_vec.add(c, :boids_vec.scale(unit, 1.6 / @sqrt3))

          [a, b] =
            for turn <- [-0.5, 0.5],
                do:
                  :boids_grid.cell(
                    open,
                    :boids_vec.add(c, {:math.cos(angle + turn), :math.sin(angle + turn)})
                  )

          assert :boids_grid.clarity(open, c, to) == 1.0
          assert :boids_grid.clarity(:boids_grid.set_cost(open, [a], :blocked), c, to) == 0.0
          assert :boids_grid.clarity(:boids_grid.set_cost(open, [b], :blocked), c, to) == 0.0
          assert :boids_grid.clarity(:boids_grid.set_terrain(open, [a, b], @water), c, to) == 1.0
          # Glass in the two: the line goes on between them, in the glass.
          assert_in_delta :boids_grid.clarity(:boids_grid.set_terrain(open, [a, b], @glass), c, to),
                          :math.pow(0.5, 0.6 / @sqrt3),
                          1.0e-6
        end
      end
    end

    property "the clarity is the product of the parts of the cells of the line" do
      check all(
              spec <- grid_gen(26),
              side <- member_of([1, 0.5, 3]),
              ends <- list_of(tuple({float(min: 0.0, max: 1.0), float(min: 0.0, max: 1.0)}), length: 16),
              max_runs: 60
            ) do
        grid = build(spec, cell_size: side)
        {{x0, y0}, {x1, y1}} = :boids_grid.bounds(grid)
        points = for {u, v} <- ends, do: {x0 + off_edge(u) * (x1 - x0), y0 + off_edge(v) * (y1 - y0)}

        for [from, to] <- Enum.chunk_every(points, 2) do
          {clarity, stopped} = reference(grid, from, to)
          opaque? = fn pos -> :boids_grid.terrain(grid, :boids_grid.cell(grid, pos)).opacity == 1.0 end

          cond do
            # An end in a wall or outside the grid (a point on the last
            # edge of the grid is outside).
            opaque?.(from) or opaque?.(to) -> assert :boids_grid.clarity(grid, from, to) == 0.0
            stopped > 1.0e-6 * side -> assert :boids_grid.clarity(grid, from, to) == 0.0
            # A line that only touches a wall: the two results are good.
            stopped > 1.0e-9 * side -> :ok
            true -> assert_in_delta :boids_grid.clarity(grid, from, to), clarity, 1.0e-6
          end
        end
      end
    end

    property "hit/3 gives none only when the line touches no blocked cell" do
      check all(
              spec <- grid_gen(26),
              ends <- list_of(tuple({float(min: 0.0, max: 1.0), float(min: 0.0, max: 1.0)}), length: 16),
              max_runs: 60
            ) do
        grid = build(spec)
        {cols, rows} = :boids_grid.size(grid)
        {{x0, y0}, {x1, y1}} = :boids_grid.bounds(grid)
        points = for {u, v} <- ends, do: {x0 + off_edge(u) * (x1 - x0), y0 + off_edge(v) * (y1 - y0)}

        for [from, to] <- Enum.chunk_every(points, 2), :boids_grid.walkable(grid, from) do
          lengths =
            for j <- 0..(rows - 1),
                i <- 0..(cols - 1),
                do: {{i, j}, inside_length(polygon(grid, {i, j}), from, to)}

          open = Enum.sum(for {cell, length} <- lengths, not :boids_grid.blocked(grid, cell), do: length)
          blocked = :boids_vec.dist(from, to) - open

          cond do
            # The end is in a blocked cell or outside the grid (a point
            # on the last edge of the grid is outside).
            not :boids_grid.walkable(grid, to) -> assert :boids_grid.hit(grid, from, to) != :none
            blocked > 1.0e-6 -> assert :boids_grid.hit(grid, from, to) != :none
            blocked > 1.0e-9 -> :ok
            true -> assert :boids_grid.hit(grid, from, to) == :none
          end
        end
      end
    end
  end

  describe "ground/2" do
    test "gives the speed and the traction of the cell of a position" do
      grid = :boids_grid.from_rows(["m.i#"], terrains: %{?m => @mud, ?i => @ice}, cell_size: 2)
      assert :boids_grid.ground(grid, {1.0, 1.0}) == {0.5, 1.0}
      assert :boids_grid.ground(grid, {3.0, 1.0}) == {1.0, 1.0}
      assert :boids_grid.ground(grid, {5.0, 1.0}) == {1.0, 0.1}
      # A blocked cell, and a place outside the grid.
      assert :boids_grid.ground(grid, {7.0, 1.0}) == {1.0, 1.0}
      assert :boids_grid.ground(grid, {9.0, 1.0}) == {1.0, 1.0}
      assert :boids_grid.ground(grid, {-1.0, 1.0}) == {1.0, 1.0}

      for shape <- tl(@shapes) do
        hexes = :boids_grid.new(size: {4, 4}, shape: shape, terrains: [{@mud, [{2, 1}]}])
        assert :boids_grid.ground(hexes, :boids_grid.center(hexes, {2, 1})) == {0.5, 1.0}
        assert :boids_grid.ground(hexes, :boids_grid.center(hexes, {1, 1})) == {1.0, 1.0}
      end
    end

    test "a grid with no speed and no traction reads no cell" do
      grid = :boids_grid.from_rows(["..#~"], terrains: %{?~ => @water})
      assert :boids_grid.ground(grid, {0.5, 0.5}) == {1.0, 1.0}
      assert :boids_grid.ground(grid, {-5.0, 0.5}) == {1.0, 1.0}
    end
  end

  describe "the ways" do
    test "a field of directions uses the cost of a terrain: mud costs as its speed" do
      band = for j <- 0..19, i <- 8..11, do: {i, j}
      mud = :boids_grid.new(size: {20, 20}, terrains: [{@mud, band}])
      costly = :boids_grid.new(size: {20, 20}, costs: for(cell <- band, do: {cell, 2}))
      field = :boids_field.new(mud, [{17, 5}])
      assert field == :boids_field.new(costly, [{17, 5}])
      # Across the 4 cells of the mud: 2 for each cell, and 1 for the two
      # halves of the open cells.
      assert_in_delta :boids_field.distance(field, :boids_grid.center(mud, {7, 5})) -
                        :boids_field.distance(field, :boids_grid.center(mud, {12, 5})),
                      4 * 2 + 1,
                      0.5

      # Water and glass are walls for the ways.
      walls = :boids_grid.from_rows(["..#..", "..#..", "....."], [])
      water = :boids_grid.from_rows(["..~..", "..g..", "....."], terrains: %{?~ => @water, ?g => @glass})
      assert :boids_field.new(water, [{4, 0}]) == :boids_field.new(walls, [{4, 0}])

      assert :boids_grid.steps(water, {1, 1}) |> Enum.map(&elem(&1, 0)) |> Enum.sort() ==
               :boids_grid.steps(walls, {1, 1}) |> Enum.map(&elem(&1, 0)) |> Enum.sort()

      assert :boids_grid.walls(water, {1.5, 1.5}, 1.0) == [{2.0, 1.5}]
      assert :boids_grid.walkable(water, :boids_grid.nearest(water, {2.5, 1.2}))
      # A grid with only water has no walkable place.
      assert :boids_grid.nearest(:boids_grid.from_rows(["~~", "~~"], terrains: %{?~ => @water}), {0.5, 0.5}) ==
               :none
    end

    test "steps/2: the cost of a step is the mean of the costs of the two cells" do
      grid = :boids_grid.from_rows([".m"], terrains: %{?m => @mud})
      assert :boids_grid.steps(grid, {0, 0}) == [{{1, 0}, 1.5}]
    end
  end

  describe "upgrade/1" do
    test "a grid of an older version gets the form of this version" do
      floats = for cost <- [1.0, 1.0, -1.0, 3.0, 1.0, 1.0], into: <<>>, do: <<cost::float-64>>
      grid = :boids_grid.from_rows(["..#", "3.."], cell_size: 2, origin: {1, -1})
      old = {:boids_grid, 2.0, {1.0, -1.0}, 3, 2, floats, 5}
      refute :boids_grid.is_grid(old)
      assert :boids_grid.upgrade(old) == {:ok, grid}
      assert :boids_grid.upgrade(grid) == {:ok, grid}

      for shape <- tl(@shapes) do
        hexes = :boids_grid.from_rows(["..#", "3.."], cell_size: 2, origin: {1, -1}, shape: shape)
        old = {:boids_hex, 2.0, {1.0, -1.0}, 3, 2, floats, 5, shape, :layout, :none}
        assert :boids_grid.upgrade(old) == {:ok, hexes}
        assert :boids_grid.upgrade(hexes) == {:ok, hexes}
      end
    end

    test "a term that is not a grid gives error" do
      floats = <<1.0::float-64, 1.0::float-64>>
      assert :boids_grid.upgrade(:walls) == :error
      assert :boids_grid.upgrade({:boids_grid, 1.0, {0.0, 0.0}, 3, 1, floats, 2}) == :error
      assert :boids_grid.upgrade({:boids_grid, 1.0, {0.0, 0.0}, 0, 1, <<>>, 0}) == :error
      assert :boids_grid.upgrade({:boids_grid, 1.0, {0.0, 0.0}, 2, 1, :cells, 2}) == :error
      assert :boids_grid.upgrade({:boids_grid, -1.0, {0.0, 0.0}, 2, 1, floats, 2}) == :error

      assert :boids_grid.upgrade({:boids_hex, 1.0, {0.0, 0.0}, 2, 1, floats, 2, :round, :layout, :none}) ==
               :error

      # A cost that is not a size.
      assert :boids_grid.upgrade(
               {:boids_grid, 1.0, {0.0, 0.0}, 2, 1, <<1.0::float-64, 1.0e300::float-64>>, 2}
             ) ==
               :error
    end
  end
end
