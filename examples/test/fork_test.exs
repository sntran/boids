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
