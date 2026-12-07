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

  The keys `ground` and `kinds` are those of the spec of a fork
  (`BoidsExamples.Fork`). A boid has the kind of its group, else the
  first kind. With `"keys": true`, the page shows the arrows when the
  world starts, and a rule of a boid gets the arrows that are down in
  `Seen` (`Map.get(seen, :keys, [])`), as in a fork.

  ## A cell

  - The page sends `{"cell": {"notebook": SLUG, "index": N, "code":
    TEXT}}` on the socket of the scene `notebook`, and gets `{"cell":
    {"index": N, "ok": true, "value": TEXT}}`, or `"ok": false` with
    `"errors"` (each with its line). `{"reset": true}` stops the world and
    clears the variables.
  - A cell runs as the code of a fork (`BoidsExamples.Fork.Eval`, with
    the allowlist and the budget of 5 seconds and 32 MB), with the
    variables of the cells before it: a cell gets the variables of the
    nearest cell above it that ran with no error. When a cell runs, the
    variables that it changes also go to the cells below it that ran:
    the last run wins, as in a shell.
  - `:boids.start_world/1` in a cell starts the world of the page, with
    `bounds: {{0, 0}, {Width, Height}}` (each from 40 to 400) and `wrap`.
    It gives `{:ok, World}`, the process of the world. A second call
    stops the world before it. The page then draws the new world.
  - The other functions of the library for a world work as in a fork, on
    that world only. `:boids.add/2` starts a boid with the budgets of a
    boid of a fork, also with `decide` and `act` (`BoidsExamples.Fork.Boid`).
  - `Mix.install([{:boids, "~> 0.1"}])` does nothing: the page has the
    library. The same cell installs it on a computer.

  Notebooks run only where code forks run (`BoidsExamples.Fork.on?/0`):
  in the browser of the visitor (GitHub Pages), and on a computer with
  `BOIDS_FORKS=code`. Elsewhere, the page shows the cells as text, with a
  link to the same page on GitHub Pages.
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

    look = %{ground: atom.(Map.get(header, "ground", "none")), kinds: kinds}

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

  @impl :cowboy_handler
  def init(request, state) do
    slug = :cowboy_req.binding(:notebook, request)

    case html(slug) do
      nil ->
        {:ok, :cowboy_req.reply(404, %{"content-type" => "text/plain"}, "There is no such notebook.", request), state}

      body ->
        body = String.replace(body, "<!-- on -->", if(Fork.on?(), do: "true", else: "false"))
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

  @typedoc "The variables of a notebook of a socket: the notebook, and the variables after each cell that ran."
  @type session :: %{slug: String.t() | nil, bindings: %{non_neg_integer() => list()}}

  @doc "A session with no notebook yet."
  @spec session() :: session()
  def session, do: %{slug: nil, bindings: %{}}

  @doc """
  Run a cell for the socket of a page: `{Reply, Session, Scene}`. The
  scene is the world of the notebook (or nil): a new scene when the cell
  started a world. The socket sends the header of a new scene, then the
  reply.
  """
  @spec cell(session(), map() | nil, map()) :: {map(), session(), map() | nil}
  def cell(session, scene, %{"notebook" => slug, "index" => index, "code" => code})
      when is_binary(slug) and is_integer(index) and index >= 0 and is_binary(code) do
    notebook = Map.get(@notebooks, slug)

    cond do
      notebook == nil ->
        {failed(index, "There is no notebook #{slug}."), session, scene}

      not Fork.on?() ->
        {failed(index, "A notebook runs only where the VM is your own: open this page on #{Fork.pages()}"), session,
         scene}

      true ->
        {session, scene} = same(session, scene, slug)
        bindings = before(session.bindings, index)
        own = if scene, do: scene.session, else: %{world: nil}
        serve = {fn {:start_world, options}, now -> world(notebook.look, options, now) end, scene}

        case Eval.evaluate_cell(notebook.language, code, bindings, own, serve) do
          {{:ok, value, variables}, scene} ->
            reply = %{index: index, ok: true, value: value(notebook.language, value)}
            {reply, %{session | bindings: ran(session.bindings, index, bindings, variables)}, scene}

          # A cell with an error keeps no variables, also not those of its
          # run before: the cells below it get the variables above it.
          {{:error, errors}, scene} ->
            reply = %{
              index: index,
              ok: false,
              errors: for(e <- errors, do: %{line: e.line || :null, text: words(e.text)})
            }

            {reply, %{session | bindings: Map.delete(session.bindings, index)}, scene}
        end
    end
  end

  def cell(session, scene, _message), do: {failed(0, "A cell is {notebook, index, code}."), session, scene}

  @doc "Stop the world of a notebook, and clear its variables."
  @spec reset(session(), map() | nil) :: session()
  def reset(session, scene) do
    if scene, do: BoidsExamples.Scene.stop(scene, keep: false)
    %{session | bindings: %{}}
  end

  defp failed(index, text), do: %{index: index, ok: false, errors: [%{line: :null, text: text}]}

  # The texts of the allowlist tell of a fork: here, it is a notebook.
  defp words(text), do: Regex.replace(~r/\b(a|A|the|this) fork\b/, text, "\\1 notebook")

  # A cell of another notebook: the session starts again.
  defp same(%{slug: slug} = session, scene, slug), do: {session, scene}

  defp same(session, scene, slug), do: {%{reset(session, scene) | slug: slug}, nil}

  # A cell ran: its variables, and the variables that it changed (from
  # its run before, else from its input) go to the cells below it that
  # ran: the last run wins, as in a shell. The cells above it do not see
  # them.
  defp ran(bindings, index, input, variables) do
    before = Map.get(bindings, index, input)
    changed = for {name, value} <- variables, List.keyfind(before, name, 0) != {name, value}, do: {name, value}

    bindings
    |> Map.new(fn {n, list} -> if n > index, do: {n, Keyword.merge(list, changed)}, else: {n, list} end)
    |> Map.put(index, variables)
  end

  # The variables of the nearest cell above this one that ran.
  defp before(bindings, index) do
    case for({n, variables} <- bindings, n < index, do: {n, variables}) do
      [] -> []
      list -> list |> Enum.max_by(&elem(&1, 0)) |> elem(1)
    end
  end

  # The value of a cell as a text, as IEx or the Erlang shell shows it.
  defp value("elixir", value), do: inspect(value, pretty: true, width: 64, limit: 25, printable_limit: 400)
  defp value("erlang", value), do: IO.chardata_to_string(:io_lib.format(~c"~tP", [value, 25]))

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
