defmodule BoidsExamples.Games.SpinWellTest do
  # Spin Well: the lantern and its spinner, the sparks, a win and a loss,
  # and the rules of the creatures: follow along a lane and along the
  # rim, leader with the relations of a flock, flow with a field that is
  # a function, and separation.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene
  alias BoidsExamples.Games.SpinWell
  alias BoidsExamples.Games.SpinWell.{Creature, Director}

  # Start a scene in a process of its own. The scene stops with that process.
  # The first group of the well comes after 10 minutes, if the test does
  # not give its time (`first`).
  defp scene(definition) do
    definition = Map.put_new(definition, :first, 600_000)
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(SpinWell, definition)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
  end

  # A well for a test: one flock of one beetle, which comes at the time
  # `first` of the scene. A test starts the creatures that it needs.
  defp level(changes \\ %{}) do
    Map.merge(
      %{
        name: "the test",
        shape: :ring,
        groups: [flock: 1],
        every: 600_000,
        climb: 4.0,
        bats: 7.0,
        rim: 12.0,
        jump: 3000
      },
      changes
    )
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

  defp rows(space, group), do: for(%{group: ^group} = row <- :boids.snapshot(space), do: row)

  defp creatures(space),
    do: for(%{group: group} = row <- :boids.snapshot(space), group in [:beetles, :bats, :rim], do: row)

  defp row(space, id), do: Enum.find(:boids.snapshot(space), &(&1.id == id))
  defp lantern(space), do: elem(:boids.lookup(space, :lantern), 1)
  defp status(scene), do: Director.status(scene.director)
  defp well(scene), do: :sys.get_state(scene.director).well

  # The lantern starts at the lane 4. The first angle of the spinner
  # starts the count, so the angle (lane - 4) * step turns the lantern
  # to the lane.
  defp aim(scene, lane) do
    :ok = Scene.input(scene, %{"dial" => 0.0})
    :ok = Scene.input(scene, %{"dial" => (lane - 4) * SpinWell.step()})
    assert eventually(fn -> lantern(scene.space).data.lane == Integer.mod(lane, 16) end, 20)
  end

  # Start a creature at a part of the way up a lane. The test level can
  # have other speeds: a creature with the speed 0.01 stays at its place.
  defp creature(scene, animal, mode, lane, depth, level \\ %{}) do
    %{well: well, level: current} = :sys.get_state(scene.director)
    id = {:test, System.unique_integer([:positive])}
    pos = :boids_vec.lerp(SpinWell.bottom(well, lane), SpinWell.top(well, lane), depth)

    args = %{id: id, pos: pos, animal: animal, mode: mode, lane: lane, band: :test}
    args = Map.merge(args, %{well: well, director: scene.director, level: Map.merge(current, level)})
    {:ok, _pid} = :gen_boid.start(scene.space, Creature, args)
    id
  end

  defp mean(values), do: Enum.sum(values) / length(values)

  # The distance from a point to a path (a list of points).
  defp to_path(point, path) do
    path
    |> Enum.zip(tl(path))
    |> Enum.map(fn {a, b} ->
      ab = :boids_vec.sub(b, a)
      t = :boids_vec.dot(:boids_vec.sub(point, a), ab) / :boids_vec.dot(ab, ab)
      :boids_vec.dist(point, :boids_vec.add(a, :boids_vec.scale(ab, min(max(t, 0.0), 1.0))))
    end)
    |> Enum.min()
  end

  # The mean distance from each boid to its nearest other boid.
  defp spread(points) do
    mean(for p <- points, do: points |> List.delete(p) |> Enum.map(&:boids_vec.dist(p, &1)) |> Enum.min())
  end

  test "the wells have 16 lanes from the deep water to the rim, in three shapes" do
    for shape <- SpinWell.shapes() do
      well = SpinWell.well(shape)
      assert tuple_size(well.rim) == 16 and tuple_size(well.top) == 16

      for k <- 0..15 do
        # The middle of each lane, at the rim and in the deep, is in its lane.
        assert SpinWell.lane_of(SpinWell.top(well, k)) == k
        assert SpinWell.lane_of(SpinWell.bottom(well, k)) == k
        assert_in_delta SpinWell.depth(well, k, SpinWell.top(well, k)), 1.0, 1.0e-9
        assert_in_delta SpinWell.depth(well, k, SpinWell.bottom(well, k)), 0.0, 1.0e-9
        {x, y} = elem(well.rim, k)
        assert x > 0 and x < 160 and y > 0 and y < 90
      end
    end

    # A ring, a star with 8 points, and a square with its corners.
    assert SpinWell.radius(:ring, 3) == 40.0
    assert SpinWell.radius(:star, 2) > SpinWell.radius(:star, 3)
    assert_in_delta SpinWell.radius(:square, 2), 34.0 * :math.sqrt(2), 1.0e-9

    # The short way around the rim, and the path along it.
    assert SpinWell.turn(3, 5) == 1 and SpinWell.turn(5, 3) == -1 and SpinWell.turn(4, 4) == 0
    assert SpinWell.turn(15, 1) == 1 and SpinWell.turn(0, 8, -1) == -1
    assert SpinWell.apart(15, 1) == 2 and SpinWell.apart(0, 8) == 8
    well = SpinWell.well(:ring)

    assert SpinWell.rim_path(well, 3, 5, 1) == [
             SpinWell.top(well, 3),
             elem(well.rim, 4),
             elem(well.rim, 5),
             SpinWell.top(well, 5)
           ]

    assert SpinWell.rim_path(well, 1, 15, -1) == [
             SpinWell.top(well, 1),
             elem(well.rim, 1),
             elem(well.rim, 0),
             SpinWell.top(well, 15)
           ]

    assert SpinWell.rim_path(well, 6, 6, 1) == [SpinWell.top(well, 6)]
  end

  test "the game starts with the lantern on the rim, and the spinner and the keys turn it, a lane at a time" do
    %{space: space} = scene = scene(%{levels: [level()]})
    header = Scene.header(scene)
    assert Enum.map(header.kinds, & &1.name) == ["lantern", "beetles", "leaders", "bats", "sparks"]
    assert header.ground == "grass"
    assert Enum.sort(Map.keys(header.wells)) == [:ring, :square, :star]
    assert length(header.wells.star) == 16
    assert is_binary(IO.iodata_to_binary(:json.encode(header)))

    moment = Scene.frame(scene, 1)
    assert [["Score", 0], ["Best", 0], ["Flames", 3], ["Well", "1 of 1"], ["Creatures", 1]] = moment.r
    assert %{state: :play, level: 1, levels: 1, shape: :ring, lane: 4, flames: 3} = moment.x
    # The lantern is at the rim of the lane 4, with its glass to the middle.
    {x, y} = SpinWell.top(SpinWell.well(:ring), 4)
    assert [[_, bx, by, angle, 0, 1]] = for(b <- Enum.chunk_every(moment.b, 6), Enum.at(b, 4) == 0, do: b)
    assert bx == Float.round(x, 1) and by == Float.round(y, 1)
    assert_in_delta angle, :math.atan2(45 - y, 80 - x), 0.01
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))

    # The spinner: one lane for each 1/16 of a turn, counter-clockwise up.
    # The first angle only starts the count.
    step = SpinWell.step()
    :ok = Scene.input(scene, %{"dial" => 10.0})
    :ok = Scene.input(scene, %{"dial" => 10.0 + 3 * step})
    assert eventually(fn -> lantern(space).data.lane == 7 end, 20)
    assert lantern(space).pos == SpinWell.top(SpinWell.well(:ring), 7)
    # Back across the lane 0: the lanes go around.
    :ok = Scene.input(scene, %{"dial" => 10.0 - 6 * step})
    assert eventually(fn -> lantern(space).data.lane == 14 end, 20)
    assert status(scene).x.lane == 14

    # The lantern goes at most 2 lanes in one step, the short way: from 14
    # up to 4 across the lane 0.
    :ok = Scene.input(scene, %{"dial" => 10.0})
    lanes = for _ <- 1..60, do: Process.sleep(5) && lantern(space).data.lane
    assert List.last(lanes) == 4
    assert 0 in lanes and 9 not in lanes
    assert Enum.all?(Enum.zip(lanes, tl(lanes)), fn {a, b} -> SpinWell.apart(a, b) <= 2 end)

    # A key of a turn: one lane at once, then more while it is down.
    :ok = Scene.input(scene, %{"keys" => ["ccw"]})
    assert eventually(fn -> lantern(space).data.lane == 5 end, 4)
    assert eventually(fn -> lantern(space).data.lane >= 7 end, 20)
    :ok = Scene.input(scene, %{"keys" => []})
    lane = status(scene).x.lane
    :ok = Scene.input(scene, %{"keys" => ["cw"]})
    :ok = Scene.input(scene, %{"keys" => []})
    assert eventually(fn -> lantern(space).data.lane == lane - 1 end, 20)
    Process.sleep(400)
    assert status(scene).x.lane == lane - 1

    # Other messages and other keys change nothing.
    for message <- [
          %{"dial" => "far"},
          %{"dial" => 1.0e9},
          %{"keys" => [1, "up", "other"]},
          %{"ping" => 1},
          %{"go" => true}
        ] do
      :ok = Scene.input(scene, message)
    end

    Process.sleep(200)
    assert %{state: :play} = status(scene).x
    assert status(scene).x.lane == Integer.mod(lane - 1, 16)
  end

  test "the lantern shoots while the fire is on, with 3 sparks in the well at most" do
    %{space: space} = scene = scene(%{levels: [level()]})
    # The fire of the page (a finger that holds), and the key.
    :ok = Scene.input(scene, %{"fire" => true})
    assert eventually(fn -> rows(space, :sparks) != [] end, 20)
    counts = for _ <- 1..20, do: Process.sleep(50) && length(rows(space, :sparks))
    assert Enum.max(counts) <= 3 and Enum.max(counts) >= 2
    assert [_ | _] = for(b <- Enum.chunk_every(Scene.frame(scene, 2).b, 6), Enum.at(b, 4) == 4, do: b)

    :ok = Scene.input(scene, %{"fire" => false})
    assert eventually(fn -> rows(space, :sparks) == [] end, 40)
    :ok = Scene.input(scene, %{"keys" => ["fire"]})
    assert eventually(fn -> rows(space, :sparks) != [] end, 20)
    :ok = Scene.input(scene, %{"keys" => []})
    assert eventually(fn -> rows(space, :sparks) == [] end, 40)

    # A shot: one spark, down the lane of the lantern.
    :ok = Scene.input(scene, %{"shot" => 1})
    assert eventually(fn -> length(rows(space, :sparks)) == 1 end, 20)
    [%{pos: pos}] = rows(space, :sparks)
    assert SpinWell.lane_of(pos) == 4
  end

  test "a spark hits the first creature down its lane, and no creature of another lane" do
    %{space: space} = scene = scene(%{levels: [level()]})
    aim(scene, 7)
    still = %{climb: 0.01}
    first = creature(scene, :beetle, :trail, 7, 0.5, still)
    second = creature(scene, :beetle, :trail, 7, 0.3, still)
    other = creature(scene, :beetle, :trail, 8, 0.6, still)
    assert eventually(fn -> length(creatures(space)) == 3 end, 20)

    :ok = Scene.input(scene, %{"shot" => 1})
    assert eventually(fn -> row(space, first) == nil end, 20)
    assert row(space, second) != nil and row(space, other) != nil
    assert eventually(fn -> status(scene).x.score == 50 end, 20)
    assert [[_, :pop, _, _, 50, 0] | _] = status(scene).x.events

    :ok = Scene.input(scene, %{"shot" => 1})
    assert eventually(fn -> row(space, second) == nil end, 20)
    assert eventually(fn -> rows(space, :sparks) == [] end, 40)
    :ok = Scene.input(scene, %{"shot" => 1})
    Process.sleep(700)
    assert row(space, other) != nil
    assert status(scene).x.score == 100
  end

  test "on a star, a spark hits a creature on the rim of its lane, also near the point of the star" do
    %{space: space} = scene = scene(%{levels: [level(%{shape: :star})]})
    well = well(scene)
    # The rim of the lane 4 goes from the middle of the lane out to a
    # point of the star: 0.6 of that way is higher than the middle of the
    # lane (a depth of about 1.15), and 6 from the lantern.
    id = creature(scene, :beetle, :trail, 4, 0.5, %{climb: 0.01, rim: 0.01})
    at = :boids_vec.lerp(SpinWell.top(well, 4), elem(well.rim, 4), 0.6)
    :ok = :boids.update(space, id, %{pos: at})
    assert eventually(fn -> row(space, id).group == :rim end, 20)
    assert SpinWell.lane_of(at) == 4 and SpinWell.depth(well, 4, at) > 1.1
    assert :boids_vec.dist(at, lantern(space).pos) > 5

    :ok = Scene.input(scene, %{"shot" => 1})
    assert eventually(fn -> row(space, id) == nil end, 20)
    assert status(scene).x.score == 50 and status(scene).x.flames == 3
  end

  test "a win: a well is clear when its creatures are gone, the lantern dives to the next well, and after the last well the person wins" do
    levels = [level(%{groups: [flock: 2]}), level(%{shape: :star, groups: [swarm: 2]})]
    %{space: space} = scene = scene(%{levels: levels, first: 100})
    assert eventually(fn -> length(creatures(space)) == 2 end, 60)
    assert ["Creatures", 2] in status(scene).r

    # A leader gives 150 points, and a beetle 50.
    for %{pid: pid} <- creatures(space), do: :gen_boid.cast(pid, :hit)
    assert eventually(fn -> status(scene).x.state == :dive end, 40)
    assert %{score: 200, next: :star, left: 0} = status(scene).x
    assert eventually(fn -> lantern(space).data.mode == :dive end, 20)
    assert Enum.any?(status(scene).x.events, &match?([_, :dive | _], &1))
    # The lantern goes down its lane to the deep water.
    assert [[_, _, _, _, 0, 3]] = for(b <- Enum.chunk_every(Scene.frame(scene, 1).b, 6), Enum.at(b, 4) == 0, do: b)
    assert eventually(fn -> SpinWell.depth(well(scene), 4, lantern(space).pos) < 0.3 end, 60)

    # The next well: a star, with a swarm of 2 bats.
    assert eventually(fn -> status(scene).x.level == 2 end, 60)
    assert %{state: :play, shape: :star, next: nil} = status(scene).x
    assert lantern(space).pos == SpinWell.top(SpinWell.well(:star), 4)
    assert eventually(fn -> length(rows(space, :bats)) == 2 end, 60)
    for %{pid: pid} <- creatures(space), do: :gen_boid.cast(pid, :hit)
    assert eventually(fn -> status(scene).x.state == :won end, 100)
    moment = Scene.frame(scene, 2)
    assert %{state: :won, score: 360} = moment.x
    assert ["Best", 360] in moment.r

    # Play again: the first well, with no points and all the flames.
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).x.state == :play end, 20)
    assert %{level: 1, score: 0, flames: 3, shape: :ring} = status(scene).x
    assert ["Best", 360] in status(scene).r
  end

  test "a loss: a creature that touches the lantern puts out a flame, and the game ends with the last flame" do
    %{space: space} = scene = scene(%{levels: [level()], flames: 2})
    still = %{climb: 0.01}

    # A creature at the lantern burns, and a flame goes out. The lantern
    # is then safe for 2 seconds.
    one = creature(scene, :beetle, :trail, 4, 0.99, still)
    assert eventually(fn -> status(scene).x.flames == 1 end, 20)
    assert eventually(fn -> row(space, one) == nil end, 20)
    assert lantern(space).data.safe
    assert [[_, :burn, _, _, 0, 0] | _] = Enum.filter(status(scene).x.events, &match?([_, :burn | _], &1))
    assert [[_, _, _, _, 0, 2]] = for(b <- Enum.chunk_every(Scene.frame(scene, 1).b, 6), Enum.at(b, 4) == 0, do: b)

    # In the safe time, a creature burns and no flame goes out. It gives no points.
    two = creature(scene, :bat, :swarm, 4, 0.99)
    assert eventually(fn -> row(space, two) == nil end, 20)
    assert status(scene).x.flames == 1
    assert status(scene).x.score == 0

    # After the safe time, the last flame goes out: the game ends.
    assert eventually(fn -> not lantern(space).data.safe end, 60)
    creature(scene, :beetle, :trail, 4, 0.99, still)
    assert eventually(fn -> status(scene).x.state == :over end, 20)
    moment = Scene.frame(scene, 2)
    assert %{state: :over, flames: 0} = moment.x
    assert ["Flames", 0] in moment.r
    assert lantern(space).data.mode == :out
    assert [[_, _, _, _, 0, 0]] = for(b <- Enum.chunk_every(moment.b, 6), Enum.at(b, 4) == 0, do: b)
    # The lantern shoots no more.
    :ok = Scene.input(scene, %{"fire" => true, "shot" => 1})
    Process.sleep(300)
    assert rows(space, :sparks) == []

    # Play again: the flames of the start.
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).x.state == :play end, 20)
    assert %{flames: 2, score: 0, level: 1} = status(scene).x
    assert lantern(space).data.mode == :ride
  end

  # follow: the leader of a flock climbs the middle of its lane.
  test "the leader of a flock climbs its lane to the rim (follow, with the lane as the path)" do
    %{space: space} = scene = scene(%{levels: [level(%{climb: 6.0})], first: 100})
    assert eventually(fn -> length(creatures(space)) == 1 end, 60)
    [%{id: id, pos: start}] = creatures(space)
    lane = SpinWell.lane_of(start)
    path = SpinWell.lane_path(well(scene), lane)
    assert :follow in :gen_boid.which_rules(row(space, id).pid)

    samples =
      Enum.reduce_while(1..200, [], fn _, samples ->
        Process.sleep(50)

        case row(space, id) do
          %{group: :beetles, pos: pos} ->
            {:cont, [{to_path(pos, path), SpinWell.depth(well(scene), lane, pos)} | samples]}

          _ ->
            {:halt, samples}
        end
      end)

    # The leader stays near the middle of its lane (about 0.0 on average),
    # and comes to the rim in about the length of the lane at its speed
    # (33.3 / 6 = 5.6 seconds). Then it walks on the rim.
    {distances, depths} = Enum.unzip(samples)
    assert length(samples) > 70 and length(samples) < 140
    assert mean(distances) < 0.3 and Enum.max(distances) < 1.0
    assert Enum.max(depths) >= 0.95
    assert eventually(fn -> row(space, id).group == :rim end, 20)
  end

  # leader: the flock follows its leader, to the next lane too.
  test "a flock follows its leader (leader, with the relation follows), also when the leader jumps out of the light" do
    %{space: space} = scene = scene(%{levels: [level(%{groups: [flock: 5]})], first: 100})
    assert eventually(fn -> length(creatures(space)) == 5 end, 80)
    [%{id: leader}] = Enum.filter(creatures(space), & &1.data.leader)
    others = for %{id: id} <- creatures(space), id != leader, do: id
    assert Enum.all?(others, &(:boids.related(space, &1, :follows) == [leader]))
    assert Enum.all?(others, &(:leader in :gen_boid.which_rules(row(space, &1).pid)))
    old = SpinWell.lane_of(row(space, leader).pos)
    assert Enum.count(others, &(SpinWell.lane_of(row(space, &1).pos) == old)) >= 3

    # The lantern stands over the lane of the leader: the leader jumps to
    # the next lane.
    aim(scene, old)
    new = eventually(fn -> (lane = SpinWell.lane_of(row(space, leader).pos)) != old && lane end, 60)
    assert SpinWell.apart(new, old) == 1

    # In 2.5 seconds, the flock goes to the new lane behind its leader. The
    # beetles are about 4.5 from their leader: 2.5 behind it, and apart
    # from each other (separation).
    Process.sleep(2500)
    %{pos: at} = row(space, leader)
    lanes = for id <- others, do: SpinWell.lane_of(row(space, id).pos)
    near = for id <- others, do: :boids_vec.dist(row(space, id).pos, at)
    assert Enum.count(lanes, &(&1 == new)) >= 3
    assert mean(near) < 6.0
    # The leader does not jump again for 3 seconds.
    assert SpinWell.lane_of(at) == new
  end

  # The relations change while the game runs: a new leader.
  test "a hit on a leader gives its flock a new leader: the beetle nearest to the rim (the relations change)" do
    %{space: space} = scene = scene(%{levels: [level(%{groups: [flock: 4]})], first: 100})
    assert eventually(fn -> length(creatures(space)) == 4 end, 80)
    Process.sleep(300)
    [%{id: old, pid: pid}] = Enum.filter(creatures(space), & &1.data.leader)
    others = for %{id: id} <- creatures(space), id != old, do: id
    depth = fn id -> (pos = row(space, id).pos) && SpinWell.depth(well(scene), SpinWell.lane_of(pos), pos) end
    highest = Enum.max(Enum.map(others, depth))

    :gen_boid.cast(pid, :hit)
    new = eventually(fn -> Enum.find(others, &row(space, &1).data.leader) end, 40)
    assert new in others
    # The beetles of a flock are about 0.1 apart in depth: the new leader
    # is the highest one, also when it moved a little since then.
    assert depth.(new) >= highest - 0.05
    rest = others -- [new]
    assert eventually(fn -> Enum.all?(rest, &(:boids.related(space, &1, :follows) == [new])) end, 20)
    assert Enum.sort(:boids.related_to(space, new, :follows)) == Enum.sort(rest)
    assert :boids.related(space, new, :follows) == []
    assert :follow in :gen_boid.which_rules(row(space, new).pid)
    assert row(space, new).data.mode == :climb
    assert Enum.any?(status(scene).x.events, &match?([_, :lead, _, _, 0, 1], &1))
    assert status(scene).x.score == 150
  end

  # flow: the field of the bats turns them to the dark lanes.
  test "the bats flow away from the lane of the lantern (flow, with a field that is a function)" do
    # The field near the light goes to a side and up; far from the light
    # it goes only up.
    field = SpinWell.dark(4)
    {cx, cy} = SpinWell.center()
    angle = 4.75 * SpinWell.step()
    {dx, dy} = field.({cx + 20 * :math.cos(angle), cy + 20 * :math.sin(angle)})
    up = dx * :math.cos(angle) + dy * :math.sin(angle)
    around = -dx * :math.sin(angle) + dy * :math.cos(angle)
    assert up > 0.3 and around > 0.8
    angle = 12.5 * SpinWell.step()
    {dx, dy} = field.({cx + 20 * :math.cos(angle), cy + 20 * :math.sin(angle)})
    assert_in_delta dx, :math.cos(angle), 1.0e-9
    assert_in_delta dy, :math.sin(angle), 1.0e-9

    # Six swarms at one time: three with the light over their lane, three
    # with the light far from it. A bat starts in the lane of its swarm or
    # in one next to it, by chance, so one swarm can have few bats in its
    # lane.
    scenes =
      for light <- [true, false], _ <- 1..3 do
        {light, scene(%{levels: [level(%{groups: [swarm: 8], bats: 6.0})], first: 100})}
      end

    # The lanes between each bat and the lane of its swarm.
    tasks = for {light, scene} <- scenes, do: {light, Task.async(fn -> swarm(scene, light) end)}
    swarms = for {light, task} <- tasks, do: {light, Task.await(task, 15_000)}
    [lit, dark] = for light <- [true, false], do: for({^light, lanes} <- swarms, lane <- lanes, do: lane)
    [lit_inside, dark_inside] = for lanes <- [lit, dark], do: Enum.count(lanes, &(&1 == 0))

    # The swarms of a simulation with the manual clock. In the light (6,100
    # swarms), the bats go about 2 lanes away in 2 seconds (1.4 to 2.5 for
    # a swarm), and no bat stays in the lit lane. Far from the light
    # (12,200 swarms), they climb near their lane: about 0.55 lanes away,
    # and usually 2 to 6 of the 8 bats are in it. In 1 swarm of 2,000,
    # only 1 bat is in it.
    assert length(lit) == 24 and length(dark) == 24
    assert mean(lit) > 1.4 and mean(dark) < 1.0, inspect({lit, dark})
    assert mean(lit) > mean(dark) + 0.8, inspect({lit, dark})
    assert lit_inside <= 3 and dark_inside >= 6, inspect({lit, dark})
  end

  # A swarm of 8 bats, and the lantern over its lane (`light`) or at the
  # other side of the well. After 2 seconds, for each bat: the number of
  # lanes between it and the lane of the swarm.
  defp swarm(%{space: space} = scene, light) do
    assert eventually(fn -> length(rows(space, :bats)) == 8 end, 60)
    # The lane of the swarm: the bats start in it and next to it.
    lane = elem(:boids.boid(space, hd(rows(space, :bats)).id), 1).state.lane
    aim(scene, if(light, do: lane, else: lane + 8))

    # Each bat makes its field again for the lane of the lantern.
    assert eventually(
             fn ->
               Enum.all?(
                 rows(space, :bats),
                 &(elem(:boids.boid(space, &1.id), 1).state.light ==
                     Integer.mod(if(light, do: lane, else: lane + 8), 16))
               )
             end,
             20
           )

    assert Enum.all?(rows(space, :bats), &(:flow in :gen_boid.which_rules(&1.pid)))
    Process.sleep(1600)
    for %{pos: pos} <- rows(space, :bats), do: SpinWell.apart(SpinWell.lane_of(pos), lane)
  end

  # separation: the bats of a swarm keep apart.
  test "the bats of a swarm keep apart (separation)" do
    %{space: space} = scene = scene(%{levels: [level()]})
    aim(scene, 12)

    # 8 bats at points of a disk of the radius 0.4, far from the light: the
    # field leads them all up at one speed.
    for _ <- 1..8 do
      id = creature(scene, :bat, :swarm, 4, 0.2, %{bats: 6.0})
      {x, y} = row(space, id).pos
      {a, r} = {:rand.uniform() * 2 * :math.pi(), 0.4 * :math.sqrt(:rand.uniform())}
      :ok = :boids.update(space, id, %{pos: {x + r * :math.cos(a), y + r * :math.sin(a)}})
    end

    assert eventually(fn -> length(rows(space, :bats)) == 8 end, 20)
    before = spread(for %{pos: pos} <- rows(space, :bats), do: pos)

    # The nearest bat is about 0.25 away at the start, and about 1.9 after
    # one second (the radius of separation is 2.6).
    Process.sleep(1000)
    after_one = spread(for %{pos: pos} <- rows(space, :bats), do: pos)
    assert before < 0.6
    assert after_one > 1.4
  end

  # follow: a creature at the rim walks along the rim to the lantern.
  test "a creature at the rim walks along the rim to the lantern (follow, with the rim as the path)" do
    %{space: space} = scene = scene(%{levels: [level()]})
    aim(scene, 7)
    id = creature(scene, :beetle, :trail, 3, 0.99, %{climb: 0.01})
    assert eventually(fn -> row(space, id).group == :rim end, 20)
    assert :follow in :gen_boid.which_rules(row(space, id).pid)
    well = well(scene)
    rim = SpinWell.rim_path(well, 0, 15, 1) ++ [elem(well.rim, 0), SpinWell.top(well, 0)]

    samples =
      Enum.reduce_while(1..200, [], fn _, samples ->
        Process.sleep(50)

        case row(space, id) do
          %{pos: pos} -> {:cont, [{to_path(pos, rim), SpinWell.lane_of(pos)} | samples]}
          nil -> {:halt, samples}
        end
      end)

    # It walks the short way (counter-clockwise, 4 lanes: 61 units at a
    # speed of 12, about 5 seconds), near the rim (about 0.4 from it), and
    # puts out a flame.
    {distances, lanes} = samples |> Enum.reverse() |> Enum.unzip()
    assert mean(distances) < 0.8
    assert lanes == Enum.sort(lanes) and List.last(lanes) == 7
    assert length(samples) > 60 and length(samples) < 130
    assert status(scene).x.flames == 2
  end
end
