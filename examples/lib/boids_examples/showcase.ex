defmodule BoidsExamples.Showcase do
  @moduledoc """
  The pages of the examples. `/examples` is a grid of cards: the games
  (`BoidsExamples.Game.all/0`), and the card "Create your own" for the
  playground. And
  `/examples/SLUG` is the page of a game (`page/0` of its module). An old
  address moves to its new address (301): `/showcases/SLUG` to
  `/examples/SLUG`.
  """
  @behaviour :cowboy_handler
  alias BoidsExamples.Card

  @impl true
  def init(request, {:moved, to}) do
    to = String.replace(to, ":game", :cowboy_req.binding(:game, request, ""))
    {:ok, :cowboy_req.reply(301, %{"location" => BoidsExamples.Page.base() <> to}, request), nil}
  end

  def init(request, :index) do
    {:ok, html(request, 200, index()), :index}
  end

  def init(request, state) do
    slug = :cowboy_req.binding(:game, request)

    request =
      case slug && BoidsExamples.Game.find(slug) do
        nil -> :cowboy_req.reply(404, %{"content-type" => "text/plain"}, "There is no such game.", request)
        module -> html(request, 200, module.page())
      end

    {:ok, request, state}
  end

  @doc """
  The page of the list of the games: a grid of cards (`BoidsExamples.Card`),
  one for each game, and the last card "Create your own", for the
  playground.
  """
  def index do
    template = File.read!(Path.join(:code.priv_dir(:boids_examples), "examples.html"))
    cards = Enum.map(BoidsExamples.Game.all(), &game(&1.info())) ++ [own()]
    String.replace(template, "<!-- games -->", Card.grid(cards))
  end

  defp game(%{slug: slug, title: title, tag: tag, pitch: pitch, shows: shows, icon: icon}) do
    Card.card(%{
      href: "/examples/#{slug}",
      title: title,
      text: pitch,
      icon: icon,
      tag: tag,
      shows: shows,
      action: "Play"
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
