defmodule BoidsExamples.Games.FlockWallTest do
  # Flock Wall: the paddle and its controls, the ball and its spin, a win
  # and a loss, and the rules of the birds: arrive at a place that moves,
  # flee and separation in a scatter, alignment and cohesion that keep the
  # scattered birds together, and a wall that closes its gaps.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene
  alias BoidsExamples.Games.FlockWall
  alias BoidsExamples.Games.FlockWall.{Ball, Bird, Director}

  # Start a scene in a process of its own. The scene stops with that process.
  defp scene(definition) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(FlockWall, definition)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
  end

  # A level for a test: the birds start at their places, and the wall
  # does not move.
  defp level(changes \\ %{}) do
    Map.merge(
      %{
        name: "Test",
        shape: :ridge,
        y: 60.0,
        sway: {0.0, 1000},
        bob: {0.0, 1000},
        turn: 0.0,
        orbit: 0.0,
        speed: 60.0,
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
  defp birds(space), do: rows(space, :birds)
  defp paddle(space), do: elem(:boids.lookup(space, :paddle), 1)
  defp ball(space), do: :boids.lookup(space, :ball)
  defp status(scene), do: Director.status(scene.director)
  defp state(scene), do: :sys.get_state(scene.director)

  # The boids of a kind in a moment: lists of [number, x, y, angle, kind, size].
  defp kind(moment, kind), do: moment.b |> Enum.chunk_every(6) |> Enum.filter(&(Enum.at(&1, 4) == kind))

  defp mean(values), do: Enum.sum(values) / length(values)

  # The ball hits a bird at a point: the message of the ball.
  defp hit(space, id, point) do
    {:ok, %{pid: pid}} = :boids.lookup(space, id)
    :gen_boid.cast(pid, {:hit, point, false})
  end

  # The point of each place of the wall now, in the order of the places.
  defp places(scene) do
    %{level: level, slots: slots, t0: t0} = state(scene)
    for slot <- slots, do: FlockWall.place(level, slot, t0)
  end

  # The mean distance from each point to its nearest other point.
  defp spread(points) do
    mean(for p <- points, do: points |> List.delete(p) |> Enum.map(&:boids_vec.dist(p, &1)) |> Enum.min())
  end

  # The length of the mean of the directions: 1 when all go one way, 0
  # when the directions cancel.
  defp order(velocities) do
    units = for v <- velocities, :boids_vec.norm(v) > 0, do: :boids_vec.normalize(v)
    :boids_vec.norm(:boids_vec.scale(Enum.reduce(units, {0.0, 0.0}, &:boids_vec.add/2), 1 / length(units)))
  end

  test "the shapes of the walls: places in the box, apart from each other, the front first" do
    for {name, count} <- [ridge: 24, skein: 35, wheel: 37, twins: 38] do
      slots = FlockWall.shape(name)
      assert length(slots) == count and length(Enum.uniq(slots)) == count, "#{name}"
    end

    for level <- FlockWall.levels(), t <- 0..30_000//250 do
      points = for slot <- FlockWall.slots(level), do: FlockWall.place(level, slot, 0, t)
      assert Enum.all?(points, fn {x, y} -> x > 4 and x < 156 and y > 20 and y < 87 end), "#{level.name} at #{t}"
      # The birds of a wall are 4.4 apart or more: the ball does not go
      # between two of them.
      assert spread(points) >= 4.4 and spread(points) <= 7.0, "#{level.name}: #{spread(points)}"
    end

    # The front line of the ridge comes first, from its middle out; the
    # wheel keeps its outer ring, and its middle comes last.
    [first, second | _] = FlockWall.shape(:ridge)
    assert {_, _, dx, -2.7} = first
    assert abs(dx) < 4
    assert {_, _, _, -2.7} = second
    assert {_, _, _, 2.7} = Enum.at(FlockWall.shape(:ridge), 12)
    wheel = FlockWall.shape(:wheel)
    assert Enum.all?(Enum.take(wheel, 18), fn {_, _, dx, dy} -> abs(:math.sqrt(dx * dx + dy * dy) - 18.6) < 0.01 end)
    assert List.last(wheel) == {0.0, 0.0, 0.0, 0.0}
  end

  test "the ball finds the first touch on its way, and bounces" do
    # A ball 10 below a bird, at 60 in a second: it touches the circle of
    # 3.5 after (10 - 3.5) / 60 seconds, also in a long step.
    assert_in_delta FlockWall.contact({0.0, -10.0}, {0.0, 60.0}, 0.2, 3.5), 6.5 / 60, 1.0e-9
    # Too short a step, past the bird, going away, or in it and going in.
    assert FlockWall.contact({0.0, -10.0}, {0.0, 60.0}, 0.05, 3.5) == nil
    assert FlockWall.contact({5.0, -10.0}, {0.0, 60.0}, 0.2, 3.5) == nil
    assert FlockWall.contact({0.0, -10.0}, {0.0, -60.0}, 0.2, 3.5) == nil
    assert FlockWall.contact({0.0, -2.0}, {0.0, 60.0}, 0.1, 3.5) == 0.0

    assert FlockWall.bounce({3.0, -4.0}, {0.0, 1.0}) == {3.0, 4.0}
    assert FlockWall.bounce({3.0, 4.0}, {0.0, 1.0}) == {3.0, 4.0}
    # The middle of the paddle sends the ball up, an end at 60 degrees.
    assert FlockWall.from_paddle(0.0, 60.0) == {0.0, 60.0}
    {vx, vy} = FlockWall.from_paddle(1.5, 60.0)
    assert_in_delta :math.atan2(vx, vy), :math.pi() / 3, 1.0e-9
    # A flat ball becomes steeper, with the same speed.
    {vx, vy} = FlockWall.steep({60.0, 1.0})
    speed = :boids_vec.norm({60.0, 1.0})
    assert vx > 0 and vy > 0
    assert_in_delta :boids_vec.norm({vx, vy}), speed, 1.0e-9
    assert_in_delta vy, 0.3 * speed, 1.0e-9
    assert FlockWall.steep({30.0, 40.0}) == {30.0, 40.0}
  end

  test "the game starts with the paddle, the ball on it and a wall; the controls move the paddle and launch the ball" do
    %{space: space} = scene = scene(%{launch: nil})
    header = Scene.header(scene)
    assert Enum.map(header.kinds, & &1.name) == ["paddle", "ball", "birds", "hurt", "away"]
    assert %{half: 10.0, deck: 5.0} = header

    moment = Scene.frame(scene, 1)
    assert [["Score", 0], ["Best", 0], ["Balls", 3], ["Level", "1 of 4"], ["Birds", 24]] = moment.r
    assert %{state: :play, level: 1, levels: 4, name: "Ridge", held: true, balls: 3} = moment.x
    # The paddle holds the ball (size 1). The birds come in from the sky.
    assert [[_, 80.0, 5.0, _, 0, 1]] = kind(moment, 0)
    assert length(kind(moment, 2)) == 24
    assert Enum.all?(birds(space), &(&1.data.mode in [:back, :hold]))
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))

    # A place (the tilt or the mouse): the paddle arrives there fast, and
    # stays on the ground and in the box.
    :ok = Scene.input(scene, %{"paddle" => 120})
    t0 = System.monotonic_time(:millisecond)
    assert eventually(fn -> abs(elem(paddle(space).pos, 0) - 120) < 0.5 end, 20)
    took = System.monotonic_time(:millisecond) - t0
    assert took < 600, "the paddle took #{took} ms for 40 units"
    assert {_, 5.0} = paddle(space).pos
    :ok = Scene.input(scene, %{"paddle" => 500})
    assert eventually(fn -> paddle(space).pos == {150.0, 5.0} end, 20)

    # A speed (the keys or a stick): the paddle moves while the key is
    # down, at 100 units in a second, and stops when it goes up.
    :ok = Scene.input(scene, %{"move" => -1})
    Process.sleep(400)
    :ok = Scene.input(scene, %{"move" => 0})
    Process.sleep(200)
    {x, _} = paddle(space).pos
    assert x > 95 and x < 125, "#{x}"
    Process.sleep(200)
    assert_in_delta elem(paddle(space).pos, 0), x, 0.5

    # Messages that are not controls change nothing.
    for message <- [
          %{"paddle" => "x"},
          %{"move" => nil},
          %{"spin" => "a"},
          %{"launch" => 1},
          %{"go" => true},
          %{"x" => 1}
        ] do
      assert Scene.input(scene, message) == :ok
    end

    assert status(scene).x.state == :play
    assert ball(space) == :error

    # A tap or the space bar launches the ball from the paddle, up.
    :ok = Scene.input(scene, %{"launch" => true})
    assert eventually(fn -> match?({:ok, %{vel: {_, vy}}} when vy > 0, ball(space)) end, 20)
    assert status(scene).x.held == false
    assert [[_, _, _, _, 0, 0]] = kind(Scene.frame(scene, 2), 0)
    assert [[_, _, _, _, 1, _]] = kind(Scene.frame(scene, 3), 1)
    # The ball keeps the speed of the level.
    {:ok, %{vel: vel}} = ball(space)
    assert_in_delta :boids_vec.norm(vel), 60.0, 0.01
  end

  test "the paddle launches the ball after some seconds, and the ball bounces on the paddle" do
    # One bird far from the way of the ball.
    %{space: space} = scene = scene(%{launch: 300, levels: [level(%{shape: [{0.0, 0.0, 70.0, 25.0}]})]})
    assert eventually(fn -> match?({:ok, _}, ball(space)) end, 30)
    # The paddle stays under the ball: the ball goes up, comes down, and
    # goes up again from the paddle.
    assert follow(scene, [:up, :down, :up], 160) == []
    assert status(scene).x.balls == 3
    assert Enum.count(status(scene).x.events, &match?([_, :launch | _], &1)) == 1
  end

  # Move the paddle under the ball until the ball went the ways of the
  # list (up and down), for `tries` times 50 ms at most. The result is the
  # ways that the ball did not go.
  defp follow(_scene, [], _tries), do: []
  defp follow(_scene, ways, 0), do: ways

  defp follow(%{space: space} = scene, [way | rest] = ways, tries) do
    Process.sleep(50)

    case ball(space) do
      {:ok, %{pos: {x, _y}, vel: {_vx, vy}}} ->
        Scene.input(scene, %{"paddle" => x})

        if (way == :up and vy > 0) or (way == :down and vy < 0),
          do: follow(scene, rest, tries - 1),
          else: follow(scene, ways, tries - 1)

      :error ->
        ways
    end
  end

  test "the rule of the ball: a swipe as the ball meets the paddle gives it spin, and the ball curves" do
    # The rule: a force across the velocity, counter-clockwise for a
    # positive spin.
    assert Ball.curve(%{vel: {0.0, 60.0}, state: %{spin: 1.0}}, [], %{}) == {-60.0, 0.0}
    assert Ball.curve(%{vel: {0.0, 60.0}, state: %{spin: 0.0}}, [], %{}) == {-0.0, 0.0}
    # A swipe to +x turns a ball that goes up to +x: clockwise.
    assert Ball.spin_of(1.0) == -1.5 and Ball.spin_of(-3.0) == 1.5

    # The direction of the ball in 0.5 seconds after a launch, with a
    # swipe just before the launch, a swipe 1 second before it, and a
    # swipe just after it.
    turned = fn swipe ->
      %{space: space} = scene = scene(%{launch: nil, levels: [level(%{shape: [{0.0, 0.0, 70.0, 25.0}]})]})
      Process.sleep(200)

      case swipe do
        :before ->
          Scene.input(scene, %{"spin" => 1.0, "launch" => true})

        :late ->
          Scene.input(scene, %{"spin" => 1.0})
          Process.sleep(1000)
          Scene.input(scene, %{"launch" => true})

        :after ->
          Scene.input(scene, %{"launch" => true})
          Process.sleep(100)
          Scene.input(scene, %{"spin" => 1.0})

        :none ->
          Scene.input(scene, %{"launch" => true})
      end

      assert eventually(fn -> match?({:ok, _}, ball(space)) end, 20)
      {:ok, %{vel: {vx0, vy0}}} = ball(space)
      Process.sleep(500)
      {:ok, %{vel: {vx1, vy1}, data: %{spin: spin}}} = ball(space)
      curves = for [_, :curve, _, _, _, s] <- status(scene).x.events, do: s
      {:math.atan2(vy1, vx1) - :math.atan2(vy0, vx0), spin, curves}
    end

    {angle, spin, curves} = turned.(:before)
    # A turn of 0.61 radians in 0.5 seconds with no loss of the spin; the
    # spin fades in 1.2 seconds.
    assert angle < -0.35 and angle > -0.8, "#{angle} radians"
    assert spin < -0.8 and spin > -1.4
    assert curves == [1.0]

    {angle, _spin, curves} = turned.(:after)
    assert angle < -0.3, "#{angle} radians"
    assert curves == [1.0]

    {angle, spin, curves} = turned.(:late)
    assert abs(angle) < 0.03 and spin == 0.0 and curves == []
    {angle, _spin, _curves} = turned.(:none)
    assert abs(angle) < 0.03
  end

  test "arrive: each bird holds its place in a wall that moves" do
    # The wall moves 10 from its middle and back in 4 seconds: up to 16
    # units in a second.
    %{space: space} = scene = scene(%{launch: nil, levels: [level(%{sway: {10.0, 4000}})]})
    Process.sleep(800)
    middle = fn -> mean(for %{pos: {x, _}} <- birds(space), do: x) end
    x0 = middle.()

    gaps =
      for _ <- 1..10 do
        Process.sleep(100)
        points = places(scene)
        mean(for %{pos: pos} <- birds(space), do: points |> Enum.map(&:boids_vec.dist(pos, &1)) |> Enum.min())
      end

    x1 = middle.()
    # The wall moved, and each bird stayed near its place.
    assert abs(x1 - x0) > 4, "the wall moved #{abs(x1 - x0)}"
    assert mean(gaps) < 2.0, "a bird is #{mean(gaps)} from its place"
    assert Enum.all?(birds(space), &(&1.data.mode == :hold))
  end

  test "flee and separation: a hit scatters the birds near it, and they do not touch" do
    %{space: space} = scene = scene(%{launch: nil, levels: [level()]})
    assert eventually(fn -> Enum.all?(birds(space), &(&1.data.mode == :hold)) end, 40)
    # The ball hits a bird of the front line, from below.
    [first | _] = places(scene)
    %{id: id, pos: {x, y}} = Enum.min_by(birds(space), &:boids_vec.dist(&1.pos, first))
    point = {x, y - 3.5}
    near = for %{id: other, pos: pos} <- birds(space), :boids_vec.dist(pos, {x, y}) <= 9, do: other

    distance = fn ->
      mean(for %{id: other, pos: pos} <- birds(space), other in near, do: :boids_vec.dist(pos, point))
    end

    d0 = distance.()
    hit(space, id, point)

    # The hit bird has one hit, and the birds near the point scatter.
    scattered = fn -> for %{id: other, data: %{mode: :scatter}} <- birds(space), do: other end
    assert eventually(fn -> Enum.sort(scattered.()) == Enum.sort(near) end, 10)
    assert length(near) >= 4
    assert Enum.find(birds(space), &(&1.id == id)).data.hits == 1
    assert [_] = kind(Scene.frame(scene, 1), 3)
    assert [[_, :hit, _, _, 10, 0] | _] = status(scene).x.events

    # They fly away from the point (flee), and keep apart (separation).
    closest =
      for _ <- 1..8 do
        Process.sleep(80)
        points = for %{id: other, pos: pos} <- birds(space), other in near, do: pos
        Enum.min(for p <- points, q <- points, p != q, do: :boids_vec.dist(p, q))
      end

    d1 = distance.()
    assert d1 > d0 + 4, "from #{d0} to #{d1}"
    # In the wall the birds are 5.4 to 6.6 apart.
    assert Enum.min(closest) > 3.5, "#{Enum.min(closest)}"
    # The birds far from the point stay in the wall.
    assert Enum.count(birds(space), &(&1.data.mode == :hold)) == 24 - length(near)
  end

  test "alignment and cohesion: the scattered birds fly as a small flock" do
    # A bird of the front line of a ridge and its 5 neighbors, hit from
    # below, in worlds of their own: 3 with all the rules of a scatter,
    # and 3 with no alignment and no cohesion. The measurements are the
    # means of 6 moments in the first 0.6 seconds of the scatter.
    point = {80.0, 53.8}
    start = for x <- [73.4, 80.0, 86.6], y <- [57.3, 62.7], do: {x, y}
    all = Bird.rules(:scatter, point)
    alone = Enum.reject(all, &(elem(&1, 0) in [:alignment, :cohesion]))
    assert Enum.map(all, &elem(&1, 0)) == [:flee, :separation, :alignment, :cohesion, :contain]

    runs =
      for rules <- [all, alone], _run <- 1..3 do
        {:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}}, wrap: false, cell_size: 12)
        on_exit(fn -> :boids.stop_world(world) end)
        birds = %{group: :birds, perception: 9.5, max_speed: 34.0, max_force: 80.0, rules: rules}
        for pos <- start, do: {:ok, _} = :boids.add(world, Map.put(birds, :pos, pos))
        {rules, world}
      end

    moments =
      for _ <- 1..6 do
        Process.sleep(100)

        for {rules, world} <- runs do
          rows = :boids.snapshot(world)
          {rules, order(Enum.map(rows, & &1.vel)), spread(Enum.map(rows, & &1.pos))}
        end
      end

    measure = fn rules, n ->
      moments |> List.flatten() |> Enum.filter(&(elem(&1, 0) == rules)) |> Enum.map(&elem(&1, n)) |> mean()
    end

    {order_with, order_without} = {measure.(all, 1), measure.(alone, 1)}
    {spread_with, spread_without} = {measure.(all, 2), measure.(alone, 2)}
    # The directions are nearer to one direction, and the birds nearer to
    # each other.
    assert order_with > order_without + 0.05, "order #{order_with} with, #{order_without} without"
    assert spread_with < spread_without - 0.4, "spread #{spread_with} with, #{spread_without} without"
  end

  test "the wall closes its gaps: a bird of the back takes the place of a bird that flew away" do
    %{space: space} = scene = scene(%{launch: nil, levels: [level()]})
    assert eventually(fn -> Enum.all?(birds(space), &(&1.data.mode == :hold)) end, 40)
    before = state(scene).birds
    [first | _] = places(scene)
    %{id: id, pos: {x, y}} = Enum.min_by(birds(space), &:boids_vec.dist(&1.pos, first))
    hit(space, id, {x, y - 3.5})
    Process.sleep(100)
    hit(space, id, {x, y - 3.5})

    # The bird flies away: it is no more in the wall, and leaves the box.
    assert eventually(fn -> length(rows(space, :away)) == 1 end, 20)
    assert ["Birds", 23] in status(scene).r
    assert [[_, :away, _, _, 25, 0] | _] = status(scene).x.events
    assert [_] = kind(Scene.frame(scene, 1), 4)

    # After the regroup, each of the first 23 places has a bird, and the
    # last place has none.
    filled = fn ->
      points = places(scene)
      positions = Enum.map(birds(space), & &1.pos)
      far = for p <- Enum.take(points, 23), do: positions |> Enum.map(&:boids_vec.dist(&1, p)) |> Enum.min()
      last = positions |> Enum.map(&:boids_vec.dist(&1, List.last(points))) |> Enum.min()
      Enum.max(far) < 1.5 and last > 3 and Enum.all?(birds(space), &(&1.data.mode == :hold))
    end

    assert eventually(filled, 80)
    assert eventually(fn -> rows(space, :away) == [] end, 100)

    # The scattered birds have new places: the indices changed for some
    # of them, and the indices of the wall are 0 to 22.
    after_ = state(scene).birds
    assert after_ |> Map.values() |> Enum.map(& &1.index) |> Enum.sort() == Enum.to_list(0..22)
    assert Enum.any?(after_, fn {bird, %{index: index}} -> before[bird].index != index end)
  end

  test "a win: the last bird of the last wall flies away" do
    one = level(%{shape: [{0.0, 0.0, 0.0, 0.0}]})
    two = level(%{shape: [{0.0, 0.0, -10.0, 0.0}, {0.0, 0.0, 10.0, 0.0}]})
    %{space: space} = scene = scene(%{launch: nil, levels: [two, one]})
    assert eventually(fn -> length(birds(space)) == 2 end, 20)

    for %{id: id, pos: pos} <- birds(space), _ <- 1..2 do
      hit(space, id, pos)
      Process.sleep(60)
    end

    assert eventually(fn -> status(scene).x.state == :clear end, 40)
    # 10 + 25 points for each bird in level 1.
    assert %{score: 70, level: 1} = status(scene).x
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).x.level == 2 and length(birds(space)) == 1 end, 20)
    [%{id: id, pos: pos}] = birds(space)
    hit(space, id, pos)
    Process.sleep(60)
    hit(space, id, pos)
    # 20 + 50 points in level 2.
    assert eventually(fn -> status(scene).x.state == :won end, 40)
    assert %{score: 140, held: true} = status(scene).x
    # Play again: the first level, with 3 balls and no points.
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> match?(%{state: :play, level: 1, score: 0, balls: 3}, status(scene).x) end, 20)
    assert ["Best", 140] in status(scene).r
  end

  test "a real ball hits a bird on its way, and the bird has one hit" do
    line = for dx <- [-12.0, -6.0, 0.0, 6.0, 12.0], do: {0.0, 0.0, dx, 0.0}
    %{space: space} = scene = scene(%{launch: nil, levels: [level(%{shape: line, y: 40.0})]})
    Process.sleep(200)
    :ok = Scene.input(scene, %{"launch" => true})
    assert eventually(fn -> match?([[_, :hit, _, _, 10, 0] | _], status(scene).x.events) end, 40)
    assert eventually(fn -> Enum.count(birds(space), &(&1.data.hits == 1)) == 1 end, 10)
    # The ball comes back down.
    assert eventually(fn -> match?({:ok, %{vel: {_, vy}}} when vy < 0, ball(space)) end, 60)
  end

  test "a loss: the last ball falls past the paddle, and the game ends" do
    %{space: space} = scene = scene(%{launch: nil, balls: 1, levels: [level(%{shape: [{0.0, 0.0, 70.0, 25.0}]})]})
    Process.sleep(200)
    :ok = Scene.input(scene, %{"launch" => true})
    assert eventually(fn -> match?({:ok, _}, ball(space)) end, 20)
    # The paddle goes to the side away from the way of the ball.
    {:ok, %{vel: {vx, _}}} = ball(space)
    :ok = Scene.input(scene, %{"paddle" => if(vx >= 0, do: 0, else: 160)})
    assert eventually(fn -> status(scene).x.state == :over end, 100)
    assert %{balls: 0} = status(scene).x
    assert [[_, :lost, _, _, 0, 0] | _] = status(scene).x.events
    assert ball(space) == :error
    # A launch does nothing now; play again starts the first level.
    :ok = Scene.input(scene, %{"launch" => true})
    Process.sleep(100)
    assert ball(space) == :error
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> match?(%{state: :play, balls: 1, held: true}, status(scene).x) end, 20)
  end
end
