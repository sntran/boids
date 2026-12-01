defmodule BoidsExamples.Showcase do
  @moduledoc """
  The pages of the examples. `/examples` is the list of the games
  (`BoidsExamples.Game.all/0`), with a link to the playground, and
  `/examples/SLUG` is the page of a game (`page/0` of its module). An old
  address moves to its new address (301): `/showcases/SLUG` to
  `/examples/SLUG`.
  """
  @behaviour :cowboy_handler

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

  @doc "The page of the list of the games."
  def index do
    template = File.read!(Path.join(:code.priv_dir(:boids_examples), "examples.html"))
    String.replace(template, "<!-- games -->", Enum.map_join(BoidsExamples.Game.all(), "\n", &item(&1.info())))
  end

  # The utility classes of an item (Tailwind CSS: assets/css/site.css).
  @link "text-ink no-underline hover:text-cool focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-cool"
  @play "self-center rounded-[4px] bg-ink px-4 py-2 font-medium whitespace-nowrap text-panel no-underline " <>
          "focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-cool " <>
          "max-[560px]:col-start-2 max-[560px]:justify-self-start"

  defp item(%{slug: slug, title: title, tag: tag, pitch: pitch, shows: shows, icon: icon}) do
    """
        <li class="grid grid-cols-[56px_minmax(0,1fr)_auto] items-start gap-x-5 gap-y-1.5 border-t border-line py-5 last:border-b max-[560px]:grid-cols-[40px_minmax(0,1fr)]">
          <svg class="size-14 max-[560px]:size-10" viewBox="0 0 56 56" aria-hidden="true">#{icon}</svg>
          <div>
            <h2 class="mb-1"><a class="#{@link}" href="/examples/#{slug}">#{escape(title)}</a><span class="tag">#{escape(tag)}</span></h2>
            <p class="max-w-[64ch] text-ink">#{escape(pitch)}</p>
            <p class="mt-1.5 max-w-[64ch] text-md text-muted">Shows: #{escape(shows)}</p>
          </div>
          <a class="#{@play}" href="/examples/#{slug}">Play</a>
        </li>\
    """
  end

  defp escape(text) do
    text |> String.replace("&", "&amp;") |> String.replace("<", "&lt;") |> String.replace(">", "&gt;")
  end

  # A page, with the base path of the VM (BoidsExamples.Page).
  defp html(request, status, body) do
    :cowboy_req.reply(status, %{"content-type" => "text/html; charset=utf-8"}, BoidsExamples.Page.html(body), request)
  end
end
