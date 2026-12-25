defmodule BoidsExamples.Games.ArkArenaTest do
  # Ark Arena: the rover and its two sticks, the waves, a win and a loss,
  # and a measurement of each rule of the library that the game shows.
  # Most tests use the manual mode: the boids move only with
  # Director.advance/2, in steps of 0.1 second.
  use ExUnit.Case, async: false
  alias BoidsExamples.Games.ArkArena
  alias BoidsExamples.Games.ArkArena.{Director, Goat, Horde, Shockwave, Sight, Splitter}
  alias BoidsExamples.Scene

  # Start a scene in a process of its own. The scene stops with that process.
  defp scene(options) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(ArkArena, options)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
  end

  # A scene with no wave (the first wave comes after a long time), and a
  # rover that no horde can hit: for a measurement of the boids of a test.
  defp lab(options \\ %{}),
    do: scene(Map.merge(%{manual: true, first: 1.0e6, safe: 1.0e6, waves: [%{packs: [], herd: 0}]}, options))

  defp advance(%{director: director}, seconds), do: Director.advance(director, seconds)
  defp state(%{director: director}), do: Director.state(director)
  defp input(%{director: director}, message), do: Director.input(director, message)

  defp rows(%{space: space}, group), do: Enum.filter(:boids.snapshot(space), &(&1.group == group))

  defp row(%{space: space}, id) do
    case :boids.lookup(space, id) do
      {:ok, row} -> row
      :error -> nil
    end
  end

  defp rules(%{space: space}, id), do: elem(:boids.which_rules(space, id), 1)

  # The id of the boid of a process: the id of a horde is a reference.
  defp id_of(%{space: space}, pid), do: Enum.find(:boids.snapshot(space), &(&1.pid == pid)).id

  defp grunt(%{space: space, director: director} = scene, pos, speed \\ 9.0) do
    args = %{kind: :grunts, pos: pos, vel: {0.0, 0.0}, speed: speed, director: director}
    {:ok, pid} = :gen_boid.start(space, Horde, args)
    id_of(scene, pid)
  end

  defp runner(%{space: space, director: director} = scene, pos) do
    {:ok, pid} =
      :gen_boid.start(space, Horde, %{kind: :runners, pos: pos, vel: {0.0, 0.0}, speed: 14.0, director: director})

    id_of(scene, pid)
  end

  defp goat(%{space: space, director: director} = scene, pos, vel \\ {0.0, 0.0}) do
    {:ok, pid} = :gen_boid.start(space, Goat, %{pos: pos, vel: vel, director: director})
    id_of(scene, pid)
  end

  # Remove some rules of a boid (by their names), for a measurement with
  # no such rule.
  defp without(%{space: space}, id, names) do
    {:ok, boid} = :boids.boid(space, id)
    rules = Enum.reject(boid.rules, &(elem(&1, 0) in names))
    :ok = :boids.update(space, id, %{rules: rules})
  end

  # The rover stays at a place: a hit takes it nowhere.
  defp hold_rover(%{space: space}, pos) do
    :ok = :boids.update(space, :rover, %{pos: pos, vel: {0.0, 0.0}})
  end

  defp center(points) do
    {sx, sy} = Enum.reduce(points, {0.0, 0.0}, fn {x, y}, {ax, ay} -> {ax + x, ay + y} end)
    {sx / length(points), sy / length(points)}
  end

  defp spread(points) do
    c = center(points)
    Enum.sum(for p <- points, do: :boids_vec.dist(p, c)) / length(points)
  end

  defp nearest_pair(points) do
    Enum.min(for {a, i} <- Enum.with_index(points), {b, j} <- Enum.with_index(points), i < j, do: :boids_vec.dist(a, b))
  end

  # A bot of the tests: it aims at the nearest horde and fires, and drives
  # to the nearest goat.
  defp bot(scene) do
    rover = row(scene, :rover).pos
    near = fn group -> Enum.min_by(rows(scene, group), &:boids_vec.dist(&1.pos, rover), fn -> nil end) end
    hordes = Enum.flat_map(ArkArena.hordes(), &rows(scene, &1))
    target = Enum.min_by(hordes, &:boids_vec.dist(&1.pos, rover), fn -> nil end)
    goat = near.(:goats)
    aim = if target, do: Tuple.to_list(:boids_vec.sub(target.pos, rover)), else: [1, 0]
    move = if goat, do: Tuple.to_list(ArkArena.limit(:boids_vec.sub(goat.pos, rover), 1.0)), else: [0, 0]
    input(scene, %{"move" => move, "aim" => aim, "fire" => target != nil})
  end

  test "the game starts with the rover, its sight, the first herd and a wait; then the first wave comes" do
    scene = scene(%{manual: true})

    assert Enum.map(Scene.header(scene).kinds, & &1.name) ==
             ["rover", "sight", "shots", "grunts", "runners", "splitters", "goats", "shockwaves"]

    assert Scene.header(scene).ground == "sand"
    moment = Scene.frame(scene, 1)
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))

    assert [["Wave", "1 of 6"], ["Score", 0], ["Hull", 3], ["Shockwaves", 3], ["Goats saved", 0]] = moment.r
    assert %{phase: :between, wave: 0, waves: 6, hull: 3, blasts: 3, next: 100} = moment.x
    kinds = moment.b |> Enum.chunk_every(6) |> Enum.map(&Enum.at(&1, 4)) |> Enum.sort()
    assert kinds == [0, 1, 6, 6, 6, 6, 6]

    # The goats graze while the person waits. After 2.5 seconds, the first
    # wave: its packs come from the sides of the arena, and no other herd.
    advance(scene, 1.0)
    assert Enum.any?(rows(scene, :goats), &(:boids_vec.norm(&1.vel) > 0.5))
    assert %{x: %{phase: :play, wave: 1}} = advance(scene, 1.6)
    assert length(rows(scene, :goats)) == 5
    advance(scene, 1.0)
    grunts = rows(scene, :grunts)
    assert length(grunts) == 4
    # The pack comes in from a side: near a side of the arena.
    assert Enum.all?(grunts, fn %{pos: {x, y}} -> x < 15 or x > 145 or y < 15 or y > 75 end)
    # Each moment has the kinds of the boids, and the relations each second.
    moment = Scene.frame(scene, div(1000, Scene.tick()))
    assert 3 in (moment.b |> Enum.chunk_every(6) |> Enum.map(&Enum.at(&1, 4)))
    assert is_list(moment.l)
  end

  test "the left stick moves the rover, the right stick aims its sight and fires, and a shake sends a shockwave" do
    scene = lab()
    hold_rover(scene, {80.0, 45.0})

    # The left stick: the velocity of the rover, 20 units in a second at most.
    input(scene, %{"move" => [1, 0], "aim" => [0, 0], "fire" => false})
    advance(scene, 1.0)
    {x, y} = row(scene, :rover).pos
    assert x > 95 and x < 101 and abs(y - 45) < 0.5, inspect({x, y})

    # The right stick: the sight goes 12 units in front of the rover, in
    # the direction of the stick, and the rover fires while it is held.
    input(scene, %{"move" => [0, 0], "aim" => [0, 1], "fire" => true})
    advance(scene, 0.5)
    rover = row(scene, :rover).pos
    sight = row(scene, :sight).pos
    assert_in_delta :boids_vec.dist(sight, :boids_vec.add(rover, {0.0, Sight.ahead()})), 0, 0.5
    shots = rows(scene, :shots)
    assert length(shots) in 3..5
    assert Enum.all?(shots, fn %{vel: {vx, vy}} -> abs(vx) < 0.1 and vy > 49 end)

    # A stick at rest keeps the aim. The trigger up: no new shot.
    input(scene, %{"move" => [0, 0], "aim" => [0, 0], "fire" => false})
    advance(scene, 1.0)
    assert rows(scene, :shots) == []
    assert row(scene, :rover).data.aim == :math.pi() / 2

    # A shake: a shockwave from the rover. Its radius grows with the
    # strength of the shake, to 12 + 16 * strength units.
    input(scene, %{"wave" => 0.5})
    advance(scene, 0.2)
    assert [%{data: radius}] = rows(scene, :waves)
    assert radius > 0 and radius < Shockwave.radius(0.5)
    advance(scene, 0.4)
    assert [%{data: 20.0}] = rows(scene, :waves)
    assert state(scene).blasts == 2
    advance(scene, 0.5)
    assert rows(scene, :waves) == []

    # Three shockwaves in a game: no more after the third.
    input(scene, %{"wave" => 1})
    input(scene, %{"wave" => 1})
    input(scene, %{"wave" => 1})
    advance(scene, 0.2)
    assert state(scene).blasts == 0
    assert length(rows(scene, :waves)) == 2

    # The rover stops at a side of the arena.
    input(scene, %{"move" => [-1, 0]})
    advance(scene, 6.0)
    assert {1.5, _} = row(scene, :rover).pos

    # Other messages change nothing, and a bad one stops nothing.
    for message <- [%{"move" => "up"}, %{"aim" => [1]}, %{"wave" => "big"}, %{"ping" => 1}, %{"again" => true}, nil] do
      assert Scene.input(scene, message) == :ok
    end

    advance(scene, 0.2)
    assert Process.alive?(scene.director)
    assert %{phase: :between} = state(scene)
  end

  test "a win: the hordes of the last wave are gone; then Play again starts a new game" do
    waves = [%{packs: [grunts: 2], herd: 1}, %{packs: [runners: 2, splitters: 1], herd: 2}]
    scene = scene(%{manual: true, waves: waves, first: 0.5})

    result =
      Enum.reduce_while(1..900, nil, fn _, _ ->
        bot(scene)

        case advance(scene, 0.1) do
          %{x: %{phase: :won}} = status -> {:halt, status}
          _status -> {:cont, nil}
        end
      end)

    assert %{x: %{phase: :won, wave: 2, hull: hull, score: score, saved: saved}} = result
    assert hull > 0 and saved >= 1 and saved + result.x.taken <= 3
    # Two grunts, two runners, and four splitters of the size 1 after
    # three splits: each one is stopped by a shot, or by a crash into the
    # rover.
    assert result.x.kills + state(scene).crashes == 8
    assert score >= result.x.kills * 10 + 100

    # The world stops at the end, and the sticks do nothing.
    before = row(scene, :rover).pos
    input(scene, %{"move" => [1, 1], "fire" => true})
    advance(scene, 1.0)
    assert row(scene, :rover).pos == before

    # Play again: a new game, with the best score of the last one.
    input(scene, %{"again" => true})
    assert %{x: %{phase: :between, wave: 0, score: 0, hull: 3, blasts: 3, best: ^score}} = advance(scene, 0.1)
    assert length(rows(scene, :rover)) == 1 and rows(scene, :grunts) == []
  end

  test "a loss: the third hit of a horde on the rover; the rover is safe for 2 seconds after each hit" do
    scene = scene(%{manual: true, waves: [%{packs: [grunts: 6, runners: 4, grunts: 6], herd: 0}], first: 0.5})
    hold_rover(scene, {80.0, 45.0})

    {result, hits} =
      Enum.reduce_while(1..900, {nil, []}, fn step, {_, hits} ->
        status = advance(scene, 0.1)
        hits = if state(scene).hits > length(hits), do: [step | hits], else: hits
        if status.x.phase == :lost, do: {:halt, {status, hits}}, else: {:cont, {nil, hits}}
      end)

    assert %{x: %{phase: :lost, hull: 0}} = result
    assert state(scene).hits == 3
    # Each hit comes 2 seconds or more after the hit before it: 20 steps.
    [third, second, first] = hits
    assert second - first >= 20 and third - second >= 20

    # The world stops, a shake does nothing, and Play again starts again.
    input(scene, %{"wave" => 1})
    advance(scene, 0.3)
    assert rows(scene, :waves) == [] and state(scene).blasts == 3
    input(scene, %{"again" => true})
    assert %{x: %{phase: :between, hull: 3}} = advance(scene, 0.1)
  end

  test "pursue: a pack of grunts closes on the rover, and takes the goats on its way" do
    scene = lab()
    hold_rover(scene, {140.0, 45.0})
    ids = for k <- 0..5, do: grunt(scene, {20.0 + rem(k, 2) * 3, 38.0 + k * 3})
    distance = fn -> Enum.sum(for id <- ids, do: :boids_vec.dist(row(scene, id).pos, {140.0, 45.0})) / 6 end
    before = distance.()
    advance(scene, 5.0)
    closed = before - distance.()
    # About 6 units in a second: the pursue toward the rover, against the
    # separation and the cohesion of the pack.
    assert closed > 25 and closed < 50, "#{closed}"

    # A goat in the way of the pack (with no flee, so it does not run): a
    # grunt that reaches it takes it.
    goat = goat(scene, :boids_vec.add(center(for id <- ids, do: row(scene, id).pos), {12.0, 0.0}))
    without(scene, goat, [{:flee, :grunts}])
    advance(scene, 4.0)
    assert state(scene).taken == 1
  end

  # The packs of the measurements: 6 grunts that hunt the rover. The
  # result: the spread of the pack (the mean distance to its center) and
  # the nearest two grunts, after 3 seconds.
  defp pack(names, places) do
    scene = lab()
    hold_rover(scene, {150.0, 45.0})
    ids = for place <- places, do: grunt(scene, place)
    for id <- ids, do: without(scene, id, names)
    advance(scene, 3.0)
    points = for id <- ids, do: row(scene, id).pos
    {spread(points), nearest_pair(points)}
  end

  test "separation and cohesion: a pack of grunts gathers, and its grunts keep apart" do
    # A line across the way to the rover, 30 units long.
    line = for k <- 0..5, do: {20.0, 30.0 + k * 6}
    {spread, _} = pack([], line)
    {loose, _} = pack([:cohesion], line)
    # A tight group: the grunts 0.8 units apart.
    tight = for k <- 0..5, do: {20.0 + rem(k, 2) * 0.8, 42.0 + div(k, 2) * 0.8}
    {_, apart} = pack([], tight)
    {_, packed} = pack([:separation], tight)

    # Cohesion: the pack gathers. With no cohesion, the grunts come nearer
    # only as they come to the rover.
    assert spread < 0.75 * loose, "#{spread} with cohesion, #{loose} with no cohesion"
    # Separation: no two grunts on one place. With no separation, the
    # pursue and the cohesion keep them together.
    assert apart > 1.8 and packed < 0.6 * apart, "#{apart} with separation, #{packed} with no separation"
  end

  # A runner in front of the rover, on the line of the aim. The result:
  # the angle between the aim and the runner, seen from the rover, when
  # the runner is 6 units from the rover; the nearest that the runner
  # comes to the sight; and the steps until it is 6 units from the rover.
  defp flank(names) do
    scene = lab()
    hold_rover(scene, {60.0, 45.0})
    input(scene, %{"aim" => [1, 0]})
    id = runner(scene, {120.0, 45.5})
    without(scene, id, names)

    result =
      Enum.reduce_while(1..150, {nil, 1.0e9, nil}, fn step, {_, sight, _} ->
        advance(scene, 0.1)
        %{pos: pos} = row(scene, id)
        sight = min(sight, :boids_vec.dist(pos, row(scene, :sight).pos))
        {dx, dy} = :boids_vec.sub(pos, {60.0, 45.0})

        if :math.sqrt(dx * dx + dy * dy) < 6,
          do: {:halt, {abs(:math.atan2(dy, dx)), sight, step}},
          else: {:cont, {nil, sight, nil}}
      end)

    # The site has a limit of the scenes at one time.
    :ok = Scene.stop(scene)
    result
  end

  test "evade: a runner keeps out of the aim of the rover, and comes from a flank" do
    {angle, sight, late} = flank([])
    # With no evade, the wander of a runner changes its way a little: 1
    # runner of 4 passes the sight at 4.5 units or more. So 8 runs.
    controls = for _ <- 1..8, do: flank([:evade])
    soon = Enum.sum(for {_angle, _near, steps} <- controls, do: steps) / 8
    through = Enum.min(for {_angle, near, _steps} <- controls, do: near)
    degrees = fn angle -> if angle, do: angle * 180 / :math.pi() end

    # With evade, the runner comes to the rover from a side or from
    # behind, at 60 degrees or more from the aim (73 to 110 in 800 runs),
    # or not in 15 seconds. With no evade, it comes at once: 60 units at
    # 14 units in a second, in 5 seconds or less.
    assert angle == nil or degrees.(angle) > 60, "#{degrees.(angle)} degrees with evade"
    assert soon <= 50 and (late == nil or late > soon + 5), "#{late} steps with evade, #{soon} with no evade"
    # With evade, the runner keeps out of the radius of the rule (12 units)
    # around the sight, but for a step. With no evade, it goes through it.
    assert sight > 9 and through < 4.5, "#{sight} from the sight with evade, #{through} with no evade"
  end

  test "flee: a goat runs from a grunt that comes" do
    distance = fn names ->
      scene = lab()
      hold_rover(scene, {150.0, 80.0})
      goat = goat(scene, {80.0, 45.0})
      without(scene, goat, names)
      grunt = grunt(scene, {70.0, 45.0}, 6.0)
      # The grunt does not see the rover: it comes to the goat.
      without(scene, grunt, [:pursue])
      advance(scene, 2.0)
      if row(scene, goat), do: :boids_vec.dist(row(scene, goat).pos, row(scene, grunt).pos), else: 0.0
    end

    away = distance.([])
    caught = distance.([{:flee, :grunts}])
    # The goat starts 10 units from the grunt.
    assert away > 11 and caught < 7, "#{away} with flee, #{caught} with no flee"
  end

  # A herd of 6 goats, each in a direction of its own. The result after 4
  # seconds: the order of the herd (the length of the mean of the
  # directions: 1 when all go one way) and its spread.
  defp herd(names) do
    scene = lab()
    hold_rover(scene, {150.0, 80.0})

    ids =
      for k <- 0..5 do
        angle = k * :math.pi() / 3

        goat(
          scene,
          {80.0 + 4 * :math.cos(angle), 45.0 + 4 * :math.sin(angle)},
          ArkArena.limit(ArkArena.direction(angle), 4.0)
        )
      end

    for id <- ids, do: without(scene, id, names)
    advance(scene, 4.0)
    rows = for id <- ids, do: row(scene, id)
    :ok = Scene.stop(scene)
    {mx, my} = center(for %{vel: vel} <- rows, do: :boids_vec.scale(vel, 1 / max(:boids_vec.norm(vel), 1.0e-6)))
    {:math.sqrt(mx * mx + my * my), spread(for %{pos: pos} <- rows, do: pos)}
  end

  test "cohesion and alignment: the goats of a herd keep together and go one way" do
    # The means of three herds: in 1 herd of 800, a goat still turned after
    # 4 seconds, and the order was 0.73.
    means = fn names ->
      {orders, spreads} = Enum.unzip(for _ <- 1..3, do: herd(names))
      {Enum.sum(orders) / 3, Enum.sum(spreads) / 3}
    end

    {order, spread} = means.([])
    {free, scattered} = means.([:alignment, :cohesion])
    assert order > 0.8 and free < order - 0.2, "order #{order} with alignment, #{free} with none"
    assert spread < 6 and scattered > 1.5 * spread, "spread #{spread} with cohesion, #{scattered} with none"
  end

  test "a hit on a splitter makes two smaller ones: the new one makes a relation to its maker, and follows it" do
    scene = lab()
    hold_rover(scene, {150.0, 80.0})

    args = %{
      id: :big,
      pos: {40.0, 45.0},
      vel: {0.0, 0.0},
      size: 3,
      speed: 5.5,
      director: scene.director,
      space: scene.space
    }

    {:ok, big} = :gen_boid.start(scene.space, Splitter, args)

    :gen_boid.cast(big, :hit)
    advance(scene, 0.2)
    family = rows(scene, :splitters)
    assert Enum.sort(for %{data: size} <- family, do: size) == [2, 2]
    [child] = for %{id: id} <- family, id != :big, do: id
    # A boid that starts a boid, and a relation to the boid that made it.
    assert :boids.related(scene.space, child, :made_by) == [:big]
    assert :leader in rules(scene, child)

    # The new one follows its maker (the rule leader): it stays near it,
    # while the maker hunts the rover.
    far =
      for _ <- 1..30 do
        advance(scene, 0.1)
        :boids_vec.dist(row(scene, child).pos, row(scene, :big).pos)
      end

    # The rule leader keeps it 3.5 units behind its maker: about 6 units
    # from the middle of the maker, which moves.
    assert Enum.max(Enum.drop(far, 10)) < 7, inspect(far)
    assert :boids_vec.dist(row(scene, :big).pos, {40.0, 45.0}) > 5

    # A hit on the child: a splitter of the size 1 that follows the child.
    # The family is a tree of relations.
    :gen_boid.cast(row(scene, child).pid, :hit)
    advance(scene, 0.2)
    [grandchild] = for %{id: id, data: 1} <- rows(scene, :splitters), id not in [:big, child], do: id
    assert :boids.related(scene.space, grandchild, :made_by) == [child]
    assert length(:graph.edges(:boids.relations(scene.space))) == 2

    # The maker goes: its relations go, and the child hunts alone.
    :gen_boid.cast(big, :hit)
    advance(scene, 0.1)
    :gen_boid.cast(big, :hit)
    advance(scene, 0.3)
    assert row(scene, :big) == nil
    assert :boids.related(scene.space, child, :made_by) == []
    assert :pursue in rules(scene, child)
    assert :leader in rules(scene, grandchild)
    assert state(scene).kills == 1 and state(scene).score == 3 * 10 + 20
  end

  test "the points of the goats grow in a wave, and the next wave counts from 100 again" do
    scene = scene(%{manual: true, waves: [%{packs: [grunts: 1], herd: 0}, %{packs: [grunts: 1], herd: 0}], first: 0.3})
    advance(scene, 0.4)
    rover = row(scene, :rover).pos
    for k <- 1..3, do: goat(scene, :boids_vec.add(rover, {0.0, 0.8 * k}))
    advance(scene, 0.3)
    assert for([_n, "saved", _x, _y, points] <- Enum.reverse(state(scene).events), do: points) == [100, 200, 300]
    assert %{saved: 3, score: 600} = state(scene)

    # The next wave: the first goat gives 100 points again.
    advance(scene, 1.0)
    for %{pid: pid} <- rows(scene, :grunts), do: :gen_boid.cast(pid, :hit)

    next =
      Enum.find_value(1..60, fn _ ->
        x = advance(scene, 0.1).x
        if x.wave == 2, do: x
      end)

    assert %{wave: 2, phase: :play, next: 100} = next
    goat(scene, :boids_vec.add(row(scene, :rover).pos, {1.0, 0.0}))
    advance(scene, 0.3)
    assert [[_n, "saved", _x, _y, 100] | _] = state(scene).events
  end

  test "a shockwave stops each horde that its ring reaches, one time" do
    scene = lab()
    hold_rover(scene, {80.0, 45.0})
    near = for k <- 0..3, do: grunt(scene, {80.0 + 10 * :math.cos(k * 1.6), 45.0 + 10 * :math.sin(k * 1.6)}, 0.0)
    far = grunt(scene, {80.0 + 30, 45.0}, 0.0)

    {:ok, big} =
      :gen_boid.start(scene.space, Splitter, %{
        id: :big,
        pos: {80.0, 30.0},
        vel: {0.0, 0.0},
        size: 3,
        speed: 0.0,
        director: scene.director,
        space: scene.space
      })

    input(scene, %{"wave" => 0.5})
    advance(scene, 1.0)
    assert Enum.all?(near, &(row(scene, &1) == nil))
    assert row(scene, far) != nil
    # The splitter is in the ring: the wave hits it and the new splitter.
    assert Process.alive?(big) and length(rows(scene, :splitters)) in 2..4
    assert state(scene).kills >= 4
  end

  test "the last wave has 70 boids or fewer at one time, with the shots" do
    # The rover fires all the time in a direction that turns, and stops
    # few hordes: the arena fills up.
    scene = scene(%{manual: true, wave: 6, first: 0.1, hull: 1000})

    for step <- 1..400 do
      input(scene, %{"aim" => [:math.cos(step / 5), :math.sin(step / 5)], "fire" => true})
      advance(scene, 0.1)
    end

    %{most: most} = state(scene)
    assert most > 20 and most <= 70, "#{most} boids"
  end
end
