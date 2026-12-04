defmodule BoidsExamples.Games.BloomGuardTest do
  # Bloom Guard: the cloud and its trackball, the showers, a win of a wave
  # and of the game, a loss, and the rules of the locusts: arrive at a
  # bed, cohesion and separation in a swarm, wander, flee from a shower,
  # and a swarm that gathers again and comes back.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene
  alias BoidsExamples.Games.BloomGuard
  alias BoidsExamples.Games.BloomGuard.{Cloud, Director, Locust}

  # Start a scene in a process of its own. The scene stops with that process.
  defp scene(definition) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(BloomGuard, definition)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
  end

  # A wave for a test: one swarm of `size` locusts.
  defp wave(size, changes \\ %{}), do: Map.merge(%{swarms: 1, size: size, every: 60_000, speed: 9.0}, changes)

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

  defp locusts(space), do: for(%{group: {:swarm, _}} = row <- :boids.snapshot(space), do: row)
  defp rows(space, group), do: for(%{group: ^group} = row <- :boids.snapshot(space), do: row)
  defp cloud(space), do: elem(:boids.lookup(space, :cloud), 1)
  defp status(scene), do: Director.status(scene.director)
  defp mean(values), do: Enum.sum(values) / length(values)

  defp center(points) do
    n = length(points)
    Enum.reduce(points, {0.0, 0.0}, fn {x, y}, {a, b} -> {a + x / n, b + y / n} end)
  end

  # The mean distance from each point to the middle of the points.
  defp spread(points), do: mean(for p <- points, do: :boids_vec.dist(p, center(points)))

  # The smallest distance between two points.
  defp closest(points), do: Enum.min(for p <- points, q <- points, p != q, do: :boids_vec.dist(p, q))

  # The boids of a kind in a moment: lists of [number, x, y, angle, kind, size].
  defp kind(moment, kind), do: moment.b |> Enum.chunk_every(6) |> Enum.filter(&(Enum.at(&1, 4) == kind))

  # Put the cloud at a point at once (for a test): the mouse, then a
  # wait until it stays there.
  defp place(scene, point) do
    :ok = Scene.input(scene, %{"to" => Tuple.to_list(point)})

    assert eventually(
             fn ->
               :boids_vec.dist(cloud(scene.space).pos, point) < 0.3 and :boids_vec.norm(cloud(scene.space).vel) < 0.5
             end,
             80
           )
  end

  # Locusts of the module of the game in a world of their own, with the
  # test process as their director, in a tight group around a point.
  defp swarm(world, n, from, bed, args \\ %{}) do
    for k <- 1..n do
      angle = k * 2.4
      pos = :boids_vec.add(from, {1.5 * :math.cos(angle), 1.5 * :math.sin(angle)})
      base = %{id: {:locust, k}, pos: pos, swarm: 1, bed: {0, bed}, speed: 9.0, director: self()}
      {:ok, _} = :gen_boid.start(world, Locust, Map.merge(base, args))
    end
  end

  defp world do
    {:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}}, wrap: false, cell_size: 12)
    on_exit(fn -> :boids.stop_world(world) end)
    world
  end

  test "the game starts with the cloud over the pond, six beds in bloom, and the first swarm" do
    %{space: space} = scene = scene(%{})
    header = Scene.header(scene)
    assert Enum.map(header.kinds, & &1.name) == ["cloud", "shower", "downpour", "locust", "eating", "scared", "fed"]
    assert length(header.beds) == 6 and header.flowers == 12 and header.sizes == [5.0, 14.0, 20.0]
    assert is_binary(IO.iodata_to_binary(:json.encode(header)))

    moment = Scene.frame(scene, 1)
    assert [["Score", 0], ["Wave", "1 of 6"], ["Beds", "6 of 6"], ["Rain", "100%"], ["Large", 3]] = moment.r
    assert %{state: :play, wave: 1, waves: 6, flowers: [12, 12, 12, 12, 12, 12], storms: 3, coming: 2} = moment.x
    assert [[_, 80.0, 45.0, _, 0, 0]] = kind(moment, 0)
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))

    # The first swarm comes over the hedge after 1 second, to a bed.
    assert eventually(fn -> length(locusts(space)) == 7 end, 40)
    assert %{coming: 1, locusts: 7} = status(scene).x
    assert [[_, :swarm, _, _, 0, bed] | _] = status(scene).x.events
    assert bed in 0..5
    assert Enum.all?(locusts(space), &BloomGuard.out?(&1.pos, -3.0))
    assert length(kind(Scene.frame(scene, 2), 3)) == 7
  end

  test "the trackball: a flick spins the ball, and the cloud glides on and slows down" do
    # The rule of the cloud: the velocity that it wants, in one step.
    assert Cloud.steer(%{vel: {10.0, 0.0}, state: %{want: {20.0, 0.0}}}, [], %{dt: 0.1}) == {100.0, 0.0}
    # With no input, the ball keeps its spin, and the friction slows it:
    # 1/e of the speed in 1 / 1.1 seconds.
    {vx, vy} = Cloud.want({50.0, 45.0}, {60.0, 0.0}, %{grip: nil, place: nil, push: {0.0, 0.0}}, 0.1)
    assert_in_delta vx, 60.0 * :math.exp(-0.11), 1.0e-9
    assert vy == 0

    %{space: space} = scene = scene(%{first: nil, pos: {20.0, 45.0}})
    Process.sleep(200)
    # A fast flick to +x: 200 units in a second, times the gain 0.35.
    :ok = Scene.input(scene, %{"fling" => [200, 0]})
    assert eventually(fn -> elem(cloud(space).vel, 0) > 60 end, 10)
    Process.sleep(1000)
    {x1, _} = cloud(space).pos
    {v1, _} = cloud(space).vel
    Process.sleep(3000)
    {x2, y2} = cloud(space).pos
    {v2, _} = cloud(space).vel
    # In the first second it went about 70 * (1 - 1/e^1.1) = 47 units, and
    # its speed is about 23; then it glides 20 more units, and stops.
    assert x1 > 55 and x1 < 75, "#{x1}"
    assert v1 > 15 and v1 < 32, "#{v1}"
    assert x2 > x1 + 12 and x2 < 100, "#{x2}"
    assert v2 < 2.5 and abs(y2 - 45) < 0.5, "#{v2}"

    # A flick to a side: the cloud bounces on the hedge.
    :ok = Scene.input(scene, %{"fling" => [0, 2000]})
    assert eventually(fn -> elem(cloud(space).vel, 1) < 0 end, 40)
    assert elem(cloud(space).pos, 1) <= 87.0
  end

  test "the trackball: a drag rolls the ball, the mouse pulls the cloud, and the keys push it" do
    %{space: space} = scene = scene(%{first: nil})
    Process.sleep(200)
    # A drag of 10 units to +x and 4 to -y rolls the cloud 1.5 times as far,
    # from where it was at the start of the drag; a finger that stops holds it.
    :ok = Scene.input(scene, %{"roll" => [4, -2, 1]})
    :ok = Scene.input(scene, %{"roll" => [10, -4, 1]})
    assert eventually(fn -> :boids_vec.dist(cloud(space).pos, {95.0, 39.0}) < 0.2 end, 20)
    Process.sleep(300)
    assert :boids_vec.dist(cloud(space).pos, {95.0, 39.0}) < 0.2
    # A new drag starts from the new place.
    :ok = Scene.input(scene, %{"roll" => [-10, 0, 2]})
    assert eventually(fn -> :boids_vec.dist(cloud(space).pos, {80.0, 39.0}) < 0.2 end, 20)

    # The mouse: a mass on a spring. The cloud comes in about a second,
    # and goes past the point a little.
    :ok = Scene.input(scene, %{"to" => [40, 39]})

    xs =
      for _ <- 1..40 do
        Process.sleep(50)
        elem(cloud(space).pos, 0)
      end

    assert Enum.min(xs) < 40 and Enum.min(xs) > 37, "#{Enum.min(xs)}"
    assert abs(List.last(xs) - 40) < 1.0

    # The keys or a stick push the cloud, and it glides on when they go up.
    :ok = Scene.input(scene, %{"push" => [0, 1]})
    Process.sleep(500)
    :ok = Scene.input(scene, %{"push" => [0, 0]})
    {_, y1} = cloud(space).pos
    {_, vy} = cloud(space).vel
    assert y1 > 45 and vy > 20, "#{y1} #{vy}"
    Process.sleep(300)
    assert elem(cloud(space).pos, 1) > y1 + 3

    # Messages that are not controls change nothing.
    for message <- [
          %{"to" => "x"},
          %{"push" => [1]},
          %{"roll" => [1, 2, "a"]},
          %{"fling" => nil},
          %{"size" => "big"},
          %{"rain" => "now"},
          %{"storm" => 1},
          %{"go" => true},
          %{"x" => 1}
        ] do
      assert Scene.input(scene, message) == :ok
    end

    assert %{state: :play, water: 100, storms: 3} = status(scene).x
    assert rows(space, :rain) == []
  end

  test "a tap makes a shower under the cloud, with the size of the pinch and the water of the cloud" do
    %{space: space} = scene = scene(%{first: nil, pos: {50.0, 50.0}})
    Process.sleep(200)
    # The size of a pinch has limits.
    :ok = Scene.input(scene, %{"size" => 30})
    assert eventually(fn -> status(scene).x.size == 14.0 end, 10)
    :ok = Scene.input(scene, %{"size" => 6, "rain" => true})
    assert eventually(fn -> match?([_], rows(space, :rain)) end, 10)
    [%{pos: pos}] = rows(space, :rain)
    assert :boids_vec.dist(pos, {50.0, 50.0}) < 0.5
    # A shower takes water about its area; a larger one grows slower.
    assert %{water: water, size: 6.0} = status(scene).x
    assert_in_delta water, 100 - BloomGuard.cost(6), 1.5
    assert BloomGuard.grow(5) < BloomGuard.grow(8) and BloomGuard.grow(8) < BloomGuard.grow(14)
    assert [[_, :rain, 50.0, 50.0, 0, 6.0] | _] = status(scene).x.events
    # It grows, is full, and stops after 1.4 seconds more.
    assert eventually(fn -> match?([%{data: %{full: true, r: 6.0}}], rows(space, :rain)) end, 20)
    assert [[_, _, _, _, 2, 6.0]] = kind(Scene.frame(scene, 1), 2)
    assert eventually(fn -> rows(space, :rain) == [] end, 40)

    # A tap with two fingers: a large shower, 3 in a game.
    for _ <- 1..4, do: Scene.input(scene, %{"storm" => true})
    assert eventually(fn -> length(rows(space, :rain)) == 3 end, 10)
    assert [%{data: %{storm: true}} | _] = rows(space, :rain)
    assert %{storms: 0} = status(scene).x
    assert [[_, :dry, _, _, 0, 1] | _] = status(scene).x.events

    # With too little water, a tap makes no shower.
    scene = scene(%{first: nil, water: 5.0})
    :ok = Scene.input(scene, %{"rain" => 8})
    assert eventually(fn -> match?([[_, :dry, _, _, 0, 0] | _], status(scene).x.events) end, 10)
    assert rows(scene.space, :rain) == []
    # The water comes back with the time: 9 in a second.
    Process.sleep(1000)
    assert_in_delta status(scene).x.water, 14, 2
  end

  test "arrive: a swarm drifts to its bed, eats its flowers there, and leaves the garden" do
    bed = Enum.at(BloomGuard.beds(), 0)
    entry = {-3.0, 45.0}
    %{space: space} = scene = scene(%{entry: entry, bed: 0, first: 0, waves: [wave(7)]})
    assert eventually(fn -> length(locusts(space)) == 7 end, 20)
    d0 = :boids_vec.dist(center(Enum.map(locusts(space), & &1.pos)), bed)
    t0 = System.monotonic_time(:millisecond)
    # The swarm comes to its bed: 42 units in less than 9 seconds.
    assert eventually(fn -> :boids_vec.dist(center(Enum.map(locusts(space), & &1.pos)), bed) < 4 end, 180)
    took = System.monotonic_time(:millisecond) - t0
    assert d0 > 40 and took < 9000, "#{d0} units in #{took} ms"
    # On the bed, each locust eats one flower in 2 seconds, then flies away.
    assert eventually(fn -> Enum.any?(locusts(space), &(&1.data.mode == :eat)) end, 20)
    assert eventually(fn -> hd(status(scene).x.flowers) <= 9 end, 80)
    assert [[_, :bite, 36.0, 25.0, 0, _] | _] = status(scene).x.events
    assert eventually(fn -> locusts(space) == [] and hd(status(scene).x.flowers) == 5 end, 100)
    # The fed locusts leave the garden, and the wave ends.
    assert eventually(fn -> rows(space, :fed) == [] end, 300)
    assert eventually(fn -> status(scene).x.state == :won end, 20)
  end

  # Swarms of 9 locusts that start 6 units apart, each in its own
  # direction, and drift to a far bed, in worlds of their own: with all
  # the rules of a drift, and with one rule less. The measurement is the
  # mean of 10 moments after 1.5 seconds, for 3 worlds of each kind.
  defp drift(name, rules, measure) do
    worlds =
      for _ <- 1..3 do
        world = world()

        for k <- 0..8 do
          pos = {10.0 + 6.0 * rem(k, 3) + :rand.uniform(), 35.0 + 6.0 * div(k, 3) + :rand.uniform()}
          vel = {6 * :math.cos(k * 2.1), 6 * :math.sin(k * 2.1)}
          locust = %{id: k, pos: pos, vel: vel, group: {:swarm, 1}, perception: 10.0, max_speed: 9.0, max_force: 40.0}
          {:ok, _} = :boids.add(world, Map.put(locust, :rules, rules))
        end

        world
      end

    Process.sleep(1500)

    values =
      for _ <- 1..10, world <- worlds do
        before = Map.new(:boids.snapshot(world), &{&1.id, &1.vel})
        Process.sleep(30)
        measure.(:boids.snapshot(world), before)
      end

    {name, mean(values)}
  end

  defp heading({x, y}), do: :math.atan2(y, x)

  # The mean turn of a locust in 30 ms, in radians.
  defp turn(rows, before) do
    mean(
      for %{id: id, vel: vel} <- rows do
        d = heading(vel) - heading(before[id])
        abs(:math.atan2(:math.sin(d), :math.cos(d)))
      end
    )
  end

  test "cohesion and separation keep a swarm together, and its locusts apart" do
    all = Locust.rules(:drift, {150.0, 45.0})
    assert Enum.map(all, &elem(&1, 0)) == [:arrive, :cohesion, :separation, :wander]
    less = fn name -> Enum.reject(all, &(elem(&1, 0) == name)) end
    positions = fn rows -> Enum.map(rows, & &1.pos) end
    {_, with} = drift(:all, all, fn rows, _ -> spread(positions.(rows)) end)
    {_, without} = drift(:loose, less.(:cohesion), fn rows, _ -> spread(positions.(rows)) end)
    # About 3.2 with cohesion, and 5.5 to 6 without.
    assert with < without - 1.5, "spread #{with} with cohesion, #{without} without"
    {_, apart} = drift(:all, all, fn rows, _ -> closest(positions.(rows)) end)
    {_, touch} = drift(:touch, less.(:separation), fn rows, _ -> closest(positions.(rows)) end)
    assert apart > touch + 0.6 and apart > 1.2, "the nearest two at #{apart} with separation, #{touch} without"
  end

  test "wander: the locusts of a swarm turn a little all the time" do
    all = Locust.rules(:drift, {150.0, 45.0})
    {_, with} = drift(:all, all, &turn/2)
    {_, without} = drift(:still, Enum.reject(all, &(elem(&1, 0) == :wander)), &turn/2)
    # About 0.04 radians in 30 ms with wander, 0.02 without.
    assert with > without * 1.3, "#{with} radians with wander, #{without} without"
  end

  test "flee: a shower scares the swarm near it, and the swarm gathers again and comes back to its bed" do
    world = world()
    bed = {40.0, 45.0}
    # Hungry locusts: they do not leave after a flower.
    swarm(world, 7, {44.0, 45.0}, bed, %{hunger: 100})
    Process.sleep(1500)
    rows = fn -> for %{group: {:swarm, _}} = row <- :boids.snapshot(world), do: row end
    near = center(Enum.map(rows.(), & &1.pos))
    assert :boids_vec.dist(near, bed) < 4

    # A shower 3 units from the swarm: each locust flies away from its middle.
    point = :boids_vec.add(near, {3.0, 0.0})
    for %{pid: pid} <- rows.(), do: :gen_boid.cast(pid, {:scare, point, 8.0, :one})
    d0 = mean(for %{pos: p} <- rows.(), do: :boids_vec.dist(p, point))
    Process.sleep(1000)
    assert Enum.all?(rows.(), &(&1.data.mode == :flee))
    d1 = mean(for %{pos: p} <- rows.(), do: :boids_vec.dist(p, point))
    # From about 3 to about 12 units in one second.
    assert d1 > d0 + 6, "from #{d0} to #{d1}"

    # Then they gather (cohesion), and come back to the bed (arrive).
    assert eventually(fn -> Enum.all?(rows.(), &(&1.data.mode == :gather)) end, 20)
    s1 = spread(Enum.map(rows.(), & &1.pos))
    assert eventually(fn -> Enum.all?(rows.(), &(&1.data.mode in [:drift, :eat])) end, 50)
    s2 = spread(Enum.map(rows.(), & &1.pos))
    assert s2 < s1, "the spread from #{s1} to #{s2}"
    assert eventually(fn -> :boids_vec.dist(center(Enum.map(rows.(), & &1.pos)), bed) < 4 end, 120)

    # A shower far from the swarm scares nothing (the scene sends a scare
    # only to the locusts in its radius and 6 more).
    %{space: space} = scene = scene(%{entry: {-3.0, 45.0}, bed: 0, first: 0, waves: [wave(5)]})
    assert eventually(fn -> length(locusts(space)) == 5 end, 20)
    place(scene, {140.0, 70.0})
    :ok = Scene.input(scene, %{"rain" => 8})
    Process.sleep(400)
    assert Enum.all?(locusts(space), &(&1.data.mode == :drift))
  end

  test "a shower washes the locusts that it covers fully at its full size, and a chain gives more points" do
    %{space: space} = scene = scene(%{entry: {-3.0, 25.0}, bed: 0, first: 0, waves: [wave(9)]})
    bed = Enum.at(BloomGuard.beds(), 0)
    place(scene, bed)
    assert eventually(fn -> Enum.count(locusts(space), &(&1.data.mode == :eat)) >= 5 end, 200)
    # A large shower on the bed washes the swarm: 10 points for each locust.
    :ok = Scene.input(scene, %{"storm" => true})
    assert eventually(fn -> locusts(space) == [] end, 60)
    assert eventually(fn -> status(scene).x.state == :won end, 20)
    assert %{washed: 9, score: score} = status(scene).x
    assert score == 9 * 10 + 6 * 100
    assert Enum.count(status(scene).x.events, &match?([_, :washed, _, _, 10, 0], &1)) == 9

    # A chain: a locust that a shower scared, and that another shower
    # washes, tells it to the director.
    world = world()
    swarm(world, 2, {80.0, 45.0}, {40.0, 45.0})
    Process.sleep(200)
    [one, two] = :boids.snapshot(world)
    :gen_boid.cast(one.pid, {:scare, {82.0, 45.0}, 8.0, :first})
    :gen_boid.cast(one.pid, {:wash, :second})
    :gen_boid.cast(two.pid, {:scare, {82.0, 45.0}, 8.0, :first})
    :gen_boid.cast(two.pid, {:wash, :first})
    assert_receive {:"$gen_cast", {:washed, _, _, true}}, 1000
    assert_receive {:"$gen_cast", {:washed, _, _, false}}, 1000
    assert BloomGuard.points(:chain) == 2 * BloomGuard.points(:washed)
  end

  test "a bed that loses its last flower is lost, and its swarm goes to the nearest bed in bloom" do
    flowers = [1, 12, 12, 12, 12, 12]
    %{space: space} = scene = scene(%{entry: {-3.0, 25.0}, bed: 0, first: 0, flowers: flowers, waves: [wave(4)]})
    assert eventually(fn -> hd(status(scene).x.flowers) == 0 end, 240)
    assert %{blooming: 5} = status(scene).x
    assert Enum.any?(status(scene).x.events, &match?([_, :bare, 36.0, 25.0, 0, 0], &1))
    # The nearest bed in bloom to the first bed is the fourth bed.
    assert [%{bed: 3}] = Map.values(:sys.get_state(scene.director).swarms)
    assert locusts(space) != []
    assert eventually(fn -> Enum.at(status(scene).x.flowers, 3) < 12 end, 300)
  end

  test "a win: a wave ends when its swarms left the garden, the beds in bloom give points, and the last wave wins" do
    flowers = [12, 12, 12, 0, 12, 6]

    %{space: space} =
      scene = scene(%{first: 0, entry: {80.0, 93.0}, bed: 1, flowers: flowers, waves: [wave(2), wave(1)]})

    wash = fn n ->
      assert eventually(fn -> length(locusts(space)) == n end, 20)
      for %{pid: pid} <- locusts(space), do: :gen_boid.cast(pid, {:wash, :test})
    end

    wash.(2)
    assert eventually(fn -> status(scene).x.state == :clear end, 20)
    # 2 locusts and 5 beds in bloom, and each bed grows 3 flowers again.
    assert %{score: 520, wave: 1, blooming: 5, flowers: [12, 12, 12, 0, 12, 9]} = status(scene).x
    assert [[_, :bloom, 80.0, 45.0, 500, 5] | _] = status(scene).x.events
    :ok = Scene.input(scene, %{"rain" => 8})
    Process.sleep(100)
    assert rows(space, :rain) == []

    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).x.state == :play and status(scene).x.wave == 2 end, 20)
    wash.(1)
    assert eventually(fn -> status(scene).x.state == :won end, 20)
    assert %{score: 1030, best: 1030, wave: 2} = status(scene).x

    # Play again: the first wave, with all the beds in bloom and no points.
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> match?(%{state: :play, wave: 1, score: 0, best: 1030, storms: 3}, status(scene).x) end, 20)
    assert %{flowers: [12, 12, 12, 0, 12, 6]} = status(scene).x
  end

  test "a loss: the locusts eat the last flower of the last bed, and leave" do
    flowers = [1, 0, 0, 0, 0, 0]
    %{space: space} = scene = scene(%{entry: {-3.0, 25.0}, bed: 0, first: 0, flowers: flowers, waves: [wave(3)]})
    assert eventually(fn -> status(scene).x.state == :over end, 300)
    assert %{blooming: 0, flowers: [0, 0, 0, 0, 0, 0]} = status(scene).x
    # All the locusts are fed, and leave the garden.
    assert eventually(fn -> locusts(space) == [] end, 20)
    :ok = Scene.input(scene, %{"rain" => 8})
    Process.sleep(100)
    assert rows(space, :rain) == []
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> match?(%{state: :play, wave: 1}, status(scene).x) end, 20)
  end

  test "a swarm comes only when the garden has room for it: 50 locusts at most" do
    %{space: space} = scene = scene(%{first: 0, waves: [%{swarms: 3, size: 20, every: 100, speed: 9.0}]})
    assert eventually(fn -> length(locusts(space)) == 40 end, 20)
    Process.sleep(500)
    assert length(locusts(space)) == 40 and status(scene).x.coming == 1
    assert BloomGuard.most() == 50
  end
end
