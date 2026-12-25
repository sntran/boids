defmodule BoidsExamples.NotebookTest do
  # The notebooks: the cells and their variables (in Elixir and in
  # Erlang), the world of a page (boids:start_world/1), Mix.install, the
  # errors, the button Reset, the pages, and the notebook of Penguin Trek
  # from its first cell to its last.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Notebook, Socket}
  alias BoidsExamples.Fork.Eval
  import ExUnit.CaptureIO, only: [with_io: 2]

  @slug "penguin-trek-1"
  @two "penguin-trek-2"
  @three "penguin-trek-3"
  @four "penguin-trek-4"
  @five "penguin-trek-5"
  @six "penguin-trek-6"
  @seven "penguin-trek-7"
  @eight "penguin-trek-8"
  @nine "penguin-trek-9"
  @ten "penguin-trek-10"
  @eleven "penguin-trek-11"
  @twelve "penguin-trek-12"

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  # The socket of a page: this test process is the visitor. The world of
  # the page stops at the end of the test.
  defp page do
    {[], state} = Socket.websocket_init("notebook")
    state
  end

  defp stop(state) do
    {[{:text, _}], state} = Socket.websocket_handle({:text, ~s({"reset": true})}, state)
    state
  end

  # Run a cell: the replies of the socket (a header "start" first, when
  # the cell started a world), and the new state.
  defp run(state, index, code, slug \\ @slug, order \\ nil) do
    cell = %{notebook: slug, index: index, code: code}
    cell = if order, do: Map.put(cell, :order, order), else: cell
    message = IO.iodata_to_binary(:json.encode(%{cell: cell}))
    {frames, state} = Socket.websocket_handle({:text, message}, state)
    {for({:text, text} <- frames, do: :json.decode(IO.iodata_to_binary(text))), state}
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  # The value of a cell that ran, as a text.
  defp value(state, index, code, slug \\ @slug, order \\ nil) do
    {replies, state} = run(state, index, code, slug, order)
    assert %{"cell" => %{"index" => ^index, "ok" => true, "value" => value}} = List.last(replies), inspect(replies)
    {value, state}
  end

  # The first error of a cell.
  defp error(state, index, code, slug \\ @slug, order \\ nil) do
    {replies, state} = run(state, index, code, slug, order)
    assert [%{"cell" => %{"ok" => false, "errors" => [%{"text" => text} | _]}}] = replies, inspect(replies)
    {text, state}
  end

  describe "the variables of the cells" do
    test "a cell gets the variables of the nearest cell above it that ran" do
      state = page()
      {"2", state} = value(state, 0, "x = 1\ny = x + 1")
      {"12", state} = value(state, 1, "x = 10\nx + y")
      # Cell 2 gets the variables after cell 1.
      {"10", state} = value(state, 2, "x")
      # Cell 1 again gets the variables after cell 0, not after cell 2.
      {"1", state} = value(state, 1, "x")
      # A cell with an error keeps no variables, also not those of its run
      # before: cell 3 gets the variables of cell 1.
      {text, state} = error(state, 2, "z = 5\nz + :a")
      assert text =~ "ArithmeticError" or text =~ "bad argument"
      {"1", state} = value(state, 3, "x")
      {text, _state} = error(state, 4, "z")
      assert text == ~s(undefined variable "z")
    end

    test "a cell gets more than 20 variables" do
      state = page()
      {"30", state} = value(state, 0, Enum.map_join(1..30, "\n", &"v#{&1} = #{&1}"))
      {"465", _state} = value(state, 1, Enum.map_join(1..30, " + ", &"v#{&1}"))
    end

    test "the variables that a cell changes go to the cells below it that ran, not to the cells above it" do
      state = page()
      {"1", state} = value(state, 0, "a = 1")
      {"2", state} = value(state, 1, "b = 2")
      {"3", state} = value(state, 2, "a + b")
      # Cell 0 again, with a new a: cell 2 gets it, and cell 1 does not run again.
      {"10", state} = value(state, 0, "a = 10")
      {"12", state} = value(state, 2, "a + b")
      # Cell 1 does not set b any more: cell 2 gets the variables of cell 1, with no b.
      {"10", state} = value(state, 1, "a")
      {text, state} = error(state, 2, "b")
      assert text == ~s(undefined variable "b")
      # A cell above does not see the variables of the cells below it.
      {text, _state} = error(state, 0, "b")
      assert text == ~s(undefined variable "b")
    end

    test "in Erlang, a cell gets the bindings of the cells before it" do
      session = %{world: nil}
      none = {fn _request, acc -> {:no, acc} end, nil}

      assert {{:ok, 3, [{:X, 1}, {:Y, 3}]}, "", nil} =
               Eval.evaluate_cell("erlang", "X = 1, Y = X + 2.", [], session, none)

      assert {{:ok, 4, [{:X, 1}, {:Y, 3}]}, "", nil} =
               Eval.evaluate_cell("erlang", "X + Y.", [X: 1, Y: 3], session, none)

      # As in the shell of Erlang, a variable is bound one time.
      assert {{:error, [%{text: text}]}, "", nil} = Eval.evaluate_cell("erlang", "X = 2.", [X: 1], session, none)
      assert text =~ "no match"
      assert {{:error, [%{text: text}]}, "", nil} = Eval.evaluate_cell("erlang", "Q + 1.", [], session, none)
      assert text =~ "unbound"
    end

    test "a cell of one list gives the list" do
      state = page()
      {"[1, 2]", state} = value(state, 0, "[\n  1,\n  2\n]")
      {"[3]", _state} = value(state, 1, "x = 3\n[x]")
    end

    test "an empty cell, a cell that does not parse, and a cell that is too slow give a text" do
      state = page()
      {"The cell is empty.", state} = error(state, 0, "  ")
      {text, state} = error(state, 0, "1 +")
      assert text == "syntax error before: the end of the code"
      {text, _state} = error(state, 0, "Enum.reduce(1..100_000_000_000, 0, fn n, sum -> n + sum end)")
      assert text == "The cell took more than 5 seconds."
    end
  end

  describe "the cells of the reader, and the stale cells" do
    test "a cell has a number and the order of the cells: a cell that the reader adds gets the variables above it" do
      state = page()
      {"1", state} = value(state, 0, "a = 1", @slug, [0, 1])
      {"2", state} = value(state, 1, "b = a + 1", @slug, [0, 1])
      # Cell 7 of the reader is between cells 0 and 1: it does not see b.
      {text, state} = error(state, 7, "b", @slug, [0, 7, 1])
      assert text == ~s(undefined variable "b")
      {"10", state} = value(state, 7, "a = 10", @slug, [0, 7, 1])
      # Cell 1 is below cell 7 now: it gets a = 10.
      {"11", _state} = value(state, 1, "b = a + 1", @slug, [0, 7, 1])
    end

    test "a bad order gives a text" do
      state = page()

      for order <- [[1, 2], [0, 0], [0, -1], "0", Enum.to_list(0..200)] do
        {text, _state} = error(state, 0, "1", @slug, order)
        assert text =~ "order is the numbers of the cells", inspect(order)
      end
    end

    test "the cells below that use a changed variable are stale, also through a stale cell" do
      state = page()
      {_, state} = value(state, 0, "speed = 6")
      {_, state} = value(state, 1, "double = speed * 2")
      {_, state} = value(state, 2, "other = 1")
      {_, state} = value(state, 3, "double + other")
      {_, state} = value(state, 4, "other")
      # A new speed: cell 1 uses speed, and cell 3 uses double of cell 1.
      {replies, state} = run(state, 0, "speed = 12")
      assert %{"cell" => %{"ok" => true, "stale" => [1, 3]}} = List.last(replies)
      # The same speed again: nothing changed.
      {replies, state} = run(state, 0, "speed = 12")
      assert %{"cell" => %{"stale" => []}} = List.last(replies)
      # A new other: cells 3 and 4.
      {replies, _state} = run(state, 2, "other = 2")
      assert %{"cell" => %{"stale" => [3, 4]}} = List.last(replies)
    end

    test "the variables that a cell reads before it sets them, in Elixir and in Erlang" do
      reads = fn code -> "elixir" |> Eval.names(code) |> Enum.sort() end
      # = sets a variable for the lines after it.
      assert reads.("y = x + 1\nf = fn z -> z + w end\nf.(y)") == [:w, :x]
      # A pin reads a variable; a clause sets variables only for its body.
      assert reads.("case a do\n  {^b, c} when c > d -> c\n  _ -> c\nend") == [:a, :b, :c, :d]
      # A generator sets its variable; a variable set in a form stays in it.
      assert reads.("for n <- list, do: n * k") == [:k, :list]
      assert reads.("if t do\n  u = 1\nend\nu") == [:t, :u]
      # The text of a string, a module attribute, and a map key.
      assert reads.(~S|"#{p} #{q.key}"|) == [:p, :q]
      assert Eval.names("erlang", "Y = X + 1, F = fun(Z) -> Z end.") == MapSet.new([:X, :Y, :F, :Z])
      assert Eval.names("elixir", "1 +") == MapSet.new() and Eval.names("erlang", "\"") == MapSet.new()
    end

    test "a cell that sets a variable before it reads it is not stale when the variable changes above" do
      state = page()
      {_, state} = value(state, 0, "me = 1")
      {_, state} = value(state, 1, "me = 2\nme + 1")
      {_, state} = value(state, 2, "me * 10")
      # The new me goes to the cells below (the last run wins): cell 2
      # reads it, and cell 1 sets it before it reads it.
      {replies, _state} = run(state, 0, "me = 5")
      assert %{"cell" => %{"stale" => [2]}} = List.last(replies)
    end
  end

  describe "free cells, in the VM of the browser" do
    setup do
      before = System.get_env("BEAM_HOST")
      on_exit(fn -> if before, do: System.put_env("BEAM_HOST", before), else: System.delete_env("BEAM_HOST") end)
    end

    @free [
      {"a module", "defmodule NotebookFree do\n  def twice(x), do: x * 2\nend\nNotebookFree.twice(21)", "42"},
      {"a process and a message", "me = self()\nspawn(fn -> send(me, :hello) end)\nreceive do\n  m -> m\nend",
       ":hello"},
      {"an atom from a text", ~S|String.to_atom("notebook_free")|, ":notebook_free"},
      {"a struct", "%URI{host: \"example.com\"}.host", ~S|"example.com"|},
      {"require and a named function", "require Integer\nEnum.map([1, 2], &Integer.to_string/1)", ~S|["1", "2"]|}
    ]

    test "a free cell can do what the allowlist refuses, and on a computer the text tells where it can" do
      for {what, code, value} <- @free do
        System.put_env("BEAM_HOST", "browser")
        {^value, _state} = value(page(), 0, code)
        System.delete_env("BEAM_HOST")
        {text, _state} = error(page(), 0, code)
        assert text =~ "in the VM of your browser, a notebook has no such limit", what <> ": " <> text
      end
    end

    test "a free cell keeps the budget, and the world of the page" do
      System.put_env("BEAM_HOST", "browser")
      state = page()
      {text, state} = error(state, 0, "Enum.reduce(1..100_000_000_000, 0, fn n, sum -> n + sum end)")
      assert text == "The cell took more than 5 seconds."

      {replies, state} = run(state, 0, "{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}})")
      assert [%{"start" => _}, %{"cell" => %{"ok" => true}}] = replies

      {_, state} =
        value(
          state,
          1,
          ":boids.add(world, %{id: :one, pos: {10.0, 10.0}, rules: [{fn _b, _n, _s -> {1.0, 0.0} end, 1.0}]})"
        )

      assert within(2000, fn -> elem(value(state, 2, ":boids.count(world)"), 0) == "1" end)

      # A process of the cell has no session: its calls of the world run
      # directly, as in the code of a module.
      assert {"1", state} = value(state, 3, "Task.async(fn -> :boids.count(world) end) |> Task.await()")

      # The game of the world goes as with the allowlist.
      {":ok", state} =
        value(state, 4, ~S|Notebook.game(world, %{}, fn _tick, game -> Map.put(game, :message, "Free") end)|)

      assert within(2000, fn -> BoidsExamples.Fork.Warden.read(state.scene.session.table).message == "Free" end)
      stop(state)
    end

    test "the page tells when the cells are free" do
      System.put_env("BEAM_HOST", "browser")
      assert Notebook.page(@slug) =~ ~s(data-on="true" data-free="true")
      System.delete_env("BEAM_HOST")
      assert Notebook.page(@slug) =~ ~s(data-on="true" data-free="false")
      assert Notebook.page("nothing") == nil
    end
  end

  describe "the text that a cell writes" do
    test "IO.puts, IO.inspect and io:format go to the output of the cell, before its value" do
      {replies, _state} = run(page(), 0, "IO.puts(\"one\")\nIO.inspect([2], label: \"two\")\n3")
      assert %{"cell" => %{"ok" => true, "output" => "one\ntwo: [2]\n", "value" => "3"}} = List.last(replies)

      # In Erlang, and before an error.
      none = {fn _request, acc -> {:no, acc} end, nil}

      assert {{:error, _}, "ok\n", nil} =
               Eval.evaluate_cell("erlang", "io:format(\"~p~n\", [ok]), X = 1, X + a.", [], %{world: nil}, none)
    end

    test "a device is a process: the code cannot name one" do
      {text, _state} = error(page(), 0, "IO.puts(:stderr, \"x\")")
      assert text =~ "IO.puts/2 is not allowed"
    end

    test "the output keeps the first 64 KB" do
      line = String.duplicate("x", 99)
      {replies, _state} = run(page(), 0, "for _ <- 1..2000, do: IO.puts(\"#{line}\")\n:ok")
      assert %{"cell" => %{"output" => output}} = List.last(replies)
      assert byte_size(output) <= 64 * 1024 + 4 and String.ends_with?(output, "...\n")
    end
  end

  describe "the world of a page" do
    test "boids:start_world/1 starts the world, the page gets its header, and a second call replaces it" do
      state = page()

      {[start, %{"cell" => cell}], state} =
        run(state, 0, "{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}})")

      assert %{"start" => %{"box" => [160, 90], "kinds" => [%{"name" => "penguins"}]}} = start
      assert %{"ok" => true, "value" => "{:ok, #PID<" <> _} = cell
      first = state.scene

      {"{:ok, :pingu}", state} =
        value(state, 1, "{:ok, pingu} = :boids.add(world, %{id: :pingu, group: :penguins, pos: {80, 45}, rules: []})")

      {"1", state} = value(state, 2, ":boids.count(world)")
      {":ok", state} = value(state, 3, ":boids.update(world, pingu, %{max_speed: 2.0})")
      {"2.0", state} = value(state, 4, "{:ok, options} = :boids.boid(world, pingu)\noptions.max_speed")

      # A second world: the first one stops, and the page gets a new header.
      {[%{"start" => _}, %{"cell" => %{"ok" => true}}], state} =
        run(
          state,
          5,
          "{:ok, world} = :boids.start_world(bounds: {{0, 0}, {100, 100}}, wrap: true)\n:boids.count(world)"
        )

      refute Process.alive?(first.session.server)
      assert state.scene != first
      _ = stop(state)
    end

    test "a world needs good bounds, and a call to the world before it gives a text" do
      state = page()
      {text, state} = error(state, 0, ":boids.count(:nothing)")
      assert text =~ "the notebook has no world yet: run the cell with boids:start_world/1 first"

      for options <- ["bounds: {{0, 0}, {1000, 90}}", "bounds: {{0, 0}, {160, 90}}, wrap: 1", "seed: 1", "[1, 2]"] do
        {text, _state} = error(state, 0, ":boids.start_world(#{options})")
        assert text =~ "In a notebook, boids:start_world/1 takes bounds", options
      end

      # The world of a page only: no other world, no other process.
      {[_start, _cell], state} = run(state, 0, "{:ok, world} = :boids.start_world(bounds: {{0, 0}, {80, 80}})")
      {text, state} = error(state, 1, ":boids.count(self())")
      assert text =~ "gets only the world of this notebook"
      _ = stop(state)
    end

    test "the texts of the allowlist tell of a notebook, not of a fork" do
      state = page()
      {text, state} = error(state, 0, ~S|File.read!("/etc/passwd")|)
      assert text =~ "is not allowed in a notebook. A notebook has no file, no network and no code."
      {text, _state} = error(state, 0, "spawn(fn -> 1 end)")
      refute text =~ "fork"
    end

    test "Reset stops the world and clears the variables" do
      state = page()
      {[_start, _cell], state} = run(state, 0, "{:ok, world} = :boids.start_world(bounds: {{0, 0}, {80, 80}})")
      server = state.scene.session.server
      assert {[{:text, text}], state} = Socket.websocket_handle({:text, ~s({"reset": true})}, state)
      assert :json.decode(IO.iodata_to_binary(text)) == %{"reset" => true}
      assert state.scene == nil and state.notebook.bindings == %{}
      refute Process.alive?(server)
      {text, _state} = error(state, 1, "world")
      assert text == ~s(undefined variable "world")
    end
  end

  describe "Mix.install" do
    test "in a notebook, Mix.install with the library boids does nothing" do
      state = page()
      {":ok", state} = value(state, 0, ~S|Mix.install([{:boids, "~> 0.1"}])|)
      {":ok", state} = value(state, 0, "Mix.install([:boids], force: true)")
      {text, _state} = error(state, 0, ~S|Mix.install([{:jason, "~> 1.0"}])|)
      assert text == ~S|This page has the library boids only: Mix.install([{:boids, "~> 0.1"}]).|
    end

    test "in a fork, Mix.install, boids:start_world/1 and Notebook.game/3 are not allowed" do
      assert {:error, [%{text: text}]} = Eval.evaluate("elixir", "Mix.install([:boids])")
      assert text == "Mix.install is only for a notebook."
      assert {:error, [%{text: text}]} = Eval.evaluate("erlang", ~S"boids:start_world(#{}).")
      assert text =~ "boids:start_world/1 is not allowed in a fork"
      assert {:error, [%{text: text}]} = Eval.evaluate("elixir", "Notebook.game(nil, %{}, fn _t, g -> g end)")
      assert text == "Notebook.game/3 is only for a notebook."
    end
  end

  describe "the game of a notebook" do
    # The view of the game for the page: its readings, message, zones and error.
    defp view(state), do: BoidsExamples.Fork.Warden.read(state.scene.session.table)

    @count ~S"""
    count = fn _tick, game ->
      n = game.n + 1
      Map.merge(game, %{n: n, readings: [{"Ticks", n}], message: "Tick #{n}"})
    end
    """

    test "Notebook.game/3 runs the steps at each tick, and a second call replaces the game" do
      state = page()
      {text, state} = error(state, 0, "Notebook.game(nil, %{}, fn _tick, game -> game end)")
      assert text =~ "the notebook has no world yet: run the cell with boids:start_world/1 first"

      {_, state} = run(state, 0, "{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}})")
      game = ~S|%{n: 0, zones: [{0, 0, 10, 10, :gold, "Nest"}]}|
      {":ok", state} = value(state, 1, @count <> "Notebook.game(world, #{game}, count)")
      assert within(2000, fn -> match?([["Ticks", n]] when n >= 3, view(state).readings) end)
      assert view(state).message =~ "Tick "
      assert [_nest] = view(state).zones

      # The first game stops with no error, and the new game starts from its state.
      # The world of the page is the same: no new header, and no second
      # clock of the moments.
      {replies, state} = run(state, 2, "Notebook.game(world, %{n: 100}, [count])")
      assert [%{"cell" => %{"ok" => true, "value" => ":ok"}}] = replies
      assert within(2000, fn -> match?([["Ticks", n]] when n > 102, view(state).readings) end)
      assert view(state).error == nil

      # A step with an error stops the game: the page shows the error, and
      # the next game clears it.
      {":ok", state} = value(state, 3, "Notebook.game(world, %{}, fn _tick, game -> game.missing end)")
      assert within(2000, fn -> (view(state).error || "") =~ "The game stopped:" end)
      {":ok", state} = value(state, 4, "Notebook.game(world, %{n: 0}, count)")
      assert view(state).error == nil

      {text, state} = error(state, 5, "Notebook.game(world, :none, count)")
      assert text =~ "Notebook.game/3 takes the world, the game (a map), and a step fun(Tick, Game) -> Game"
      {text, state} = error(state, 5, "Notebook.game(world, %{}, fn tick -> tick end)")
      assert text =~ "Notebook.game/3 takes the world"
      {text, state} = error(state, 5, "Notebook.game(self(), %{}, count)")
      assert text == "Notebook.game/3 gets only the world of this notebook."
      stop(state)
    end

    test "the boids see the game in Seen" do
      state = page()
      {_, state} = run(state, 0, "{:ok, world} = :boids.start_world(bounds: {{0, 0}, {160, 90}})")
      {":ok", state} = value(state, 1, "Notebook.game(world, %{push: 0.0}, fn _tick, game -> game end)")

      add = ~S"""
      push = fn _boid, _near, %{game: game} -> {game.push, 0.0} end
      :boids.add(world, %{id: :one, pos: {20.0, 45.0}, max_speed: 5.0, rules: [{push, 1.0}]})
      """

      {_, state} = value(state, 2, add)
      place = fn -> elem(value(state, 3, "{:ok, one} = :boids.lookup(world, :one)\nelem(one.pos, 0)"), 0) end
      Process.sleep(300)
      assert String.to_float(place.()) < 21.0
      {":ok", state} = value(state, 4, "Notebook.game(world, %{push: 5.0}, fn _tick, game -> game end)")
      assert within(2000, fn -> String.to_float(place.()) > 22.0 end)
      stop(state)
    end
  end

  describe "the cells and the site" do
    test "a cell of no notebook, and a bad cell, give a text and keep the variables" do
      state = page()
      {"1", state} = value(state, 0, "x = 1")
      {text, state} = error(state, 0, "1", "no-such-notebook")
      assert text == "There is no notebook no-such-notebook."
      bad = Socket.websocket_handle({:text, ~s({"cell": {"index": "a"}})}, state) |> decode()

      assert {[
                %{
                  "cell" => %{"ok" => false, "errors" => [%{"text" => "A cell is {notebook, index, code, order}" <> _}]}
                }
              ], state} = bad

      {"1", _state} = value(state, 1, "x")
    end

    test "where forks are off, a cell does not run" do
      System.put_env("BOIDS_FORKS", "off")
      state = page()
      {text, _state} = error(state, 0, "1 + 1")
      assert text =~ "A notebook runs only where the VM is your own: open this page on https://sntran.github.io/boids/"
    end

    test "the page of a notebook has its cells, its data, and the link to GitHub Pages" do
      notebook = Notebook.all()[@slug]
      assert notebook.language == "elixir" and notebook.keys == false
      assert length(notebook.cells) == 9
      html = Notebook.html(@slug)
      assert html =~ "<title>Penguin Trek, chapter 1: One penguin · boids</title>"
      assert length(Regex.scan(~r/<div class="cell" data-cell="\d+" data-language="elixir">/, html)) == 9
      assert html =~ ~s(<textarea class="code elixir")
      [data] = Regex.run(~r/data-notebook="([^"]*)"/, html, capture: :all_but_first)
      data = data |> String.replace("&quot;", ~s(")) |> :json.decode()

      assert data == %{
               "slug" => @slug,
               "language" => "elixir",
               "cells" => 9,
               "keys" => false,
               "away" => "https://sntran.github.io/boids/#/notebooks/#{@slug}"
             }

      assert Notebook.html("nothing") == nil
      # The list of the examples links to each notebook.
      assert BoidsExamples.Showcase.index() =~
               ~s(<a href="/notebooks/#{@slug}">Penguin Trek, chapter 1: One penguin</a>)
    end
  end

  describe "the notebook of Penguin Trek, chapter 1" do
    test "each cell runs, and the last cell tells when all the penguins walk slowly" do
      state = page()
      cells = Notebook.all()[@slug].cells

      {values, state} =
        cells
        |> Enum.with_index()
        |> Enum.map_reduce(state, fn {%{code: code}, index}, state -> value(state, index, code) end)

      assert Enum.at(values, 0) == ":ok"
      assert Enum.at(values, 5) == "20"
      assert Enum.at(values, 8) == ~s("One penguin has a max_speed of 20.0. Make each one slower.")

      # The turn of the reader: each penguin gets a max_speed of 2.0.
      solution = "for boid <- :boids.snapshot(world) do\n  :boids.update(world, boid.id, %{max_speed: 2.0})\nend"
      {_value, state} = value(state, 7, solution)
      {check, state} = value(state, 8, Enum.at(cells, 8).code)
      assert check == ~s("Well done! All the penguins walk slowly.")
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 2" do
    test "each cell runs, the arrows move the leader, and the rule of the reader makes a circle" do
      state = page()
      notebook = Notebook.all()[@two]
      assert notebook.keys == true
      cells = notebook.cells

      {values, state} =
        cells
        |> Enum.with_index()
        |> Enum.map_reduce(state, fn {%{code: code}, index}, state -> value(state, index, code, @two) end)

      assert Enum.at(values, 0) == "10"
      assert Enum.at(values, 2) == "[{24.0, 0.0}, {-24.0, 0.0}]"
      assert Enum.at(values, 3) == "{:ok, :leader}"
      assert Enum.at(values, 6) =~ "your push is {0.0, 0.0}"

      # The right arrow: the leader walks to the right at the speed 6.
      server = state.scene.session.server
      leader = fn -> elem(:boids.lookup(server, :leader), 1).vel end
      {[], state} = Socket.websocket_handle({:text, ~s({"keys": ["right"]})}, state)
      assert within(3000, fn -> elem(leader.(), 0) > 5.5 end)
      # No arrow: the leader stops.
      {[], state} = Socket.websocket_handle({:text, ~s({"keys": []})}, state)
      assert within(3000, fn -> :boids_vec.norm(leader.()) < 0.5 end)

      # Try this: a speed of 12 in the cell of walk, then the cell that
      # gives the leader the new rule (the cell of the leader does not run
      # again).
      faster = String.replace(Enum.at(cells, 1).code, "speed = 6.0", "speed = 12.0")
      {_value, state} = value(state, 1, faster, @two)
      {":ok", state} = value(state, 4, Enum.at(cells, 4).code, @two)
      {[], state} = Socket.websocket_handle({:text, ~s({"keys": ["up"]})}, state)
      assert within(3000, fn -> elem(leader.(), 1) > 11 end)

      # The turn of the reader: the push to the left of the velocity.
      {_value, state} = value(state, 5, "circle = fn %{vel: {vx, vy}}, _near, _seen -> {-vy, vx} end", @two)
      {check, state} = value(state, 6, Enum.at(cells, 6).code, @two)
      assert check == ~s("Well done! The penguin {:penguin, 1} walks in a circle.")
      # The penguin keeps its speed, and its velocity turns left.
      {:ok, %{vel: {x1, y1}}} = :boids.lookup(server, {:penguin, 1})
      Process.sleep(1000)
      {:ok, %{vel: {x2, y2} = vel}} = :boids.lookup(server, {:penguin, 1})
      assert abs(:boids_vec.norm(vel) - 4.0) < 0.3
      assert x1 * y2 - y1 * x2 > 1.0
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 3" do
    test "each cell runs, the penguins follow the leader, new weights make stale cells, and the center of the reader" do
      state = page()
      notebook = Notebook.all()[@three]
      assert notebook.keys == true
      cells = notebook.cells
      code = fn n -> Enum.at(cells, n).code end

      {values, state} =
        cells
        |> Enum.with_index()
        |> Enum.map_reduce(state, fn {%{code: code}, index}, state -> value(state, index, code, @three) end)

      assert Enum.at(values, 0) == "{:ok, :leader}"

      assert Enum.at(values, 3) ==
               "[\n  separation: 2.0,\n  alignment: 0.5,\n  cohesion: 0.5,\n  leader: 1.5,\n  wander: 0.3\n]"

      assert Enum.at(values, 4) == "21"
      assert Enum.at(values, 5) =~ ~r/^"\d+ penguins see you."$/
      assert Enum.at(values, 6) == ":ok"
      assert Enum.at(values, 8) =~ "your center is {0.0, 0.0}"

      # Three penguins just behind the leader follow it to the right: the
      # leader walks 10 units, then it stops, and the penguins come to it.
      server = state.scene.session.server
      {:ok, %{pos: {lx, ly}}} = :boids.lookup(server, :leader)

      for n <- 1..3 do
        :ok = :boids.update(server, {:penguin, n}, %{pos: {lx - 3.0, ly + 3.0 * (n - 2)}, vel: {0.0, 0.0}})
      end

      # The world wraps: the shortest way.
      wrap = fn dx -> dx - 160 * round(dx / 160) end
      place = fn -> elem(:boids.lookup(server, :leader), 1).pos end
      {[], state} = Socket.websocket_handle({:text, ~s({"keys": ["right"]})}, state)
      assert within(5000, fn -> wrap.(elem(place.(), 0) - lx) > 10 end)
      {[], state} = Socket.websocket_handle({:text, ~s({"keys": []})}, state)
      leader = place.()

      # The distance of the farthest of the three.
      far = fn ->
        Enum.max(
          for n <- 1..3 do
            {:ok, %{pos: penguin}} = :boids.lookup(server, {:penguin, n})
            {dx, dy} = :boids_vec.sub(leader, penguin)
            :boids_vec.norm({wrap.(dx), dy})
          end
        )
      end

      assert within(5000, fn -> far.() < 9 end), "#{far.()} from the leader"

      # Try this: no cohesion. The cells that use the weights are stale:
      # penguin, the cell that adds the penguins, and the cell of the new
      # rules. Then the new rules go to the penguins.
      {replies, state} = run(state, 1, String.replace(code.(1), "cohesion = 0.5", "cohesion = 0.0"), @three)
      assert %{"cell" => %{"ok" => true, "stale" => [2, 3, 4, 6]}} = List.last(replies)
      {_value, state} = value(state, 2, code.(2), @three)
      {":ok", state} = value(state, 6, code.(6), @three)
      {:ok, %{rules: rules}} = :boids.boid(server, {:penguin, 7})
      assert rules |> Enum.find(&(elem(&1, 0) == :cohesion)) |> elem(1) == 0.0

      # The turn of the reader: the mean of the places.
      solution = """
      center = fn places ->
        {sx, sy} = Enum.reduce(places, {0.0, 0.0}, fn {x, y}, {sx, sy} -> {sx + x, sy + y} end)
        {sx / length(places), sy / length(places)}
      end
      """

      {_value, state} = value(state, 7, solution, @three)
      {check, state} = value(state, 8, code.(8), @three)
      assert check =~ ~r/^"Well done! \d+ penguins see you, and their center is at \{\d+, \d+\}."$/
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 4" do
    test "each cell runs, a rock stops the leader, the leader stays in the world, and the turn of the reader" do
      {values, code, state} = run_all(page(), @four)
      assert ["{:ok, :leader}", "7", "21", "#Function<" <> _, check] = values
      assert check =~ "your near_rock gives {false, false, false}"
      server = state.scene.session.server

      # The leader walks to a rock: it never goes into the rock.
      :ok = :boids.update(server, :leader, %{pos: {36.0, 20.0}, vel: {0.0, 0.0}})
      state = keys(state, ["right"])

      places =
        for _ <- 1..40 do
          Process.sleep(50)
          {:ok, %{pos: pos}} = :boids.lookup(server, :leader)
          pos
        end

      assert Enum.all?(places, &(:boids_vec.dist(&1, {45, 20}) > 3.7)), inspect(places)
      assert Enum.any?(places, &(:boids_vec.dist(&1, {45, 20}) < 5.0)), inspect(places)

      # The leader stays in the world.
      :ok = :boids.update(server, :leader, %{pos: {5.0, 45.0}, vel: {0.0, 0.0}})
      state = keys(state, ["left"])
      Process.sleep(1500)
      {:ok, %{pos: {x, _y}}} = :boids.lookup(server, :leader)
      assert x >= 1.0 and x < 2.0
      state = keys(state, [])

      # Try this: a new rock.
      rocks = String.replace(code.(1), "{136, 76, 4, rock}", "{136, 76, 4, rock},\n  {100, 45, 8, rock}")
      {"8", state} = value(state, 1, rocks, @four)

      solution = """
      near_rock = fn {x, y} ->
        Enum.any?(rocks, fn {rx, ry, radius, _terrain} -> :boids_vec.dist({x, y}, {rx, ry}) < radius + 2 end)
      end
      """

      {_value, state} = value(state, 3, solution, @four)
      {check, state} = value(state, 4, code.(4), @four)
      assert check =~ ~r/^"Well done! \d+ penguins walk near a rock now."$/
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 5" do
    test "each cell runs, a penguin in the nest goes home, the nest moves, and the step of the reader" do
      {values, code, state} = run_all(page(), @five)
      assert ["{:ok, :leader}", "7", "21", "{true, false}", step, ":ok", "#Function<" <> _, check] = values
      assert step =~ ~s({"In the nest", 0}) and step =~ "Lead the penguins to the nest."
      assert check =~ "With 20 penguins on the way, your step gives %{readings:"
      server = state.scene.session.server
      view = fn -> BoidsExamples.Fork.Warden.read(state.scene.session.table) end
      assert [[140, 30, 158, 60 | _]] = view.().zones

      # A penguin in the nest goes into the group home, and the page counts it.
      :ok = :boids.update(server, {:penguin, 1}, %{pos: {150.0, 45.0}, vel: {0.0, 0.0}})
      assert within(2000, fn -> match?([["In the nest", 1], ["Time", _]], view.().readings) end)
      {:ok, %{group: :home}} = :boids.lookup(server, {:penguin, 1})

      # The cell of the penguins runs again: 20 new penguins.
      {"21", state} = value(state, 2, code.(2), @five)
      {:ok, %{group: :penguins}} = :boids.lookup(server, {:penguin, 1})

      # Try this: the nest moves. The cells that use it are stale.
      nest = String.replace(code.(3), "{140, 30, 158, 60}", "{140, 70, 158, 88}")
      {replies, state} = run(state, 3, nest, @five)
      assert %{"cell" => %{"ok" => true, "value" => "{false, false}", "stale" => [4, 5, 7]}} = List.last(replies)
      {_value, state} = value(state, 4, code.(4), @five)
      {":ok", state} = value(state, 5, code.(5), @five)

      solution = """
      on_the_way = fn %{world: world}, game ->
        n = Enum.count(:boids.snapshot(world), fn boid -> boid.group == :penguins end)
        %{game | readings: game.readings ++ [{"On the way", n}]}
      end
      """

      {_value, state} = value(state, 6, solution, @five)
      {check, state} = value(state, 7, code.(7), @five)
      assert check == ~s("Well done! The game has two steps now: look at the readings.")
      assert within(2000, fn -> match?([["In the nest", 0], ["Time", _], ["On the way", 20]], view.().readings) end)
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 6" do
    test "each cell runs, the page draws the map, the water stops the leader, a new bridge, and the turn of the reader" do
      {values, code, state} = run_all(page(), @six)
      assert ["7", "{32, 18}", ":ok", "{:ok, :leader}", "21", ":ok", "#Function<" <> _, check] = values
      assert check =~ "your terrain_at gives"
      server = state.scene.session.server

      # The page gets the map, with the colors of the terrains.
      assert %{h: %{grids: [%{paints: paints, rows: rows}]}} = BoidsExamples.Fork.more(state.scene, 1)
      assert length(rows) == 18 and "cool" in paints

      # The water stops the leader.
      :ok = :boids.update(server, :leader, %{pos: {82.0, 57.5}, vel: {0.0, 0.0}})
      state = keys(state, ["right"])
      Process.sleep(2000)
      {:ok, %{pos: {x, _y}}} = :boids.lookup(server, :leader)
      assert x < 90.5, inspect(x)

      # Try this: a new bridge. The cell of the terrains is stale; it gives
      # the world the new map, and the leader crosses.
      bridge =
        String.replace(code.(1), ~s("..................~~~..........."), ~s("................................"),
          global: false
        )

      {replies, state} = run(state, 1, bridge, @six)
      assert %{"cell" => %{"ok" => true, "stale" => [2]}} = List.last(replies)
      {":ok", state} = value(state, 2, code.(2), @six)
      # The new bridge is the row 6 of the map: y from 55 to 60.
      :ok = :boids.update(server, :leader, %{pos: {82.0, 57.5}, vel: {0.0, 0.0}})
      assert within(4000, fn -> match?({:ok, %{pos: {x, _}}} when x > 100, :boids.lookup(server, :leader)) end)
      state = keys(state, [])

      solution = """
      terrain_at = fn {x, y} ->
        row = Enum.at(map, 17 - trunc(y / 5))
        String.at(row, trunc(x / 5))
      end
      """

      {_value, state} = value(state, 6, solution, @six)
      {check, state} = value(state, 7, code.(7), @six)
      assert check == ~s("Well done! The leader walks on snow now.")
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 7" do
    test "each cell runs, the page does not draw the map of the seals, a seal catches a penguin, and the turn of the reader" do
      {values, code, state} = run_all(page(), @seven)
      assert ["7", ":ok", "{:ok, :leader}", "21", ":ok", "24", "%{lost: 0}", ":ok", "#Function<" <> _, check] = values
      assert check =~ "your in_danger gives {false, false, false}"
      server = state.scene.session.server
      view = fn -> BoidsExamples.Fork.Warden.read(state.scene.session.table) end

      # The page draws the map of the land only.
      assert %{h: %{grids: [_land]}} = BoidsExamples.Fork.more(state.scene, 1)

      # A penguin at the water, near a seal: the seal catches it.
      :ok = :boids.update(server, {:seal, 2}, %{pos: {86.0, 45.0}, vel: {0.0, 0.0}})
      :ok = :boids.update(server, {:penguin, 1}, %{pos: {84.5, 45.0}, vel: {0.0, 0.0}})
      assert within(2000, fn -> :boids.lookup(server, {:penguin, 1}) == :error end)
      assert within(1000, fn -> match?([["In the nest", 0], ["Lost", 1], ["Time", _]], view.().readings) end)

      # Try this: faster seals. The cell of the seals is stale, and it can run again.
      faster = String.replace(code.(5), "max_speed: 5.0", "max_speed: 7.0")
      {replies, state} = run(state, 5, faster, @seven)
      assert %{"cell" => %{"ok" => true, "value" => "23", "stale" => []}} = List.last(replies)
      {:ok, %{max_speed: 7.0}} = :boids.boid(server, {:seal, 1})

      solution = """
      in_danger = fn pos, seals -> Enum.any?(seals, fn seal -> :boids_vec.dist(pos, seal) < 8 end) end
      """

      {_value, state} = value(state, 8, solution, @seven)
      {check, state} = value(state, 9, code.(9), @seven)
      assert check =~ ~r/^"Well done! \d+ penguins are near a seal now."$/
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 8" do
    test "each cell runs, in the storm the penguins walk slowly and the wind pushes, the wind turns, and the turn of the reader" do
      {values, code, state} = run_all(page(), @eight)

      assert [
               "7",
               ":ok",
               "{0.0, -5.0}",
               "{:ok, :leader}",
               "21",
               "24",
               "{true, false}",
               "{false, true, true}",
               ":ok",
               "#Function<" <> _,
               check
             ] = values

      assert check =~ "your function gives [0, 0, 0, 0]"
      server = state.scene.session.server
      view = fn -> BoidsExamples.Fork.Warden.read(state.scene.session.table) end
      # No boid stopped: the rules read the game also before it started.
      assert view.().stops == [] and view.().error == nil

      # A storm now: the penguins walk slowly, and the wind pushes the leader to the south.
      storm = ~S"Notebook.game(world, %{game | storm: true}, fn _tick, game -> game end)"
      {":ok", state} = value(state, 11, storm, @eight, Enum.to_list(0..11))
      assert within(1000, fn -> match?({:ok, %{max_speed: 4.0}}, :boids.boid(server, {:penguin, 2})) end)
      :ok = :boids.update(server, :leader, %{pos: {20.0, 45.0}, vel: {0.0, 0.0}})
      # The wind (2.5) against the walk: about 0.5 to the south each second.
      Process.sleep(2000)
      {:ok, %{pos: {_x, y}}} = :boids.lookup(server, :leader)
      assert y < 44.4, inspect(y)

      # Try this: the wind to the east. The cells of the leader and of the
      # penguins are stale, and they can run again.
      east = String.replace(code.(2), "{0.0, -5.0}", "{5.0, 0.0}")
      {replies, state} = run(state, 2, east, @eight)
      assert %{"cell" => %{"ok" => true, "value" => "{5.0, 0.0}", "stale" => [3, 4]}} = List.last(replies)
      {"{:ok, :leader}", state} = value(state, 3, code.(3), @eight)
      {"24", state} = value(state, 4, code.(4), @eight)

      solution = """
      seconds_to_storm = fn time ->
        second = rem(trunc(time), 30)
        if second >= 22, do: 0, else: 22 - second
      end
      """

      {_value, state} = value(state, 9, solution, @eight)
      {check, state} = value(state, 10, code.(10), @eight)
      assert check == ~s("Well done! The readings show the seconds to the next storm.")
      assert within(2000, fn -> match?([_, _, _, ["Storm in", _]], view.().readings) end)
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 9" do
    test "each cell runs, 12 chicks, a chick alone, a chick in the nest, and the turn of the reader" do
      {values, code, state} = run_all(page(), @nine)

      assert [
               "7",
               ":ok",
               "{:ok, :leader}",
               "21",
               "{48.0, 40.0}",
               "{:penguin, 1}",
               "30",
               way,
               "{true, false}",
               "0",
               ":ok",
               "#Function<" <> _,
               check
             ] = values

      # The way goes around the water: longer than the line, 120.
      assert String.to_integer(way) in 125..160
      assert check =~ "your parent_of gives [nil, nil, nil, nil, nil, nil]"
      server = state.scene.session.server
      view = fn -> BoidsExamples.Fork.Warden.read(state.scene.session.table) end

      # Try this: 12 chicks. The game and the check use the chicks: they are stale.
      twelve = String.replace(code.(5), "chicks = 1..6", "chicks = 1..12")
      {replies, state} = run(state, 5, twelve, @nine)
      assert %{"cell" => %{"ok" => true, "stale" => [10, 12]}} = List.last(replies)
      {":ok", state} = value(state, 10, code.(10), @nine)
      assert :boids.count(server) == 36

      # A parent goes out of the world: its chick is alone, on the way home.
      :ok = :boids.remove(server, {:penguin, 1})
      assert within(1000, fn -> match?({:ok, %{group: :alone}}, :boids.lookup(server, {:chick, 1})) end)
      {:ok, %{rules: rules}} = :boids.boid(server, {:chick, 1})
      assert Enum.any?(rules, &(elem(&1, 0) == :flow))

      # A chick in the nest.
      :ok = :boids.update(server, {:chick, 2}, %{pos: {150.0, 45.0}, vel: {0.0, 0.0}})

      assert within(1000, fn -> match?([["Penguins", 0], ["Chicks", 1], ["Lost", 0], ["Time", _]], view.().readings) end)

      solution = """
      parent_of = fn world, chick ->
        case :boids.related(world, chick, :parent) do
          [parent | _] -> parent
          [] -> nil
        end
      end
      """

      {_value, state} = value(state, 11, solution, @nine)
      {check, state} = value(state, 12, code.(12), @nine)
      assert check == ~s("Well done! 11 of the 12 chicks have a parent now.")
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 10" do
    test "each cell runs, the body of the elephant seal stops the leader, a body that is not blocked, and the turn of the reader" do
      {values, code, state} = run_all(page(), @ten)

      assert [
               "7",
               ":ok",
               "{:ok, :leader}",
               "21",
               "27",
               "30",
               "{:ok, :elephant}",
               "{true, false}",
               ":ok",
               "#Function<" <> _,
               check
             ] = values

      assert check =~ "your gap gives {0.0, 0.0}"
      server = state.scene.session.server

      # The leader walks to the elephant seal: the edges of the two bodies stop it.
      gaps = fn ->
        :ok = :boids.update(server, :leader, %{pos: {108.0, 32.0}, vel: {0.0, 0.0}})

        for _ <- 1..40 do
          Process.sleep(50)
          {:ok, %{pos: me}} = :boids.lookup(server, :leader)
          {:ok, %{pos: big}} = :boids.lookup(server, :elephant)
          :boids_vec.dist(me, big)
        end
      end

      state = keys(state, ["right"])
      blocked = gaps.()
      assert Enum.min(blocked) > 4.6 and Enum.min(blocked) < 6.0, inspect(blocked)

      # Try this: a body that is not blocked. The leader walks into it.
      {"{:ok, :elephant}", state} = value(state, 6, String.replace(code.(6), "blocked: true", "blocked: false"), @ten)
      assert Enum.min(gaps.()) < 3.0
      state = keys(state, [])

      solution = """
      gap = fn a, b -> :boids_vec.dist(a.pos, b.pos) - a.body.radius - b.body.radius end
      """

      {_value, state} = value(state, 9, solution, @ten)
      {check, state} = value(state, 10, code.(10), @ten)
      assert check =~ ~r/^"Well done! The edge of the elephant seal is -?\d+ from your edge."$/
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 11" do
    test "each cell runs, a skua takes a chick with no guard, a guard keeps a chick safe, and the turn of the reader" do
      {values, code, state} = run_all(page(), @eleven)

      assert [
               "7",
               ":ok",
               "{:ok, :leader}",
               "21",
               "27",
               "30",
               "31",
               "33",
               "%{lost: 0}",
               "{true, false}",
               ":ok",
               "#Function<" <> _,
               check
             ] = values

      assert check =~ "your over gives {false, false, false}"
      server = state.scene.session.server
      view = fn -> BoidsExamples.Fork.Warden.read(state.scene.session.table) end

      # A chick far from the grown penguins, below a skua: the skua takes it.
      :ok = :boids.update(server, {:chick, 1}, %{pos: {120.0, 75.0}, vel: {0.0, 0.0}})
      :ok = :boids.update(server, {:skua, 1}, %{pos: {120.0, 75.0}, vel: {0.0, 0.0}})
      assert within(1000, fn -> :boids.lookup(server, {:chick, 1}) == :error end)
      assert within(1000, fn -> match?([_, _, ["Lost", 1], _], view.().readings) end)

      # A chick next to the leader, which stands still: the leader keeps it
      # safe from the skua above it.
      :ok = :boids.update(server, :leader, %{pos: {20.0, 45.0}, vel: {0.0, 0.0}})
      :ok = :boids.update(server, {:penguin, 2}, %{pos: {22.0, 45.0}, vel: {0.0, 0.0}})
      :ok = :boids.update(server, {:chick, 2}, %{pos: {20.0, 47.0}, vel: {0.0, 0.0}})

      for _ <- 1..20 do
        {:ok, %{pos: pos}} = :boids.lookup(server, {:chick, 2})
        :ok = :boids.update(server, {:skua, 2}, %{pos: pos, vel: {0.0, 0.0}})
        Process.sleep(50)
      end

      assert {:ok, _chick} = :boids.lookup(server, {:chick, 2})
      assert [_, _, ["Lost", 1], _] = view.().readings

      {_value, state} = value(state, 11, "over = fn a, b -> a.bottom > b.top end", @eleven)
      {check, state} = value(state, 12, code.(12), @eleven)
      assert check == ~s("Well done! The skuas fly over the rocks: a rock does not hide a chick from a skua.")

      # Try this: the skuas fly lower than the top of the rocks.
      lower = String.replace(code.(7), "bottom: 6.0, top: 6.5}", "bottom: 2.0, top: 2.5}")
      {"32", state} = value(state, 7, lower, @eleven)
      {check, state} = value(state, 12, code.(12), @eleven)
      assert check =~ "The skuas fly lower than the top of the rocks now"
      _ = stop(state)
    end
  end

  describe "the notebook of Penguin Trek, chapter 12" do
    setup do
      before = System.get_env("BEAM_HOST")
      on_exit(fn -> if before, do: System.put_env("BEAM_HOST", before), else: System.delete_env("BEAM_HOST") end)
    end

    test "on a computer, a cell cannot make a module, and the text tells where it can" do
      System.delete_env("BEAM_HOST")
      code = Enum.at(Notebook.all()[@twelve].cells, 2).code
      {text, _state} = error(page(), 2, code, @twelve)
      assert text =~ "in the VM of your browser, a notebook has no such limit"
    end

    test "in the VM of the browser, the modules play the game, a seal tells the game, and the turn of the reader" do
      System.put_env("BEAM_HOST", "browser")
      {values, code, state} = run_all(page(), @twelve)
      assert ["7", ":ok", "{true, false}", "{:seals, :sea}", "{:west, :east}", "24", ":ok", check] = values
      assert check == ~s("The seal has no handle_call/3 yet. Add it, and run the cell of the seal again.")
      server = state.scene.session.server
      view = fn -> BoidsExamples.Fork.Warden.read(state.scene.session.table) end
      seals = fn -> for %{group: :seals} = seal <- :boids.snapshot(server), do: seal end

      # The page gets the map of the land, and not the map of the seals.
      assert %{h: %{grids: [%{paints: paints}]}} = BoidsExamples.Fork.more(state.scene, 1)
      assert "cool" in paints

      # The page shows the score of the process of the game.
      assert within(2000, fn -> match?([["In the nest", 0], ["Lost", 0], ["Time", _]], view.().readings) end)
      assert view.().message =~ "The night comes in"

      # A penguin on the shore, next to a seal in the water: the seal
      # tells the game, which removes the penguin.
      [%{id: seal} | _] = seals.()
      gone = fn -> :boids.lookup(server, {:penguin, 1}) == :error end

      # On a busy computer, the first step of the penguin can come late, and
      # take it away from the seal: then the two start again.
      assert Enum.any?(1..5, fn _ ->
               :ok = :boids.update(server, seal, %{pos: {81.0, 42.5}, vel: {0.0, 0.0}})
               :ok = :boids.update(server, {:penguin, 1}, %{pos: {79.5, 42.5}, vel: {0.0, 0.0}})
               within(2000, gone)
             end)

      assert within(1000, fn -> match?([_, ["Lost", 1], _], view.().readings) end)

      # The turn of the reader: the seals that swim get the new code.
      full = """
        @impl true
        def handle_call(:full, _from, %{state: %{full: full}} = boid), do: {:reply, max(full, 0.0), boid}

        defp hunt do
      """

      solution = String.replace(code.(3), "  defp hunt do\n", full)
      # A module that is in the VM gets a warning (in the console of the browser).
      {{"{:seals, :sea}", state}, warning} = with_io(:stderr, fn -> value(state, 3, solution, @twelve) end)
      assert warning =~ "redefining module PenguinTrek.Seal"
      {check, state} = value(state, 7, code.(7), @twelve)
      assert [_, seconds] = Regex.run(~r/^"Well done! The seals stay full for \[(.*)\] seconds."$/, check), check
      # The seal that caught the penguin is full.
      assert seconds |> String.split(", ") |> Enum.map(&String.to_float/1) |> Enum.max() > 3.0

      # The reader changes the seal again: the seals swim on.
      {{"{:seals, :sea}", state}, _warning} = with_io(:stderr, fn -> value(state, 3, solution, @twelve) end)
      assert length(seals.()) == 3

      # Try this: a new game, with the night sooner. The old game stops,
      # and the page shows the new one.
      game = Process.whereis(PenguinTrek)
      sooner = String.replace(code.(5), "PenguinTrek.start(world)", "PenguinTrek.start(world, night: 60)")
      {{"24", state}, _warning} = with_io(:stderr, fn -> value(state, 5, sooner, @twelve) end)
      refute Process.alive?(game)
      assert within(2000, fn -> view.().message =~ ~r/The night comes in (60|59|58) seconds./ end)
      assert [_, ["Lost", 0], _] = view.().readings

      # The leader plays, with no key. It goes to the nearest penguin that
      # is far, so it sometimes turns back: in 8 games of 120, it was
      # not 3 from its start after 3 seconds.
      assert within(15_000, fn -> :boids_vec.dist(elem(:boids.lookup(server, :leader), 1).pos, {20.0, 45.0}) > 3.0 end)

      # The game stops with the world.
      _ = stop(state)
      assert within(2000, fn -> Process.whereis(PenguinTrek) == nil end)
    end
  end

  # Run each cell of a notebook from the top: the values, the code of
  # each cell, and the state.
  defp run_all(state, slug) do
    cells = Notebook.all()[slug].cells

    {values, state} =
      cells
      |> Enum.with_index()
      |> Enum.map_reduce(state, fn {%{code: code}, index}, state -> value(state, index, code, slug) end)

    {values, fn n -> Enum.at(cells, n).code end, state}
  end

  # The arrows that are down on the page.
  defp keys(state, names) do
    {[], state} = Socket.websocket_handle({:text, IO.iodata_to_binary(:json.encode(%{keys: names}))}, state)
    state
  end

  defp decode({frames, state}), do: {for({:text, text} <- frames, do: :json.decode(IO.iodata_to_binary(text))), state}
end
