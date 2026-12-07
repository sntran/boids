defmodule BoidsExamples.Showcase do
  @moduledoc """
  The pages of the examples. `/examples` is a grid of cards: the games
  (`BoidsExamples.Game.all/0`), and the card "Create your own" for the
  playground. And
  `/examples/SLUG` is the page of a game (`page/0` of its module), with
  the button Fork for a game with a fork, `/examples/SLUG/fork` the
  scripts of that fork (or of a chapter of the tutorial,
  `/examples/tutorial-N/fork`), and `/examples/playground` the
  playground. An old
  address moves to its new address (301): `/showcases/SLUG` to
  `/examples/SLUG`.
  """
  @behaviour :cowboy_handler
  alias BoidsExamples.{Card, Fork, Tutorial}

  @impl true
  def init(request, {:moved, to}) do
    to = String.replace(to, ":game", :cowboy_req.binding(:game, request, ""))
    {:ok, :cowboy_req.reply(301, %{"location" => BoidsExamples.Page.base() <> to}, request), nil}
  end

  def init(request, :index) do
    {:ok, html(request, 200, index()), :index}
  end

  def init(request, :playground) do
    {:ok, html(request, 200, playground()), :playground}
  end

  def init(request, :fork) do
    slug = :cowboy_req.binding(:game, request)

    request =
      case {BoidsExamples.Game.find(slug), Tutorial.find(slug)} do
        {nil, nil} ->
          :cowboy_req.reply(404, %{"content-type" => "text/plain"}, "There is no such game.", request)

        {nil, chapter} ->
          title = "Penguin Trek #{chapter.number}: #{chapter.title}"
          body = :json.encode(Map.merge(Tutorial.scripts(chapter), %{"slug" => slug, "title" => title}))
          :cowboy_req.reply(200, %{"content-type" => "application/json"}, body, request)

        {module, _chapter} ->
          case Fork.scripts(module) do
            nil ->
              :cowboy_req.reply(404, %{"content-type" => "text/plain"}, "This game has no fork.", request)

            scripts ->
              body = :json.encode(Map.merge(scripts, %{"slug" => slug, "title" => module.info().title}))
              :cowboy_req.reply(200, %{"content-type" => "application/json"}, body, request)
          end
      end

    {:ok, request, :fork}
  end

  def init(request, state) do
    slug = :cowboy_req.binding(:game, request)

    request =
      case slug && BoidsExamples.Game.find(slug) do
        nil -> :cowboy_req.reply(404, %{"content-type" => "text/plain"}, "There is no such game.", request)
        module -> html(request, 200, page(module))
      end

    {:ok, request, state}
  end

  @doc """
  The page of a game. A game with a fork gets the button Fork beside its
  title: to the fork in the playground, or to the same fork on GitHub
  Pages when code forks are off here (`BoidsExamples.Fork.on?/0`).
  """
  def page(module) do
    if Fork.scripts(module) do
      link = ~s(<a class="button" href="#{Fork.address(module.info().slug)}" data-fork>Fork</a>)

      String.replace(
        module.page(),
        ~r{<h1>(.*?)</h1>},
        ~s(<div class="flex flex-wrap items-center justify-between gap-3"><h1>\\1</h1>#{link}</div>),
        global: false
      )
    else
      module.page()
    end
  end

  @doc """
  The page of the playground, with the forks of the games as data: the
  slug and the title of each one, the chapters of the tutorial
  (`BoidsExamples.Tutorial`), the setting of the forks here, and the site
  of GitHub Pages.
  """
  def playground do
    forks =
      for game <- BoidsExamples.Game.all(), Fork.scripts(game) do
        %{slug: game.info().slug, title: game.info().title}
      end

    chapters = for chapter <- Tutorial.all(), do: %{slug: chapter.slug, title: "#{chapter.number}. #{chapter.title}"}
    data = :json.encode(%{forks: forks, chapters: chapters, on: Fork.on?(), pages: Fork.pages()})
    # JSON in a script element: no "<" can end the element.
    data = data |> IO.iodata_to_binary() |> String.replace("<", "\\u003c")

    Path.join(:code.priv_dir(:boids_examples), "playground.html")
    |> File.read!()
    |> String.replace("<!-- forks -->", ~s(<script type="application/json" id="forks">#{data}</script>))
  end

  @doc """
  The page of the list of the games: a grid of cards (`BoidsExamples.Card`),
  one for each game, and the last card "Create your own", for the
  playground. Below the cards, a list of the notebooks
  (`BoidsExamples.Notebook`).
  """
  def index do
    template = File.read!(Path.join(:code.priv_dir(:boids_examples), "examples.html"))
    cards = Enum.map(BoidsExamples.Game.all(), &game/1) ++ [own()]

    template
    |> String.replace("<!-- games -->", Card.grid(cards))
    |> String.replace("<!-- notebooks -->", notebooks())
  end

  defp notebooks do
    escape = &BoidsExamples.Markdown.escape/1

    items =
      for {slug, notebook} <- Enum.sort(BoidsExamples.Notebook.all()) do
        ~s(<li><a href="/notebooks/#{slug}">#{escape.(notebook.title)}</a>: #{escape.(notebook.summary)}</li>)
      end

    ~s(<ul class="max-w-[66ch]">) <> Enum.join(items) <> "</ul>"
  end

  defp game(module) do
    %{slug: slug, title: title, tag: tag, pitch: pitch, shows: shows, icon: icon} = module.info()

    Card.card(%{
      href: "/examples/#{slug}",
      title: title,
      text: pitch,
      icon: icon,
      tag: tag,
      shows: shows,
      action: "Play",
      fork: if(Fork.scripts(module), do: Fork.address(slug))
    })
  end

  # The card of the playground: a dashed edge, and an icon of a new flock.
  defp own do
    Card.card(%{
      href: "/examples/playground",
      title: "Create your own",
      text: "Write the rules of your own flock, and see it fly.",
      icon:
        ~S(<rect class="fill-cool" x="25" y="12" width="6" height="32" rx="2"/>) <>
          ~S(<rect class="fill-cool" x="12" y="25" width="32" height="6" rx="2"/>) <>
          ~S(<path class="fill-boid" d="M14 14 L6 17 L8 14 L6 11 Z"/><path class="fill-boid" d="M50 44 L42 47 L44 44 L42 41 Z"/>) <>
          ~S(<path class="fill-warm" d="M50 12 L42 15 L44 12 L42 9 Z"/>),
      tag: "Playground",
      action: "Open",
      class: "border-dashed"
    })
  end

  # A page, with the base path of the VM (BoidsExamples.Page).
  defp html(request, status, body) do
    :cowboy_req.reply(status, %{"content-type" => "text/html; charset=utf-8"}, BoidsExamples.Page.html(body), request)
  end
end
