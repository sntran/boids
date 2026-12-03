defmodule BoidsExamples.Games.SafeHouse do
  @moduledoc """
  Safe House: a rescue game at night. The person is a runner with a
  torch. Survivors hide in the houses of a dark town. The runner opens a
  house, and the survivors inside follow the runner as a loose herd. The
  runner leads the herd back to the safe house before the dawn. Zombies
  walk the streets, and more come from the edges. A zombie picks the
  survivor that is most alone, and a bite makes that survivor a zombie.

  The person never moves a survivor. The herd is the game:

  - Each survivor is a `gen_boid` process with a state: it hides, it
    follows the runner, it panics, or it waits alone. Each state has its
    own rules.
  - A survivor that follows goes around the walls: the director keeps a
    field of ways (`boids_field`) to the cell of the runner, and the
    survivor reads it with the rule `flow`. Near the runner, the rule
    `arrive` with the target `{boid, runner}` slows it down.
  - Fear goes from survivor to survivor: a survivor that sees two near
    neighbors in panic panics too. A panic in a door jams the door.
  - A zombie picks its target from the neighbors that it sees (no wall
    between them): the survivor with the fewest survivors near it. So
    the shape of the herd is its defense, and a straggler is in danger.
  - A zombie hears steps, a call, a scream and a lure, and goes to the
    noise. A faster step makes a bigger noise. With no sight and no noise
    for some seconds, it loses interest and walks away. A can that the
    runner throws pulls the zombies away from the herd, and the runner
    can pick it up again.
  - The order Stay: the survivors near the runner wait at their place,
    and the runner can go alone, for example to pick up a can.
  - The walls of the town are a grid of the world (`boids_grid`). The
    people have the grid `town`, and the zombies have the grid `horde`,
    with the same walls and closed doors: a zombie cannot go into a
    house or into the safe house.
  - A bite changes the kind of a boid: the survivor stops, and the
    director starts a zombie at its place.

  The `Director` is the process of a night: the time to the dawn, the
  counts, the call of the runner, and the zombies that come.
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "safe-house",
      title: "Safe House",
      tag: "Tap or keys",
      pitch:
        "Cross a dark town with a torch, block by block. In each block, open the houses, lead the survivors to the safe house, and go through its back door to the next block before the dawn. Zombies pick the survivor that is most alone, so keep your herd together.",
      shows:
        "a runner that walks to a tapped place around the walls, a herd that follows one boid and panics together, a hunter that picks the most alone target from the neighbors that it sees, hears noises and loses interest, a herd that waits at a place on an order, and walls of a grid with other doors for each kind of boid.",
      icon:
        ~S(<rect class="fill-rock" x="4" y="6" width="16" height="16" opacity="0.7"/><rect class="fill-rock" x="36" y="34" width="16" height="16" opacity="0.7"/><circle class="fill-warm" cx="30" cy="24" r="4"/><circle class="fill-boid" cx="24" cy="30" r="3"/><circle class="fill-boid" cx="20" cy="24" r="3"/><circle class="fill-boid" cx="18" cy="32" r="3"/><circle class="fill-cool" cx="10" cy="46" r="3"/>),
      order: 140
    }
  end

  @width 160
  @height 90
  @cell 5
  @cols 32
  @rows 18

  @doc "The steps of a boid in a time in milliseconds."
  def steps(milliseconds), do: max(div(milliseconds, BoidsExamples.Scene.tick()), 1)

  # --- The town ------------------------------------------------------------
  #
  # The town is a grid of 32 x 18 cells of 5 units. A house is a ring of
  # walls with a door of 3 cells: a herd goes through it with no jam. A
  # block is all walls. The cells are `{I, J}`: the column and the row,
  # with the row 0 at the bottom.
  #
  # The plan of a town is a map: the safe house (`haven`), the houses, the
  # blocks, the start of the runner, the places of the zombies, and the
  # survivors in each house. The plan `classic` is the first town of the
  # game. `generate/2` makes a random block of a big town (see "A big
  # random town"): the runner comes in at one edge, and the back door of
  # the safe house at another edge goes to the next block.

  @doc "The town of the first version of the game: the safe house at the west edge."
  def classic do
    %{
      number: 0,
      seed: nil,
      chain: false,
      haven: {{0, 6}, {5, 11}, [{5, 8}, {5, 9}, {5, 10}]},
      back: [],
      houses: %{
        north: {{11, 12}, {17, 17}, [{13, 12}, {14, 12}, {15, 12}]},
        south: {{12, 0}, {18, 5}, [{14, 5}, {15, 5}, {16, 5}]},
        east: {{25, 6}, {31, 12}, [{25, 8}, {25, 9}, {25, 10}]}
      },
      blocks: [
        {{7, 13}, {8, 17}},
        {{7, 0}, {8, 3}},
        {{21, 13}, {22, 17}},
        {{21, 0}, {22, 3}},
        {{12, 8}, {17, 9}},
        {{27, 15}, {31, 17}},
        {{27, 0}, {31, 2}}
      ],
      fill: [],
      porch: {6, 9},
      entry: nil,
      exit: nil,
      block: nil,
      last: false,
      start: {15.0, 45.0},
      edges: [{158.0, 70.0}, {158.0, 17.0}, {100.0, 88.0}, {100.0, 2.0}, {47.0, 88.0}, {47.0, 2.0}],
      streets: [{97.0, 62.0}, {118.0, 27.0}, {140.0, 70.0}, {100.0, 45.0}, {50.0, 78.0}],
      survivors: %{north: 5, south: 5, east: 6}
    }
  end

  @doc "The places where the zombies come into the town: open cells at the edges."
  def edges(plan \\ classic()), do: plan.edges

  @doc "The places of the zombies at the start of a night: in the streets."
  def streets(plan \\ classic()), do: plan.streets

  @doc "The start of the runner."
  def start_place(plan \\ classic()), do: plan.start

  @doc "The houses of the town, by name: `{Corner, Corner, DoorCells}` in cells."
  def houses(plan \\ classic()), do: plan.houses

  @doc "The inside of the safe house, as `{X0, Y0, X1, Y1}`."
  def haven(plan \\ classic()), do: inside(plan.haven)

  @doc "The inside of a ring of walls, as `{X0, Y0, X1, Y1}`."
  def inside({{i0, j0}, {i1, j1}, _doors}), do: {(i0 + 1) * @cell, (j0 + 1) * @cell, i1 * @cell, j1 * @cell}

  @doc "True when a point is in a box `{X0, Y0, X1, Y1}`."
  def in_box?({x, y}, {x0, y0, x1, y1}), do: x >= x0 and x <= x1 and y >= y0 and y <= y1

  @doc "The name of the house (not the safe house) that a point is inside, or nil."
  def house_at(plan \\ classic(), pos) do
    Enum.find_value(plan.houses, fn {name, house} -> if in_box?(pos, inside(house)), do: name end)
  end

  @doc "True when a point is inside the safe house."
  def safe?(plan \\ classic(), pos), do: in_box?(pos, haven(plan))

  @doc """
  True when a point is near the door of the safe house: a survivor there
  goes in by itself.
  """
  def porch?(plan \\ classic(), pos), do: :boids_vec.dist(pos, door(plan)) <= 12

  @doc "The middle of the door of the safe house."
  def door(plan \\ classic()) do
    {_, _, doors} = plan.haven
    middle(doors)
  end

  defp middle(cells) do
    {is, js} = Enum.unzip(cells)
    {(Enum.sum(is) / length(is) + 0.5) * @cell, (Enum.sum(js) / length(js) + 0.5) * @cell}
  end

  @doc """
  True when the runner is at the back door of the safe house: the way to
  the next block. A town with no back door has none.
  """
  def back?(%{back: []}, _pos), do: false

  def back?(%{back: cells, exit: exit}, {x, y}) do
    {is, js} = Enum.unzip(cells)

    {i0, i1, j0, j1} =
      {Enum.min(is) * @cell, (Enum.max(is) + 1) * @cell, Enum.min(js) * @cell, (Enum.max(js) + 1) * @cell}

    case exit do
      :e -> x >= i0 - 2 and y >= j0 and y <= j1
      :w -> x <= i1 + 2 and y >= j0 and y <= j1
      :n -> y >= j0 - 2 and x >= i0 and x <= i1
      :s -> y <= j1 + 2 and x >= i0 and x <= i1
    end
  end

  @doc "The middle of the back door of the safe house, or nil."
  def back_door(%{back: []}), do: nil
  def back_door(%{back: cells}), do: middle(cells)

  @doc "The cells inside the safe house: the goals of the field `to_haven`."
  def haven_cells(plan \\ classic()) do
    {{i0, j0}, {i1, j1}, _doors} = plan.haven
    for i <- (i0 + 1)..(i1 - 1), j <- (j0 + 1)..(j1 - 1), do: {i, j}
  end

  @doc """
  The grid of the people (`town`): the walls of the safe house, of the
  houses and of the blocks, with open doors.
  """
  def town(plan \\ classic()), do: grid(walls(plan))

  @doc """
  The grid of the zombies (`horde`): the same walls, and the safe house
  and the houses are closed, inside and in their doors.
  """
  def horde(plan \\ classic()), do: grid(MapSet.to_list(horde_walls(plan)))

  defp horde_walls(plan) do
    closed =
      for {{i0, j0}, {i1, j1}, _doors} <- [plan.haven | Map.values(plan.houses)],
          i <- i0..i1,
          j <- j0..j1,
          do: {i, j}

    MapSet.new(walls(plan) ++ closed)
  end

  # The blocked cells: the rings with their doors open, and the blocks.
  defp walls(plan) do
    rings =
      for {{i0, j0}, {i1, j1}, doors} <- [plan.haven | Map.values(plan.houses)],
          i <- i0..i1,
          j <- j0..j1,
          i in [i0, i1] or j in [j0, j1],
          {i, j} not in doors,
          {i, j} not in plan.back,
          do: {i, j}

    blocks = for {{i0, j0}, {i1, j1}} <- plan.blocks, i <- i0..i1, j <- j0..j1, do: {i, j}
    Enum.uniq(rings ++ blocks ++ plan.fill)
  end

  defp grid(blocked) do
    blocked = MapSet.new(blocked)

    text =
      for j <- 0..(@rows - 1) do
        for i <- 0..(@cols - 1), into: "", do: if(MapSet.member?(blocked, {i, j}), do: "#", else: ".")
      end

    :boids_grid.from_rows(text, %{cell_size: @cell * 1.0})
  end

  @doc """
  The walls for the page: a list of `[X0, Y0, X1, Y1]`, one for each run
  of blocked cells in a row of the grid of the people.
  """
  def wall_boxes(plan \\ classic()) do
    blocked = MapSet.new(walls(plan))

    for j <- 0..(@rows - 1),
        run <- runs(for(i <- 0..(@cols - 1), MapSet.member?(blocked, {i, j}), do: i)),
        do: [hd(run) * @cell, j * @cell, (List.last(run) + 1) * @cell, (j + 1) * @cell]
  end

  # The runs of numbers that follow each other: [1, 2, 3, 7, 8] gives
  # [[1, 2, 3], [7, 8]].
  defp runs(numbers) do
    Enum.chunk_while(
      numbers,
      [],
      fn
        i, [last | _] = run when i == last + 1 -> {:cont, [i | run]}
        i, [] -> {:cont, [i]}
        i, run -> {:cont, Enum.reverse(run), [i]}
      end,
      fn
        [] -> {:cont, []}
        run -> {:cont, Enum.reverse(run), []}
      end
    )
  end

  @doc """
  The place of a tap for the runner, and its cell: the point in the town,
  or the middle of the nearest open cell when the point is in a wall.
  """
  def open_place(grid, {x, y}) do
    point = {min(max(x, 1.0), @width - 1.0), min(max(y, 1.0), @height - 1.0)}

    if :boids_grid.walkable(grid, point) do
      {point, :boids_grid.cell(grid, point)}
    else
      centers =
        for i <- 0..(@cols - 1),
            j <- 0..(@rows - 1),
            center = {(i + 0.5) * @cell, (j + 0.5) * @cell},
            :boids_grid.walkable(grid, center),
            do: center

      center = Enum.min_by(centers, &:boids_vec.dist(&1, point))
      {center, :boids_grid.cell(grid, center)}
    end
  end

  @doc """
  The places of the survivors that come with the runner into a block:
  rows near the entry, a little into the block.
  """
  def entry_places(plan, count) do
    {sx, sy} = plan.start
    {ix, iy} = %{w: {1, 0}, e: {-1, 0}, s: {0, 1}, n: {0, -1}}[plan.entry] || {1, 0}
    {ax, ay} = {abs(iy), abs(ix)}
    spots = for depth <- [4, 7, 10], side <- [0, -3, 3, -6, 6], do: {depth, side}

    for k <- 0..(count - 1)//1 do
      {depth, side} = Enum.at(spots, rem(k, length(spots)))
      depth = depth + div(k, length(spots)) * 0.8
      {sx + depth * ix + side * ax, sy + depth * iy + side * ay}
    end
  end

  @doc """
  The doors for the page: `[X0, Y0, X1, Y1, Dx, Dy, Kind]` for each door,
  with the direction `{Dx, Dy}` from the house to the street, and the
  kind `"safe"` (the safe house), `"house"`, `"back"` (the back door of
  the safe house, to the next block), or `"out"` (the back door of the
  last block, out of the big town).
  """
  def door_boxes(plan \\ classic()) do
    {haven_ring, _, _} = plan.haven
    {_, haven_far, _} = plan.haven
    kind = if plan.last, do: "out", else: "back"
    back = if plan.back == [], do: [], else: [{kind, {haven_ring, haven_far, plan.back}}]

    for {kind, {{i0, j0}, {i1, _j1}, doors}} <-
          [{"safe", plan.haven} | Enum.map(Map.values(plan.houses), &{"house", &1})] ++ back do
      {is, js} = Enum.unzip(doors)
      {a, b} = {Enum.min(is), Enum.min(js)}
      {c, d} = {Enum.max(is) + 1, Enum.max(js) + 1}

      {dx, dy} =
        cond do
          a == i0 -> {-1, 0}
          a == i1 -> {1, 0}
          b == j0 -> {0, -1}
          true -> {0, 1}
        end

      [a * @cell, b * @cell, c * @cell, d * @cell, dx, dy, kind]
    end
  end

  @doc """
  True when nothing blocks the sight from one point to another: no wall
  of the town is on the line. A door does not block the sight. The grid
  is the grid of the people of the town (`town/1`).
  """
  def clear?(grid \\ sight(), from, to) do
    steps = max(ceil(:boids_vec.dist(from, to) / 1.5), 1)

    Enum.all?(1..steps, fn k ->
      :boids_grid.walkable(grid, :boids_vec.add(from, :boids_vec.scale(:boids_vec.sub(to, from), k / steps)))
    end)
  end

  @doc "The grid of the classic town, made one time: for the sight of a zombie with no town."
  def sight do
    case :persistent_term.get({__MODULE__, :sight}, nil) do
      nil ->
        grid = town()
        :persistent_term.put({__MODULE__, :sight}, grid)
        grid

      grid ->
        grid
    end
  end

  @doc """
  The distance that a noise goes from a point: the walls of a house or of
  the safe house make a noise inside them half as loud.
  """
  def muffle(plan \\ classic(), pos, distance) do
    inside? = Enum.any?([plan.haven | Map.values(plan.houses)], &in_box?(pos, inside(&1)))
    if inside?, do: distance / 2, else: distance
  end

  @doc "A random place inside a ring of walls, 2 units from its walls."
  def place(ring) do
    {x0, y0, x1, y1} = inside(ring)
    {x0 + 2 + :rand.uniform() * (x1 - x0 - 4), y0 + 2 + :rand.uniform() * (y1 - y0 - 4)}
  end

  # --- A big random town ---------------------------------------------------
  #
  # The big town is 4 x 4 blocks, and a block is the town of one night.
  # The route of a run goes through it as the solution path of the levels
  # of Spelunky: it comes in at one side of the big town, goes to the side
  # or forward from block to block, and goes out at the other side. Thus
  # the route turns, and the safe house of a block can be at each edge.
  #
  # The steps for a block:
  #
  # 1. The safe house at the edge to the next block, with its back door
  #    in that edge and its door to the streets on the wall in front. The
  #    entry of the runner at the edge from the last block, in line with
  #    the back door of the last block.
  # 2. Three houses at random places, each with a door of 3 cells to a
  #    street. Then some blocks of walls. Between two of them, and between
  #    them and a door, the street is 2 cells wide or more.
  # 3. The checks. Open cells that the runner cannot reach become walls.
  #    The runner must reach each house and the safe house. Each house is
  #    8 steps of cells or more from the door of the safe house, and the
  #    entry is 16 or more.
  # 4. The places where the zombies come in (edges), and where they are
  #    at the start (streets), far from the entry and from the safe house.
  #
  # A block that fails a check is made again. The same seed gives the
  # same route and the same blocks.

  @size 4

  @doc """
  The route of a run through the big town: a list of legs
  `%{block: {Column, Row}, entry: Side, exit: Side}`, with the sides
  `n`, `s`, `e` and `w`. The first leg comes in from outside the big
  town, and the last leg goes out of it.
  """
  def route(seed) do
    :rand.seed(:exsss, {seed, 104_729, 1})
    Enum.find_value(1..200, fn _ -> walk_route() end)
  end

  defp walk_route do
    side = pick([:w, :e, :s, :n])
    forward = opposite(side)
    k = pick(0..(@size - 1))

    first =
      case side do
        :w -> {0, k}
        :e -> {@size - 1, k}
        :s -> {k, 0}
        :n -> {k, @size - 1}
      end

    blocks = Enum.reverse(steps(first, forward, nil, [first]))

    if length(blocks) in 4..7 do
      ways = for [a, b] <- Enum.chunk_every(blocks, 2, 1, :discard), do: way(a, b)
      entries = [side | Enum.map(ways, &opposite/1)]
      exits = ways ++ [forward]

      for {block, {entry, exit}} <- Enum.zip(blocks, Enum.zip(entries, exits)),
          do: %{block: block, entry: entry, exit: exit}
    end
  end

  # One step of the route: to the side (in one way for each row of
  # blocks), or forward. At the last row, the route goes out.
  defp steps(block, forward, way, path) do
    way = way || pick(sideways(forward))
    beside = move(block, way)
    ahead = move(block, forward)

    cond do
      :rand.uniform() < 0.5 and in_town?(beside) and beside not in path -> steps(beside, forward, way, [beside | path])
      in_town?(ahead) -> steps(ahead, forward, nil, [ahead | path])
      true -> path
    end
  end

  defp opposite(side), do: %{n: :s, s: :n, e: :w, w: :e}[side]
  defp sideways(side) when side in [:e, :w], do: [:n, :s]
  defp sideways(_side), do: [:e, :w]
  defp move({c, r}, side), do: %{n: {c, r + 1}, s: {c, r - 1}, e: {c + 1, r}, w: {c - 1, r}}[side]
  defp in_town?({c, r}), do: c in 0..(@size - 1) and r in 0..(@size - 1)
  defp way(a, b), do: Enum.find([:n, :s, :e, :w], &(move(a, &1) == b))

  @doc """
  The block of a run with its number: the same seed and number give the
  same block. The entry of a block is in line with the back door of the
  block before it.
  """
  def generate(seed, number) do
    route = route(seed)

    {plan, _at} =
      Enum.reduce(1..number, {nil, nil}, fn n, {_plan, at} ->
        leg = Map.put(Enum.at(route, n - 1), :next, Map.get(Enum.at(route, n, %{}), :exit))
        plan = block(seed, n, leg, at, n == length(route))
        {plan, along(plan.exit, middle_cell(plan.back))}
      end)

    plan
  end

  defp block(seed, number, leg, at, last) do
    :rand.seed(:exsss, {seed, 7919, number})

    Enum.find_value(1..300, fn _ -> try_plan(seed, number, leg, at) end)
    |> Kernel.||(Enum.find_value(1..300, fn _ -> try_plan(seed, number, leg, nil) end))
    |> Map.merge(%{block: leg.block, last: last})
  end

  defp middle_cell(cells), do: Enum.at(Enum.sort(cells), 1)
  defp along(side, {_i, j}) when side in [:e, :w], do: j
  defp along(_side, {i, _j}), do: i

  # The safe house at an edge: its ring, its door, its back door, the cell
  # in front of its door, and the street in front of it. The place k goes
  # along the edge.
  defp haven_at(:e, j),
    do:
      {{{26, j}, {31, j + 5}}, cells(26, (j + 1)..(j + 3)), cells(31, (j + 2)..(j + 4)), {25, j + 2},
       {{22, j - 1}, {25, j + 6}}}

  defp haven_at(:w, j),
    do:
      {{{0, j}, {5, j + 5}}, cells(5, (j + 1)..(j + 3)), cells(0, (j + 2)..(j + 4)), {6, j + 2},
       {{6, j - 1}, {9, j + 6}}}

  defp haven_at(:n, i),
    do:
      {{{i, 12}, {i + 5, 17}}, rows((i + 1)..(i + 3), 12), rows((i + 2)..(i + 4), 17), {i + 2, 11},
       {{i - 1, 8}, {i + 6, 11}}}

  defp haven_at(:s, i),
    do:
      {{{i, 0}, {i + 5, 5}}, rows((i + 1)..(i + 3), 5), rows((i + 2)..(i + 4), 0), {i + 2, 6}, {{i - 1, 6}, {i + 6, 9}}}

  # A place for the safe house far from the entry: 18 cells or more from
  # the entry to the cell in front of its door. When the route turns to
  # the east or west in the next block, the back door is not near that
  # edge, thus the next safe house can be far from the next entry.
  defp haven_far(side, {ei, ej}, next) do
    places =
      case {side, next} do
        {side, _} when side in [:e, :w] -> 2..10
        {_, :e} -> 2..16
        {_, :w} -> 9..24
        _ -> 2..24
      end

    case for(k <- places, {_, _, _, {pi, pj}, _} = haven_at(side, k), abs(pi - ei) + abs(pj - ej) >= 18, do: k) do
      [] -> nil
      far -> haven_at(side, pick(far))
    end
  end

  defp cells(i, js), do: for(j <- js, do: {i, j})
  defp rows(is, j), do: for(i <- is, do: {i, j})

  # The entry of the runner at an edge: its cell, the start, and the
  # street that stays open around it.
  defp entry_at(side, at) when side in [:w, :e] do
    j = min(max(at || pick(3..14), 2), @rows - 3)
    i = if side == :w, do: 0, else: @cols - 1
    x = (i + 0.5) * @cell
    {{i, j}, {x, (j + 0.5) * @cell}, {{max(i - 3, 0), j - 2}, {min(i + 3, @cols - 1), j + 2}}}
  end

  defp entry_at(side, at) do
    i = min(max(at || pick(3..28), 2), @cols - 3)
    j = if side == :s, do: 0, else: @rows - 1
    y = (j + 0.5) * @cell
    {{i, j}, {(i + 0.5) * @cell, y}, {{i - 2, max(j - 3, 0)}, {i + 2, min(j + 3, @rows - 1)}}}
  end

  defp try_plan(seed, number, %{entry: entry, exit: exit} = leg, at) do
    {cell, start, open} = entry_at(entry, at)

    with {ring, doors, back, porch, street} <- haven_far(exit, cell, leg[:next]) do
      plan(seed, number, entry, exit, {ring, doors, back, porch, street}, {cell, start, open})
    end
  end

  defp plan(seed, number, entry, exit, {ring, doors, back, porch, street}, {cell, start, open}) do
    ring_cells = MapSet.new(box_cells(ring))
    keep = MapSet.new(box_cells(street) ++ box_cells(open))

    with true <- MapSet.disjoint?(MapSet.new(box_cells(open)), ring_cells),
         taken = MapSet.union(keep, ring_cells),
         {:ok, houses, taken} <- houses(3, [], taken),
         {blocks, _taken} = blocks(pick(6..9), [], taken, 0),
         plan = %{
           classic()
           | number: number,
             seed: seed,
             chain: true,
             haven: {elem(ring, 0), elem(ring, 1), doors},
             back: back,
             porch: porch,
             entry: entry,
             exit: exit,
             houses: name(houses),
             blocks: blocks,
             fill: [],
             start: start
         },
         {:ok, plan} <- check(plan, cell) do
      plan
    else
      _ -> nil
    end
  end

  defp pick(range), do: Enum.random(range)

  defp box_cells({{i0, j0}, {i1, j1}}),
    do: for(i <- max(i0, 0)..min(i1, @cols - 1)//1, j <- max(j0, 0)..min(j1, @rows - 1)//1, do: {i, j})

  # A box 2 cells bigger on each side: the street around it.
  defp around({{i0, j0}, {i1, j1}}), do: box_cells({{i0 - 2, j0 - 2}, {i1 + 2, j1 + 2}})

  # An edge of a thing is at the edge of the town, or 2 cells from it or
  # more: no alley of 1 cell.
  defp fits?({{i0, j0}, {i1, j1}}) do
    (j0 == 0 or j0 >= 2) and (j1 == @rows - 1 or j1 <= @rows - 3) and (i0 == 0 or i0 >= 2) and
      (i1 == @cols - 1 or i1 <= @cols - 3)
  end

  defp free?(box, taken), do: fits?(box) and not Enum.any?(around(box), &MapSet.member?(taken, &1))

  defp houses(0, houses, taken), do: {:ok, Enum.reverse(houses), taken}

  defp houses(left, houses, taken) do
    found =
      Enum.find_value(1..60, fn _ ->
        {w, h} = {pick(6..7), pick(5..6)}
        {i0, j0} = {pick(0..(@cols - w)), pick(0..(@rows - h))}
        box = {{i0, j0}, {i0 + w - 1, j0 + h - 1}}

        with true <- free?(box, taken), {doors, front} when doors != nil <- house_door(box, taken) do
          {{elem(box, 0), elem(box, 1), doors}, MapSet.new(box_cells(box) ++ front)}
        else
          _ -> nil
        end
      end)

    case found do
      nil -> :error
      {ring, cells} -> houses(left - 1, [ring | houses], MapSet.union(taken, cells))
    end
  end

  # A door of 3 cells in the middle of a wall that faces a street, and
  # the 2 rows of cells in front of it, which stay open.
  defp house_door({{i0, j0}, {i1, j1}}, taken) do
    mi = div(i0 + i1, 2)
    mj = div(j0 + j1, 2)

    sides =
      [
        {for(j <- (mj - 1)..(mj + 1), do: {i0, j}), for(i <- (i0 - 2)..(i0 - 1), j <- (mj - 1)..(mj + 1), do: {i, j})},
        {for(j <- (mj - 1)..(mj + 1), do: {i1, j}), for(i <- (i1 + 1)..(i1 + 2), j <- (mj - 1)..(mj + 1), do: {i, j})},
        {for(i <- (mi - 1)..(mi + 1), do: {i, j0}), for(j <- (j0 - 2)..(j0 - 1), i <- (mi - 1)..(mi + 1), do: {i, j})},
        {for(i <- (mi - 1)..(mi + 1), do: {i, j1}), for(j <- (j1 + 1)..(j1 + 2), i <- (mi - 1)..(mi + 1), do: {i, j})}
      ]
      |> Enum.filter(fn {_, front} ->
        Enum.all?(front, fn {i, j} = cell ->
          i >= 0 and i < @cols and j >= 0 and j < @rows and not MapSet.member?(taken, cell)
        end)
      end)

    case sides do
      [] -> nil
      _ -> Enum.random(sides)
    end
  end

  defp blocks(0, blocks, taken, _tries), do: {blocks, taken}
  defp blocks(_left, blocks, taken, tries) when tries > 80, do: {blocks, taken}

  defp blocks(left, blocks, taken, tries) do
    {w, h} = {pick(2..5), pick(2..4)}
    {i0, j0} = {pick(0..(@cols - w)), pick(0..(@rows - h))}
    box = {{i0, j0}, {i0 + w - 1, j0 + h - 1}}

    if free?(box, taken),
      do: blocks(left - 1, [box | blocks], MapSet.union(taken, MapSet.new(box_cells(box))), tries + 1),
      else: blocks(left, blocks, taken, tries + 1)
  end

  # The houses by name, from west to east.
  defp name(rings) do
    rings
    |> Enum.sort_by(fn {{i0, _}, _, _} -> i0 end)
    |> Enum.zip([:west, :middle, :east])
    |> Map.new(fn {ring, name} -> {name, ring} end)
  end

  defp check(plan, entry) do
    open = open_cells(MapSet.new(walls(plan)))
    reach = flood(open, [entry])
    # The open cells that the runner cannot reach become walls.
    plan = %{plan | fill: Enum.sort(MapSet.to_list(MapSet.difference(open, MapSet.new(Map.keys(reach)))))}
    from_haven = flood(MapSet.new(Map.keys(reach)), [plan.porch])

    houses_ok =
      Enum.all?(Map.values(plan.houses), fn {_, _, doors} ->
        Enum.all?(doors, &Map.has_key?(reach, &1)) and Enum.min(Enum.map(doors, &Map.get(from_haven, &1, 0))) >= 8
      end)

    haven_ok = Enum.all?(haven_cells(plan), &Map.has_key?(reach, &1)) and Map.get(from_haven, entry, 0) >= 16

    if houses_ok and haven_ok, do: zombies(plan, entry), else: :error
  end

  defp open_cells(blocked) do
    MapSet.new(for i <- 0..(@cols - 1), j <- 0..(@rows - 1), not MapSet.member?(blocked, {i, j}), do: {i, j})
  end

  # The steps of cells from the start cells to each open cell that they
  # reach, as a map.
  defp flood(open, starts) do
    starts = Enum.filter(starts, &MapSet.member?(open, &1))
    spread(open, starts, Map.new(starts, &{&1, 0}))
  end

  defp spread(_open, [], seen), do: seen

  defp spread(open, front, seen) do
    {next, seen} =
      Enum.reduce(front, {[], seen}, fn {i, j} = cell, {next, seen} ->
        steps = seen[cell] + 1

        Enum.reduce([{i + 1, j}, {i - 1, j}, {i, j + 1}, {i, j - 1}], {next, seen}, fn n, {next, seen} ->
          if MapSet.member?(open, n) and not Map.has_key?(seen, n),
            do: {[n | next], Map.put(seen, n, steps)},
            else: {next, seen}
        end)
      end)

    spread(open, next, seen)
  end

  # The places of the zombies: cells that a zombie reaches, 10 steps of
  # cells or more and 8 cells in a line or more from the entry, and 9
  # steps or more from the door of the safe house.
  # No zombie comes in at the edge of the entry.
  defp zombies(plan, {ei, ej} = entry) do
    open = open_cells(horde_walls(plan))
    reach = flood(open, [entry])
    {hi, hj} = plan.porch

    far = fn {i, j} ->
      abs(i - ei) + abs(j - ej) >= 10 and (i - ei) ** 2 + (j - ej) ** 2 >= 64 and abs(i - hi) + abs(j - hj) >= 9
    end

    edge = fn {i, j} ->
      sides = [w: i == 0, e: i == @cols - 1, s: j == 0, n: j == @rows - 1]

      Enum.any?(sides, fn {side, on} -> on and side != plan.entry end) and not (ei == i and i in [0, @cols - 1]) and
        not (ej == j and j in [0, @rows - 1])
    end

    center = fn {i, j} -> {(i + 0.5) * @cell, (j + 0.5) * @cell} end

    edges =
      reach
      |> Map.keys()
      |> Enum.filter(fn cell -> far.(cell) and edge.(cell) end)
      |> Enum.shuffle()
      |> spaced(5, 6)

    streets =
      reach
      |> Map.keys()
      |> Enum.filter(fn {i, j} = cell -> far.(cell) and i > 0 and i < @cols - 1 and j > 0 and j < @rows - 1 end)
      |> Enum.shuffle()
      |> spaced(5, 9)

    if length(edges) >= 3 and length(streets) >= 6 do
      survivors = Map.new(Enum.zip(Map.keys(plan.houses), Enum.shuffle([5, 5, 6])))
      {:ok, %{plan | edges: Enum.map(edges, center), streets: Enum.map(streets, center), survivors: survivors}}
    else
      :error
    end
  end

  # At most `most` cells, each `gap` cells or more from the others.
  defp spaced(cells, gap, most) do
    cells
    |> Enum.reduce([], fn {i, j} = cell, kept ->
      if length(kept) < most and Enum.all?(kept, fn {a, b} -> abs(a - i) + abs(b - j) >= gap end),
        do: [cell | kept],
        else: kept
    end)
    |> Enum.reverse()
  end

  # --- The runner ----------------------------------------------------------

  defmodule Runner do
    @moduledoc """
    The runner, with a torch. The person moves it in two ways:

    - A tap or a click on a place: the runner walks there around the
      walls. The director gives it the way (`boids_field:path/2`), and
      the runner has the rules `follow` (the way) and `arrive` (the
      place).
    - The keys `left`, `right`, `up` and `down`: its force is then a rule
      of its own, a function that reads the keys. A key stops a walk to a
      place.

    The key `run` makes it fast, but the herd cannot keep up. The zombies
    flee from its torch. Its id is `runner`: the survivors follow the boid
    with this id.
    """
    @behaviour :gen_boid

    @walk 6.5
    @run 11.0

    @impl true
    def init(pos) do
      {:ok,
       %{
         id: :runner,
         pos: pos,
         group: :runner,
         perception: 6,
         max_speed: @run,
         max_force: 80,
         walkable: {:named, :town},
         rules: keyed(),
         data: %{running: false, to: nil},
         state: %{keys: %{}, goal: nil}
       }}
    end

    # The rules of the keys, and the rules of a walk to a place.
    defp keyed, do: [{&Runner.legs/3, 1.0}, {:walls, 1.0, %{margin: 2}}]

    defp walk(path, goal) do
      [
        {:follow, 1.0, %{path: path, ahead: 3, predict: 0.3}},
        {:arrive, 0.25, %{target: goal, slow_radius: 4}},
        {:walls, 1.0, %{margin: 1.5}}
      ]
    end

    defp speed(keys), do: if(keys[:run], do: @run, else: @walk)
    defp steer?(keys), do: Enum.any?([:left, :right, :up, :down], &keys[&1])

    @doc "The force of the runner: to the velocity that the keys ask for. With no key, it stops."
    def legs(%{vel: vel, state: %{keys: keys}}, _neighbors, _seen) do
      x = if(keys[:right], do: 1.0, else: 0.0) - if(keys[:left], do: 1.0, else: 0.0)
      y = if(keys[:up], do: 1.0, else: 0.0) - if(keys[:down], do: 1.0, else: 0.0)
      speed = if keys[:run], do: @run, else: @walk
      :boids_vec.scale(:boids_vec.sub(:boids_vec.scale(:boids_vec.normalize({x, y}), speed), vel), 5.0)
    end

    @impl true
    def handle_act(%{pos: {x, y}, vel: vel, state: state} = boid) do
      pos = {min(max(x, 1.0), 159.0), min(max(y, 1.0), 89.0)}

      # At the place: the walk ends, and the runner stops.
      boid =
        if state.goal != nil and :boids_vec.dist(pos, state.goal) <= 1.0,
          do: stop(boid),
          else: boid

      to = if boid.state.goal, do: Tuple.to_list(boid.state.goal)
      {:ok, %{boid | pos: pos, data: %{running: :boids_vec.norm(vel) > 8.0, to: to}}}
    end

    # A key for a direction stops a walk to a place. The key `run` changes
    # only the speed of a walk.
    @impl true
    def handle_cast({:keys, keys}, %{state: state} = boid) do
      boid = %{boid | state: %{state | keys: keys}}

      cond do
        state.goal == nil -> {:noreply, boid}
        steer?(keys) -> {:noreply, stop(boid)}
        true -> {:noreply, :boids_boid.update(boid, %{max_speed: speed(keys)})}
      end
    end

    # A walk to a place: the way, and the place at its end.
    def handle_cast({:to, path, goal}, %{state: state} = boid) do
      boid = :boids_boid.update(boid, %{rules: walk(path, goal), max_speed: speed(state.keys)})
      {:noreply, %{boid | state: %{state | goal: goal}}}
    end

    defp stop(%{state: state} = boid) do
      boid = :boids_boid.update(boid, %{rules: keyed(), max_speed: @run})
      %{boid | state: %{state | goal: nil}}
    end
  end

  # --- A survivor ----------------------------------------------------------

  defmodule Survivor do
    @moduledoc """
    A survivor. Its state is its mode:

    - `hiding`: it stays in its house. It follows the runner that comes
      near it.
    - `follow`: it follows the runner around the walls (the rule `flow`
      with the field `to_runner`, and the rule `arrive` with the target
      `{boid, runner}`), and stays near the other survivors of the herd.
    - `panic`: a zombie is near and the torch is not, or two near
      neighbors panic. It runs from the zombies, and does not follow the
      runner. After some seconds, it follows the runner again if it sees
      the runner, or it waits alone. Then the fear of its neighbors does
      not reach it for 1.5 seconds, so a herd does not panic again from
      its own fear.
      A call does not stop a panic while a zombie is near the survivor.
    - `alone`: it lost the runner, and waits. It follows the runner
      again when the runner comes near, or calls.
    - `wait`: the runner told it to stay (`{stay, Point}`). It stays near
      the place with the other survivors that wait, and makes almost no
      noise. It follows the runner again after a call, or when the runner
      goes away and comes back to touch it.
    - A survivor that waits or is alone inside a house hides there again
      (`hiding`): no zombie sees it through the door.
    - `saved`: it is in the safe house, and stays there. A call of the
      runner at the back door makes a saved survivor near the runner
      follow it again (`leave`), to go with it to the next block. It is
      not saved again before it is out of that safe house.

    The group of a survivor is `hiding`, `herd` or `saved`: the zombies
    hunt only the group `herd`. Its data shows its mode to its neighbors.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SafeHouse, as: House

    # The runner is this near: a hiding or an alone survivor follows it.
    @join 13
    # A survivor that does not see the runner this near for 2.5 seconds is alone.
    @lose 24
    # A zombie this near makes a survivor panic.
    @scare 7
    # A survivor in panic does not hear a call while a zombie is this near.
    @calm 14
    # A survivor this near to the torch of the runner does not panic.
    @torch 8
    # The runner touches a survivor that waits: it follows again.
    @touch 5

    @impl true
    def init(%{pos: pos, house: house, director: director} = start) do
      plan = Map.get(start, :plan, House.classic())
      # A survivor that comes with the runner from the last block follows it.
      mode = Map.get(start, :mode, :hiding)

      {:ok,
       %{
         pos: pos,
         vel: :boids_vec.scale(:boids_vec.random_unit(2), 0.3),
         perception: 26,
         walkable: {:named, :town},
         data: %{mode: mode, house: house},
         state: %{
           mode: mode,
           house: house,
           plan: plan,
           director: director,
           timer: 0,
           rest: 0,
           far: 0,
           wait: nil,
           gone: false,
           heard: 0,
           leaving: false
         }
       }
       |> Map.merge(look(mode, {plan, house}))}
    end

    @doc """
    The group, the speed and the rules of a survivor in a mode. The place
    is `{Plan, House}`: the town and the house of the survivor.
    """
    def look(:hiding, {plan, house}) do
      {x0, y0, x1, y1} = House.inside(House.houses(plan)[house])

      %{
        group: :hiding,
        max_speed: 1.2,
        rules: [
          {:walls, 2.0, %{margin: 2}},
          {:contain, 2.0, %{bounds: {{x0 + 1, y0 + 1}, {x1 - 1, y1 - 1}}, margin: 2}},
          {:separation, 1.5, %{radius: 2.5}},
          {:wander, 0.6}
        ]
      }
    end

    def look(:follow, _place) do
      %{
        group: :herd,
        max_speed: 8.0,
        rules: [
          {:walls, 3.0, %{margin: 1.5}},
          {:flee, 3.0, %{target: {:group, :horde}, radius: 6}},
          {:separation, 1.6, %{radius: 2.6}},
          {:flow, 1.2, %{field: {:named, :to_runner}}},
          {:arrive, 0.8, %{target: {:boid, :runner}, slow_radius: 6}},
          {:cohesion, 0.5, %{radius: 10, groups: [:herd]}},
          {:alignment, 0.3, %{groups: [:herd]}}
        ]
      }
    end

    def look(:panic, _place) do
      %{
        group: :herd,
        max_speed: 10.0,
        rules: [
          {:walls, 3.0, %{margin: 2.5}},
          {:flee, 4.0, %{target: {:group, :horde}, radius: 14}},
          {:separation, 1.6, %{radius: 2.6}},
          {:alignment, 0.8, %{groups: [:herd]}},
          {:wander, 1.0}
        ]
      }
    end

    def look(:enter, _place) do
      %{
        group: :herd,
        max_speed: 7.0,
        rules: [
          {:walls, 2.0, %{margin: 1.5}},
          {:flow, 2.0, %{field: {:named, :to_haven}}},
          {:separation, 1.2, %{radius: 2.2}}
        ]
      }
    end

    def look(:alone, _place) do
      %{
        group: :herd,
        max_speed: 2.0,
        rules: [
          {:walls, 3.0, %{margin: 2.5}},
          {:flee, 3.0, %{target: {:group, :horde}, radius: 8}},
          {:separation, 1.5, %{radius: 2.5}},
          {:wander, 0.4}
        ]
      }
    end

    def look({:wait, point}, _place) do
      %{
        group: :herd,
        max_speed: 2.5,
        rules: [
          {:walls, 3.0, %{margin: 2}},
          {:flee, 3.0, %{target: {:group, :horde}, radius: 6}},
          {:separation, 1.6, %{radius: 2.6}},
          {:arrive, 1.0, %{target: point, slow_radius: 5}},
          {:cohesion, 0.4, %{radius: 8, groups: [:herd]}}
        ]
      }
    end

    def look(:saved, {plan, _house}) do
      {x0, y0, x1, y1} = House.haven(plan)

      %{
        group: :saved,
        max_speed: 2.0,
        rules: [
          {:walls, 2.0, %{margin: 2}},
          {:contain, 3.0, %{bounds: {{x0 + 1, y0 + 1}, {x1 - 1, y1 - 1}}, margin: 3}},
          {:separation, 1.5, %{radius: 2.5}},
          {:wander, 0.4}
        ]
      }
    end

    @impl true
    def handle_decide(_seen, %{state: %{mode: :saved}} = boid), do: {:ok, boid}

    def handle_decide(%{neighbors: neighbors}, %{state: state} = boid) do
      runner = Enum.find(neighbors, &(&1.id == :runner))
      zombie = Enum.find(neighbors, &(&1.group == :horde and &1.dist <= @scare))
      panics = Enum.count(neighbors, &(&1.group == :herd and &1.dist <= 5 and &1.data.mode == :panic))
      fear = Enum.find(neighbors, &(&1.group == :horde and &1.dist <= @calm))

      state = %{
        state
        | timer: max(state.timer - 1, 0),
          rest: max(state.rest - 1, 0),
          heard: max(state.heard - 1, 0)
      }

      near = fn distance -> runner != nil and runner.dist <= distance end
      home = if state.mode in [:alone, :wait], do: House.house_at(state.plan, boid.pos)

      cond do
        # A survivor in a house waits for the runner, or goes with the
        # survivors of its house that follow the runner.
        state.mode == :hiding ->
          if near.(@join) or going?(neighbors, state),
            do: {:ok, mode(boid, :follow, %{state | far: 0})},
            else: {:ok, %{boid | state: state}}

        # Near the door of the safe house, a survivor goes in by itself.
        state.mode == :enter ->
          {:ok, %{boid | state: state}}

        # A survivor that leaves the safe house with the runner does not go
        # in again.
        not state.leaving and House.porch?(state.plan, boid.pos) ->
          {:ok, mode(boid, :enter, state)}

        # A zombie near, and no torch near: panic. A call does not help.
        zombie != nil and not near.(@torch) ->
          {:ok, mode(boid, :panic, %{state | timer: House.steps(1800)})}

        # Fear from the neighbors, but not just after a call.
        state.mode != :panic and state.rest == 0 and panics >= 2 ->
          {:ok, mode(boid, :panic, %{state | timer: House.steps(1500)})}

        # A survivor in panic hears a call only when no zombie is near it.
        state.mode == :panic and state.heard > 0 and fear == nil ->
          {:ok, mode(boid, :follow, %{state | timer: 0, heard: 0, rest: House.steps(2000), far: 0})}

        state.mode == :panic and state.timer > 0 ->
          {:ok, %{boid | state: state}}

        # After a panic, the fear of the neighbors does not reach the
        # survivor for 1.5 seconds. Thus a herd does not panic again and
        # again from its own fear.
        state.mode == :panic ->
          state = %{state | rest: House.steps(1500), far: 0}
          if near.(15), do: {:ok, mode(boid, :follow, state)}, else: {:ok, mode(boid, :alone, state)}

        # A survivor that waits or is alone in a house hides there again.
        home != nil ->
          {:ok, mode(%{boid | state: %{state | house: home}}, :hiding, %{state | house: home})}

        state.mode == :alone ->
          if near.(@join), do: {:ok, mode(boid, :follow, %{state | far: 0})}, else: {:ok, %{boid | state: state}}

        # A survivor that waits: it follows again when the runner went away
        # and comes back to touch it.
        state.mode == :wait ->
          gone = state.gone or not near.(@join)
          state = %{state | gone: gone}

          if gone and near.(@touch),
            do: {:ok, mode(boid, :follow, %{state | far: 0})},
            else: {:ok, %{boid | state: state}}

        # A survivor that follows: it waits alone when it lost the runner.
        near.(@lose) ->
          {:ok, %{boid | state: %{state | far: 0}}}

        state.far + 1 >= House.steps(2500) ->
          {:ok, mode(boid, :alone, %{state | far: 0})}

        true ->
          {:ok, %{boid | state: %{state | far: state.far + 1}}}
      end
    end

    # A neighbor of the same house that follows the runner, near.
    defp going?(neighbors, %{plan: plan, house: house}) do
      box = House.inside(House.houses(plan)[house])

      Enum.any?(
        neighbors,
        &(&1.group == :herd and &1.dist <= 8 and &1.data.mode == :follow and House.in_box?(&1.pos, box))
      )
    end

    # A survivor that comes into the safe house is saved. A survivor that
    # leaves the safe house with the runner (`leave`) is not saved again
    # before it is out of the safe house.
    @impl true
    def handle_act(%{pos: pos, state: %{leaving: true} = state} = boid) do
      if House.safe?(state.plan, pos), do: {:ok, boid}, else: {:ok, %{boid | state: %{state | leaving: false}}}
    end

    def handle_act(%{pos: pos, state: %{mode: mode} = state} = boid)
        when mode in [:follow, :panic, :alone, :enter, :wait] do
      if House.safe?(state.plan, pos), do: {:ok, mode(boid, :saved, state)}, else: {:ok, boid}
    end

    def handle_act(boid), do: {:ok, boid}

    # The call of the runner: the survivor follows again, and the fear of
    # its neighbors does not reach it for 2 seconds. A survivor in panic
    # follows only when no zombie is near it (`handle_decide/2`).
    @impl true
    def handle_cast({:call, _from}, %{state: %{mode: :panic} = state} = boid) do
      {:noreply, %{boid | state: %{state | heard: House.steps(1500)}}}
    end

    def handle_cast({:call, _from}, %{state: %{mode: mode} = state} = boid) when mode in [:follow, :alone, :wait] do
      {:noreply, mode(boid, :follow, %{state | timer: 0, rest: House.steps(2000), far: 0})}
    end

    # A call at the back door of the safe house: a saved survivor near the
    # runner follows it again, to go with it to the next block.
    def handle_cast({:leave, _from}, %{state: %{mode: :saved} = state} = boid) do
      {:noreply, mode(boid, :follow, %{state | leaving: true, timer: 0, rest: House.steps(2000), far: 0})}
    end

    # The order Stay: a survivor that follows waits at the place.
    def handle_cast({:stay, point}, %{state: %{mode: :follow} = state} = boid) do
      {:noreply, mode(boid, :wait, %{state | wait: point, gone: false})}
    end

    # A scene or a test can make a survivor panic.
    def handle_cast(:scare, %{group: :herd, state: state} = boid) do
      {:noreply, mode(boid, :panic, %{state | timer: House.steps(2500)})}
    end

    # A bite: the survivor tells the director, which starts a zombie at
    # its place, and stops.
    def handle_cast(:bitten, %{group: :herd, pos: pos, state: %{director: director}} = boid) do
      GenServer.cast(director, {:bitten, pos})
      {:stop, :normal, boid}
    end

    def handle_cast(_message, boid), do: {:noreply, boid}

    # A change of the mode changes the rules, the group, and the data
    # that the neighbors see.
    defp mode(%{state: %{mode: mode}} = boid, mode, state), do: %{boid | state: state}

    defp mode(%{state: %{house: house}} = boid, mode, state) do
      look = look(if(mode == :wait, do: {:wait, state.wait}, else: mode), {state.plan, house})
      boid = :boids_boid.update(boid, look)
      %{boid | state: %{state | mode: mode}, data: %{mode: mode, house: house}}
    end
  end

  # --- A zombie ------------------------------------------------------------

  defmodule Zombie do
    @moduledoc """
    A zombie. It walks slowly in the streets, and flees from the torch of
    the runner. It finds the survivors with its eyes and its ears:

    - It sees a survivor of the herd that is near, when no wall is on the
      line between them (`SafeHouse.clear?/2`). A door does not block the
      sight. From the survivors that it sees, it picks the one that is
      most alone: the survivor with the fewest survivors near it. It
      walks to that survivor, and runs at it when it is near. A zombie
      that touches a survivor bites it, then rests for a moment.
    - It hears a noise (`{noise, Point}` from the director): the steps of
      the runner, a call, a scream of a survivor in panic, or a lure. It
      goes to the place of the noise and searches there.
    - Its interest ends after some seconds with no sight and no noise.
      It does not wait at a wall for a survivor that it cannot reach:
      after some seconds of hunt with no bite, on one survivor or on
      more, it gives up. Then it leaves: it walks away from that place,
      and sees only the survivors very near it for a time.
    - It remembers the place where it gave up: for some seconds, a noise
      near that place does not bring it back, also a lure. So a can
      thrown again and again to one place stops to work.
    - A lure (`{lure, Point}`) comes before other noises.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SafeHouse, as: House

    # A zombie sees a survivor this near, when no wall is between them.
    @sight 20
    # A zombie that leaves sees only the survivors this near.
    @near 6
    # The seconds of interest after a sight or a noise.
    @interest 7000
    # The longest hunt with no bite: of one survivor or of more, and of
    # noises.
    @hunt 12000
    # The time that a zombie does not go back to the noises near the
    # place where it gave up, and how near.
    @forget 30000
    @there 15
    # The time that a zombie leaves, and how far it goes from the place
    # where it lost interest.
    @leave 12000
    @away 40

    @impl true
    def init(%{pos: pos, sight: sight}), do: start(pos, sight)
    def init(pos), do: start(pos, House.sight())

    defp start(pos, sight) do
      {:ok,
       %{
         pos: pos,
         vel: :boids_vec.scale(:boids_vec.random_unit(2), 1.0),
         group: :horde,
         perception: 30,
         max_force: 40,
         walkable: {:named, :horde},
         data: %{target: nil, mode: :roam},
         state: %{
           mode: :roam,
           target: nil,
           noise: nil,
           interest: 0,
           rest: 0,
           hunt: 0,
           bored: 0,
           gave_up: nil,
           forget: 0,
           sight: sight
         }
       }
       |> Map.merge(look(:roam, nil))}
    end

    @doc "The speed and the rules of a zombie in a mode."
    def look(mode, target) do
      {speed, aim} =
        case {mode, target} do
          {:chase, id} -> {6.0, [{:pursue, 1.5, %{target: {:boid, id}}}]}
          {:stalk, id} -> {3.6, [{:seek, 1.0, %{target: {:boid, id}}}]}
          {:noise, point} -> {4.2, [{:arrive, 1.0, %{target: point, slow_radius: 6}}, {:wander, 0.4}]}
          {:leave, point} -> {3.0, [{:flee, 1.0, %{target: point, radius: @away}}, {:wander, 0.6}]}
          {:rest, _} -> {1.5, [{:wander, 0.5}]}
          {:roam, _} -> {2.4, [{:wander, 1.0}]}
        end

      %{
        max_speed: speed,
        rules:
          [{:flee, 6.0, %{target: {:boid, :runner}, radius: 8}}, {:walls, 3.0, %{margin: 2.5}}] ++
            aim ++ [{:separation, 1.2, %{radius: 2.4, groups: [:horde]}}]
      }
    end

    @doc """
    The survivor of the herd that a zombie picks from its neighbors: the
    one with the fewest other survivors of the herd 5 units near it, and
    then the nearest one. Nil when it sees none.
    """
    def pick(neighbors) do
      herd = for n <- neighbors, n.group == :herd, do: n

      case herd do
        [] ->
          nil

        _ ->
          Enum.min_by(herd, fn n ->
            alone = Enum.count(herd, &(&1.id != n.id and :boids_vec.dist(&1.pos, n.pos) <= 5))
            {alone, n.dist}
          end)
      end
    end

    @doc """
    The survivors of the herd that a zombie at a place sees: near, and
    with no wall between. The grid is the grid of the people of the town.
    """
    def seen(neighbors, pos, sight, grid \\ House.sight()) do
      for n <- neighbors, n.group == :herd, n.dist <= sight, House.clear?(grid, pos, n.pos), do: n
    end

    @impl true
    def handle_decide(%{neighbors: neighbors, lookup: lookup}, %{pos: pos, state: state} = boid) do
      state = %{
        state
        | interest: max(state.interest - 1, 0),
          rest: max(state.rest - 1, 0),
          bored: max(state.bored - 1, 0),
          forget: max(state.forget - 1, 0)
      }

      bite = Enum.find(neighbors, &(&1.group == :herd and &1.dist <= 1.4))
      sight = if state.bored > 0, do: @near, else: @sight
      target = pick(seen(neighbors, pos, sight, Map.get(state, :sight) || House.sight()))

      cond do
        state.rest > 0 ->
          {:ok, %{boid | state: state}}

        bite != nil ->
          with {:ok, %{pid: pid}} when is_pid(pid) <- lookup.(bite.id), do: :gen_boid.cast(pid, :bitten)
          {:ok, mode(boid, :rest, nil, %{state | rest: House.steps(1200), hunt: 0})}

        # A long hunt with no bite: the zombie gives up.
        (target != nil or (state.noise != nil and state.interest > 0)) and state.hunt >= House.steps(@hunt) ->
          {:ok, leave(boid, state)}

        target != nil ->
          mode = if target.dist <= 12, do: :chase, else: :stalk
          state = %{state | interest: House.steps(@interest), hunt: state.hunt + 1, noise: nil}
          {:ok, mode(boid, mode, target.id, state)}

        state.noise != nil and state.interest > 0 ->
          {:ok, mode(boid, :noise, state.noise, %{state | hunt: state.hunt + 1})}

        # The interest ends: a zombie that hunted or heard leaves.
        state.mode in [:chase, :stalk, :noise] ->
          {:ok, leave(boid, state)}

        state.mode == :leave and state.bored > 0 and :boids_vec.dist(pos, state.target) < @away ->
          {:ok, %{boid | state: state}}

        true ->
          {:ok, mode(boid, :roam, nil, %{state | noise: nil})}
      end
    end

    defp leave(boid, state) do
      state = %{
        state
        | noise: nil,
          interest: 0,
          hunt: 0,
          bored: House.steps(@leave),
          gave_up: boid.pos,
          forget: House.steps(@forget)
      }

      mode(boid, :leave, boid.pos, state)
    end

    # A noise or a lure: the zombie goes to its place, and searches
    # there. A zombie that hunts a survivor near it does not turn to a
    # noise, and a noise near the place where it gave up does not bring
    # it back.
    @impl true
    def handle_cast({kind, point}, %{state: state} = boid) when kind in [:noise, :lure] do
      there = state.forget > 0 and :boids_vec.dist(point, state.gave_up) <= @there
      if state.mode == :chase or there, do: {:noreply, boid}, else: {:noreply, %{boid | state: heard(state, point)}}
    end

    def handle_cast(_message, boid), do: {:noreply, boid}

    # A new noise: the hunt time goes on from a noise to the next.
    defp heard(state, point), do: %{state | noise: point, interest: House.steps(@interest), bored: 0}

    defp mode(%{state: %{mode: mode, target: target}} = boid, mode, target, state), do: %{boid | state: state}

    defp mode(boid, mode, target, state) do
      boid = :boids_boid.update(boid, look(mode, target))
      %{boid | state: %{state | mode: mode, target: target}, data: %{target: target, mode: mode}}
    end
  end

  # --- The director --------------------------------------------------------

  defmodule Director do
    @moduledoc """
    The process of a run: the town of the night, the phase (`night` or
    `done`), the time to the dawn, the counts of the survivors, the call
    of the runner, and the zombies that come from the edges.

    A run crosses a big town on a route of blocks. The runner comes into
    each block at the edge from the last block, and the safe house is at
    the edge to the next block. The runner goes through the back door of
    the safe house to the next block, also before the dawn. At the dawn,
    a runner in the safe house goes on to the next block, and a runner
    outside ends the run. Each block has more zombies. The back door of
    the last block goes out of the big town, and the run is won.

    The survivors in a safe house count for the run. The survivors that
    follow the runner near it go with it through the back door. They
    count only in a safe house of a later block, or when they go out of
    the big town with the runner.

    The option `town: :classic` gives the first town of the game, with no
    back door: the night ends at the dawn, or when no survivor is outside
    the safe house.
    """
    use GenServer
    alias BoidsExamples.Games.SafeHouse, as: House

    @doc """
    The setting of a night: the survivors in each house, the zombies at
    the start, a new zombie each `every` seconds up to `most` zombies,
    and the seconds to the dawn.
    """
    def setting, do: %{survivors: %{north: 5, south: 5, east: 6}, zombies: 5, every: 7, most: 16, dawn: 180}

    # The runner calls again after this time.
    @again 2500
    # A call reaches the survivors and the zombies this near.
    @call_survivors 40
    @call_zombies 50
    # The noise of steps: this far at the top speed of the runner, and
    # less at a lower speed (`loudness/1`). A survivor in panic screams
    # this far.
    @loud 22
    @top 11.0
    @scream 14
    # The cans of a night, the farthest throw, and the noise of a can:
    # its distance and its time. The runner picks up a can this near.
    @lures 2
    @throw 40
    @lure 45
    @rattle 5000
    @pick 3
    # The order Stay reaches the survivors this near.
    @stay 20
    # The survivors that follow the runner this near go with it to the
    # next block. A call this near to the back door of the safe house
    # takes the saved survivors this near to the runner with it.
    @with_runner 24
    @leave_near 12
    @leave_with 12
    # The director sends the noises to the zombies each this many ticks.
    @hear 4

    def start_link(world, options), do: GenServer.start_link(__MODULE__, {world, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})

    @impl true
    def init({world, options}) do
      # The director stops with the world.
      Process.monitor(world)
      space = :boids.space(world)
      send(self(), :check)
      {:ok, night(run(%{space: space, options: options, way: nil}))}
    end

    # A new run: the route through the big town, its first block, and no
    # survivor saved. A test can start at a block of the route.
    defp run(%{options: options} = state) do
      seed = Map.get_lazy(options, :seed, fn -> :rand.uniform(1_000_000) end)

      Map.merge(state, %{
        seed: seed,
        route: House.route(seed),
        number: Map.get(options, :block, 1),
        out: false,
        run: %{saved: 0, lost: 0, total: 0}
      })
    end

    # The town of the night, its grids and its setting.
    defp town(%{space: space, options: options, number: number} = state) do
      plan = if options[:town] == :classic, do: House.classic(), else: House.generate(state.seed, number)
      grid = House.town(plan)
      :ok = :boids.set_grid(space, :town, grid)
      :ok = :boids.set_grid(space, :horde, House.horde(plan))
      # The ways into the safe house, for the survivors near its door.
      :ok = :boids.set_field(space, :to_haven, :boids_field.new(grid, House.haven_cells(plan)))

      harder =
        if plan.chain,
          do: %{zombies: min(3 + number, 8), every: max(8 - number, 4), most: min(12 + 2 * number, 22), dawn: 210},
          else: %{}

      setting =
        setting()
        |> Map.merge(%{survivors: plan.survivors})
        |> Map.merge(harder)
        |> Map.merge(Map.take(options, Map.keys(setting())))

      Map.merge(state, %{
        plan: plan,
        grid: grid,
        setting: setting,
        walls: House.wall_boxes(plan),
        doors: House.door_boxes(plan)
      })
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, report(state), state}

    @impl true
    def handle_cast({:bitten, pos}, %{phase: :night} = state) do
      {:ok, _} = :gen_boid.start(state.space, House.Zombie, %{pos: pos, sight: state.grid})
      {:noreply, %{state | lost: state.lost + 1}}
    end

    def handle_cast({:input, %{"keys" => names}}, %{phase: :night, runner: runner} = state) when is_list(names) do
      keys =
        for name <- names, name in ["left", "right", "up", "down", "run"], into: %{} do
          {String.to_existing_atom(name), true}
        end

      :gen_boid.cast(runner, {:keys, keys})
      {:noreply, state}
    end

    # A tap or a click on a place: the runner walks there, around the walls.
    def handle_cast({:input, %{"to" => [x, y]}}, %{phase: :night, aim: true} = state)
        when is_number(x) and is_number(y) do
      {:noreply, throw(state, {x * 1.0, y * 1.0})}
    end

    def handle_cast({:input, %{"to" => [x, y]}}, %{phase: :night} = state) when is_number(x) and is_number(y) do
      {goal, cell} = House.open_place(state.grid, {x * 1.0, y * 1.0})
      field = :boids_field.new(state.grid, [cell], %{margin: [2]})
      path = :boids_field.path(field, state.runner_at) ++ [goal]
      :gen_boid.cast(state.runner, {:to, path, goal})
      {:noreply, state}
    end

    # The button Stay: the survivors near the runner that follow it wait
    # at their place.
    def handle_cast({:input, %{"stay" => true}}, %{phase: :night} = state) do
      {:noreply, stay(state)}
    end

    # The button Lure: the next tap throws a lure. A second press puts it
    # back.
    def handle_cast({:input, %{"aim" => true}}, %{phase: :night} = state) do
      {:noreply, %{state | aim: not state.aim and state.lures > 0}}
    end

    def handle_cast({:input, %{"call" => true}}, %{phase: :night} = state) do
      if state.called == nil or now() - state.called >= @again, do: {:noreply, call(state)}, else: {:noreply, state}
    end

    def handle_cast({:input, %{"go" => true}}, %{phase: :done} = state), do: {:noreply, night(run(state))}
    def handle_cast(_message, state), do: {:noreply, state}

    @impl true
    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    def handle_info(:check, state) do
      Process.send_after(self(), :check, BoidsExamples.Scene.tick())
      {:noreply, check(state)}
    end

    # The call: the survivors near the runner follow it again, and the
    # zombies near it hear a noise there.
    defp call(%{space: space} = state) do
      rows = :boids.snapshot(space, :local)

      case Enum.find(rows, &(&1.id == :runner)) do
        nil ->
          state

        %{pos: at} ->
          back = House.back_door(state.plan)
          leave = back != nil and :boids_vec.dist(at, back) <= @leave_near

          for %{group: group, pos: pos, id: id} <- rows do
            cond do
              group == :herd and :boids_vec.dist(pos, at) <= @call_survivors ->
                cast(space, id, {:call, at})

              leave and group == :saved and :boids_vec.dist(pos, at) <= @leave_with ->
                cast(space, id, {:leave, at})

              group == :horde and :boids_vec.dist(pos, at) <= House.muffle(state.plan, at, @call_zombies) ->
                cast(space, id, {:noise, at})

              true ->
                :ok
            end
          end

          %{state | called: now(), call: at, calls: state.calls + 1}
      end
    end

    # The order Stay: the survivors near the runner that follow it wait
    # at the middle of their group.
    defp stay(%{space: space, runner_at: at} = state) do
      rows = :boids.snapshot(space, :local)

      near =
        for %{group: :herd, data: %{mode: :follow}, pos: pos, id: id} <- rows,
            :boids_vec.dist(pos, at) <= @stay,
            do: {id, pos}

      case near do
        [] ->
          state

        _ ->
          {sx, sy} = Enum.reduce(near, {0.0, 0.0}, fn {_, pos}, sum -> :boids_vec.add(sum, pos) end)
          {middle, _cell} = House.open_place(state.grid, {sx / length(near), sy / length(near)})
          for {id, _} <- near, do: cast(space, id, {:stay, middle})
          %{state | stays: state.stays + 1}
      end
    end

    # A lure: a can of stones that rattles where it falls. The throw goes
    # to the tap, at most `@throw` units from the runner, and falls in an
    # open place. The zombies that hear it go there. The can stays there,
    # and the runner can pick it up again (`pick/1`).
    defp throw(%{runner_at: from} = state, to) do
      far = :boids_vec.dist(from, to)
      to = if far > @throw, do: :boids_vec.add(from, :boids_vec.scale(:boids_vec.sub(to, from), @throw / far)), else: to
      {place, _cell} = House.open_place(state.grid, to)
      %{state | aim: false, lures: state.lures - 1, cans: state.cans ++ [{place, now()}], throws: state.throws + 1}
    end

    # The runner picks up each can near it.
    defp pick(%{runner_at: at, cans: cans} = state) do
      {near, far} = Enum.split_with(cans, fn {place, _} -> :boids_vec.dist(place, at) <= @pick end)
      %{state | cans: far, lures: state.lures + length(near)}
    end

    defp rattles?({_, thrown}), do: now() - thrown < @rattle

    # The noises of this tick, as `{Point, Distance, Kind}`: the steps of
    # the runner and of the survivors, the screams of the survivors in
    # panic, and the cans that rattle.
    defp noises(state, rows) do
      steps =
        for %{group: group, pos: pos, vel: vel} = row <- rows,
            group == :runner or (group == :herd and row.data.mode != :panic),
            do: {pos, House.muffle(state.plan, pos, loudness(:boids_vec.norm(vel))), :noise}

      screams =
        for %{group: :herd, data: %{mode: :panic}, pos: pos} <- rows,
            do: {pos, House.muffle(state.plan, pos, @scream), :noise}

      lures = for {place, _} = can <- state.cans, rattles?(can), do: {place, @lure, :lure}
      Enum.filter(steps ++ screams ++ lures, fn {_, distance, _} -> distance >= 1 end)
    end

    @doc """
    The distance of the noise of steps at a speed: `@loud` at the top
    speed of the runner, and less with the square of a lower speed. So a
    walk is quiet, and a run makes a big ring. None below a speed of 1.
    """
    def loudness(speed) when speed < 1.0, do: 0.0
    def loudness(speed), do: Float.round(@loud * min(speed / @top, 1.2) ** 2, 1)

    # Each zombie hears the nearest noise that reaches it: a lure before
    # other noises.
    defp hear(%{space: space} = state, rows, noises) do
      for %{group: :horde, id: id, pos: pos} <- rows do
        heard =
          for {point, distance, kind} <- noises,
              (d = :boids_vec.dist(point, pos)) <= distance,
              do: {if(kind == :lure, do: 0, else: 1), d, point, kind}

        case Enum.min(heard, fn -> nil end) do
          nil -> :ok
          {_, _, point, kind} -> cast(space, id, {kind, point})
        end
      end

      state
    end

    defp cast(space, id, message) do
      case :boids.whereis(space, id) do
        pid when is_pid(pid) -> :gen_boid.cast(pid, message)
        _ -> :ok
      end
    end

    # At each tick: the counts, the new zombies, and the end of the night.
    defp check(%{phase: :done} = state), do: state

    defp check(%{space: space, setting: setting} = state) do
      rows = :boids.snapshot(space, :local)
      count = fn group -> Enum.count(rows, &(&1.group == group)) end
      runner = Enum.find(rows, &(&1.id == :runner))
      time = now() - state.start

      hiding =
        for {name, _} <- House.houses(state.plan), into: %{} do
          {name, Enum.count(rows, &(&1.group == :hiding and &1.data.house == name))}
        end

      state = %{
        state
        | time: time,
          herd: count.(:herd),
          saved: count.(:saved),
          hiding: hiding,
          zombies: count.(:horde),
          runner_at: if(runner, do: runner.pos, else: state.runner_at),
          to: runner && runner.data.to,
          running: runner != nil and runner.data.running
      }

      state = state |> way() |> pick()
      noises = noises(state, rows)

      state = %{
        state
        | noise: noise_of(noises, state.runner_at),
          sounds: for({{x, y}, distance, :noise} <- noises, {x, y} != state.runner_at, do: [r(x), r(y), distance]),
          ticks: state.ticks + 1
      }

      state = if rem(state.ticks, @hear) == 0, do: hear(state, rows, noises), else: state

      state = if time >= state.next_zombie, do: zombie(state), else: state

      chain = state.plan.chain
      dawn = time >= setting.dawn * 1000

      cond do
        chain and House.back?(state.plan, state.runner_at) -> next(state)
        chain and dawn and House.safe?(state.plan, state.runner_at) -> next(state)
        dawn -> finish(state)
        not chain and time > 1000 and state.herd == 0 and Enum.sum(Map.values(hiding)) == 0 -> finish(state)
        true -> state
      end
    end

    # The distance of the noise of the runner, for the page.
    defp noise_of(noises, at) do
      Enum.find_value(noises, 0, fn {point, distance, _} -> if point == at, do: distance end)
    end

    defp r(number), do: Float.round(number * 1.0, 1)

    # The way to the runner, around the walls: a field with the cell of
    # the runner as its goal. The survivors that follow read it (the rule
    # `flow`). A new field comes only when the runner goes to another cell.
    defp way(%{space: space, runner_at: pos} = state) do
      cell = :boids_grid.cell(state.grid, pos)

      if cell != state.way do
        :ok = :boids.set_field(space, :to_runner, :boids_field.new(state.grid, [cell], %{margin: [2]}))
      end

      %{state | way: cell}
    end

    # A new zombie at an edge of the town, up to the most zombies.
    defp zombie(%{setting: setting} = state) do
      if state.zombies < setting.most do
        {:ok, _} =
          :gen_boid.start(state.space, House.Zombie, %{pos: Enum.random(House.edges(state.plan)), sight: state.grid})
      end

      %{state | next_zombie: state.next_zombie + setting.every * 1000}
    end

    # The next block: the survivors of this block count for the run. The
    # survivors that follow the runner near it come with it, and count only
    # in a safe house of a later block. From the last block, the runner
    # goes out of the big town with them: they are saved, and the run is
    # won. A survivor that came from the last block counts in the total of
    # that block, not again here.
    defp next(%{run: run} = state) do
      with_runner = following(state)

      run = %{
        saved: run.saved + state.saved,
        lost: run.lost + state.lost,
        total: run.total + state.total - state.carried
      }

      if state.plan.last,
        do:
          finish(%{
            state
            | run: %{run | saved: run.saved + with_runner},
              saved: 0,
              lost: 0,
              total: 0,
              carried: 0,
              out: true
          }),
        else: night(%{state | run: run, number: state.number + 1, carry: with_runner})
    end

    # The survivors that follow the runner, near it or in the safe house.
    defp following(%{space: space, runner_at: at, plan: plan}) do
      Enum.count(:boids.snapshot(space, :local), fn row ->
        row.group == :herd and row.data.mode == :follow and
          (:boids_vec.dist(row.pos, at) <= @with_runner or House.safe?(plan, row.pos))
      end)
    end

    defp finish(state) do
      :gen_boid.cast(state.runner, {:keys, %{}})
      %{state | phase: :done}
    end

    # Start a night: clear the world, make the town, then the survivors in
    # their houses, the zombies in the streets, and the runner at its start.
    defp night(%{space: space} = state) do
      for %{id: id} <- :boids.snapshot(space, :local), do: :boids.remove(space, id)
      %{options: options, setting: setting, plan: plan, grid: grid} = state = town(state)

      survivors =
        case options[:survivors_at] do
          nil ->
            for {house, number} <- setting.survivors,
                _ <- 1..number//1,
                do: {house, House.place(House.houses(plan)[house])}

          places ->
            places
        end

      for {house, pos} <- survivors do
        {:ok, _} = :gen_boid.start(space, House.Survivor, %{pos: pos, house: house, director: self(), plan: plan})
      end

      # The survivors that came with the runner from the last block.
      carry = Map.get(state, :carry, 0)

      for pos <- House.entry_places(plan, carry) do
        {:ok, _} =
          :gen_boid.start(space, House.Survivor, %{pos: pos, house: :west, director: self(), plan: plan, mode: :follow})
      end

      zombies =
        if is_list(setting.zombies), do: setting.zombies, else: Enum.take(House.streets(plan), setting.zombies)

      for pos <- zombies, do: {:ok, _} = :gen_boid.start(space, House.Zombie, %{pos: pos, sight: grid})

      # A test can put the runner at a place in the first block of a run.
      start =
        if state.number == Map.get(options, :block, 1),
          do: Map.get(options, :runner, House.start_place(plan)),
          else: House.start_place(plan)

      {:ok, runner} = :gen_boid.start(space, House.Runner, start)

      Map.merge(state, %{
        phase: :night,
        runner: runner,
        total: length(survivors) + carry,
        carried: carry,
        carry: 0,
        herd: carry,
        saved: 0,
        lost: 0,
        hiding: %{},
        zombies: length(zombies),
        called: nil,
        call: nil,
        calls: 0,
        runner_at: start,
        to: nil,
        running: false,
        aim: false,
        lures: @lures,
        cans: [],
        throws: 0,
        stays: 0,
        noise: 0,
        sounds: [],
        ticks: 0,
        start: now(),
        time: 0,
        next_zombie: setting.every * 1000,
        way: nil
      })
      |> way()
    end

    defp report(state) do
      left = max(state.setting.dawn - div(state.time, 1000), 0)
      hiding = Enum.sum(Map.values(state.hiding))
      call = if state.call && now() - state.called < 1200, do: Tuple.to_list(state.call), else: nil
      cans = for {{x, y}, _} = can <- state.cans, do: [x, y, rattles?(can)]
      run = state.run
      town = if state.plan.chain, do: [["Block", "#{state.number} of #{length(state.route)}"]], else: []
      back = House.back_door(state.plan)

      %{
        r:
          town ++
            [
              ["Saved", "#{state.saved} of #{state.total}"],
              ["Herd", state.herd],
              ["Hiding", hiding],
              ["Lost", state.lost],
              ["Lures", state.lures],
              ["Dawn", if(state.phase == :done, do: "Done", else: "#{left} s")]
            ],
        h: %{ground: "night", zones: zones(state)},
        x: %{
          phase: state.phase,
          saved: state.saved,
          total: state.total,
          herd: state.herd,
          hiding: hiding,
          lost: state.lost,
          left: left,
          calls: state.calls,
          call: call,
          runner: Tuple.to_list(state.runner_at),
          to: state.to,
          noise: state.noise,
          aim: state.aim,
          lures: state.lures,
          cans: cans,
          sounds: state.sounds,
          stays: state.stays,
          throws: state.throws,
          throw: @throw,
          thrust: state.running,
          safe: false,
          chain: state.plan.chain,
          town: state.number,
          blocks: length(state.route),
          out: state.out,
          exit: state.plan.exit,
          map: map(state),
          seed: state.seed,
          back: back && Tuple.to_list(back),
          run_saved: run.saved + state.saved,
          run_lost: run.lost + state.lost,
          run_total: run.total + state.total - state.carried,
          carried: state.carried,
          walls: state.walls,
          doors: state.doors
        }
      }
    end

    # The big town for the page: its size, the blocks of the route, and the
    # block of the night.
    defp map(%{plan: %{chain: true}} = state) do
      %{size: 4, path: for(%{block: {c, r}} <- state.route, do: [c, r]), at: state.number - 1}
    end

    defp map(_state), do: nil

    # The safe house, and each house that still has survivors in it.
    defp zones(state) do
      {x0, y0, x1, y1} = House.haven(state.plan)
      haven = [x0, y0, x1, y1, "cool", "Safe house"]

      houses =
        for {name, ring} <- House.houses(state.plan), (count = Map.get(state.hiding, name, 0)) > 0 do
          {x0, y0, x1, y1} = House.inside(ring)
          [x0, y0, x1, y1, "gold", "#{count} hiding"]
        end

      [haven | houses]
    end

    defp now, do: System.monotonic_time(:millisecond)
  end

  # --- The scene -----------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: the survivors (a list of `{House, Pos}` in survivors_at),
  # the zombies (a number, or a list of places), `every`, `most`, `dawn`,
  # and the place of the runner.
  @impl true
  def start(options) do
    {:ok, world} =
      :boids.start_world(
        bounds: {{0, 0}, {@width, @height}},
        wrap: false,
        cell_size: 10,
        defaults: %{tick: BoidsExamples.Scene.tick()}
      )

    {:ok, director} = Director.start_link(world, options || %{})
    {:ok, %{space: :boids.space(world), director: director}}
  end

  @impl true
  def kinds(_scene) do
    [
      %{name: "hiding survivors", shape: "person", color: "wool", size: 1.5},
      %{name: "survivors that follow", shape: "person", color: "gold", size: 1.5},
      %{name: "survivors in panic", shape: "person", color: "plum", size: 1.5},
      %{name: "survivors alone", shape: "person", color: "rock", size: 1.5},
      %{name: "saved survivors", shape: "person", color: "cool", size: 1.5},
      %{name: "runner", shape: "person", color: "warm", size: 2.0},
      %{name: "zombies", shape: "zombie", color: "leaf", size: 1.7},
      %{name: "zombies that hunt", shape: "hunter", color: "leaf", size: 1.7},
      %{name: "zombies that leave", shape: "leaver", color: "leaf", size: 1.7}
    ]
  end

  @impl true
  def header(%{director: director}) do
    status = Director.status(director)
    status.h |> Map.put(:walls, status.x.walls) |> Map.put(:doors, status.x.doors)
  end

  @impl true
  def look(_scene, %{group: :runner, vel: vel}), do: {5, BoidsExamples.Scene.angle(vel), 0}

  def look(_scene, %{group: :horde, vel: vel, data: data}) do
    kind = Map.get(%{chase: 7, stalk: 7, noise: 7, leave: 8}, Map.get(data, :mode), 6)
    {kind, BoidsExamples.Scene.angle(vel), 0}
  end

  def look(_scene, %{group: :saved, vel: vel}), do: {4, BoidsExamples.Scene.angle(vel), 0}
  def look(_scene, %{group: :hiding, vel: vel}), do: {0, BoidsExamples.Scene.angle(vel), 0}

  def look(_scene, %{data: %{mode: mode}, vel: vel}) do
    {Map.get(%{follow: 1, panic: 2, alone: 3}, mode, 1), BoidsExamples.Scene.angle(vel), 0}
  end

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
