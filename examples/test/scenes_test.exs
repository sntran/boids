defmodule BoidsExamples.ScenesTest do
  # The scenes of the site: each one starts, gives moments, and stops.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene

  # Each test starts with no scene, and its scenes stop before the next test.
  setup do
    assert no_scenes()
    on_exit(&no_scenes/0)
  end

  # Start a scene in a process of its own. The scene stops with that process.
  defp scene(module, definition \\ nil) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(module, definition)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, result}, 5000
    {pid, result}
  end

  defp moments(scene, count) do
    for number <- 1..count do
      Process.sleep(Scene.tick())
      moment = Scene.frame(scene, number)
      assert rem(length(moment.b), 6) == 0
      assert Enum.all?(moment.b, &is_number/1)
      # The page gets JSON.
      assert is_binary(IO.iodata_to_binary(:json.encode(moment)))
      moment
    end
  end

  test "the flock of the home page has birds and a hawk" do
    {_pid, {:ok, scene}} = scene(BoidsExamples.Scenes.Flock)
    header = Scene.header(scene)
    assert header.box == [160, 60]
    assert length(header.rocks) == 2
    assert [%{name: "birds"}, %{name: "hawk"}] = header.kinds
    assert is_binary(IO.iodata_to_binary(:json.encode(header)))

    moments = moments(scene, 25)
    assert length(hd(moments).b) == 61 * 6
    assert [["The hawk", mode], ["Its energy", energy]] = List.last(moments).r
    assert mode in ["hunts", "rests"] and is_float(energy)
    # The boids move.
    assert hd(moments).b != List.last(moments).b
  end

  describe "the playground" do
    @birds %{
      "name" => "birds",
      "count" => 12,
      "speed" => [6, 12],
      "search" => 2,
      "rules" => [["separation", 1.5, %{"radius" => 3}], ["alignment", 1], ["cohesion", 1]],
      "when" => [%{"sees" => "hawks", "rules" => [["evade", 3, %{"target" => "hawks"}]]}]
    }
    @hawks %{
      "name" => "hawks",
      "count" => 1,
      "speed" => 14,
      "perception" => 30,
      "color" => "warm",
      "rules" => [["pursue", 1, %{"target" => "birds"}]]
    }

    test "starts the kinds of a definition" do
      definition = %{"box" => [100, 60], "rocks" => [[50, 30, 5]], "kinds" => [@birds, @hawks]}
      {_pid, {:ok, %{space: space} = scene}} = scene(BoidsExamples.Scenes.Playground, definition)
      header = Scene.header(scene)
      assert header.box == [100, 60] and header.rocks == [[50, 30, 5]]
      assert [%{name: "birds", shape: "dart"}, %{name: "hawks", color: "warm"}] = header.kinds
      assert Enum.frequencies_by(:boids.snapshot(space), & &1.group) == %{"birds" => 12, "hawks" => 1}

      # A bird that sees the hawk has the other rules.
      for _ <- 1..40, do: Process.sleep(Scene.tick())
      rules = for %{group: "birds", pid: pid} <- :boids.snapshot(space), do: :gen_boid.which_rules(pid)
      assert Enum.all?(rules, &(&1 in [[:separation, :alignment, :cohesion], [:evade]]))
      assert [_ | _] = moments(scene, div(1000, Scene.tick()) + 1) |> Enum.filter(&(&1[:r] != nil))
    end

    test "a chain gives each boid the relation follows to the boid before it" do
      chain = %{
        "name" => "convoy",
        "count" => 5,
        "follows" => "chain",
        "rules" => [["leader", 2, %{"target" => "leader"}]]
      }

      {_pid, {:ok, %{space: space}}} = scene(BoidsExamples.Scenes.Playground, %{"kinds" => [chain]})
      relations = :boids.relations(space)
      assert :graph.no_edges(relations) == 4

      assert :graph.is_arborescence(:graph.subgraph(relations, :graph.vertices(relations))) or
               :graph.is_acyclic(relations)
    end

    test "refuses a bad definition with a text for the visitor" do
      bad = fn definition ->
        {_pid, {:error, text}} = scene(BoidsExamples.Scenes.Playground, definition)
        text
      end

      assert bad.(%{}) =~ "list of kinds"
      assert bad.(%{"kinds" => [%{"count" => 3}]}) =~ "needs a name"
      assert bad.(%{"kinds" => [Map.put(@birds, "count", 5000)]}) =~ "boids at most"
      assert bad.(%{"kinds" => List.duplicate(@hawks, 7)}) =~ "6 kinds"
      assert bad.(%{"kinds" => [Map.put(@hawks, "rules", [["fly", 1]])]}) =~ "not a rule"
      assert bad.(%{"kinds" => [Map.put(@hawks, "rules", [["seek", 1, %{"speed" => 2}]])]}) =~ "bad rules"
      assert bad.(%{"kinds" => [Map.put(@hawks, "rules", [["seek", 1, %{"atom" => 2}]])]}) =~ "not an option"
      assert bad.(%{"kinds" => [Map.put(@hawks, "perception", -1)]}) =~ "bad perception"
      assert bad.(%{"kinds" => [Map.put(@hawks, "shape", "star")]}) =~ "shape"
      assert bad.(%{"box" => [10, 10], "kinds" => [@hawks]}) =~ "sides of the box"
      assert bad.(%{"rocks" => [[1, 2]], "kinds" => [@hawks]}) =~ "rock is"
      # A scene that the site refuses starts no world.
      assert no_scenes()
    end
  end

  test "the site has a limit of the scenes at one time, and a scene stops with its visitor" do
    count = :persistent_term.get(BoidsExamples.Scene)
    limit = String.to_integer(System.get_env("BOIDS_SCENES", "8"))
    # The scenes of earlier tests stop first.
    assert no_scenes()
    started = for _ <- 1..limit, do: scene(BoidsExamples.Scenes.Playground, %{"kinds" => [@hawks]})
    assert Enum.all?(started, &match?({_pid, {:ok, _}}, &1))
    # A visitor above the limit waits in the line.
    assert {waiter, {:wait, text}} = scene(BoidsExamples.Scenes.Playground, %{"kinds" => [@hawks]})
    assert text =~ "All #{limit} scenes are in use. You are number 1 in the line."
    Process.exit(waiter, :kill)

    for {pid, _} <- started, do: Process.exit(pid, :kill)
    assert no_scenes()
    assert {_pid, {:ok, scene}} = scene(BoidsExamples.Scenes.Playground, %{"kinds" => [@hawks]})
    # A visitor can stop a scene, for a new one.
    # The stop waits for the end of the world, so the count is right at once.
    assert Scene.stop(scene) == :ok
    assert :counters.get(count, 1) == 0
  end

  # The socket of a page, with the client of the tests (page/1). The
  # scenes are of the playground, with one boid.
  describe "the socket of a page" do
    test "bye stops the scene at once: with the limit full, a new page gets a scene at once" do
      count = :persistent_term.get(BoidsExamples.Scene)
      limit = String.to_integer(System.get_env("BOIDS_SCENES", "8"))
      [first | _] = for _ <- 1..limit, do: playground()
      assert :counters.get(count, 1) == limit

      send(first, {:send, %{bye: true}})
      assert_receive {:closed, ^first}, 1000
      # The server stopped the scene before it closed the socket.
      assert :counters.get(count, 1) == limit - 1
      {time, _page} = :timer.tc(&playground/0)
      assert time < 1_000_000
      assert :counters.get(count, 1) == limit
    end

    test "a socket with no message for 30 seconds stops its scene, and a ping each 10 seconds keeps it" do
      count = :persistent_term.get(BoidsExamples.Scene)
      silent = playground()
      # The last message of the silent page was its definition.
      sent = System.monotonic_time(:millisecond)
      pinging = playground()

      for _ <- 1..2 do
        Process.sleep(10_000)
        send(pinging, {:send, %{ping: 1}})
        refute_received {:closed, ^silent}
      end

      assert_receive {:closed, ^silent}, 12_000
      idle = System.monotonic_time(:millisecond) - sent
      assert idle > 26_000 and idle < 30_500
      assert Enum.any?(1..50, fn _ -> :counters.get(count, 1) == 1 or (Process.sleep(100) && false) end)
      # The page that sends a ping keeps its scene, and gets its moments.
      refute_received {:closed, ^pinging}
      before = moments(pinging)
      Process.sleep(500)
      assert moments(pinging) > before
    end

    test "a socket that waits for a free scene gets one when a scene stops, first in, first out" do
      count = :persistent_term.get(BoidsExamples.Scene)
      limit = String.to_integer(System.get_env("BOIDS_SCENES", "8"))
      [one, two, three | _] = for _ <- 1..limit, do: playground()

      first = page("/ws/playground")
      send(first, {:send, %{scene: %{"kinds" => [@hawks]}}})
      assert_receive {:page, ^first, %{"wait" => text}}, 2000
      assert text =~ "You are number 1 in the line."
      second = page("/ws/playground")
      send(second, {:send, %{scene: %{"kinds" => [@hawks]}}})
      assert_receive {:page, ^second, %{"wait" => text}}, 2000
      assert text =~ "You are number 2 in the line."

      # A new definition of a page with a scene keeps its place.
      send(one, {:send, %{scene: %{"kinds" => [@hawks]}}})
      assert_receive {:page, ^one, %{"start" => _}}, 2000

      # A page that leaves gives its scene to the first page of the line.
      send(two, {:send, %{bye: true}})
      assert_receive {:page, ^first, %{"start" => _}}, 1000
      assert_receive {:page, ^second, %{"wait" => text}}, 1000
      assert text =~ "You are number 1 in the line."

      # A network that stops: the socket closes with no bye.
      send(three, :drop)
      assert_receive {:page, ^second, %{"start" => _}}, 2000
      assert :counters.get(count, 1) == limit
      assert moments(first) > 0
    end
  end

  # A page of the playground with a scene of one boid.
  defp playground do
    page = page("/ws/playground")
    send(page, {:send, %{scene: %{"kinds" => [@hawks]}}})
    assert_receive {:page, ^page, %{"start" => _}}, 5000
    page
  end

  # A WebSocket of a page: a process with a connection of gen_tcp. It sends
  # to the test each message of the server, but not the moments: it counts
  # them (moments/1). It takes {:send, MESSAGE}, and :drop (a network that
  # stops: no close frame). It sends {:closed, PID} when the connection
  # closes.
  defp page(path) do
    test = self()
    pid = spawn(fn -> connect(test, path) end)
    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:open, ^pid}, 5000
    pid
  end

  defp moments(page) do
    send(page, {:moments, self()})
    assert_receive {:moments, ^page, count}, 1000
    count
  end

  defp connect(test, path) do
    port = :ranch.get_port(:boids_examples_http)
    {:ok, tcp} = :gen_tcp.connect(~c"127.0.0.1", port, [:binary, active: false])
    key = Base.encode64(:crypto.strong_rand_bytes(16))

    :ok =
      :gen_tcp.send(
        tcp,
        "GET #{path} HTTP/1.1\r\nhost: localhost\r\nconnection: Upgrade\r\nupgrade: websocket\r\n" <>
          "sec-websocket-version: 13\r\nsec-websocket-key: #{key}\r\n\r\n"
      )

    {"HTTP/1.1 101" <> _, rest} = head(tcp, "")
    :ok = :inet.setopts(tcp, active: true)
    send(test, {:open, self()})
    loop(test, tcp, rest, 0)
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

  defp loop(test, tcp, buffer, count) do
    {frames, buffer} = frames(buffer, [])

    count =
      Enum.reduce_while(frames, count, fn
        {1, text}, count ->
          case :json.decode(text) do
            %{"m" => _} ->
              {:cont, count + 1}

            message ->
              send(test, {:page, self(), message})
              {:cont, count}
          end

        # A close frame of the server.
        {8, _payload}, count ->
          {:halt, {:close, count}}

        _frame, count ->
          {:cont, count}
      end)

    with {:close, _count} <- count do
      :gen_tcp.close(tcp)
      send(test, {:closed, self()})
      exit(:normal)
    end

    receive do
      {:tcp, ^tcp, data} ->
        loop(test, tcp, buffer <> data, count)

      {:tcp_closed, ^tcp} ->
        send(test, {:closed, self()})

      {:send, message} ->
        :ok = :gen_tcp.send(tcp, frame(IO.iodata_to_binary(:json.encode(message))))
        loop(test, tcp, buffer, count)

      {:moments, from} ->
        send(from, {:moments, self(), count})
        loop(test, tcp, buffer, count)

      :drop ->
        :gen_tcp.close(tcp)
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

  # True when the site has no scene, in 5 seconds at most. A scene stops a
  # short time after the process of its visitor.
  defp no_scenes do
    count = :persistent_term.get(BoidsExamples.Scene)
    Enum.any?(1..50, fn _ -> :counters.get(count, 1) == 0 or (Process.sleep(100) && false) end)
  end
end
