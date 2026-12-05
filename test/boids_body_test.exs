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
               %{blocked: false, opacity: 0.0, speed: 1.0, traction: 1.0, cost: 1.0, data: :undefined}

      assert :boids_body.terrain(blocked: true) ==
               %{blocked: true, opacity: 1.0, speed: 1.0, traction: 1.0, cost: :infinity, data: :undefined}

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
               %{blocked: false, opacity: 0.0, speed: 1.0, traction: 1.0, cost: 1.0, data: :undefined}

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
end
