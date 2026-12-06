defmodule PenguinTrek.Terminal do
  @moduledoc """
  Penguin Trek in the terminal. Each letter of the terminal shows a
  part of the world that is 2 wide and 4 high, so the world of 160 by
  90 is 80 letters wide and 23 rows high.

      mix run -e "PenguinTrek.Terminal.watch()"
  """
  alias PenguinTrek.Ice

  @columns 80
  @rows 23
  # The letter of each group of boids. A group that is not here does not show.
  @letters %{leader: "@", penguins: "p", home: "P", seals: "S"}
  # The letter of each terrain of the map. A dot (snow) is a space.
  @ground %{?. => " ", ?~ => "~", ?s => ":", ?i => "="}

  @doc """
  Start a game, and show it in the terminal until its end, or for
  `seconds` at most (default 200). The options of the game
  (`PenguinTrek.start_link/1`) can be here too.
  """
  def watch(options \\ []) do
    {seconds, options} = Keyword.pop(options, :seconds, 200)
    {:ok, game} = PenguinTrek.start_link(options)
    stop = System.monotonic_time(:millisecond) + round(seconds * 1000)
    show(game, stop)
    GenServer.stop(game)
  end

  defp show(game, stop) do
    score = PenguinTrek.score(game)
    # Clear the terminal, and write the world from the top.
    IO.write(["\e[H\e[2J", Enum.join(draw(PenguinTrek.world(game), score), "\n"), "\n"])

    if not score.over and System.monotonic_time(:millisecond) < stop do
      Process.sleep(200)
      show(game, stop)
    end
  end

  @doc """
  The world as rows of text, the top row first: the map, the rocks (O),
  the edge of the nest (#), the boids, and a last row with the score.
  """
  def draw(world, score) do
    # The leader is the last boid, so that no penguin hides it.
    boids = Enum.sort_by(:boids.snapshot(world), &(&1.group == :leader))

    places =
      for %{group: group, pos: {x, y}} <- boids, letter = @letters[group], into: %{} do
        {{trunc(x / 2), trunc((90 - y) / 4)}, letter}
      end

    rows =
      for row <- 0..(@rows - 1) do
        for column <- 0..(@columns - 1), into: "" do
          Map.get_lazy(places, {column, row}, fn -> ground({column * 2 + 1, 90 - row * 4 - 2}) end)
        end
      end

    rows ++ ["In the nest: #{score.safe}  Lost: #{score.lost}  Time: #{score.time}  #{score.message}"]
  end

  # The letter of the ground at the place {X, Y}. A letter of the edge
  # of the nest is in the nest, and the letter next to it is not.
  defp ground({x, y} = place) do
    {x0, y0, x1, y1} = Ice.nest()
    in_nest = x >= x0 and x <= x1 and y >= y0 and y <= y1

    cond do
      Enum.any?(Ice.rocks(), fn {rx, ry, radius} -> :boids_vec.dist(place, {rx, ry}) <= radius end) -> "O"
      in_nest and (x - 2 < x0 or x + 2 > x1 or y - 4 < y0 or y + 4 > y1) -> "#"
      true -> @ground[:binary.at(Enum.at(Ice.map(), min(trunc((90 - y) / 5), 17)), trunc(x / 5))]
    end
  end
end
