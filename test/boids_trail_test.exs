defmodule BoidsTrailTest do
  # A trail: the field of a world to a goal that moves.
  use ExUnit.Case, async: true
  import Boids.Helpers

  # A wall with a way around its end.
  @rows [
    ".........",
    "....#....",
    "....#....",
    "....#...."
  ]

  setup do
    {:ok, world} = :boids.start_world(bounds: {{0, 0}, {9, 4}}, defaults: %{tick: :manual, grid: :land})
    on_exit(fn -> :boids.stop_world(world) end)
    land = :boids_grid.from_rows(@rows, [])
    :ok = :boids.set_grid(world, :land, land)
    %{world: world, land: land}
  end

  # The number of the changes of the grids and the fields of a world.
  defp changes(world), do: :atomics.get(:boids.space(world).changes, 1)

  defp goals(world, name) do
    with {:ok, field} <- :boids.field(world, name), do: :boids_field.goals(field)
  end

  test "makes a new field only when a goal is in another cell", %{world: world, land: land} do
    # The code of the docs of the module.
    {:ok, dog} = :boids.add(world, pos: {1.5, 3.5}, rules: [{:flow, 1.0, %{field: {:named, :to_cat}}}])
    trail0 = :boids_trail.new(world, :to_cat, %{grid: :land, limit: 40})
    assert :boids.field(world, :to_cat) == :error
    trail1 = :boids_trail.lead(trail0, [{7.5, 3.5}])
    assert :boids.field(world, :to_cat) == {:ok, :boids_field.new(land, [{7, 3}], limit: 40)}
    count = changes(world)
    assert ^trail1 = :boids_trail.lead(trail1, [{7.9, 3.1}])
    assert changes(world) == count
    trail2 = :boids_trail.lead(trail1, [{7.5, 2.5}])
    assert goals(world, :to_cat) == [{7, 2}]

    # The dog goes around the wall to the cat.
    for _ <- 1..200, do: :boids.step(world, 0.05)
    {:ok, %{pos: {x, _}}} = :boids.lookup(world, dog)
    assert x > 5

    trail3 = :boids_trail.lead(trail2, [])
    assert :boids.field(world, :to_cat) == :error
    count = changes(world)
    assert ^trail3 = :boids_trail.lead(trail3, [])
    assert changes(world) == count
  end

  test "makes a new field when the grid changed", %{world: world} do
    trail = :boids_trail.new(world, :to_cat, grid: :land, margin: [2])
    trail = :boids_trail.lead(trail, [{7.5, 3.5}])
    {:ok, before} = :boids.field(world, :to_cat)
    :ok = :boids.set_terrain(world, :land, [{4, 3}], %{})
    trail = :boids_trail.lead(trail, [{7.5, 3.5}])
    {:ok, land} = :boids.grid(world, :land)
    {:ok, field} = :boids.field(world, :to_cat)
    assert field == :boids_field.new(land, [{7, 3}], margin: [2])
    assert :boids_field.distance(field, {1.5, 3.5}) < :boids_field.distance(before, {1.5, 3.5})

    # Another grid or another field of the world is no change for the trail.
    :ok = :boids.set_grid(world, :sea, land)
    count = changes(world)
    trail = :boids_trail.lead(trail, [{7.5, 3.5}])
    assert changes(world) == count

    # With no grid, there is no field. It comes again with the grid.
    :ok = :boids.remove_grid(world, :land)
    trail = :boids_trail.lead(trail, [{7.5, 3.5}])
    assert :boids.field(world, :to_cat) == :error
    :ok = :boids.set_grid(world, :land, land)
    _ = :boids_trail.lead(trail, [{7.5, 3.5}])
    assert goals(world, :to_cat) == [{7, 3}]
  end

  test "has many goals, also in walls and outside the grid", %{world: world} do
    trail = :boids_trail.new(world, :to_herd, grid: :land)
    trail = :boids_trail.lead(trail, [{7.5, 3.5}, {0.5, 0.5}, {7.2, 3.2}])
    assert goals(world, :to_herd) == [{0, 0}, {7, 3}]
    # The wall is at x from 4 to 5: the nearest place is on its right.
    trail = :boids_trail.lead(trail, [{4.9, 2.5}])
    assert goals(world, :to_herd) == [{5, 2}]
    _ = :boids_trail.lead(trail, [{12.0, 1.5}, {-3, -3}])
    assert goals(world, :to_herd) == [{0, 0}, {8, 1}]
  end

  test "works on hexagons, and with the space of a world" do
    {:ok, world} = :boids.start_world(bounds: {{0, 0}, {20, 20}})
    on_exit(fn -> :boids.stop_world(world) end)
    space = :boids.space(world)
    map = :boids_grid.new(size: {10, 10}, shape: {:hex, :pointy, :odd}, blocked: [{3, 3}])
    trail = :boids_trail.new(space, {:to, 1}, grid: :map)
    # No grid yet.
    trail = :boids_trail.lead(trail, [{5, 5}])
    assert :boids.field(space, {:to, 1}) == :error
    :ok = :boids.set_grid(world, :map, map)
    trail = :boids_trail.lead(trail, [:boids_grid.center(map, {6, 5})])
    assert goals(world, {:to, 1}) == [{6, 5}]
    _ = :boids_trail.lead(trail, [:boids_grid.center(map, {3, 3})])
    assert [{i, j}] = goals(world, {:to, 1})
    assert {i, j} != {3, 3}
    assert :boids_vec.dist(:boids_grid.center(map, {i, j}), :boids_grid.center(map, {3, 3})) < 1.01
  end

  test "a grid with no open cell has no place for a goal", %{world: world} do
    :ok = :boids.set_grid(world, :land, :boids_grid.new(size: {2, 1}, blocked: [{0, 0}, {1, 0}]))
    trail = :boids_trail.new(world, :to_cat, grid: :land)
    _ = :boids_trail.lead(trail, [{0.5, 0.5}])
    assert :boids.field(world, :to_cat) == :error
  end

  test "refuses bad options before the first field", %{world: world} do
    for {options, reason} <- [
          {[], {:grid, :undefined}},
          {[grid: :land, limit: 0], {:limit, 0}},
          {[grid: :land, margin: 2], {:margin, 2}},
          {[grid: :land, exact: -1], {:exact, -1}},
          {[grid: :land, speed: 1], {:speed, 1}}
        ] do
      assert catch_error(:boids_trail.new(world, :to_cat, options)) == {:bad_option, reason}
    end
  end

  test "the fields of a trail are on each node after a save", %{world: world} do
    # The world has the last field as each other field.
    trail = :boids_trail.new(world, :to_cat, grid: :land)
    _ = :boids_trail.lead(trail, [{7.5, 3.5}])
    {:ok, other} = :boids.start_world([])
    on_exit(fn -> :boids.stop_world(other) end)
    {:ok, _} = :boids.import(other, :boids.export(world))
    assert eventually(fn -> goals(other, :to_cat) == [{7, 3}] end)
  end
end
