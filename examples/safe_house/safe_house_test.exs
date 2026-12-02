defmodule BoidsExamples.SafeHouseTest do
  # The game Safe House: the town and its two grids, the survivors that
  # follow the runner, the safe house, the zombies and their choice, the
  # call, the bite, and the dawn.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene
  alias BoidsExamples.Games.SafeHouse, as: House
  alias BoidsExamples.Games.SafeHouse.{Director, Zombie}

  # Start a night in a process of its own, as a visitor. The night stops
  # with that process.
  defp run(options) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(House, options)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
  end

  # Wait until the function gives a true value, for 10 seconds at most.
  defp wait(fun, what, tries \\ 200) do
    case fun.() do
      value when value in [false, nil] ->
        if tries == 0, do: flunk("No #{what} in 10 seconds.")
        Process.sleep(50)
        wait(fun, what, tries - 1)

      value ->
        value
    end
  end

  defp status(scene), do: Director.status(scene.director)
  defp rows(scene), do: :boids.snapshot(scene.space, :local)
  defp group(scene, group), do: for(%{group: ^group} = row <- rows(scene), do: row)
  defp runner(scene), do: Enum.find(rows(scene), &(&1.id == :runner))

  # Walk the runner to each point in turn, as a person with the keys.
  defp walk(scene, points) do
    for {x, y} <- points do
      wait(
        fn ->
          {rx, ry} = runner(scene).pos
          {dx, dy} = {x - rx, y - ry}

          if dx * dx + dy * dy < 4 do
            Director.input(scene.director, %{"keys" => []})
          else
            keys =
              if(dx > 1, do: ["right"], else: []) ++
                if(dx < -1, do: ["left"], else: []) ++
                if(dy > 1, do: ["up"], else: []) ++ if(dy < -1, do: ["down"], else: [])

            Director.input(scene.director, %{"keys" => keys})
            false
          end
        end,
        "runner at #{x}, #{y}"
      )
    end
  end

  @quiet %{zombies: [], every: 1000}

  test "a night has the town, the safe house, the houses with their survivors, the zombies and the runner" do
    scene = run(%{})
    header = Scene.header(scene)
    assert header.box == [160, 90]
    assert header.ground == "night"

    assert Enum.map(header.kinds, & &1.name) == [
             "hiding survivors",
             "survivors that follow",
             "survivors in panic",
             "survivors alone",
             "saved survivors",
             "runner",
             "zombies"
           ]

    [haven | houses] = header.zones
    assert haven == [5, 35, 25, 55, "cool", "Safe house"]
    assert Enum.sort(for z <- houses, do: List.last(z)) == ["5 hiding", "5 hiding", "6 hiding"]
    assert header.walls != []

    assert Enum.frequencies_by(rows(scene), & &1.group) == %{hiding: 16, horde: 5, runner: 1}
    assert House.safe?(runner(scene).pos)

    status = status(scene)
    assert [["Saved", "0 of 16"], ["Herd", 0], ["Hiding", 16], ["Lost", 0], ["Dawn", _]] = status.r
    assert status.x.phase == :night

    # A moment and the header are JSON for the page.
    moment = Scene.frame(scene, 1)
    assert length(moment.b) == 22 * 6
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))
    assert is_binary(IO.iodata_to_binary(:json.encode(header)))
  end

  test "the people walk through the doors, and the zombies do not" do
    town = House.town()
    horde = House.horde()
    haven = {15.0, 45.0}
    haven_door = {27.5, 42.5}

    for {name, ring} <- House.houses() do
      {_, _, [{i, j} | _]} = ring
      door = {i * 5 + 2.5, j * 5 + 2.5}
      {x0, y0, x1, y1} = House.inside(ring)
      room = {(x0 + x1) / 2, (y0 + y1) / 2}
      assert :boids_grid.walkable(town, door) and :boids_grid.walkable(town, room), "#{name}"
      refute :boids_grid.walkable(horde, door) or :boids_grid.walkable(horde, room), "#{name}"
    end

    assert :boids_grid.walkable(town, haven) and :boids_grid.walkable(town, haven_door)
    refute :boids_grid.walkable(horde, haven) or :boids_grid.walkable(horde, haven_door)

    # The zombies come in at open streets, and start in open streets.
    for pos <- House.edges() ++ House.streets(), do: assert(:boids_grid.walkable(horde, pos), inspect(pos))

    # The walls of the page are the blocked cells of the town.
    area = Enum.sum(for [x0, y0, x1, y1] <- House.wall_boxes(), do: (x1 - x0) * (y1 - y0))
    {cols, rows} = :boids_grid.size(town)
    blocked = Enum.count(for i <- 0..(cols - 1), j <- 0..(rows - 1), :boids_grid.blocked(town, {i, j}), do: 1)
    assert area == blocked * 25
  end

  test "a hiding survivor follows the runner that comes near, and the herd follows the runner into the safe house" do
    scene =
      run(Map.merge(@quiet, %{survivors_at: [{:north, {72.0, 70.0}}, {:north, {68.0, 72.0}}], runner: {70.0, 56.0}}))

    Process.sleep(500)
    # The runner is far: the survivors hide.
    assert length(group(scene, :hiding)) == 2

    walk(scene, [{70.0, 66.0}])
    wait(fn -> status(scene).x.herd == 2 end, "herd")
    assert Enum.all?(group(scene, :herd), &(&1.data.mode == :follow))
    # The page draws a survivor that follows with its own color.
    assert {1, _angle, 0} = House.look(scene, hd(group(scene, :herd)))

    walk(scene, [{70.0, 55.0}, {50.0, 55.0}, {35.0, 45.0}, {14.0, 45.0}])
    status = wait(fn -> (status(scene).x.phase == :done && status(scene)) || nil end, "end of the night")
    assert status.x.saved == 2 and status.x.total == 2 and status.x.lost == 0
    assert length(group(scene, :saved)) == 2
  end

  test "a survivor in panic far from the runner waits alone, and follows again when the runner calls" do
    scene = run(Map.merge(@quiet, %{survivors_at: [{:north, {72.0, 70.0}}], runner: {70.0, 66.0}}))
    wait(fn -> status(scene).x.herd == 1 end, "herd")
    [survivor] = group(scene, :herd)
    pid = :boids.whereis(scene.space, survivor.id)

    # The runner walks away while the survivor panics.
    scare =
      spawn_link(fn ->
        for _ <- Stream.cycle([:scare]) do
          :gen_boid.cast(pid, :scare)
          Process.sleep(300)
        end
      end)

    walk(scene, [{70.0, 55.0}, {50.0, 55.0}])
    Process.unlink(scare)
    Process.exit(scare, :kill)
    wait(fn -> match?([%{data: %{mode: :alone}}], group(scene, :herd)) end, "survivor alone")

    # The runner comes back a little, and calls from the street.
    walk(scene, [{62.0, 57.0}])
    Director.input(scene.director, %{"call" => true})
    wait(fn -> match?([%{data: %{mode: :follow}}], group(scene, :herd)) end, "survivor that follows again")
    assert status(scene).x.calls == 1
    # The runner calls again only after some time.
    Director.input(scene.director, %{"call" => true})
    assert status(scene).x.calls == 1
  end

  test "a call is a noise: the zombies near the runner go to its place" do
    scene = run(%{survivors_at: [], zombies: [{100.0, 45.0}], every: 1000, runner: {110.0, 62.0}})
    Director.input(scene.director, %{"call" => true})

    [zombie] =
      wait(fn -> match?([%{data: %{target: {_, _}}}], group(scene, :horde)) && group(scene, :horde) end, "noise")

    assert :boids_vec.dist(zombie.data.target, {110.0, 62.0}) < 1
  end

  test "a zombie picks the survivor of the herd with the fewest survivors near it" do
    near = fn id, pos, dist -> %{id: id, group: :herd, pos: pos, dist: dist} end

    neighbors = [
      near.(:a, {10.0, 10.0}, 4.0),
      near.(:b, {11.0, 10.0}, 5.0),
      near.(:c, {12.0, 11.0}, 6.0),
      near.(:alone, {30.0, 30.0}, 20.0),
      %{id: :runner, group: :runner, pos: {9.0, 9.0}, dist: 3.0}
    ]

    assert Zombie.pick(neighbors).id == :alone
    # With the same count of survivors near, the nearest one.
    assert Zombie.pick(Enum.take(neighbors, 1) ++ [near.(:far, {40.0, 40.0}, 30.0)]).id == :a
    assert Zombie.pick([%{id: :runner, group: :runner, pos: {0.0, 0.0}, dist: 1.0}]) == nil
  end

  test "a bitten survivor becomes a zombie" do
    scene = run(Map.merge(@quiet, %{survivors_at: [{:north, {72.0, 70.0}}], runner: {70.0, 66.0}}))
    wait(fn -> status(scene).x.herd == 1 end, "herd")
    [survivor] = group(scene, :herd)
    :gen_boid.cast(:boids.whereis(scene.space, survivor.id), :bitten)
    wait(fn -> status(scene).x.lost == 1 end, "bite")
    # The survivor is a zombie now.
    assert group(scene, :herd) == []
    assert [_zombie] = group(scene, :horde)
    # With no survivor outside the safe house, the night ends.
    wait(fn -> status(scene).x.phase == :done end, "end of the night")
  end

  test "zombies come from the edges, up to the most zombies" do
    scene = run(%{survivors_at: [{:north, {72.0, 70.0}}], zombies: [], every: 0.2, most: 3})
    wait(fn -> length(group(scene, :horde)) == 3 end, "zombies")
    Process.sleep(600)
    assert length(group(scene, :horde)) == 3
  end

  test "the dawn ends the night, and go starts a new night" do
    scene = run(Map.merge(@quiet, %{dawn: 1}))
    status = wait(fn -> (status(scene).x.phase == :done && status(scene)) || nil end, "dawn")
    assert status.x.saved == 0 and status.x.total == 16
    assert List.last(status.r) == ["Dawn", "Done"]

    # Keys do nothing after the end of the night.
    Director.input(scene.director, %{"keys" => ["left"]})
    Director.input(scene.director, %{"go" => true})
    status = status(scene)
    assert status.x.phase == :night and status.x.saved == 0 and status.x.herd == 0
    assert length(group(scene, :hiding)) == 16
  end
end
