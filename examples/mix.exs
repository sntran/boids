defmodule BoidsExamples.MixProject do
  use Mix.Project

  # The site of the library: the README and the pages of docs/ (the
  # documentation), the examples and a playground. It is one Cowboy app.
  # beam.com makes one file of it (app.com), which runs on this computer,
  # on Cloudflare Workers and in a browser (see README.md).
  def project do
    [
      app: :boids_examples,
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      # Each game is a folder of examples/ with its module, its page and
      # its tests: rock_patrol/rock_patrol.ex, rock_patrol.html and
      # rock_patrol_test.exs. The folder lib/ has the site.
      elixirc_paths: ["lib" | games()],
      test_paths: ["."],
      test_load_filters: [&test?/1],
      test_ignore_filters: [&(not test?(&1))],
      aliases: aliases()
    ]
  end

  # The CSS of the site (priv/assets/site.css) comes from assets/css/site.css,
  # with Tailwind CSS (tailwind.com, config/config.exs). The build of
  # beam.com runs assets.deploy after mix compile; mix test builds the CSS
  # first.
  defp aliases do
    [
      "assets.build": ["tailwind.install --if-missing", "tailwind site"],
      "assets.deploy": ["tailwind.install --if-missing", "tailwind site --minify"],
      test: ["assets.build", "test"]
    ]
  end

  # The folders of the games: a folder with a module of its own name.
  defp games do
    for dir <- File.ls!(__DIR__), File.regular?(Path.join([__DIR__, dir, dir <> ".ex"])), do: dir
  end

  # A test is a file *_test.exs in test/ or in the folder of a game.
  defp test?(path) do
    String.ends_with?(path, "_test.exs") and hd(Path.split(path)) in ["test" | games()]
  end

  def application do
    [mod: {BoidsExamples.Application, []}, extra_applications: [:logger]]
  end

  defp deps do
    [
      {:boids, path: ".."},
      {:cowboy, "~> 2.13"},
      # The README and the pages of docs/ become HTML when the app compiles
      # (BoidsExamples.Docs). The release has the HTML, and not Earmark.
      {:earmark, "~> 1.4", runtime: false},
      # The CSS of the site, when the app builds: tailwind.com, as a NIF when
      # the beam.com of the build has it, else as the file tailwind.com.
      {:tailwind, github: "sntran/tailwind.com", tag: "v0.6.0", runtime: false}
    ]
  end
end
