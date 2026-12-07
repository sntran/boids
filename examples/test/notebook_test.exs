defmodule BoidsExamples.NotebookTest do
  # The notebooks: the cells and their variables (in Elixir and in
  # Erlang), the world of a page (boids:start_world/1), Mix.install, the
  # errors, the button Reset, the pages, and the notebook of Penguin Trek
  # from its first cell to its last.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Notebook, Socket}
  alias BoidsExamples.Fork.Eval

  @slug "penguin-trek-1"
  @two "penguin-trek-2"
  @three "penguin-trek-3"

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
      assert {"1", _state} = value(state, 3, "Task.async(fn -> :boids.count(world) end) |> Task.await()")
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

    test "in a fork, Mix.install and boids:start_world/1 are not allowed" do
      assert {:error, [%{text: text}]} = Eval.evaluate("elixir", "Mix.install([:boids])")
      assert text == "Mix.install is only for a notebook."
      assert {:error, [%{text: text}]} = Eval.evaluate("erlang", ~S"boids:start_world(#{}).")
      assert text =~ "boids:start_world/1 is not allowed in a fork"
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

      # A penguin just behind the leader follows it to the right.
      server = state.scene.session.server
      {:ok, %{pos: {lx, ly}}} = :boids.lookup(server, :leader)
      :ok = :boids.update(server, {:penguin, 1}, %{pos: {lx - 3.0, ly}, vel: {0.0, 0.0}})
      {[], state} = Socket.websocket_handle({:text, ~s({"keys": ["right"]})}, state)
      Process.sleep(3000)
      {:ok, %{pos: leader}} = :boids.lookup(server, :leader)
      {:ok, %{pos: penguin, vel: {vx, _vy}}} = :boids.lookup(server, {:penguin, 1})
      {[], state} = Socket.websocket_handle({:text, ~s({"keys": []})}, state)
      {dx, dy} = :boids_vec.sub(leader, penguin)
      # The world wraps: the shortest way.
      dx = dx - 160 * round(dx / 160)
      assert :boids_vec.norm({dx, dy}) < 15 and vx > 1.0, inspect({leader, penguin, vx})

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

  defp decode({frames, state}), do: {for({:text, text} <- frames, do: :json.decode(IO.iodata_to_binary(text))), state}
end
