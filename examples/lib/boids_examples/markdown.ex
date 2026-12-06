defmodule BoidsExamples.Markdown do
  @moduledoc """
  Markdown to HTML, for the documentation on the site
  (`BoidsExamples.Docs`). It runs when the app compiles: the release has
  the HTML, and not Earmark (a dependency with `runtime: false`).

  - Earmark parses the Markdown (`Earmark.Parser.as_ast/2`). This module
    writes the HTML, and escapes each text and each value of an
    attribute: the HTML of a page comes only from this module.
  - Each heading gets an `id`, as on GitHub: the text in lower case, with
    no sign but `-` and `_`, and `-` for each space. A second heading
    with the same text gets `-1`, a third `-2`. So a link
    `fields.md#the-limit` goes to the same place on GitHub and on the
    site.
  - A link to a file of the repository goes to its page:
    `README.md` to `/`, `docs/NAME.md` to `/docs/NAME` (from `docs/`,
    also `NAME.md`), with its anchor. A link to another file (the
    CHANGELOG, `examples/README.md`, `src/...`) goes to its page on
    GitHub. A link to the site (`https://boids.mkfifo.workers.dev/PATH`)
    goes to `PATH`, so that it stays on the site of a visitor (the static
    site of GitHub Pages).
  - A table is in `<div class="wide">`, which scrolls on a small screen.
  - The first paragraph has the class `lead`.
  - With `cells: true` (a notebook, `BoidsExamples.Notebook`), a block
    of code in Elixir or in Erlang at the top of the page is a cell: a
    `<div class="cell">` with the code in a `<textarea>`, a button Run,
    and a place for the value. The page gets the list of the cells.
  - With `flock: true` (the home page), each part of the text gets its
    kind for the scene of the words (`data-flock`, see `words.js`): a
    heading is a `title`, a paragraph is `prose`, and an item of a list
    with no block in it is a `note` (its first word leads). A table and a
    block of code stay still: their words are not boids.
    The table of the section "The rules" is `rules`: each of its rows
    acts out its rule (`BoidsExamples.Scenes.Rules`). It is not in a part
    that scrolls, so its words can move out of the row.
  """

  @github "https://github.com/sntran/boids"
  @site "https://boids.mkfifo.workers.dev"
  # The address of a file of the repository on GitHub.
  @files [@github <> "/blob/main/", @github <> "/tree/main/"]
  @void ~w(br hr img)
  @headings ~w(h1 h2 h3 h4 h5 h6)
  # The id of the heading of the section with the table of the rules.
  @rules "the-rules"

  @typedoc """
  A page: its title (the text of its first heading), its summary (the
  text of its first paragraph), its HTML, the ids of its headings, and
  its cells (with `cells: true`: the language and the code of each cell).
  """
  @type page :: %{
          title: String.t(),
          summary: String.t(),
          html: String.t(),
          ids: [String.t()],
          cells: [%{language: String.t(), code: String.t()}]
        }

  @doc """
  The page of a Markdown file. The options:

  - `path`: the path of the file in the repository, for example
    `"docs/world.md"` (it gives the place of its relative links);
  - `root`: the directory of the repository (a link to a directory goes
    to its tree on GitHub);
  - `flock`: `true` gives the kind of each part of the text (the home
    page);
  - `cells`: `true` makes each block of Elixir or Erlang code at the top
    of the page a cell (a notebook).
  """
  @spec render(String.t(), keyword()) :: page()
  def render(markdown, options) do
    path = Keyword.fetch!(options, :path)

    ast =
      case Earmark.Parser.as_ast(markdown, gfm: true) do
        {:ok, ast, _messages} -> lead(ast)
        {:error, _ast, messages} -> raise ArgumentError, "#{path}: #{inspect(messages)}"
      end

    state = %{
      path: path,
      root: Keyword.get(options, :root, "."),
      flock: Keyword.get(options, :flock, false),
      cells: if(Keyword.get(options, :cells, false), do: [], else: nil),
      inside: false,
      ids: %{},
      order: []
    }

    {html, state} = nodes(ast, state)

    %{
      title: find(ast, "h1"),
      summary: find(ast, "p"),
      html: IO.iodata_to_binary(html),
      ids: Enum.reverse(state.order),
      cells: Enum.reverse(state.cells || [])
    }
  end

  @doc "The id of a heading with this text, as on GitHub (with no `-1` for a second heading)."
  @spec slug(String.t()) :: String.t()
  def slug(text) do
    text
    |> String.downcase()
    |> String.replace(~r/[^\p{L}\p{M}\p{N}\p{Pc} -]/u, "")
    |> String.replace(" ", "-")
  end

  @doc """
  The address of a link of the file `path`, on the site: an address of
  the site, a page of GitHub, or the link with no change.
  """
  @spec href(String.t(), String.t(), String.t()) :: String.t()
  def href(link, path, root \\ ".")
  def href("#" <> _ = link, _path, _root), do: link
  def href(@site, _path, _root), do: "/"
  def href(@site <> "/" <> rest, _path, _root), do: "/" <> rest

  def href(link, path, root) do
    case Enum.find(@files, &String.starts_with?(link, &1)) do
      nil ->
        if link =~ ~r/^([a-z][a-z0-9+.-]*:|\/)/i, do: link, else: local(link, Path.dirname(path), root)

      prefix ->
        # A file of the repository on GitHub: its page on the site, if it has one.
        file = String.replace_prefix(link, prefix, "")
        if file |> String.split("#") |> hd() |> page?(), do: local(file, ".", root), else: link
    end
  end

  # A relative link: the file of the repository from the directory of the page.
  defp local(link, dir, root) do
    {file, anchor} =
      case String.split(link, "#", parts: 2) do
        [file, anchor] -> {file, "#" <> anchor}
        [file] -> {file, ""}
      end

    file = "/" |> Path.join(dir) |> Path.join(file) |> Path.expand() |> String.trim_leading("/")

    cond do
      file == "README.md" -> "/" <> anchor
      page?(file) -> "/docs/" <> Path.basename(file, ".md") <> anchor
      file == "" -> @github <> anchor
      File.dir?(Path.join(root, file)) -> "#{@github}/tree/main/#{file}#{anchor}"
      true -> "#{@github}/blob/main/#{file}#{anchor}"
    end
  end

  defp page?(file), do: file == "README.md" or file =~ ~r/^docs\/[^\/]+\.md$/

  # --- The HTML -----------------------------------------------------------

  defp nodes(list, state) do
    Enum.map_reduce(list, state, &node/2)
  end

  defp node(text, state) when is_binary(text), do: {escape(text), state}
  defp node({:comment, _attrs, _lines, _meta}, state), do: {"", state}

  # A cell of a notebook: a block of Elixir or Erlang code at the top of
  # the page.
  defp node(
         {"pre", _attrs, [{"code", [{"class", language}], [code], _}], _meta},
         %{cells: cells, inside: false} = state
       )
       when is_list(cells) and language in ["elixir", "erlang"] do
    n = length(cells)
    name = String.capitalize(language)
    rows = length(String.split(code, "\n"))

    html = [
      ~s(<div class="cell" data-cell="#{n}" data-language="#{language}">),
      ~s(<textarea class="code #{language}" rows="#{rows}" spellcheck="false" autocapitalize="off" aria-label="Cell #{n + 1}, in #{name}">),
      escape(code),
      ~s(</textarea><div class="cell-bar"><button class="main" type="button" data-run>Run</button>),
      ~s(<span class="cell-note" role="status"></span></div>),
      ~s(<pre class="output #{language}" hidden></pre></div>)
    ]

    {html, %{state | cells: [%{language: language, code: code} | cells]}}
  end

  defp node({tag, attrs, children, _meta}, state) do
    attrs = for {name, value} <- attrs, name != "style", do: {name, value}
    {attrs, state} = attributes(tag, attrs, children, state)
    {kind, state} = kind(tag, children, state)
    attrs = if kind, do: attrs ++ [{"data-flock", kind}], else: attrs
    # The parts of a part with a kind, and of a table, get no kind.
    inside = state.inside
    {inner, state} = nodes(children, %{state | inside: inside or kind != nil or tag == "table"})
    state = %{state | inside: inside}
    open = ["<", tag, Enum.map(attrs, fn {name, value} -> [" ", name, "=\"", escape(value), "\""] end), ">"]

    html =
      cond do
        tag in @void -> open
        tag == "table" and kind == nil -> [~s(<div class="wide">), open, inner, "</table></div>"]
        true -> [open, inner, "</", tag, ">"]
      end

    {html, state}
  end

  # The first paragraph of the page has the class lead.
  defp lead(ast) do
    case Enum.find_index(ast, &match?({"p", _attrs, _children, _meta}, &1)) do
      nil ->
        ast

      index ->
        List.update_at(ast, index, fn {"p", attrs, children, meta} ->
          {"p", [{"class", "lead"} | attrs], children, meta}
        end)
    end
  end

  # The id of a heading, and the address of a link.
  defp attributes(tag, attrs, children, state) when tag in @headings do
    base = slug(text(children))
    count = Map.get(state.ids, base, 0)
    id = if count == 0, do: base, else: "#{base}-#{count}"
    {[{"id", id} | attrs], %{state | ids: Map.put(state.ids, base, count + 1), order: [id | state.order]}}
  end

  defp attributes("a", attrs, _children, state) do
    {for(
       {name, value} <- attrs,
       do: if(name == "href", do: {name, href(value, state.path, state.root)}, else: {name, value})
     ), state}
  end

  defp attributes(_tag, attrs, _children, state), do: {attrs, state}

  # The kind of a part of the text, on the home page.
  defp kind(_tag, _children, %{flock: false} = state), do: {nil, state}
  defp kind(_tag, _children, %{inside: true} = state), do: {nil, state}
  defp kind(tag, _children, state) when tag in @headings, do: {"title", state}
  defp kind("p", _children, state), do: {"prose", state}

  # A table of the section of the rules: its rows act out the rules.
  defp kind("table", _children, %{order: [@rules | _]} = state), do: {"rules", state}

  defp kind("li", children, state) do
    if Enum.any?(children, &block?/1), do: {nil, state}, else: {"note", state}
  end

  defp kind(_tag, _children, state), do: {nil, state}

  defp block?({tag, _attrs, children, _meta}), do: tag in ~w(pre ul ol table) or Enum.any?(children, &block?/1)
  defp block?(_text), do: false

  # The text of a part, with no tags.
  defp text(list) when is_list(list), do: Enum.map_join(list, &text/1)
  defp text(text) when is_binary(text), do: text
  defp text({_tag, _attrs, children, _meta}), do: text(children)

  # The text of the first part with this tag, with each space and line
  # end as one space.
  defp find(ast, tag) do
    case first(ast, tag) do
      nil -> ""
      children -> children |> text() |> String.split() |> Enum.join(" ")
    end
  end

  defp first([], _tag), do: nil
  defp first([{tag, _attrs, children, _meta} | _rest], tag), do: children
  defp first([{_other, _attrs, children, _meta} | rest], tag) when is_list(children), do: first(children ++ rest, tag)
  defp first([_text | rest], tag), do: first(rest, tag)

  @doc ~S'The text, with `&`, `<`, `>` and `"` as entities: for a text or a value of an attribute.'
  @spec escape(String.t()) :: String.t()
  def escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
  end
end
