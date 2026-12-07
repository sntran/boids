defmodule BoidsExamples.Notebook do
  @moduledoc ~S"""
  The notebooks of the site: pages of text with cells of code that run,
  in Elixir or in Erlang, and one live world that the cells change.

  A notebook is a Markdown file of `examples/notebooks/` (its name gives
  the address: `penguin_trek_1.md` is `/notebooks/penguin-trek-1`). A
  block of Elixir or Erlang code at the top of the file is a cell
  (`BoidsExamples.Markdown`, with `cells: true`). The file starts with a
  comment that tells how the page draws the world:

      <!-- notebook: {"language": "elixir", "ground": "snow",
           "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink"}]} -->

  The keys `ground`, `kinds` and `draw` are those of the spec of a fork
  (`BoidsExamples.Fork`): `"draw": {"sea": "none"}`, for example, does
  not draw the grid `sea`. A boid has the kind of its group, else the
  first kind. With `"keys": true`, the page shows the arrows when the
  world starts, and a rule of a boid gets the arrows that are down in
  `Seen` (`Map.get(seen, :keys, [])`), as in a fork.

  ## A cell

  - The page sends `{"cell": {"notebook": SLUG, "index": N, "code":
    TEXT, "order": [N, ...]}}` on the socket of the scene `notebook`, and
    gets `{"cell": {"index": N, "ok": true, "value": TEXT, "stale": [N,
    ...]}}`, or `"ok": false` with `"errors"` (each with its line).
    `{"reset": true}` stops the world and clears the variables.
  - `index` is the number of the cell: the cells of the file have the
    numbers 0, 1, 2, ..., and a cell that the reader adds gets a new
    number from the page. `order` is the numbers of all the cells of the
    page, from the top (at most 200 cells). Without `order`, the
    cells are in the order of their numbers.
  - A cell runs as the code of a fork (`BoidsExamples.Fork.Eval`, with
    the allowlist and the budget of 5 seconds and 32 MB), with the
    variables of the cells before it: a cell gets the variables of the
    nearest cell above it that ran with no error. When a cell runs, the
    variables that it changes also go to the cells below it that ran:
    the last run wins, as in a shell.
  - `stale` is the cells below that ran and that use a variable that
    changed: the page tells the reader to run them again. A cell that
    uses a variable of a stale cell is stale too.
  - `:boids.start_world/1` in a cell starts the world of the page, with
    `bounds: {{0, 0}, {Width, Height}}` (each from 40 to 400) and `wrap`.
    It gives `{:ok, World}`, the process of the world. A second call
    stops the world before it. The page then draws the new world.
  - `Notebook.game(World, Game, Steps)` starts the game of that world, as
    the keys `game` and `step` of a fork: at each tick, each step
    `fun(Tick, Game) -> Game` gets the game and gives it back, and the
    page shows its `readings`, `message`, `marks` and `zones`. The boids
    see the game in `Seen`. A second call stops the game before it.
  - The other functions of the library for a world work as in a fork, on
    that world only. `:boids.add/2` starts a boid with the budgets of a
    boid of a fork, also with `decide` and `act` (`BoidsExamples.Fork.Boid`).
  - `Mix.install([{:boids, "~> 0.1"}])` does nothing: the page has the
    library. The same cell installs it on a computer.

  Notebooks run only where code forks run (`BoidsExamples.Fork.on?/0`):
  in the browser of the visitor (GitHub Pages), and on a computer with
  `BOIDS_FORKS=code`. Elsewhere, the page shows the cells as text, with a
  link to the same page on GitHub Pages.

  ## Free cells

  In the VM of the browser of the visitor (`free?/0`), a cell has no
  allowlist: it can use all of Erlang and Elixir (a module, a process, a
  struct, `require`), with the same budget. The reply then has the text
  that the cell wrote (`"output"`, also with the allowlist: `IO.puts/1`).
  The code of a notebook comes only from the file and from the reader:
  a notebook has no link that gives code (as Share of the playground
  does). On a computer, the cells keep the allowlist: the socket takes a
  cell from any page that the browser opens.
  """
  @behaviour :cowboy_handler
  @behaviour BoidsExamples.Scene

  alias BoidsExamples.{Fork, Markdown}
  alias BoidsExamples.Fork.Eval

  @root Path.expand("../../..", __DIR__)
  @dir Path.expand("../../notebooks", __DIR__)
  @priv Path.expand("../../priv", __DIR__)
  @files @dir |> Path.join("*.md") |> Path.wildcard() |> Enum.sort()

  for file <- @files, do: @external_resource(file)
  @external_resource Path.join(@priv, "notebook.html")

  @doc false
  # A new notebook, or a notebook that went: compile the pages again.
  def __mix_recompile__? do
    @dir |> Path.join("*.md") |> Path.wildcard() |> Enum.sort() != @files
  end

  # --- The files, when the app compiles -----------------------------------

  read = fn file ->
    name = Path.basename(file, ".md")
    text = File.read!(file)

    {header, text} =
      case Regex.run(~r/\A<!--\s*notebook:(.*?)-->\s*/s, text) do
        [all, json] -> {:json.decode(json), String.replace_prefix(text, all, "")}
        nil -> raise ArgumentError, "#{file}: a notebook starts with <!-- notebook: {...} -->"
      end

    language = Map.get(header, "language", "elixir")
    atom = fn value -> if is_binary(value), do: String.to_atom(value), else: value end

    kinds =
      for kind <- Map.fetch!(header, "kinds"),
          do:
            Map.new(kind, fn {key, value} -> {String.to_atom(key), if(key == "size", do: value, else: atom.(value))} end)

    draw = Map.new(Map.get(header, "draw", %{}), fn {name, color} -> {String.to_atom(name), color} end)
    look = %{ground: atom.(Map.get(header, "ground", "none")), kinds: kinds, draw: draw}

    case Fork.spec(Map.merge(look, %{box: {160, 90}, boids: []})) do
      {:ok, _spec} -> :ok
      {:error, text} -> raise ArgumentError, "#{file}: #{text}"
    end

    page = Markdown.render(text, path: "examples/notebooks/#{name}.md", root: @root, cells: true)

    for %{language: other} <- page.cells, other != language do
      raise ArgumentError, "#{file}: the cells of a notebook have one language, #{language}"
    end

    keys = Map.get(header, "keys", false)
    if not is_boolean(keys), do: raise(ArgumentError, "#{file}: keys is true or false")

    {String.replace(name, "_", "-"), Map.merge(page, %{name: name, language: language, look: look, keys: keys})}
  end

  @notebooks Map.new(@files, read)

  # --- The pages ----------------------------------------------------------

  escape = &Markdown.escape/1

  fill = fn template, values ->
    Enum.reduce(values, template, fn {key, value}, html -> String.replace(html, "<!-- #{key} -->", value) end)
  end

  template = File.read!(Path.join(@priv, "notebook.html"))

  @pages (for {slug, notebook} <- @notebooks, into: %{} do
            # away: the same page on GitHub Pages, for a site where the
            # cells do not run.
            away = Fork.pages() <> "#/notebooks/" <> slug

            data = %{
              slug: slug,
              language: notebook.language,
              cells: length(notebook.cells),
              keys: notebook.keys,
              away: away
            }

            {slug,
             fill.(template, [
               {"title", escape.(notebook.title)},
               {"summary", escape.(notebook.summary)},
               {"notebook", notebook.html},
               {"data", escape.(IO.iodata_to_binary(:json.encode(data)))},
               {"source",
                ~s(The text of this page is <a href="https://github.com/sntran/boids/blob/main/examples/notebooks/#{notebook.name}.md"><code>examples/notebooks/#{notebook.name}.md</code></a> of the repository.)}
             ])}
          end)

  @doc "The notebooks: their slugs, with the title, the summary, the language, the cells, the look and the keys of each one."
  @spec all() :: %{String.t() => map()}
  def all,
    do:
      Map.new(@notebooks, fn {slug, n} -> {slug, Map.take(n, [:title, :summary, :language, :cells, :look, :keys])} end)

  @doc "The HTML of the page of a notebook, or nil."
  @spec html(String.t()) :: String.t() | nil
  def html(slug), do: Map.get(@pages, slug)

  @doc """
  The HTML of the page of a notebook for this site, or nil: it tells if
  the cells run here (`data-on`), and if they have no allowlist
  (`data-free`).
  """
  @spec page(String.t()) :: String.t() | nil
  def page(slug) do
    if body = html(slug) do
      body
      |> String.replace("<!-- on -->", to_string(Fork.on?()))
      |> String.replace("<!-- free -->", to_string(free?()))
    end
  end

  @impl :cowboy_handler
  def init(request, state) do
    case page(:cowboy_req.binding(:notebook, request)) do
      nil ->
        {:ok, :cowboy_req.reply(404, %{"content-type" => "text/plain"}, "There is no such notebook.", request), state}

      body ->
        headers = %{"content-type" => "text/html; charset=utf-8"}
        {:ok, :cowboy_req.reply(200, headers, BoidsExamples.Page.html(body), request), state}
    end
  end

  # --- The scene: the world of a notebook ---------------------------------

  @impl BoidsExamples.Scene
  def waits, do: true

  # A notebook does not wait in the line of the visitors: when all the
  # scenes are in use, the cell gives an error at once.
  @impl BoidsExamples.Scene
  def line, do: false

  @impl BoidsExamples.Scene
  def start(spec), do: Fork.world(spec)

  # The scene of a notebook is the scene of a fork: its module is
  # BoidsExamples.Fork, which draws the boids.
  @impl BoidsExamples.Scene
  defdelegate kinds(scene), to: Fork

  @impl BoidsExamples.Scene
  defdelegate look(scene, row), to: Fork

  # The keys and the pointer of the page, for a rule of a boid
  # (`Map.get(seen, :keys, [])`), as in a fork.
  @impl BoidsExamples.Scene
  defdelegate input(scene, message), to: Fork

  # --- The cells ----------------------------------------------------------

  @typedoc """
  The variables of a notebook of a socket: the notebook, and for each
  cell that ran, its variables after it ran (`bindings`), the variables
  from above that it uses (`uses`), and the variables that it set
  (`wrote`).
  """
  @type session :: %{
          slug: String.t() | nil,
          bindings: %{non_neg_integer() => list()},
          uses: %{non_neg_integer() => [atom()]},
          wrote: %{non_neg_integer() => [atom()]}
        }

  # The most cells of a page, and the largest number of a cell.
  @most 200
  @largest 100_000

  @cell "A cell is {notebook, index, code, order}: index is a number from 0 to #{@largest}, and order is the numbers of the cells (at most #{@most}), with index."

  @doc """
  True where a cell has no allowlist: in the VM of the browser of the
  visitor (`BEAM_HOST=browser`), which is the visitor's own and has no
  file and no secret of the visitor.
  """
  @spec free?() :: boolean()
  def free?, do: System.get_env("BEAM_HOST") == "browser"

  @doc "A session with no notebook yet."
  @spec session() :: session()
  def session, do: %{slug: nil, bindings: %{}, uses: %{}, wrote: %{}}

  @doc """
  Run a cell for the socket of a page: `{Reply, Session, Scene}`. The
  scene is the world of the notebook (or nil): a new scene when the cell
  started a world. The socket sends the header of a new scene, then the
  reply.
  """
  @spec cell(session(), map() | nil, map()) :: {map(), session(), map() | nil}
  def cell(session, scene, %{"notebook" => slug, "index" => index, "code" => code} = message)
      when is_binary(slug) and is_integer(index) and index >= 0 and index <= @largest and is_binary(code) do
    notebook = Map.get(@notebooks, slug)
    order = Map.get(message, "order")

    cond do
      notebook == nil ->
        {failed(index, "There is no notebook #{slug}."), session, scene}

      not order?(order, index) ->
        {failed(index, @cell), session, scene}

      not Fork.on?() ->
        {failed(index, "A notebook runs only where the VM is your own: open this page on #{Fork.pages()}"), session,
         scene}

      true ->
        {session, scene} = same(session, scene, slug)
        {above, below} = around(order, index, session.bindings)
        bindings = before(session.bindings, above)
        free = free?()
        own = Map.put(if(scene, do: scene.session, else: %{world: nil}), :free, free)
        serve = {&serve(notebook, &1, &2), scene}

        case Eval.evaluate_cell(notebook.language, code, bindings, own, serve) do
          {{:ok, value, variables}, output, scene} ->
            names = Eval.names(notebook.language, code)
            {session, stale} = ran(session, index, below, bindings, variables, names)
            reply = %{index: index, ok: true, value: value(notebook.language, value), output: output, stale: stale}
            {reply, session, scene}

          # A cell with an error keeps no variables, also not those of its
          # run before: the cells below it get the variables above it.
          {{:error, errors}, output, scene} ->
            reply = %{
              index: index,
              ok: false,
              output: output,
              errors: for(e <- errors, do: %{line: e.line || :null, text: words(e.text, free)})
            }

            {reply, forget(session, index), scene}
        end
    end
  end

  def cell(session, scene, _message), do: {failed(0, @cell), session, scene}

  @doc "Stop the world of a notebook, and clear its variables."
  @spec reset(session(), map() | nil) :: session()
  def reset(session, scene) do
    if scene, do: BoidsExamples.Scene.stop(scene, keep: false)
    %{session | bindings: %{}, uses: %{}, wrote: %{}}
  end

  defp failed(index, text), do: %{index: index, ok: false, errors: [%{line: :null, text: text}]}

  @browser "On GitHub Pages, in the VM of your browser, a notebook has no such limit."

  # The texts of the allowlist tell of a fork: here, it is a notebook. A
  # call that the allowlist refuses runs in the browser.
  defp words(text, free) do
    text = Regex.replace(~r/\b(a|A|the|this) fork\b/, text, "\\1 notebook")

    if not free and text =~ ~r/is not allowed in a notebook|A notebook sends no messages|does not come from the code/,
      do: text <> " " <> @browser,
      else: text
  end

  # A cell of another notebook: the session starts again.
  defp same(%{slug: slug} = session, scene, slug), do: {session, scene}

  defp same(session, scene, slug), do: {%{reset(session, scene) | slug: slug}, nil}

  defp forget(session, index) do
    %{
      session
      | bindings: Map.delete(session.bindings, index),
        uses: Map.delete(session.uses, index),
        wrote: Map.delete(session.wrote, index)
    }
  end

  # The order of the cells: a list of numbers, with the number of the cell.
  defp order?(nil, _index), do: true

  defp order?(order, index) when is_list(order) and length(order) <= @most do
    Enum.all?(order, &(is_integer(&1) and &1 >= 0 and &1 <= @largest)) and index in order and
      length(Enum.uniq(order)) == length(order)
  end

  defp order?(_order, _index), do: false

  # The cells above the cell and the cells below it, from the top. With
  # no order, the cells that ran are in the order of their numbers.
  defp around(nil, index, bindings) do
    numbers = bindings |> Map.keys() |> Enum.sort()
    {Enum.filter(numbers, &(&1 < index)), Enum.filter(numbers, &(&1 > index))}
  end

  defp around(order, index, _bindings) do
    {above, [^index | below]} = Enum.split_while(order, &(&1 != index))
    {above, below}
  end

  # The variables of the nearest cell above this one that ran.
  defp before(bindings, above), do: above |> Enum.reverse() |> Enum.find_value([], &Map.get(bindings, &1))

  # A cell ran: its variables, and the variables that it changed (from
  # its run before, else from its input) go to the cells below it that
  # ran: the last run wins, as in a shell. The cells above it do not see
  # them. The cells below it that use a changed variable are stale.
  defp ran(session, index, below, input, variables, names) do
    previous = Map.get(session.bindings, index, input)
    changed = for {name, value} <- variables, List.keyfind(previous, name, 0) != {name, value}, do: {name, value}

    bindings =
      below
      |> Enum.filter(&Map.has_key?(session.bindings, &1))
      |> Enum.reduce(session.bindings, fn n, acc -> Map.update!(acc, n, &Keyword.merge(&1, changed)) end)
      |> Map.put(index, variables)

    session = %{
      session
      | bindings: bindings,
        uses: Map.put(session.uses, index, for({name, _value} <- input, MapSet.member?(names, name), do: name)),
        wrote:
          Map.put(
            session.wrote,
            index,
            for({name, value} <- variables, List.keyfind(input, name, 0) != {name, value}, do: name)
          )
    }

    {session, stale(session, below, MapSet.new(changed, &elem(&1, 0)))}
  end

  # The cells below that ran and use a changed variable, from the top: a
  # stale cell makes its variables stale too.
  defp stale(session, below, changed) do
    {stale, _changed} =
      Enum.reduce(below, {[], changed}, fn n, {stale, changed} ->
        if Enum.any?(Map.get(session.uses, n, []), &MapSet.member?(changed, &1)),
          do: {[n | stale], MapSet.union(changed, MapSet.new(Map.get(session.wrote, n, [])))},
          else: {stale, changed}
      end)

    Enum.reverse(stale)
  end

  # The value of a cell as a text, as IEx or the Erlang shell shows it.
  defp value("elixir", value), do: inspect(value, pretty: true, width: 64, limit: 25, printable_limit: 400)
  defp value("erlang", value), do: IO.chardata_to_string(:io_lib.format(~c"~tP", [value, 25]))

  # A request of a cell, in the process of the socket: the scene now
  # gives the reply and the new scene.
  defp serve(notebook, {:start_world, options}, now), do: world(notebook.look, options, now)
  defp serve(_notebook, {:game, game, steps}, now), do: game(now, game, steps)

  # The game of the world of the notebook: the game before it stops,
  # with no error, and the Director of a fork runs the new steps.
  defp game(nil, _game, _steps), do: {{:error, "The notebook has no world yet."}, nil}

  defp game(%{session: %{table: table} = session} = scene, game, steps) do
    stop_game(scene.director)
    :ets.insert(table, [{:game, game}, {:error, nil}])
    Fork.Warden.view(table, game)
    {:ok, %{scene | director: Fork.Director.start(session, steps, game)}}
  end

  defp stop_game(nil), do: :ok

  defp stop_game(director) do
    ref = Process.monitor(director)
    send(director, :stop)

    receive do
      {:DOWN, ^ref, :process, _pid, _reason} -> :ok
    after
      1000 ->
        Process.demonitor(ref, [:flush])
        Process.exit(director, :kill)
        :ok
    end
  end

  # The start of the world of the notebook, in the process of the socket
  # (a request of the cell): the scene before it stops.
  defp world(look, options, before) do
    with {:ok, box, wrap} <- bounds(options),
         {:ok, spec} <- Fork.spec(Map.merge(look, %{box: box, wrap: wrap, boids: []})) do
      if before, do: BoidsExamples.Scene.stop(before, keep: true)

      case BoidsExamples.Scene.start(__MODULE__, spec) do
        {:ok, scene} -> {{:ok, scene.session.server, scene.session}, scene}
        {:error, text} -> {{:error, text}, nil}
      end
    else
      {:error, text} -> {{:error, text}, before}
    end
  end

  @bounds "In a notebook, boids:start_world/1 takes bounds: {{0, 0}, {Width, Height}}, each from 40 to 400, and wrap: true or false."

  defp bounds(options) when is_list(options) do
    if Keyword.keyword?(options), do: bounds(Map.new(options)), else: {:error, @bounds}
  end

  defp bounds(%{bounds: {{0, 0}, {width, height}}} = options)
       when is_number(width) and is_number(height) and width >= 40 and width <= 400 and height >= 40 and height <= 400 do
    wrap = Map.get(options, :wrap, false)

    if Map.keys(options) -- [:bounds, :wrap] == [] and is_boolean(wrap),
      do: {:ok, {width, height}, wrap},
      else: {:error, @bounds}
  end

  defp bounds(_options), do: {:error, @bounds}
end
