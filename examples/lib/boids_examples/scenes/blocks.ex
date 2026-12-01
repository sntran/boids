defmodule BoidsExamples.Scenes.Blocks do
  @moduledoc """
  The parts of the home page where the hawk does not fly: each block of
  code and the table of the rules (the scene `BoidsExamples.Scenes.Words`).
  The page sends their rectangles in the definition (`"blocks"`), and the
  scene adds a margin to each one.

  - **A hard limit.** A grid of the page (cells of 2 units) has the cells
    of the blocks blocked, and the hawk has `walkable => {named, hawk}`:
    no force can move it into a block (`boids_boid`, "The places where a
    boid can walk"). The rule `walls` turns it away before it touches a
    block, as `contain` turns it away from the side of the view.
  - **A way around.** A block with room at one of its sides (`@strip`
    units or more: the right side of the text on a computer) has a way
    around it: a column in that room. A target on the other side of the
    block is then reachable: the hawk flies to the corner of the block
    (or stays at its x when it is already in that room), along the room,
    and to the target (`route/3`).
  - **No way around.** A block with no room at its sides (a phone: the
    blocks are the width of the page) divides the page. A target on the
    other side of it is not reachable: the hawk takes no such target.
  """

  # The margin around each block, the room at a side of a block for a way
  # around it, and the side of a cell of the grid.
  @margin 3.0
  @strip 10.0
  @cell 2.0
  # A hawk that is nearer than this to the column of a way is on it.
  @near 2.5

  @doc "The blocks of a page, with their margin, in the box: `%{rect: {X0, Y0, X1, Y1}, way: X | nil}`."
  def prepare(rects, {width, height}) do
    for [x0, y0, x1, y1] <- rects do
      rect =
        {max(x0 - @margin, 0.0), max(y0 - @margin, 0.0), min(x1 + @margin, width * 1.0),
         min(y1 + @margin, height * 1.0)}

      %{rect: rect, way: way(rect, width)}
    end
  end

  # The x of the way around a block: in the room at its right side, or at
  # its left side, if that room has @strip units or more.
  defp way({x0, _y0, x1, _y1}, width) do
    cond do
      width - x1 >= @strip -> x1 + min(7.0, (width - x1) / 2)
      x0 >= @strip -> x0 - min(7.0, x0 / 2)
      true -> nil
    end
  end

  @doc "The grid of the page, with the cells of the blocks blocked."
  def grid(blocks, {width, height}) do
    cols = max(ceil(width / @cell), 1)
    rows = max(ceil(height / @cell), 1)

    blocked =
      for %{rect: {x0, y0, x1, y1}} <- blocks,
          i <- max(floor(x0 / @cell), 0)..min(ceil(x1 / @cell) - 1, cols - 1)//1,
          j <- max(floor(y0 / @cell), 0)..min(ceil(y1 / @cell) - 1, rows - 1)//1,
          uniq: true,
          do: {i, j}

    :boids_grid.new(%{size: {cols, rows}, cell_size: @cell, blocked: blocked})
  end

  @doc "True when the point is in a block."
  def inside?(blocks, {x, y}) do
    Enum.any?(blocks, fn %{rect: {x0, y0, x1, y1}} -> x >= x0 and x <= x1 and y >= y0 and y <= y1 end)
  end

  @doc "True when the line from a to b goes into no block."
  def clear?(blocks, a, b), do: first(blocks, a, b) == nil

  @doc "True when the hawk can go from a to b: each block on the line has a way around it."
  def reachable?(blocks, a, b) do
    Enum.all?(blocks, fn %{rect: rect, way: way} -> way != nil or hit(a, b, rect) == nil end)
  end

  @doc """
  The point to fly to, from a to the target b: b when the line goes
  into no block, else a point of the way around the first block on the
  line: its corner on the side of a, then its corner on the side of b.
  With no way around that block, b (the walls stop the hawk).
  """
  def route(blocks, {ax, ay} = a, {_bx, by} = b) do
    case first(blocks, a, b) do
      nil ->
        b

      %{way: nil} ->
        b

      %{rect: {_x0, y0, x1, y1}, way: x} ->
        # The side of the target, and the column of the way: the hawk that
        # is already in the room of the way stays at its x.
        side = if by < y0, do: y0 - 1.0, else: y1 + 1.0
        right = x > x1

        cond do
          (right and ax >= x - @near) or (not right and ax <= x + @near) ->
            {if(right, do: max(ax, x), else: min(ax, x)), side}

          ay < y0 ->
            {x, y0 - 1.0}

          ay > y1 ->
            {x, y1 + 1.0}

          true ->
            {x, side}
        end
    end
  end

  # The first block on the line from a to b.
  defp first(blocks, a, b) do
    blocks
    |> Enum.flat_map(fn %{rect: rect} = block ->
      case hit(a, b, rect) do
        nil -> []
        t -> [{t, block}]
      end
    end)
    |> Enum.min_by(&elem(&1, 0), &<=/2, fn -> {0, nil} end)
    |> elem(1)
  end

  # Where the line from a to b comes into the rectangle, from 0 (at a) to
  # 1 (at b), or nil (Liang and Barsky).
  defp hit({ax, ay}, {bx, by}, {x0, y0, x1, y1}) do
    dx = bx - ax
    dy = by - ay

    result =
      Enum.reduce_while([{-dx, ax - x0}, {dx, x1 - ax}, {-dy, ay - y0}, {dy, y1 - ay}], {0.0, 1.0}, fn
        {p, q}, {t0, t1} when p == 0 ->
          if q < 0, do: {:halt, nil}, else: {:cont, {t0, t1}}

        {p, q}, {t0, t1} when p < 0 ->
          r = q / p
          if r > t1, do: {:halt, nil}, else: {:cont, {max(t0, r), t1}}

        {p, q}, {t0, t1} ->
          r = q / p
          if r < t0, do: {:halt, nil}, else: {:cont, {t0, min(t1, r)}}
      end)

    case result do
      {t0, t1} when t0 <= t1 -> t0
      _ -> nil
    end
  end
end
