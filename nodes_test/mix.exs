defmodule NodesTest.MixProject do
  use Mix.Project

  # A test, and not a part of the library or of the site: one world of
  # boids on two Erlang nodes, each node a VM of BEAM.com in a Durable
  # Object of workerd (wrangler dev). See README.md.
  def project do
    [
      app: :nodes_test,
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: [{:boids, path: ".."}]
    ]
  end

  def application do
    [mod: {NodesTest.Application, []}, extra_applications: [:logger, :runtime_tools]]
  end
end
