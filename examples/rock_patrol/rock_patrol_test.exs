defmodule BoidsExamples.Games.RockPatrolTest do
  # Rock Patrol: the ship, the rocks, the drones and their bolts.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene

  # Start a scene in a process of its own. The scene stops with that process.
  defp scene(module, definition \\ nil) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(module, definition)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, result}, 5000
    {pid, result}
  end

  defp moments(scene, count) do
    for number <- 1..count do
      Process.sleep(Scene.tick())
      moment = Scene.frame(scene, number)
      assert rem(length(moment.b), 6) == 0
      assert Enum.all?(moment.b, &is_number/1)
      # The page gets JSON.
      assert is_binary(IO.iodata_to_binary(:json.encode(moment)))
      moment
    end
  end

  test "the game has a ship that takes the keys of a person" do
    {_pid, {:ok, scene}} = scene(BoidsExamples.Games.RockPatrol)

    assert Enum.map(Scene.header(scene).kinds, & &1.name) ==
             ["ship", "rocks", "drones", "queen", "shots", "bolts", "pieces"]

    [moment | _] = moments(scene, 3)
    assert [["Score", 0], ["Best", 0], ["Shield", 3], ["Ships lost", 0], ["Pilot", "autopilot"] | _] = moment.r
    assert %{hits: 0, wreck: false, safe: true} = moment.x
    kinds = moment.b |> Enum.chunk_every(6) |> Enum.frequencies_by(&Enum.at(&1, 4))
    assert %{0 => 1, 2 => 5, 3 => 1} = kinds

    # The keys make the person the pilot, and the ship shoots.
    assert Scene.input(scene, %{"keys" => ["thrust", "fire", "other"]}) == :ok
    after_keys = moments(scene, 8)
    assert Enum.any?(after_keys, fn moment -> ["Pilot", "you"] in moment.r end)
    assert Enum.any?(after_keys, fn moment -> moment.b |> Enum.chunk_every(6) |> Enum.any?(&(Enum.at(&1, 4) == 4)) end)
    assert Enum.any?(after_keys, &(&1.x.thrust == true))

    # Other messages change nothing.
    assert Scene.input(scene, %{"ping" => 1}) == :ok
    # Each drone has the relation guards to the queen.
    assert length(:boids.related_to(scene.space, :queen, :guards)) >= 5
    # The relations of the drones come with a moment of each second.
    assert Enum.any?(moments(scene, div(1000, Scene.tick()) + 1), &is_list(&1[:l]))
  end

  test "a hit makes two smaller rocks of a rock, and removes a drone" do
    {_pid, {:ok, %{space: space} = scene}} = scene(BoidsExamples.Games.RockPatrol)
    rows = :boids.snapshot(space)
    [rock | _] = for %{group: :rocks, pid: pid} <- rows, do: pid
    [drone | _] = for %{group: :drones, pid: pid} <- rows, do: pid
    count = fn group -> Enum.count(:boids.snapshot(space), &(&1.group == group)) end
    {rocks, drones} = {count.(:rocks), count.(:drones)}

    :gen_boid.cast(rock, :hit)
    :gen_boid.cast(drone, :hit)
    Process.sleep(300)
    assert count.(:rocks) == rocks + 1
    assert count.(:drones) == drones - 1
    assert Enum.sort(for %{group: :rocks, data: size} <- :boids.snapshot(space), do: size) |> Enum.take(2) == [2, 2]
    assert [_ | _] = moments(scene, 2)
  end

  # Wait until `fun` gives a true value, for `tries` times 50 ms at most.
  defp eventually(fun, tries) do
    case fun.() do
      value when value in [false, nil] and tries > 0 ->
        Process.sleep(50)
        eventually(fun, tries - 1)

      value ->
        value
    end
  end

  test "a drone that hunts the ship shoots a bolt at it" do
    {_pid, {:ok, %{space: space} = scene}} = scene(BoidsExamples.Games.RockPatrol)
    {:ok, %{pos: {x, y}}} = :boids.lookup(space, :ship)
    args = %{id: :hunter, pos: {x - 12, y}, space: space}
    {:ok, drone} = :gen_boid.start(space, BoidsExamples.Games.RockPatrol.Drone, args)
    # The drone does not move, so its bolt has a distance to go, and the test sees it.
    :ok = :boids.update(space, :hunter, %{min_speed: 0, max_speed: 0})

    bolt =
      eventually(
        fn ->
          # The keys of a person: the ship does not shoot at the drone.
          :ok = Scene.input(scene, %{"keys" => []})
          Enum.find(:boids.snapshot(space), &(&1.group == :bolts))
        end,
        160
      )

    assert %{group: :bolts} = bolt
    # The drone hunts: it has the rule of a hunt.
    assert Process.alive?(drone)
    assert :pursue in :gen_boid.which_rules(drone)
    # The page gets the bolt as a kind of its own.
    kinds = Scene.frame(scene, 1).b |> Enum.chunk_every(6) |> Enum.map(&Enum.at(&1, 4))
    assert 5 in kinds or :boids.lookup(space, bolt.id) == :error
  end

  # The data of the ship: its shield, its hits, the place of its wreck or nil.
  defp status(space), do: elem(:boids.lookup(space, :ship), 1).data

  # The ship and the pieces in a moment: lists of [number, x, y, angle, kind, size].
  defp ship_in(moment), do: moment.b |> Enum.chunk_every(6) |> Enum.filter(&(Enum.at(&1, 4) == 0))
  defp pieces_in(moment), do: moment.b |> Enum.chunk_every(6) |> Enum.filter(&(Enum.at(&1, 4) == 6))

  # Hit the ship until it blows up: each hit after the safe time of the hit
  # before. A drone of the game can also hit the ship. `each` runs at each
  # try. The result is the data of the wreck.
  defp wreck(space, ship, each \\ fn -> :ok end) do
    eventually(
      fn ->
        each.()

        case status(space) do
          %{wreck: {_x, _y}} = data ->
            data

          %{safe: false} ->
            :gen_boid.cast(ship, :hit)
            nil

          _safe ->
            nil
        end
      end,
      300
    )
  end

  # The rules of a drone, or none for a drone that a shot stopped.
  defp rules(pid) do
    :gen_boid.which_rules(pid)
  catch
    :exit, _ -> []
  end

  test "a hit takes one part of the shield, and the row of the ship and the moment for the page show it" do
    {_pid, {:ok, %{space: space, ship: ship} = scene}} = scene(BoidsExamples.Games.RockPatrol)
    # The keys of a person: the ship does not fly to the drones.
    still = fn -> Scene.input(scene, %{"keys" => []}) end

    # At the start, the ship is safe: a hit does nothing.
    assert %{safe: true, shield: 3, hits: 0} = status(space)
    :gen_boid.cast(ship, :hit)
    Process.sleep(150)
    assert %{shield: 3, hits: 0} = status(space)

    # After the safe time, a hit takes one part, and the ship is safe
    # again. A drone of the game can also hit the ship: the count of the
    # hits is then the same. If a drone took a part first, the second hit
    # of the test blows up the ship.
    for _ <- 1..2 do
      before = eventually(fn -> still.() && if(status(space).safe, do: nil, else: status(space)) end, 120)
      assert %{safe: false, shield: shield, hits: hits} = before
      :gen_boid.cast(ship, :hit)
      after_hit = eventually(fn -> if(status(space).safe or status(space).wreck, do: status(space), else: nil) end, 40)
      assert %{shield: lower, hits: more} = after_hit
      assert lower == shield - 1 and more == hits + 1

      # The page gets the damage: the size of the ship is its shield, and
      # the moment has the new count of the hits. A ship with a shield is
      # safe, and a ship with no shield is a wreck.
      moment = Scene.frame(scene, 1)
      assert [[_, _, _, _, 0, ^lower]] = ship_in(moment)
      assert %{hits: ^more} = moment.x
      assert moment.x.safe == lower > 0
      assert moment.x.wreck == false or lower == 0
      assert ["Shield", lower] in moment.r
    end
  end

  test "the last hit blows up the ship into pieces, and after about 3 seconds a new ship comes" do
    {_pid, {:ok, %{space: space, ship: ship} = scene}} = scene(BoidsExamples.Games.RockPatrol)
    %{wreck: {x, y}} = wreck(space, ship)
    blown = System.monotonic_time(:millisecond)

    # The ship starts its pieces at its place, and the page does not show
    # the ship: its size is 0.
    moment = Scene.frame(scene, 1)
    assert length(pieces_in(moment)) == 10
    assert [[_, _, _, _, 0, 0]] = ship_in(moment)
    assert %{wreck: [_, _], hits: 3} = moment.x
    assert [["Score", _], ["Best", _], ["Shield", 0], ["Ships lost", 1], ["Pilot", "none"] | _] = moment.r

    # The wreck does not move, does not shoot, and takes no key and no hit.
    :ok = Scene.input(scene, %{"keys" => ["thrust", "fire", "left"]})
    :gen_boid.cast(ship, :hit)
    Process.sleep(300)
    assert {:ok, %{group: :wreck, pos: {^x, ^y}, data: %{shield: 0, lost: 1, hits: 3}}} = :boids.lookup(space, :ship)

    # A shot lives 1.2 seconds, and a piece 1.8 seconds at most: the shots
    # of the ship and all the pieces are gone before the new ship comes.
    assert eventually(fn -> not Enum.any?(:boids.snapshot(space), &(&1.group in [:shots, :pieces])) end, 100)
    assert %{wreck: {^x, ^y}} = status(space)

    # The new ship: a full shield, safe, a new score, at a place with no
    # rock near it.
    back = fn -> match?({:ok, %{group: :ship}}, :boids.lookup(space, :ship)) end
    assert eventually(back, 100)
    {:ok, %{pos: at, data: data}} = :boids.lookup(space, :ship)
    # 60 steps of 50 ms or more. Other tests on the computer can make the steps slower.
    assert System.monotonic_time(:millisecond) - blown >= 2900
    assert %{shield: 3, safe: true, score: 0, lost: 1, wreck: nil} = data

    rocks =
      for %{group: :rocks} = row <- :boids.near(space, at, 30),
          do: row.dist - BoidsExamples.Games.RockPatrol.radius(row)

    assert Enum.all?(rocks, &(&1 > 3))
    assert [[_, _, _, _, 0, 3]] = ship_in(Scene.frame(scene, 2))
  end

  test "the drones do not hunt a wreck: they go back to their queen" do
    {_pid, {:ok, %{space: space, ship: ship} = scene}} = scene(BoidsExamples.Games.RockPatrol)
    # A drone of the queen near the ship. The keys of a person: the ship
    # does not move, and does not shoot at the drone.
    still = fn -> Scene.input(scene, %{"keys" => []}) end
    {:ok, %{pos: {x, y}}} = :boids.lookup(space, :ship)

    {:ok, hunter} =
      :gen_boid.start(space, BoidsExamples.Games.RockPatrol.Drone, %{id: :hunter, pos: {x - 12, y}, space: space})

    :ok = :boids.relate(space, :hunter, :guards, :queen)
    assert eventually(fn -> still.() == :ok and :pursue in rules(hunter) end, 100)
    wreck(space, ship, still)

    hunts = fn -> Enum.any?(:boids.snapshot(space), &(&1.group == :drones and :pursue in rules(&1.pid))) end

    # At its next step, each drone stops the hunt. Then, while the ship is
    # a wreck, no drone hunts: each drone has the rules of an escort, which
    # follow its queen.
    assert eventually(fn -> not hunts.() end, 40)

    checks =
      for _ <- 1..8, match?(%{wreck: {_, _}}, status(space)) do
        drones = for %{group: :drones, pid: pid} <- :boids.snapshot(space), do: rules(pid)
        refute Enum.any?(drones, &(:pursue in &1))
        assert Enum.all?(drones, &(&1 == [] or :leader in &1))
        Process.sleep(150)
      end

    assert length(checks) >= 4
    # The drone that hunted follows its queen again: the rule leader, with
    # the queen as its target by the relation guards.
    assert :leader in rules(hunter)
    assert :hunter in :boids.related_to(space, :queen, :guards)
  end

  test "a piece becomes slower, and stops after its life" do
    {_pid, {:ok, %{space: space}}} = scene(BoidsExamples.Games.RockPatrol)
    args = %{pos: {20.0, 20.0}, vel: {20.0, 0.0}, life: 600}
    started = System.monotonic_time(:millisecond)
    {:ok, piece} = :gen_boid.start(space, BoidsExamples.Games.RockPatrol.Piece, args)
    ref = Process.monitor(piece)

    # After some steps, the piece is slower, and the page sees less life.
    piece_row = fn -> Enum.find(:boids.snapshot(space), &(&1.group == :pieces)) end

    slower = fn ->
      case piece_row.() do
        %{data: data} = row when data < 8 -> row
        _ -> nil
      end
    end

    assert %{vel: vel, data: left} = eventually(slower, 40)
    assert :boids_vec.norm(vel) < 18 and left in 1..7

    # 12 steps of 50 ms or more.
    assert_receive {:DOWN, ^ref, :process, _pid, :normal}, 5000
    assert System.monotonic_time(:millisecond) - started >= 550
    # The world removes the row of a boid that stopped.
    assert eventually(fn -> piece_row.() == nil end, 20)
  end
end
