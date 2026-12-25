defmodule BoidsExamples.Games.SkyGalleryTest do
  # Sky Gallery: the start, the sight and the gun, a win and a loss, and
  # the rules of the drones: dodge of the sight, flee from a shot, a
  # leader that holds its place (arrive) while its flock comes back
  # (leader), wander of a lost flock, decoys that arrive at the sight, and
  # a bonus flock that crosses the sky.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene
  alias BoidsExamples.Games.SkyGallery
  alias BoidsExamples.Games.SkyGallery.Director

  # Start a scene in a process of its own. The scene stops with that process.
  defp scene(definition) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(SkyGallery, definition)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
  end

  # A round for a test: long, with no flock but the flocks of the test,
  # no bonus flock and no decoy.
  defp test_round(changes \\ %{}) do
    Map.merge(
      %{
        name: "Test",
        length: 600_000,
        goal: 300,
        flocks: 0,
        size: 4,
        speed: 8.0,
        alert: 1.0,
        stations: 3,
        bonus: [],
        decoys: 0,
        decoy_every: 600_000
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
  defp row(space, id), do: with({:ok, row} <- :boids.lookup(space, id), do: row, else: (_ -> nil))
  defp found(space, ids), do: for(id <- ids, row = row(space, id), do: row)
  defp status(scene), do: Director.status(scene.director).x
  defp shoot(scene, seq, {x, y}), do: Scene.input(scene, %{"shots" => [[seq, x, y]]})

  # The boids of a kind in a moment: lists of [number, x, y, angle, kind, size].
  defp kind(moment, kind), do: moment.b |> Enum.chunk_every(6) |> Enum.filter(&(Enum.at(&1, 4) == kind))

  defp mean(values), do: Enum.sum(values) / length(values)
  defp middle(rows), do: {mean(for r <- rows, do: elem(r.pos, 0)), mean(for r <- rows, do: elem(r.pos, 1))}
  defp angle({x, y}), do: :math.atan2(y, x)
  defp turn(a, b), do: abs(:math.atan2(:math.sin(b - a), :math.cos(b - a)))

  # A flock of a leader and its drones that flies along the middle of the
  # sky, and the time for it to form. The sight is far from it.
  defp flock(scene, at \\ {40.0, 45.0}) do
    :ok = Scene.input(scene, %{"aim" => [5, 85]})

    {leader, drones} =
      Director.flock(scene.director, %{pos: at, stations: [{120.0, 45.0}, {120.0, 72.0}, {40.0, 72.0}]})

    Process.sleep(2000)
    {leader, drones}
  end

  test "the game starts with the sight and the flocks, and the aim of the page moves the sight" do
    %{space: space} = scene = scene(nil)
    header = Scene.header(scene)
    assert Enum.map(header.kinds, & &1.name) == ["sight", "drones", "leaders", "racers", "decoys"]
    assert header.ground == "grass"

    moment = Scene.frame(scene, 1)

    assert [["Round", "1 of 4"], ["Score", 0], ["Goal", "0 of 1500"], ["Time", _], ["Shots", "6 of 6"]] = moment.r

    assert %{state: :play, round: 1, rounds: 4, name: "Gates open", goal: 1500, ammo: 6, shots: 6, events: []} =
             moment.x

    # The sight is a boid, at the middle of the sky.
    assert [[_, 80.0, 45.0, _, 0, 0]] = kind(moment, 0)
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))

    # The flocks come in: 2 in the first round, each with a leader and 4
    # drones. Each drone has the relation follows to its leader.
    assert eventually(fn -> length(rows(space, :leaders)) == 2 and length(rows(space, :drones)) == 8 end, 80)

    for %{id: id} <- rows(space, :drones) do
      assert [{:leader, _} = leader] = :boids.related(space, id, :follows)
      assert row(space, leader).group == :leaders
    end

    moment = Scene.frame(scene, 2)
    assert length(kind(moment, 1)) == 8 and length(kind(moment, 2)) == 2

    # The aim of the page moves the sight, in the box.
    :ok = Scene.input(scene, %{"aim" => [30, 70.5]})
    assert eventually(fn -> row(space, :sight).pos == {30.0, 70.5} end, 20)
    :ok = Scene.input(scene, %{"aim" => [-10, 200]})
    assert eventually(fn -> row(space, :sight).pos == {0.0, 90.0} end, 20)

    # Other messages change nothing.
    for message <- [%{"aim" => "here"}, %{"aim" => [1]}, %{"shots" => "x"}, %{"shots" => [[1, "a", 2]]}, %{"ping" => 1}] do
      assert Scene.input(scene, message) == :ok
    end

    assert Scene.input(scene, %{"go" => true}) == :ok
    assert %{state: :play, ammo: 6, fired: 0, round: 1} = status(scene)

    # Each round has at most 56 boids: its flocks, a bonus flock, its
    # decoys and the sight. The goals grow.
    for round <- SkyGallery.rounds() do
      assert round.flocks * (round.size + 1) + 4 + round.decoys + 1 <= 56
      assert round.length == 60_000
    end

    goals = Enum.map(SkyGallery.rounds(), & &1.goal)
    assert goals == Enum.sort(goals)
  end

  test "a shot looks back on the way of a boid in the last moments" do
    # A boid at {10, 0} that flies at 10 to +x, with a rewind of 0.25 second:
    # its way is from {7.5, 0} to {10, 0}.
    assert SkyGallery.gap({10.0, 0.0}, {10.0, 0.0}, {10.0, 0.0}, 0.25) == 0.0
    assert SkyGallery.gap({8.0, 2.0}, {10.0, 0.0}, {10.0, 0.0}, 0.25) == 2.0
    assert SkyGallery.gap({5.5, 0.0}, {10.0, 0.0}, {10.0, 0.0}, 0.25) == 2.0
    assert SkyGallery.gap({12.0, 0.0}, {10.0, 0.0}, {10.0, 0.0}, 0.25) == 2.0
    assert SkyGallery.gap({10.0, 3.0}, {10.0, 0.0}, {0.0, 0.0}, 0.25) == 3.0
    # With BOIDS_TICK=100 (Workers): 2 steps and 50 ms.
    assert SkyGallery.rewind() == (2 * Scene.tick() + 50) / 1000
  end

  test "the gun: a shot hits the drone under it, the gun has 6 shots, and it loads again" do
    %{space: space} = scene = scene(%{rounds: [test_round()]})
    {leader, drones} = flock(scene)
    [%{pos: pos} | _] = found(space, drones)

    # A hit on a drone: 100 points, one shot less, and the drone is gone.
    # The page gets the event.
    :ok = shoot(scene, 1, pos)
    assert eventually(fn -> status(scene).points == 100 end, 20)
    assert length(found(space, drones)) == 3
    assert %{ammo: 5, fired: 1, hits: 1, score: 100, seq: 1, events: [[1, :hit, _, _, 100, 1]]} = status(scene)
    # The page sends its last shots again with each message: the same
    # number is no new shot.
    :ok = Scene.input(scene, %{"shots" => [[1, 10, 10]]})
    Process.sleep(100)
    assert %{ammo: 5, fired: 1} = status(scene)

    # The new numbers of a message are new shots.
    [%{pos: {x, y}} | _] = found(space, drones)
    :ok = Scene.input(scene, %{"shots" => [[1, 10, 10], [2, x, y]]})
    assert eventually(fn -> status(scene).points == 200 end, 20)
    assert length(found(space, drones)) == 2

    # Misses: the shots of the gun go, and no points come.
    for seq <- 3..6, do: :ok = shoot(scene, seq, {150.0, 5.0})
    assert eventually(fn -> status(scene).ammo == 0 end, 20)
    assert %{fired: 6, hits: 2, points: 200} = status(scene)
    assert [[6, :miss, 150.0, 5.0, 0, 0] | _] = status(scene).events

    # With no shot left, a shot does nothing, and the page gets "empty".
    :ok = shoot(scene, 7, {150.0, 5.0})
    assert eventually(fn -> match?([[_, :empty | _] | _], status(scene).events) end, 20)
    assert %{ammo: 0, fired: 6} = status(scene)

    # The page loads the gun (a right click, R, a tap with two fingers, or
    # the phone face down and up again).
    :ok = Scene.input(scene, %{"reload" => true})
    assert eventually(fn -> status(scene).ammo == 6 end, 20)
    assert [[_, :reload | _] | _] = status(scene).events

    # The key fire (the space bar, a controller) shoots at the sight. A hit
    # on the leader gives 300 points.
    :ok = Scene.input(scene, %{"aim" => Tuple.to_list(row(space, leader).pos), "fire" => true})
    assert eventually(fn -> status(scene).points == 500 end, 20)
    assert %{ammo: 5, hits: 3} = status(scene)
    assert row(space, leader) == nil

    # A shot, a load and the aim in one message: the load comes first.
    :ok = Scene.input(scene, %{"aim" => [150, 5], "reload" => true, "shots" => [[8, 150, 5]]})
    assert eventually(fn -> status(scene).fired == 8 end, 20)
    assert status(scene).ammo == 5
  end

  test "a win: the goal of each round in its time, and after the last round the person wins" do
    rounds = [test_round(%{length: 2500, goal: 100}), test_round(%{name: "Two", length: 2500, goal: 100})]
    %{space: space} = scene = scene(%{rounds: rounds})
    {_leader, drones} = Director.flock(scene.director, %{pos: {40.0, 45.0}, stations: [{120.0, 45.0}, {120.0, 72.0}]})
    [%{pos: pos} | _] = found(space, drones)
    :ok = shoot(scene, 1, pos)

    # At the end of the time, the round is clear: the flocks leave.
    assert eventually(fn -> status(scene).state == :clear end, 80)
    moment = Scene.frame(scene, 1)
    assert %{state: :clear, round: 1, points: 100, score: 100, left: 0} = moment.x
    assert ["Goal", "100 of 100"] in moment.r
    assert eventually(fn -> Enum.all?(found(space, drones), &(&1.data.mode == :leave)) end, 20)
    # A shot after the end does nothing.
    :ok = shoot(scene, 2, pos)
    Process.sleep(100)
    assert status(scene).fired == 1

    # The next round: an empty sky, a full gun, and the score stays.
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).round == 2 end, 20)
    assert %{state: :play, name: "Two", points: 0, score: 100, ammo: 6} = status(scene)
    assert rows(space, :drones) == []

    {_leader, drones} = Director.flock(scene.director, %{pos: {40.0, 45.0}, stations: [{120.0, 45.0}, {120.0, 72.0}]})
    [%{pos: pos} | _] = found(space, drones)
    :ok = shoot(scene, 3, pos)
    assert eventually(fn -> status(scene).state == :won end, 80)
    assert %{score: 200, hits: 2} = status(scene)

    # Play again: the first round, with no points. The best score stays.
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).state == :play end, 20)
    assert %{round: 1, score: 0, best: 200} = status(scene)
  end

  test "a loss: a round that ends under its goal ends the game" do
    %{space: space} = scene = scene(%{rounds: [test_round(%{length: 1500, goal: 500}), test_round()]})
    {leader, _drones} = Director.flock(scene.director, %{pos: {40.0, 45.0}, stations: [{120.0, 45.0}, {120.0, 72.0}]})
    assert eventually(fn -> status(scene).state == :over end, 60)
    assert %{round: 1, points: 0, goal: 500} = status(scene)
    # The flock leaves the sky, and is gone when it is out of the box.
    assert eventually(fn -> row(space, leader).data.mode == :leave end, 20)

    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).state == :play end, 20)
    assert %{round: 1, score: 0, ammo: 6} = status(scene)
  end

  # dodge: a sight that waits in the way of a flock does not hit it.
  test "a drone dodges the sight that waits in its way (dodge)" do
    # Six flocks at one time: three with dodge, three with the weight 0 for
    # it. The leader of a flock wanders, and its drones go with it, so one
    # flock can pass beside the sight with no dodge.
    runs =
      for alert <- [1.0, 0.0], _ <- 1..3 do
        %{space: space} = scene = scene(%{rounds: [test_round(%{alert: alert})]})
        :ok = Scene.input(scene, %{"aim" => [80, 45]})

        {leader, drones} =
          Director.flock(scene.director, %{pos: {30.0, 45.0}, stations: [{150.0, 45.0}, {150.0, 80.0}]})

        {alert, space, [leader | drones]}
      end

    # The nearest that each boid of a flock comes to the sight, while the
    # flocks fly past it. The worlds have the same ids.
    nearest =
      Enum.reduce(1..110, %{}, fn _, acc ->
        Process.sleep(100)

        for {_alert, space, ids} <- runs, %{id: id, pos: pos} <- found(space, ids), reduce: acc do
          acc ->
            far = :boids_vec.dist(pos, {80.0, 45.0})
            Map.update(acc, {space.owner, id}, far, &min(&1, far))
        end
      end)

    [dodging, still] =
      for weight <- [1.0, 0.0] do
        for {^weight, space, ids} <- runs, id <- ids, do: Map.fetch!(nearest, {space.owner, id})
      end

    # In 21 flocks of each kind: with dodge, 4 or 5 of the 5 boids of a
    # flock pass out of the reach of a shot at a drone (3), at about 6 on
    # average (5.1 to 7.5 for a flock). With no dodge, at about 2 on
    # average (1.1 to 4.1). The nearest boid of a flock then passes at 2 or
    # more in only 1 flock of 30 (6 of 173).
    assert Enum.count(dodging, &(&1 > SkyGallery.reach(:drones))) >= 12
    assert mean(dodging) > 4.5
    assert Enum.min(still) < 2.0
    assert mean(dodging) > mean(still) + 1.5
  end

  # flee: a shot near a flock scatters its drones.
  test "a shot near a flock scatters its drones away from the point of the shot (flee)" do
    %{space: space} = scene = scene(%{rounds: [test_round()]})
    {_leader, drones} = flock(scene)
    rows = found(space, drones)
    # A miss across the way of the flock: 6 from its nearest drone.
    {x, _y} = middle(rows)
    point = {x, Enum.min(for r <- rows, do: elem(r.pos, 1)) - 6.0}
    away = fn -> mean(for r <- found(space, drones), do: :boids_vec.dist(r.pos, point)) end
    before = away.()

    :ok = shoot(scene, 1, point)
    assert eventually(fn -> Enum.all?(found(space, drones), &(&1.data.mode == :scatter)) end, 10)
    assert Enum.all?(found(space, drones), &(:flee in :gen_boid.which_rules(&1.pid)))
    assert %{hits: 0, fired: 1} = status(scene)

    # In 0.6 second, the drones are about 4 farther from the point of the
    # shot: about 7 before, 11 after.
    Process.sleep(600)
    assert away.() > before + 2.5
  end

  # arrive and leader: the leader holds its place, and calls its drones
  # back.
  test "after a scatter, the leader holds its place (arrive) and its drones come back to it (leader)" do
    # 6 drones: with 4, one drone changes the mean distance too much.
    %{space: space} = scene = scene(%{rounds: [test_round(%{size: 6})]})
    {leader, drones} = flock(scene)
    rows = found(space, drones)
    {x, _y} = middle(rows)
    point = {x, Enum.min(for r <- rows, do: elem(r.pos, 1)) - 6.0}
    :ok = shoot(scene, 1, point)

    # The leader calls: it holds its place with arrive. The page sees it
    # (the size 1).
    assert eventually(fn -> row(space, leader).data.mode == :call end, 10)
    assert :arrive in :gen_boid.which_rules(row(space, leader).pid)
    assert [[_, _, _, _, 2, 1]] = kind(Scene.frame(scene, 1), 2)

    # Each 100 ms: the place of the leader, and the mean distance of its
    # drones to it.
    samples =
      for _ <- 1..45 do
        Process.sleep(100)
        %{pos: at, data: %{mode: mode}} = row(space, leader)
        {at, mode, mean(for r <- found(space, drones), do: :boids_vec.dist(r.pos, at))}
      end

    calling = Enum.take_while(samples, &(elem(&1, 1) == :call))
    {first, _, _} = hd(calling)
    {last, _, _} = List.last(calling)
    spread = Enum.map(samples, &elem(&1, 2))

    # The leader calls for 1.2 to 4 seconds, and it moves less than 3 in
    # that time (it flies 8 in a second). Its drones come back to it with
    # the rule leader: about 10 from it after the scatter, and then about
    # 4, while the leader holds its place.
    peak = Enum.max(spread)
    back = spread |> Enum.drop(Enum.find_index(spread, &(&1 == peak))) |> Enum.min()
    assert length(calling) >= 8 and length(calling) <= 40
    assert :boids_vec.dist(first, last) < 3.0
    assert peak > 8.0
    assert back < 6.0
    assert Enum.any?(samples, &(elem(&1, 1) == :cruise))
    assert Enum.all?(drones, &(:leader in :gen_boid.which_rules(row(space, &1).pid)))
  end

  # wander: the drones of a leader that falls are lost.
  test "a hit on a leader leaves its flock lost: its drones wander, and later leave the sky (wander)" do
    %{space: space} = scene = scene(%{rounds: [test_round(%{size: 6})]})
    {leader, drones} = flock(scene, {50.0, 45.0})
    :ok = shoot(scene, 1, row(space, leader).pos)
    assert eventually(fn -> status(scene).points == 300 end, 20)
    assert Enum.all?(drones, &(:boids.related(space, &1, :follows) == []))
    assert eventually(fn -> Enum.all?(found(space, drones), &(&1.data.mode == :lost)) end, 40)

    # A lost drone is slow, and has the rule wander. Half of them lose it,
    # for a measurement.
    assert Enum.all?(found(space, drones), &(:wander in :gen_boid.which_rules(&1.pid)))
    assert Enum.all?(found(space, drones), &(:boids_vec.norm(&1.vel) <= 0.6 * 8.0 + 0.1))
    {plain, wandering} = Enum.split(drones, 3)
    for id <- plain, do: :ok = :boids.delete_rule(space, id, :wander)

    # The turn of the direction of each drone in 3 seconds.
    turns =
      Enum.reduce(1..30, %{}, fn _, acc ->
        before = Map.new(found(space, drones), &{&1.id, angle(&1.vel)})
        Process.sleep(100)

        for %{id: id, vel: vel} <- found(space, drones), Map.has_key?(before, id), reduce: acc do
          acc -> Map.update(acc, id, 0.0, &(&1 + turn(before[id], angle(vel)) * 180 / :math.pi()))
        end
      end)

    # With wander, a lost drone turns about 90 degrees in 3 seconds; with no
    # wander, less than 25.
    assert mean(for id <- wandering, do: turns[id]) > 45
    assert mean(for id <- plain, do: turns[id]) < 30

    # After 5 seconds, the lost drones leave the sky.
    assert eventually(fn -> Enum.all?(found(space, wandering), &(&1.data.mode == :leave)) end, 60)
  end

  # arrive with the target {boid, sight}: a decoy goes to the sight.
  test "a leader with the sight near it lets a decoy go, which goes to the sight (arrive); a hit on it costs points" do
    %{space: space} = scene = scene(%{rounds: [test_round(%{decoys: 1, decoy_every: 500})]})
    {leader, _drones} = flock(scene)

    # The sight waits near the leader: after 0.6 second, the leader lets a
    # decoy go. The page gets the event.
    decoy =
      eventually(
        fn ->
          {x, y} = row(space, leader).pos
          :ok = Scene.input(scene, %{"aim" => [x, y + 8]})
          match?([_ | _], rows(space, :decoys)) && hd(rows(space, :decoys))
        end,
        60
      )

    assert %{group: :decoys} = decoy
    assert Enum.any?(status(scene).events, &match?([_, :decoy | _], &1))
    assert :arrive in :gen_boid.which_rules(decoy.pid)
    # One decoy at most in this round.
    Process.sleep(600)
    assert length(rows(space, :decoys)) == 1

    # The sight goes to a place of the sky 12 from the decoy, away from the
    # flock: the decoy comes to it (it flies at 7 in a second, and lives 5
    # seconds).
    {x, y} = row(space, decoy.id).pos
    target = {x, if(y > 45, do: y + 12, else: y - 12)}
    :ok = Scene.input(scene, %{"aim" => Tuple.to_list(target)})
    assert eventually(fn -> :boids_vec.dist(row(space, decoy.id).pos, target) < 2.5 end, 80)

    # A shot at the sight hits the decoy: -300 points.
    :ok = Scene.input(scene, %{"fire" => true})
    assert eventually(fn -> status(scene).points == -300 end, 20)
    assert rows(space, :decoys) == []
    assert [[_, :hit, _, _, -300, 4] | _] = status(scene).events
  end

  test "a bonus flock crosses the sky fast, and leaves it" do
    %{space: space} = scene = scene(%{rounds: [test_round(%{bonus: [200]})]})
    assert eventually(fn -> length(rows(space, :racers)) == 4 end, 40)
    [%{data: %{flock: key}} | _] = rows(space, :racers)
    [lead] = for %{id: id, data: %{role: :racer_lead}} <- rows(space, :racers), do: id

    assert Enum.all?(
             for(
               %{id: id, data: %{role: :racer}} <- rows(space, :racers),
               do: :boids.related(space, id, :follows) == [lead]
             )
           )

    # The racers fly at about 26 in a second: 3 times as fast as a flock
    # of the first round. A hit on a racer gives 250 points. They cross
    # the sky in about 7 seconds.
    Process.sleep(1500)
    speeds = for r <- rows(space, :racers), do: :boids_vec.norm(r.vel)
    assert mean(speeds) > 20
    :ok = shoot(scene, 1, hd(rows(space, :racers)).pos)
    assert eventually(fn -> status(scene).points == 250 end, 20)
    assert eventually(fn -> rows(space, :racers) == [] end, 200)
    assert :sys.get_state(scene.director).flocks |> Map.has_key?(key) == false
  end
end
