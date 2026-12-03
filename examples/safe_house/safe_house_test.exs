defmodule BoidsExamples.SafeHouseTest do
  # The game Safe House: the town and its two grids, the survivors that
  # follow the runner, the safe house, the zombies and their choice, the
  # call, the bite, and the dawn.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene
  alias BoidsExamples.Games.SafeHouse, as: House
  alias BoidsExamples.Games.SafeHouse.{Director, Survivor, Zombie}

  # Start a night in a process of its own, as a visitor. The night stops
  # with that process.
  defp run(options) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(House, Map.merge(%{town: :classic}, options))})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
  end

  # Wait until the function gives a true value, for 10 seconds at most
  # (200 tries).
  defp wait(fun, what, tries \\ 200) do
    case fun.() do
      value when value in [false, nil] ->
        if tries == 0, do: flunk("No #{what} in time.")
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

  # A tap on a place: the runner walks there around the walls.
  defp to(scene, {x, y}) do
    Director.input(scene.director, %{"to" => [x, y]})
    Process.sleep(200)
    wait(fn -> status(scene).x.to == nil end, "runner at #{x}, #{y}", 600)
  end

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
             "zombies",
             "zombies that hunt",
             "zombies that leave"
           ]

    [haven | houses] = header.zones
    assert haven == [5, 35, 25, 55, "cool", "Safe house"]
    assert Enum.sort(for z <- houses, do: List.last(z)) == ["5 hiding", "5 hiding", "6 hiding"]
    assert header.walls != []

    assert Enum.frequencies_by(rows(scene), & &1.group) == %{hiding: 16, horde: 5, runner: 1}
    assert House.safe?(runner(scene).pos)

    status = status(scene)
    assert [["Saved", "0 of 16"], ["Herd", 0], ["Hiding", 16], ["Lost", 0], ["Lures", 2], ["Dawn", _]] = status.r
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

  test "near the door of the safe house, the herd goes in by itself, and the runner can stay outside" do
    survivors = for y <- [68.0, 72.0, 76.0], do: {:north, {72.0, y}}
    scene = run(Map.merge(@quiet, %{survivors_at: survivors, runner: {72.0, 64.0}}))
    wait(fn -> status(scene).x.herd == 3 end, "herd")

    # The runner stops in the street, near the door, and does not go in.
    walk(scene, [{70.0, 55.0}, {50.0, 52.0}, {38.0, 50.0}])
    status = wait(fn -> (status(scene).x.phase == :done && status(scene)) || nil end, "end of the night")
    assert status.x.saved == 3 and status.x.lost == 0
    refute House.safe?(runner(scene).pos)
  end

  test "a tap sends the runner to a place around the walls, and a key stops the walk" do
    # One survivor hides far away, so the night goes on.
    scene = run(Map.merge(@quiet, %{survivors_at: [{:north, {72.0, 78.0}}], runner: {55.0, 37.0}}))

    # A place in the south house: the way goes through its door.
    Director.input(scene.director, %{"to" => [80, 15]})
    wait(fn -> status(scene).x.to == [80.0, 15.0] end, "walk")
    wait(fn -> :boids_vec.dist(runner(scene).pos, {80.0, 15.0}) <= 1.5 end, "runner at the place")
    # At the place, the runner stops, and the page has no place to draw.
    wait(fn -> status(scene).x.to == nil end, "end of the walk")

    # A tap in a wall gives the nearest open place. A key stops the walk.
    Director.input(scene.director, %{"to" => [62.5, 2.5]})
    wait(fn -> status(scene).x.to != nil end, "walk")
    assert :boids_grid.walkable(House.town(), List.to_tuple(status(scene).x.to))
    Director.input(scene.director, %{"keys" => ["up"]})
    wait(fn -> status(scene).x.to == nil end, "stop")
  end

  # A try can take 20 seconds, and the test tries up to 4 times.
  @tag timeout: 180_000
  test "a survivor in panic far from the runner waits alone, and follows again when the runner calls" do
    # The east house is far from the safe house: a survivor in panic does
    # not run into it. The runner leads the survivor out to the street
    # first: a survivor that is alone in a house hides there.
    scene = run(Map.merge(@quiet, %{survivors_at: [{:east, {140.0, 47.0}}], runner: {136.0, 47.0}}))
    wait(fn -> status(scene).x.herd == 1 end, "herd")
    [%{id: id}] = group(scene, :herd)
    pid = :boids.whereis(scene.space, id)
    survivor = fn -> Enum.find(rows(scene), &(&1.id == id)) end
    apart = fn -> :boids_vec.dist(survivor.().pos, runner(scene).pos) end

    # The survivor panics again and again, and the runner runs away. A
    # survivor in panic runs at random: when it hides in a house at the
    # end, the runner takes it to the street again, and tries again.
    alone =
      Enum.find_value(1..4, fn _ ->
        to(scene, survivor.().pos)
        wait(fn -> survivor.().data.mode == :follow end, "survivor that follows")
        to(scene, {110, 45})
        wait(fn -> elem(survivor.().pos, 0) < 120 end, "survivor in the street")

        scare =
          spawn_link(fn ->
            for _ <- Stream.cycle([:scare]) do
              :gen_boid.cast(pid, :scare)
              Process.sleep(300)
            end
          end)

        Director.input(scene.director, %{"keys" => ["run"]})
        to(scene, {70, 52})
        Director.input(scene.director, %{"keys" => []})
        wait(fn -> apart.() > 30 end, "survivor far from the runner")
        Process.unlink(scare)
        Process.exit(scare, :kill)
        wait(fn -> survivor.().data.mode in [:alone, :hiding] end, "survivor alone")
        Process.sleep(300)
        survivor.().data.mode == :alone
      end)

    assert alone

    # The runner comes back, but not near, and calls from the street.
    to(scene, survivor.().pos)
    wait(fn -> apart.() <= 28 end, "runner back")
    to(scene, runner(scene).pos)
    Director.input(scene.director, %{"call" => true})
    wait(fn -> survivor.().data.mode == :follow end, "survivor that follows again")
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

  test "a zombie sees a survivor through a door, but not through a wall" do
    survivor = %{id: :s, group: :herd, pos: {15.0, 47.0}, dist: 20.0}
    # From the street in front of the door of the safe house: the door is open.
    assert [%{id: :s}] = Zombie.seen([survivor], {35.0, 47.0}, 25)
    # From the street above the safe house: its wall is on the line.
    assert [] = Zombie.seen([%{survivor | pos: {15.0, 45.0}}], {15.0, 62.0}, 25)
    # Too far.
    assert [] = Zombie.seen([%{survivor | dist: 30.0}], {35.0, 47.0}, 25)
  end

  test "the page gets the doors: the safe house, and a door of each house to its street" do
    doors = Scene.header(run(@quiet)).doors
    assert length(doors) == 4
    assert [25, 40, 30, 55, 1, 0, "safe"] in doors
    assert Enum.count(doors, &(List.last(&1) == "house")) == 3
  end

  test "with no sight and no noise, a zombie loses interest and leaves" do
    scene = run(%{survivors_at: [], zombies: [{100.0, 45.0}], every: 1000, runner: {110.0, 62.0}})
    Director.input(scene.director, %{"call" => true})
    wait(fn -> match?([%{data: %{mode: :noise}}], group(scene, :horde)) end, "noise")
    # The runner stands still, so it makes no noise. The zombie searches,
    # then leaves.
    wait(fn -> match?([%{data: %{mode: :leave}}], group(scene, :horde)) end, "zombie that leaves", 400)
  end

  test "a zombie does not wait at a house for a survivor that it cannot reach" do
    scene =
      run(%{
        survivors_at: [{:north, {72.0, 71.0}}],
        zombies: [{72.0, 50.0}],
        every: 1000,
        runner: {72.0, 78.0}
      })

    # The survivor follows the runner in the house. The zombie sees it
    # through the door, and the house is closed to it.
    wait(fn -> match?([%{data: %{mode: mode}}] when mode in [:stalk, :chase], group(scene, :horde)) end, "hunt")
    wait(fn -> match?([%{data: %{mode: :leave}}], group(scene, :horde)) end, "zombie that gives up", 400)
    assert status(scene).x.lost == 0
  end

  test "a lure: the next tap throws a can, and the zombies that hear it go there" do
    scene = run(%{survivors_at: [{:north, {72.0, 78.0}}], zombies: [{100.0, 57.0}], every: 1000, runner: {50.0, 57.0}})
    assert status(scene).x.lures == 2
    Director.input(scene.director, %{"aim" => true})
    wait(fn -> status(scene).x.aim end, "aim")
    Director.input(scene.director, %{"to" => [80, 57]})
    x = wait(fn -> status(scene).x.cans != [] && status(scene).x end, "lure")
    assert x.lures == 1 and x.aim == false and x.to == nil
    assert [[cx, cy, true]] = x.cans
    assert :boids_vec.dist({cx, cy}, {80.0, 57.0}) < 1

    [zombie] =
      wait(
        fn -> match?([%{data: %{mode: :noise}}], group(scene, :horde)) && group(scene, :horde) end,
        "zombie at the lure"
      )

    assert :boids_vec.dist(zombie.data.target, {80.0, 57.0}) < 1

    # A throw goes 40 units from the runner at most.
    Director.input(scene.director, %{"aim" => true})
    Director.input(scene.director, %{"to" => [150, 57]})
    wait(fn -> status(scene).x.lures == 0 end, "second lure")
    [_, [fx, fy, _]] = status(scene).x.cans
    assert :boids_vec.dist({fx, fy}, {90.0, 57.0}) < 3

    # With no can left, Lure does nothing.
    Director.input(scene.director, %{"aim" => true})
    Process.sleep(100)
    assert status(scene).x.aim == false

    # The runner walks over the first can, and picks it up.
    Director.input(scene.director, %{"to" => [cx, cy]})
    wait(fn -> status(scene).x.lures == 1 end, "can picked up", 400)
    assert [[^fx, ^fy, _]] = status(scene).x.cans
  end

  test "the ring of noise: none when the runner stands, small when it walks, big when it runs" do
    scene = run(Map.merge(@quiet, %{survivors_at: [{:north, {72.0, 78.0}}], runner: {50.0, 57.0}}))
    wait(fn -> status(scene).x.noise == 0 end, "quiet")
    Director.input(scene.director, %{"keys" => ["right"]})
    wait(fn -> (n = status(scene).x.noise) >= 7 and n <= 8 end, "steps")
    Director.input(scene.director, %{"keys" => ["right", "run"]})
    wait(fn -> status(scene).x.noise >= 21 end, "running")
    Director.input(scene.director, %{"keys" => []})
  end

  test "a faster step makes a bigger noise" do
    assert Director.loudness(0.5) == 0.0
    assert Director.loudness(11.0) == 22.0
    assert Director.loudness(3.0) < Director.loudness(6.5)
    assert Director.loudness(6.5) < Director.loudness(8.0)
  end

  test "the survivors that follow make noise with their steps, and a survivor that waits makes almost none" do
    scene = run(Map.merge(@quiet, %{survivors_at: for(_ <- 1..3, do: {:north, {72.0, 75.0}}), runner: {72.0, 71.0}}))
    wait(fn -> status(scene).x.herd == 3 end, "herd")
    Director.input(scene.director, %{"to" => [100, 55]})
    wait(fn -> Enum.any?(status(scene).x.sounds, fn [_, _, r] -> r >= 5 end) end, "steps of the herd")
    wait(fn -> status(scene).x.to == nil end, "runner in the street")

    # Stay: the herd waits at its place, and is quiet.
    Director.input(scene.director, %{"stay" => true})
    wait(fn -> Enum.all?(group(scene, :herd), &(&1.data.mode == :wait)) end, "herd that waits")
    assert status(scene).x.stays == 1
    wait(fn -> Enum.all?(status(scene).x.sounds, fn [_, _, r] -> r < 3 end) end, "quiet herd")
  end

  test "Stay: the herd waits, and follows again when the runner goes away and comes back to touch it" do
    scene = run(Map.merge(@quiet, %{survivors_at: for(_ <- 1..3, do: {:north, {72.0, 75.0}}), runner: {72.0, 71.0}}))
    wait(fn -> status(scene).x.herd == 3 end, "herd")
    Director.input(scene.director, %{"to" => [100, 55]})
    wait(fn -> status(scene).x.to != nil end, "walk")
    wait(fn -> status(scene).x.to == nil end, "runner in the street")
    Director.input(scene.director, %{"stay" => true})
    wait(fn -> Enum.all?(group(scene, :herd), &(&1.data.mode == :wait)) end, "herd that waits")
    Process.sleep(1000)
    {hx, hy} = hd(group(scene, :herd)).pos

    # The runner goes away: the herd stays.
    Director.input(scene.director, %{"to" => [100, 80]})
    wait(fn -> status(scene).x.to != nil end, "walk away")
    wait(fn -> status(scene).x.to == nil end, "runner away", 400)
    assert Enum.all?(group(scene, :herd), &(&1.data.mode == :wait and :boids_vec.dist(&1.pos, {hx, hy}) < 8))

    # The runner comes back and touches the herd.
    Director.input(scene.director, %{"to" => [hx, hy]})
    wait(fn -> Enum.all?(group(scene, :herd), &(&1.data.mode == :follow)) end, "herd that follows again", 400)
  end

  test "Stay in a house: the herd hides there, and no zombie sees it" do
    scene = run(Map.merge(@quiet, %{survivors_at: for(_ <- 1..3, do: {:north, {72.0, 75.0}}), runner: {72.0, 71.0}}))
    wait(fn -> status(scene).x.herd == 3 end, "herd")
    Director.input(scene.director, %{"stay" => true})
    wait(fn -> status(scene).x.hiding == 3 and status(scene).x.herd == 0 end, "herd that hides")
  end

  test "a zombie gives up a long hunt also when it changes its prey, and then does not come back to the noises and lures there" do
    {:ok, start} = Zombie.init({50.0, 50.0})

    boid = fn mode, hunt ->
      %{
        :boids_boid.new(start)
        | state: %{
            mode: mode,
            target: nil,
            noise: nil,
            interest: 100,
            rest: 0,
            hunt: hunt,
            bored: 0,
            gave_up: nil,
            forget: 0
          }
      }
    end

    near = fn id, pos -> %{id: id, group: :herd, pos: pos, dist: :boids_vec.dist(pos, {50.0, 50.0})} end
    seen = %{neighbors: [near.(:a, {55.0, 50.0}), near.(:b, {50.0, 55.0})], lookup: fn _ -> :error end}
    {:ok, hunts} = Zombie.handle_decide(seen, boid.(:stalk, 10))
    assert hunts.state.mode == :chase and hunts.state.hunt == 11

    {:ok, gives_up} = Zombie.handle_decide(seen, boid.(:stalk, House.steps(12000)))
    assert gives_up.state.mode == :leave
    assert gives_up.state.gave_up == {50.0, 50.0} and gives_up.state.forget > 0

    # A noise or a lure near that place does not bring it back. One far
    # from it does.
    {:noreply, deaf} = Zombie.handle_cast({:noise, {56.0, 50.0}}, gives_up)
    assert deaf.state.noise == nil
    {:noreply, deaf} = Zombie.handle_cast({:lure, {56.0, 50.0}}, gives_up)
    assert deaf.state.noise == nil
    {:noreply, far} = Zombie.handle_cast({:noise, {90.0, 50.0}}, gives_up)
    assert far.state.noise == {90.0, 50.0}
    {:noreply, lured} = Zombie.handle_cast({:lure, {90.0, 50.0}}, gives_up)
    assert lured.state.noise == {90.0, 50.0}
  end

  test "a call does not stop a panic while a zombie is near the survivor" do
    {:ok, start} = Survivor.init(%{pos: {100.0, 55.0}, house: :north, director: self()})
    boid = :boids_boid.new(start)
    boid = %{boid | state: %{boid.state | mode: :panic, timer: 10}, data: %{mode: :panic, house: :north}}
    runner = %{id: :runner, group: :runner, pos: {104.0, 55.0}, dist: 4.0, data: %{}}
    zombie = %{id: :z, group: :horde, pos: {100.0, 65.0}, dist: 10.0, data: %{}}
    {:noreply, called} = Survivor.handle_cast({:call, {104.0, 55.0}}, boid)
    assert called.state.mode == :panic

    {:ok, still} = Survivor.handle_decide(%{neighbors: [runner, zombie]}, called)
    assert still.state.mode == :panic
    {:ok, calm} = Survivor.handle_decide(%{neighbors: [runner]}, called)
    assert calm.state.mode == :follow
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
    # The east house is far from the safe house: a survivor in panic does
    # not run into it.
    scene = run(Map.merge(@quiet, %{survivors_at: [{:east, {140.0, 47.0}}], runner: {136.0, 47.0}}))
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

  # The way from the back door into the block.
  defp inward(%{exit: exit}), do: %{e: {-1, 0}, w: {1, 0}, n: {0, -1}, s: {0, 1}}[exit]

  defp from_back(plan, steps) do
    {bx, by} = House.back_door(plan)
    {dx, dy} = inward(plan)
    {bx + steps * dx, by + steps * dy}
  end

  test "the route goes through the big town from one side to the other, and it can turn" do
    for seed <- 1..40 do
      route = House.route(seed)
      assert route == House.route(seed)
      assert length(route) in 4..7
      blocks = Enum.map(route, & &1.block)
      assert length(Enum.uniq(blocks)) == length(blocks)
      assert Enum.all?(blocks, fn {c, r} -> c in 0..3 and r in 0..3 end)

      for [a, b] <- Enum.chunk_every(route, 2, 1, :discard) do
        {c, r} = a.block
        assert b.block == %{n: {c, r + 1}, s: {c, r - 1}, e: {c + 1, r}, w: {c - 1, r}}[a.exit]
        assert b.entry == %{n: :s, s: :n, e: :w, w: :e}[a.exit]
      end

      # The route comes in and goes out at the edges of the big town.
      first = hd(route)
      last = List.last(route)
      assert first.exit != first.entry and last.exit == %{n: :s, s: :n, e: :w, w: :e}[first.entry]
    end

    # Some routes turn, thus the safe house is not always at one edge.
    exits = for seed <- 1..40, leg <- House.route(seed), into: MapSet.new(), do: leg.exit
    assert exits == MapSet.new([:n, :s, :e, :w])
  end

  test "a block: the same seed gives the same block, and the runner reaches each house and the safe house" do
    for seed <- 1..12, route = House.route(seed), number <- 1..length(route) do
      plan = House.generate(seed, number)
      assert plan == House.generate(seed, number)
      assert plan.chain and map_size(plan.houses) == 3 and plan.back != []
      assert plan.last == (number == length(route))
      town = House.town(plan)
      horde = House.horde(plan)
      field = :boids_field.new(town, [:boids_grid.cell(town, plan.start)])
      {x0, y0, x1, y1} = House.haven(plan)
      {sx, sy} = plan.start

      # The runner comes in at the edge of the entry, and the back door of
      # the safe house is in the edge of the exit.
      assert %{w: sx < 5, e: sx > 155, s: sy < 5, n: sy > 85}[plan.entry]
      {bx, by} = House.back_door(plan)
      assert %{w: bx < 5, e: bx > 155, s: by < 5, n: by > 85}[plan.exit]
      assert :boids_field.path(field, {(x0 + x1) / 2, (y0 + y1) / 2}) != []

      for {_name, ring} <- plan.houses do
        {x0, y0, x1, y1} = House.inside(ring)
        assert :boids_field.path(field, {(x0 + x1) / 2, (y0 + y1) / 2}) != []
        refute :boids_grid.walkable(horde, {(x0 + x1) / 2, (y0 + y1) / 2})
      end

      # The zombies start and come in far from the runner.
      for pos <- plan.streets ++ plan.edges do
        assert :boids_grid.walkable(horde, pos)
        assert :boids_vec.dist(pos, plan.start) >= 40
      end

      # The runner comes in across from the back door of the last block.
      if number > 1 do
        {bx, by} = House.back_door(House.generate(seed, number - 1))
        if plan.entry in [:e, :w], do: assert(abs(sy - by) <= 5), else: assert(abs(sx - bx) <= 5)
      end
    end
  end

  test "the back door of the safe house goes to the next block, and the saved survivors count for the run" do
    plan = House.generate(5, 1)
    {bx, by} = House.back_door(plan)
    survivors = [{:west, from_back(plan, 12)}]
    scene = run(Map.merge(@quiet, %{town: :random, seed: 5, survivors_at: survivors, runner: from_back(plan, 14)}))
    assert status(scene).x.town == 1 and status(scene).x.chain
    wait(fn -> status(scene).x.saved == 1 end, "saved survivor")
    Director.input(scene.director, %{"to" => [bx, by]})
    status = wait(fn -> (status(scene).x.town == 2 && status(scene)) || nil end, "next block")
    assert status.x.phase == :night and status.x.run_saved == 1 and status.x.saved == 0
    assert status.x.walls == House.wall_boxes(House.generate(5, 2))
    assert List.to_tuple(status.x.runner) == House.generate(5, 2).start
    assert hd(status.r) == ["Block", "2 of #{length(House.route(5))}"]
    assert status.x.map.at == 1 and length(status.x.map.path) == length(House.route(5))
  end

  test "the back door of the last block goes out of the big town, and the run is won" do
    last = length(House.route(5))
    plan = House.generate(5, last)
    {bx, by} = House.back_door(plan)
    assert List.last(House.door_boxes(plan)) |> List.last() == "out"
    scene = run(Map.merge(@quiet, %{town: :random, seed: 5, block: last, runner: from_back(plan, 14)}))
    Director.input(scene.director, %{"to" => [bx, by]})
    status = wait(fn -> (status(scene).x.phase == :done && status(scene)) || nil end, "out of the big town")
    assert status.x.out and status.x.town == last
  end

  test "a call at the back door takes the saved survivors near it to the next block, and they count only when saved again" do
    plan = House.generate(5, 1)
    {bx, by} = House.back_door(plan)
    {dx, dy} = inward(plan)
    {sx, sy} = {abs(dy) * 3, abs(dx) * 3}
    # Near the door to the street: a survivor that leaves does not go into
    # the safe house again.
    {ax, ay} = from_back(plan, 17)
    survivors = [{:west, {ax + sx, ay + sy}}, {:west, {ax - sx, ay - sy}}]
    scene = run(Map.merge(@quiet, %{town: :random, seed: 5, survivors_at: survivors, runner: from_back(plan, 8)}))
    wait(fn -> status(scene).x.saved == 2 end, "saved survivors")

    # The call at the back door: the saved survivors follow the runner,
    # and are not saved again in the safe house.
    Director.input(scene.director, %{"call" => true})
    wait(fn -> status(scene).x.herd == 2 end, "survivors that leave")
    Process.sleep(500)
    assert status(scene).x.saved == 0

    Director.input(scene.director, %{"to" => [bx, by]})
    status = wait(fn -> (status(scene).x.town == 2 && status(scene)) || nil end, "next block")
    # Two survivors of the next block, and the two that came along.
    assert status.x.total == 4 and status.x.carried == 2 and status.x.herd == 2
    assert status.x.run_saved == 0 and status.x.run_total == 4
    assert Enum.all?(group(scene, :herd), &(&1.data.mode == :follow))
  end

  test "the survivors that go out of the big town with the runner are saved" do
    last = length(House.route(5))
    plan = House.generate(5, last)
    {bx, by} = House.back_door(plan)
    survivors = [{:west, from_back(plan, 12)}]

    scene =
      run(
        Map.merge(@quiet, %{town: :random, seed: 5, block: last, survivors_at: survivors, runner: from_back(plan, 8)})
      )

    wait(fn -> status(scene).x.saved == 1 end, "saved survivor")
    Director.input(scene.director, %{"call" => true})
    wait(fn -> status(scene).x.herd == 1 end, "survivor that leaves")
    Director.input(scene.director, %{"to" => [bx, by]})
    status = wait(fn -> (status(scene).x.phase == :done && status(scene)) || nil end, "out of the big town")
    assert status.x.out and status.x.run_saved == 1 and status.x.run_total == 1
  end

  test "at the dawn, a runner in the safe house goes to the next block, and a runner outside ends the run" do
    {x0, y0, x1, y1} = House.haven(House.generate(5, 1))
    scene = run(Map.merge(@quiet, %{town: :random, seed: 5, dawn: 1, runner: {(x0 + x1) / 2, (y0 + y1) / 2}}))
    wait(fn -> status(scene).x.town == 2 end, "next block at the dawn")
    # In the next block, the runner is at the entry when the dawn comes.
    wait(fn -> status(scene).x.phase == :done end, "end of the run")
    assert status(scene).x.town == 2 and not status(scene).x.out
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
