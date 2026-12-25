defmodule BoidsExamples.Games.SwarmTableTest do
  # Swarm Table: the start, the flippers, the plunger, the nudge and the
  # tilt, a win and a loss, the physics of the ball (the slope, and its
  # way along a step), and the rules of the wasps: wander, flee, arrive
  # and cohesion.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene
  alias BoidsExamples.Games.SwarmTable
  alias BoidsExamples.Games.SwarmTable.{Director, Flip, Table}

  # Start a scene in a process of its own. The scene stops with that process.
  defp scene(options) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(SwarmTable, options)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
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

  defp ball(space), do: elem(:boids.lookup(space, :ball), 1)
  defp flipper(space, side), do: elem(:boids.lookup(space, {:flipper, side}), 1)
  defp status(scene), do: Director.status(scene.director).x
  defp director(scene), do: :sys.get_state(scene.director)
  defp wasps(space, nest), do: for(%{group: {:wasps, ^nest}} = row <- :boids.snapshot(space), do: row)

  # The last point of each wasp of a nest in its scatter: look each 50 ms
  # until no wasp of the nest is in a scatter (`tries` times at most).
  defp ends(space, nest, points, tries) do
    rows = wasps(space, nest)
    points = for %{data: %{mode: :scatter}} = row <- rows, into: points, do: {row.id, row.pos}

    if tries > 0 and Enum.any?(rows, &(&1.data.mode == :scatter)) do
      Process.sleep(50)
      ends(space, nest, points, tries - 1)
    else
      points
    end
  end

  # A ball at a point with a velocity. The world has the new row of the
  # ball after its next step.
  defp place(scene, pos, vel) do
    :ok = :gen_boid.call(director(scene).ball, {:place, pos, vel})
    Process.sleep(2 * Scene.tick())
  end

  # The boids of a kind in a moment: lists of [number, x, y, angle, kind, size].
  defp kind(moment, kind), do: moment.b |> Enum.chunk_every(6) |> Enum.filter(&(Enum.at(&1, 4) == kind))

  defp mean(values), do: Enum.sum(values) / length(values)
  defp center(points), do: {mean(for({x, _} <- points, do: x)), mean(for({_, y} <- points, do: y))}

  # The mean distance from the points to their center.
  defp spread(points) do
    c = center(points)
    mean(for p <- points, do: :boids_vec.dist(p, c))
  end

  # Launch the ball, and wait for its first step: the first tick of a new
  # boid comes after a random part of the period (gen_boid), thus a ball
  # that a test places before that tick can make a very short step.
  defp launch(scene) do
    {:ok, %{pos: rest}} = :boids.lookup(scene.space, :ball)
    :ok = Scene.input(scene, %{"launch" => 1.0})
    assert eventually(fn -> status(scene).state == :play end, 20)
    assert eventually(fn -> elem(:boids.lookup(scene.space, :ball), 1).pos != rest end, 20)
  end

  # A nest is built: half of its wasps or more are at home near it.
  defp built(scene, nest), do: eventually(fn -> hd(Enum.at(status(scene).nests, nest)) >= 6 end, 300)

  # A point is in a polygon (a list of points): ray casting.
  defp inside?({x, y}, polygon) do
    polygon
    |> Enum.zip(tl(polygon) ++ [hd(polygon)])
    |> Enum.count(fn {{x1, y1}, {x2, y2}} ->
      y1 > y != y2 > y and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1
    end)
    |> rem(2) == 1
  end

  # The distance from the ball to the nearest wall, bumper or flipper at rest.
  defp room(table, flips, p) do
    walls = for w <- table.walls, do: Table.distance(p, w.a, w.b) - 0.5
    bumpers = for b <- table.bumpers, do: :boids_vec.dist(p, b.c) - b.r

    flippers =
      for f <- table.flippers do
        angle = Flip.angle(Map.fetch!(flips, f.side), f, 0.0)
        tip = :boids_vec.add(f.pivot, :boids_vec.scale({:math.cos(angle), :math.sin(angle)}, f.length))
        Table.distance(p, f.pivot, tip) - f.radius
      end

    Enum.min(walls ++ bumpers ++ flippers) - SwarmTable.radius()
  end

  defp rest_flips(table), do: Map.new(table.flippers, &{&1.side, Flip.new(&1, 0.0)})

  test "the game starts with the ball on the plunger, two flippers, the plunger and three swarms" do
    %{space: space} = scene = scene(nil)
    header = Scene.header(scene)
    assert Enum.map(header.kinds, & &1.name) == ["ball", "flippers", "plunger", "wasps"]
    assert header.ground == "night"
    assert %{walls: walls, bumpers: [_, _, _], flippers: [_, _], lanes: [_, _, _], nests: [_, _, _]} = header.table
    assert length(walls) > 20
    assert is_binary(IO.iodata_to_binary(:json.encode(header)))

    moment = Scene.frame(scene, 1)
    assert [["Score", 0], ["Best", 0], ["Balls", 3], ["Multiplier", "×1"], ["Nests open", "0 of 3"]] = moment.r
    assert %{state: :ready, number: 1, balls: 3, tilt: false, need: 3, lanes: [0, 0, 0]} = moment.x
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))
    # The ball is on the plunger, and shows (size 1).
    assert [[_, 5.0, 5.0, _, 0, 1]] = kind(moment, 0)
    assert length(kind(moment, 1)) == 2
    assert length(kind(moment, 2)) == 1
    assert length(kind(moment, 3)) == 36
    # 40 boids in all: fewer than 60.
    assert length(:boids.snapshot(space)) == 40
    # On the plunger, the ball has no rule. In play, its rule is the slope.
    assert {:ok, %{rules: []}} = :boids.boid(space, :ball)
  end

  test "the flipper model: up in 67 ms while held, down in 112 ms, and the ball knows the angle at each time" do
    [left, right] = Table.build().flippers
    model = left |> Flip.new(0.0) |> Flip.push(true, 10.0) |> Flip.push(false, 200.0)
    assert Flip.angle(model, left, 0.0) == left.rest
    assert Flip.angle(model, left, 10.0) == left.rest
    # 15 radians in a second: 58 degrees in 67 ms.
    assert_in_delta Flip.angle(model, left, 40.0), left.rest + 0.45, 1.0e-9
    assert Flip.angle(model, left, 80.0) == left.up
    assert Flip.omega(model, left, 40.0) == 15.0
    assert Flip.omega(model, left, 150.0) == 0.0
    # The release: down at 9 radians in a second.
    assert_in_delta Flip.angle(model, left, 250.0), left.up - 0.45, 1.0e-9
    assert Flip.omega(model, left, 250.0) == -9.0
    assert Flip.angle(model, left, 400.0) == left.rest
    assert Flip.turns?(model, left, 0.0, 5.0) == false
    assert Flip.turns?(model, left, 5.0, 15.0)
    # The right flipper turns the other way (clockwise) to go up.
    assert Flip.omega(Flip.push(Flip.new(right, 0.0), true, 0.0), right, 20.0) == -15.0
    # A model that advances keeps the same angles.
    later = Flip.advance(model, left, 60.0)
    assert later.events == [{200.0, false}]

    for t <- [60.0, 100.0, 210.0, 300.0],
        do: assert_in_delta(Flip.angle(later, left, t), Flip.angle(model, left, t), 1.0e-9)

    # An event before the anchor (a message that came during a step)
    # starts at the anchor.
    anchored = Flip.advance(Flip.new(left, 0.0), left, 60.0)
    assert Flip.push(anchored, true, 30.0).events == [{60.0, true}]
  end

  test "the keys turn the flippers up while they are held, and the other keys do nothing" do
    %{space: space} = scene = scene(nil)
    [left, right] = Table.build().flippers
    :ok = Scene.input(scene, %{"keys" => ["left", "up", "other", 7]})
    assert eventually(fn -> flipper(space, :left).data.angle == left.up end, 20)
    assert flipper(space, :right).data.angle == right.rest
    # Both flippers at one time.
    :ok = Scene.input(scene, %{"keys" => ["left", "right"]})
    assert eventually(fn -> flipper(space, :right).data.angle == right.up end, 20)
    assert flipper(space, :left).data.angle == left.up
    :ok = Scene.input(scene, %{"keys" => []})

    assert eventually(
             fn ->
               flipper(space, :left).data.angle == left.rest and flipper(space, :right).data.angle == right.rest
             end,
             20
           )

    # The moment shows the angle of each flipper.
    angles = for [_, _, _, angle, 1, _] <- kind(Scene.frame(scene, 1), 1), do: angle
    assert Enum.sort(angles) == Enum.sort([Float.round(left.rest, 2), Float.round(right.rest, 2)])
    # Other messages change nothing.
    assert Scene.input(scene, %{"ping" => 1}) == :ok
    assert Scene.input(scene, %{"go" => true, "nudge" => "x", "plunger" => nil}) == :ok
    assert status(scene).state == :ready
  end

  test "a pull moves the plunger, and the launch sends the ball up the lane and around the arch" do
    %{space: space} = scene = scene(nil)
    :ok = Scene.input(scene, %{"plunger" => 0.5})
    assert eventually(fn -> ball(space).pos == {3.5, 5.0} end, 20)
    assert eventually(fn -> elem(:boids.lookup(space, :plunger), 1).pos == {1.9, 5.0} end, 20)
    assert status(scene).pull == 0.5

    # A launch that is too weak falls back to the plunger.
    :ok = Scene.input(scene, %{"launch" => 0.3})
    assert status(scene).state == :play
    assert eventually(fn -> elem(ball(space).pos, 0) > 20 end, 20)
    assert eventually(fn -> status(scene).state == :ready end, 80)
    assert ball(space).pos == {5.0, 5.0}

    # The key of a controller: hold it, and let go. The pull grows for
    # one second.
    :ok = Scene.input(scene, %{"keys" => ["launch"]})
    assert eventually(fn -> status(scene).pull >= 0.9 end, 40)
    :ok = Scene.input(scene, %{"keys" => []})
    assert status(scene).state == :play
    # The ball goes up the lane, and out of it into the playfield.
    assert eventually(fn -> elem(ball(space).pos, 0) > 110 end, 40)
    assert eventually(fn -> elem(ball(space).pos, 1) > 20 end, 60)
    assert {:ok, %{rules: [rule]}} = :boids.boid(space, :ball)
    assert is_function(elem(rule, 0), 3) and elem(rule, 1) == 1.0
  end

  test "the slope is a rule of the ball, a function: the ball falls down the table at 40 units in a second for each second" do
    %{space: space} = scene = scene(nil)
    launch(scene)
    place(scene, {110.0, 45.0}, {0.0, 0.0})
    %{pos: {x0, _}, vel: {vx0, _}} = ball(space)
    t0 = System.monotonic_time(:millisecond)
    Process.sleep(500)
    %{pos: {x1, y1}, vel: {vx1, vy1}} = ball(space)
    t = (System.monotonic_time(:millisecond) - t0) / 1000
    # The change of the velocity: the slope times the time (a step of
    # difference at most, because the row of the ball is from its last step).
    assert_in_delta (vx1 - vx0) / t, -SwarmTable.slope(), 9.0
    assert x1 < x0 - 2.5
    assert y1 == 45.0 and vy1 == 0.0
    assert SwarmTable.Ball.slope(nil, [], %{}) == {-40.0, 0.0}
  end

  test "the ball does not go through a wall, a bumper or a flipper at the top speed with a step of 100 ms" do
    table = Table.build()
    flips = rest_flips(table)
    polygon = table.playfield
    :rand.seed(:exsss, {1, 2, 3})

    starts =
      Stream.repeatedly(fn -> {:rand.uniform() * 160, :rand.uniform() * 90} end)
      |> Stream.filter(&(inside?(&1, polygon) and room(table, flips, &1) > 0.1))
      |> Enum.take(400)

    for from <- starts, k <- 0..3 do
      angle = :rand.uniform() * 2 * :math.pi() + k
      vel = :boids_vec.scale({:math.cos(angle), :math.sin(angle)}, SwarmTable.top_speed())
      {to, after_vel, _contacts, way} = Table.travel(table, flips, from, vel, 0.1, 0.0)
      # A ball that drains goes out under the flippers, and that is not
      # a way through a wall.
      unless elem(to, 0) < 4 and elem(to, 1) > 30 and elem(to, 1) < 64 do
        assert inside?(to, polygon), "#{inspect(from)} at #{inspect(vel)} went out at #{inspect(to)}"
        assert room(table, flips, to) > -0.05, "#{inspect(from)} at #{inspect(vel)} is in a wall at #{inspect(to)}"
      end

      assert :boids_vec.norm(after_vel) <= SwarmTable.top_speed() + 1.0e-6
      assert hd(way) == from and List.last(way) == to
    end

    # Straight at a flipper from above, at the top speed: the ball stays
    # above it.
    left = hd(table.flippers)
    mid = :boids_vec.add(left.pivot, :boids_vec.scale({:math.cos(left.rest), :math.sin(left.rest)}, 7.0))
    from = :boids_vec.add(mid, {6.0, 0.0})
    {to, vel, _, _} = Table.travel(table, flips, from, {-SwarmTable.top_speed(), 0.0}, 0.1, 0.0)
    assert elem(to, 0) > elem(mid, 0) + 2.0 and elem(vel, 0) > 0
  end

  test "a flipper that turns up hits the ball on it up the table, and a held flipper holds the ball" do
    table = Table.build()
    left = hd(table.flippers)
    # The ball rests on the flipper, 8 units from its pivot.
    on = fn angle ->
      along = :boids_vec.add(left.pivot, :boids_vec.scale({:math.cos(angle), :math.sin(angle)}, 8.0))
      :boids_vec.add(along, :boids_vec.scale({-:math.sin(angle), :math.cos(angle)}, left.radius + SwarmTable.radius()))
    end

    from = on.(left.rest)
    pressed = Map.new(table.flippers, &{&1.side, Flip.push(Flip.new(&1, 0.0), &1.side == :left, 10.0)})
    {to, {vx, vy}, _, _} = Table.travel(table, pressed, from, {0.0, 0.0}, 0.1, 0.0)
    # The face of the flipper there moves at 15 × 8 = 120: the ball goes
    # up the table fast, and stays on the side of the flipper where it was.
    speed = :boids_vec.norm({vx, vy})
    assert speed > 80, "speed #{speed}"
    assert vx > 0 and elem(to, 0) > elem(from, 0)

    # A held flipper: the ball rolls down it to the pivot, and stays.
    up = Map.new(table.flippers, &{&1.side, %{Flip.new(&1, 0.0) | angle: &1.up, held: &1.side == :left}})

    {pos, _vel} =
      Enum.reduce(1..30, {on.(left.up), {0.0, 0.0}}, fn _, {pos, {vx, vy}} ->
        {pos, vel, _, _} = Table.travel(table, up, pos, {vx - SwarmTable.slope() * 0.1, vy}, 0.1, 0.0)
        {pos, vel}
      end)

    assert :boids_vec.dist(pos, left.pivot) < 8.0
    assert elem(pos, 0) > elem(left.pivot, 0)
  end

  test "a nudge pushes the ball; a hard shake, or the third nudge in 4 seconds, is a tilt that stops the flippers" do
    %{space: space} = scene = scene(nil)
    [left | _] = Table.build().flippers
    launch(scene)
    place(scene, {110.0, 45.0}, {0.0, 0.0})
    assert eventually(fn -> elem(ball(space).vel, 0) < -1 end, 20)
    :ok = Scene.input(scene, %{"nudge" => 0.4})
    # 12 + 16 × 0.4 = 18.4 up the table.
    assert eventually(fn -> elem(ball(space).vel, 0) > 5 end, 10)
    refute status(scene).warn
    :ok = Scene.input(scene, %{"nudge" => 0.4})
    assert status(scene).warn
    refute status(scene).tilt
    :ok = Scene.input(scene, %{"nudge" => 0.4})
    assert %{tilt: true, warn: false} = status(scene)
    # The flippers stay down, and the ball scores nothing.
    :ok = Scene.input(scene, %{"keys" => ["left"]})
    Process.sleep(200)
    assert flipper(space, :left).data.angle == left.rest
    # At a bumper: no points.
    score = status(scene).score
    place(scene, {98.0, 60.0}, {60.0, 0.0})
    Process.sleep(300)
    assert status(scene).score == score

    # The ball drains: the next ball has no tilt. A hard shake is a tilt at once.
    place(scene, {5.0, 48.0}, {-30.0, 0.0})
    assert eventually(fn -> status(scene).state == :drain end, 20)
    assert eventually(fn -> status(scene).state == :ready end, 60)
    assert %{tilt: false, balls: 2, number: 2} = status(scene)
    :ok = Scene.input(scene, %{"keys" => []})
    launch(scene)
    :ok = Scene.input(scene, %{"nudge" => 0.95})
    assert status(scene).tilt
  end

  test "a ball that drains in the 8 seconds after its launch comes back one time" do
    scene = scene(nil)
    launch(scene)
    assert status(scene).save
    place(scene, {6.0, 48.0}, {-40.0, 0.0})
    assert eventually(fn -> status(scene).state == :drain end, 20)
    assert %{kept: true, balls: 3, save: false} = status(scene)
    assert eventually(fn -> status(scene).state == :ready end, 60)
    assert %{balls: 3, number: 1} = status(scene)
    # The second drain of the same ball loses it.
    launch(scene)
    refute status(scene).save
    place(scene, {6.0, 48.0}, {-40.0, 0.0})
    assert eventually(fn -> status(scene).state == :drain end, 20)
    assert %{kept: false, balls: 2} = status(scene)
    assert eventually(fn -> status(scene).state == :ready end, 60)
    # The next ball has its ball save again.
    assert %{balls: 2, number: 2} = status(scene)
    launch(scene)
    assert status(scene).save
  end

  test "a loss: the last ball drains, and the game ends; Play again starts a new game" do
    %{space: space} = scene = scene(%{balls: 2, save: 0})

    for n <- [2, 1] do
      assert %{state: :ready, balls: ^n} = status(scene)
      launch(scene)
      # Over the drain, between the flippers.
      place(scene, {6.0, 48.0}, {-40.0, 0.0})
      assert eventually(fn -> status(scene).state == :drain end, 20)
      # The ball is gone from the table (size 0).
      assert [[_, _, _, _, 0, 0]] = kind(Scene.frame(scene, 1), 0)
      assert eventually(fn -> status(scene).state != :drain end, 60)
    end

    assert %{state: :over, balls: 0} = status(scene)
    assert ball(space).data.mode == :gone
    moment = Scene.frame(scene, 2)
    assert ["Balls", 0] in moment.r
    # The launch does nothing now.
    :ok = Scene.input(scene, %{"launch" => 1.0})
    assert status(scene).state == :over

    :ok = Scene.input(scene, %{"go" => true})
    assert %{state: :ready, balls: 2, score: 0, number: 1} = status(scene)
    assert eventually(fn -> ball(space).data.mode == :ready end, 20)
  end

  test "a win: a ball through each built nest opens it, and the three open nests win the game" do
    %{space: space} = scene = scene(%{hits: 1})
    launch(scene)
    table = Table.build()

    for {nest, i} <- Enum.with_index(table.nests) do
      assert built(scene, i)
      {x, y} = nest
      place(scene, {x + 6.0, y}, {-60.0, 0.0})
      assert eventually(fn -> Enum.at(status(scene).nests, i) |> Enum.at(2) == 1 end, 20), "nest #{i}"
      # The swarm scatters from the hit.
      assert eventually(fn -> Enum.count(wasps(space, i), &(&1.data.mode == :scatter)) >= 8 end, 20)
    end

    assert eventually(fn -> status(scene).state == :won end, 10)
    %{score: score, mult: mult} = status(scene)
    # 3 nests: 250 × 1, × 2 and × 3, a bonus of 2,000 each, and 1,000 for
    # each of the 3 balls; and the wasps that the ball struck.
    assert score >= 250 * 6 + 2000 * 3 + 3000
    assert mult == 4
    assert ["Nests open", "3 of 3"] in Scene.frame(scene, 1).r
    assert eventually(fn -> ball(space).data.mode == :gone end, 20)
    :ok = Scene.input(scene, %{"go" => true})
    assert %{state: :ready, nests: [[_, 0, 0], [_, 0, 0], [_, 0, 0]], mult: 1} = status(scene)
  end

  test "a ball that crosses a swarm scores for each wasp on its way, and those wasps scatter" do
    %{space: space} = scene = scene(nil)
    launch(scene)
    assert built(scene, 1)
    # The launched ball can score before the test places it: only the
    # events after the place count.
    %{score: before, events: old} = status(scene)
    last = Enum.max([0 | for([seq | _] <- old, do: seq)])
    new = fn -> for [seq | _] = event <- status(scene).events, seq > last, do: event end
    {x, y} = Enum.at(Table.build().nests, 1)
    # Fast, across the swarm: the wasps cannot fly away in time. The ball
    # starts in the nest, thus it also hits the nest.
    place(scene, {x + 4.0, y + 0.5}, {-110.0, 0.0})
    kinds = fn -> for [_, kind | _] <- new.(), do: kind end
    assert eventually(fn -> :wasps in kinds.() and :nest in kinds.() end, 20), "events #{inspect(new.())}"
    %{score: score} = status(scene)
    struck = for [_, :wasps, _, _, points, count] <- new.(), do: {points, count}
    assert Enum.sum(for({points, _} <- struck, do: points)) == Enum.sum(for({_, count} <- struck, do: 10 * count))
    assert score - before >= 250 + 10
    assert Enum.count(wasps(space, 1), &(&1.data.mode == :scatter)) >= 1
  end

  test "the three lanes at the top: a ball through each one lights it, and the third raises the multiplier" do
    scene = scene(nil)
    launch(scene)

    for {{{ax, ay}, {_bx, by}}, i} <- Enum.with_index(Table.build().lanes) do
      place(scene, {ax + 4.0, (ay + by) / 2}, {-50.0, 0.0})
      assert eventually(fn -> Enum.at(status(scene).lanes, i) == 1 or status(scene).mult == 2 end, 20)
    end

    assert %{mult: 2, lanes: [0, 0, 0]} = status(scene)
    assert ["Multiplier", "×2"] in Scene.frame(scene, 1).r
  end

  # --- The rules of the wasps ------------------------------------------

  test "wander: the wasps at home keep moving, and stay near their nest" do
    %{space: space} = scene(nil)
    Process.sleep(1500)
    nests = Table.build().nests

    # 4 seconds: in a shorter time, a wasp that turns back can have a
    # short path.
    paths =
      for _ <- 1..40, reduce: %{} do
        acc ->
          Process.sleep(100)

          for {nest, i} <- Enum.with_index(nests), row <- wasps(space, i), reduce: acc do
            acc -> Map.update(acc, row.id, [{row.pos, nest}], &[{row.pos, nest} | &1])
          end
      end

    speeds =
      for {_id, points} <- paths, length(points) == 40 do
        positions = Enum.map(points, &elem(&1, 0))

        Enum.zip(positions, tl(positions))
        |> Enum.map(fn {a, b} -> :boids_vec.dist(a, b) end)
        |> Enum.sum()
        |> Kernel./(3.9)
      end

    far = for {_id, points} <- paths, {pos, nest} <- points, do: :boids_vec.dist(pos, nest)
    # Each wasp moves at 1 unit in a second or more (the speed at home is
    # 6 at most), and the swarms stay near their nests.
    assert length(speeds) >= 34
    assert Enum.min(speeds) > 1.0, "speeds #{inspect(Enum.min_max(speeds))}"
    assert mean(far) < 5.0
    assert Enum.max(far) < 9.0
  end

  test "flee: the wasps fly away from a ball near their nest" do
    %{space: space} = scene(nil)
    Process.sleep(1000)
    [nest | _] = Table.build().nests
    away = fn -> mean(for w <- wasps(space, 0), do: :boids_vec.dist(w.pos, nest)) end
    before = away.()
    # A ball that does not move, at the nest: a boid of the group ball.
    {:ok, _} = :boids.add(space, %{id: :still, pos: nest, group: :ball, rules: [], max_speed: 0.0})
    # They fly to the radius of flee (9): the mean distance increases by
    # about 4 in each second, and it is 9.0 after about 2.3 seconds. The
    # other swarms do not move away.
    assert before < 4.0
    assert eventually(fn -> away.() > 8.5 end, 80), "mean #{away.()}"
    other = Enum.at(Table.build().nests, 1)
    assert mean(for w <- wasps(space, 1), do: :boids_vec.dist(w.pos, other)) < 5.0
  end

  test "arrive: after a scatter, each wasp comes back to its nest, and the swarm builds the nest again" do
    %{space: space} = scene = scene(nil)
    nest = Enum.at(Table.build().nests, 2)
    assert built(scene, 2)
    for pid <- Map.fetch!(director(scene).wasps, 2), do: :gen_boid.cast(pid, {:scatter, nest, 1000})
    assert eventually(fn -> Enum.all?(wasps(space, 2), &(&1.data.mode == :scatter)) end, 20)
    assert eventually(fn -> hd(Enum.at(status(scene).nests, 2)) == 0 end, 20)
    # The scatter of each wasp ends at a random time, 1 to 2 seconds after
    # the hit. Then the swarm is far from the nest (about 20 in the mean,
    # less when the machine is busy).
    scattered = ends(space, 2, %{}, 60)
    assert map_size(scattered) == length(wasps(space, 2))
    far = mean(for {_id, p} <- scattered, do: :boids_vec.dist(p, nest))
    assert far > 8.0, "far #{far}"
    t0 = System.monotonic_time(:millisecond)

    # The nest is built again (9 of the 12 wasps at home near it), and the
    # swarm is near it: in about 3 seconds after the end of the last
    # scatter.
    near = fn -> mean(for w <- wasps(space, 2), do: :boids_vec.dist(w.pos, nest)) end
    assert eventually(fn -> hd(Enum.at(status(scene).nests, 2)) >= 9 and near.() < 4.0 end, 200)
    assert System.monotonic_time(:millisecond) - t0 < 8000
    home = wasps(space, 2)
    # Each wasp is nearer to the nest than at the end of its scatter, and
    # the swarm is together again.
    for w <- home, do: assert(:boids_vec.dist(w.pos, nest) < :boids_vec.dist(scattered[w.id], nest))
    assert spread(Enum.map(home, & &1.pos)) < spread(Map.values(scattered)) / 2
  end

  test "cohesion: a wasp steers to the middle of the wasps of its own swarm that it sees" do
    %{space: space} = scene(nil)
    Process.sleep(1500)

    # Its force (with no weight) and its velocity together, the velocity
    # that it wants, point there.
    angles =
      for i <- 0..2,
          %{id: id} <- wasps(space, i),
          {:ok, boid} = :boids.boid(space, id),
          boid.data.mode != :scatter,
          seen = :boids.sense(space, boid),
          mates = for(%{group: {:wasps, ^i}} = n <- seen, do: :boids_vec.add(boid.pos, n.offset)),
          length(mates) >= 2,
          to = :boids_vec.sub(center(mates), boid.pos),
          :boids_vec.norm(to) > 0.5 do
        {forces, _} = :boids_boid.forces(boid, seen, %{dt: 0.05})
        {_, force} = List.keyfind(forces, :cohesion, 0)
        # The force of a rule is times its weight: 0.5 at home, 1 when it builds.
        weight = elem(List.keyfind(boid.rules, :cohesion, 0), 1)
        wants = :boids_vec.add(:boids_vec.scale(force, 1 / weight), boid.vel)
        :boids_vec.dot(wants, to) / max(:boids_vec.norm(wants) * :boids_vec.norm(to), 1.0e-9)
      end

    assert length(angles) >= 10
    assert Enum.min(angles) > 0.999
  end
end
