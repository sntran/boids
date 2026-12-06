defmodule PenguinTrek.Ice do
  @moduledoc """
  The world of Penguin Trek: the map, the rocks and the nest, as in
  chapter 7 of the tutorial.
  """

  # The map: one letter for each cell. The first row is the top of the
  # world. A dot is snow, ~ is water, s is deep snow, and i is ice.
  @map [
    ".................~~~............",
    "................~~~.............",
    "................~~~....sss......",
    ".................~~~..sssss.....",
    ".................iii..sssss.....",
    ".................~~~...sss......",
    "..................~~~...........",
    "..................~~~...........",
    ".................~~~............",
    "................~~~.............",
    "................~~~.............",
    ".................~~~............",
    ".................~~~............",
    "................................",
    "................................",
    ".................~~~............",
    ".................~~~............",
    "................~~~............."
  ]

  # The nest: a part of the world, from {X0, Y0} to {X1, Y1}.
  @nest {140, 30, 158, 60}

  @doc "The size of the world: 160 wide and 90 high."
  def box, do: {160, 90}

  @doc "The rows of the map, the top row first."
  def map, do: @map

  @doc """
  The grid of the penguins, with cells of 5. The water stops a penguin,
  but a penguin sees across it. Deep snow makes a penguin slow, and a
  penguin slides on ice. The grid has its first row at the bottom.
  """
  def land do
    water = %{blocked: true, opacity: 0.0}
    deep_snow = %{speed: 0.5}
    ice = %{traction: 0.15}
    :boids_grid.from_rows(Enum.reverse(@map), %{cell_size: 5.0, terrains: %{?~ => water, ?s => deep_snow, ?i => ice}})
  end

  @doc """
  The grid of the seals: the same letters, with other terrains. For a
  seal, the water is open, and the land and the bridges are blocked.
  """
  def sea do
    shore = %{blocked: true, opacity: 0.0}
    terrains = %{?. => shore, ?s => shore, ?i => shore, ?~ => %{}}
    :boids_grid.from_rows(Enum.reverse(@map), %{cell_size: 5.0, terrains: terrains})
  end

  @doc "The rocks: `{X, Y, Radius}` for each rock."
  def rocks do
    [{45, 20, 4}, {50, 66, 5}, {70, 42, 6}, {112, 16, 4}, {124, 46, 4}, {132, 24, 3}, {136, 76, 4}]
  end

  @doc "The nest: `{X0, Y0, X1, Y1}`."
  def nest, do: @nest

  @doc "True when the place `{X, Y}` is in the nest."
  def in_nest?({x, y}) do
    {x0, y0, x1, y1} = @nest
    x > x0 and x < x1 and y > y0 and y < y1
  end
end
