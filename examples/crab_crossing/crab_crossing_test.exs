defmodule BoidsExamples.CrabCrossingTest do
  # The game Crab Crossing: the lanes of fish, the crabs and their keys, the
  # count, a win and a loss, the hits of the fast schools, the rules of the
  # fish, and the world that the visitors share (BoidsExamples.World).
  use ExUnit.Case, async: false
  alias BoidsExamples.{Scene, World}
  alias BoidsExamples.Games.CrabCrossing, as: Crossing
  alias BoidsExamples.Games.CrabCrossing.Director

  # Each test starts with no shared world, and its world stops before the
  # next test.
  setup do
    assert no_world()
    on_exit(&no_world/0)
  end

  # A visitor: a process that joins the race and waits. The result is the
  # process and its scene. The first visitor gives the options of the race.
  defp visit(options \\ %{}) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, self(), Scene.start(Crossing, options)})
        stay(test, options)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, ^pid, result}, 5000
    {pid, result}
  end

  # A visitor that waits in the line joins the world when the world gets
  # its place, as the socket of a page does.
  defp stay(test, options) do
    receive do
      :leave ->
        :ok

      {BoidsExamples.Line, :free} ->
        send(test, {:free, self(), Scene.start(Crossing, options)})
        stay(test, options)

      {BoidsExamples.Line, {:wait, _text}} ->
        stay(test, options)
    end
  end

  defp join(options \\ %{}) do
    {pid, {:ok, scene}} = visit(options)
    {pid, scene}
  end

  # True when the shared world and its scene stopped, in 5 seconds at most.
  defp no_world do
    count = :persistent_term.get(Scene)

    Enum.any?(1..50, fn _ ->
      (Process.whereis(World.name(Crossing)) == nil and :counters.get(count, 1) == 0) or
        (Process.sleep(100) && false)
    end)
  end

  # Wait until the function gives a true value, for 10 seconds at most.
  defp wait(fun, what, tries \\ 200) do
    case fun.() do
      value when value in [false, nil] ->
        if tries == 0, do: flunk("No #{what} in 10 seconds.")
        Process.sleep(50)
        wait(fun, what, tries - 1)

      value ->
        value
    end
  end

  defp x(scene), do: Director.status(scene.director, scene.player).x
  defp keys(scene, names), do: Scene.input(scene, %{"keys" => names})
  defp crabs(scene), do: for(%{group: :crab} = row <- :boids.snapshot(scene.space, :local), do: row)
  defp fish(scene), do: for(%{group: :fish} = row <- :boids.snapshot(scene.space, :local), do: row)
  defp crab(scene), do: Enum.find(crabs(scene), &(&1.data.owner == scene.player))

  # No fish, a short count, and no crab of the computer: a race of the keys only.
  @empty %{lanes: [], count: 0.2, computer: false}

  test "a race has a beach, six lanes of fish in alternate directions, the rocks, and a crab for the visitor" do
    {_pid, scene} = join(%{count: 10})
    header = Scene.header(scene)
    assert header.box == [160, 90]
    assert Enum.map(header.kinds, & &1.name) == ["fish", "fast fish", "you", "crab", "rival"]
    assert [[0, 0, 20, 90, "gold"], [140, 0, 160, 90, "rock", "Rocks"]] = header.zones
    assert Enum.map(header.lanes, &Enum.at(&1, 2)) == [1, -1, 1, -1, 1, -1]
    assert Enum.map(header.lanes, &Enum.at(&1, 3)) == [0, 1, 0, 1, 0, 1]
    assert length(header.rocks) == 3

    # 60 fish, the crab of the visitor and 2 crabs of the computer.
    assert length(fish(scene)) == 60
    assert %{data: %{number: 1}, pos: {9.0, 6.0}} = crab(scene)
    assert length(crabs(scene)) == 3
    assert %{phase: :count, round: 1, you: 1, watch: nil, players: 1, computer: true} = x(scene)

    # The moment of the visitor: its crab is "you" (kind 2), the crabs of
    # the computer are "rival" (kind 4), and the size is the number.
    moment = Scene.frame(scene, 1)
    kinds = for [_n, _x, _y, _a, kind, size] <- Enum.chunk_every(moment.b, 6), kind >= 2, do: {kind, size}
    assert Enum.sort(kinds) == [{2, 1}, {4, 2}, {4, 3}]
    assert ["You", "Crab 1"] in moment.r
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))
  end

  test "a round starts with a count from 3, and the keys move the crab only after the count" do
    {_pid, scene} = join(Map.merge(@empty, %{count: 3}))
    assert x(scene).count == 3
    keys(scene, ["right"])
    wait(fn -> x(scene).count == 2 end, "count of 2")
    wait(fn -> x(scene).count == 1 end, "count of 1")
    # The crab waits on the beach during the count.
    assert {9.0, _} = crab(scene).pos
    wait(fn -> x(scene).phase == :race end, "start of the race")

    # The keys of the page are directions of the world: right goes to the rocks.
    keys(scene, ["right"])
    wait(fn -> elem(crab(scene).pos, 0) > 14 end, "walk to the rocks")
    {x0, y0} = crab(scene).pos
    keys(scene, ["up"])
    wait(fn -> elem(crab(scene).pos, 1) > y0 + 4 end, "walk up the beach")
    keys(scene, ["left", "down"])
    wait(fn -> elem(crab(scene).pos, 1) < y0 end, "walk back")
    keys(scene, [])
    Process.sleep(300)
    {x1, y1} = crab(scene).pos
    Process.sleep(300)
    # With no key, the crab stops; it stays in the box.
    assert_in_delta elem(crab(scene).pos, 0), x1, 0.5
    assert_in_delta elem(crab(scene).pos, 1), y1, 0.5
    assert x1 < x0 + 10
  end

  test "the first crab on the rocks wins the round, and a new round starts after some seconds" do
    {_pid, scene} = join(Map.merge(@empty, %{start: 128.0, pause: 1}))
    wait(fn -> x(scene).phase == :race end, "start of the race")
    keys(scene, ["right"])
    wait(fn -> x(scene).phase == :over end, "end of the round")
    assert %{won: "you", winner: 1, wins: 1, round: 1} = x(scene)
    assert elem(crab(scene).pos, 0) >= 140
    # The crab stops on the rocks.
    keys(scene, ["left"])
    Process.sleep(300)
    assert elem(crab(scene).pos, 0) >= 140

    # A new round: the count, and the crab is on the beach again.
    wait(fn -> x(scene).round == 2 end, "new round")
    assert %{phase: :count, wins: 1, won: nil} = x(scene)
    assert {128.0, _} = crab(scene).pos
  end

  test "a crab of the computer wins when the player does not move: a loss" do
    {_pid, scene} = join(%{lanes: [], count: 0.2, start: 120.0, computer_speed: 9.0})
    assert length(crabs(scene)) == 3
    wait(fn -> x(scene).phase == :over end, "end of the round")
    assert %{won: "computer", wins: 0} = x(scene)
    assert x(scene).winner in [2, 3]
    assert elem(crab(scene).pos, 0) == 120.0
  end

  # A crab that stands in the middle of a lane, and a school that comes to
  # it. The test records the fish near the crab while the school passes.
  defp pass(lane, rules \\ nil) do
    options = %{lanes: [lane], count: 0.1, computer: false, start: 50.0}
    options = if rules, do: Map.put(options, :rules, rules), else: options
    {pid, scene} = join(options)
    wait(fn -> x(scene).phase == :race end, "start of the race")
    %{pos: {cx, cy}} = crab(scene)

    # For each fish: its nearest distance to the crab, and its side when
    # it passes the crab.
    passes =
      Enum.reduce(1..140, %{}, fn _, seen ->
        Process.sleep(50)

        for %{id: id, pos: {x, y}} <- fish(scene), reduce: seen do
          seen ->
            dist = :math.sqrt((x - cx) ** 2 + (y - cy) ** 2)
            {near, side} = Map.get(seen, id, {1000.0, nil})
            side = if abs(y - cy) < 1.0, do: x - cx, else: side
            Map.put(seen, id, {min(near, dist), side})
        end
      end)

    result = %{hits: x(scene).hits, crab: crab(scene), passes: Map.values(passes)}
    send(pid, :leave)
    assert no_world()
    result
  end

  # The crab of a visitor who is alone stands at y 25: the slow school
  # comes from 17 units, and the fast school from 30 units.
  @slow %{from: 40, to: 60, dir: -1, speed: 5.0, schools: [{42, 5}]}
  @fast %{from: 40, to: 60, dir: -1, speed: 11.0, schools: [{55, 5}]}

  test "a slow school parts around a crab (dodge and separation), and a fast school sends it back to the beach" do
    # The slow school sees the crab 1.5 seconds ahead: it parts, and no
    # fish touches the crab.
    slow = pass(@slow)
    assert slow.hits == 0
    nearest = slow.passes |> Enum.map(&elem(&1, 0)) |> Enum.min()
    sides = for {_near, side} <- slow.passes, side != nil, do: side

    IO.puts(
      "A slow school: the nearest fish passes at #{Float.round(nearest, 2)} from the crab; sides #{inspect(Enum.map(sides, &Float.round(&1, 1)))}."
    )

    assert nearest > 1.0
    # The school parts: fish pass at the two sides of the crab.
    assert Enum.any?(sides, &(&1 < 0)) and Enum.any?(sides, &(&1 > 0))

    # The same school with no dodge and no separation goes through the crab.
    blind =
      pass(@slow, [
        {:flow, 1.0, %{field: {0.0, -1.0}}},
        {:contain, 4.0, %{bounds: {{40.0, -1.0e3}, {60.0, 1.0e3}}, margin: 3}},
        {:cohesion, 0.8, %{oncoming: false}}
      ])

    near = blind.passes |> Enum.map(&elem(&1, 0)) |> Enum.min()
    IO.puts("The same school with no dodge and no separation: the nearest fish passes at #{Float.round(near, 2)}.")
    assert near < nearest / 2

    # The fast school sees the crab only 0.3 second ahead: it hits it, and
    # the crab goes back to the beach.
    fast = pass(@fast)
    IO.puts("A fast school: #{fast.hits} hits.")
    assert fast.hits >= 1
    assert elem(fast.crab.pos, 0) == Crossing.marks().start
  end

  test "separation keeps the fish of a school apart" do
    distances = fn rules ->
      options = %{lanes: [%{@slow | schools: [{45, 5}]}], count: 10, computer: false}
      options = if rules, do: Map.put(options, :rules, rules), else: options
      {pid, scene} = join(options)
      Process.sleep(4000)
      points = for %{pos: pos} <- fish(scene), do: pos

      nearest =
        for p <- points, do: points |> List.delete(p) |> Enum.map(&:boids_vec.dist(&1, p)) |> Enum.min()

      send(pid, :leave)
      assert no_world()
      Enum.sum(nearest) / length(nearest)
    end

    with_separation = distances.(nil)

    without =
      distances.([
        {:flow, 1.0, %{field: {0.0, -1.0}}},
        {:contain, 4.0, %{bounds: {{40.0, -1.0e3}, {60.0, 1.0e3}}, margin: 3}},
        {:alignment, 0.6, %{oncoming: false}},
        {:cohesion, 0.8, %{oncoming: false}}
      ])

    IO.puts(
      "The mean distance to the nearest fish: #{Float.round(with_separation, 2)} with separation, #{Float.round(without, 2)} with no separation."
    )

    assert with_separation > 1.8
    assert without < with_separation / 2
  end

  test "contain keeps each fish in its lane, and alignment and cohesion keep each school together" do
    {_pid, scene} = join(%{count: 30, computer: false})
    Process.sleep(8000)
    lanes = Crossing.lanes()

    for lane <- lanes do
      in_lane = for %{pos: {x, _y}} = row <- fish(scene), x >= lane.from and x <= lane.to, do: row
      # Each lane has its 10 fish, and each fish swims in the direction of its lane.
      assert length(in_lane) == 10, inspect(lane)
      assert Enum.all?(in_lane, fn %{vel: {_vx, vy}} -> vy * lane.dir > 0 end)
    end

    # The schools: the flocks of fish that see each other (boids:flocks/2).
    fish = MapSet.new(for %{id: id} <- fish(scene), do: id)

    schools =
      for flock <- :boids.flocks(scene.space, 8, :local),
          school = Enum.filter(flock, &MapSet.member?(fish, &1)),
          school != [],
          do: length(school)

    # The polarization: the length of the mean direction of the fish of a lane.
    polar =
      for lane <- lanes do
        units =
          for %{pos: {x, _}, vel: vel} <- fish(scene), x >= lane.from and x <= lane.to, do: :boids_vec.normalize(vel)

        :boids_vec.norm(:boids_vec.scale(Enum.reduce(units, {0.0, 0.0}, &:boids_vec.add/2), 1 / length(units)))
      end

    IO.puts(
      "After 8 s: schools #{inspect(Enum.sort(schools, :desc))}, polarization of the lanes #{inspect(Enum.map(polar, &Float.round(&1, 2)))}."
    )

    assert Enum.all?(polar, &(&1 > 0.9))
    # The 12 schools of 5 stay schools: few fish alone.
    assert Enum.count(schools, &(&1 == 1)) <= 4
  end

  # --- The world of all the visitors -------------------------------------

  test "two visitors are in one world: each one has its crab, and sees the crab of the other" do
    {_one, first} = join(%{count: 10})
    {_two, second} = join()
    assert first.space == second.space and first.director == second.director
    # Two players: no crab of the computer.
    wait(fn -> length(crabs(first)) == 2 end, "two crabs")
    assert %{you: 1, players: 2, computer: false} = x(first)
    assert %{you: 2, players: 2} = x(second)

    kinds = fn scene ->
      for [_n, _x, _y, _a, kind, size] <- Enum.chunk_every(Scene.frame(scene, 1).b, 6), kind >= 2, do: {kind, size}
    end

    assert Enum.sort(kinds.(first)) == [{2, 1}, {3, 2}]
    assert Enum.sort(kinds.(second)) == [{2, 2}, {3, 1}]
  end

  test "two sockets in one world see each other's crab, and get the moments of the same world" do
    one = page()
    assert_receive {:page, ^one, %{"start" => %{"lanes" => [_ | _]}}}, 5000
    two = page()
    assert_receive {:page, ^two, %{"start" => _}}, 5000

    you_and_other = fn page ->
      wait(
        fn ->
          boids = last(page)["b"] |> Enum.chunk_every(6) |> Enum.filter(fn [_, _, _, _, kind, _] -> kind >= 2 end)
          Enum.sort(for [_, _, _, _, kind, size] <- boids, do: {kind, size})
        end,
        "crabs"
      )
    end

    wait(fn -> you_and_other.(one) == [{2, 1}, {3, 2}] end, "the crab of the other page")
    wait(fn -> you_and_other.(two) == [{2, 2}, {3, 1}] end, "the crab of the other page")
    assert %{"you" => 1, "players" => 2} = last(one)["x"]
    assert %{"you" => 2, "players" => 2} = last(two)["x"]
    # The fish are the same boids for the two pages.
    fish = fn page ->
      for [n, _, _, _, kind, _] <- Enum.chunk_every(last(page)["b"], 6), kind < 2, into: MapSet.new(), do: n
    end

    assert fish.(one) == fish.(two) and MapSet.size(fish.(one)) == 60
  end

  test "a player who leaves goes from the world, and the world stops after its last visitor" do
    count = :persistent_term.get(Scene)
    {one, first} = join(%{count: 0.2})
    {two, second} = join()
    wait(fn -> length(crabs(first)) == 2 end, "two crabs")
    wait(fn -> x(first).phase == :race end, "start of the race")
    assert :counters.get(count, 1) == 1

    send(two, :leave)
    wait(fn -> length(crabs(first)) == 1 end, "the crab of the player who left goes")
    assert [%{data: %{number: 1}}] = crabs(first)
    assert World.visitors(Crossing) == [one]
    assert %{players: 1, you: 1, phase: :race} = x(first)
    refute Process.alive?(second.player)

    # The last visitor goes: the world stops, and its place is free.
    send(one, :leave)
    assert no_world()
    refute Process.alive?(first.director)
  end

  test "a visitor that comes when the race is full, or during a round, watches and races in the next round" do
    visitors = for _ <- 1..6, do: join(%{count: 0.3, race: 1.5, pause: 0.5})
    {_pid, first} = hd(visitors)
    assert length(crabs(first)) == 6
    assert Enum.map(visitors, fn {_pid, scene} -> x(scene).you end) == [1, 2, 3, 4, 5, 6]

    # The race is full: a seventh visitor watches, with no crab.
    {_pid, seventh} = join()
    assert %{you: nil, watch: "full", visitors: 7} = x(seventh)
    assert length(crabs(first)) == 6
    assert Enum.at(Scene.frame(seventh, 1).r, 2) == ["You", "Watching"]
    # The watcher sees the 6 crabs as crabs of other players.
    kinds = for [_n, _x, _y, _a, kind, _size] <- Enum.chunk_every(Scene.frame(seventh, 1).b, 6), kind >= 2, do: kind
    assert kinds == List.duplicate(3, 6)

    # A player leaves during the race: at the next round, the watcher races.
    wait(fn -> x(first).phase == :race end, "start of the race")
    {leaver, _scene} = Enum.at(visitors, 2)
    send(leaver, :leave)
    wait(fn -> length(crabs(first)) == 5 end, "the crab of the player who left goes")
    wait(fn -> x(seventh).you != nil end, "the watcher races", 400)
    assert x(seventh).players == 6
  end

  test "a visitor that comes while a round runs watches, and races in the next round" do
    {_pid, first} = join(%{count: 0.2, race: 1.5, pause: 0.5, computer: false})
    wait(fn -> x(first).phase == :race end, "start of the race")
    {_pid, late} = join()
    assert %{you: nil, watch: "late"} = x(late)
    assert length(crabs(first)) == 1
    wait(fn -> x(late).phase == :count end, "the next round", 400)
    assert %{you: 2, watch: nil, players: 2} = x(late)
    assert length(crabs(first)) == 2
  end

  test "the shared world takes one place of the line, and its visitors wait in the line together" do
    count = :persistent_term.get(Scene)
    limit = BoidsExamples.Line.limit()
    for _ <- 1..3, do: join(%{count: 10})
    assert :counters.get(count, 1) == 1
    for pid <- World.visitors(Crossing), do: send(pid, :leave)
    assert no_world()

    # All the places are in use.
    others = for _ <- 1..limit, do: own_scene()
    assert :counters.get(count, 1) == limit
    {one, {:wait, text}} = visit(%{count: 10})
    assert text =~ "All #{limit} scenes are in use. You are number 1 in the line."
    {two, {:wait, ^text}} = visit()

    # A place is free: the world starts, and its two visitors join it.
    Process.exit(hd(others), :kill)
    {:ok, first} = rejoin(one)
    {:ok, second} = rejoin(two)
    assert first.space == second.space
    assert :counters.get(count, 1) == limit
    wait(fn -> length(crabs(first)) == 2 end, "two crabs")
  end

  test "a bad message changes nothing, and closes the socket of its page" do
    {_one, first} = join(%{count: 0.2, computer: false})
    {_two, second} = join()
    wait(fn -> x(first).phase == :race end, "start of the race")
    before = crab(first).pos

    for bad <- [
          %{"keys" => ["right", "fly"]},
          %{"keys" => "right"},
          %{"keys" => ["right", "right"]},
          %{"teleport" => [150, 45]},
          %{"keys" => ["right"], "speed" => 99},
          nil,
          [1, 2]
        ] do
      assert {:close, _text} = Scene.input(first, bad)
    end

    Process.sleep(500)
    assert crab(first).pos == before
    assert x(second).players == 2

    # A page that sends too many messages: at most one for each moment, with
    # a reserve of 10.
    results = for _ <- 1..15, do: Scene.input(second, %{"keys" => []})
    assert Enum.take(results, 10) == List.duplicate(:ok, 10)
    assert {:close, "Too many messages."} in results
    Process.sleep(Scene.tick() * 2)
    assert Scene.input(second, %{"ping" => 1}) == :ok

    # Through a socket: a bad message closes the socket, and its crab goes.
    page = page()
    assert_receive {:page, ^page, %{"start" => _}}, 5000
    wait(fn -> length(World.visitors(Crossing)) == 3 end, "the third visitor")
    send(page, {:send, %{keys: ["fly"]}})
    assert_receive {:closed, ^page}, 2000
    wait(fn -> length(World.visitors(Crossing)) == 2 end, "the page goes")
    text = page()
    assert_receive {:page, ^text, %{"start" => _}}, 5000
    send(text, {:text, "not json"})
    assert_receive {:closed, ^text}, 2000
    assert crab(first).pos == before
  end

  # A scene of the playground with one boid, in a process of its own.
  defp own_scene do
    test = self()
    hawk = %{"name" => "hawks", "count" => 1, "rules" => [["wander", 1]]}

    pid =
      spawn(fn ->
        send(test, {:own, self(), Scene.start(BoidsExamples.Scenes.Playground, %{"kinds" => [hawk]})})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:own, ^pid, {:ok, _scene}}, 5000
    pid
  end

  # A visitor that waited gets the message of the line, then joins again.
  defp rejoin(pid) do
    assert_receive {:free, ^pid, result}, 5000
    result
  end

  # --- A WebSocket of a page -----------------------------------------------

  # A page: a process with a connection of gen_tcp to /ws/crab-crossing. It
  # sends to the test each message of the server but the moments, and keeps
  # the last moment (last/1). It takes {:send, MESSAGE} and {:text, TEXT}.
  # It sends {:closed, PID} when the connection closes.
  defp page do
    test = self()
    pid = spawn(fn -> connect(test) end)
    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:open, ^pid}, 5000
    pid
  end

  defp last(page) do
    send(page, {:last, self()})
    assert_receive {:last, ^page, moment}, 1000
    moment || %{"b" => [], "x" => %{}}
  end

  defp connect(test) do
    port = :ranch.get_port(:boids_examples_http)
    {:ok, tcp} = :gen_tcp.connect(~c"127.0.0.1", port, [:binary, active: false])
    key = Base.encode64(:crypto.strong_rand_bytes(16))

    :ok =
      :gen_tcp.send(
        tcp,
        "GET /ws/crab-crossing HTTP/1.1\r\nhost: localhost\r\nconnection: Upgrade\r\nupgrade: websocket\r\n" <>
          "sec-websocket-version: 13\r\nsec-websocket-key: #{key}\r\n\r\n"
      )

    {"HTTP/1.1 101" <> _, rest} = head(tcp, "")
    :ok = :inet.setopts(tcp, active: true)
    send(test, {:open, self()})
    loop(test, tcp, rest, nil)
  end

  defp head(tcp, buffer) do
    case String.split(buffer, "\r\n\r\n", parts: 2) do
      [head, rest] ->
        {head, rest}

      [_] ->
        {:ok, data} = :gen_tcp.recv(tcp, 0, 5000)
        head(tcp, buffer <> data)
    end
  end

  defp loop(test, tcp, buffer, moment) do
    {frames, buffer} = frames(buffer, [])

    moment =
      Enum.reduce_while(frames, moment, fn
        {1, text}, moment ->
          case :json.decode(text) do
            %{"m" => moment} ->
              {:cont, moment}

            message ->
              send(test, {:page, self(), message})
              {:cont, moment}
          end

        {8, _payload}, _moment ->
          {:halt, :close}

        _frame, moment ->
          {:cont, moment}
      end)

    if moment == :close do
      :gen_tcp.close(tcp)
      send(test, {:closed, self()})
      exit(:normal)
    end

    receive do
      {:tcp, ^tcp, data} ->
        loop(test, tcp, buffer <> data, moment)

      {:tcp_closed, ^tcp} ->
        send(test, {:closed, self()})

      {:send, message} ->
        :ok = :gen_tcp.send(tcp, frame(IO.iodata_to_binary(:json.encode(message))))
        loop(test, tcp, buffer, moment)

      {:text, text} ->
        :ok = :gen_tcp.send(tcp, frame(text))
        loop(test, tcp, buffer, moment)

      {:last, from} ->
        send(from, {:last, self(), moment})
        loop(test, tcp, buffer, moment)
    end
  end

  # The frames of the server: no mask, and all in one frame.
  defp frames(buffer, frames) do
    with <<_fin_rsv::4, code::4, 0::1, length::7, rest::binary>> <- buffer,
         {:ok, size, rest} <- size(length, rest),
         <<payload::binary-size(^size), rest::binary>> <- rest do
      frames(rest, [{code, payload} | frames])
    else
      _ -> {Enum.reverse(frames), buffer}
    end
  end

  defp size(126, <<size::16, rest::binary>>), do: {:ok, size, rest}
  defp size(127, <<size::64, rest::binary>>), do: {:ok, size, rest}
  defp size(length, rest) when length < 126, do: {:ok, length, rest}
  defp size(_length, _rest), do: :more

  # A text frame of a client, with a mask.
  defp frame(text) do
    mask = :crypto.strong_rand_bytes(4)
    size = byte_size(text)
    length = if size < 126, do: <<size::7>>, else: <<126::7, size::16>>
    masked = :crypto.exor(text, binary_part(String.duplicate(mask, div(size, 4) + 1), 0, size))
    <<1::1, 0::3, 1::4, 1::1, length::bitstring, mask::binary, masked::binary>>
  end
end
