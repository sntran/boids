defmodule BoidsExamples.Application do
  @moduledoc """
  The site of boids: the README and the pages of `docs/`
  (`BoidsExamples.Docs`), the showcases (`BoidsExamples.Showcase`), the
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
           {"/showcases", BoidsExamples.Showcase, :index},
           {"/showcases/:game", BoidsExamples.Showcase, []},
           # The addresses of the first version of the site.
           {"/game", BoidsExamples.Showcase, {:moved, "/showcases/rock-patrol"}},
           {"/flight", BoidsExamples.Showcase, {:moved, "/showcases/long-flight"}},
           {"/playground", BoidsExamples.Page, "playground.html"},
           {"/assets/[...]", :cowboy_static, {:priv_dir, :boids_examples, "assets"}},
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
