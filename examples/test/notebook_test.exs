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
  defp run(state, index, code, slug \\ @slug) do
    message = IO.iodata_to_binary(:json.encode(%{cell: %{notebook: slug, index: index, code: code}}))
    {frames, state} = Socket.websocket_handle({:text, message}, state)
    {for({:text, text} <- frames, do: :json.decode(IO.iodata_to_binary(text))), state}
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  # The value of a cell that ran, as a text.
  defp value(state, index, code, slug \\ @slug) do
    {replies, state} = run(state, index, code, slug)
    assert %{"cell" => %{"index" => ^index, "ok" => true, "value" => value}} = List.last(replies), inspect(replies)
    {value, state}
  end

  # The first error of a cell.
  defp error(state, index, code, slug \\ @slug) do
    {replies, state} = run(state, index, code, slug)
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
      assert {{:ok, 3, [{:X, 1}, {:Y, 3}]}, nil} = Eval.evaluate_cell("erlang", "X = 1, Y = X + 2.", [], session, none)
      assert {{:ok, 4, [{:X, 1}, {:Y, 3}]}, nil} = Eval.evaluate_cell("erlang", "X + Y.", [X: 1, Y: 3], session, none)
      # As in the shell of Erlang, a variable is bound one time.
      assert {{:error, [%{text: text}]}, nil} = Eval.evaluate_cell("erlang", "X = 2.", [X: 1], session, none)
      assert text =~ "no match"
      assert {{:error, [%{text: text}]}, nil} = Eval.evaluate_cell("erlang", "Q + 1.", [], session, none)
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

      assert {[%{"cell" => %{"ok" => false, "errors" => [%{"text" => "A cell is {notebook, index, code}."}]}}], state} =
               bad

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

  defp decode({frames, state}), do: {for({:text, text} <- frames, do: :json.decode(IO.iodata_to_binary(text))), state}
end
