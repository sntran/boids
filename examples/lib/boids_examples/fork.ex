defmodule BoidsExamples.Fork do
  @moduledoc ~S"""
  A code fork: a game of the examples as a script that a visitor reads,
  changes and runs in the playground, in Erlang or in Elixir.

  The script of a game is its fork (`c:BoidsExamples.Game.fork/0`): the
  core of the game, shorter than its module. The playground evaluates the
  script with `BoidsExamples.Fork.Eval` (a restricted evaluation with an
  allowlist), and the value of the script is a map, the spec of the fork.
  This module is the scene of a fork: it starts the world of the spec.

  ## The spec

  | Key | Value |
  |---|---|
  | `box` | `{Width, Height}`, each from 40 to 400 (necessary) |
  | `wrap` | `true`: each side continues at the opposite side (default `false`) |
  | `ground` | `grass`, `water`, `sand`, `floor`, `night`, `snow` or `none` |
  | `kinds` | How the page draws the boids: `#{name => N, shape => S, color => C, size => Z}`. A boid has the kind of `kind` in its data, else the kind with the name of its group (necessary) |
  | `boids` | The boids at the start: the options of `boids_boid`, and `kind`, `decide` and `act` (see `BoidsExamples.Fork.Boid`) (necessary) |
  | `grids` | `#{Name => Grid}`: grids of `boids_grid`, of squares or of hexagons. The page draws each grid: its blocked cells, and a shade for a cost of 2 or more. A terrain with a color for its data (`#{data => cool}`) shows in that color |
  | `draw` | `#{Name => Color}`: the color of the blocked cells of a grid on the page (default `leaf`), or `none`: the page does not draw that grid |
  | `fields` | `#{Name => Field}`: fields of `boids_field` |
  | `obstacles` | `[{X, Y, Radius}]`, or `{X, Y, Radius, Terrain}` for an obstacle with a terrain (`boids:set_obstacle/5`): `#{blocked => true}` for a rock that stops the boids |
  | `relations` | `[{From, Label, To}]`, with the ids of boids |
  | `paths`, `zones` | For the page: lists of points, and `{X0, Y0, X1, Y1, Color, Label}` |
  | `keys` | `#{a => Label, b => Label}`: the labels of the two actions |
  | `game` | The state of the game at the start: a map, for example `#{score => 0}` |
  | `step` | A fun `fun(Tick, Game) -> Game`, or a list of them: one step of the game, at each tick |
  | `sense` | The gestures and the motion of the fork: `#{use => #{Input => Purpose}}`, with the options `motion`, `spin`, `sticks` and `codes` (see `BoidsExamples.Fork.Sense`) |

  `Tick` is `#{world, dt, time, keys, pointer, sense, events}`: the world
  of the fork, the seconds of the step and from the start, the keys that
  are down (`up`, `down`, `left`, `right`, `a`, `b`), the point of the
  pointer on the field (or `undefined`), the values of the gestures and
  the motion, and their events since the last step (oldest first). The
  page shows the keys `readings` (a list of `{Label, Value}`), `message`,
  `marks` (`[{X, Y, Color}]`) and `zones` of the game. The boids see the
  game, the keys, the pointer and the values of `sense` in `Seen`. When a
  step changes a grid of the world, the page gets the new grid.

  ## Where a fork runs

  Code forks run only when the VM is the visitor's own: in the browser
  (the static site of GitHub Pages, where `beam.com` sets `BEAM_HOST` to
  `browser`), or on a computer with `BOIDS_FORKS=code`. `BOIDS_FORKS=off`
  turns them off; on Cloudflare Workers all the visitors share one VM, and
  `wrangler.jsonc` has `BOIDS_FORKS=off`. When forks are off, the server
  refuses each code, and the button Fork goes to the site on GitHub Pages.
  """
  @behaviour BoidsExamples.Scene

  alias BoidsExamples.Fork.{Boid, Director, Eval, Sense, Warden}

  @pages "https://sntran.github.io/boids/"

  # The names of the shapes of the page: the shapes of scene.js, then the
  # shapes of the games in shapes.js, with a line for each game.
  @shapes ~w(
    bird sheep dog wolf fish shark deer fox bee beetle ant duck duckling
    firefly person child leaf spark dart dot hex rock
    penguin chick seal
    mouse cat
    skiff swift quill
    ship piece
    gardener caterpillar drop
    crab
    tank shell
    rover rover_sight grunt runner splitter goat shockwave
    lantern crawler bat
    drone lead_drone racer decoy gunsight
    raincloud shower locust
    bough seed starling
    ball flipper plunger wasp
  )
  @colors ~w(ink warm cool rock wool fur gold leaf plum edge shade panel)
  @grounds [:none, :grass, :water, :sand, :floor, :night, :snow]
  @keys %{"up" => :up, "down" => :down, "left" => :left, "right" => :right, "a" => :a, "b" => :b}
  @max_kinds 12
  @max_marks 600

  @doc """
  True when code forks run here: `BOIDS_FORKS=code`, or no `BOIDS_FORKS`
  and a VM in a browser (`BEAM_HOST=browser`).
  """
  def on? do
    case System.get_env("BOIDS_FORKS") do
      nil -> System.get_env("BEAM_HOST") == "browser"
      value -> value == "code"
    end
  end

  @doc "The site where forks run when they are off here: GitHub Pages."
  def pages, do: @pages

  @doc "The address of the fork of a game: in the playground, or on GitHub Pages when forks are off here."
  def address(slug) do
    path = "/examples/playground?fork=#{slug}"
    if on?(), do: path, else: @pages <> "#" <> path
  end

  @doc "The scripts of a game with a fork: `%{\"erlang\" => TEXT, \"elixir\" => TEXT}`, or nil."
  def scripts(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :fork, 0), do: module.fork(), else: nil
  end

  @doc "The budgets of the processes of a fork."
  def budgets do
    %{
      eval: Eval.budget(),
      step: %{reductions: 200_000, time: 200, memory: 16 * 1024 * 1024},
      game: %{reductions: 2_000_000, time: 500, memory: 32 * 1024 * 1024},
      boids: String.to_integer(System.get_env("BOIDS_MAX", "120"))
    }
  end

  # --- The scene ---------------------------------------------------------

  @doc """
  Start a fork: `%{"code" => TEXT, "language" => "erlang" | "elixir"}`.
  An error has the line of the code: "Line 3: ...".
  """
  @impl true
  def start(%{"code" => code, "language" => language}) when is_binary(code) do
    with :ok <- allowed(),
         {:ok, value} <- Eval.evaluate(language, code),
         {:ok, spec} <- spec(value) do
      world(spec)
    else
      {:error, errors} when is_list(errors) -> {:error, text(errors)}
      {:error, text} -> {:error, text}
    end
  end

  def start(_definition), do: {:error, "A fork is {\"code\": TEXT, \"language\": \"erlang\" or \"elixir\"}."}

  defp allowed do
    if on?(),
      do: :ok,
      else: {:error, "Code forks run only where the VM is your own: open the fork on #{@pages}"}
  end

  @doc "The errors as one text, one line for each error."
  def text(errors) do
    Enum.map_join(errors, "\n", fn
      %{line: nil, text: text} -> text
      %{line: line, text: text} -> "Line #{line}: #{text}"
    end)
  end

  @doc """
  Start the world of a spec that `spec/1` checked: the scene of a fork,
  or of a notebook (`BoidsExamples.Notebook`). The session has the space
  of the world (`world`) and its process (`server`).
  """
  def world(spec) do
    {width, height} = spec.box

    {:ok, world} =
      :boids.start_world(
        bounds: {{0, 0}, {width, height}},
        wrap: spec.wrap,
        defaults: %{tick: BoidsExamples.Scene.tick()}
      )

    space = :boids.space(world)
    {warden, table} = Warden.start(space)
    session = %{world: space, server: world, table: table, warden: warden, budgets: budgets()}
    names = %{grids: Map.keys(spec.grids), fields: Map.keys(spec.fields), obstacles: [], labels: []}
    for {kind, list} <- names, do: :ets.insert(table, {{:names, kind}, MapSet.new(list)})

    :ets.insert(table, [
      {:game, spec.game},
      {:input, [], :undefined},
      {:sense, Sense.defaults(spec.sense, spec.box)},
      {:events, 0, []},
      {:grids, grids_key(Enum.sort(spec.grids))}
    ])

    with :ok <- facts(space, spec),
         :ok <- boids(session, spec.boids),
         :ok <- relations(space, spec.relations) do
      director = if spec.step == [], do: nil, else: Director.start(session, spec.step, spec.game)
      Warden.view(table, spec.game)

      {:ok,
       %{
         module: __MODULE__,
         space: space,
         session: session,
         director: director,
         kinds: spec.kinds,
         index: Map.new(Enum.with_index(spec.kinds), fn {kind, n} -> {kind.key, n} end),
         sense: spec.sense,
         box: spec.box,
         spec: Map.take(spec, [:ground, :grids, :draw, :paths, :keys, :sense])
       }}
    else
      {:error, text} ->
        :boids.stop_world(space)
        {:error, text}
    end
  end

  # The grids, the fields and the obstacles of the spec: the library
  # refuses a bad one (badarg).
  defp facts(space, spec) do
    for {name, grid} <- spec.grids, do: :ok = :boids.set_grid(space, name, grid)
    for {name, field} <- spec.fields, do: :ok = :boids.set_field(space, name, field)
    for {obstacle, n} <- Enum.with_index(spec.obstacles), do: :ok = obstacle(space, {:rock, n}, obstacle)
    :ok
  catch
    _kind, _reason -> {:error, "The spec of the fork: a grid, a field or an obstacle is not good for the library."}
  end

  defp obstacle(space, id, {x, y, r}), do: :boids.set_obstacle(space, id, {x, y}, r)
  defp obstacle(space, id, {x, y, r, terrain}), do: :boids.set_obstacle(space, id, {x, y}, r, terrain)

  defp boids(session, boids) do
    Enum.reduce_while(boids, :ok, fn options, :ok ->
      case Boid.add(session, options) do
        {:ok, _id} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, "A boid of the spec did not start: #{Boid.reason(reason)}"}}
      end
    end)
  end

  defp relations(space, relations) do
    Enum.reduce_while(relations, :ok, fn {from, label, to}, :ok ->
      case :boids.relate(space, from, label, to) do
        :ok -> {:cont, :ok}
        error -> {:halt, {:error, "The relation #{inspect({from, label, to})} is not good: #{inspect(error)}"}}
      end
    end)
  end

  @impl true
  def kinds(%{kinds: kinds}), do: for(kind <- kinds, do: Map.take(kind, [:name, :shape, :color, :size]))

  @impl true
  def header(%{spec: spec}) do
    header = %{
      ground: if(spec.ground == :none, do: nil, else: Atom.to_string(spec.ground)),
      grids: grids_view(Enum.sort(spec.grids), spec.draw),
      paths: for(path <- spec.paths, do: for({x, y} <- path, do: [x, y])),
      keys: spec.keys
    }

    if spec.sense, do: Map.put(header, :sense, Sense.header(spec.sense)), else: header
  end

  # The grids for the page, in the order of their names, but the grids
  # with the color none.
  defp grids_view(grids, draw) do
    for {name, grid} <- grids, color = Map.get(draw, name, "leaf"), color != "none", do: grid_view(grid, color)
  end

  # A grid for the page: its shape, its cell size, its origin, the color
  # of its blocked cells, and its rows of text, the top row first: # for a
  # blocked cell, . for a cost less than 1.5, and else the cost (2 to 9,
  # 9 for a cost of 9 or more). For hexagons, `shape` is pointy or flat,
  # and `offset` odd or even (see "A grid of hexagons" in boids_grid).
  #
  # A terrain with a color of the page for its data (water with the data
  # cool) shows in that color: `paints` has the colors, and a cell of
  # the color N is the letter N of the alphabet, A for the first: a
  # capital letter for a blocked cell, a small letter for an open cell.
  defp grid_view(grid, color) do
    {cols, rows} = :boids_grid.size(grid)
    {ox, oy} = :boids_grid.origin(grid)

    paints =
      for {%{data: data}, _count} <- :boids_grid.terrains(grid), name = paint(data), uniq: true, do: name

    text = if paints == [], do: cost_rows(grid, cols, rows), else: paint_rows(grid, cols, rows, paints)
    view = %{shape: "square", cell: :boids_grid.cell_size(grid), origin: [ox, oy], rows: text, color: color}
    view = if paints == [], do: view, else: Map.put(view, :paints, paints)

    case :boids_grid.shape(grid) do
      :square ->
        view

      {:hex, orientation, offset} ->
        %{view | shape: Atom.to_string(orientation)} |> Map.put(:offset, Atom.to_string(offset))
    end
  end

  defp cost_rows(grid, cols, rows) do
    costs = :boids_grid.costs(grid)

    for j <- (rows - 1)..0//-1 do
      for <<cost::float-64 <- :binary.part(costs, j * cols * 8, cols * 8)>>, into: "", do: cost_char(cost)
    end
  end

  defp paint_rows(grid, cols, rows, paints) do
    letters = paints |> Enum.with_index() |> Map.new()

    for j <- (rows - 1)..0//-1 do
      for i <- 0..(cols - 1), into: "" do
        %{blocked: blocked, cost: cost, data: data} = :boids_grid.terrain(grid, {i, j})

        case {letters[paint(data)], blocked} do
          {nil, true} -> "#"
          {nil, false} -> cost_char(cost)
          {n, true} -> <<?A + n>>
          {n, false} -> <<?a + n>>
        end
      end
    end
  end

  # The data of a terrain that is a color of the page, as a text, or nil.
  defp paint(data) when is_atom(data) do
    name = Atom.to_string(data)
    if name in @colors, do: name
  end

  defp paint(_data), do: nil

  defp cost_char(cost) when cost < 0, do: "#"
  defp cost_char(cost) when cost < 1.5, do: "."
  defp cost_char(cost), do: Integer.to_string(min(round(cost), 9))

  # A key of the grids of a world: it changes when a grid changes.
  defp grids_key(grids), do: :erlang.phash2(grids)

  # The grids of the world now, when a step changed one: the names that
  # the fork wrote (the names of the spec, and of `boids:set_grid/3`).
  defp new_grids(%{session: %{table: table}, space: space, spec: spec}) do
    [{_, names}] = :ets.lookup(table, {:names, :grids})
    grids = for name <- Enum.sort(names), {:ok, grid} <- [:boids.grid(space, name)], do: {name, grid}
    key = grids_key(grids)

    if [{:grids, key}] == :ets.lookup(table, :grids) do
      nil
    else
      :ets.insert(table, {:grids, key})
      grids_view(grids, spec.draw)
    end
  end

  @impl true
  def look(%{index: index}, %{data: data, group: group, vel: vel}) do
    kind = if is_map(data) and is_map_key(data, :kind), do: data.kind, else: group
    angle = if is_map(data) and is_number(Map.get(data, :angle)), do: data.angle, else: angle(vel)
    size = if is_map(data) and is_integer(Map.get(data, :size)), do: min(max(data.size, 0), 20), else: 0
    {Map.get(index, kind, 0), angle, size}
  end

  defp angle({x, y}) when x == 0 and y == 0, do: 0.0
  defp angle(vel), do: BoidsExamples.Scene.angle(vel)

  # The view of the game (BoidsExamples.Fork.Warden.view/2): the readings,
  # the message, the marks, the zones, and the boids that stopped.
  @impl true
  def more(%{session: %{table: table}, space: space} = scene, number) do
    view = Warden.read(table)
    # JSON has null for nothing: the atom null of :json.
    x = %{message: view.message || :null, marks: view.marks, stops: view.stops, error: view.error || :null}
    more = %{r: view.readings, x: x}
    h = if view.zones, do: %{zones: view.zones}, else: %{}
    grids = new_grids(scene)
    h = if grids, do: Map.put(h, :grids, grids), else: h

    h =
      if rem(number * BoidsExamples.Scene.tick(), 1000) < BoidsExamples.Scene.tick(),
        do: Map.put(h, :rocks, for(%{pos: {x, y}, radius: r} <- :boids.obstacles(space), do: [x, y, r])),
        else: h

    if h == %{}, do: more, else: Map.put(more, :h, h)
  end

  @doc """
  The keys (`{"keys": [NAME]}`), the pointer (`{"point": [X, Y]}`), and
  the values and the events of the gestures and the motion
  (`{"sense": VALUES, "events": [EVENT]}`, see `BoidsExamples.Fork.Sense`)
  of the page.
  """
  @impl true
  def input(%{session: %{table: table}} = scene, message) do
    [{:input, keys, pointer}] = :ets.lookup(table, :input)

    case message do
      %{"keys" => names} when is_list(names) ->
        keys = for name <- Enum.take(names, 6), is_map_key(@keys, name), uniq: true, do: @keys[name]
        :ets.insert(table, {:input, keys, pointer})

      %{"point" => [x, y]} when is_number(x) and is_number(y) ->
        :ets.insert(table, {:input, keys, {x * 1.0, y * 1.0}})

      _ ->
        true
    end

    if scene.sense, do: Sense.write(table, scene.sense, scene.box, message)
    :ok
  end

  # --- The spec ----------------------------------------------------------

  @grids "grids is #{"#"}{Name => Grid}, with grids of boids_grid of 65536 cells at most."
  @relations "relations is a list of {From, Label, To}."

  @doc "Check the value of a script: the spec of a fork, with the defaults."
  def spec(%{box: {width, height}} = value)
      when is_number(width) and is_number(height) and width >= 40 and width <= 400 and height >= 40 and height <= 400 do
    spec = %{
      box: {width, height},
      wrap: Map.get(value, :wrap, false) == true,
      ground: Map.get(value, :ground, :none),
      kinds: Map.get(value, :kinds),
      boids: Map.get(value, :boids),
      grids: Map.get(value, :grids, %{}),
      fields: Map.get(value, :fields, %{}),
      obstacles: Map.get(value, :obstacles, []),
      relations: Map.get(value, :relations, []),
      paths: Map.get(value, :paths, []),
      keys: Map.get(value, :keys, %{}),
      draw: Map.get(value, :draw, %{}),
      game: Map.get(value, :game, %{}),
      step: List.wrap(Map.get(value, :step, [])),
      sense: Map.get(value, :sense)
    }

    with :ok <- check(spec.ground in @grounds, "ground is one of: #{Enum.join(@grounds, ", ")}."),
         {:ok, kinds} <- kinds_of(spec.kinds),
         :ok <- check(is_list(spec.boids), "boids is a list of the options of each boid."),
         :ok <- check(is_map(spec.grids) and Enum.all?(spec.grids, fn {_, g} -> grid?(g) end), @grids),
         :ok <- check(is_map(spec.fields) and map_size(spec.fields) <= 16, "fields is a map, with 16 fields at most."),
         :ok <-
           check(
             obstacles?(spec.obstacles) and length(spec.obstacles) <= 64,
             "obstacles is [{X, Y, Radius}] or [{X, Y, Radius, Terrain}], 64 at most."
           ),
         :ok <- check(is_list(spec.relations) and Enum.all?(spec.relations, &match?({_, _, _}, &1)), @relations),
         :ok <-
           check(is_list(spec.paths) and Enum.all?(spec.paths, &points?(&1, 2)), "paths is a list of lists of {X, Y}."),
         :ok <- check(is_map(spec.keys), "keys is #{"#"}{a => Label, b => Label}."),
         {:ok, draw} <- draw_of(spec.draw),
         {:ok, sense} <- Sense.spec(spec.sense, kinds),
         :ok <-
           check(Enum.all?(spec.step, &is_function(&1, 2)), "step is fun(Tick, Game) -> Game end, or a list of them.") do
      {:ok, %{spec | kinds: kinds, keys: labels(spec.keys), draw: draw, sense: sense}}
    end
  end

  def spec(value) when is_map(value),
    do: {:error, "The spec of a fork has box => {Width, Height}, each from 40 to 400."}

  def spec(value), do: {:error, "The script gives #{inspect(value, limit: 3)}, and not the map of a fork."}

  # The colors of the grids on the page: a color, or none.
  defp draw_of(draw) when is_map(draw) do
    if Enum.all?(draw, fn {_name, color} -> one_of(color, ["none" | @colors], nil) end),
      do: {:ok, Map.new(draw, fn {name, color} -> {name, to_string(color)} end)},
      else: {:error, "The spec of the fork: draw is #{"#"}{Grid => Color}, with a color or none."}
  end

  defp draw_of(_draw), do: {:error, "The spec of the fork: draw is #{"#"}{Grid => Color}, with a color or none."}

  defp check(true, _text), do: :ok
  defp check(false, text), do: {:error, "The spec of the fork: " <> text}

  defp grid?(grid),
    do: :boids_grid.is_grid(grid) and elem(:boids_grid.size(grid), 0) * elem(:boids_grid.size(grid), 1) <= 65_536

  defp points?(list, size) when is_list(list),
    do:
      Enum.all?(
        list,
        &(is_tuple(&1) and tuple_size(&1) == size and Enum.all?(Tuple.to_list(&1), fn n -> is_number(n) end))
      )

  defp points?(_list, _size), do: false

  # An obstacle is {X, Y, Radius}, or {X, Y, Radius, Terrain}.
  defp obstacles?(list) when is_list(list) do
    Enum.all?(list, fn
      {x, y, r, terrain} -> points?([{x, y, r}], 3) and is_map(terrain)
      obstacle -> points?([obstacle], 3)
    end)
  end

  defp obstacles?(_list), do: false

  defp kinds_of(kinds) when is_list(kinds) and kinds != [] and length(kinds) <= @max_kinds do
    kinds
    |> Enum.reduce_while([], fn
      %{name: name} = kind, acc ->
        {:cont,
         [
           %{
             key: name,
             name: label(name),
             shape: one_of(Map.get(kind, :shape, :dart), @shapes, "dart"),
             color: one_of(Map.get(kind, :color, :ink), @colors, "ink"),
             size: size(Map.get(kind, :size, 1.5))
           }
           | acc
         ]}

      _kind, _acc ->
        {:halt, :bad}
    end)
    |> case do
      :bad -> {:error, "The spec of the fork: each kind has a name."}
      kinds -> {:ok, Enum.reverse(kinds)}
    end
  end

  defp kinds_of(_kinds), do: {:error, "The spec of the fork: kinds is a list of 1 to #{@max_kinds} kinds."}

  defp one_of(value, values, default) do
    text = if is_atom(value) or is_binary(value), do: to_string(value), else: ""
    if text in values, do: text, else: default
  end

  defp size(size) when is_number(size) and size > 0 and size <= 20, do: size
  defp size(_size), do: 1.5

  defp labels(keys) do
    for key <- [:a, :b], is_map_key(keys, key), into: %{}, do: {key, keys[key] |> label() |> String.slice(0, 16)}
  end

  @doc "A term as a text for the page: a text, an atom or a number as it is, else its inspect."
  def label(text) when is_binary(text), do: if(String.valid?(text), do: text, else: inspect(text))
  def label(atom) when is_atom(atom), do: Atom.to_string(atom)
  def label(number) when is_number(number), do: to_string(number)
  def label(term), do: inspect(term, limit: 5, printable_limit: 60)

  @doc "The marks of the game for the page: `[X, Y, Color, Size]`, #{@max_marks} at most."
  def marks(marks) when is_list(marks) do
    marks
    |> Enum.take(@max_marks)
    |> Enum.flat_map(fn
      {x, y, color} when is_number(x) and is_number(y) ->
        [[round1(x), round1(y), one_of(color, @colors, "ink"), 1]]

      {x, y, color, s} when is_number(x) and is_number(y) and is_number(s) ->
        [[round1(x), round1(y), one_of(color, @colors, "ink"), round1(s)]]

      _ ->
        []
    end)
  end

  def marks(_marks), do: []

  @doc "The zones of the game for the page: `[X0, Y0, X1, Y1, Color, Label]`."
  def zones(zones) when is_list(zones) do
    zones
    |> Enum.take(32)
    |> Enum.flat_map(fn
      {x0, y0, x1, y1, color, text} when is_number(x0) and is_number(y0) and is_number(x1) and is_number(y1) ->
        [[x0, y0, x1, y1, one_of(color, @colors, "cool"), text |> label() |> String.slice(0, 40)]]

      {x0, y0, x1, y1, color} when is_number(x0) and is_number(y0) and is_number(x1) and is_number(y1) ->
        [[x0, y0, x1, y1, one_of(color, @colors, "cool")]]

      _ ->
        []
    end)
  end

  def zones(_zones), do: nil

  defp round1(n), do: Float.round(n * 1.0, 1)
end
