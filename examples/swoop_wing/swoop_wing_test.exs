defmodule BoidsExamples.Games.SwoopWingTest do
  # Swoop Wing: the ship and its keys, a win and a loss, and the rules of
  # the swifts: follow, arrive, pursue, leader, and separation with flee
  # when a wing loses its leader.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene
  alias BoidsExamples.Games.SwoopWing
  alias BoidsExamples.Games.SwoopWing.{Director, Shot}

  # Start a scene in a process of its own. The scene stops with that process.
  defp scene(definition) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(SwoopWing, definition)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
  end

  # A level for a test: one wave of one wing of 5 swifts that start at
  # their places, and no dive.
  defp level(changes \\ %{}) do
    Map.merge(
      %{
        name: "Test",
        waves: [[5]],
        dive_every: 600_000,
        together: 1,
        escorts: 4,
        quills: 0,
        dive_speed: 22.0,
        enter: false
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
  defp swifts(space), do: rows(space, :birds)
  defp swift(space, id), do: Enum.find(swifts(space), &(&1.id == id))
  defp ship(space), do: elem(:boids.lookup(space, :ship), 1)
  defp status(scene), do: Director.status(scene.director)

  # The boids of a kind in a moment: lists of [number, x, y, angle, kind, size].
  defp kind(moment, kind), do: moment.b |> Enum.chunk_every(6) |> Enum.filter(&(Enum.at(&1, 4) == kind))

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

  test "the game starts with a ship and a wave, and the keys move the ship along the ground and shoot" do
    %{space: space} = scene = scene(nil)
    header = Scene.header(scene)
    assert Enum.map(header.kinds, & &1.name) == ["ship", "swifts", "leaders", "sparks", "quills"]
    assert header.ground == "night"

    moment = Scene.frame(scene, 1)
    assert [["Score", 0], ["Best", 0], ["Ships", 3], ["Level", "1 of 3"], ["Wave", "0 of 2"], ["Swifts", 0]] = moment.r
    assert %{state: :play, level: 1, levels: 3, name: "Dawn", ships: 3, places: []} = moment.x
    # The ship is on the ground, and safe at the start (size 2).
    assert [[_, 80.0, 6.0, _, 0, 2]] = kind(moment, 0)
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))

    # The first wave flies in after 1 second. The first swift of a wing
    # is its leader.
    assert eventually(fn -> length(swifts(space)) >= 3 end, 80)
    moment = Scene.frame(scene, 2)
    assert ["Wave", "1 of 2"] in moment.r
    assert [_ | _] = kind(moment, 2)
    assert [_ | _] = kind(moment, 1)
    assert Enum.all?(swifts(space), &(&1.data.mode == :enter))

    # The keys move the ship along the ground, and it shoots sparks. The
    # other keys do nothing.
    :ok = Scene.input(scene, %{"keys" => ["right", "fire", "up", "other", 7]})
    assert eventually(fn -> elem(ship(space).pos, 0) > 95 end, 40)
    assert {_x, 6.0} = ship(space).pos
    assert eventually(fn -> rows(space, :sparks) != [] end, 20)
    assert [_ | _] = kind(Scene.frame(scene, 3), 3)

    :ok = Scene.input(scene, %{"keys" => ["left"]})
    {x, _y} = ship(space).pos
    assert eventually(fn -> elem(ship(space).pos, 0) < x - 10 end, 40)
    # The ship stays in the box.
    assert eventually(fn -> ship(space).pos == {4.0, 6.0} end, 100)

    # Other messages change nothing.
    assert Scene.input(scene, %{"ping" => 1}) == :ok
    assert Scene.input(scene, %{"go" => true}) == :ok
    assert status(scene).x.state == :play
  end

  test "a spark hits a swift on its way, also when it goes past the swift in one step" do
    # A spark that moves 6.4 in a step, at 0 to 9 below a swift.
    assert SwoopWing.crossed?({0.0, 5.0}, {0.0, 1.0}, 6.4, 2.2)
    assert SwoopWing.crossed?({1.5, 8.0}, {0.0, 1.0}, 6.4, 2.2)
    assert SwoopWing.crossed?({0.0, -1.0}, {0.0, 1.0}, 6.4, 2.2)
    # Too far to a side, behind, or too far ahead for this step.
    refute SwoopWing.crossed?({3.0, 5.0}, {0.0, 1.0}, 6.4, 2.2)
    refute SwoopWing.crossed?({0.0, -3.0}, {0.0, 1.0}, 6.4, 2.2)
    refute SwoopWing.crossed?({0.0, 9.0}, {0.0, 1.0}, 6.4, 2.2)

    %{space: space} = scene = scene(%{levels: [level()]})
    assert eventually(fn -> length(swifts(space)) == 5 end, 60)
    %{pos: {x, y}} = Enum.find(swifts(space), &(not &1.data.leader))
    spark = %{pos: {x, y - 12}, vel: {0.0, 64.0}, group: :sparks, hits: [:birds], radius: 2.2, life: 1500}
    {:ok, _} = :gen_boid.start(space, Shot, spark)

    # A swift in the formation gives 50 points. The page gets the event.
    assert eventually(fn -> status(scene).x.score == 50 end, 40)
    assert length(swifts(space)) == 4
    assert [[_, :pop, _, _, 50, 0]] = status(scene).x.events
  end

  test "a win: a level is clear when its waves are gone; after the last level the person wins" do
    levels = [level(), level(%{name: "Two", waves: [[1], [2]]})]
    %{space: space} = scene = scene(%{levels: levels})
    assert eventually(fn -> length(swifts(space)) == 5 end, 60)

    # A leader gives 150 points, and each other swift 50.
    for %{pid: pid} <- Enum.sort_by(swifts(space), &(not &1.data.leader)), do: :gen_boid.cast(pid, :hit)
    assert eventually(fn -> status(scene).x.state == :clear end, 40)
    moment = Scene.frame(scene, 1)
    assert %{state: :clear, score: 350, level: 1} = moment.x
    assert ["Swifts", 0] in moment.r

    # The next level: two waves. The second wave comes when the first is gone.
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).x.level == 2 and length(swifts(space)) == 1 end, 60)
    assert %{state: :play, wave: 1, waves: 2} = status(scene).x

    for %{pid: pid} <- swifts(space), do: :gen_boid.cast(pid, :hit)
    assert eventually(fn -> status(scene).x.wave == 2 and length(swifts(space)) == 2 end, 80)
    assert status(scene).x.state == :play
    for %{pid: pid} <- swifts(space), do: :gen_boid.cast(pid, :hit)
    assert eventually(fn -> status(scene).x.state == :won end, 40)
    assert status(scene).x.score == 350 + 150 + 150 + 50

    # Play again: the first level, with no points.
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).x.state == :play end, 20)
    assert %{level: 1, score: 0, ships: 3} = status(scene).x
    assert ["Best", 700] in status(scene).r
  end

  test "a loss: a quill or a swift that touches the ship costs a ship, and the game ends with the last ship" do
    %{space: space} = scene = scene(%{levels: [level()], ships: 2})
    assert eventually(fn -> length(swifts(space)) == 5 end, 60)
    %{pid: ship} = ship(space)

    # The ship is safe for 2 seconds: a quill does nothing.
    :gen_boid.cast(ship, :hit)
    Process.sleep(150)
    assert %{group: :ship, data: %{safe: true}} = ship(space)

    # After the safe time, a quill costs a ship. The page does not show
    # the wreck, and gets the event.
    assert eventually(fn -> ship(space).data.safe == false end, 80)
    :gen_boid.cast(ship, :hit)
    assert eventually(fn -> ship(space).group == :wreck end, 20)
    moment = Scene.frame(scene, 1)
    assert [[_, _, _, _, 0, 0]] = kind(moment, 0)
    assert ["Ships", 1] in moment.r
    assert [[_, :boom, 80.0, 6.0, 0, 0] | _] = moment.x.events

    # 2 seconds later, the next ship comes. It is safe for 2 seconds.
    assert eventually(fn -> ship(space).group == :ship end, 60)
    assert %{pos: {80.0, 6.0}, data: %{safe: true}} = ship(space)
    assert eventually(fn -> ship(space).data.safe == false end, 80)

    # A swift that touches the ship crashes into it: the last ship is
    # gone, and the swift too, with no points.
    %{id: id} = hd(swifts(space))
    :ok = :boids.update(space, id, %{pos: {80.0, 7.5}, vel: {0.0, 0.0}})
    assert eventually(fn -> status(scene).x.state == :over end, 40)
    assert eventually(fn -> swift(space, id) == nil end, 20)
    moment = Scene.frame(scene, 2)
    assert %{state: :over, ships: 0, score: 0} = moment.x
    assert ["Ships", 0] in moment.r

    # Play again: the ships of the start.
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).x.state == :play end, 20)
    assert %{level: 1, ships: 2, score: 0} = status(scene).x
    assert %{group: :ship} = ship(space)
  end

  # follow: a swift that flies in stays near the path of its wing.
  test "a wing flies in along a curved path (follow), then each swift takes its place" do
    %{space: space} = scene(%{levels: [level(%{enter: true})]})
    path = SwoopWing.wing_path(0)

    samples =
      Enum.reduce_while(1..300, [], fn _, samples ->
        Process.sleep(50)
        rows = swifts(space)

        if length(rows) == 5 and Enum.all?(rows, &(&1.data.mode == :form)),
          do: {:halt, samples},
          else: {:cont, samples ++ for(%{data: %{mode: :enter}, pos: pos} <- rows, do: to_path(pos, path))}
      end)

    # All the swifts flew in, along the path. The mean distance to the
    # path is about 0.3, and the largest about 1.1.
    assert length(samples) > 200
    assert mean(samples) < 1.0
    assert Enum.max(samples) < 3.0
    assert Enum.all?(swifts(space), &(:arrive in :gen_boid.which_rules(&1.pid)))
  end

  # arrive: the places move with the formation, and the swifts stay at them.
  test "each swift arrives at its place, and stays at it while the formation moves (arrive)" do
    %{space: space, director: director} = scene(%{levels: [level(%{waves: [[6, 6]]})]})
    assert eventually(fn -> length(swifts(space)) == 12 end, 60)
    %{t0: t0, slots: slots} = :sys.get_state(director)
    error = fn row -> :boids_vec.dist(row.pos, SwoopWing.place(slots[row.id], t0, row.data.leader)) end

    # A swift far from its place arrives at it.
    %{id: id, pos: {x, y}} = Enum.find(swifts(space), &(not &1.data.leader))
    :ok = :boids.update(space, id, %{pos: {x + 12, y - 16}})
    assert eventually(fn -> error.(swift(space, id)) > 15 end, 20)
    assert eventually(fn -> error.(swift(space, id)) < 1.5 end, 80)

    # For 4 seconds, the formation moves (about 19 from side to side),
    # and the swifts stay at their places: the mean distance is about 0.2.
    samples =
      for _ <- 1..40 do
        Process.sleep(100)
        rows = swifts(space)
        {mean(Enum.map(rows, error)), mean(Enum.map(rows, &elem(&1.pos, 0)))}
      end

    {errors, middles} = Enum.unzip(samples)
    assert mean(errors) < 1.0
    assert Enum.max(middles) - Enum.min(middles) > 8
    assert Enum.all?(swifts(space), &(&1.data.mode == :form))
  end

  # pursue and leader: the leader dives at the ship, and its escorts
  # follow it by their relation.
  test "a leader dives at the ship (pursue), and its escorts follow it (leader, by the relation follows)" do
    %{space: space} = scene(%{levels: [level(%{dive_every: 500})]})
    assert eventually(fn -> length(swifts(space)) == 5 end, 60)
    [%{id: leader}] = Enum.filter(swifts(space), & &1.data.leader)
    escorts = for %{id: id} <- swifts(space), id != leader, do: id
    assert Enum.all?(escorts, &(:boids.related(space, &1, :follows) == [leader]))
    assert eventually(fn -> swift(space, leader).data.mode == :dive end, 60)
    assert :pursue in :gen_boid.which_rules(swift(space, leader).pid)
    assert eventually(fn -> Enum.all?(escorts, &(swift(space, &1).data.mode == :escort)) end, 10)
    assert Enum.all?(escorts, &(:leader in :gen_boid.which_rules(swift(space, &1).pid)))

    # The dive: the leader and its escorts, until the leader goes back.
    samples =
      Enum.reduce_while(1..200, [], fn _, samples ->
        Process.sleep(50)

        case swift(space, leader) do
          %{data: %{mode: :dive}, pos: pos} ->
            near = for %{data: %{mode: :escort}, pos: at} <- swifts(space), do: :boids_vec.dist(pos, at)
            {:cont, samples ++ [{pos, near}]}

          _ ->
            {:halt, samples}
        end
      end)

    # The leader comes from about 77 to about 5.5 from the ship, and at
    # the end of its dive it is above the ship.
    {ship_x, ship_y} = ship(space).pos
    [{start, _} | _] = samples
    {{end_x, _}, _} = List.last(samples)
    distances = for {pos, _} <- samples, do: :boids_vec.dist(pos, {ship_x, ship_y})
    assert hd(distances) > 60
    assert Enum.min(distances) < 10
    assert abs(elem(start, 0) - ship_x) > 9 and abs(end_x - ship_x) < 4

    # The escorts follow the leader: in all the dive, each escort stays
    # near it (in 40 dives, 15.4 to 15.6 at most, at the start of the
    # dive). They come nearer to it: about 9 in the first second of the
    # dive, and 5.3 to 8.3 in the last second (40 dives, at least 0.8 less
    # than in the first second). The distance at the end changes from
    # dive to dive, so the test compares the two seconds.
    first = samples |> Enum.take(20) |> Enum.flat_map(&elem(&1, 1))
    last = samples |> Enum.take(-20) |> Enum.flat_map(&elem(&1, 1))
    assert length(first) >= 60 and length(last) >= 60
    assert samples |> Enum.flat_map(&elem(&1, 1)) |> Enum.max() < 18
    assert mean(last) < mean(first)
  end

  # separation and flee: a wing with no leader scatters; then the
  # relations change: the wing has a new leader.
  test "a hit on a leader scatters its wing (flee, separation), and the wing gets a new leader (relations)" do
    %{space: space} = scene = scene(%{levels: [level(%{waves: [[6]]})]})
    assert eventually(fn -> length(swifts(space)) == 6 end, 60)
    [%{id: old, pid: pid, pos: point}] = Enum.filter(swifts(space), & &1.data.leader)
    others = for %{id: id} <- swifts(space), id != old, do: id
    points = fn -> for id <- others, row = swift(space, id), do: row.pos end
    away = fn -> mean(for p <- points.(), do: :boids_vec.dist(p, point)) end
    {away_before, spread_before} = {away.(), spread(points.())}

    :gen_boid.cast(pid, :hit)
    assert eventually(fn -> Enum.all?(others, &(swift(space, &1).data.mode == :scatter)) end, 20)
    rules = :gen_boid.which_rules(swift(space, hd(others)).pid)
    assert :flee in rules and :separation in rules

    # After 1 second, the swifts are farther from the point where the
    # leader fell (about 15 before, 27 after), and farther from each
    # other (8 before, about 10 after).
    Process.sleep(1000)
    assert away.() > away_before + 6
    assert spread(points.()) > spread_before + 1.0

    # Then the wing has a new leader. Each other swift has the relation
    # follows to it, and no relation to the old leader.
    new = eventually(fn -> Enum.find(others, &swift(space, &1).data.leader) end, 60)
    assert new != nil
    rest = others -- [new]
    assert Enum.all?(rest, &(:boids.related(space, &1, :follows) == [new]))
    assert Enum.sort(:boids.related_to(space, new, :follows)) == Enum.sort(rest)
    assert :boids.related_to(space, old, :follows) == []
    assert Enum.any?(status(scene).x.events, &match?([_, :lead | _], &1))
    # A leader in the formation gave 150 points.
    assert status(scene).x.score == 150
  end
end
