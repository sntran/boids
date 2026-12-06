defmodule PenguinTrek.MixProject do
  use Mix.Project

  # Penguin Trek as a program of your own: chapter 12 of the tutorial
  # (docs/tutorial.md). The boids are modules with the behavior
  # gen_boid, a process keeps the score, and the terminal shows the game.
  def project do
    [
      app: :penguin_trek,
      version: "0.1.0",
      elixir: "~> 1.18",
      deps: deps()
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  # The library boids, from this repository. In a project of your own,
  # use the line of "Install" in the README: {:boids, "~> 0.1"}.
  defp deps do
    [{:boids, path: "../../.."}]
  end
end
