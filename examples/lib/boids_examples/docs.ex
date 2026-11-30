defmodule BoidsExamples.Docs do
  @moduledoc """
  The documentation of the library on the site: the README of the
  repository at `/`, the list of the pages of `docs/` at `/docs`, and
  each file `docs/NAME.md` at `/docs/NAME`.

  - The pages are HTML when the app compiles (`BoidsExamples.Markdown`).
    The files are `@external_resource`: a change of the README or of a
    page compiles this module again, and a new file of `docs/` too
    (`__mix_recompile__?/0`). The release has the HTML, and needs no
    file of the repository at run time (the app also runs in
    WebAssembly).
  - The home page is the README in `priv/index.html`, and all its text
    is the boids of the scene of the words (`words.js`), but its tables.
  - A page of `docs/` is in `priv/doc.html`, with the list of the pages.
    The order of the pages is the order of the list of the
    documentation in the README; a page that is not in that list comes
    last.
  - Each page goes through `BoidsExamples.Page.html/1` (the base path).
  """
  @behaviour :cowboy_handler
  alias BoidsExamples.Markdown

  @root Path.expand("../../..", __DIR__)
  @readme Path.join(@root, "README.md")
  @files @root |> Path.join("docs/*.md") |> Path.wildcard() |> Enum.sort()
  @priv Path.expand("../../priv", __DIR__)

  @external_resource @readme
  for file <- @files, do: @external_resource(file)
  @external_resource Path.join(@priv, "index.html")
  @external_resource Path.join(@priv, "doc.html")

  @doc false
  # A new file in docs/, or a file that went: compile the pages again.
  def __mix_recompile__? do
    @root |> Path.join("docs/*.md") |> Path.wildcard() |> Enum.sort() != @files
  end

  # The pages of docs/: the order of the links of the list in the README
  # (a line "- [Title](docs/NAME.md): ..."), then the others by name.
  @readme_text File.read!(@readme)
  @listed for [_, name] <- Regex.scan(~r/^- \[[^\]]+\]\(docs\/([a-z_]+)\.md\)/m, @readme_text), do: name
  @names Enum.sort_by(
           Enum.map(@files, &Path.basename(&1, ".md")),
           &{Enum.find_index(@listed, fn name -> name == &1 end) || length(@listed), &1}
         )
  @pages for name <- @names,
             do:
               {name,
                Markdown.render(File.read!(Path.join(@root, "docs/#{name}.md")),
                  path: "docs/#{name}.md",
                  root: @root
                )}
  @home Markdown.render(@readme_text, path: "README.md", root: @root, flock: true)

  # --- The HTML of the pages, when the app compiles ----------------------

  escape = &Markdown.escape/1

  fill = fn template, values ->
    Enum.reduce(values, template, fn {key, value}, html -> String.replace(html, "<!-- #{key} -->", value) end)
  end

  # The list of the pages beside a page, with the page that shows.
  aside = fn current ->
    items =
      for {name, %{title: title}} <- @pages do
        mark = if name == current, do: ~s( aria-current="page"), else: ""
        ~s(        <li><a href="/docs/#{name}"#{mark}>#{escape.(title)}</a></li>)
      end

    """
        <aside class="sticky top-4 border-l border-line pl-[18px] text-md max-[860px]:static max-[860px]:border-t max-[860px]:border-l-0 max-[860px]:pt-4 max-[860px]:pl-0" aria-label="The pages of the documentation">
          <h2 class="mb-2.5 font-body text-sm leading-[normal] font-medium tracking-[0.07em] uppercase"><a class="text-muted no-underline" href="/docs">The documentation</a></h2>
          <ul class="flex flex-col gap-[7px] [&_a]:text-muted [&_a]:no-underline [&_a]:hover:text-ink [&_a]:aria-[current=page]:font-semibold [&_a]:aria-[current=page]:text-ink">
    #{Enum.join(items, "\n")}
          </ul>
        </aside>\
    """
  end

  source = fn file ->
    ~s(The text of this page is <a href="https://github.com/sntran/boids/blob/main/#{file}"><code>#{file}</code></a> of the repository.)
  end

  template = File.read!(Path.join(@priv, "doc.html"))

  @html (for {name, page} <- @pages, into: %{} do
           {name,
            fill.(template, [
              {"title", escape.(page.title)},
              {"summary", escape.(page.summary)},
              {"aside", aside.(name)},
              {"source", source.("docs/#{name}.md")},
              {"page", page.html}
            ])}
         end)

  @index fill.(template, [
           {"title", "The documentation"},
           {"summary", "The pages of the documentation of boids, a library of flocks of boids for Erlang and Elixir."},
           {"aside", ""},
           {"source",
            ~s(The pages are the files of <a href="https://github.com/sntran/boids/tree/main/docs"><code>docs/</code></a> of the repository.)},
           {"page",
            """
            <h1 id="the-documentation">The documentation</h1>
            <p class="lead">The pages of the folder <code>docs/</code> of the repository. The <a href="/">README</a> tells what the library is, and how to start a first flock.</p>
            <ul class="list-none pl-0 *:border-t *:border-line *:pt-3.5 [&_li>a]:font-display [&_li>a]:text-lg [&_li>a]:font-semibold [&_li>a]:no-underline [&_li>p]:text-muted">
            #{Enum.map_join(@pages, "\n", fn {name, %{title: title, summary: summary}} -> ~s(  <li><a href="/docs/#{name}">#{escape.(title)}</a><p>#{escape.(summary)}</p></li>) end)}
            </ul>
            """}
         ])

  # The home page: the README, with the control of the motion after its
  # first paragraph.
  [lead, rest] = String.split(@home.html, "</p>", parts: 2)

  @root_page @priv
             |> Path.join("index.html")
             |> File.read!()
             |> fill.([{"summary", escape.(@home.summary)}, {"lead", lead <> "</p>"}, {"readme", rest}])

  # --- The pages ---------------------------------------------------------

  @doc "The names of the pages of `docs/`, in the order of the list of the README."
  @spec names() :: [String.t()]
  def names, do: @names

  @doc "The title, the summary and the ids of the headings of each page: the README (`\"README\"`) and the pages of `docs/`."
  @spec pages() :: %{String.t() => map()}
  def pages do
    Map.new([{"README", @home} | @pages], fn {name, page} -> {name, Map.take(page, [:title, :summary, :ids])} end)
  end

  @doc "The HTML of the home page, of the list of the pages (`:index`), or of a page of `docs/` (nil for no such page)."
  @spec html(:home | :index | String.t()) :: String.t() | nil
  def html(:home), do: @root_page
  def html(:index), do: @index
  def html(name) when is_binary(name), do: Map.get(@html, name)

  @impl true
  def init(request, :page) do
    case html(:cowboy_req.binding(:page, request)) do
      nil -> {:ok, :cowboy_req.reply(404, %{"content-type" => "text/plain"}, "There is no such page.", request), :page}
      body -> {:ok, reply(request, body), :page}
    end
  end

  def init(request, page), do: {:ok, reply(request, html(page)), page}

  defp reply(request, body) do
    :cowboy_req.reply(200, %{"content-type" => "text/html; charset=utf-8"}, BoidsExamples.Page.html(body), request)
  end
end
