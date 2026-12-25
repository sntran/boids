defmodule BoidsBodyTest do
  # A body: a circle with a terrain. The functions of boids_body, and
  # the obstacles with a terrain in the step of a boid and in a world.
  use ExUnit.Case, async: true
  use ExUnitProperties
  import Boids.Helpers

  @gap 1.0e-6

  defp boid(opts \\ %{}),
    do: :boids_boid.new(Map.merge(%{id: :me, pos: {0, 0}, rules: []}, Map.new(opts)))

  defp obstacle(id, pos, radius, terrain),
    do: %{id: id, pos: pos, radius: radius, terrain: :boids_body.terrain(terrain)}

  defp rock(pos, radius, more \\ %{}),
    do: obstacle(:rock, pos, radius, Map.merge(%{blocked: true}, Map.new(more)))

  defp step(boid, obstacles, dt \\ 1.0, more \\ %{}) do
    :boids_boid.step(boid, [], Map.merge(%{obstacles: obstacles}, more), dt)
  end

  defp near(pos, others) do
    Enum.sort_by(for({id, other} <- others, do: neighbor(pos, other, nil, %{id: id})), & &1.dist)
  end

  defp ids(seen), do: Enum.map(seen, & &1.id)

  defp world(opts) do
    {:ok, world} = :boids.start_world(opts)
    on_exit(fn -> :boids.stop_world(world) end)
    world
  end

  describe "terrain/1" do
    test "gives a terrain with all its keys" do
      assert :boids_body.terrain(%{}) ==
               %{
                 blocked: false,
                 opacity: 0.0,
                 speed: 1.0,
                 traction: 1.0,
                 cost: 1.0,
                 data: :undefined,
                 bottom: 0.0,
                 top: :infinity
               }

      assert :boids_body.terrain(blocked: true) ==
               %{
                 blocked: true,
                 opacity: 1.0,
                 speed: 1.0,
                 traction: 1.0,
                 cost: :infinity,
                 data: :undefined,
                 bottom: 0.0,
                 top: :infinity
               }

      assert %{blocked: false, opacity: 0.7, data: :smoke} =
               :boids_body.terrain(%{opacity: 0.7, data: :smoke})

      assert %{speed: 0.5, traction: 0.1, cost: 2.0} = :boids_body.terrain(%{speed: 0.5, traction: 0.1})
    end

    test "keeps the key grid: the land of the body" do
      assert %{blocked: true, grid: :land} = :boids_body.terrain(%{blocked: true, grid: :land})
      assert %{grid: {:floor, 2}} = :boids_body.terrain(grid: {:floor, 2})
      refute is_map_key(:boids_body.terrain(%{blocked: true}), :grid)
    end

    test "the terrain of a cell is a good terrain for a body" do
      grid = :boids_grid.from_rows(["m#"], terrains: %{?m => %{speed: 0.5, data: :mud}})
      mud = :boids_grid.terrain(grid, {0, 0})
      assert :boids_body.terrain(mud) == mud
      wall = :boids_grid.terrain(grid, {1, 0})
      assert :boids_body.terrain(wall) == wall
    end

    test "a bad terrain is an error" do
      grid = :boids_grid.new(size: {2, 2})

      for bad <- [
            %{blocked: :yes},
            %{opacity: 2},
            %{speed: 0},
            %{traction: -1},
            %{height: 2},
            %{grid: :none},
            %{grid: grid},
            %{grid: fn _ -> true end},
            [:blocked],
            :rock
          ] do
        assert catch_error(:boids_body.terrain(bad)) == :badarg
      end
    end
  end

  describe "boids_grid:terrain/1" do
    test "gives a terrain with its defaults, and refuses a bad terrain" do
      assert :boids_grid.terrain(%{}) ==
               %{
                 blocked: false,
                 opacity: 0.0,
                 speed: 1.0,
                 traction: 1.0,
                 cost: 1.0,
                 data: :undefined,
                 bottom: 0.0,
                 top: :infinity
               }

      assert %{blocked: true, opacity: +0.0, cost: :infinity} = :boids_grid.terrain(blocked: true, opacity: 0)
      assert catch_error(:boids_grid.terrain(%{grid: :land})) == :badarg
      assert catch_error(:boids_grid.terrain(:wall)) == :badarg
    end

    # The example of the function.
    test "the example of the docs" do
      assert %{blocked: true, opacity: 1.0, cost: :infinity} = :boids_grid.terrain(%{blocked: true})
      assert %{blocked: false, speed: 0.5, cost: 2.0} = :boids_grid.terrain(%{speed: 0.5})
    end
  end

  describe "hit/3" do
    test "a line that touches no circle has no contact" do
      assert :boids_body.hit({0, 0}, {10, 0}, []) == :none
      # Beside the circle, before the circle, and away from it.
      assert :boids_body.hit({0, 0}, {10, 0}, [{{5, 3}, 2}]) == :none
      assert :boids_body.hit({0, 0}, {2, 0}, [{{5, 0}, 2}]) == :none
      assert :boids_body.hit({0, 0}, {-10, 0}, [{{5, 0}, 2}]) == :none
      # A line that only touches the circle, and a line with no length.
      assert :boids_body.hit({0, 2}, {10, 2}, [{{5, 0}, 2}]) == :none
      assert :boids_body.hit({0, 0}, {0, 0}, [{{5, 0}, 2}]) == :none
      # A circle with the radius 0 stops no line.
      assert :boids_body.hit({0, 0}, {10, 0}, [{{5, 0}, 0}]) == :none
    end

    test "gives the contact at the edge, and the direction into the circle" do
      assert {at, normal} = :boids_body.hit({0, 0}, {10, 0}, [{{5, 0}, 2}])
      assert_vec(at, {3 - 2 * @gap, 0.0})
      assert_vec(normal, {1.0, 0.0})
      # The contact is out of the circle.
      assert :boids_vec.dist(at, {5, 0}) > 2

      # A line that does not go to the center: the normal is to the center.
      assert {{x, y}, normal} = :boids_body.hit({0, 1}, {10, 1}, [{{5, 0}, 2}])
      assert_in_delta x, 5 - :math.sqrt(3), 1.0e-5
      assert_in_delta y, 1.0, 1.0e-5
      assert_vec(normal, {:math.sqrt(3) / 2, -0.5}, 1.0e-6)
    end

    test "a line that starts on the edge has its contact there" do
      assert {at, normal} = :boids_body.hit({3, 0}, {10, 0}, [{{5, 0}, 2}])
      assert_vec(at, {3 - 2 * @gap, 0.0})
      assert_vec(normal, {1.0, 0.0})
      # Along the edge, and away from it, the line is free.
      assert :boids_body.hit({3, 0}, {3, 5}, [{{5, 0}, 2}]) == :none
      assert :boids_body.hit({3, 0}, {0, 0}, [{{5, 0}, 2}]) == :none
    end

    test "the first circle of the line gives the contact, in each order of the list" do
      near = {{5, 0}, 1}
      far = {{8, 0}, 2}

      for circles <- [[near, far], [far, near]] do
        assert {at, _normal} = :boids_body.hit({0, 0}, {10, 0}, circles)
        assert_vec(at, {4 - @gap, 0.0})
      end
    end

    test "a line that starts in a circle gives the nearest place of its edge" do
      assert {:inside, place} = :boids_body.hit({4, 0}, {10, 0}, [{{5, 0}, 2}])
      assert_vec(place, {3 - 2 * @gap, 0.0})
      assert {:inside, place} = :boids_body.hit({5, 1}, {5, 1}, [{{5, 0}, 2}])
      assert_vec(place, {5.0, 2 + 2 * @gap})
      # At the center: the side where the line comes from, or along x.
      assert {:inside, place} = :boids_body.hit({5, 0}, {5, 3}, [{{5, 0}, 2}])
      assert_vec(place, {5.0, -2 - 2 * @gap})
      assert {:inside, place} = :boids_body.hit({5, 0}, {5, 0}, [{{5, 0}, 2}])
      assert_vec(place, {7 + 2 * @gap, 0.0})
    end

    test "a sphere stops a line with three numbers" do
      assert {at, normal} = :boids_body.hit({0, 0, 0}, {0, 0, 10}, [{{0, 0, 5}, 2}])
      assert_vec(at, {0.0, 0.0, 3 - 2 * @gap})
      assert_vec(normal, {0.0, 0.0, 1.0})
      assert {:inside, place} = :boids_body.hit({0, 0, 5}, {0, 0, 5}, [{{0, 0, 5}, 2}])
      assert_vec(place, {2 + 2 * @gap, 0.0, 5.0})
    end

    property "a contact is on the line, out of the circles, and no nearer contact is possible" do
      check all(
              from <- vec(2, 20.0),
              to <- vec(2, 20.0),
              circles <- list_of(tuple({vec(2, 20.0), float(min: 0.1, max: 6.0)}), max_length: 4)
            ) do
        outside? = fn point -> Enum.all?(circles, fn {c, r} -> :boids_vec.dist(point, c) >= r end) end

        case :boids_body.hit(from, to, circles) do
          :none ->
            # The line is free: its points are out of the circles.
            assert Enum.all?(0..20, fn n -> outside?.(:boids_vec.lerp(from, to, n / 20)) end)

          {:inside, place} ->
            refute outside?.(from)
            {center, radius} = Enum.find(circles, fn {c, r} -> :boids_vec.dist(from, c) < r end)
            assert_in_delta :boids_vec.dist(place, center), radius, radius * 1.0e-5

          {at, normal} ->
            assert outside?.(at)
            assert_in_delta :boids_vec.norm(normal), 1.0, 1.0e-9
            # The points of the line before the contact are out of the circles.
            assert Enum.all?(0..20, fn n -> outside?.(:boids_vec.lerp(from, at, n / 20 * 0.999)) end)
        end
      end
    end
  end

  describe "clarity/3" do
    test "a line through no circle is clear" do
      assert :boids_body.clarity({0, 0}, {10, 0}, []) == 1.0
      assert :boids_body.clarity({0, 0}, {10, 0}, [{{5, 5}, 2, 0.7}]) == 1.0
      assert :boids_body.clarity({0, 0}, {2, 0}, [{{5, 0}, 2, 1.0}]) == 1.0
      # A line that only touches a rock, and a line with no length.
      assert :boids_body.clarity({0, 2}, {10, 2}, [{{5, 0}, 2, 1.0}]) == 1.0
      assert :boids_body.clarity({5, 0}, {5, 0}, [{{5, 0}, 2, 1.0}]) == 1.0
    end

    test "a line through the center keeps 1 - opacity, and a shorter line keeps more" do
      smoke = [{{5, 0}, 2, 0.7}]
      assert_in_delta :boids_body.clarity({0, 0}, {10, 0}, smoke), 0.3, 1.0e-9
      # A line at half of the radius from the center: sqrt(3) / 2 of the diameter.
      assert_in_delta :boids_body.clarity({0, 1}, {10, 1}, smoke), :math.pow(0.3, :math.sqrt(3) / 2), 1.0e-9
      # A line that starts at the center, and one that ends there: half of the diameter.
      assert_in_delta :boids_body.clarity({5, 0}, {10, 0}, smoke), :math.pow(0.3, 0.5), 1.0e-9
      assert_in_delta :boids_body.clarity({0, 0}, {5, 0}, smoke), :math.pow(0.3, 0.5), 1.0e-9
      # A short line in the smoke: a quarter of the diameter.
      assert_in_delta :boids_body.clarity({4.5, 0}, {5.5, 0}, smoke), :math.pow(0.3, 0.25), 1.0e-9
    end

    test "a rock hides: a line into it has no clarity" do
      assert :boids_body.clarity({0, 0}, {10, 0}, [{{5, 0}, 2, 1.0}]) == 0.0
      assert :boids_body.clarity({0, 1.9}, {10, 1.9}, [{{5, 0}, 2, 1}]) == 0.0
      # The circles after a rock change nothing.
      assert :boids_body.clarity({0, 0}, {10, 0}, [{{3, 0}, 1, 1.0}, {{7, 0}, 1, 0.5}]) == 0.0
    end

    test "the parts of two circles are multiplied" do
      veils = [{{3, 0}, 1, 0.5}, {{7, 0}, 1, 0.2}]
      assert_in_delta :boids_body.clarity({0, 0}, {10, 0}, veils), 0.5 * 0.8, 1.0e-9
    end

    test "a sphere dims a line with three numbers" do
      assert_in_delta :boids_body.clarity({0, 0, 0}, {0, 0, 10}, [{{0, 0, 5}, 2, 0.7}]), 0.3, 1.0e-9
    end

    property "the clarity is from 0 to 1, and the same in the two directions" do
      check all(
              from <- vec(2, 20.0),
              to <- vec(2, 20.0),
              veils <-
                list_of(tuple({vec(2, 20.0), float(min: 0.1, max: 6.0), float(min: 0.0, max: 1.0)}),
                  max_length: 4
                )
            ) do
        clarity = :boids_body.clarity(from, to, veils)
        assert clarity >= 0.0 and clarity <= 1.0
        assert_in_delta clarity, :boids_body.clarity(to, from, Enum.reverse(veils)), 1.0e-9
      end
    end
  end

  describe "free/2" do
    test "gives the least distance to the edge of a circle" do
      assert :boids_body.free({0, 0}, []) == :infinity
      assert :boids_body.free({0, 0}, [{{5, 0}, 2}]) == 3.0
      assert :boids_body.free({0, 0}, [{{5, 0}, 2, 0.5}, {{0, 4}, 3, 1.0}]) == 1.0
      # In a circle, and on its edge.
      assert :boids_body.free({4, 0}, [{{5, 0}, 2}]) == 0.0
      assert :boids_body.free({3, 0}, [{{5, 0}, 2}]) == 0.0
    end
  end

  describe "ground/2" do
    test "gives the speed and the traction of the obstacles that have the position" do
      mud = obstacle(:mud, {5, 0}, 2, %{speed: 0.5})
      ice = obstacle(:ice, {6, 0}, 2, %{traction: 0.1, speed: 1.5})
      assert :boids_body.ground({0, 0}, []) == {1.0, 1.0}
      assert :boids_body.ground({0, 0}, [mud, ice]) == {1.0, 1.0}
      assert :boids_body.ground({3.5, 0}, [mud, ice]) == {0.5, 1.0}
      assert :boids_body.ground({5.5, 0}, [mud, ice]) == {0.75, 0.1}
      # The edge of a circle is out of it.
      assert :boids_body.ground({3, 0}, [mud]) == {1.0, 1.0}
    end
  end

  # The example of the module boids_body.
  test "the example of the docs" do
    rock = :boids_body.terrain(%{blocked: true})
    assert %{blocked: true, opacity: 1.0} = rock
    assert {{x, y}, {1.0, +0.0}} = :boids_body.hit({0.0, 0.0}, {10.0, 0.0}, [{{5.0, 0.0}, 2.0}])
    assert x < 3.0 and x > 2.99 and y == 0.0
    assert abs(:boids_body.clarity({0.0, 0.0}, {10.0, 0.0}, [{{5.0, 0.0}, 2.0, 0.7}]) - 0.3) < 1.0e-9
  end

  describe "the walk: a blocked obstacle" do
    test "stops a boid at its edge, and the velocity loses its part into it" do
      moved = step(boid(vel: {10, 0}), [rock({5, 0}, 2)])
      assert_vec(moved.pos, {3 - 2 * @gap, 0.0})
      assert_vec(moved.vel, {0.0, 0.0})
      assert :boids_vec.dist(moved.pos, {5, 0}) > 2
    end

    test "a boid slides along the round edge" do
      # The contact is at 30 degrees from the line of the centers.
      moved = step(boid(pos: {0, 1}, vel: {10, 0}), [rock({5, 0}, 2)])
      {x, y} = moved.pos
      assert y > 1.0 and x > 5 - :math.sqrt(3)
      assert :boids_vec.dist(moved.pos, {5, 0}) > 2
      # The velocity is along the edge: it has no part into the circle.
      {vx, vy} = moved.vel
      assert_in_delta vx * :math.sqrt(3) / 2 + vy * -0.5, 0.0, 1.0e-4
      assert_in_delta :boids_vec.norm(moved.vel), 5.0, 1.0e-4
    end

    test "an obstacle that is not blocked, or that has no terrain, stops no boid" do
      for obstacles <- [
            [obstacle(:smoke, {5, 0}, 2, %{opacity: 0.7})],
            [%{id: :rock, pos: {5, 0}, radius: 2}],
            []
          ] do
        assert step(boid(vel: {10, 0}), obstacles).pos == {10.0, 0.0}
      end
    end

    test "a boid in a blocked obstacle goes to the nearest place of its edge, and moves from there" do
      moved = step(boid(pos: {4, 0}, vel: {0, 1}), [rock({5, 0}, 2)])
      assert_vec(moved.pos, {3 - 2 * @gap, 1.0})
      # With no velocity, it only goes out.
      out = step(boid(pos: {5, 1}), [rock({5, 0}, 2)])
      assert_vec(out.pos, {5.0, 2 + 2 * @gap})
    end

    test "a sphere stops a boid with three numbers" do
      moved = step(boid(pos: {0, 0, 0}, vel: {0, 0, 10}), [rock({0, 0, 5}, 2)])
      assert_vec(moved.pos, {0.0, 0.0, 3 - 2 * @gap})
      # An obstacle with a center of another size is not there.
      assert step(boid(pos: {0, 0, 0}, vel: {0, 0, 10}), [rock({0, 5}, 2)]).pos == {0.0, 0.0, 10.0}
    end

    test "with wrap, an obstacle stops a boid across a side of the box" do
      wrap = %{wrap: true, bounds: {{0, 0}, {100, 100}}}
      moved = step(boid(pos: {95, 50}, vel: {10, 0}), [rock({3, 50}, 2)], 1.0, wrap)
      # The boid sees the rock at {103, 50}: the contact is at 101, which is 1 in the box.
      assert_vec(moved.pos, {1 - 2 * @gap, 50.0})
    end

    test "with a grid, the first of a wall and an obstacle stops the boid" do
      wall = :boids_grid.new(size: {20, 20}, blocked: for(j <- 0..19, do: {10, j}))
      grids = %{grids: %{land: wall}}
      walker = boid(pos: {0.5, 5.5}, vel: {20, 0}, max_speed: 20, grid: :land)
      # The rock is before the wall.
      at_rock = step(walker, [rock({5.5, 5.5}, 2)], 1.0, grids)
      assert_vec(at_rock.pos, {3.5 - 2 * @gap, 5.5})
      # The rock is behind the wall: the wall stops the boid.
      at_wall = step(walker, [rock({15.5, 5.5}, 2)], 1.0, grids)
      assert_in_delta elem(at_wall.pos, 0), 10.0, 1.0e-5
      # With no rock on the line, the wall stops the boid too.
      assert_in_delta elem(step(walker, [rock({5.5, 15.5}, 2)], 1.0, grids).pos, 0), 10.0, 1.0e-5
    end

    test "a boid in a blocked cell goes out of it, also with an obstacle near" do
      wall = :boids_grid.new(size: {20, 20}, blocked: for(j <- 0..19, do: {10, j}))
      moved = step(boid(pos: {10.2, 5.5}, grid: :land), [rock({5.5, 15.5}, 2)], 1.0, %{grids: %{land: wall}})
      assert_in_delta elem(moved.pos, 0), 10.0, 1.0e-5
      assert :boids_grid.walkable(wall, moved.pos)
    end

    test "a blocked obstacle does not push a boid into a blocked cell, or across a wall" do
      wall = :boids_grid.new(size: {20, 20}, blocked: for(j <- 0..19, do: {10, j}))
      grids = %{grids: %{land: wall}}
      # The nearest place out of the first rock is in the wall. For the
      # second rock, it is in the open cell after the wall.
      for radius <- [2.0, 4.0], vel <- [{0, 0}, {0, 1}, {5, 1}] do
        moved = step(boid(pos: {9.5, 5.5}, vel: vel, grid: :land), [rock({8.0, 5.5}, radius)], 1.0, grids)
        assert :boids_grid.walkable(wall, moved.pos)
        assert elem(moved.pos, 0) < 10.0
      end

      # With the wall farther away, the boid goes out of the rock.
      out = step(boid(pos: {9.0, 5.5}, grid: :land), [rock({8.0, 5.5}, 1.5)], 1.0, grids)
      assert_in_delta elem(out.pos, 0), 9.5, 1.0e-5
      assert :boids_vec.dist(out.pos, {8.0, 5.5}) > 1.5
    end

    test "a contact with a rock beside a wall is not in the wall" do
      wall = :boids_grid.new(size: {20, 20}, blocked: for(j <- 0..19, do: {10, j}))
      # The boid slides along the rock to the wall. Its place at the edge
      # of the rock, a very short distance out of it, is in the wall.
      slider = boid(pos: {9.5, 2.0}, vel: {0, 10}, max_speed: 20, grid: :land)
      moved = step(slider, [rock({6.0, 8.0}, 5.0)], 1.0, %{grids: %{land: wall}})
      assert :boids_grid.walkable(wall, moved.pos)
      assert :boids_vec.dist(moved.pos, {6.0, 8.0}) >= 5.0
    end

    test "in a grid with no open cell, only the obstacles limit a boid" do
      full = :boids_grid.new(size: {2, 2}, blocked: [{0, 0}, {1, 0}, {0, 1}, {1, 1}])
      grids = %{grids: %{land: full}}
      walker = boid(pos: {0.5, 0.5}, vel: {10, 0}, grid: :land)
      assert step(walker, [obstacle(:mud, {50, 50}, 1, %{speed: 0.5})], 1.0, grids).pos == {10.5, 0.5}
      assert_vec(step(walker, [rock({5.5, 0.5}, 2)], 1.0, grids).pos, {3.5 - 2 * @gap, 0.5})
    end

    test "an obstacle on another land stops no boid" do
      on_land = rock({5, 0}, 2, grid: :land)
      assert step(boid(vel: {10, 0}), [on_land]).pos == {10.0, 0.0}
      assert step(boid(vel: {10, 0}, grid: :sea), [on_land]).pos == {10.0, 0.0}
      assert_vec(step(boid(vel: {10, 0}, grid: :land), [on_land]).pos, {3 - 2 * @gap, 0.0})
    end

    property "a boid that starts out of the obstacles is out of them after a step" do
      check all(
              pos <- vec(2, 20.0),
              vel <- vec(2, 30.0),
              dt <- float(min: 0.01, max: 1.0),
              circles <- list_of(tuple({vec(2, 20.0), float(min: 0.1, max: 6.0)}), max_length: 4)
            ) do
        outside? = fn point -> Enum.all?(circles, fn {c, r} -> :boids_vec.dist(point, c) >= r end) end
        obstacles = for {{c, r}, n} <- Enum.with_index(circles), do: obstacle(n, c, r, %{blocked: true})

        if outside?.(pos) do
          moved = step(boid(pos: pos, vel: vel, max_speed: 50.0), obstacles, dt)
          assert outside?.(moved.pos)
        end
      end
    end

    property "a boid in an open cell is in an open cell after a step, also in a blocked obstacle" do
      check all(
              shape <- member_of([:square, {:hex, :pointy, :odd}, {:hex, :flat, :even}]),
              blocked <- list_of(tuple({integer(0..7), integer(0..7)}), max_length: 25),
              pos <- tuple({float(min: 0.0, max: 7.0), float(min: 0.0, max: 7.0)}),
              vel <- vec(2, 10.0),
              circles <- list_of(tuple({vec(2, 8.0), float(min: 0.1, max: 4.0)}), max_length: 4)
            ) do
        grid = :boids_grid.new(size: {8, 8}, shape: shape, blocked: Enum.uniq(blocked))
        obstacles = for {{c, r}, n} <- Enum.with_index(circles), do: obstacle(n, c, r, %{blocked: true})

        if :boids_grid.walkable(grid, pos) do
          moved =
            step(boid(pos: pos, vel: vel, max_speed: 50.0, grid: :land), obstacles, 0.5, %{
              grids: %{land: grid}
            })

          assert :boids_grid.walkable(grid, moved.pos)
        end
      end
    end
  end

  describe "the ground: the speed and the traction of an obstacle" do
    test "change the movement of a boid in its circle" do
      mud = obstacle(:mud, {0, 0}, 3, %{speed: 0.5})
      assert step(boid(vel: {10, 0}), [mud], 0.1).vel == {5.0, 0.0}
      # A boid out of the circle keeps its speed.
      assert step(boid(pos: {5, 0}, vel: {10, 0}), [mud], 0.1).vel == {10.0, 0.0}

      ice = obstacle(:ice, {0, 0}, 3, %{traction: 0.1})
      seek = [{:seek, 1.0, %{target: {0, 100}}}]
      on_ice = step(boid(vel: {10, 0}, rules: seek), [ice], 0.1)
      free = step(boid(vel: {10, 0}, rules: seek), [], 0.1)
      assert_in_delta elem(on_ice.vel, 1), elem(free.vel, 1) * 0.1, 1.0e-9
    end

    test "multiply the ground of the cell of the boid" do
      land = :boids_grid.from_rows(["mm"], terrains: %{?m => %{speed: 0.5, traction: 0.5}}, cell_size: 10.0)
      mud = obstacle(:mud, {5, 5}, 3, %{speed: 0.5, traction: 0.2})
      walker = boid(pos: {5, 5}, vel: {10, 0}, grid: :land, rules: [{:seek, 1.0, %{target: {5, 100}}}])
      moved = step(walker, [mud], 0.1, %{grids: %{land: land}})
      assert_in_delta :boids_vec.norm(moved.vel), 2.5, 1.0e-9
      alone = step(walker, [], 0.1, %{grids: %{land: land}})
      assert_in_delta :boids_vec.norm(alone.vel), 5.0, 1.0e-9
    end

    test "an obstacle on another land changes nothing" do
      mud = obstacle(:mud, {0, 0}, 3, %{speed: 0.5, grid: :land})
      assert step(boid(vel: {10, 0}), [mud], 0.1).vel == {10.0, 0.0}
      assert step(boid(vel: {10, 0}, grid: :land), [mud], 0.1).vel == {5.0, 0.0}
    end
  end

  describe "the sight: an obstacle with an opacity" do
    test "a rock hides the boids behind it" do
      near = near({0, 0}, front: {2, 0}, behind: {9, 0}, beside: {9, 6})
      seen = :boids_boid.perceive(boid(), near, %{obstacles: [rock({5, 0}, 2)]})
      assert ids(seen) == [:front, :beside]
      refute Enum.any?(seen, &is_map_key(&1, :clarity))
    end

    test "smoke dims the sight: a boid sees a neighbor to the distance perception * clarity" do
      smoke = obstacle(:smoke, {5, 0}, 2, %{opacity: 0.7})
      near = near({0, 0}, front: {2, 0}, behind: {2.9, 0}, far: {9, 0})
      # The line to the neighbor at 9 keeps 0.3: with the perception 10, it sees to 3.
      assert ids(:boids_boid.perceive(boid(), near, %{obstacles: [smoke]})) == [:front, :behind]
      # With the perception 40, it sees to 12.
      seen = :boids_boid.perceive(boid(perception: 40), near, %{obstacles: [smoke]})
      assert ids(seen) == [:front, :behind, :far]
      assert_in_delta List.last(seen).clarity, 0.3, 1.0e-9
    end

    test "a boid in the smoke sees a near neighbor, and not a far one" do
      smoke = obstacle(:smoke, {0, 0}, 4, %{opacity: 0.9})
      near = near({0, 0}, close: {1, 0}, far: {3.9, 0})
      seen = :boids_boid.perceive(boid(), near, %{obstacles: [smoke]})
      assert ids(seen) == [:close]
      # One unit of 8 in the smoke.
      assert_in_delta hd(seen).clarity, :math.pow(0.1, 1 / 8), 1.0e-9
    end

    test "an obstacle that is clear, that has no terrain, or that is on another land hides nothing" do
      near = near({0, 0}, behind: {9, 0})

      for obstacles <- [
            [rock({5, 0}, 2, opacity: 0.0)],
            [%{id: :rock, pos: {5, 0}, radius: 2}],
            [rock({5, 0}, 2, grid: :land)],
            [rock({5, 0}, 0)]
          ] do
        assert ids(:boids_boid.perceive(boid(), near, %{obstacles: obstacles})) == [:behind]
      end

      assert :boids_boid.perceive(boid(grid: :land), near, %{obstacles: [rock({5, 0}, 2, grid: :land)]}) == []
    end

    test "with a grid, the cells and the obstacles dim the same line" do
      lake = :boids_grid.from_rows(["..~~~~...."], terrains: %{?~ => %{blocked: true, opacity: 0.2}})
      eye = boid(pos: {0.5, 0.5}, grid: :land, perception: 100)
      near = near({0.5, 0.5}, across: {9.5, 0.5})
      smoke = obstacle(:smoke, {8, 0.5}, 0.5, %{opacity: 0.5})
      seen = :boids_boid.perceive(eye, near, %{grids: %{land: lake}, obstacles: [smoke]})
      assert_in_delta hd(seen).clarity, :math.pow(0.8, 4) * 0.5, 1.0e-9
      # A wall on the line hides: the obstacles change nothing.
      wall = :boids_grid.from_rows(["..#......."], %{})
      assert :boids_boid.perceive(eye, near, %{grids: %{land: wall}, obstacles: [smoke]}) == []
      # A neighbor nearer than the wall and the smoke needs no line.
      close = near({0.5, 0.5}, close: {1.2, 0.5})
      assert ids(:boids_boid.perceive(eye, close, %{grids: %{land: wall}, obstacles: [smoke]})) == [:close]
    end

    test "with wrap, an obstacle hides a boid across a side of the box" do
      wrap = %{wrap: true, bounds: {{0, 0}, {100, 100}}}
      me = boid(pos: {95, 50})
      # The neighbor is at {8, 50}: 13 from the boid, across the side.
      across = [neighbor({95, 50}, {108, 50}, nil, %{id: :across})]
      assert :boids_boid.perceive(me, across, Map.put(wrap, :obstacles, [rock({3, 50}, 2)])) == []

      assert ids(:boids_boid.perceive(me, across, Map.put(wrap, :obstacles, [rock({50, 50}, 2)]))) == [
               :across
             ]
    end
  end

  describe "the rule avoid" do
    test "steers around each obstacle that acts on the boid" do
      avoid = [{:avoid, 1.0}]
      seen = fn obstacles -> %{obstacles: obstacles, dt: 0.1} end
      mover = boid(vel: {5, 0}, rules: avoid)
      zero = {0.0, 0.0}
      plain = %{id: :rock, pos: {4, 0.5}, radius: 2}
      assert elem(:boids_boid.force(mover, [], seen.([plain])), 0) != zero
      assert elem(:boids_boid.force(mover, [], seen.([rock({4, 0.5}, 2)])), 0) != zero
      # A rock on another land is not in its way.
      assert elem(:boids_boid.force(mover, [], seen.([rock({4, 0.5}, 2, grid: :land)])), 0) == zero
      on_land = boid(vel: {5, 0}, rules: avoid, grid: :land)
      assert elem(:boids_boid.force(on_land, [], seen.([rock({4, 0.5}, 2, grid: :land)])), 0) != zero
    end
  end

  describe "walkable/2" do
    test "is true out of the blocked cells and the blocked obstacles" do
      wall = :boids_grid.from_rows(["..#.."], %{})

      seen = %{
        grids: %{land: wall},
        obstacles: [rock({0.5, 0.5}, 0.3), obstacle(:mud, {3.5, 0.5}, 0.4, %{speed: 0.5})]
      }

      walker = fn pos -> boid(pos: pos, grid: :land) end
      assert :boids_boid.walkable(walker.({1.5, 0.5}), seen)
      assert :boids_boid.walkable(walker.({3.5, 0.5}), seen)
      refute :boids_boid.walkable(walker.({2.5, 0.5}), seen)
      refute :boids_boid.walkable(walker.({0.5, 0.6}), seen)
      # A boid with no grid can be in the cell of the wall.
      assert :boids_boid.walkable(boid(pos: {2.5, 0.5}), seen)
      refute :boids_boid.walkable(boid(pos: {0.5, 0.6}), seen)
      assert :boids_boid.walkable(boid(pos: {2.5, 0.5}), %{})
    end
  end

  describe "the obstacles of a space" do
    test "keep their terrain" do
      space = :boids_space.new(%{})
      :ok = :boids_space.set_obstacle(space, :rock, {5, 5}, 2, %{blocked: true, grid: :land})
      :ok = :boids_space.set_obstacle(space, :stone, {50, 5}, 2)
      rock = %{id: :rock, pos: {5, 5}, radius: 2, terrain: :boids_body.terrain(%{blocked: true, grid: :land})}
      assert :boids_space.obstacles(space) == [rock, %{id: :stone, pos: {50, 5}, radius: 2}]
      assert :boids_space.obstacles(space, {0, 5}, 4) == [rock]
      assert %{obstacles: [^rock]} = :boids_space.env(space, {0, 5}, 4)
      # The terrain changes, and goes.
      :ok = :boids_space.set_obstacle(space, :rock, {5, 5}, 2, opacity: 0.5)
      assert [%{terrain: %{blocked: false, opacity: 0.5}}] = :boids_space.obstacles(space, {0, 5}, 4)
      :ok = :boids_space.set_obstacle(space, :rock, {5, 5}, 2)
      assert :boids_space.obstacles(space, {0, 5}, 4) == [%{id: :rock, pos: {5, 5}, radius: 2}]
      :ok = :boids_space.remove_obstacle(space, :rock)
      assert :boids_space.obstacles(space, {0, 5}, 4) == []
    end

    test "refuse a bad terrain, with no change" do
      space = :boids_space.new(%{})
      :ok = :boids_space.set_obstacle(space, :rock, {5, 5}, 2, %{blocked: true})
      assert catch_error(:boids_space.set_obstacle(space, :rock, {9, 9}, 2, %{blocked: :yes})) == :badarg
      assert catch_error(:boids_space.set_obstacle(space, :rock, {9, 9}, -2, %{blocked: true})) == :badarg
      assert [%{pos: {5, 5}}] = :boids_space.obstacles(space)
    end
  end

  describe "the obstacles of a world" do
    defmodule Looker do
      # A boid that sends what it perceives to the process of its argument.
      @behaviour :gen_boid

      @impl true
      def init({test, options}),
        do: {:ok, Map.merge(%{rules: [], tick: :manual, state: test}, Map.new(options))}

      @impl true
      def handle_sense(seen, %{state: test} = boid) do
        send(test, {:seen, boid.id, seen})
        {:ok, seen, boid}
      end
    end

    test "set_obstacle/5 gives a terrain to an obstacle, and refuses a bad one" do
      world = world([])
      assert :boids.set_obstacle(world, :rock, {5, 5}, 2, %{blocked: true}) == :ok
      assert [%{id: :rock, terrain: %{blocked: true, opacity: 1.0}}] = :boids.obstacles(world)
      assert catch_error(:boids.set_obstacle(world, :rock, {5, 5}, 2, %{blocked: :yes})) == :badarg
      assert catch_error(:boids.set_obstacle(world, :rock, {5, 5}, 2, %{grid: :none})) == :badarg
      # The fact of the world has the terrain.
      assert [{{:obstacle, :rock}, {{5, 5}, 2, %{blocked: true}}, _version}] = :boids_world.facts(world)
      assert :boids.remove_obstacle(world, :rock) == :ok
      assert :boids.obstacles(world) == []
    end

    test "a boid of a world slides around a rock to its target, and does not go into it" do
      world = world([])
      :ok = :boids.set_obstacle(world, :rock, {10, 1}, 3, %{blocked: true})

      {:ok, id} =
        :boids.add(world, pos: {0, 0}, tick: :manual, max_speed: 5, rules: [{:seek, 1.0, %{target: {20, 0}}}])

      nearest =
        for _ <- 1..200, reduce: 100.0 do
          least ->
            :boids.step(world, 0.05)
            {:ok, %{pos: pos}} = :boids.lookup(world, id)
            min(least, :boids_vec.dist(pos, {10, 1}))
        end

      # It touched the rock, and it was never in it.
      assert nearest > 3.0 and nearest < 3.01
      # The rock is between the start and the target: the boid is at the target.
      {:ok, %{pos: pos}} = :boids.lookup(world, id)
      assert :boids_vec.dist(pos, {20, 0}) < 1.0
    end

    test "a boid of a world sees no boid behind a rock, and a door that opens shows it" do
      world = world([])
      {:ok, _} = :gen_boid.start(world, Looker, {self(), id: :me, pos: {0, 0}})
      {:ok, _} = :boids.add(world, id: :other, pos: {8, 0}, tick: :manual, rules: [])
      :ok = :boids.set_obstacle(world, :door, {4, 0}, 1, %{blocked: true})
      :boids.step(world, 0.01)
      assert_receive {:seen, :me, %{neighbors: [], obstacles: [%{id: :door, terrain: %{blocked: true}}]}}
      :ok = :boids.remove_obstacle(world, :door)
      :boids.step(world, 0.01)
      assert_receive {:seen, :me, %{neighbors: [%{id: :other}], obstacles: []}}
    end

    test "sense/2 and plan/3 of a process of yours obey the obstacles" do
      world = world([])
      {:ok, space, me} = :boids.join(world, id: :me, pos: {0, 0}, vel: {10, 0}, rules: [])
      {:ok, _} = :boids.add(world, id: :other, pos: {8, 0}, tick: :manual, rules: [])
      assert [%{id: :other}] = :boids.sense(space, me)
      :ok = :boids.set_obstacle(world, :rock, {4, 0}, 1, %{blocked: true})
      assert :boids.sense(space, me) == []
      moved = :boids.advance(space, me, 1.0)
      assert_vec(moved.pos, {3 - @gap, 0.0})
      :boids.leave(space, moved)
    end

    test "populate/3 puts no boid in a blocked obstacle that acts on it" do
      world = world(bounds: {{0, 0}, {10, 10}})
      # The rock has all the area but its corners.
      :ok = :boids.set_obstacle(world, :rock, {5, 5}, 6.5, %{blocked: true, grid: :land})
      {:ok, _} = :boids.populate(world, 40, tick: :manual, rules: [], grid: :land)
      assert Enum.all?(:boids.snapshot(world), fn %{pos: pos} -> :boids_vec.dist(pos, {5, 5}) >= 6.5 end)
      # A boid of another land can be in it.
      {:ok, _} = :boids.populate(world, 40, tick: :manual, rules: [], group: :birds)
      birds = for %{group: :birds, pos: pos} <- :boids.snapshot(world), do: pos
      assert Enum.any?(birds, fn pos -> :boids_vec.dist(pos, {5, 5}) < 6.5 end)
      # An area with no place out of the rock.
      area = {{4, 4}, {6, 6}}
      assert :boids.populate(world, 1, area: area, grid: :land) == {:error, {:not_walkable, area}}
    end
  end

  # --- The body of a boid -------------------------------------------------

  describe "body/1" do
    test "gives a body with all its keys, as floats" do
      assert :boids_body.body(%{}) == %{
               radius: 0.0,
               opacity: 0.0,
               blocked: false,
               bottom: 0.0,
               top: 0.0,
               legs: 0.0,
               eye: 0.0
             }

      assert :boids_body.body(radius: 2, opacity: 1) === %{
               radius: 2.0,
               opacity: 1.0,
               blocked: false,
               bottom: 0.0,
               top: 0.0,
               legs: 0.0,
               eye: 0.0
             }

      assert :boids_body.body(%{radius: 1.5, blocked: true}) == %{
               radius: 1.5,
               opacity: 0.0,
               blocked: true,
               bottom: 0.0,
               top: 0.0,
               legs: 0.0,
               eye: 0.0
             }

      assert :boids_body.body(%{opacity: -0.0}) === %{
               radius: 0.0,
               opacity: +0.0,
               blocked: false,
               bottom: 0.0,
               top: 0.0,
               legs: 0.0,
               eye: 0.0
             }

      body = :boids_body.body(%{radius: 0.3, opacity: 0.25})
      assert :boids_body.body(body) == body
    end

    test "a bad body is an error" do
      for bad <- [
            %{radius: -1},
            %{radius: :big},
            %{radius: 1.0e200},
            %{opacity: 1.5},
            %{opacity: -0.1},
            %{opacity: :dark},
            %{blocked: 1},
            %{speed: 0.5},
            [:radius],
            :round
          ] do
        assert catch_error(:boids_body.body(bad)) == :badarg
      end
    end
  end

  describe "the option body of a boid" do
    test "is none, or a body with all its keys" do
      assert boid().body == :none
      assert boid(body: :none).body == :none
      assert boid(body: %{radius: 1.5}).body == :boids_body.body(%{radius: 1.5, opacity: 0.0, blocked: false})

      assert boid(body: [radius: 2, opacity: 1]).body === %{
               radius: 2.0,
               opacity: 1.0,
               blocked: false,
               bottom: 0.0,
               top: 0.0,
               legs: 0.0,
               eye: 0.0
             }

      changed = :boids_boid.update(boid(), %{body: %{opacity: 0.5, radius: 1}})
      assert changed.body == :boids_body.body(%{radius: 1.0, opacity: 0.5, blocked: false})
      assert :boids_boid.update(changed, %{body: :none}).body == :none

      assert :boids_boid.options(%{body: %{radius: 3}}) == %{
               body: :boids_body.body(%{radius: 3.0, opacity: 0.0, blocked: false})
             }
    end

    test "a bad body is a bad option" do
      for bad <- [%{radius: -1}, %{opacity: 2}, %{blocked: :yes}, :round, 1.5] do
        assert catch_error(boid(body: bad)) == {:bad_option, {:body, bad}}
        assert catch_error(:boids_boid.update(boid(), %{body: bad})) == {:bad_option, {:body, bad}}
        assert catch_error(:boids_boid.options(%{body: bad})) == {:bad_option, {:body, bad}}
      end
    end

    test "is in the row of the boid only when the boid has a body" do
      assert :boids_boid.entry(boid()) == %{
               id: :me,
               pos: {0, 0},
               vel: {0.0, 0.0},
               group: :default,
               data: :undefined
             }

      entry = :boids_boid.entry(boid(body: %{radius: 1.5}))
      assert entry.body == :boids_body.body(%{radius: 1.5, opacity: 0.0, blocked: false})
      assert Map.delete(entry, :body) == :boids_boid.entry(boid())
    end
  end

  describe "the body of a boid in a space" do
    setup do
      space = :boids_space.new(%{cell_size: 10})
      big = :boids_body.body(%{radius: 1.5, opacity: 1.0, blocked: false})
      true = :boids_space.insert_new(space, %{id: :big, pos: {5, 5}, vel: {0, 0}, body: big})
      true = :boids_space.insert_new(space, %{id: :small, pos: {8, 5}, vel: {0, 0}})
      %{space: space, big: big}
    end

    test "is in the rows and in the neighbors, only for a boid with a body", %{space: space, big: big} do
      assert {:ok, %{id: :big, body: ^big}} = :boids_space.lookup(space, :big)
      {:ok, small} = :boids_space.lookup(space, :small)
      refute is_map_key(small, :body)
      assert [%{id: :big, body: ^big}, plain] = :boids_space.all(space)
      refute is_map_key(plain, :body)

      assert [{1, _, :big, :process, %{body: ^big}}, {2, _, :small, :process, row}] =
               :boids_space.ordered(space)

      refute is_map_key(row, :body)

      assert [%{id: :big, body: ^big, dist: 1.0}, near] = :boids_space.near(space, {4, 5}, 10)
      assert %{id: :small, dist: 4.0} = near
      refute is_map_key(near, :body)
      assert [%{id: :big, body: ^big}, %{id: :small}] = :boids_space.seen(space, {4, 5}, 10, [:small, :big])
    end

    test "changes with put/2, and goes with a body none", %{space: space, big: big} do
      row = %{id: :big, pos: {5, 5}, vel: {0, 0}, group: :default, data: :undefined}
      # The same row: no write.
      before = {:ets.tab2list(space.rows), :ets.tab2list(space.grid)}
      assert :boids_space.put(space, Map.put(row, :body, big))
      assert {:ets.tab2list(space.rows), :ets.tab2list(space.grid)} == before

      thin = :boids_body.body(%{radius: 0.5, opacity: 0.0, blocked: true})
      assert :boids_space.put(space, Map.put(row, :body, thin))
      assert {:ok, %{body: ^thin}} = :boids_space.lookup(space, :big)
      assert [%{id: :big, body: ^thin}, _] = :boids_space.near(space, {4, 5}, 10)
      # The grid has one copy of the row.
      assert [{{0, 0}, :big, {5, 5}, {0, 0}, :default, :undefined, ^thin}] =
               for(copy <- :ets.tab2list(space.grid), elem(copy, 1) == :big, do: copy)

      assert :boids_space.put(space, Map.put(row, :body, :none))
      {:ok, plain} = :boids_space.lookup(space, :big)
      refute is_map_key(plain, :body)
      # A row with no key body is a row with no body.
      assert :boids_space.put(space, Map.put(row, :body, thin))
      assert :boids_space.put(space, row)
      assert :boids_space.lookup(space, :big) == {:ok, plain}
    end

    test "comes with the row of a boid of another node", %{space: space, big: big} do
      ghost = %{id: :far, pos: {9, 9}, vel: {1, 0}, pid: self(), body: big}
      assert :boids_space.show(space, ghost)
      assert {:ok, %{id: :far, body: ^big}} = :boids_space.lookup(space, :far)
      thin = :boids_body.body(%{radius: 0.5, opacity: 0.0, blocked: true})
      assert :boids_space.show(space, %{ghost | body: thin, pos: {9, 8}})
      assert [%{id: :far, body: ^thin, pos: {9, 8}}] = :boids_space.near(space, {9, 9}, 1)
      assert :boids_space.show(space, Map.delete(ghost, :body))
      {:ok, plain} = :boids_space.lookup(space, :far)
      refute is_map_key(plain, :body)
      # The rows of the boids of this node have no row of another node.
      assert Enum.map(:boids_space.all(space), & &1.id) == [:big, :small]
    end
  end

  describe "the bodies of a step" do
    defp bodied(pos, other, body, more \\ %{}),
      do: neighbor(pos, other, nil, Map.merge(%{body: :boids_body.body(body)}, Map.new(more)))

    test "bodies/2 is true when the boid, or a boid near it, has a body" do
      plain = [neighbor({0, 0}, {4, 0}), neighbor({0, 0}, {0, 6})]
      sized = plain ++ [bodied({0, 0}, {7, 0}, %{radius: 1})]
      refute :boids_boid.bodies(boid(), [])
      refute :boids_boid.bodies(boid(), plain)
      assert :boids_boid.bodies(boid(), sized)
      assert :boids_boid.bodies(boid(body: %{radius: 0.5}), plain)
      assert :boids_boid.bodies(boid(body: %{radius: 0.5}), [])
    end

    test "radius/1 is the radius of a body, and 0.0 with no body" do
      assert :boids_body.radius(boid()) === 0.0
      assert :boids_body.radius(boid(body: %{radius: 2})) === 2.0
      assert :boids_body.radius(bodied({0, 0}, {4, 0}, %{radius: 1.5})) === 1.5
      assert :boids_body.radius(neighbor({0, 0}, {4, 0})) === 0.0
    end

    test "gap/2 is the distance between the edges of the two bodies" do
      big = bodied({0, 0}, {4, 0}, %{radius: 1})
      plain = neighbor({0, 0}, {0, 6})
      # The boid has no body, and one neighbor has one.
      assert :boids_body.gap(boid(), big) == 3.0
      assert :boids_body.gap(boid(), plain) == 6.0
      # The two have a body.
      assert :boids_body.gap(boid(body: %{radius: 0.5}), big) == 2.5
      assert :boids_body.gap(boid(body: %{radius: 0.5}), plain) == 5.5
      # It is less than 0 for bodies that overlap.
      assert :boids_body.gap(boid(body: %{radius: 1}), bodied({0, 0}, {2, 0}, %{radius: 1.5})) == -0.5
    end

    test "perceive/3 keeps the neighbors as they are, with their bodies" do
      near = [bodied({0, 0}, {1, 0}, %{radius: 0.2}, id: :a), neighbor({0, 0}, {2, 0}, nil, %{id: :b})]
      assert :boids_boid.perceive(boid(body: %{radius: 0.5}), near) == near
      assert :boids_boid.perceive(boid(max_neighbors: 1), near) == [hd(near)]
      # The boid is not a neighbor of itself.
      me = neighbor({0, 0}, {0, 0}, nil, %{id: :me, body: :boids_body.body(%{radius: 1})})
      assert :boids_boid.perceive(boid(), [me]) == []
    end

    test "perceive/4 gets the result of bodies/2, and perceive/3 gets it from the key bodies" do
      near = [
        bodied({0, 0}, {4, 0}, %{radius: 1, opacity: 1}, id: :ox),
        neighbor({0, 0}, {8, 0}, nil, %{id: :behind})
      ]

      assert :boids_boid.bodies(boid(), near)
      assert ids(:boids_boid.perceive(boid(), near, %{}, true)) == [:ox]
      assert ids(:boids_boid.perceive(boid(), near, %{bodies: true})) == [:ox]
      assert ids(:boids_boid.perceive(boid(), near, %{})) == [:ox]
      # With false, the step does not look at the bodies.
      assert ids(:boids_boid.perceive(boid(), near, %{}, false)) == [:ox, :behind]
      assert ids(:boids_boid.perceive(boid(), near, %{bodies: false})) == [:ox, :behind]
    end
  end

  describe "the sight: the body of a boid" do
    test "a body with the opacity 1 hides the boids behind it, and not its own boid" do
      near = [
        bodied({0, 0}, {4, 0}, %{radius: 1, opacity: 1}, id: :ox),
        neighbor({0, 0}, {8, 0}, nil, %{id: :behind}),
        neighbor({0, 0}, {0, 8}, nil, %{id: :beside})
      ]

      seen = :boids_boid.perceive(boid(), near)
      assert ids(seen) == [:ox, :beside]
      refute Enum.any?(seen, &is_map_key(&1, :clarity))
      # A body with no opacity, or with no radius, hides nothing.
      for body <- [%{radius: 1}, %{opacity: 1}] do
        clear = [bodied({0, 0}, {4, 0}, body, id: :ox) | tl(near)]
        assert ids(:boids_boid.perceive(boid(), clear)) == [:ox, :behind, :beside]
      end
    end

    test "a body with an opacity dims the sight, with the law of an obstacle" do
      near = [
        bodied({0, 0}, {4, 0}, %{radius: 1, opacity: 0.5}, id: :cloud),
        neighbor({0, 0}, {4.5, 0}, nil, %{id: :in}),
        neighbor({0, 0}, {8, 0}, nil, %{id: :behind})
      ]

      seen = :boids_boid.perceive(boid(perception: 20), near)
      assert ids(seen) == [:cloud, :in, :behind]
      [cloud, inside, behind] = seen
      refute is_map_key(cloud, :clarity)
      # 1.5 of the diameter 2, and all the diameter.
      assert_in_delta inside.clarity, :math.pow(0.5, 0.75), 1.0e-9
      assert_in_delta behind.clarity, 0.5, 1.0e-9
      # With the perception 10, the boid sees to 5 behind the body.
      assert ids(:boids_boid.perceive(boid(), near)) == [:cloud, :in]
    end

    test "two bodies hide each other" do
      near = [
        bodied({0, 0}, {3, 0}, %{radius: 1, opacity: 1}, id: :first),
        bodied({0, 0}, {6, 0}, %{radius: 1, opacity: 1}, id: :second)
      ]

      assert ids(:boids_boid.perceive(boid(), near)) == [:first]
      assert ids(:boids_boid.perceive(boid(pos: {9, 0}), seen_from(near, {9, 0}))) == [:second]
    end

    defp seen_from(neighbors, pos) do
      neighbors
      |> Enum.map(fn n ->
        Map.merge(n, %{offset: :boids_vec.sub(n.pos, pos), dist: :boids_vec.dist(n.pos, pos)})
      end)
      |> Enum.sort_by(& &1.dist)
    end

    test "the body of the boid that looks hides nothing" do
      me = neighbor({0, 0}, {0, 0}, nil, %{id: :me, body: :boids_body.body(%{radius: 2, opacity: 1})})
      near = [me, neighbor({0, 0}, {1, 0}, nil, %{id: :in}), neighbor({0, 0}, {5, 0}, nil, %{id: :out})]
      assert ids(:boids_boid.perceive(boid(body: %{radius: 2, opacity: 1}), near)) == [:in, :out]
    end

    test "the bodies, the obstacles and the cells dim the same line" do
      glass = :boids_grid.from_rows(["..g......."], terrains: %{?g => %{blocked: true, opacity: 0.5}})
      smoke = obstacle(:smoke, {4.5, 0.5}, 0.5, %{opacity: 0.5})

      near = [
        bodied({0.5, 0.5}, {6.5, 0.5}, %{radius: 0.5, opacity: 0.5}, id: :cloud),
        neighbor({0.5, 0.5}, {9.5, 0.5}, nil, %{id: :behind})
      ]

      eye = boid(pos: {0.5, 0.5}, grid: :land, perception: 100)
      [cloud, behind] = :boids_boid.perceive(eye, near, %{grids: %{land: glass}, obstacles: [smoke]})
      assert_in_delta cloud.clarity, 0.25, 1.0e-9
      assert_in_delta behind.clarity, 0.125, 1.0e-9
      # With no grid and no obstacle: only the body.
      [cloud, behind] = :boids_boid.perceive(boid(pos: {0.5, 0.5}, perception: 100), near)
      refute is_map_key(cloud, :clarity)
      assert_in_delta behind.clarity, 0.5, 1.0e-9
    end

    test "in three dimensions, a body is a sphere" do
      near = [
        bodied({0, 0, 0}, {0, 0, 4}, %{radius: 1, opacity: 1}, id: :ball),
        neighbor({0, 0, 0}, {0, 0, -5}, nil, %{id: :back}),
        bodied({0, 0, 0}, {0, 6, 0}, %{radius: 1, opacity: 0.5}, id: :mist),
        neighbor({0, 0, 0}, {0, 0, 8}, nil, %{id: :behind}),
        neighbor({0, 0, 0}, {0, 3, 8}, nil, %{id: :beside}),
        neighbor({0, 0, 0}, {0, 9, 0}, nil, %{id: :far})
      ]

      seen = :boids_boid.perceive(boid(pos: {0, 0, 0}, perception: 20), near)
      assert ids(seen) == [:ball, :back, :mist, :beside, :far]
      assert_in_delta List.last(seen).clarity, 0.5, 1.0e-9
      assert Enum.count(seen, &is_map_key(&1, :clarity)) == 1
    end

    test "with wrap, a body hides a boid across a side of the box" do
      box = %{bounds: {{0, 0}, {100, 100}}, wrap: true}
      # The ox and the hare are across the left side: at 4 and at 8 from the boid.
      ox = bodied({2, 50}, {-2, 50}, %{radius: 1, opacity: 1}, id: :ox, pos: {98, 50})
      hare = neighbor({2, 50}, {-6, 50}, nil, %{id: :hare, pos: {94, 50}})
      assert ids(:boids_boid.perceive(boid(pos: {2, 50}), [ox, hare], box)) == [:ox]
      assert ids(:boids_boid.perceive(boid(pos: {2, 50}), [hare], box)) == [:hare]
    end

    test "a boid in a body sees through the part of the body on its line" do
      # The body of the cloud has its center at 1 and the radius 3: its edge is at -2.
      near = [
        bodied({0, 0}, {1, 0}, %{radius: 3, opacity: 0.5}, id: :cloud),
        neighbor({0, 0}, {-1, 0}, nil, %{id: :in}),
        neighbor({0, 0}, {-5, 0}, nil, %{id: :out})
      ]

      assert [%{id: :cloud}, inside, out] = :boids_boid.perceive(boid(), near)
      # 1 of the diameter 6, and 2 of it.
      assert_in_delta inside.clarity, :math.pow(0.5, 1 / 6), 1.0e-9
      assert_in_delta out.clarity, :math.pow(0.5, 2 / 6), 1.0e-9
    end

    test "max_neighbors counts only the boids that the boid sees, and the boid makes no line after them" do
      near = [
        bodied({0, 0}, {4, 0}, %{radius: 1, opacity: 1}, id: :ox),
        neighbor({0, 0}, {0, 5}, nil, %{id: :a}),
        neighbor({0, 0}, {8, 0}, nil, %{id: :behind}),
        neighbor({0, 0}, {0, 9}, nil, %{id: :b}),
        neighbor({0, 0}, {-9.5, 0}, nil, %{id: :c})
      ]

      assert ids(:boids_boid.perceive(boid(), near)) == [:ox, :a, :b, :c]
      assert ids(:boids_boid.perceive(boid(max_neighbors: 3), near)) == [:ox, :a, :b]
      assert ids(:boids_boid.perceive(boid(max_neighbors: 1), near)) == [:ox]
      assert ids(:boids_boid.perceive(boid(max_neighbors: 9), near)) == [:ox, :a, :b, :c]
    end

    test "a boid in a blocked cell looks through the bodies from the nearest walkable place" do
      grid = :boids_grid.from_rows([".........", "......#..", "........."], %{})
      # The eye is at the left edge of the wall: at 6.
      eye = boid(pos: {6.2, 1.5}, grid: :land, perception: 100)
      seen = %{grids: %{land: grid}}

      near = fn opacity ->
        near({6.2, 1.5}, beside: {3.5, 0.5}, hare: {1.5, 1.5}) ++
          [bodied({6.2, 1.5}, {3.5, 1.5}, %{radius: 0.4, opacity: opacity}, id: :ox)]
      end

      assert Enum.sort(ids(:boids_boid.perceive(eye, near.(1), seen))) == [:beside, :ox]
      dim = :boids_boid.perceive(eye, near.(0.5), seen)
      assert Enum.sort(ids(dim)) == [:beside, :hare, :ox]
      assert_in_delta Enum.find(dim, &(&1.id == :hare)).clarity, 0.5, 1.0e-6
    end
  end

  describe "separation with bodies" do
    test "uses the distance between the edges" do
      pos = {0, 0}
      # The radius of the boid is 0.5. The edges of the neighbor on the left are at 3 - 0.5 - 1.5 = 1,
      # and the edges of the point above are at 2.5 - 0.5 = 2: {1/1, 0} and {0, -1/2}.
      near = [bodied(pos, {-3, 0}, %{radius: 1.5}), neighbor(pos, {0, 2.5})]
      assert_vec(:boids_steer.separation(body(pos, {0, 0}), near, 0.5), :boids_vec.set_norm({1, -0.5}, 10))
      # In three dimensions.
      pos = {0, 0, 0}
      near = [bodied(pos, {-3, 0, 0}, %{radius: 1.5}), neighbor(pos, {0, 0, 2.5})]

      assert_vec(
        :boids_steer.separation(body(pos, {0, 0, 0}), near, 0.5),
        :boids_vec.set_norm({1, 0, -0.5}, 10)
      )
    end

    test "bodies that touch or overlap count as bodies at 1 % of the sum of their radii" do
      pos = {0, 0}
      # The edges touch at the distance 2: the edge is 0.02, so the weight is 1 / 0.02 = 50.
      touch = bodied(pos, {2, 0}, %{radius: 1})
      other = neighbor(pos, {0, 6})

      assert_vec(
        :boids_steer.separation(body(pos, {0, 0}), [touch, other], 1.0),
        :boids_vec.set_norm({-50, -0.2}, 10)
      )

      # An overlap: the sum of the radii is 3 and the distance is 2, so the edge is 0.03.
      over = bodied(pos, {2, 0}, %{radius: 2})

      assert_vec(
        :boids_steer.separation(body(pos, {0, 0}), [over, other], 1.0),
        :boids_vec.set_norm({-1 / 0.03, -0.2}, 10),
        1.0e-6
      )
    end

    test "points count with their distance, and a neighbor at the same point gives a random direction" do
      for {pos, left, up} <- [{{0, 0}, {-2, 0}, {0, 2}}, {{0, 0, 0}, {-2, 0, 0}, {0, 0, 2}}] do
        me = body(pos, :boids_vec.zero(tuple_size(pos)))
        near = [neighbor(pos, left), neighbor(pos, up)]
        # With no body, separation/3 is separation/2.
        assert_vec(:boids_steer.separation(me, near, 0.0), :boids_steer.separation(me, near))
        same = [bodied(pos, pos, %{radius: 1})]
        assert_in_delta :boids_vec.norm(:boids_steer.separation(me, same, 1.0)), 10.0, 1.0e-9
      end
    end

    test "the radius of the rule is for the distance between the edges" do
      rule = fn radius -> [{:separation, 1.0, %{radius: radius}}] end
      zero = {0.0, 0.0}
      # The centers are at 4, and the edges at 1.5.
      near = [bodied({0, 0}, {4, 0}, %{radius: 2})]
      force = fn boid, near -> elem(:boids_boid.force(boid, near, %{dt: 0.1}), 0) end
      assert force.(boid(rules: rule.(1.0), body: %{radius: 0.5}), near) == zero
      assert_vec(force.(boid(rules: rule.(2.0), body: %{radius: 0.5}), near), {-10.0, 0.0})
      # Only the neighbor has a body: the edges are at 2.
      assert force.(boid(rules: rule.(1.5)), near) == zero
      assert_vec(force.(boid(rules: rule.(2.0)), near), {-10.0, 0.0})
      # With no body, the neighbor is a point at 4.
      plain = [neighbor({0, 0}, {4, 0})]
      assert force.(boid(rules: rule.(2.0)), plain) == zero
      # Only the boid has a body: the edges are at 3.5.
      assert force.(boid(rules: rule.(3.0), body: %{radius: 0.5}), plain) == zero
      assert_vec(force.(boid(rules: rule.(3.5), body: %{radius: 0.5}), plain), {-10.0, 0.0})
      # The default radius is half of the perception, and infinity has no limit.
      assert_vec(force.(boid(rules: [{:separation, 1.0}], body: %{radius: 0.5}), near), {-10.0, 0.0})
      assert_vec(force.(boid(rules: rule.(:infinity), body: %{radius: 0.5}), near), {-10.0, 0.0})
      # The same in three dimensions.
      deep = [bodied({0, 0, 0}, {4, 0, 0}, %{radius: 2})]
      sphere = fn radius -> boid(pos: {0, 0, 0}, rules: rule.(radius), body: %{radius: 0.5}) end
      assert force.(sphere.(1.0), deep) == {0.0, 0.0, 0.0}
      assert_vec(force.(sphere.(2.0), deep), {-10.0, 0.0, 0.0})
      # A point and a body together: the edges are at 1.5 and at 2.5.
      mixed = near ++ [neighbor({0, 0}, {0, 3})]
      both = force.(boid(rules: rule.(3.0), body: %{radius: 0.5}), mixed)
      assert_vec(both, :boids_vec.set_norm({-1 / 1.5, -1 / 2.5}, 10))
      # The key bodies of the step tells the rule that the step has no body.
      seen = %{dt: 0.1, bodies: false}
      assert elem(:boids_boid.force(boid(rules: rule.(2.0), body: %{radius: 0.5}), near, seen), 0) == zero
    end
  end

  describe "dodge with bodies" do
    test "the radius is for the distance between the edges" do
      me = {0, 0}
      # The two are the nearest after 5 seconds: the neighbor is then 3 units to the left.
      plain = neighbor(me, {10, 3}, {-1, 0})
      assert :boids_steer.dodge(body(me, {1, 0}), [plain], 2, 10) == {0.0, 0.0}
      assert :boids_steer.dodge(body(me, {1, 0}), [plain], 2, 10, true, 0.0) == {0.0, 0.0}
      # The sum of the two radii is 1.5: the edges are then at 1.5.
      sized = Map.put(plain, :body, :boids_body.body(%{radius: 1}))
      assert_vec(:boids_steer.dodge(body(me, {1, 0}), [sized], 2, 10, true, 0.5), {0.0, -5.0})
      assert :boids_steer.dodge(body(me, {1, 0}), [sized], 1, 10, true, 0.5) == {0.0, 0.0}
      # A neighbor with no body is a point: the edges are then at 2.5.
      assert :boids_steer.dodge(body(me, {1, 0}), [plain], 2, 10, true, 0.5) == {0.0, 0.0}
      assert_vec(:boids_steer.dodge(body(me, {1, 0}), [plain], 2.6, 10, true, 0.5), {0.0, -5.0})
      # With no brake, the force has no part against the velocity.
      {x, y} = :boids_steer.dodge(body(me, {1, 0}), [sized], 2, 10, false, 0.5)
      assert x >= 0 and y < 0
    end

    test "a boid with the rule dodge moves away from a large boid sooner" do
      rules = [{:dodge, 1.0, %{radius: 1.0, horizon: 10}}]
      zero = {0.0, 0.0}
      coming = fn body -> [neighbor({0, 0}, {10, 3}, {-1, 0}, body)] end
      force = fn boid, near -> elem(:boids_boid.force(boid, near, %{dt: 0.1}), 0) end
      me = boid(vel: {1, 0}, rules: rules)
      assert force.(me, coming.(%{})) == zero
      assert force.(me, coming.(%{body: :boids_body.body(%{radius: 1})})) == zero
      assert force.(me, coming.(%{body: :boids_body.body(%{radius: 2.5})})) != zero
      # The body of the boid counts too.
      large = boid(vel: {1, 0}, rules: rules, body: %{radius: 2.5})
      assert force.(large, coming.(%{})) != zero
      assert elem(:boids_boid.force(large, coming.(%{}), %{dt: 0.1, bodies: false}), 0) == zero
    end
  end

  describe "the body of a boid in a world" do
    test "the other boids see it, and a change of the body is for all" do
      world = world([])
      {:ok, _} = :gen_boid.start(world, __MODULE__.Looker, {self(), id: :me, pos: {0, 0}})

      {:ok, :ox} =
        :boids.add(world, id: :ox, pos: {4, 0}, tick: :manual, rules: [], body: %{radius: 1, opacity: 1})

      {:ok, :hare} = :boids.add(world, id: :hare, pos: {8, 0}, tick: :manual, rules: [])
      assert {:ok, %{body: %{radius: 1.0, opacity: 1.0}}} = :boids.lookup(world, :ox)
      assert [%{id: :ox, body: %{radius: 1.0}}] = Enum.filter(:boids.snapshot(world), &is_map_key(&1, :body))

      :boids.step(world, 0.01)
      assert_receive {:seen, :me, %{bodies: true, neighbors: [%{id: :ox, body: %{opacity: 1.0}}]}}
      # The ox has no opacity now: the boid sees the hare behind it.
      :ok = :boids.update(world, :ox, %{body: %{radius: 1}})
      :boids.step(world, 0.01)
      :boids.step(world, 0.01)

      assert_receive {:seen, :me,
                      %{bodies: true, neighbors: [%{id: :ox, body: %{radius: 1.0}}, %{id: :hare}]}}

      # With no body in the world, the step has no body.
      :ok = :boids.update(world, :ox, %{body: :none})
      flush()
      :boids.step(world, 0.01)
      :boids.step(world, 0.01)
      assert_receive {:seen, :me, %{bodies: false, neighbors: [ox = %{id: :ox}, %{id: :hare}]}}
      refute is_map_key(ox, :body)
      {:ok, plain} = :boids.lookup(world, :ox)
      refute is_map_key(plain, :body)
    end

    defp flush do
      receive do
        {:seen, _, _} -> flush()
      after
        0 -> :ok
      end
    end

    test "a bad body is a bad option of add/2, of update/3 and of the defaults of a world" do
      world = world([])

      assert :boids.add(world, pos: {0, 0}, body: %{radius: -1}) ==
               {:error, {:bad_option, {:body, %{radius: -1}}}}

      {:ok, id} = :boids.add(world, pos: {0, 0}, tick: :manual)
      assert :boids.update(world, id, %{body: :round}) == {:error, {:bad_option, {:body, :round}}}
      {:ok, sized} = :boids.start_world(defaults: %{body: %{radius: 0.5}, tick: :manual})
      on_exit(fn -> :boids.stop_world(sized) end)
      {:ok, other} = :boids.add(sized, pos: {0, 0})
      assert {:ok, %{body: %{radius: 0.5, opacity: +0.0}}} = :boids.lookup(sized, other)
    end

    test "sense/2 and plan/3 of a process of yours use the bodies" do
      world = world([])
      rules = [{:separation, 1.0, %{radius: 1.0}}]
      {:ok, space, me} = :boids.join(world, id: :me, pos: {0, 0}, rules: rules, body: %{radius: 0.5})

      {:ok, _} =
        :boids.add(world, id: :ox, pos: {3, 0}, tick: :manual, rules: [], body: %{radius: 2, opacity: 1})

      {:ok, _} = :boids.add(world, id: :hare, pos: {8, 0}, tick: :manual, rules: [])
      # The ox hides the hare.
      assert [ox = %{id: :ox, body: %{radius: 2.0}}] = :boids.sense(space, me)
      assert :boids_body.gap(me, ox) == 0.5
      assert {:ok, %{body: %{radius: 0.5}}} = :boids.lookup(world, :me)
      # The centers are at 3, and the edges at 0.5: the boid moves away.
      %{vel: {x, _}} = :boids.plan(space, me, 0.1)
      assert x < 0
      :boids.leave(space, me)
    end

    test "two flocks with bodies stay farther apart than two flocks of points" do
      least = fn body ->
        :rand.seed(:exsss, {5, 5, 5})
        {:ok, world} = :boids.start_world(bounds: {{0, 0}, {40, 40}}, wrap: true)
        rules = [{:separation, 1.5, %{radius: 2.0}}, {:alignment, 1.0}, {:cohesion, 1.0}]
        more = %{tick: :manual, rules: rules, perception: 8, max_speed: 4.0, body: body}
        {:ok, _} = :boids.populate(world, 60, Map.put(more, :seed, 1))
        for _ <- 1..150, do: :boids.step(world, 0.1)
        space = :boids.space(world)

        dists =
          for %{pos: pos, id: id} <- :boids.snapshot(world),
              %{id: other, dist: dist} <- :boids_space.near(space, pos, 8),
              other != id,
              do: dist

        :boids.stop_world(world)
        Enum.sum(Enum.take(Enum.sort(dists), 20)) / 20
      end

      assert least.(%{radius: 0.6}) > least.(:none) + 0.5
    end
  end

  describe "a blocked body" do
    defp solid(pos, other, radius, more \\ %{}),
      do: bodied(pos, other, %{radius: radius, blocked: true}, more)

    test "body/1 has the key blocked, and a bad value is an error" do
      assert :boids_body.body(%{}) == %{
               radius: 0.0,
               opacity: 0.0,
               blocked: false,
               bottom: 0.0,
               top: 0.0,
               legs: 0.0,
               eye: 0.0
             }

      assert :boids_body.body(radius: 1, blocked: true) == %{
               radius: 1.0,
               opacity: 0.0,
               blocked: true,
               bottom: 0.0,
               top: 0.0,
               legs: 0.0,
               eye: 0.0
             }

      for bad <- [%{blocked: 1}, %{blocked: :yes}, %{blocked: [:tank]}] do
        assert catch_error(:boids_body.body(bad)) == :badarg
      end
    end

    test "blockers/2 gives a circle for each blocked body, with the sum of the two radii" do
      near = [
        solid({0, 0}, {4, 0}, 1, id: :ox),
        bodied({0, 0}, {0, 5}, %{radius: 1}, id: :soft),
        neighbor({0, 0}, {6, 0}, nil, %{id: :point}),
        solid({0, 0}, {0, 0}, 1, id: :me)
      ]

      assert :boids_boid.blockers(boid(), near) == [{{4, 0}, 1.0}]
      assert :boids_boid.blockers(boid(body: %{radius: 0.5}), near) == [{{4, 0}, 1.5}]
      # A blocked body with no radius stops only a boid with a radius.
      thin = [solid({0, 0}, {4, 0}, 0)]
      assert :boids_boid.blockers(boid(), thin) == []
      assert :boids_boid.blockers(boid(body: %{radius: 0.5}), thin) == [{{4, 0}, 0.5}]
      # With wrap, the circle is at the nearest position of the other boid.
      across = solid({2, 50}, {-2, 50}, 1, pos: {98, 50})
      assert :boids_boid.blockers(boid(pos: {2, 50}), [across]) == [{{-2, 50}, 1.0}]
    end

    test "stops a boid at the sum of the two radii" do
      near = [solid({0, 0}, {5, 0}, 2)]
      # A point stops at the edge of the body.
      moved = :boids_boid.step(boid(vel: {10, 0}), near, %{}, 1.0)
      assert_vec(moved.pos, {3 - 2 * @gap, 0.0})
      assert_vec(moved.vel, {0.0, 0.0})
      # The edge of a body stops at the edge of the other body.
      moved = :boids_boid.step(boid(vel: {10, 0}, body: %{radius: 0.5}), near, %{}, 1.0)
      assert_vec(moved.pos, {2.5 - 2.5 * @gap, 0.0})
      # A body that is not blocked stops no boid.
      soft = [bodied({0, 0}, {5, 0}, %{radius: 2})]
      assert :boids_boid.step(boid(vel: {10, 0}), soft, %{}, 1.0).pos == {10.0, 0.0}
      # A boid with a blocked body goes through a soft body, and through a point.
      mine = boid(vel: {10, 0}, body: %{radius: 0.5, blocked: true})
      assert :boids_boid.step(mine, soft ++ [neighbor({0, 0}, {8, 0})], %{}, 1.0).pos == {10.0, 0.0}
    end

    test "a boid slides along a blocked body, as along a rock" do
      near = [solid({0, 1}, {5, 0}, 2)]
      moved = :boids_boid.step(boid(pos: {0, 1}, vel: {10, 0}), near, %{}, 1.0)
      rock = step(boid(pos: {0, 1}, vel: {10, 0}), [rock({5, 0}, 2)])
      assert_vec(moved.pos, rock.pos)
      assert_vec(moved.vel, rock.vel)
      assert :boids_vec.dist(moved.pos, {5, 0}) > 2
    end

    test "a boid in a blocked body goes to the nearest place of its edge" do
      near = [solid({4, 0}, {5, 0}, 2)]
      out = :boids_boid.step(boid(pos: {4, 0}, vel: {0, 1}), near, %{}, 1.0)
      assert_vec(out.pos, {3 - 2 * @gap, 1.0})
    end

    test "a sphere stops a boid with three numbers" do
      near = [solid({0, 0, 0}, {0, 0, 5}, 2)]
      moved = :boids_boid.step(boid(pos: {0, 0, 0}, vel: {0, 0, 10}), near, %{}, 1.0)
      assert_vec(moved.pos, {0.0, 0.0, 3 - 2 * @gap})
    end

    test "a blocked body, a rock and a wall stop a boid in one step" do
      grid = :boids_grid.from_rows(["..........", "..........", ".........."], %{})
      seen = %{grids: %{land: grid}, obstacles: [rock({8.5, 1.5}, 1)]}
      near = [solid({0.5, 1.5}, {4.5, 1.5}, 1)]
      # The body is the first on the way.
      moved = :boids_boid.step(boid(pos: {0.5, 1.5}, vel: {10, 0}, grid: :land), near, seen, 1.0)
      assert_vec(moved.pos, {3.5 - @gap, 1.5})
      # With no blocked body, the rock is.
      moved = :boids_boid.step(boid(pos: {0.5, 1.5}, vel: {10, 0}, grid: :land), [], seen, 1.0)
      assert_vec(moved.pos, {7.5 - @gap, 1.5})
    end

    test "the key blockers of Seen has the circles, and the neighbors give them when it is not there" do
      near = [solid({0, 0}, {5, 0}, 2)]
      me = boid(vel: {10, 0})
      # The circles of Seen, with no neighbor.
      assert_vec(:boids_boid.step(me, [], %{blockers: [{{5, 0}, 2.0}]}, 1.0).pos, {3 - 2 * @gap, 0.0})

      assert_vec(
        :boids_boid.integrate(me, {0, 0}, %{blockers: [{{5, 0}, 2.0}]}, 1.0).pos,
        {3 - 2 * @gap, 0.0}
      )

      # An empty list of Seen: the neighbors are not read.
      assert :boids_boid.step(me, near, %{blockers: []}, 1.0).pos == {10.0, 0.0}
      # A step with no body reads no neighbor.
      assert :boids_boid.step(me, near, %{bodies: false}, 1.0).pos == {10.0, 0.0}
      assert_vec(:boids_boid.step(me, near, %{bodies: true}, 1.0).pos, {3 - 2 * @gap, 0.0})
    end

    test "in a world, a boid does not go into a blocked body, also behind a body that hides it" do
      world = world([])
      solid = %{radius: 1, blocked: true}
      {:ok, :post} = :boids.add(world, id: :post, pos: {6, 0}, tick: :manual, rules: [], body: solid)
      # The screen hides the post from the boid.
      screen = %{radius: 0.2, opacity: 1}
      {:ok, :screen} = :boids.add(world, id: :screen, pos: {3, 0.5}, tick: :manual, rules: [], body: screen)
      rules = [{:seek, 1.0, %{target: {12, 0}}}]
      # A boid that goes exactly to the center of the post stops at its edge, as at a wall.
      {:ok, :me} = :boids.add(world, id: :me, pos: {0, 0.4}, tick: :manual, rules: rules, max_speed: 2)
      {:ok, space, own} = :boids.join(world, id: :own, pos: {0, -0.3}, rules: rules, max_speed: 2)

      {own, least} =
        Enum.reduce(1..80, {own, 100.0}, fn _, {own, least} ->
          :ok = :boids.step(world, 0.1)
          own = :boids.advance(space, own, 0.1)
          {:ok, %{pos: pos}} = :boids.lookup(world, :me)
          {own, Enum.min([least, :boids_vec.dist(pos, {6, 0}), :boids_vec.dist(own.pos, {6, 0})])}
        end)

      # The two boids went around the post, and no boid went into it.
      assert least > 1.0
      {:ok, %{pos: {x, _}}} = :boids.lookup(world, :me)
      assert x > 8
      assert elem(own.pos, 0) > 8
      :boids.leave(space, own)
    end

    test "plan/4 with neighbors of yours takes the blocked bodies from them" do
      world = world([])

      {:ok, :post} =
        :boids.add(world, id: :post, pos: {3, 0}, tick: :manual, rules: [], body: %{radius: 1, blocked: true})

      {:ok, space, me} = :boids.join(world, id: :me, pos: {0, 0}, vel: {10, 0}, rules: [])
      assert_vec(:boids.plan(space, me, 1.0).pos, {2 - @gap, 0.0})
      assert_vec(:boids.plan(space, me, :boids.sense(space, me), 1.0).pos, {2 - @gap, 0.0})
      assert :boids.plan(space, me, [], 1.0).pos == {10.0, 0.0}
      :boids.leave(space, me)
    end

    test "two crowds with blocked bodies that meet stay apart" do
      overlap = fn body ->
        {:ok, world} = :boids.start_world(bounds: {{0, 0}, {40, 20}})

        template = fn target ->
          %{tick: :manual, max_speed: 2.0, body: body, rules: [{:seek, 1.0, %{target: target}}]}
        end

        for {x, target, n} <- [{5, {35.0, 10.0}, 0}, {35, {5.0, 10.0}, 100}], j <- 1..8 do
          {:ok, _} = :boids.add(world, Map.merge(template.(target), %{id: n + j, pos: {x * 1.0, 5.5 + j}}))
        end

        deep =
          for _ <- 1..250, reduce: 0.0 do
            deep ->
              :ok = :boids.step(world, 0.05)
              rows = :boids.snapshot(world)

              pairs =
                for %{id: a, pos: p} <- rows, %{id: b, pos: q} <- rows, a < b, do: 1.0 - :boids_vec.dist(p, q)

              max(deep, Enum.max(pairs))
          end

        :boids.stop_world(world)
        deep
      end

      # The radius is 0.5: bodies that are not blocked go through each other.
      assert overlap.(%{radius: 0.5}) > 0.9
      # Two blocked bodies that move in the same step can overlap, by the movement of one step
      # at most: 2.0 * 0.05.
      assert overlap.(%{radius: 0.5, blocked: true}) < 0.1 + 1.0e-6
    end
  end
end
