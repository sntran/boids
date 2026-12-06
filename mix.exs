defmodule Boids.MixProject do
  use Mix.Project

  # The library is Erlang code (src/), for Erlang and for Elixir. Mix
  # builds it, runs its tests (ExUnit, test/) and makes its package.
  # rebar3 builds it too (rebar.config, src/boids.app.src).
  @version (fn ->
              {:ok, [{:application, :boids, props}]} =
                :file.consult(Path.expand("src/boids.app.src", __DIR__))

              to_string(props[:vsn])
            end).()

  @source_url "https://github.com/sntran/boids"

  def project do
    [
      app: :boids,
      version: @version,
      source_url: @source_url,
      language: :erlang,
      erlc_options: [:debug_info, :warnings_as_errors],
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps(),
      test_coverage: [
        summary: [threshold: 100],
        ignore_modules: [Boids.MembersSpec, ~r/TestBoids/, ~r/Boids\.Cluster/]
      ],
      description: "Boids: flocks of processes that sense, decide and act, with steering rules",
      package: package(),
      docs: docs()
    ]
  end

  def application do
    [mod: {:boids_app, []}, registered: [:boids_sup]]
  end

  # The replay of the code against the specifications (test/support).
  defp elixirc_paths(:test), do: ["test/support"]
  defp elixirc_paths(_), do: []

  defp deps do
    [
      {:stream_data, "~> 1.4", only: [:dev, :test]},
      # The specifications of the flows in TLA+ (specs/): their model
      # checks with the native checker of Accord (no Java), and the replay
      # of the code (the branch feat/native-tla-checker).
      {:accord,
       github: "sntran/accord",
       ref: "28bd66bbd218e2ac478c0b0e769a23ef0f8efae1",
       only: [:dev, :test],
       runtime: false},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false}
    ]
  end

  # The package has the library only: the pages of docs/ are its
  # documentation, and the README links to them. The examples and the
  # files that deploy their site are not a part of the library.
  defp package do
    [
      licenses: ["Apache-2.0"],
      links: %{"GitHub" => @source_url},
      files: ~w(src rebar.config mix.exs README.md docs CHANGELOG.md LICENSE)
    ]
  end

  # The pages of HexDocs: the README, the pages of docs/ in the order of
  # the list of the README, the CHANGELOG and the LICENSE.
  defp docs do
    [
      main: "readme",
      source_ref: "v#{@version}",
      extras: [
        "README.md",
        "docs/tutorial.md",
        "docs/boid.md",
        "docs/world.md",
        "docs/walls.md",
        "docs/fields.md",
        "docs/streams.md",
        "docs/nodes.md",
        "docs/speed.md",
        "docs/specs.md",
        "docs/development.md",
        "CHANGELOG.md",
        "LICENSE"
      ],
      groups_for_extras: [
        Tutorial: ~w(docs/tutorial.md),
        Guides: ~w(docs/boid.md docs/world.md docs/walls.md docs/fields.md docs/streams.md docs/nodes.md),
        "How it works": ~w(docs/speed.md docs/specs.md docs/development.md)
      ]
    ]
  end
end
