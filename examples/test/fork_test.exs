defmodule BoidsExamples.ForkTest do
  # Code forks: the allowlist of the restricted evaluation (each allowed
  # call works, each refused call is refused, in Erlang and in Elixir),
  # the budgets, the setting, the end of a session, and the forks of the
  # games.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene, Socket}
  alias BoidsExamples.Fork.{Eval, Warden}
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  defp eval(language, code), do: Eval.evaluate(language, code)

  # The text of the first error of a code.
  defp refused(language, code) do
    assert {:error, [%{text: text} | _]} = eval(language, code)
    text
  end

  # Start a fork in a process of its own, as the socket of a page does.
  # The fork stops with that process.
  defp start(language, code) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(Playground, %{"code" => code, "language" => language})})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, result}, 10_000
    {pid, result}
  end

  defp started(language, code) do
    assert {_pid, {:ok, scene}} = start(language, code)
    scene
  end

  defp view(scene), do: Warden.read(scene.session.table)

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  # A spec in Erlang: a world with the boids, after the code `more`, and
  # with more keys (`extra`).
  defp world(boids, more \\ "", extra \\ ""),
    do: "#{more}\n#\{box => {100, 100}, kinds => [#\{name => a}], boids => #{boids}#{extra}}."

  describe "the allowlist in Erlang" do
    test "the data modules, the operators, and the helpers of the library work" do
      assert {:ok, [3, 6, 9]} = eval("erlang", "X = 1 + 2, lists:map(fun(Y) -> Y * X end, [1, 2, 3]).")
      assert {:ok, 5.0} = eval("erlang", "boids_vec:norm(boids_vec:sub({4, 6}, {1, 2})).")
      assert {:ok, %{a: 2}} = eval("erlang", ~S"maps:put(a, 2, #{a => 1}).")
      assert {:ok, ~c"x=3"} = eval("erlang", ~S|lists:flatten(io_lib:format("x=~p", [3])).|)
      assert {:ok, 4.0} = eval("erlang", "math:sqrt(16).")
      assert {:ok, true} = eval("erlang", ~S|G = boids_grid:from_rows(["#."], #{}), boids_grid:blocked(G, {0, 0}).|)

      assert {:ok, {1, 2}} =
               eval("erlang", "F = fun Loop(0, A) -> A; Loop(N, {X, Y}) -> Loop(N - 1, {Y, X}) end, F(3, {2, 1}).")
    end

    test "a call of another module, of a file, of the network or of the code is refused" do
      for code <- [
            ~S|os:cmd("ls").|,
            ~S|file:read_file("/etc/passwd").|,
            ~S|gen_tcp:connect("example.com", 80, []).|,
            ~S|code:load_binary(x, "x", <<>>).|,
            ~S|erlang:halt().|,
            ~S|erlang:process_info(self()).|,
            ~S|M = os, M:cmd("ls").|
          ] do
        assert refused("erlang", code) =~ "is not allowed in a fork", code
      end
    end

    test "apply of a name that the check does not know is refused" do
      assert refused("erlang", ~S|apply(os, cmd, ["ls"]).|) =~ "os:cmd/1 is not allowed"
      assert refused("erlang", ~S|erlang:apply(file, read_file, ["x"]).|) =~ "file:read_file/1 is not allowed"
      assert refused("erlang", ~S|M = file, F = read_file, apply(M, F, ["x"]).|) =~ "file:read_file/1 is not allowed"
      assert {:ok, 6} = eval("erlang", "apply(lists, sum, [[1, 2, 3]]).")
    end

    test "a message, a process, a new atom and the process dictionary are refused" do
      assert refused("erlang", "self() ! hi.") == "A fork sends no messages."
      assert refused("erlang", "erlang:send(self(), hi).") == "A fork sends no messages."
      assert refused("erlang", "spawn(fun() -> ok end).") =~ "A fork starts no processes"
      assert refused("erlang", ~S|list_to_atom("fork_test_new_atom").|) =~ "A fork makes no atom from a text"
      assert refused("erlang", ~S|binary_to_atom(<<"fork_test_new_atom">>).|) =~ "no atom from a text"
      assert refused("erlang", ~S|list_to_existing_atom("ok").|) =~ "no atom from a text"
      assert refused("erlang", "put(k, v).") =~ "no process dictionary"
      assert_raise ArgumentError, fn -> String.to_existing_atom("fork_test_new_atom") end
    end

    test "an external fun, receive, a record, a struct and a map generator are refused, with their lines" do
      assert {:error, [%{line: 2, text: text}]} = eval("erlang", "X = 1,\nF = fun erlang:halt/0,\nF().")
      assert text =~ "A reference to a named function"
      assert refused("erlang", "lists:foreach(fun halt/1, [0]).") =~ "A reference to a named function"
      assert refused("erlang", "receive X -> X end.") =~ "receive is not allowed"
      assert refused("erlang", ~S"#{'__struct__' => 'Elixir.File.Stream'}.") =~ "A struct is not allowed"
      assert refused("erlang", ~S"[K || K := _ <- #{a => 1}].") =~ "A map generator"
      assert refused("erlang", "<<0:(1 bsl 40)>>.") =~ "A segment of a binary"
      assert refused("erlang", "-module(x).") =~ "There is no function module/1 in a fork."
    end

    test "a call of the boids API gets only the world of the fork" do
      # The script has no world when it runs: the world starts after it.
      assert refused("erlang", "boids:count(x).") =~ "the script has no world yet"

      # Another world, by its name, in a step of the game.
      {:ok, other} = :boids.start_world(name: :fork_test_other)
      on_exit(fn -> if Process.alive?(other), do: :boids.stop_world(other) end)
      step = "Step = fun(#\{world := W}, _G) -> #\{own => boids:count(W), other => boids:count(fork_test_other)} end,"
      scene = started("erlang", world("[]", step, ", step => Step"))
      assert within(2000, fn -> view(scene).error != nil end)
      assert view(scene).error =~ "Line 1: boids:count/1 gets only the world of this fork."
    end

    test "a fun of the script keeps the check when a boid calls it as a rule" do
      # The check of the forms refuses os:cmd/1 when the code names it.
      rule = "Rule = fun(_B, _N, _S) -> os:cmd(\"ls\"), {0.0, 0.0} end,"
      assert {_pid, {:error, "Line 1: The call os:cmd/1" <> _}} = start("erlang", world("[]", rule))

      # With a name that the check of the forms does not know, the check
      # of the call refuses it, in the process of the boid.
      rule = "M = os, Rule = fun(_B, _N, _S) -> M:cmd(\"ls\"), {0.0, 0.0} end,"
      scene = started("erlang", world("[#\{id => bad, pos => {50.0, 50.0}, rules => [{Rule, 1.0}]}]", rule))
      assert within(2000, fn -> view(scene).stops != [] end)
      assert [stop] = view(scene).stops

      assert stop ==
               "The boid bad stopped: Line 1: The call os:cmd/1 is not allowed in a fork. A fork has no file, no network and no code."

      assert :boids.lookup(scene.space, :bad) == :error
    end
  end

  describe "the allowlist in Elixir" do
    test "the data modules, the operators, and the helpers of the library work" do
      assert {:ok, [3, 6, 9]} = eval("elixir", "x = 1 + 2\nEnum.map([1, 2, 3], fn y -> y * x end)")
      assert {:ok, [2, 4, 6]} = eval("elixir", "for i <- 1..3, do: i * 2")
      assert {:ok, "v=1"} = eval("elixir", "m = %{a: 1}\n\"v=\#{m.a}\"")
      assert {:ok, 5.0} = eval("elixir", ":boids_vec.norm(:boids_vec.sub({4, 6}, {1, 2}))")
      assert {:ok, %{a: 1, b: 2}} = eval("elixir", "%{a: 1} |> Map.put(:b, 2)")
      assert {:ok, 1} = eval("elixir", "[a: 1][:a]")
      assert {:error, [%{line: 1, text: "boom"}]} = eval("elixir", "raise \"boom\"")
    end

    test "a call of another module, of a file, of the network or of the code is refused" do
      assert refused("elixir", ~S|File.read!("/etc/passwd")|) =~ "File.read!/1 is not allowed"
      assert refused("elixir", ~S|:os.cmd(~c"ls")|) =~ "os:cmd/1 is not allowed"
      assert refused("elixir", ~S|System.cmd("ls", [])|) =~ "System.cmd/2 is not allowed"
      assert refused("elixir", ~S|m = :os| <> "\n" <> ~S|m.cmd(~c"ls")|) =~ "os:cmd/1 is not allowed"
      assert refused("elixir", ~S|x = :erlang| <> "\nx.halt") =~ "erlang:halt/0 is not allowed"
      assert refused("elixir", ~S|Code.eval_string("1")|) =~ "is not allowed"
    end

    test "apply of a name that the check does not know is refused" do
      assert refused("elixir", ~S|m = :os| <> "\n" <> ~S|apply(m, :cmd, [~c"ls"])|) =~ "os:cmd/1 is not allowed"
      assert refused("elixir", ~S|apply(:file, :read_file, ["x"])|) =~ "file:read_file/1 is not allowed"
      assert {:ok, 6} = eval("elixir", "apply(Enum, :sum, [[1, 2, 3]])")
    end

    test "a message, a process, a new atom, defmodule, require and use are refused" do
      assert refused("elixir", "send(self(), :hi)") == "A fork sends no messages."
      assert refused("elixir", "spawn(fn -> :ok end)") =~ "A fork starts no processes"
      assert refused("elixir", ~S|String.to_atom("fork_test_new_atom")|) =~ "no atom from a text"
      assert refused("elixir", ~S|String.to_existing_atom("ok")|) =~ "is not allowed"
      assert refused("elixir", "defmodule X do\n  def y, do: 1\nend") =~ "The macro defmodule is not allowed"
      assert refused("elixir", "require Logger") =~ "require is not allowed"
      assert refused("elixir", "import Bitwise") =~ "import is not allowed"
      assert refused("elixir", "use GenServer") =~ "The macro use is not allowed"
      assert refused("elixir", "Application.compile_env(:boids_examples, :x)") =~ "The macro compile_env is not allowed"
    end

    test "an external fun, receive and a struct are refused, with their lines" do
      assert {:error, [%{line: 2, text: text}]} = eval("elixir", "x = 1\nf = &System.halt/0\nf.()")
      assert text =~ "A reference to a named function"
      assert refused("elixir", "&length/1") =~ "A reference to a named function"
      assert refused("elixir", "receive do\n  x -> x\nend") =~ "receive is not allowed"
      assert refused("elixir", "%File.Stream{}") =~ "A struct is not allowed"
      assert refused("elixir", "Map.put(%{}, :__struct__, File.Stream)") =~ "is not allowed"
      assert refused("elixir", "Map.keys(1..2)") =~ "gets no struct"
    end

    test "a call of the boids API gets only the world of the fork" do
      assert refused("elixir", ":boids.count(:x)") =~ "the script has no world yet"
    end
  end

  describe "the budgets" do
    test "a script that runs too long, or uses too much memory, stops" do
      assert {:error, [%{text: text}]} = Eval.evaluate("erlang", "F = fun L(N) -> L(N + 1) end, F(0).", time: 300)
      assert text == "The script took more than 0 seconds."
      assert {:error, [%{text: text}]} = Eval.evaluate("elixir", "Enum.to_list(1..100_000_000)")
      assert text == "The script used more than 32 MB of memory."
      assert {:error, [%{text: text}]} = eval("erlang", String.duplicate(" ", Eval.max_code() + 1) <> "1.")
      assert text =~ "bytes at most"
    end

    test "a loop in a rule stops its boid, and the other boids continue" do
      loop = "Loop = fun(_B, _N, _S) -> F = fun L(N) -> L(N + 1) end, F(0) end,"

      boids =
        "[#\{id => loop, pos => {10.0, 10.0}, rules => [{Loop, 1.0}]}, #\{id => good, pos => {50.0, 50.0}, vel => {5.0, 0.0}}]"

      scene = started("erlang", world(boids, loop))
      assert within(3000, fn -> view(scene).stops != [] end)
      assert view(scene).stops == ["The boid loop stopped: its step used more than 200000 reductions."]
      assert :boids.lookup(scene.space, :loop) == :error
      {:ok, %{pos: {x, _}}} = :boids.lookup(scene.space, :good)
      Process.sleep(300)
      assert {:ok, %{pos: {later, _}}} = :boids.lookup(scene.space, :good)
      assert later != x
    end

    test "a loop in the step of the game stops the game, and the page tells it" do
      scene =
        started("elixir", "%{box: {100, 100}, kinds: [%{name: :a}], boids: [],\n  step: fn _t, g -> g.missing end}")

      assert within(2000, fn -> view(scene).error != nil end)
      assert view(scene).error == "The game stopped: Line 2: key :missing not found in: %{}"

      step = "Step = fun(_T, G) -> F = fun L(N) -> L(N + 1) end, F(0) end,"
      scene = started("erlang", world("[]", step, ", step => Step"))
      assert within(3000, fn -> view(scene).error != nil end)
      assert view(scene).error == "The game stopped: its step used more than 2000000 reductions."
    end

    test "a step that takes more than its time stops: the warden stops its process" do
      {:ok, world} = :boids.start_world([])
      on_exit(fn -> if Process.alive?(world), do: :boids.stop_world(world) end)
      {warden, table} = Warden.start(:boids.space(world))
      # A process in a step that waits, and does no work.
      stuck = spawn(fn -> Process.sleep(:infinity) end)
      send(warden, {:watch, stuck, {:boid, :stuck, nil}, %{reductions: 200_000, time: 200, memory: 1}})
      :ets.insert(table, {{:step, stuck}, System.monotonic_time(:microsecond), 0})
      assert within(1000, fn -> not Process.alive?(stuck) end)

      assert within(1000, fn ->
               Warden.read(table).stops == ["The boid stuck stopped: its step took more than 200 ms."]
             end)
    end

    test "a fork has a limit of the names that it writes in its world, of its grids, and of the data of a boid" do
      fields =
        ~S|F = boids_field:new(boids_grid:from_rows(["..", ".."], #{}), [{0, 0}]),| <>
          "Step = fun(#\{world := W}, G) -> [boids:set_field(W, N, F) || N <- lists:seq(1, 40)], G end,"

      scene = started("erlang", world("[]", fields, ", step => Step"))
      assert within(2000, fn -> view(scene).error != nil end)
      assert view(scene).error == "The game stopped: Line 1: A fork has 32 fields at most (names)."

      grid =
        "Step = fun(#\{world := W}, G) -> boids:set_grid(W, g, boids_grid:from_rows([lists:duplicate(300, $.) || _ <- lists:seq(1, 300)], #\{})), G end,"

      scene = started("erlang", world("[]", grid, ", step => Step"))
      assert within(2000, fn -> view(scene).error != nil end)
      assert view(scene).error =~ "boids:set_grid/3 gets a grid of 65536 cells at most"

      data = "Big = fun(B) -> B#\{data := lists:seq(1, 20000)} end,"
      scene = started("erlang", world("[#\{id => big, pos => {5.0, 5.0}, act => Big}]", data))
      assert within(2000, fn -> view(scene).stops != [] end)
      assert view(scene).stops == ["The boid big stopped: its data has more than 10000 words."]

      assert refused("erlang", "binary:list_to_bin(lists:duplicate(300000, $a)).") =~ "1000000 bytes at most"

      assert refused("erlang", "binary_to_list(<< <<1:65536>> || _ <- lists:seq(1, 200) >>).") =~
               "1000000 bytes at most"
    end

    test "a bad spec gives a text, and starts no world" do
      assert {_pid, {:error, text}} =
               start("erlang", ~S"#{box => {100, 100}, kinds => [#{name => a}], boids => [], fields => #{f => 1}}.")

      assert text == "The spec of the fork: a grid, a field or an obstacle is not good for the library."
      assert {_pid, {:error, text}} = start("erlang", ~S"#{box => {10, 100}}.")
      assert text =~ "box => {Width, Height}, each from 40 to 400"
      assert {_pid, {:error, text}} = start("elixir", "42")
      assert text == "The script gives 42, and not the map of a fork."
    end

    test "a fork has a limit of boids" do
      boids = "[#\{pos => {1.0, 1.0}} || _ <- lists:seq(1, 121)]"
      assert {_pid, {:error, text}} = start("erlang", world(boids))
      assert text == "A boid of the spec did not start: a fork has 120 boids at most."
    end
  end

  describe "the setting and the end of a session" do
    test "with the setting off, the server refuses code, in the scene and in the socket" do
      System.put_env("BOIDS_FORKS", "off")
      refute Fork.on?()
      assert {_pid, {:error, text}} = start("erlang", world("[]"))
      assert text =~ "Code forks run only where the VM is your own: open the fork on https://sntran.github.io/boids/"

      {[], state} = Socket.websocket_init("playground")
      message = IO.iodata_to_binary(:json.encode(%{scene: %{code: world("[]"), language: "erlang"}}))
      assert {[{:text, reply}], %{scene: nil}} = Socket.websocket_handle({:text, message}, state)

      assert %{"error" => "Code forks run only where the VM is your own" <> _} =
               :json.decode(IO.iodata_to_binary(reply))

      # The button Fork goes to the same fork on GitHub Pages.
      assert Fork.address("hedge-run") == "https://sntran.github.io/boids/#/examples/playground?fork=hedge-run"
      System.put_env("BOIDS_FORKS", "code")
      assert Fork.address("hedge-run") == "/examples/playground?fork=hedge-run"
    end

    test "with no setting, forks run only in a VM in a browser" do
      System.delete_env("BOIDS_FORKS")
      refute Fork.on?()
      System.put_env("BEAM_HOST", "browser")
      on_exit(fn -> System.delete_env("BEAM_HOST") end)
      assert Fork.on?()
    end

    test "at the end of a session, all its processes stop" do
      step = "Step = fun(#\{world := W}, G) -> boids:add(W, #\{pos => {1.0, 1.0}}), G end,"
      {visitor, {:ok, scene}} = start("erlang", world("[#\{pos => {5.0, 5.0}}]", step, ", step => Step"))
      Process.sleep(300)
      boids = for %{pid: pid} <- :boids.snapshot(scene.space), do: pid
      processes = [scene.space.owner, scene.session.warden, scene.director | boids]
      assert length(boids) >= 3 and Enum.all?(processes, &Process.alive?/1)
      Process.exit(visitor, :kill)
      assert within(3000, fn -> not Enum.any?(processes, &Process.alive?/1) end)
    end
  end

  describe "the gestures and the motion" do
    alias BoidsExamples.Fork.Sense

    # A fork with sense: a boid keeps the values of Seen in its data, and
    # the game keeps the values and all the events of the ticks.
    @sense_erlang ~S"""
    Keep = fun(#{sense := S}, B) -> B#{data := #{kind => a, sense => S}} end,
    Log = fun(#{sense := S, events := E}, G) -> G#{sense => S, events => maps:get(events, G) ++ E} end,
    #{box => {100, 50}, kinds => [#{name => a}],
      sense => #{use => #{tilt => <<"move">>, tap => [<<"a dot">>, <<"two dots">>], press => false}},
      boids => [#{id => one, pos => {50.0, 25.0}, decide => Keep}],
      game => #{events => []}, step => Log}.
    """

    @sense_elixir ~S"""
    keep = fn %{sense: s}, b -> %{b | data: %{kind: :a, sense: s}} end
    log = fn %{sense: s, events: e}, g -> %{g | events: g.events ++ e} |> Map.put(:sense, s) end

    %{
      box: {100, 50},
      kinds: [%{name: :a}],
      sense: %{use: %{tilt: "move", tap: ["a dot", "two dots"], press: false}},
      boids: [%{id: :one, pos: {50.0, 25.0}, decide: keep}],
      game: %{events: []},
      step: log
    }
    """

    defp game(scene) do
      [{:game, game}] = :ets.lookup(scene.session.table, :game)
      game
    end

    for {language, code} <- [{"erlang", @sense_erlang}, {"elixir", @sense_elixir}] do
      @code code
      test "a fork with sense gets the values and the events in Tick, and the values in Seen, in #{language}" do
        scene = started(unquote(language), @code)
        header = Scene.header(scene)
        assert %{use: %{tilt: "move", tap: ["a dot", "two dots"], press: false}, motion: true} = header.sense
        assert is_binary(IO.iodata_to_binary(:json.encode(header)))

        # Before the first message: the values at rest.
        assert within(2000, fn -> Map.has_key?(game(scene), :sense) end)
        assert game(scene).sense == %{tilt: %{x: 0.0, y: 0.0, from: :mouse}, device: :computer, motion: :wait}

        # The message as the socket gives it: JSON, decoded with
        # :json.decode/1. A key gives a press with no point (null).
        message =
          :json.decode(~S"""
          {"sense": {"tilt": [0.5, -0.25, "motion"], "device": "phone", "motion": "on"},
           "events": [{"kind": "tap", "count": 2, "point": [40.5, 10], "side": "left"},
                      {"kind": "press", "down": true, "side": "right", "point": null, "id": "key"}]}
          """)

        [tap, _press] = message["events"]
        Fork.input(scene, message)
        tilt = %{x: 0.5, y: -0.25, from: :motion}

        assert within(2000, fn -> game(scene).events != [] end)
        assert game(scene).sense == %{tilt: tilt, device: :phone, motion: :on}

        assert within(2000, fn ->
                 match?({:ok, %{data: %{sense: %{tilt: ^tilt, device: :phone}}}}, :boids.lookup(scene.space, :one))
               end)

        # Each event comes in one tick only, oldest first.
        Process.sleep(300)

        assert game(scene).events == [
                 %{kind: :tap, count: 2, point: {40.5, 10.0}, side: :left},
                 %{kind: :press, down: true, side: :right, point: :undefined, id: :key}
               ]

        Fork.input(scene, %{"events" => [%{tap | "count" => 1}]})
        assert within(2000, fn -> length(game(scene).events) == 3 end)
        Process.sleep(300)
        assert length(game(scene).events) == 3 and List.last(game(scene).events).count == 1
      end
    end

    test "the server refuses or clamps each bad part of a message of the page" do
      {:ok, sense} = Sense.spec(%{use: %{tilt: "move", aim: "aim", sticks: false, tap: "fire"}}, [])
      box = {100, 50}
      before = Sense.defaults(sense, box)
      values = fn message -> Sense.values(message, before, sense, box) end
      events = fn list -> Sense.events(list, sense, box) end

      # Good values.
      good = %{"tilt" => [0.5, 0.5, "keys"], "aim" => [10, 20], "sticks" => [[1, 0, true], [0, 0, false]]}
      assert %{tilt: %{x: 0.5, y: 0.5, from: :keys}, aim: {10.0, 20.0}} = values.(good)
      # A number out of its range, or a large integer: clamped.
      assert values.(%{"tilt" => [5, -1.0e300, nil]}).tilt == %{x: 1.0, y: -1.0, from: :mouse}
      # A tilt with no input yet: JSON null, as the socket gives it.
      assert values.(%{"tilt" => [0.25, 0, :null]}).tilt == %{x: 0.25, y: 0.0, from: :mouse}
      assert values.(%{"tilt" => [10 ** 40, 0, "keys"]}).tilt.x == 1.0
      # A point out of the box: clamped. A stick longer than 1: length 1.
      assert values.(%{"aim" => [-20, 900]}).aim == {0.0, 50.0}
      assert %{x: x, y: y} = values.(%{"sticks" => [[1, 1, true], [0, 0, false]]}).sticks.left
      assert_in_delta x * x + y * y, 1.0, 1.0e-9
      # An input that the fork does not use, and a key that is not an input.
      assert values.(%{"heading" => 2.0, "face" => "down", "pointer" => [1, 2], "x" => 1}) == before
      # A text in place of a number, or a text that is not in the list: no change.
      assert values.(%{"tilt" => ["0.5", 0, "keys"]}) == before
      assert values.(%{"tilt" => [0.5, 0, "laser"], "device" => "watch", "motion" => "maybe"}) == before
      assert values.(%{"aim" => [1], "sticks" => [[0, 0, "yes"], [0, 0, false]]}) == before
      # A message that is not a map.
      assert values.([1, 2]) == before and values.("tilt") == before

      tap = %{"kind" => "tap", "count" => 1, "point" => [10, 10], "side" => "right"}
      assert events.([tap]) == [%{kind: :tap, count: 1, point: {10.0, 10.0}, side: :right}]
      # The always events: motion and calibrate.
      assert [%{kind: :motion, state: :denied}, %{kind: :calibrate}] =
               events.([%{"kind" => "motion", "state" => "denied"}, %{"kind" => "calibrate"}])

      # At most 16 events in a message.
      assert length(events.(List.duplicate(tap, 40))) == 16
      # A count out of its range, and a point out of the box: clamped.
      assert [%{count: 10, point: {100.0, +0.0}}] = events.([%{tap | "count" => 99, "point" => [500, -3]}])
      # A bad field, a field that is not there, or a text that is not in the list: the event is dropped.
      assert events.([%{tap | "count" => "two"}, Map.delete(tap, "side"), %{tap | "side" => "middle"}]) == []
      # An event of an input that the fork does not use, of no input, or with no kind.
      pinch = %{"kind" => "pinch", "phase" => "move", "scale" => 1.1, "change" => 1.1, "point" => nil}
      assert events.([pinch, %{tap | "kind" => "explode"}, Map.delete(tap, "kind"), "tap", 3]) == []
      # Events that are not a list.
      assert events.(%{"0" => tap}) == [] and events.(nil) == []
    end

    test "a message with a number that is not finite is not JSON, and the server drops it" do
      {[], state} = Socket.websocket_init("playground")
      start = IO.iodata_to_binary(:json.encode(%{scene: %{code: @sense_erlang, language: "erlang"}}))
      assert {[{:text, reply}], %{scene: scene} = state} = Socket.websocket_handle({:text, start}, state)
      # The fork starts: a reply with "wait" or "error" tells why not.
      reply = IO.iodata_to_binary(reply)
      assert %{"start" => _} = :json.decode(reply), reply

      # The test process is the visitor: when it stops, the guard of the
      # scene stops the world, maybe at the same time as this call.
      on_exit(fn ->
        try do
          :boids.stop_world(scene.space)
        catch
          :exit, _ -> :ok
        end
      end)

      [{:sense, before}] = :ets.lookup(scene.session.table, :sense)

      for text <- [~s({"sense": {"tilt": [1e999, 0, "keys"]}}), ~s({"sense": {"tilt": [NaN, 0, "keys"]}})] do
        assert {[], ^state} = Socket.websocket_handle({:text, text}, state)
      end

      assert [{:sense, ^before}] = :ets.lookup(scene.session.table, :sense)
      good = ~s({"sense": {"tilt": [0.25, 0, "keys"]}})
      assert {[], ^state} = Socket.websocket_handle({:text, good}, state)
      assert [{:sense, %{tilt: %{x: 0.25}}}] = :ets.lookup(scene.session.table, :sense)
    end

    test "a bad key sense gives a text, and a fork with no sense gets no values and no events" do
      bad = [
        {~S|#{use => #{laser => <<"fire">>}}|, "use has inputs"},
        {~S|#{use => #{tap => 3}}|, "use has inputs"},
        {~S|#{use => []}|, "sense is"},
        {~S|#{use => [tilt], motion => 1}|, "motion in sense is true or false."},
        {~S|#{use => [spin], spin => #{center => nobody}}|, "center in sense is a point"},
        {~S|#{use => [sticks], sticks => #{from => {1, 2, 3}}}|, "from in sense is a point"},
        {~S|#{use => [shake], codes => #{shake => [<<"Key B">>]}}|, "codes in sense"},
        {~S|#{use => [shake], other => 1}|, "sense has no key other"},
        {"tilt", "sense is"}
      ]

      for {sense, text} <- bad do
        assert {_pid, {:error, error}} = start("erlang", world("[]", "", ", sense => #{sense}"))
        assert error =~ text, sense
      end

      sense =
        ~S|#{use => [spin, sticks], spin => #{center => a}, sticks => #{from => {5, 6}}, codes => #{press => #{left => [], right => [<<"KeyM">>]}}, motion => false}|

      scene = started("erlang", world("[]", "", ", sense => #{sense}"))

      assert Scene.header(scene).sense == %{
               use: %{spin: :null, sticks: :null},
               motion: false,
               spin: %{center: %{kind: "a"}},
               sticks: %{from: %{point: [5, 6]}},
               codes: %{press: %{left: [], right: ["KeyM"]}}
             }

      assert [{:sense, %{spin: +0.0, motion: :off, device: :computer}}] = :ets.lookup(scene.session.table, :sense)

      step = "Step = fun(#\{sense := S, events := E}, G) -> G#\{seen => {S, E}} end,"
      scene = started("erlang", world("[]", step, ", step => Step"))
      refute Map.has_key?(Scene.header(scene), :sense)
      Fork.input(scene, %{"sense" => %{"tilt" => [1, 1, "keys"]}, "events" => [%{"kind" => "calibrate"}]})
      Process.sleep(300)
      assert game(scene).seen == {%{}, []}
    end
  end

  describe "the grids on the page" do
    defp rows(scene), do: for(grid <- Scene.header(scene).grids, do: {grid.shape, grid[:offset], grid.rows})

    test "a grid of hexagons goes to the page with its blocked cells and its costs, in Erlang" do
      code = ~S"""
      Hexes = boids_grid:set_cost(boids_grid:from_rows(["..#", "#.."], #{shape => {hex, pointy, odd}, cell_size => 6.0}), [{1, 1}], 4),
      Squares = boids_grid:from_rows(["#."], #{}),
      Open = fun(#{world := W, time := T}, G) when T > 0.3 ->
                     boids:set_grid(W, hexes, boids_grid:set_cost(Hexes, [{2, 1}], 9.5)), G;
                (_T, G) -> G
             end,
      #{box => {60, 40}, kinds => [#{name => a}], boids => [],
        grids => #{hexes => Hexes, squares => Squares, hidden => Squares},
        draw => #{hexes => rock, hidden => none}, step => Open}.
      """

      scene = started("erlang", code)
      header = Scene.header(scene)
      assert is_binary(IO.iodata_to_binary(:json.encode(header)))
      # The rows of the text: the top row first.
      assert rows(scene) == [{"pointy", "odd", ["#4.", "..#"]}, {"square", nil, ["#."]}]
      assert [%{color: "rock", cell: 6.0, origin: [+0.0, +0.0]}, %{color: "leaf", cell: 1.0}] = header.grids

      # No change: no grids in a moment. The step changes the grid: the
      # next moment has the new grids, one time.
      refute Map.has_key?(Fork.more(scene, 4), :h)

      grids =
        Enum.find_value(1..150, fn _ ->
          case Fork.more(scene, 3) do
            %{h: %{grids: grids}} -> grids
            _ -> Process.sleep(20) && nil
          end
        end)

      assert [%{rows: ["#49", "..#"], color: "rock"}, %{rows: ["#."]}] = grids
      refute Map.has_key?(Fork.more(scene, 4), :h)
    end

    test "a grid of flat hexagons goes to the page, in Elixir" do
      code = ~S"""
      hexes = :boids_grid.from_rows([".#.", "..."], %{shape: {:hex, :flat, :even}, cell_size: 5.0, origin: {2, 3}})
      %{box: {60, 40}, kinds: [%{name: :a}], boids: [], grids: %{hexes: hexes}}
      """

      scene = started("elixir", code)
      assert rows(scene) == [{"flat", "even", ["...", ".#."]}]
      assert [%{origin: [2.0, 3.0], color: "leaf"}] = Scene.header(scene).grids

      assert {_pid, {:error, text}} =
               start(
                 "elixir",
                 String.replace(code, "grids: %{hexes: hexes}", "grids: %{hexes: hexes}, draw: %{hexes: :pink}")
               )

      assert text =~ "draw is"
    end
  end

  describe "the colors of a grid, and the obstacles with a terrain" do
    test "a terrain with a color of the page for its data shows in that color" do
      code = ~S"""
      water = %{blocked: true, data: :cool}
      mud = %{speed: 0.5, data: :rock}
      land = :boids_grid.from_rows(["~.s", "#~."], %{cell_size: 5.0, terrains: %{?~ => water, ?s => mud}})
      plain = :boids_grid.from_rows(["#."], %{})
      %{box: {60, 40}, kinds: [%{name: :a}], boids: [], grids: %{land: land, plain: plain}}
      """

      scene = started("elixir", code)
      header = Scene.header(scene)
      assert is_binary(IO.iodata_to_binary(:json.encode(header)))
      assert [%{paints: paints, rows: rows}, plain] = header.grids
      assert Enum.sort(paints) == ["cool", "rock"]
      # The color N is the letter N: a capital letter for a blocked cell,
      # and a small letter for an open cell. The top row is first.
      cool = <<?A + Enum.find_index(paints, &(&1 == "cool"))>>
      rock = <<?a + Enum.find_index(paints, &(&1 == "rock"))>>
      assert rows == ["#" <> cool <> ".", cool <> "." <> rock]
      # A grid with no color in its terrains has no paints.
      assert plain.rows == ["#."] and not Map.has_key?(plain, :paints)
    end

    test "an obstacle has a terrain in the spec, and a step of the game sets one" do
      code = ~S"""
      door = fn
        %{world: world, time: time}, game when time > 0.3 ->
          :boids.set_obstacle(world, :door, {50, 20}, 3.0, %{blocked: true, opacity: 0.5})
          game

        _tick, game ->
          game
      end

      %{
        box: {100, 40},
        kinds: [%{name: :a}],
        boids: [],
        obstacles: [{20, 20, 4, %{speed: 0.5}}, {80, 20, 2}],
        step: door
      }
      """

      scene = started("elixir", code)

      assert [%{pos: {20, 20}, radius: 4, terrain: %{blocked: false, speed: 0.5}}, %{pos: {80, 20}, radius: 2} = plain] =
               :boids.obstacles(scene.space)

      refute Map.has_key?(plain, :terrain)
      assert Scene.header(scene).rocks == [[20, 20, 4], [80, 20, 2]]

      assert within(2000, fn ->
               Enum.any?(:boids.obstacles(scene.space), &match?(%{id: :door, terrain: %{opacity: 0.5}}, &1))
             end)

      assert view(scene).error == nil

      assert {_pid, {:error, text}} = start("elixir", String.replace(code, "{80, 20, 2}", "{80, 20, 2, :rock}"))
      assert text == "The spec of the fork: obstacles is [{X, Y, Radius}] or [{X, Y, Radius, Terrain}], 64 at most."
    end
  end

  describe "the forks of the games" do
    @forks for game <- Game.all(), Fork.scripts(game), do: game

    test "Hedge Run, Swoop Wing and Night Fold have a fork, with a script in Erlang and in Elixir" do
      assert ["hedge-run", "swoop-wing", "night-fold"] -- Enum.map(@forks, & &1.info().slug) == []

      for slug <- ["hedge-run", "swoop-wing", "night-fold"] do
        assert %{"erlang" => erlang, "elixir" => elixir} = Fork.scripts(Game.find(slug))
        assert erlang =~ "%%" and elixir =~ "#"
      end
    end

    for game <- @forks, language <- ["erlang", "elixir"] do
      @game game
      @language language
      test "the fork of #{game.info().title} in #{language} starts, moves and stops" do
        scene = started(@language, Fork.scripts(@game)[@language])
        header = Scene.header(scene)
        assert is_binary(IO.iodata_to_binary(:json.encode(header)))
        first = Map.new(:boids.snapshot(scene.space), &{&1.id, &1.pos})
        Fork.input(scene, %{"keys" => ["right", "up"]})
        Process.sleep(2000)
        later = :boids.snapshot(scene.space)
        moved = Enum.count(later, fn %{id: id, pos: pos} -> first[id] && :boids_vec.dist(pos, first[id]) > 1.0 end)
        assert moved >= 1
        moment = Scene.frame(scene, 40)
        assert is_binary(IO.iodata_to_binary(:json.encode(moment)))
        assert moment.x.stops == [] and moment.x.error == :null
        assert moment.r != [] and is_binary(moment.x.message)
      end
    end

    test "an edit of a weight changes the boids: the warden of Hedge Run with follow 0 does not patrol" do
      for {language, from, to} <- [
            {"erlang", "(patrol, K) -> {[{follow, 4.0,", "(patrol, K) -> {[{follow, 0.0,"},
            {"elixir", ":patrol, k ->\n    {[{:follow, 4.0,", ":patrol, k ->\n    {[{:follow, 0.0,"}
          ] do
        code = Fork.scripts(Game.find("hedge-run"))[language]
        assert code =~ from

        [walks, still] =
          for code <- [code, String.replace(code, from, to)] do
            scene = started(language, code)
            {:ok, %{pos: start}} = :boids.lookup(scene.space, {:cat, :warden})
            Process.sleep(1500)
            {:ok, %{pos: later}} = :boids.lookup(scene.space, {:cat, :warden})
            :boids.stop_world(scene.space)
            :boids_vec.dist(start, later)
          end

        # In 1.5 seconds at its speed of 9, the warden goes about 13.
        assert walks > 8.0 and still < 1.0, "#{language}: #{walks} and #{still}"
      end
    end
  end
end
