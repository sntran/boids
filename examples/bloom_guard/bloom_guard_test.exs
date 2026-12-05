defmodule BoidsExamples.Games.BloomGuardTest do
  # Bloom Guard: the cloud and its trackball, the showers, the beds and
  # the barrels, a win of a wave and of the game, a loss, and the rules of
  # the locusts: seek a bed in a dive, cohesion and separation in a swarm,
  # flee from a shower, and a swarm that forms again and dives again.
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

  # A wave for a test: one swarm of `size` locusts, as fast as the first
  # wave of the game.
  defp wave(size, changes \\ %{}), do: Map.merge(%{swarms: 1, size: size, every: 60_000, speed: 17.0}, changes)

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
  # test process as their director, in a tight group around a point. Their
  # target is a bed.
  defp swarm(world, n, from, bed, args \\ %{}) do
    target = {:bed, bed}

    for k <- 1..n do
      angle = k * 2.4
      pos = :boids_vec.add(from, {1.5 * :math.cos(angle), 1.5 * :math.sin(angle)})

      base = %{
        id: {:locust, k},
        pos: pos,
        swarm: 1,
        target: {target, BloomGuard.point(target)},
        speed: 17.0,
        director: self()
      }

      {:ok, _} = :gen_boid.start(world, Locust, Map.merge(base, args))
    end
  end

  defp world do
    {:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}}, wrap: false, cell_size: 12)
    on_exit(fn -> :boids.stop_world(world) end)
    world
  end

  test "the game starts with the cloud in the sky, five beds and two barrels on the ground, and the first swarm" do
    %{space: space} = scene = scene(%{})
    header = Scene.header(scene)
    assert Enum.map(header.kinds, & &1.name) == ["cloud", "shower", "downpour", "locust", "scared", "leaving"]
    assert [[12.0, 8.0, 6.0] | _] = header.beds
    assert length(header.beds) == 5 and header.barrels == [[57.0, 4.0, 8.0], [103.0, 4.0, 8.0]]
    assert header.flowers == 7 and header.sizes == [5.0, 14.0, 20.0]
    assert is_binary(IO.iodata_to_binary(:json.encode(header)))
    # One row on the ground, with the barrels between the beds.
    assert BloomGuard.targets() == [{:bed, 0}, {:bed, 1}, {:barrel, 0}, {:bed, 2}, {:barrel, 1}, {:bed, 3}, {:bed, 4}]
    assert BloomGuard.reach?({85.0, 6.0}, {:bed, 2}) and not BloomGuard.reach?({85.0, 9.0}, {:bed, 2})
    assert BloomGuard.reach?({60.0, 8.0}, {:barrel, 0}) and not BloomGuard.reach?({63.0, 2.0}, {:barrel, 0})

    moment = Scene.frame(scene, 1)

    assert [["Score", 0], ["Wave", "1 of 6"], ["Beds", "5 of 5"], ["Barrels", "2 of 2"], ["Rain", "100%"], ["Large", 3]] =
             moment.r

    assert %{state: :play, wave: 1, waves: 6, storms: 3, coming: 4, refill: 12.0} = moment.x
    assert %{beds: [true, true, true, true, true], barrels: [true, true]} = moment.x
    assert [[_, 80.0, 45.0, _, 0, 0]] = kind(moment, 0)
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))

    # The first swarm comes from over the top of the field after 1 second.
    assert eventually(fn -> length(locusts(space)) == 6 end, 40)
    assert %{coming: 3, locusts: 6} = status(scene).x
    assert [[_, :swarm, _, 88.0, 0, 0] | _] = status(scene).x.events
    assert Enum.all?(locusts(space), fn %{pos: {_, y}} -> y > 88 end)
    assert [%{target: target}] = Map.values(:sys.get_state(scene.director).swarms)
    assert target in BloomGuard.targets()
    assert length(kind(Scene.frame(scene, 2), 3)) == 6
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

    # A flick to the top: the cloud bounces on the side of the field.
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

    # The mouse: a mass on a spring. The cloud comes 40 units in less than
    # a second, and does not go far past the point.
    :ok = Scene.input(scene, %{"to" => [40, 39]})

    xs =
      for _ <- 1..40 do
        Process.sleep(50)
        elem(cloud(space).pos, 0)
      end

    assert Enum.min(xs) > 38.5, "#{inspect(xs)}"
    assert abs(Enum.at(xs, 17) - 40) < 1.5, "#{inspect(xs)}"
    assert abs(List.last(xs) - 40) < 0.5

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
    # The water comes back with the time, from the barrels: 12 in a second
    # from 2 barrels, 6 from 1 barrel, and none from no barrel.
    Process.sleep(1000)
    assert_in_delta status(scene).x.water, 17, 2
    one = scene(%{first: nil, water: 5.0, barrels: [false, true]})
    none = scene(%{first: nil, water: 5.0, barrels: [false, false]})
    Process.sleep(1000)
    assert %{refill: 6.0, water: water} = status(one).x
    assert_in_delta water, 11, 2
    assert %{refill: nothing, water: 5} = status(none).x
    assert nothing == 0
  end

  # The milliseconds from a swarm over the top of the field to the end of
  # the middle bed, and the scene.
  defp dive(speed) do
    options = %{entry: {80.0, 93.0}, target: {:bed, 2}, first: 0, waves: [wave(7, %{speed: speed})]}
    %{space: space} = scene = scene(options)
    assert eventually(fn -> length(locusts(space)) == 7 end, 20)
    t0 = System.monotonic_time(:millisecond)
    assert eventually(fn -> Enum.at(status(scene).x.beds, 2) == false end, 300)
    {System.monotonic_time(:millisecond) - t0, scene}
  end

  test "seek: a swarm dives at its bed, the bed is lost at once, and the swarm flies away" do
    # The first wave: from the top of the field to the ground in about 7
    # seconds, and the last wave in about 3 seconds.
    {first, %{space: space} = scene} = dive(17.0)
    assert first > 5000 and first < 9500, "#{first} ms"
    assert %{beds: [true, true, false, true, true], blooming: 4} = status(scene).x
    assert [[_, :bare, 80.0, 6.0, 0, 2] | _] = status(scene).x.events
    # All the locusts of the swarm ate: they fly away, out of the garden.
    assert eventually(fn -> locusts(space) == [] end, 20)
    assert eventually(fn -> rows(space, :away) == [] end, 300)
    # The wave ends: 4 beds in bloom.
    assert eventually(fn -> status(scene).x.state == :won end, 20)
    assert %{score: 400} = status(scene).x
    {last, _scene} = dive(43.0)
    assert last > 2000 and last < 4500, "#{last} ms"
  end

  # Swarms of 9 locusts that start 6 units apart, each in its own
  # direction, and dive at a far point, in worlds of their own: with all
  # the rules of a dive, and with one rule less. The measurement is the
  # mean of 10 moments after 1.5 seconds, for 3 worlds of each kind.
  defp drift(name, rules, measure) do
    worlds =
      for _ <- 1..3 do
        world = world()

        for k <- 0..8 do
          pos = {10.0 + 6.0 * rem(k, 3) + :rand.uniform(), 35.0 + 6.0 * div(k, 3) + :rand.uniform()}
          vel = {10 * :math.cos(k * 2.1), 10 * :math.sin(k * 2.1)}
          locust = %{id: k, pos: pos, vel: vel, group: {:swarm, 1}, perception: 10.0, max_speed: 17.0, max_force: 68.0}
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

  test "cohesion and separation keep a swarm together, and its locusts apart" do
    all = Locust.rules(:dive, {200.0, 45.0})
    assert Enum.map(all, &elem(&1, 0)) == [:seek, :cohesion, :separation]
    less = fn name -> Enum.reject(all, &(elem(&1, 0) == name)) end
    positions = fn rows -> Enum.map(rows, & &1.pos) end
    {_, with} = drift(:all, all, fn rows, _ -> spread(positions.(rows)) end)
    {_, without} = drift(:loose, less.(:cohesion), fn rows, _ -> spread(positions.(rows)) end)
    # About 2.8 with cohesion, and 5.4 without.
    assert with < without - 1.5, "spread #{with} with cohesion, #{without} without"
    {_, apart} = drift(:all, all, fn rows, _ -> closest(positions.(rows)) end)
    {_, touch} = drift(:touch, less.(:separation), fn rows, _ -> closest(positions.(rows)) end)
    assert apart > touch + 0.6 and apart > 1.2, "the nearest two at #{apart} with separation, #{touch} without"
  end

  test "flee: a shower scatters the swarm near it, and the swarm forms again and dives again" do
    world = world()
    swarm(world, 7, {34.0, 72.0}, 1)
    Process.sleep(500)
    rows = fn -> for %{group: {:swarm, _}} = row <- :boids.snapshot(world), do: row end
    near = center(Enum.map(rows.(), & &1.pos))
    assert Enum.all?(rows.(), &(&1.data.mode == :dive))

    # A shower 3 units to a side of the swarm: each locust flies away from
    # its middle. The swarm dives down, so the measurement is the mean
    # distance to the side of the shower.
    point = :boids_vec.add(near, {3.0, 0.0})
    side = fn -> mean(for %{pos: {x, _}} <- rows.(), do: elem(point, 0) - x) end
    for %{pid: pid} <- rows.(), do: :gen_boid.cast(pid, {:scare, point, 8.0, :one})
    d0 = side.()
    Process.sleep(900)
    assert Enum.all?(rows.(), &(&1.data.mode == :flee))
    d1 = side.()
    # From 3 to about 9 units in 0.9 second; with no scare, the swarm dives
    # straight down, and stays 3 units to the side.
    assert d1 > d0 + 4, "from #{d0} to #{d1}"

    # Then the swarm forms again (cohesion), and dives again at its bed.
    assert eventually(fn -> Enum.all?(rows.(), &(&1.data.mode == :gather)) end, 20)
    s1 = spread(Enum.map(rows.(), & &1.pos))
    assert eventually(fn -> Enum.all?(rows.(), &(&1.data.mode == :dive)) end, 50)
    s2 = spread(Enum.map(rows.(), & &1.pos))
    assert s2 < s1, "the spread from #{s1} to #{s2}"
    assert_receive {:"$gen_cast", {:reach, _, {:bed, 1}}}, 10_000

    # A shower far from the swarm scares nothing (the scene sends a scare
    # only to the locusts in its radius and 6 more).
    %{space: space} = scene = scene(%{entry: {20.0, 93.0}, target: {:bed, 0}, first: 0, waves: [wave(5)]})
    assert eventually(fn -> length(locusts(space)) == 5 end, 20)
    place(scene, {140.0, 70.0})
    :ok = Scene.input(scene, %{"rain" => 8})
    Process.sleep(400)
    assert Enum.all?(locusts(space), &(&1.data.mode == :dive))
  end

  test "a shower washes the locusts that it covers fully at its full size, and a chain gives more points" do
    options = %{entry: {80.0, 93.0}, target: {:bed, 2}, first: 0, pos: {80.0, 40.0}, waves: [wave(8)]}
    %{space: space} = scene = scene(options)
    place(scene, {80.0, 40.0})
    # A large shower in the way of the swarm: the swarm flies into it, and
    # each locust gives 10 points.
    middle = fn -> center(Enum.map(locusts(space), & &1.pos)) end
    assert eventually(fn -> length(locusts(space)) == 8 and elem(middle.(), 1) < 48 end, 200)
    :ok = Scene.input(scene, %{"storm" => true})
    assert eventually(fn -> locusts(space) == [] end, 60)
    assert eventually(fn -> status(scene).x.state == :won end, 20)
    assert %{washed: 8, score: score, blooming: 5} = status(scene).x
    assert score == 8 * 10 + 5 * 100
    assert Enum.count(status(scene).x.events, &match?([_, :washed, _, _, 10, 0], &1)) == 8

    # A chain: a locust that a shower scared, and that another shower
    # washes, tells it to the director.
    world = world()
    swarm(world, 2, {80.0, 45.0}, 0)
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

  test "a lost bed sends its swarms to the nearest bed or barrel, a lost barrel gives less rain, and the barrels are full at the next wave" do
    # Two swarms to the middle bed, one second apart.
    wave = wave(5, %{swarms: 2, every: 1000, speed: 30.0})
    options = %{entry: {80.0, 93.0}, target: {:bed, 2}, first: 0, waves: [wave, wave(1)]}
    %{space: space} = scene = scene(options)
    assert eventually(fn -> Enum.at(status(scene).x.beds, 2) == false end, 200)
    # The first swarm ate the bed. The second swarm goes to the nearest
    # bed or barrel that stands: the first barrel, 23 units to the left.
    assert [%{target: nil}, %{target: {:barrel, 0}}] = Map.values(:sys.get_state(scene.director).swarms)
    assert eventually(fn -> status(scene).x.barrels == [false, true] end, 200)
    assert [[_, :spill, 57.0, 8.0, 0, 0] | _] = status(scene).x.events
    assert %{refill: 6.0, blooming: 4} = status(scene).x
    # The wave ends when the locusts that ate left: the lost bed does not grow
    # again, and the barrels are full at the next wave.
    assert eventually(fn -> status(scene).x.state == :clear end, 300)
    assert locusts(space) == [] and rows(space, :away) == []
    assert %{score: 400, beds: [true, true, false, true, true]} = status(scene).x
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).x.state == :play end, 20)
    assert %{wave: 2, barrels: [true, true], refill: 12.0, beds: [true, true, false, true, true]} = status(scene).x
  end

  test "a win: a wave ends when its swarms left the garden, the beds in bloom give points, and the last wave wins" do
    beds = [true, true, true, false, true]

    %{space: space} =
      scene = scene(%{first: 0, entry: {80.0, 93.0}, target: {:bed, 2}, beds: beds, waves: [wave(2), wave(1)]})

    wash = fn n ->
      assert eventually(fn -> length(locusts(space)) == n end, 20)
      for %{pid: pid} <- locusts(space), do: :gen_boid.cast(pid, {:wash, :test})
    end

    wash.(2)
    assert eventually(fn -> status(scene).x.state == :clear end, 20)
    # 2 locusts and 4 beds in bloom.
    assert %{score: 420, wave: 1, blooming: 4, beds: ^beds} = status(scene).x
    assert [[_, :bloom, 80.0, 45.0, 400, 4] | _] = status(scene).x.events
    :ok = Scene.input(scene, %{"rain" => 8})
    Process.sleep(100)
    assert rows(space, :rain) == []

    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> status(scene).x.state == :play and status(scene).x.wave == 2 end, 20)
    wash.(1)
    assert eventually(fn -> status(scene).x.state == :won end, 20)
    assert %{score: 830, best: 830, wave: 2} = status(scene).x

    # Play again: the first wave, with the beds of the start and no points.
    :ok = Scene.input(scene, %{"go" => true})
    assert eventually(fn -> match?(%{state: :play, wave: 1, score: 0, best: 830, storms: 3}, status(scene).x) end, 20)
    assert %{beds: ^beds} = status(scene).x
  end

  test "a loss: a swarm reaches the last bed in bloom, and all the locusts leave" do
    beds = [false, false, true, false, false]
    options = %{entry: {80.0, 93.0}, target: {:bed, 2}, first: 0, beds: beds, waves: [wave(3, %{speed: 30.0})]}
    %{space: space} = scene = scene(options)
    assert eventually(fn -> status(scene).x.state == :over end, 200)
    assert %{blooming: 0, beds: [false, false, false, false, false]} = status(scene).x
    # All the locusts leave the garden.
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
