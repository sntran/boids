defmodule BoidsExamples.Application do
  @moduledoc """
  The site of boids: the README and the pages of `docs/`
  (`BoidsExamples.Docs`), the examples (`BoidsExamples.Showcase`), the
  playground, and one WebSocket for each scene that a visitor sees. The
  server listens on `PORT` (default 4000).
  """
  use Application

  @impl true
  def start(_type, _args) do
    port = String.to_integer(System.get_env("PORT", "4000"))

    dispatch =
      :cowboy_router.compile([
        {:_,
         [
           # Each page gets the base path of the VM (BoidsExamples.Page).
           # The README and the pages of docs/ (BoidsExamples.Docs).
           {"/", BoidsExamples.Docs, :home},
           {"/docs", BoidsExamples.Docs, :index},
           {"/docs/:page", BoidsExamples.Docs, :page},
           # The examples: the list of the games, the playground, and a game.
           {"/examples", BoidsExamples.Showcase, :index},
           {"/examples/playground", BoidsExamples.Showcase, :playground},
           {"/examples/:game", BoidsExamples.Showcase, []},
           # The scripts of the fork of a game (BoidsExamples.Fork), as JSON.
           {"/examples/:game/fork", BoidsExamples.Showcase, :fork},
           {"/notebooks/:notebook", BoidsExamples.Notebook, []},
           # The addresses of the versions of the site before.
           {"/showcases", BoidsExamples.Showcase, {:moved, "/examples"}},
           {"/showcases/:game", BoidsExamples.Showcase, {:moved, "/examples/:game"}},
           {"/playground", BoidsExamples.Showcase, {:moved, "/examples/playground"}},
           {"/game", BoidsExamples.Showcase, {:moved, "/examples/rock-patrol"}},
           {"/flight", BoidsExamples.Showcase, {:moved, "/examples/long-flight"}},
           # All the MIME types: the short list has no font (fonts/*.woff2).
           {"/assets/[...]", :cowboy_static,
            {:priv_dir, :boids_examples, "assets", [{:mimetypes, :cow_mimetypes, :all}]}},
           # The icon of the site: a browser asks for it with no link to it.
           {"/favicon.ico", :cowboy_static, {:priv_file, :boids_examples, "assets/icon.svg"}},
           {"/ws/:scene", BoidsExamples.Socket, []}
         ]}
      ])

    BoidsExamples.Scene.setup()
    # The line of the visitors starts before the first visitor.
    {:ok, supervisor} =
      Supervisor.start_link([BoidsExamples.Line], strategy: :one_for_one, name: BoidsExamples.Supervisor)

    {:ok, _} = :cowboy.start_clear(:boids_examples_http, [port: port], %{env: %{dispatch: dispatch}})
    {:ok, supervisor}
  end
end
