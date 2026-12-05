defmodule BoidsStreamsTest do
  # Two streams of boids that go in opposite directions: the option
  # oncoming of separation, with the rule dodge for the boids of the other
  # stream.
  #
  # Each run has steps of 0.1 second with tick => manual, and a seed for
  # each boid: its result is always the same, and it does not change with
  # the load of the computer. Each limit has a margin: the comments give
  # the range of each value for 12 sets of seeds (8 for the box of two
  # dimensions, and 6 for the box of three dimensions).
  #
  # A run of a corridor takes about 0.9 second, a run of a box 0.5 second
  # (two dimensions) or 1.3 second (three dimensions), and a run of the
  # bridge 1.7 second (30 boids) or 2.5 seconds (150 boids). The runs of a
  # test are done at the same time: the file takes about 12 seconds on a
  # computer with 4 processors.
  #
  # The runs use all the processors. The module is not async, so that
  # they do not slow the tests of the other modules that have a time
  # limit.
  use ExUnit.Case, async: false

  defmodule Goer do
    # A boid that goes from one end of a corridor to the other end, and
    # back. Its group is its direction, its data is the number of its
    # crossings, and its state has its rules for each direction.
    @behaviour :gen_boid

    @impl true
    def init(options), do: {:ok, options}

    @impl true
    def handle_act(%{pos: {x, _}, group: way, data: crossings, state: rules} = boid) do
      cond do
        way == :east and x >= 39.0 -> turn(boid, :west, crossings, rules)
        way == :west and x <= 1.0 -> turn(boid, :east, crossings, rules)
        true -> {:ok, boid}
      end
    end

    defp turn(boid, way, crossings, rules) do
      {:ok, %{:boids_boid.update(boid, %{group: way, rules: rules[way]}) | data: crossings + 1}}
    end
  end

  defmodule Carrier do
    # A boid that goes from the nest to the food, and back: that is one
    # trip. Its group is its goal, its data is the number of its trips,
    # and its state has the two ends and its rules for each goal.
    @behaviour :gen_boid

    @impl true
    def init(options), do: {:ok, options}

    @impl true
    def handle_act(%{pos: pos, group: goal, data: trips, state: %{ends: ends, rules: rules}} = boid) do
      if :boids_vec.dist(pos, ends[goal]) < 1.0 do
        next = if goal == :food, do: :nest, else: :food
        trips = if goal == :nest, do: trips + 1, else: trips
        {:ok, %{:boids_boid.update(boid, %{group: next, rules: rules[next]}) | data: trips}}
      else
        {:ok, boid}
      end
    end
  end

  defmodule Walker do
    # A boid of a stream in open land: at the far side, it starts again at
    # its own side. Its data is the number of its crossings, and its state
    # the angle of the two streams.
    @behaviour :gen_boid

    @impl true
    def init(options), do: {:ok, options}

    @impl true
    def handle_act(%{group: stream, pos: {x, y}, data: n, state: angle} = boid) do
      again =
        case {stream, angle} do
          {:a, _} when x > 38.0 -> {2.0, y}
          {:b, :head} when x < 2.0 -> {38.0, y}
          {:b, :cross} when y > 38.0 -> {x, 2.0}
          _ -> nil
        end

      if again, do: {:ok, %{boid | pos: again, data: n + 1}}, else: {:ok, boid}
    end
  end

  @separation {:separation, 1.5, %{radius: 0.7}}
  @alone {:separation, 1.5, %{radius: 0.7, oncoming: false}}
  @body %{tick: :manual, max_speed: 4.0, max_force: 24.0, perception: 2.0}

  # The two rules for two streams in a narrow way. The group of a boid is
  # its stream, and dodge sees only the boids of the other stream, with no
  # brake.
  defp pair(group), do: [@alone, {:dodge, 4.0, %{groups: [other(group)], brake: false}}]

  defp other(:east), do: :west
  defp other(:west), do: :east
  defp other(:food), do: :nest
  defp other(:nest), do: :food

  # The rules of a run for a group: a list for all the groups, or a
  # function of the group.
  defp rules_for(rules, group) when is_function(rules, 1), do: rules.(group)
  defp rules_for(rules, _group), do: rules

  # A corridor 40 long and `width` cells wide, with a hard limit at its
  # walls, for 120 seconds. 15 boids go to each end, and back. Each boid
  # has the rule flow for its direction, and the rules `rules` (see
  # rules_for/2).
  #
  # The result: the crossings (the arrivals at an end), the seconds that
  # boids stood (a speed less than 0.4 for 3 seconds or more), the near
  # pairs (the pairs of boids and steps with a distance less than 0.35)
  # of boids that go the same way and opposite ways, and the lane: the
  # mean side of the boids that go west minus that of the boids that go
  # east, divided by the width. A lane of 0.5 is two streams that each
  # have one half of the way, on the right of their direction.
  defp corridor(width, rules) do
    {:ok, world} = :boids.start_world(%{bounds: {{0.0, 0.0}, {40.0, width * 1.0}}, cell_size: 2.0})
    :ok = :boids.set_grid(world, :way, :boids_grid.new(size: {40, width}))
    :rand.seed(:exsss, {1, 2, 3})

    ways = %{
      east: [{:flow, 1.0, %{field: {1.0, 0.0}}} | rules_for(rules, :east)],
      west: [{:flow, 1.0, %{field: {-1.0, 0.0}}} | rules_for(rules, :west)]
    }

    for n <- 1..30 do
      way = if rem(n, 2) == 0, do: :east, else: :west

      goer = %{
        pos: {1.5 + :rand.uniform() * 37, 0.1 + :rand.uniform() * (width - 0.2)},
        seed: 1000 + n,
        walkable: {:named, :way},
        group: way,
        rules: ways[way],
        data: 0,
        state: ways
      }

      {:ok, _} = :gen_boid.start(world, Goer, Map.merge(@body, goer))
    end

    # A boid that goes east has its right at -y.
    lane = fn rows ->
      mean = fn way ->
        sides = for %{pos: {_, y}, group: ^way} <- rows, do: y
        Enum.sum(sides) / length(sides)
      end

      (mean.(:west) - mean.(:east)) / width
    end

    result = run(world, 120, lane, :cells)
    crossings = Enum.sum(for %{data: crossings} <- :boids.snapshot(world), do: crossings)
    :ok = :boids.stop_world(world)
    result |> Map.put(:crossings, crossings) |> Map.put(:lane, result.value)
  end

  # A box 40 long with sides of 4, where each side continues at the
  # opposite side: two streams with no walls and no ends, for 60
  # seconds. Half of the boids go to +x, and half to -x. The result has
  # the speed: the mean speed of the boids in their direction, as a part
  # of the maximum speed.
  defp box(dim, count, rules) do
    {min, max, east} =
      case dim do
        2 -> {{0.0, 0.0}, {40.0, 4.0}, {1.0, 0.0}}
        3 -> {{0.0, 0.0, 0.0}, {40.0, 4.0, 4.0}, {1.0, 0.0, 0.0}}
      end

    fields = %{east: east, west: :boids_vec.neg(east)}
    {:ok, world} = :boids.start_world(%{bounds: {min, max}, wrap: true, cell_size: 2.0})
    :rand.seed(:exsss, {1, 2, 3})

    for n <- 1..count do
      way = if rem(n, 2) == 0, do: :east, else: :west
      rules = [{:flow, 1.0, %{field: fields[way]}} | rules_for(rules, way)]
      goer = %{pos: :boids_vec.random_in(min, max), seed: 1000 + n, group: way, rules: rules}
      {:ok, _} = :boids.add(world, Map.merge(@body, goer))
    end

    speed = fn rows ->
      Enum.sum(for %{vel: vel, group: way} <- rows, do: :boids_vec.dot(vel, fields[way])) / (count * 4.0)
    end

    # The distance across a side of the box too.
    dist = fn a, b -> :boids_vec.norm(:boids_vec.shortest(:boids_vec.sub(b, a), min, max)) end
    result = run(world, 60, speed, dist)
    :ok = :boids.stop_world(world)
    Map.put(result, :speed, result.value)
  end

  # The scene of examples/bridge.exs with a bridge of 1 cell: a land of
  # 40 x 36 cells with a river (the rows 14 to 20) and a bridge (the
  # column 19). `count` boids go from the nest to the food, and back, for
  # `seconds`. A field of the world for each end leads them, with a margin
  # for the water. `walkable` is the option of the boids, and `seed` gives
  # their start: with 1, the start of the example.
  #
  # The result: the trips, the boids in the water (the mean of the
  # steps), the seconds that boids stood, and the near pairs.
  defp bridge(walkable, rules, seed, count \\ 30, seconds \\ 120) do
    water? = fn {x, y} -> floor(y) in 14..20 and floor(x) != 19 end
    land = :boids_grid.new(size: {40, 36}, terrains: [{%{blocked: true, opacity: 0.0}, water?}])
    {:ok, world} = :boids.start_world(%{bounds: {{0.0, 0.0}, {40.0, 36.0}}, cell_size: 2.0})
    :ok = :boids.set_grid(world, :land, land)
    :ok = :boids.set_field(world, :food, :boids_field.new(land, [{12, 29}], margin: [3, 2]))
    :ok = :boids.set_field(world, :nest, :boids_field.new(land, [{20, 4}], margin: [3, 2]))
    :rand.seed(:exsss, {seed, 2, 3})

    state = %{
      ends: %{food: {12.5, 29.5}, nest: {20.5, 4.5}},
      rules:
        Map.new([:food, :nest], fn goal ->
          {goal, [{:flow, 1.0, %{field: {:named, goal}}} | rules_for(rules, goal)]}
        end)
    }

    for n <- 1..count do
      carrier = %{
        pos: {16 + :rand.uniform() * 8, 2 + :rand.uniform() * 5},
        seed: (seed - 1) * 1000 + n,
        walkable: walkable,
        group: :food,
        rules: state.rules.food,
        data: 0,
        state: state
      }

      {:ok, _} = :gen_boid.start(world, Carrier, Map.merge(@body, carrier))
    end

    wet = fn rows -> Enum.count(rows, fn %{pos: pos} -> water?.(pos) end) end
    result = run(world, seconds, wet, :cells)
    trips = Enum.sum(for %{data: trips} <- :boids.snapshot(world), do: trips)
    :ok = :boids.stop_world(world)
    result |> Map.put(:trips, trips) |> Map.put(:wet, result.value)
  end

  # The scene of examples/crossing.exs: two streams of 80 boids in open
  # land of 40 x 40, head-on (:head) or at a right angle (:cross), for 40
  # seconds. The rules: flow, separation with oncoming => false, and dodge
  # for all the neighbors, with the brake or not. The result has the
  # crossings and the contacts: the near pairs of boids of the two streams.
  defp open_land(angle, brake, seed) do
    {:ok, world} = :boids.start_world(%{bounds: {{0.0, 0.0}, {40.0, 40.0}}, cell_size: 2.0})
    :rand.seed(:exsss, {seed, seed, seed})
    band = fn -> 14.0 + :rand.uniform() * 12.0 end
    along = fn -> 2.0 + :rand.uniform() * 14.0 end
    dir = %{a: {1.0, 0.0}, b: if(angle == :head, do: {-1.0, 0.0}, else: {0.0, 1.0})}

    start = fn stream, pos, seed ->
      walker = %{
        pos: pos,
        vel: :boids_vec.scale(dir[stream], 2.0),
        tick: :manual,
        seed: seed,
        max_speed: 3.0,
        max_force: 24.0,
        perception: 2.0,
        group: stream,
        data: 0,
        state: angle,
        rules: [{:flow, 1.0, %{field: dir[stream]}}, @alone, {:dodge, 4.0, %{brake: brake}}]
      }

      {:ok, _} = :gen_boid.start(world, Walker, walker)
    end

    for k <- 1..80 do
      start.(:a, {along.(), band.()}, seed * 1000 + k)

      start.(
        :b,
        if(angle == :head, do: {40.0 - along.(), band.()}, else: {band.(), along.()}),
        seed * 1000 + 500 + k
      )
    end

    result = run(world, 40, fn _ -> 0.0 end, :cells)
    crossings = Enum.sum(for %{data: n} <- :boids.snapshot(world), do: n)
    :ok = :boids.stop_world(world)
    %{crossings: crossings, contacts: result.opposite}
  end

  # The box with separation as now, with the option alone, and with the
  # two rules.
  defp boxes(dim, count) do
    together(
      default: fn -> box(dim, count, [@separation]) end,
      alone: fn -> box(dim, count, [@alone]) end,
      pair: fn -> box(dim, count, &pair/1) end
    )
  end

  # Steps of 0.1 second. After each step: the boids that stood for 3
  # seconds or more, the near pairs, and a value of the scene. `dist` is
  # the distance between two boids, or :cells for the distance in a scene
  # with no wrap (a faster count of the same pairs).
  defp run(world, seconds, value, dist) do
    steps = seconds * 10
    zero = %{stood: 0, same: 0, opposite: 0, value: 0.0, slow: %{}}

    sums =
      Enum.reduce(1..steps, zero, fn _, sums ->
        :ok = :boids.step(world, 0.1)
        rows = :boids.snapshot(world)

        slow =
          Map.new(rows, fn %{id: id, vel: vel} ->
            {id, if(:boids_vec.norm2(vel) < 0.16, do: Map.get(sums.slow, id, 0) + 1, else: 0)}
          end)

        boids = for %{pos: pos, group: way} <- rows, do: {pos, way}
        {same, opposite} = if dist == :cells, do: near_cells(boids), else: near(boids, dist, 0, 0)

        %{
          stood: sums.stood + Enum.count(slow, fn {_, count} -> count >= 30 end),
          same: sums.same + same,
          opposite: sums.opposite + opposite,
          value: sums.value + value.(rows),
          slow: slow
        }
      end)

    %{stood: sums.stood / 10, same: sums.same, opposite: sums.opposite, value: sums.value / steps}
  end

  # Does the runs at the same time, each in its process. A run does not
  # read a clock, so its result is the same.
  defp together(runs) do
    runs
    |> Task.async_stream(fn {name, run} -> {name, run.()} end, timeout: :infinity)
    |> Map.new(fn {:ok, result} -> result end)
  end

  defp near([], _dist, same, opposite), do: {same, opposite}

  defp near([{pos, way} | rest], dist, same, opposite) do
    {same, opposite} =
      Enum.reduce(rest, {same, opposite}, fn {other, other_way}, {same, opposite} ->
        cond do
          dist.(pos, other) >= 0.35 -> {same, opposite}
          other_way == way -> {same + 1, opposite}
          true -> {same, opposite + 1}
        end
      end)

    near(rest, dist, same, opposite)
  end

  # The pairs of near/4 for a scene with no wrap: a boid that is near
  # another boid is in a square of 0.35 beside the square of the other.
  defp near_cells(boids) do
    boids = Enum.with_index(boids)
    square = fn {x, y} -> {floor(x / 0.35), floor(y / 0.35)} end
    squares = Enum.group_by(boids, fn {{pos, _way}, _n} -> square.(pos) end)

    for {{pos, way}, n} <- boids,
        {i, j} = square.(pos),
        di <- -1..1,
        dj <- -1..1,
        {{other, other_way}, m} <- Map.get(squares, {i + di, j + dj}, []),
        m > n,
        :boids_vec.dist(pos, other) < 0.35,
        reduce: {0, 0} do
      {same, opposite} -> if other_way == way, do: {same + 1, opposite}, else: {same, opposite + 1}
    end
  end

  # The runs of the corridors, one time for all the tests.
  setup_all do
    together(
      # The corridor of 1 cell: with flow only (the boids go through each
      # other), with separation as now, with the option alone, and with
      # the two rules.
      flow: fn -> corridor(1, []) end,
      default: fn -> corridor(1, [@separation]) end,
      alone: fn -> corridor(1, [@alone]) end,
      pair: fn -> corridor(1, &pair/1) end,
      # The corridor of 2 cells.
      flow2: fn -> corridor(2, []) end,
      pair2: fn -> corridor(2, &pair/1) end
    )
  end

  describe "two streams in a corridor with walls" do
    test "with separation as now, the two streams stop each other", %{flow: flow, default: default} do
      # For 12 sets of seeds: 320 to 330 crossings with flow only, and
      # 19 to 131 with separation.
      assert flow.crossings >= 320
      assert default.crossings < 0.5 * flow.crossings
      # The boids of the two streams are then in each other more than
      # with no separation: 2,460 to 5,154 near pairs, against 1,609 to
      # 2,476.
      assert default.opposite > flow.opposite
    end

    test "with oncoming => false and dodge, in a way of 1 cell: the flow, no boid that stands, and two lanes",
         %{
           flow: flow,
           pair: pair
         } do
      # 313 to 320 crossings: 96 % of flow only, or more.
      assert pair.crossings >= 0.93 * flow.crossings
      assert pair.stood == 0
      # 15 to 42 near pairs of opposite boids, and 41 to 86 of boids that
      # go the same way. dodge does not see the boids of the same stream,
      # so they are nearer than when it saw them (9 to 28), but separation
      # keeps them apart: 236 to 370 with no dodge, and 841 to 5,985 with
      # flow only.
      assert pair.opposite <= 75
      assert pair.same <= 100
      # 0.77 to 0.81: each stream is at its right wall.
      assert pair.lane >= 0.7
    end

    test "the same in a way of 2 cells", %{flow2: flow, pair2: pair} do
      # 313 to 323 crossings of 320 to 330 (96 % or more), 19 to 37 near
      # pairs of opposite boids, 35 to 64 of boids that go the same way,
      # and a lane of 0.60 to 0.64.
      assert pair.crossings >= 0.93 * flow.crossings
      assert pair.stood == 0
      assert pair.opposite <= 75
      assert pair.same <= 100
      assert pair.lane >= 0.55
    end

    test "with oncoming => false and no dodge, the two streams go through each other", %{
      flow: flow,
      alone: alone,
      pair: pair
    } do
      # The flow is that of flow only: 320 to 328 crossings.
      assert alone.crossings >= 0.95 * flow.crossings
      assert alone.stood == 0
      # But the boids of the two streams are as near as with no
      # separation: 1,356 to 1,631 near pairs, against 1,609 to 2,476
      # with flow only, and 15 to 42 with dodge. There are no lanes.
      assert alone.opposite > 0.5 * flow.opposite
      assert alone.opposite > 10 * pair.opposite
      assert abs(alone.lane) < 0.1
      # The boids that go the same way keep their space: 236 to 370
      # near pairs, against 841 to 5,985 with flow only.
      assert alone.same < flow.same
    end
  end

  describe "two streams on a bridge of 1 cell" do
    # The scene is chaotic: a very small change of the start gives other
    # trips, and so can another computer or a later change of the
    # library. So the test has 3 sets of seeds, it compares the means of
    # the trips, and its limits have a margin for each result that was
    # measured.
    test "with oncoming => false and dodge: more trips than with separation as now, and no boid stands" do
      limit = {:named, :land}

      runs =
        together(
          [{:flow, fn -> bridge(:all, [], 1) end}] ++
            for seed <- 1..3, {name, rules} <- [default: [@separation], pair: &pair/1] do
              {{name, seed}, fn -> bridge(limit, rules, seed) end}
            end
        )

      defaults = for seed <- 1..3, do: runs[{:default, seed}]
      pairs = for seed <- 1..3, do: runs[{:pair, seed}]
      # With flow only, the boids go through each other: 210 trips, for
      # each set of seeds.
      assert runs.flow.trips >= 200

      for pair <- pairs do
        # For 10 sets of seeds: 151 to 159 trips, which is 72 to 76 % of
        # flow only.
        assert pair.trips >= 0.65 * runs.flow.trips
        assert pair.stood == 0
        assert pair.wet == 0
        # 7 to 25 near pairs of opposite boids.
        assert pair.opposite <= 50
      end

      # With separation as now: 443 to 877 near pairs of opposite boids,
      # and 87 to 115 trips. The mean of 10 sets is 103.0 trips, and
      # 154.2 with the two rules: 1.50 times. For the means of each 3 of
      # the 10 sets, it is 1.36 times or more.
      for default <- defaults, do: assert(default.opposite >= 300)
      trips = fn results -> Enum.sum(for %{trips: trips} <- results, do: trips) end
      assert trips.(pairs) >= 1.25 * trips.(defaults)
    end
  end

  describe "two streams in a crowd on a bridge of 1 cell" do
    # 150 boids for 60 seconds. With dodge for all the neighbors, the boids
    # of the same stream are 75 % of its threats: the two rules make 78 %
    # of the trips of oncoming => false alone (10 sets), and 52 % with the
    # dodge that braked. The test has 3 sets of seeds, and it compares the
    # means.
    test "with 150 boids, the two rules make most of the trips of oncoming => false alone, with few near pairs" do
      runs =
        together(
          for seed <- 1..3, {name, rules} <- [alone: [@alone], pair: &pair/1] do
            {{name, seed}, fn -> bridge({:named, :land}, rules, seed, 150, 60) end}
          end
        )

      sum = fn name, key -> Enum.sum(for seed <- 1..3, do: Map.fetch!(runs[{name, seed}], key)) end
      # For 20 sets of seeds: 170 to 187 trips with the option alone, and
      # 161 to 174 with the two rules. For the means of each 3 of the 20
      # sets, that is 89 to 97 % (70 to 85 % with the dodge that braked).
      assert sum.(:pair, :trips) >= 0.85 * sum.(:alone, :trips)
      # 13,566 to 15,215 near pairs of opposite boids with the option
      # alone, and 1,015 to 1,373 with the two rules: 7.1 to 9.3 % for the
      # means of each 3 sets (with a dodge that braked: 5.3 to 7.6 %).
      assert sum.(:pair, :opposite) <= 0.1 * sum.(:alone, :opposite)

      for seed <- 1..3 do
        assert runs[{:pair, seed}].stood == 0
        assert runs[{:pair, seed}].wet == 0
      end
    end
  end

  describe "two streams in open land" do
    # The brake of dodge keeps the boids apart: a boid that crosses a
    # stream can only brake to let the other boids pass, or turn, and a
    # turn can take it along the other stream. 3 sets of seeds, and the
    # means.
    test "with the brake (the default), dodge keeps the boids of two streams farther apart than with no brake" do
      runs =
        together(
          for angle <- [:head, :cross], brake <- [true, false], seed <- 1..3 do
            {{angle, brake, seed}, fn -> open_land(angle, brake, seed) end}
          end
        )

      contacts = fn angle, brake ->
        Enum.sum(for seed <- 1..3, do: runs[{angle, brake, seed}].contacts) / 3
      end

      # For 10 sets of seeds, the contacts of one run with the brake:
      # 4 to 19 head-on, 0 to 6 at a right angle. With no brake: 10 to
      # 43, and 1 to 15. For the means of each 3 of the 10 sets, with
      # the brake: 9.0 to 18.0 head-on, 0 to 5.0 at a right angle.
      assert contacts.(:head, true) <= 25
      assert contacts.(:cross, true) <= 8
      # With no brake, more contacts: for each 3 of the 10 sets too.
      assert contacts.(:head, false) > contacts.(:head, true)
      assert contacts.(:cross, false) > contacts.(:cross, true)
      # The two streams go across at almost their full speed: 468 to 480
      # crossings in each run.
      for {_, run} <- runs, do: assert(run.crossings >= 440)
    end
  end

  describe "two streams with no walls" do
    test "in two dimensions, oncoming => false alone has more near pairs of opposite boids than the default" do
      %{default: default, alone: alone, pair: pair} = boxes(2, 30)
      # For 8 sets of seeds: 22 to 72 near pairs with separation as now,
      # and 196 to 420 with the option alone. For 12 sets: 0 to 3 with
      # dodge too.
      assert alone.opposite >= 3 * default.opposite
      assert alone.opposite >= 100
      assert pair.opposite <= 10
      # The speed with the two rules: 0.96 to 0.98 of the maximum speed.
      assert pair.speed >= 0.95
      for result <- [default, alone, pair], do: assert(result.stood == 0)
    end

    test "in three dimensions, the same" do
      %{default: default, alone: alone, pair: pair} = boxes(3, 60)
      # For 6 sets of seeds: 15 to 47 near pairs with separation as now,
      # and 106 to 206 with the option alone. For 12 sets: 0 to 2 with
      # dodge too.
      assert alone.opposite >= 2 * default.opposite
      assert alone.opposite >= 50
      assert pair.opposite <= 5
      # The speed with the two rules: 0.97 to 0.98 of the maximum speed.
      assert pair.speed >= 0.95
      for result <- [default, alone, pair], do: assert(result.stood == 0)
    end
  end
end
