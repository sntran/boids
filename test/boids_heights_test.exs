defmodule BoidsHeightsTest do
  # The heights: the keys bottom and top of a terrain and of a body, and
  # the keys legs and eye of a body. A thing stops a boid, and dims a
  # line of sight, only at its heights.
  use ExUnit.Case, async: true
  import Boids.Helpers

  @person %{radius: 0.3, top: 1.8, eye: 1.7}
  @giraffe %{radius: 1.0, top: 5.5, legs: 2.0, eye: 5.3, opacity: 1.0}
  @bird %{radius: 0.2, bottom: 10.0, top: 10.3}
  @cat %{radius: 0.2, top: 0.3, eye: 0.25}

  # A low wall (w), a bridge (b), a door with a space below it (d) and
  # a haze above the ground (h).
  @terrains %{
    ?w => %{blocked: true, top: 2.0},
    ?b => %{blocked: true, bottom: 3.0, top: 3.5},
    ?d => %{blocked: true, bottom: 0.3},
    ?h => %{opacity: 0.5, bottom: 1.0, top: 2.0},
    ?m => %{speed: 0.5}
  }

  defp land(rows, more \\ %{}), do: :boids_grid.from_rows(rows, Map.merge(%{terrains: @terrains}, more))

  defp road, do: land(["..........", "....w..b..", ".........."])

  # A large map with one low wall: the clearances are large, so a line
  # goes many cells in one step.
  defp field(more \\ %{}) do
    rows = for j <- 0..8, do: for(i <- 0..29, into: "", do: if({i, j} == {20, 4}, do: "w", else: "."))
    land(rows, more)
  end

  defp boid(opts),
    do: :boids_boid.new(Map.merge(%{id: :me, pos: {0, 0}, rules: [], perception: 40}, Map.new(opts)))

  defp bodied(pos, other, body, more \\ %{}),
    do: neighbor(pos, other, nil, Map.merge(%{body: :boids_body.body(body)}, Map.new(more)))

  defp ids(seen), do: Enum.map(seen, & &1.id)

  defp obstacle(id, pos, radius, terrain),
    do: %{id: id, pos: pos, radius: radius, terrain: :boids_body.terrain(terrain)}

  defp world(opts) do
    {:ok, world} = :boids.start_world(opts)
    on_exit(fn -> :boids.stop_world(world) end)
    world
  end

  describe "the heights of a terrain" do
    test "a terrain goes from the ground to the sky when it has no key bottom and no key top" do
      assert %{bottom: +0.0, top: :infinity} = :boids_grid.terrain(%{blocked: true})
      assert %{bottom: +0.0, top: :infinity} = :boids_grid.terrain(%{opacity: 0.5})
    end

    test "terrain/1 gives the heights as floats" do
      assert :boids_grid.terrain(%{blocked: true, bottom: 3, top: 4}) ===
               %{
                 blocked: true,
                 opacity: 1.0,
                 speed: 1.0,
                 traction: 1.0,
                 cost: :infinity,
                 data: :undefined,
                 bottom: 3.0,
                 top: 4.0
               }

      assert %{bottom: 0.5, top: :infinity} = :boids_grid.terrain(opacity: 0.2, bottom: 0.5)
      assert %{bottom: +0.0, top: 1.0} = :boids_grid.terrain(blocked: true, bottom: -0.0, top: 1)
      # A thing with no thickness.
      assert %{bottom: 2.0, top: 2.0} = :boids_grid.terrain(blocked: true, bottom: 2, top: 2)
    end

    test "a terrain that stops nothing and dims nothing has no heights" do
      assert %{bottom: +0.0, top: :infinity, speed: 0.5} =
               :boids_grid.terrain(%{speed: 0.5, bottom: 1, top: 2})

      assert :boids_grid.terrain(%{bottom: 1, top: 2}) == :boids_grid.terrain(%{})
    end

    test "bad heights are a bad terrain" do
      for bad <- [
            %{bottom: -1},
            %{bottom: :low},
            %{top: -1},
            %{top: :high},
            %{bottom: 2, top: 1},
            %{bottom: :infinity}
          ] do
        assert catch_error(:boids_grid.terrain(Map.put(bad, :blocked, true))) == :badarg
        assert catch_error(:boids_body.terrain(Map.put(bad, :blocked, true))) == :badarg
      end

      assert_raise ErlangError, fn ->
        :boids_grid.from_rows(["x"], terrains: %{?x => %{blocked: true, top: -1}})
      end
    end

    test "the cells of a grid keep the heights of their terrain" do
      road = road()
      assert %{blocked: true, bottom: +0.0, top: 2.0} = :boids_grid.terrain(road, {4, 1})
      assert %{blocked: true, bottom: 3.0, top: 3.5} = :boids_grid.terrain(road, {7, 1})
      assert %{blocked: false, bottom: +0.0, top: :infinity} = :boids_grid.terrain(road, {0, 0})
      assert [{%{blocked: false}, 28}, {%{top: 2.0}, 1}, {%{bottom: 3.0}, 1}] = :boids_grid.terrains(road)
      # Two terrains with other heights are two terrains.
      low = :boids_grid.set_terrain(road, [{7, 1}], %{blocked: true, top: 2.0})
      assert [{%{blocked: false}, 28}, {%{top: 2.0}, 2}] = :boids_grid.terrains(low)
      # new/1 and set_terrain/3 make the same grid as from_rows/2.
      made =
        :boids_grid.new(
          size: {10, 3},
          terrains: [{%{blocked: true, top: 2}, [{4, 1}]}, {%{blocked: true, bottom: 3, top: 3.5}, [{7, 1}]}]
        )

      assert made == road
      assert :boids_grid.set_terrain(low, [{7, 1}], %{blocked: true, bottom: 3.0, top: 3.5}) == road
      assert :boids_grid.is_grid(road)
    end

    test "the terrain of an obstacle has the heights" do
      assert %{bottom: 2.0, top: 5.0, opacity: 0.7} = :boids_body.terrain(%{opacity: 0.7, bottom: 2, top: 5})
      world = world([])
      :ok = :boids.set_obstacle(world, :beam, {5, 5}, 1, %{blocked: true, bottom: 3, top: 3.5})
      assert [%{id: :beam, terrain: %{bottom: 3.0, top: 3.5}}] = :boids.obstacles(world)
    end
  end

  describe "overlap/2 and shared/6" do
    test "two things overlap when they have a height in common" do
      assert :boids_grid.overlap({0.0, 1.8}, {0.0, 2.0})
      assert :boids_grid.overlap({0.0, 1.8}, {1.8, 3.0})
      refute :boids_grid.overlap({0.0, 1.8}, {3.0, 3.5})
      refute :boids_grid.overlap({10.0, 10.3}, {0.0, 2.0})
      assert :boids_grid.overlap({10.0, 10.3}, {0.0, :infinity})
      assert :boids_grid.overlap({0.0, :infinity}, {5.0, :infinity})
      # A point on the ground.
      assert :boids_grid.overlap({0.0, 0.0}, {0.0, :infinity})
      refute :boids_grid.overlap({0.0, 0.0}, {0.3, :infinity})
    end

    test "a thing does not stop a thing that stands on it" do
      # A person below a bridge, in it, on it and over it.
      refute :boids_grid.bars({3.0, 3.5}, {0.0, 1.8})
      assert :boids_grid.bars({3.0, 3.5}, {0.0, 3.0})
      assert :boids_grid.bars({3.0, 3.5}, {3.4, 5.2})
      refute :boids_grid.bars({3.0, 3.5}, {3.5, 5.3})
      refute :boids_grid.bars({3.0, 3.5}, {4.0, 5.8})
      # A point on the ground does not stand on a wall that starts at the ground.
      assert :boids_grid.bars({0.0, :infinity}, {0.0, 0.0})
      assert :boids_grid.bars({0.0, 2.0}, {0.0, 0.0})
      refute :boids_grid.bars({0.0, 2.0}, {2.0, 2.0})
    end

    test "a line with one height is in the heights, or it is not" do
      assert :boids_grid.shared(0.25, 0.75, 1.0, 2.0, 1.5, 1.5) == 0.5
      assert :boids_grid.shared(0.25, 0.75, 1.0, 2.0, 1.0, 1.0) == 0.5
      assert :boids_grid.shared(0.25, 0.75, 1.0, 2.0, 2.0, 2.0) == 0.5
      assert :boids_grid.shared(0.25, 0.75, 1.0, 2.0, 0.5, 0.5) == :none
      assert :boids_grid.shared(0.25, 0.75, 1.0, 2.0, 2.5, 2.5) == :none
      assert :boids_grid.shared(0.25, 0.75, 1.0, :infinity, 2.5, 2.5) == 0.5
    end

    test "a line that goes up or down is in the heights for a part of its length" do
      # The height is 5 * T: from 1 to 2 between the parts 0.2 and 0.4.
      assert_in_delta :boids_grid.shared(0.0, 1.0, 1.0, 2.0, 0.0, 5.0), 0.2, 1.0e-12
      assert_in_delta :boids_grid.shared(0.3, 0.7, 1.0, 2.0, 0.0, 5.0), 0.1, 1.0e-12
      assert :boids_grid.shared(0.5, 0.7, 1.0, 2.0, 0.0, 5.0) == :none
      assert_in_delta :boids_grid.shared(0.3, 0.7, 1.0, :infinity, 0.0, 5.0), 0.4, 1.0e-12
      assert_in_delta :boids_grid.shared(0.1, 0.7, 1.0, :infinity, 0.0, 5.0), 0.5, 1.0e-12
      # The height is 5 - 5 * T: from 2 to 1 between the parts 0.6 and 0.8.
      assert_in_delta :boids_grid.shared(0.0, 1.0, 1.0, 2.0, 5.0, 0.0), 0.2, 1.0e-12
      assert_in_delta :boids_grid.shared(0.3, 0.7, 1.0, 2.0, 5.0, 0.0), 0.1, 1.0e-12
      assert :boids_grid.shared(0.0, 0.5, 1.0, 2.0, 5.0, 0.0) == :none
      assert_in_delta :boids_grid.shared(0.3, 0.9, 1.0, :infinity, 5.0, 0.0), 0.5, 1.0e-12
      assert :boids_grid.shared(0.9, 1.0, 1.0, :infinity, 5.0, 0.0) == :none
      # A line that touches the heights at one point has the length 0.
      assert_in_delta :boids_grid.shared(0.0, 0.2, 1.0, 2.0, 0.0, 5.0), 0.0, 1.0e-12
    end
  end

  describe "the walk in a grid with heights" do
    test "a blocked cell stops a thing only when their heights overlap" do
      road = road()
      person = {0.0, 1.8}
      # With no heights, each blocked cell stops the walk.
      refute :boids_grid.walkable(road, {4.5, 1.5})
      refute :boids_grid.walkable(road, {7.5, 1.5})
      # The low wall stops a person and a giraffe, and not a bird.
      refute :boids_grid.walkable(road, {4.5, 1.5}, person)
      refute :boids_grid.walkable(road, {4.5, 1.5}, {0.0, 5.5})
      assert :boids_grid.walkable(road, {4.5, 1.5}, {10.0, 10.3})
      # The person walks below the bridge. The giraffe does not.
      assert :boids_grid.walkable(road, {7.5, 1.5}, person)
      refute :boids_grid.walkable(road, {7.5, 1.5}, {0.0, 5.5})
      assert :boids_grid.walkable(road, {7.5, 1.5}, {4.0, :infinity})
      # A place outside the grid stops each thing.
      refute :boids_grid.walkable(road, {-1.0, 1.5}, {10.0, 10.3})
      # An open cell.
      assert :boids_grid.walkable(road, {0.5, 0.5}, person)
    end

    test "hit/5 stops a line only at the cells that stop the thing" do
      road = road()
      from = {0.5, 1.5}
      to = {9.5, 1.5}
      assert {{x, 1.5}, {1.0, +0.0}} = :boids_grid.hit(road, from, to, :none)
      assert_in_delta x, 4.0, 1.0e-5
      assert :boids_grid.hit(road, from, to, :none, {0.0, 1.8}) == :boids_grid.hit(road, from, to, :none)
      assert :boids_grid.hit(road, from, to, :none, {10.0, 10.3}) == :none
      # After the wall, the person goes below the bridge.
      assert :boids_grid.hit(road, {5.5, 1.5}, to, :none, {0.0, 1.8}) == :none
      assert {{bridge, 1.5}, {1.0, +0.0}} = :boids_grid.hit(road, {5.5, 1.5}, to, :none, {0.0, 5.5})
      assert_in_delta bridge, 7.0, 1.0e-5
      # A thing in a cell that stops it.
      assert :boids_grid.hit(road, {7.5, 1.5}, to, :none, {0.0, 5.5}) == :inside
      assert :boids_grid.hit(road, {7.5, 1.5}, to, :none, {0.0, 1.8}) == :none
    end

    test "with a box, a cell at the opposite side has its heights" do
      road = road()
      box = {{0.0, 0.0}, {10.0, 3.0}}
      # The line goes out of the box, and comes to the low wall from the other side.
      assert {{x, 1.5}, {1.0, +0.0}} = :boids_grid.hit(road, {8.5, 1.5}, {15.5, 1.5}, box, {0.0, 1.8})
      assert_in_delta x, 14.0, 1.0e-5
      assert :boids_grid.hit(road, {8.5, 1.5}, {15.5, 1.5}, box, {10.0, 10.3}) == :none
    end

    test "nearest/4 gives a blocked cell that the thing goes below" do
      road = road()
      assert {x, 1.5} = :boids_grid.nearest(road, {7.5, 1.5}, :none)
      assert_in_delta x, 8.0, 1.0e-5
      assert :boids_grid.nearest(road, {7.5, 1.5}, :none, {0.0, 1.8}) == {7.5, 1.5}
      assert :boids_grid.nearest(road, {7.5, 1.5}, :none, {0.0, 5.5}) == {x, 1.5}
      # A grid with no open cell: only the bridge is a place, for a thing that goes below it.
      full = land(["wbw"])
      assert :boids_grid.nearest(full, {0.5, 0.5}, :none) == :none
      assert :boids_grid.nearest(full, {0.5, 0.5}, :none, {0.0, 5.5}) == :none
      assert {below, 0.5} = :boids_grid.nearest(full, {0.5, 0.5}, :none, {0.0, 1.8})
      assert_in_delta below, 1.0, 1.0e-5
    end

    test "walls/5 gives only the walls that stop the thing" do
      road = road()
      all = :boids_grid.walls(road, {6.0, 1.5}, 1.5, :none)
      assert {5.0, 1.5} in all and {7.0, 1.5} in all
      below = :boids_grid.walls(road, {6.0, 1.5}, 1.5, :none, {0.0, 1.8})
      assert {5.0, 1.5} in below
      refute {7.0, 1.5} in below
      over = :boids_grid.walls(road, {6.0, 1.5}, 1.5, :none, {10.0, 10.3})
      refute {5.0, 1.5} in over
      refute {7.0, 1.5} in over
      # In a cell that stops the thing, there is no wall to give.
      assert :boids_grid.walls(road, {7.5, 1.5}, 1.5, :none, {0.0, 5.5}) == []
      assert :boids_grid.walls(road, {7.5, 1.5}, 1.5, :none, {0.0, 1.8}) != []
    end

    test "in a grid with no heights, the functions with heights give the results of the others" do
      plain = :boids_grid.from_rows(["..........", "....#..#..", ".........."], %{})

      for span <- [{0.0, 0.0}, {0.0, 1.8}, {10.0, 10.3}, {0.0, :infinity}] do
        refute :boids_grid.walkable(plain, {4.5, 1.5}, span)

        assert :boids_grid.hit(plain, {0.5, 1.5}, {9.5, 1.5}, :none, span) ==
                 :boids_grid.hit(plain, {0.5, 1.5}, {9.5, 1.5})

        assert :boids_grid.nearest(plain, {4.5, 1.5}, :none, span) == :boids_grid.nearest(plain, {4.5, 1.5})

        assert :boids_grid.walls(plain, {6.0, 1.5}, 1.5, :none, span) ==
                 :boids_grid.walls(plain, {6.0, 1.5}, 1.5)
      end

      for slope <- [{0.0, 0.0}, {1.7, 1.8}, {5.3, 0.0}, {10, 10}] do
        assert :boids_grid.clarity(plain, {0.5, 1.5}, {9.5, 1.5}, :none, slope) == 0.0
        assert :boids_grid.clarity(plain, {0.5, 0.5}, {9.5, 0.5}, :none, slope) == 1.0
      end
    end

    test "bad heights of a thing are an error" do
      road = road()

      for bad <- [{-1.0, 2.0}, {2.0, 1.0}, {:low, 2.0}, {0.0, :high}, 1.8, {0.0}] do
        assert_raise FunctionClauseError, fn -> :boids_grid.walkable(road, {0.5, 0.5}, bad) end
      end
    end

    test "hexagons: a blocked cell stops a thing only when their heights overlap" do
      hexes = land(["..........", "....w..b..", ".........."], %{shape: {:hex, :pointy, :odd}})
      [a, wall, between, bridge, z] = for i <- [1, 4, 6, 7, 9], do: :boids_grid.center(hexes, {i, 1})
      refute :boids_grid.walkable(hexes, wall, {0.0, 1.8})
      assert :boids_grid.walkable(hexes, wall, {10.0, 10.3})
      assert :boids_grid.walkable(hexes, bridge, {0.0, 1.8})
      refute :boids_grid.walkable(hexes, bridge, {0.0, 5.5})
      assert {_at, {1.0, +0.0}} = :boids_grid.hit(hexes, a, z, :none, {0.0, 1.8})
      assert :boids_grid.hit(hexes, a, z, :none, {10.0, 10.3}) == :none
      assert :boids_grid.hit(hexes, between, z, :none, {0.0, 1.8}) == :none
      assert {_edge, {1.0, +0.0}} = :boids_grid.hit(hexes, between, z, :none, {0.0, 5.5})
      assert :boids_grid.nearest(hexes, bridge, :none, {0.0, 1.8}) == bridge
      assert :boids_grid.nearest(hexes, bridge, :none, {0.0, 5.5}) != bridge

      assert length(:boids_grid.walls(hexes, between, 1.2, :none)) >
               length(:boids_grid.walls(hexes, between, 1.2, :none, {0.0, 1.8}))
    end
  end

  describe "the sight through a grid with heights" do
    test "a line goes over a low wall, and below a bridge" do
      road = road()
      from = {0.5, 1.5}
      to = {6.5, 1.5}
      # With no heights, the wall hides.
      assert :boids_grid.clarity(road, from, to, :none) == 0.0
      # From the eye of a person to the top of a person: below the top of the wall.
      assert :boids_grid.clarity(road, from, to, :none, {1.7, 1.8}) == 0.0
      # From the eye of a giraffe: the line to the top of the person goes over the wall.
      assert :boids_grid.clarity(road, from, to, :none, {5.3, 1.8}) == 1.0
      # The line to the feet of the person comes down into the wall.
      assert :boids_grid.clarity(road, from, to, :none, {5.3, 0.0}) == 0.0
      # A line on the ground, and a line at the top of the wall.
      assert :boids_grid.clarity(road, from, to, :none, {0.0, 0.0}) == 0.0
      assert :boids_grid.clarity(road, from, to, :none, {2.0, 2.0}) == 0.0
      assert :boids_grid.clarity(road, from, to, :none, {2.1, 2.1}) == 1.0
      # Under the bridge, and through it.
      assert :boids_grid.clarity(road, {5.5, 1.5}, {9.5, 1.5}, :none, {1.7, 1.8}) == 1.0
      assert :boids_grid.clarity(road, {5.5, 1.5}, {9.5, 1.5}, :none, {1.7, 5.5}) == 0.0
      assert :boids_grid.clarity(road, {5.5, 1.5}, {9.5, 1.5}, :none, {3.2, 3.2}) == 0.0
      assert :boids_grid.clarity(road, {5.5, 1.5}, {9.5, 1.5}, :none, {4.0, 4.0}) == 1.0
    end

    test "a line from a cell with heights, to such a cell, and in such a cell" do
      road = road()
      # A person below the bridge looks out, and a line at the height of the bridge stops there.
      assert :boids_grid.clarity(road, {7.5, 1.5}, {9.5, 1.5}, :none, {1.7, 1.8}) == 1.0
      assert :boids_grid.clarity(road, {7.5, 1.5}, {9.5, 1.5}, :none, {3.2, 3.2}) == 0.0
      # To a place below the bridge: the line stops when it comes to the heights of the bridge.
      assert :boids_grid.clarity(road, {5.5, 1.5}, {7.5, 1.5}, :none, {1.7, 2.9}) == 1.0
      assert :boids_grid.clarity(road, {5.5, 1.5}, {7.5, 1.5}, :none, {1.7, 3.2}) == 0.0
      # The two ends in the cell of the bridge.
      assert :boids_grid.clarity(road, {7.2, 1.5}, {7.8, 1.5}, :none, {1.0, 1.0}) == 1.0
      assert :boids_grid.clarity(road, {7.2, 1.5}, {7.8, 1.5}, :none, {3.2, 3.2}) == 0.0
    end

    test "a haze dims only the part of the line at its heights" do
      haze = land(["..hh.."])
      from = {0.5, 0.5}
      to = {5.5, 0.5}
      clarity = &:boids_grid.clarity(haze, from, to, :none, &1)
      assert_in_delta :boids_grid.clarity(haze, from, to, :none), 0.25, 1.0e-9
      assert_in_delta clarity.({1.5, 1.5}), 0.25, 1.0e-9
      assert clarity.({0.5, 0.5}) == 1.0
      assert clarity.({2.5, 2.5}) == 1.0
      # The line goes up through the haze: 0.5 cell of it on the ground
      # at the heights of the haze. The line goes up 5 along 5 cells, so
      # its real length is the square root of 2 for each cell.
      assert_in_delta clarity.({0.0, 5.0}), :math.pow(0.5, 0.5 * :math.sqrt(2)), 1.0e-9
      assert_in_delta clarity.({5.0, 0.0}), :math.pow(0.5, 0.5 * :math.sqrt(2)), 1.0e-9
      # A haze with no top.
      high = :boids_grid.set_terrain(haze, [{2, 0}, {3, 0}], %{opacity: 0.5, bottom: 1.0})
      up = &:boids_grid.clarity(high, from, to, :none, &1)
      assert_in_delta up.({0.0, 5.0}), :math.pow(0.5, 2 * :math.sqrt(2)), 1.0e-9
      assert_in_delta up.({5.0, 0.0}), :math.pow(0.5, 2 * :math.sqrt(2)), 1.0e-9
      assert up.({0.0, 0.5}) == 1.0
      assert_in_delta up.({0.0, 2.5}), :math.pow(0.5, 1.5 * :math.sqrt(1.25)), 1.0e-9
      assert_in_delta up.({2.5, 0.0}), :math.pow(0.5, 1.5 * :math.sqrt(1.25)), 1.0e-9
    end

    test "the length of a line with heights is its real length" do
      # Water from the bed (0) to the surface (12). One cell of it removes
      # a half of the sight.
      water = %{terrains: %{?~ => %{opacity: 0.5, bottom: 0.0, top: 12.0}}}
      sea = :boids_grid.from_rows(["~~~~~~~~"], water)
      from = {0.5, 0.5}
      down = &:boids_grid.clarity(sea, from, &1, :none, &2)
      # A flat line below the surface: its length on the ground.
      assert_in_delta down.({3.5, 0.5}, {10.0, 10.0}), :math.pow(0.5, 3), 1.0e-9
      # A line of 3 cells on the ground that goes down 4: the length 5.
      assert_in_delta down.({3.5, 0.5}, {10.0, 6.0}), :math.pow(0.5, 5), 1.0e-9
      assert_in_delta down.({3.5, 0.5}, {6.0, 10.0}), :math.pow(0.5, 5), 1.0e-9
      # From 4 above the surface to 4 below it: a half of the line is in the water.
      assert_in_delta down.({3.5, 0.5}, {16.0, 8.0}), :math.pow(0.5, :math.sqrt(73) / 2), 1.0e-9
      # A line with almost no length on the ground has its length down.
      assert_in_delta down.({0.5 + 1.0e-9, 0.5}, {12.0, 9.0}), :math.pow(0.5, 3), 1.0e-6
      # Straight down in one cell: from the surface, from above it, and above it only.
      assert_in_delta down.(from, {12.0, 9.0}), :math.pow(0.5, 3), 1.0e-9
      assert_in_delta down.(from, {9.0, 12.0}), :math.pow(0.5, 3), 1.0e-9
      assert_in_delta down.(from, {14.0, 10.0}), :math.pow(0.5, 2), 1.0e-9
      assert down.(from, {14.0, 13.0}) == 1.0
      assert down.(from, {9.0, 9.0}) == 1.0
      # A cell of 2 units: the length is in cells.
      wide = :boids_grid.from_rows(["~~~~"], Map.put(water, :cell_size, 2.0))

      assert_in_delta :boids_grid.clarity(wide, {1.0, 1.0}, {7.0, 1.0}, :none, {10.0, 2.0}),
                      :math.pow(0.5, 5),
                      1.0e-9

      assert_in_delta :boids_grid.clarity(wide, {1.0, 1.0}, {1.0, 1.0}, :none, {10.0, 2.0}),
                      :math.pow(0.5, 4),
                      1.0e-9

      # A fog with no heights goes from the ground to the sky: the same law.
      fog = :boids_grid.from_rows(["ffff"], %{terrains: %{?f => %{opacity: 0.5}}})
      assert_in_delta :boids_grid.clarity(fog, from, {3.5, 0.5}, :none, {0.0, 4.0}), :math.pow(0.5, 5), 1.0e-9
      assert_in_delta :boids_grid.clarity(fog, from, {3.5, 0.5}, :none, {4.0, 4.0}), :math.pow(0.5, 3), 1.0e-9
      assert_in_delta :boids_grid.clarity(fog, from, from, :none, {0.0, 4.0}), :math.pow(0.5, 4), 1.0e-9
      # Straight down in a clear cell, and in a wall.
      shore = :boids_grid.from_rows([".~#w"], Map.put(water, :terrains, Map.merge(water.terrains, @terrains)))
      assert :boids_grid.clarity(shore, from, from, :none, {0.0, 4.0}) == 1.0
      assert :boids_grid.clarity(shore, {2.5, 0.5}, {2.5, 0.5}, :none, {0.0, 4.0}) == 0.0
      # A low wall (to the height 2) stops a line straight down only at its heights.
      assert :boids_grid.clarity(shore, {3.5, 0.5}, {3.5, 0.5}, :none, {5.0, 3.0}) == 1.0
      assert :boids_grid.clarity(shore, {3.5, 0.5}, {3.5, 0.5}, :none, {5.0, 1.0}) == 0.0
    end

    test "a long line keeps its heights when it goes many cells in one step" do
      field = field()
      # From a cell with a large clearance: the wall is from the part 0.675 to the part 0.725 of the line.
      assert :boids_grid.clarity(field, {6.5, 4.5}, {26.5, 4.5}, :none) == 0.0
      assert :boids_grid.clarity(field, {6.5, 4.5}, {26.5, 4.5}, :none, {5.0, 1.0}) == 1.0
      assert :boids_grid.clarity(field, {6.5, 4.5}, {26.5, 4.5}, :none, {4.0, 1.0}) == 0.0
      # From a cell near the side of the grid: the wall is from the part 0.74 to the part 0.78.
      assert :boids_grid.clarity(field, {1.5, 4.5}, {26.5, 4.5}, :none, {6.0, 1.0}) == 1.0
      assert :boids_grid.clarity(field, {1.5, 4.5}, {26.5, 4.5}, :none, {5.5, 1.0}) == 0.0
      assert :boids_grid.clarity(field, {1.5, 4.5}, {26.5, 4.5}, :none, {4.3, 1.0}) == 0.0
      # The line ends before the wall.
      assert :boids_grid.clarity(field, {6.5, 4.5}, {12.5, 4.5}, :none, {1.0, 1.0}) == 1.0
    end

    test "a line through a corner stops only at a wall with its height there" do
      corner = land([".w", "w."])
      from = {0.5, 0.5}
      to = {1.5, 1.5}
      assert :boids_grid.clarity(corner, from, to, :none) == 0.0
      assert :boids_grid.clarity(corner, from, to, :none, {1.0, 1.0}) == 0.0
      assert :boids_grid.clarity(corner, from, to, :none, {3.0, 3.0}) == 1.0
      # The line has the height 2.5, then 1.75, at the corner.
      assert :boids_grid.clarity(corner, from, to, :none, {4.0, 1.0}) == 1.0
      assert :boids_grid.clarity(corner, from, to, :none, {3.0, 0.5}) == 0.0
      # One wall beside the corner, and a wall with no heights.
      one = land([".w", ".."])
      assert :boids_grid.clarity(one, from, to, :none, {1.0, 1.0}) == 0.0
      assert :boids_grid.clarity(one, from, to, :none, {3.0, 3.0}) == 1.0
      other = land(["..", "w."])
      assert :boids_grid.clarity(other, from, to, :none, {1.0, 1.0}) == 0.0
      mixed = land(["w#", ".."])
      assert :boids_grid.clarity(mixed, {0.5, 1.5}, {1.5, 0.5}, :none, {3.0, 3.0}) == 0.0
    end

    test "with a box, a cell at the opposite side has its heights" do
      road = road()
      box = {{0.0, 0.0}, {10.0, 3.0}}
      assert :boids_grid.clarity(road, {8.5, 1.5}, {15.5, 1.5}, box, {1.7, 1.8}) == 0.0
      assert :boids_grid.clarity(road, {8.5, 1.5}, {15.5, 1.5}, box, {5.0, 5.0}) == 1.0
    end

    test "a bad slope is an error" do
      for bad <- [{:low, 1.0}, {1.0, :infinity}, 1.7, {1.0}] do
        assert_raise FunctionClauseError, fn ->
          :boids_grid.clarity(road(), {0.5, 0.5}, {1.5, 0.5}, :none, bad)
        end
      end
    end

    test "hexagons: a line goes over a low wall, below a bridge, and through a haze at its heights" do
      hexes = land(["..........", "....w..h..", ".........."], %{shape: {:hex, :pointy, :odd}})
      [a, b, haze, z] = for i <- [1, 6, 7, 9], do: :boids_grid.center(hexes, {i, 1})
      assert :boids_grid.clarity(hexes, a, b, :none) == 0.0
      assert :boids_grid.clarity(hexes, a, b, :none, {1.7, 1.8}) == 0.0
      assert :boids_grid.clarity(hexes, a, b, :none, {5.3, 1.8}) == 1.0
      assert :boids_grid.clarity(hexes, a, b, :none, {5.3, 0.0}) == 0.0
      # One hexagon of haze on the line.
      assert_in_delta :boids_grid.clarity(hexes, b, z, :none, {1.5, 1.5}), 0.5, 1.0e-9
      assert :boids_grid.clarity(hexes, b, z, :none, {0.0, 0.0}) == 1.0
      assert :boids_grid.clarity(hexes, b, z, :none, {2.5, 2.5}) == 1.0
      # The height is from 0 to 3 along 3 hexagons: 1 to 2 in the second third, half of it in the haze.
      # The real length of the line is the square root of 2 for each hexagon.
      assert_in_delta :boids_grid.clarity(hexes, b, z, :none, {0.0, 3.0}),
                      :math.pow(0.5, 0.5 * :math.sqrt(2)),
                      1.0e-9

      # Straight down in the hexagon of the haze (from the height 1 to 2), and in a clear one.
      assert_in_delta :boids_grid.clarity(hexes, haze, haze, :none, {3.0, 0.0}), 0.5, 1.0e-9
      assert :boids_grid.clarity(hexes, z, z, :none, {3.0, 0.0}) == 1.0
      # The two ends in the hexagon of the haze, and a line that ends in it.
      {x, y} = haze

      assert_in_delta :boids_grid.clarity(hexes, {x - 0.25, y}, {x + 0.25, y}, :none, {1.5, 1.5}),
                      :math.pow(0.5, 0.5),
                      1.0e-9

      assert :boids_grid.clarity(hexes, {x - 0.25, y}, {x + 0.25, y}, :none, {0.5, 0.5}) == 1.0
      assert_in_delta :boids_grid.clarity(hexes, b, haze, :none, {1.5, 1.5}), :math.pow(0.5, 0.5), 1.0e-9
      # A wall with heights in the hexagon of the end.
      assert :boids_grid.clarity(hexes, a, :boids_grid.center(hexes, {4, 1}), :none, {1.0, 1.0}) == 0.0
      assert :boids_grid.clarity(hexes, a, :boids_grid.center(hexes, {4, 1}), :none, {3.0, 3.0}) == 1.0
    end

    test "hexagons: a long line keeps its heights when it goes many cells in one step" do
      hexes = field(%{shape: {:hex, :pointy, :odd}})
      [near, start, wall, far] = for i <- [1, 6, 20, 26], do: :boids_grid.center(hexes, {i, 4})
      assert :boids_grid.clarity(hexes, start, far, :none) == 0.0
      assert :boids_grid.clarity(hexes, start, far, :none, {5.0, 1.0}) == 1.0
      assert :boids_grid.clarity(hexes, start, far, :none, {4.0, 1.0}) == 0.0
      assert :boids_grid.clarity(hexes, near, far, :none, {6.0, 1.0}) == 1.0
      assert :boids_grid.clarity(hexes, near, far, :none, {4.3, 1.0}) == 0.0
      assert :boids_grid.clarity(hexes, start, wall, :none, {2.5, 2.5}) == 1.0
    end

    test "hexagons: a line through a corner stops only at a wall with its height there" do
      open = :boids_grid.new(size: {7, 7}, shape: {:hex, :pointy, :odd})
      c = :boids_grid.center(open, {3, 3})
      low = %{blocked: true, top: 2.0}

      for k <- 0..5 do
        angle = (30 + 60 * k) * :math.pi() / 180
        unit = {:math.cos(angle), :math.sin(angle)}
        # The line goes out of the hexagon across a corner, at the part
        # 0.625 of the line: it touches the two hexagons there, and
        # goes on between them.
        to = :boids_vec.add(c, :boids_vec.scale(unit, 1.6 / :math.sqrt(3)))

        cells =
          for turn <- [-0.5, 0.5],
              do:
                :boids_grid.cell(open, :boids_vec.add(c, {:math.cos(angle + turn), :math.sin(angle + turn)}))

        for walls <- [[hd(cells)], tl(cells), cells] do
          grid = :boids_grid.set_terrain(open, walls, low)
          assert :boids_grid.clarity(grid, c, to, :none) == 0.0
          assert :boids_grid.clarity(grid, c, to, :none, {1.0, 1.0}) == 0.0
          assert :boids_grid.clarity(grid, c, to, :none, {3.0, 3.0}) == 1.0
          # The line has the height 3.0, then 1.5, at the corner.
          assert :boids_grid.clarity(grid, c, to, :none, {4.0, 2.4}) == 1.0
          assert :boids_grid.clarity(grid, c, to, :none, {4.0, 0.0}) == 0.0
        end
      end
    end
  end

  describe "the heights of a body" do
    test "body/1 gives the heights, with their defaults" do
      assert %{bottom: +0.0, top: +0.0, legs: +0.0, eye: +0.0} = :boids_body.body(%{radius: 1})

      assert :boids_body.body(@person) ===
               %{radius: 0.3, opacity: 0.0, blocked: false, bottom: 0.0, top: 1.8, legs: 0.0, eye: 1.7}

      assert %{top: 5.5, legs: 2.0, eye: 5.3, opacity: 1.0} = :boids_body.body(@giraffe)
      # The top of a body is its bottom, and the eye is at the top.
      assert %{bottom: 10.0, top: 10.0, eye: 10.0} = :boids_body.body(%{bottom: 10})
      assert %{bottom: 10.0, top: 10.3, eye: 10.3} = :boids_body.body(@bird)

      assert %{bottom: 1.0, top: 3.0, legs: 2.0, eye: 1.0} =
               :boids_body.body(bottom: 1, top: 3, legs: 2, eye: 1)

      assert %{bottom: +0.0, top: +0.0} = :boids_body.body(bottom: -0.0, top: -0.0)
    end

    test "bad heights are a bad body" do
      bad = [
        %{bottom: -1},
        %{top: -1},
        %{top: :infinity},
        %{bottom: 2, top: 1},
        %{top: 2, legs: 3},
        %{bottom: 1, top: 2, legs: 1.5},
        %{legs: -1, top: 2},
        %{legs: :long, top: 2},
        %{eye: 1},
        %{top: 2, eye: 3},
        %{bottom: 1, top: 2, eye: 0.5},
        %{top: 2, eye: :high}
      ]

      for body <- bad do
        assert catch_error(:boids_body.body(body)) == :badarg
        assert catch_error(boid(body: body)) == {:bad_option, {:body, body}}
      end
    end

    test "span/1 gives the heights of a boid and of a neighbor" do
      assert :boids_body.span(boid(body: @person)) == {0.0, 1.8}
      assert :boids_body.span(boid(body: @bird)) == {10.0, 10.3}
      assert :boids_body.span(boid(%{})) == {0.0, 0.0}
      assert :boids_body.span(bodied({0, 0}, {4, 0}, @giraffe)) == {0.0, 5.5}
      assert :boids_body.span(neighbor({0, 0}, {4, 0})) == {0.0, 0.0}
      # In three dimensions, the heights have no effect.
      assert :boids_body.span(boid(pos: {0, 0, 0}, body: @bird)) == {0.0, :infinity}
      assert :boids_body.span(bodied({0, 0, 0}, {4, 0, 0}, @bird)) == {0.0, :infinity}
    end

    test "gap/2 counts the radii only for two bodies with a height in common" do
      person = boid(body: @person)
      bird = boid(body: @bird)
      assert_in_delta :boids_body.gap(person, bodied({0, 0}, {4, 0}, @giraffe)), 2.7, 1.0e-9
      assert :boids_body.gap(person, bodied({0, 0}, {4, 0}, @bird)) == 4.0
      assert :boids_body.gap(bird, bodied({0, 0}, {4, 0}, @person)) == 4.0
      assert_in_delta :boids_body.gap(bird, bodied({0, 0}, {4, 0}, @bird)), 3.6, 1.0e-9
      # A neighbor with no body is a point on the ground.
      assert_in_delta :boids_body.gap(person, neighbor({0, 0}, {4, 0})), 3.7, 1.0e-9
      assert :boids_body.gap(bird, neighbor({0, 0}, {4, 0})) == 4.0
      # A boid with no body, and a neighbor above the ground.
      assert :boids_body.gap(boid(%{}), bodied({0, 0}, {4, 0}, @bird)) == 4.0
      assert_in_delta :boids_body.gap(boid(%{}), bodied({0, 0}, {4, 0}, @person)), 3.7, 1.0e-9
    end
  end

  describe "circles with heights" do
    test "a line goes below a cloud, and over a low rock" do
      cloud = [{{5.0, 0.0}, 2.0, 0.7, 2.0, 5.0}]
      from = {0.0, 0.0}
      to = {10.0, 0.0}
      assert_in_delta :boids_body.clarity(from, to, cloud), 0.3, 1.0e-9
      assert_in_delta :boids_body.clarity(from, to, cloud, :flat), 0.3, 1.0e-9
      assert :boids_body.clarity(from, to, cloud, {1.7, 1.8}) == 1.0
      assert_in_delta :boids_body.clarity(from, to, cloud, {3.0, 3.0}), 0.3, 1.0e-9
      assert :boids_body.clarity(from, to, cloud, {6.0, 6.0}) == 1.0
      # The height is 10 * T: from 2 to 5 between the parts 0.3 and 0.5, which are in the cloud.
      # The line goes up 10 along 10: its real length is the square root of 2 for each unit.
      assert_in_delta :boids_body.clarity(from, to, cloud, {0.0, 10.0}),
                      :math.pow(0.3, 0.5 * :math.sqrt(2)),
                      1.0e-9

      assert_in_delta :boids_body.clarity(from, to, cloud, {10.0, 0.0}),
                      :math.pow(0.3, 0.5 * :math.sqrt(2)),
                      1.0e-9

      rock = [{{5, 0}, 2, 1, 0, 1}]
      assert :boids_body.clarity(from, to, rock) == 0.0
      assert :boids_body.clarity(from, to, rock, {0.25, 0.3}) == 0.0
      assert :boids_body.clarity(from, to, rock, {1.7, 1.8}) == 1.0
      # A rock that the line touches at the height of its top.
      assert :boids_body.clarity(from, to, rock, {1.0, 1.0}) == 0.0
      # A circle with no heights goes from the ground to the sky.
      assert_in_delta :boids_body.clarity(from, to, [{{5.0, 0.0}, 2.0, 0.7}], {100.0, 100.0}), 0.3, 1.0e-9

      assert_in_delta :boids_body.clarity(from, to, [{{5.0, 0.0}, 2.0, 0.7}], {0.0, 10.0}),
                      :math.pow(0.3, :math.sqrt(2)),
                      1.0e-9

      # A line with no length on the ground touches no circle.
      assert :boids_body.clarity({5.0, 0.0}, {5.0, 0.0}, cloud, {0.0, 10.0}) == 1.0
      # The circle is not on the line.
      assert :boids_body.clarity(from, to, [{{5.0, 9.0}, 2.0, 0.7, 2.0, 5.0}], {3.0, 3.0}) == 1.0
      assert :boids_body.clarity(from, {2.0, 0.0}, cloud, {3.0, 3.0}) == 1.0
    end

    test "in three dimensions, the heights of a circle have no effect" do
      cloud = [{{5.0, 0.0, 0.0}, 2.0, 0.7, 2.0, 5.0}]
      assert_in_delta :boids_body.clarity({0.0, 0.0, 0.0}, {10.0, 0.0, 0.0}, cloud, {0.0, 0.0}), 0.3, 1.0e-9
      assert_in_delta :boids_body.clarity({0.0, 0.0, 0.0}, {10.0, 0.0, 0.0}, cloud), 0.3, 1.0e-9
    end

    test "the bodies of a crowd hide from the top of their legs to their top" do
      near = [
        bodied({0, 0}, {4, 0}, @giraffe, id: :giraffe),
        bodied({0, 0}, {2, 3}, Map.put(@person, :opacity, 0.5), id: :person)
      ]

      assert [{_, :giraffe, _, _, 1.0, 1.0, 2.0, 5.5}, {_, :person, _, _, 0.3, 0.5, +0.0, 1.8}] =
               :boids_body.crowd(near, :me, :none)

      crowd = :boids_body.crowd(near, :me, :none)
      # Under the legs of the giraffe, through its body, and over it.
      assert :boids_body.dim({8.0, 0.0}, crowd, :cat, 8.0, 1.7, 0.3) == 1.0
      assert :boids_body.dim({8.0, 0.0}, crowd, :cat, 8.0, 1.7, 5.5) == 0.0
      assert :boids_body.dim({8.0, 0.0}, crowd, :cat, 8.0, 6.0, 6.0) == 1.0
      assert :boids_body.dim({8.0, 0.0}, crowd, :cat, 8.0, 2.0, 2.0) == 0.0
      # A body that dims: the real length of a line that goes up 6 along 8 is 10.
      veil =
        :boids_body.crowd(
          [bodied({0, 0}, {4, 0}, %{radius: 1.0, opacity: 0.5, top: 10.0}, id: :veil)],
          :me,
          :none
        )

      assert_in_delta :boids_body.dim({8.0, 0.0}, veil, :cat, 8.0, 3.0, 3.0), 0.5, 1.0e-9
      assert_in_delta :boids_body.dim({8.0, 0.0}, veil, :cat, 8.0, 0.0, 6.0), :math.pow(0.5, 1.25), 1.0e-9
      # In three dimensions, the heights have no effect.
      far = [bodied({0, 0, 0}, {4, 0, 0}, @giraffe, id: :giraffe)]
      assert [{_, :giraffe, _, _, 1.0, 1.0, +0.0, :infinity}] = :boids_body.crowd(far, :me, :none)
      assert :boids_body.dim({8.0, 0.0, 0.0}, :boids_body.crowd(far, :me, :none), :cat, 8.0, 1.7, 0.3) == 0.0
    end
  end

  describe "the walk of a boid with heights" do
    defp walk(body, more \\ %{}) do
      me = boid(Map.merge(%{pos: {2.5, 1.5}, vel: {10, 0}, max_speed: 10, grid: :land, body: body}, more))
      :boids_boid.step(me, [], %{grids: %{land: road()}}, 0.7)
    end

    test "a low wall stops a person, and a bird flies over it" do
      assert %{pos: {x, 1.5}} = walk(@person)
      assert_in_delta x, 4.0, 1.0e-5
      assert %{pos: {over, 1.5}} = walk(@bird)
      assert_in_delta over, 9.5, 1.0e-9
      # A boid with no body is a point on the ground.
      assert %{pos: {point, 1.5}} = walk(:none)
      assert_in_delta point, 4.0, 1.0e-5
    end

    test "a person walks below a bridge, and a giraffe does not" do
      assert %{pos: {x, 1.5}} = walk(@person, %{pos: {5.5, 1.5}, vel: {5, 0}})
      assert_in_delta x, 9.0, 1.0e-9
      assert %{pos: {stopped, 1.5}} = walk(@giraffe, %{pos: {5.5, 1.5}, vel: {5, 0}})
      assert_in_delta stopped, 7.0, 1.0e-5
      # A boid below the bridge is at a walkable place.
      below = boid(pos: {7.5, 1.5}, grid: :land, body: @person)
      assert :boids_boid.walkable(below, %{grids: %{land: road()}})
      refute :boids_boid.walkable(%{below | body: :boids_body.body(@giraffe)}, %{grids: %{land: road()}})
      # A giraffe in the cell of the bridge goes to the nearest place that is not below the bridge.
      assert %{pos: {out, 1.5}} =
               :boids_boid.step(
                 %{below | body: :boids_body.body(@giraffe)},
                 [],
                 %{grids: %{land: road()}},
                 0.1
               )

      assert out > 8.0 or out < 7.0
    end

    test "a boid stands on a thing when its bottom is at the top of that thing" do
      # On the low wall (its top is 2.0), and thus below the bridge.
      assert %{pos: {x, 1.5}} = walk(%{radius: 0.3, bottom: 2.0, top: 2.9})
      assert_in_delta x, 9.5, 1.0e-9
      # On the bridge (its top is 3.5), over the low wall.
      assert %{pos: {over, 1.5}} = walk(%{radius: 0.3, bottom: 3.5, top: 5.3})
      assert_in_delta over, 9.5, 1.0e-9
      # A little below the top of the bridge, the bridge stops the boid.
      assert %{pos: {stopped, 1.5}} = walk(%{radius: 0.3, bottom: 3.4, top: 5.2})
      assert_in_delta stopped, 7.0, 1.0e-5
      # A rock with the top 0.5: a boid on it, and a boid a little below its top.
      rock = obstacle(:rock, {5, 0}, 1, %{blocked: true, top: 0.5})

      go = fn body ->
        :boids_boid.step(boid(vel: {10, 0}, max_speed: 10, body: body), [], %{obstacles: [rock]}, 1.0).pos
      end

      assert go.(%{radius: 0.2, bottom: 0.5, top: 2.3}) == {10.0, 0.0}
      assert {at_rock, +0.0} = go.(%{radius: 0.2, bottom: 0.4, top: 2.2})
      assert_in_delta at_rock, 4.0, 1.0e-5
    end

    test "an obstacle stops a boid only when their heights overlap" do
      beam = obstacle(:beam, {5, 0}, 1, %{blocked: true, bottom: 3.0, top: 3.5})

      go = fn body ->
        :boids_boid.step(boid(vel: {10, 0}, max_speed: 10, body: body), [], %{obstacles: [beam]}, 1.0).pos
      end

      assert go.(@person) == {10.0, 0.0}
      assert go.(@bird) == {10.0, 0.0}
      assert {x, +0.0} = go.(@giraffe)
      assert_in_delta x, 4.0, 1.0e-5
      # An obstacle with no heights stops each boid.
      rock = obstacle(:rock, {5, 0}, 1, %{blocked: true})

      assert {stopped, +0.0} =
               :boids_boid.step(boid(vel: {10, 0}, max_speed: 10, body: @bird), [], %{obstacles: [rock]}, 1.0).pos

      assert_in_delta stopped, 4.0, 1.0e-5
      assert :boids_boid.walkable(boid(pos: {5, 0}, body: @person), %{obstacles: [beam]})
      refute :boids_boid.walkable(boid(pos: {5, 0}, body: @giraffe), %{obstacles: [beam]})
    end

    test "a blocked body stops only a boid with a height in common" do
      post = bodied({0, 0}, {5, 0}, %{radius: 1, blocked: true, top: 2.0}, id: :post)
      assert :boids_boid.blockers(boid(body: @person), [post]) == [{{5.0, 0.0}, 1.3}]
      assert :boids_boid.blockers(boid(body: @bird), [post]) == []
      assert :boids_boid.blockers(boid(%{}), [post]) == [{{5.0, 0.0}, 1.0}]
      high = bodied({0, 0}, {5, 0}, %{radius: 1, blocked: true, bottom: 3.0, top: 4.0}, id: :lamp)
      assert :boids_boid.blockers(boid(body: @person), [high]) == []
      assert :boids_boid.blockers(boid(%{}), [high]) == []
      assert :boids_boid.blockers(boid(body: @giraffe), [high]) == [{{5.0, 0.0}, 2.0}]
      # In three dimensions, the heights have no effect.
      sphere = bodied({0, 0, 0}, {5, 0, 0}, %{radius: 1, blocked: true, bottom: 3.0, top: 4.0})
      assert :boids_boid.blockers(boid(pos: {0, 0, 0}, body: @person), [sphere]) == [{{5.0, 0.0, 0.0}, 1.3}]
      # The step of a boid.
      bird = boid(vel: {10, 0}, max_speed: 10, body: @bird)
      assert :boids_boid.step(bird, [post], %{}, 1.0).pos == {10.0, 0.0}
      assert {x, _} = :boids_boid.step(%{bird | body: :boids_body.body(@person)}, [post], %{}, 1.0).pos
      assert_in_delta x, 3.7, 1.0e-5
    end
  end

  describe "the ground and the steering with heights" do
    test "only a boid with its bottom on the ground has a ground" do
      mud = land(["mmmmmmmmmm"])

      go = fn body ->
        :boids_boid.step(
          boid(pos: {0.5, 0.5}, vel: {4, 0}, max_speed: 4, grid: :land, body: body),
          [],
          %{grids: %{land: mud}},
          1.0
        ).pos
      end

      assert go.(@person) == {2.5, 0.5}
      assert go.(:none) == {2.5, 0.5}
      assert go.(@bird) == {4.5, 0.5}
      puddle = obstacle(:puddle, {0, 0}, 3, %{speed: 0.5})

      on = fn body ->
        :boids_boid.step(boid(vel: {4, 0}, max_speed: 4, body: body), [], %{obstacles: [puddle]}, 1.0).pos
      end

      assert on.(@person) == {2.0, 0.0}
      assert on.(@bird) == {4.0, 0.0}
      # The puddle and the mud.
      both = boid(pos: {0.5, 0.5}, vel: {4, 0}, max_speed: 4, grid: :land, body: @person)

      assert :boids_boid.step(both, [], %{grids: %{land: mud}, obstacles: [%{puddle | pos: {0.5, 0.5}}]}, 1.0).pos ==
               {1.5, 0.5}

      assert :boids_boid.step(
               %{both | body: :boids_body.body(@bird)},
               [],
               %{grids: %{land: mud}, obstacles: [%{puddle | pos: {0.5, 0.5}}]},
               1.0
             ).pos == {4.5, 0.5}
    end

    test "the rule walls sees only the walls that stop the boid" do
      seen = %{grids: %{land: road()}}

      force = fn body ->
        me =
          boid(pos: {6.0, 1.5}, vel: {1, 0}, grid: :land, body: body, rules: [{:walls, 1.0, %{margin: 1.5}}])

        elem(:boids_boid.force(me, [], seen), 0)
      end

      # Between the wall and the bridge, at the same distance from the two.
      # The person goes below the bridge: only the wall gives a force.
      {below, _} = force.(@person)
      assert below > 0
      # A boid with no body is a point on the ground.
      assert force.(:none) == force.(@person)
      assert force.(@bird) == {0.0, 0.0}
      # The two walls stop a tall boid: the two forces are opposite.
      assert_vec(force.(%{top: 3.2}), {0.0, 0.0}, 1.0e-9)
    end

    test "the rule avoid sees only the obstacles with a height in common with the boid" do
      beam = obstacle(:beam, {4, 0.2}, 1, %{blocked: true, bottom: 3.0, top: 3.5})

      force = fn body, obstacles ->
        me = boid(vel: {2, 0}, max_speed: 2, body: body, rules: [{:avoid, 1.0, %{lookahead: 3.0}}])
        elem(:boids_boid.force(me, [], %{obstacles: obstacles}), 0)
      end

      assert force.(@person, [beam]) == {0.0, 0.0}
      assert force.(@bird, [beam]) == {0.0, 0.0}
      assert force.(@giraffe, [beam]) != {0.0, 0.0}
      # A boid that stands on the beam does not see it.
      assert force.(%{radius: 0.3, bottom: 3.5, top: 5.3}, [beam]) == {0.0, 0.0}
      assert force.(%{radius: 0.3, bottom: 3.4, top: 5.2}, [beam]) != {0.0, 0.0}
      # An obstacle with no terrain goes from the ground to the sky.
      post = %{id: :post, pos: {4, 0.2}, radius: 1}
      assert force.(@bird, [post]) != {0.0, 0.0}
      assert force.(@bird, [post]) == force.(@person, [post])
    end

    test "separation counts the radii only for two bodies with a height in common" do
      # A person at the left and a bird at the right, at the same distance.
      low = bodied({0, 0}, {-2, 0}, @person, id: :low)
      high = bodied({0, 0}, {2, 0}, @bird, id: :high)

      apart = fn body ->
        me = boid(vel: {0, 0}, max_speed: 1, body: body)
        :boids_steer.separation(me, [low, high], :boids_body.radius(me))
      end

      # The person is nearer to the edge of the person: it moves to the right.
      assert {x, _} = apart.(@person)
      assert x > 0
      # The bird is nearer to the edge of the bird.
      assert {back, _} = apart.(@bird)
      assert back < 0
      # The rule of a boid: its radius is for the edges only with a height in common.
      rule = fn body, n ->
        me = boid(body: body, rules: [{:separation, 1.0, %{radius: 1.6}}])
        elem(:boids_boid.force(me, [n], %{}), 0)
      end

      assert rule.(@person, low) != {0.0, 0.0}
      assert rule.(@person, high) == {0.0, 0.0}
      assert rule.(@bird, low) == {0.0, 0.0}
      # In three dimensions, the heights have no effect.
      sphere = bodied({0, 0, 0}, {2, 0, 0}, @bird)
      point = neighbor({0, 0, 0}, {-2, 0, 0})
      me = boid(pos: {0, 0, 0}, vel: {0, 0, 0}, max_speed: 1, body: @person)
      assert {left, _, _} = :boids_steer.separation(me, [sphere, point], 0.3)
      assert left < 0
    end

    test "dodge counts the radii only for two bodies with a height in common" do
      # A neighbor that goes past at 1 unit: too near only with the two radii.
      threat = fn body, vel -> bodied({0, 0}, {6, 1.0}, body, id: :other, vel: vel) end

      dodge = fn mine, body ->
        me = boid(vel: {1, 0}, max_speed: 2, body: mine)
        :boids_steer.dodge(me, [threat.(body, {-1, 0})], 0.5, 5.0, true, :boids_body.radius(me))
      end

      wide = %{radius: 0.5, top: 1.8}
      assert dodge.(wide, wide) != {0.0, 0.0}
      assert dodge.(wide, Map.merge(wide, %{bottom: 10.0, top: 10.3})) == {0.0, 0.0}
      # In three dimensions, the heights have no effect.
      me = boid(pos: {0, 0, 0}, vel: {1, 0, 0}, max_speed: 2, body: wide)
      other = bodied({0, 0, 0}, {6, 1.0, 0}, Map.merge(wide, %{bottom: 10.0, top: 10.3}), vel: {-1, 0, 0})
      assert :boids_steer.dodge(me, [other], 0.5, 5.0, true, 0.5) != {0.0, 0.0, 0.0}
    end
  end

  describe "the sight of a boid with heights" do
    defp look(body, pos, near, more \\ %{}) do
      me = boid(Map.merge(%{pos: pos, body: body, grid: :land}, more))

      :boids_boid.perceive(me, near, %{
        grids: %{land: land(["....................", "....w.........d.....", "...................."])}
      })
    end

    test "a wall hides a person from a person, and a giraffe sees over it" do
      pos = {2.5, 1.5}
      other = bodied(pos, {6.5, 1.5}, @person, id: :other)
      assert look(@person, pos, [other]) == []
      assert look(@giraffe, pos, [other]) == [other]
      # A person very near the wall is below the line of the giraffe.
      near = bodied(pos, {5.05, 1.5}, @person, id: :near)
      assert look(@giraffe, pos, [near]) == []
      # The person sees the top of the giraffe over the wall, and the giraffe sees the person.
      giraffe = bodied(pos, {6.5, 1.5}, @giraffe, id: :giraffe)
      assert look(@person, pos, [giraffe]) == [giraffe]
      # A boid with no body is a point on the ground, with its eye there.
      assert look(:none, pos, [other]) == []
      assert look(:none, pos, [giraffe]) == [giraffe]
    end

    test "a person sees a cat between the legs of a giraffe" do
      giraffe = bodied({0, 0}, {4, 0}, @giraffe, id: :giraffe)
      cat = bodied({0, 0}, {8, 0}, @cat, id: :cat)
      person = boid(body: @person)
      assert ids(:boids_boid.perceive(person, [giraffe, cat])) == [:giraffe, :cat]
      # An ox has no legs to look between.
      ox = bodied({0, 0}, {4, 0}, %{@giraffe | legs: 0.0}, id: :ox)
      assert ids(:boids_boid.perceive(person, [ox, cat])) == [:ox]
      # The person sees the legs of a second giraffe behind the first: the line to its bottom.
      second = bodied({0, 0}, {8, 0}, @giraffe, id: :second)
      seen = :boids_boid.perceive(person, [giraffe, second])
      assert ids(seen) == [:giraffe, :second]
      refute Enum.any?(seen, &is_map_key(&1, :clarity))
      # The cat sees the cat behind the giraffe, and a giraffe does not see it through the body.
      assert ids(:boids_boid.perceive(boid(body: @cat), [giraffe, cat])) == [:giraffe, :cat]
      assert ids(:boids_boid.perceive(boid(body: @giraffe), [giraffe, cat])) == [:giraffe]
      # A lower eye looks below the body.
      assert ids(:boids_boid.perceive(boid(body: %{@giraffe | eye: 3.0}), [giraffe, cat])) == [:giraffe, :cat]
    end

    test "a step in which nothing that dims has heights has one line for each neighbor" do
      # A wall with no heights goes to the sky: no boid sees over it.
      plain =
        :boids_grid.from_rows(["....................", "....#...............", "...................."], %{})

      seen = %{grids: %{land: plain}}
      pos = {2.5, 1.5}
      behind = bodied(pos, {6.5, 1.5}, @person, id: :behind)
      beside = bodied(pos, {2.5, 0.5}, @person, id: :beside)

      for body <- [@person, Map.delete(@giraffe, :opacity), @bird] do
        me = boid(pos: pos, body: body, grid: :land)
        assert ids(:boids_boid.perceive(me, [beside, behind], seen)) == [:beside]
      end

      # Smoke with no heights, and no grid: it hides a boid from each height.
      smoke = %{obstacles: [obstacle(:smoke, {4.5, 1.5}, 1.0, %{opacity: 1.0})]}
      assert ids(:boids_boid.perceive(boid(pos: pos, body: @bird), [beside, behind], smoke)) == [:beside]
      # With heights, the smoke hides only at its heights: the bird looks over it.
      low = %{obstacles: [obstacle(:smoke, {4.5, 1.5}, 1.0, %{opacity: 1.0, top: 3.0})]}
      high = bodied(pos, {6.5, 1.5}, @bird, id: :high)
      assert ids(:boids_boid.perceive(boid(pos: pos, body: @bird), [beside, high], low)) == [:beside, :high]
      assert ids(:boids_boid.perceive(boid(pos: pos, body: @person), [beside, behind], low)) == [:beside]
    end

    test "the feet of a person show below a door" do
      # The door is the cell {14, 1}, with its bottom at 0.3.
      far = {5.5, 1.5}
      behind = bodied(far, {15.2, 1.5}, @person, id: :behind)
      # From far, the line to the feet is below the door.
      assert look(@person, far, [behind]) == [behind]
      # From near, the line comes down through the door.
      near = {12.5, 1.5}
      assert look(@person, near, [%{behind | offset: {2.7, 0.0}, dist: 2.7}]) == []
      # A cat looks below the door from each place.
      assert ids(look(@cat, near, [%{behind | offset: {2.7, 0.0}, dist: 2.7}])) == [:behind]
      # The door stops the person, and not a thing that is lower than its bottom.
      walker = boid(pos: near, vel: {10, 0}, max_speed: 10, grid: :land, body: @person)

      grids = %{
        grids: %{land: land(["....................", "....w.........d.....", "...................."])}
      }

      assert {x, 1.5} = :boids_boid.step(walker, [], grids, 0.5).pos
      assert_in_delta x, 14.0, 1.0e-5

      assert :boids_boid.step(%{walker | body: :boids_body.body(%{top: 0.2})}, [], grids, 0.5).pos ==
               {17.5, 1.5}
    end

    test "the clarity is that of the better of the two lines" do
      # A cloud from 2 to 5 above the ground.
      cloud = obstacle(:cloud, {5.5, 0}, 1, %{opacity: 0.7, bottom: 2.0, top: 5.0})
      other = bodied({0, 0}, {8, 0}, @person, id: :other)
      # A person looks below the cloud.
      assert :boids_boid.perceive(boid(body: @person), [other], %{obstacles: [cloud]}) == [other]
      # A giraffe looks down through it: the line to the feet goes below
      # the cloud after a short part of it. The real length of a line
      # that goes down by `rise` along 8 units is longer than 8.
      [seen] = :boids_boid.perceive(boid(body: @giraffe), [other], %{obstacles: [cloud]})
      long = fn rise -> :math.sqrt(64 + rise * rise) / 8 end
      top = :math.pow(0.3, 1.0 * long.(5.3 - 1.8))
      feet = :math.pow(0.3, (1 - 2 / 5.3 - 4.5 / 8) * 8 / 2 * long.(5.3))
      assert feet > top
      assert_in_delta seen.clarity, feet, 1.0e-9
      # A low rock hides a cat from a cat, and not a person from a person.
      rock = obstacle(:rock, {4, 0}, 1, %{blocked: true, top: 1.0})
      assert :boids_boid.perceive(boid(body: @person), [other], %{obstacles: [rock]}) == [other]
      cat = bodied({0, 0}, {8, 0}, @cat, id: :cat)
      assert :boids_boid.perceive(boid(body: @cat), [cat], %{obstacles: [rock]}) == []
      # The cat sees the top of a person just behind the rock, and not of a person far behind it.
      assert :boids_boid.perceive(boid(body: @cat), [other], %{obstacles: [rock]}) == []
      just = bodied({0, 0}, {5.5, 0}, @person, id: :just)
      assert :boids_boid.perceive(boid(body: @cat), [just], %{obstacles: [rock]}) == [just]
    end

    test "a neighbor at the same place on the map is over the boid, or below it" do
      # Water from the bed (0) to the surface (12): one cell of it removes a half of the sight.
      sea = :boids_grid.from_rows(["~~~~"], %{terrains: %{?~ => %{opacity: 0.5, bottom: 0.0, top: 12.0}}})
      grids = %{grids: %{sea: sea}}
      fish = boid(pos: {1.5, 0.5}, grid: :sea, body: %{radius: 0.1, bottom: 8.9, top: 9.0})
      # A boat on the surface: the line goes up 3 through the water.
      boat = bodied({1.5, 0.5}, {1.5, 0.5}, %{radius: 0.3, bottom: 12.0, top: 13.0}, id: :boat)
      assert [seen] = :boids_boid.perceive(fish, [boat], grids)
      assert_in_delta seen.clarity, :math.pow(0.5, 3), 1.0e-9
      # A person in the boat looks down 3.9 to the fish: 3 through the water.
      person = boid(pos: {1.5, 0.5}, grid: :sea, body: %{radius: 0.3, bottom: 12.0, top: 13.0, eye: 12.9})
      below = bodied({1.5, 0.5}, {1.5, 0.5}, %{radius: 0.1, bottom: 8.9, top: 9.0}, id: :below)
      assert [down] = :boids_boid.perceive(person, [below], grids)
      assert_in_delta down.clarity, :math.pow(0.5, 3), 1.0e-9
      # A fish at the same height is at the same place: nothing is between the two.
      assert :boids_boid.perceive(fish, [below], grids) == [below]
      # With no heights, a neighbor at the same place in a fog is clear.
      fog = :boids_grid.from_rows(["ffff"], %{terrains: %{?f => %{opacity: 0.5}}})
      twin = neighbor({1.5, 0.5}, {1.5, 0.5}, nil, %{id: :twin})
      assert :boids_boid.perceive(boid(pos: {1.5, 0.5}, grid: :fog), [twin], %{grids: %{fog: fog}}) == [twin]
    end

    test "a step with no body has lines on the ground" do
      door = land(["....................", "....w.........d.....", "...................."])
      me = boid(pos: {12.5, 1.5}, grid: :land)
      behind = neighbor({12.5, 1.5}, {15.5, 1.5}, nil, %{id: :behind})
      wall = neighbor({12.5, 1.5}, {3.5, 1.5}, nil, %{id: :wall})
      # A point on the ground looks below the door, and not through the low wall.
      assert ids(:boids_boid.perceive(me, [behind, wall], %{grids: %{land: door}})) == [:behind]
      # A cloud above the ground does not dim a line on the ground.
      cloud = obstacle(:cloud, {14, 0}, 1, %{opacity: 0.7, bottom: 2.0, top: 5.0})
      other = neighbor({12, 0}, {16, 0}, nil, %{id: :other})
      assert :boids_boid.perceive(boid(pos: {12, 0}), [other], %{obstacles: [cloud]}) == [other]
      fog = obstacle(:fog, {14, 0}, 1, %{opacity: 0.7, top: 5.0})
      assert [%{clarity: clarity}] = :boids_boid.perceive(boid(pos: {12, 0}), [other], %{obstacles: [fog]})
      assert_in_delta clarity, 0.3, 1.0e-9
    end

    test "a boid in a cell that stops it looks from the nearest place, with its heights" do
      grids = %{grids: %{land: road()}}
      # A giraffe in the cell of the bridge: its eye goes to a side of the cell.
      giraffe = boid(pos: {7.9, 1.5}, grid: :land, body: @giraffe)
      other = bodied({7.9, 1.5}, {9.5, 1.5}, @person, id: :other)
      screen = bodied({7.9, 1.5}, {8.7, 1.5}, %{radius: 0.3, opacity: 1.0, top: 6.0}, id: :screen)
      assert ids(:boids_boid.perceive(giraffe, [other], grids)) == [:other]
      assert ids(:boids_boid.perceive(giraffe, [screen, other], grids)) == [:screen]
      # A person in that cell is at a walkable place: the eye stays there.
      person = boid(pos: {7.9, 1.5}, grid: :land, body: @person)
      assert ids(:boids_boid.perceive(person, [other], grids)) == [:other]
    end

    test "in three dimensions, the heights have no effect on the sight" do
      me = boid(pos: {0, 0, 0}, body: @person)
      giraffe = bodied({0, 0, 0}, {4, 0, 0}, @giraffe, id: :giraffe)
      cat = bodied({0, 0, 0}, {8, 0, 0}, @cat, id: :cat)
      assert ids(:boids_boid.perceive(me, [giraffe, cat])) == [:giraffe]
      cloud = obstacle(:cloud, {4, 0, 0}, 1, %{opacity: 0.7, bottom: 2.0, top: 5.0})
      assert [%{clarity: clarity}] = :boids_boid.perceive(me, [cat], %{obstacles: [cloud]})
      assert_in_delta clarity, 0.3, 1.0e-9
    end
  end

  describe "a world with heights" do
    test "the boids of a world walk and see with their heights" do
      world =
        world(bounds: {{0, 0}, {20, 3}}, defaults: %{tick: :manual, grid: :land, perception: 30, rules: []})

      :ok =
        :boids.set_grid(
          world,
          :land,
          land(["....................", "....w.........d.....", "...................."])
        )

      {:ok, :person} =
        :boids.add(world, id: :person, pos: {2.5, 1.5}, vel: {2, 0}, max_speed: 2, body: @person)

      {:ok, :giraffe} = :boids.add(world, id: :giraffe, pos: {1.0, 1.5}, body: @giraffe)
      {:ok, :bird} = :boids.add(world, id: :bird, pos: {2.5, 0.5}, vel: {2, 0}, max_speed: 2, body: @bird)
      {:ok, :other} = :boids.add(world, id: :other, pos: {6.5, 1.5}, body: @person)
      {:ok, space, me} = :boids.join(world, id: :me, pos: {2.5, 2.5}, body: @person)
      # The person and the giraffe look across the wall.
      {:ok, person} = :boids.boid(world, :person)
      {:ok, giraffe} = :boids.boid(world, :giraffe)
      refute :other in ids(:boids.sense(space, person))
      assert :other in ids(:boids.sense(space, giraffe))
      # The person stops at the wall, and the bird flies on.
      for _ <- 1..10, do: :ok = :boids.step(world, 0.2)
      {:ok, %{pos: {x, 1.5}}} = :boids.lookup(world, :person)
      assert_in_delta x, 4.0, 1.0e-5
      {:ok, %{pos: {flown, 0.5}}} = :boids.lookup(world, :bird)
      assert_in_delta flown, 6.5, 1.0e-9
      # populate/3 puts a boid only where its heights permit.
      {:ok, ids} = :boids.populate(world, 30, %{body: @bird})
      assert length(ids) == 30
      :boids.leave(space, me)
    end
  end
end
