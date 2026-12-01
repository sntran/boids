defmodule BoidsExamples.Games.HedgeRun do
  @moduledoc """
  Hedge Run: a maze chase in a garden. The person is a mouse in a maze of
  hedges, with seeds on its paths. The mouse eats all the seeds of a
  garden to go to the next garden. Four cats hunt the mouse, each in its
  own way, and a cat that catches the mouse 3 times ends the game. After
  the mouse eats a berry, the cats run from it for some seconds, and the
  mouse can send a cat back to its den.

  The example shows these parts of the library:

  - A grid of walls (`boids_grid`): the hedges are a grid of the world,
    and each animal has the option `walkable`. No force can push an
    animal into a hedge.
  - Fields of directions (`boids_field`) and the rule `flow`. The tracker
    follows a field to the cell of the mouse. The ambusher follows a
    field to a cell in front of the mouse: the place where the mouse will
    be. The director makes a field again only when the cell of its goal
    changes, and with a limit: the nose of the cat. A cat out of the
    limit smells nothing, and wanders. A cat that goes to its den, and
    the warden that goes back to its path, follow fields that do not
    change.
  - The rules `wander` and `pursue`: the prowler wanders, and chases the
    mouse only when the mouse is near and in sight.
  - The rule `follow`: the warden patrols a path through the maze, and
    leaves it to chase the mouse when it sees it.
  - The rule `evade`: after the mouse eats a berry, the cats run from it.
  - A boid that a person controls: the force of the mouse is a rule of
    its own, a function that keeps the mouse in the middle of a path and
    turns it at the next crossing.

  The `Director` is the process of a garden: the seeds and the berries,
  the lives of the mouse, the fields that move with the mouse, the time
  of a berry, and the end of a garden.
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "hedge-run",
      title: "Hedge Run",
      tag: "Keys",
      pitch:
        "Run through a hedge maze as a mouse, and eat all the seeds. Four cats hunt you, each in its own way. Eat a berry, and the cats run from you for some seconds.",
      shows:
        "fields of directions that follow a goal that moves, with a limit and a window, a grid of hedges that no animal goes through, and the rules flow, pursue, wander, follow and evade.",
      icon:
        ~S(<rect class="fill-rock" x="4" y="4" width="48" height="6" opacity="0.6"/><rect class="fill-rock" x="4" y="46" width="48" height="6" opacity="0.6"/><rect class="fill-rock" x="14" y="18" width="10" height="20" opacity="0.6"/><rect class="fill-rock" x="32" y="18" width="10" height="20" opacity="0.6"/><circle class="fill-rock" cx="9" cy="28" r="1.5"/><circle class="fill-rock" cx="28" cy="14" r="1.5"/><circle class="fill-rock" cx="47" cy="28" r="1.5"/><circle class="fill-boid" cx="28" cy="28" r="4"/><circle class="fill-warm" cx="28" cy="41" r="4.5"/><circle class="fill-cool" cx="47" cy="14" r="4.5"/>),
      order: 150
    }
  end

  # The maze: 27 by 15 cells, each of 6 by 6 units.
  @cell 6.0
  @cols 27
  @rows 15

  # A cat catches the mouse at this distance.
  @catch_at 3.4
  @lives 3

  # The ambusher goes to the cell that is this number of cells in front
  # of the mouse.
  @ahead 4

  # The directions of the keys, as steps from cell to cell.
  @dirs %{left: {-1, 0}, right: {1, 0}, up: {0, 1}, down: {0, -1}}

  @doc "The box of the world."
  def box, do: {@cols * @cell, @rows * @cell}

  @doc "The side of a cell."
  def cell_size, do: @cell

  @doc "The distance at which a cat catches the mouse."
  def catch_at, do: @catch_at

  @doc "The lives of the mouse at the start of a game."
  def lives, do: @lives

  @doc "The number of cells from the mouse to the goal of the ambusher."
  def ahead_cells, do: @ahead

  @doc """
  The gardens. The rows of a maze are text, the top first: `#` is a
  hedge, `.` a seed, `o` a berry, `M` the nest of the mouse, and `T`,
  `A`, `P` and `W` the dens of the tracker, the ambusher, the prowler
  and the warden. `path` is the loop of the warden: the corners, as
  `{column, row}` with the row from the top. `pace` multiplies the
  speeds of the cats, `berry` is the seconds of a berry, and `noses` the
  limits of the fields of the tracker and of the ambusher.
  """
  def gardens do
    [
      %{
        name: "The herb garden",
        rows: [
          "###########################",
          "#T.......................A#",
          "#.###.#####.###.#####.###.#",
          "#o#...#...#.....#...#...#o#",
          "#.#.###.#.###.###.#.###.#.#",
          "#...#...#.........#...#...#",
          "#.###.#####.#.#.#####.###.#",
          "#.###.......#M#.......###.#",
          "#.###.#####.#.#.#####.###.#",
          "#...#...#.........#...#...#",
          "#.#.###.#.###.###.#.###.#.#",
          "#o#...#...#.....#...#...#o#",
          "#.###.#####.###.#####.###.#",
          "#W.......................P#",
          "###########################"
        ],
        path: [{1, 1}, {25, 1}, {25, 13}, {1, 13}],
        pace: 1.0,
        berry: 8.0,
        noses: {16, 12}
      },
      %{
        name: "The rose garden",
        rows: [
          "###########################",
          "#T......#.........#......A#",
          "#.#####.#.#.#.#.#.#.#####.#",
          "#.....#...#..M..#...#.....#",
          "#.###.#######.#######.###.#",
          "#.....#...#.....#...#.....#",
          "#.#####.#.#.###.#.#.#####.#",
          "#o#.....#.#.....#.#.....#o#",
          "#.#.#####.#.#.#.#.#####.#.#",
          "#...#...#...#.#...#...#...#",
          "#.###.#.#####.#####.#.###.#",
          "#...#.....#.....#.....#...#",
          "#.#.###.#.#.#.#.#.#.###.#.#",
          "#W......#o.......o#......P#",
          "###########################"
        ],
        path: [
          {1, 13},
          {1, 9},
          {3, 9},
          {3, 7},
          {7, 7},
          {7, 5},
          {9, 5},
          {9, 9},
          {11, 9},
          {11, 7},
          {13, 7},
          {13, 11},
          {11, 11},
          {11, 13},
          {9, 13},
          {9, 11},
          {7, 11},
          {7, 13}
        ],
        pace: 1.08,
        berry: 6.0,
        noses: {20, 14}
      },
      %{
        name: "The old orchard",
        rows: [
          "###########################",
          "#T...........o...........A#",
          "#.#.#.#######.#######.#.#.#",
          "#.#.#.................#.#.#",
          "#.#.#########.#########.#.#",
          "#...#.......#.#.......#...#",
          "###.#.#####.#.#.#####.#.###",
          "#....o#.....#M#.....#o....#",
          "#.#####.#####.#####.#####.#",
          "#.....#.#.........#.#.....#",
          "#####.#.#.#.#.#.#.#.#.#####",
          "#.....#...#.#.#.#...#.....#",
          "#.#########.#.#.#########.#",
          "#W.......................P#",
          "###########################"
        ],
        path: [
          {1, 13},
          {1, 11},
          {5, 11},
          {5, 9},
          {1, 9},
          {1, 7},
          {5, 7},
          {5, 5},
          {11, 5},
          {11, 7},
          {7, 7},
          {7, 11},
          {9, 11},
          {9, 9},
          {11, 9},
          {11, 13}
        ],
        pace: 1.15,
        berry: 5.0,
        noses: {24, 16}
      }
    ]
  end

  # --- The maze ----------------------------------------------------------------

  @doc "The grid of the hedges of a maze. The first row of the text is the top of the world."
  def grid(rows) do
    rows
    |> Enum.reverse()
    |> Enum.map(&String.replace(&1, ~r/[^#]/, "."))
    |> :boids_grid.from_rows(%{cell_size: @cell})
  end

  @doc "The cells of a maze with one of these characters."
  def cells(rows, chars) do
    top = length(rows) - 1

    for {row, r} <- Enum.with_index(rows),
        {char, i} <- Enum.with_index(String.graphemes(row)),
        char in chars,
        do: {i, top - r}
  end

  @doc "The cell of a corner of a path: `{column, row}` with the row from the top."
  def from_top({column, row}, rows), do: {column, length(rows) - 1 - row}

  @doc "The center of a cell."
  def center({i, j}), do: {(i + 0.5) * @cell, (j + 0.5) * @cell}

  @doc "The cell of a position."
  def cell({x, y}), do: {floor(x / @cell), floor(y / @cell)}

  @doc "The next cell in a direction."
  def step({i, j}, dir) do
    {di, dj} = Map.fetch!(@dirs, dir)
    {i + di, j + dj}
  end

  @doc "The direction back."
  def back(:left), do: :right
  def back(:right), do: :left
  def back(:up), do: :down
  def back(:down), do: :up

  @doc "The directions."
  def dirs, do: Map.keys(@dirs)

  @doc "True for a cell with no hedge."
  def open?(grid, cell), do: not :boids_grid.blocked(grid, cell)

  @doc "True when no hedge is on the straight line between two positions."
  def in_sight?(grid, from, to), do: :boids_grid.hit(grid, from, to) == :none

  @doc "The cells of a path, from its corners: each cell of each straight part."
  def path_cells(corners) do
    corners
    |> Enum.zip(tl(corners) ++ [hd(corners)])
    |> Enum.flat_map(fn {{i0, j0}, {i1, j1}} ->
      for i <- i0..i1//sign(i1 - i0), j <- j0..j1//sign(j1 - j0), do: {i, j}
    end)
    |> Enum.uniq()
  end

  defp sign(n) when n < 0, do: -1
  defp sign(_n), do: 1

  @doc """
  The cell where the mouse will be: some cells along its way. In a
  corridor with one way on, the way turns with the corridor. At a
  crossing, the cell is the crossing: the mouse can go each way.
  """
  def ahead(grid, cell, dir, n)
  def ahead(_grid, cell, nil, _n), do: cell
  def ahead(_grid, cell, _dir, 0), do: cell

  def ahead(grid, cell, dir, n) do
    next = step(cell, dir)

    if open?(grid, next) do
      ahead(grid, next, dir, n - 1)
    else
      case Enum.filter(dirs() -- [dir, back(dir)], &open?(grid, step(cell, &1))) do
        [turn] -> ahead(grid, step(cell, turn), turn, n - 1)
        _ -> cell
      end
    end
  end

  # --- The movement of the mouse --------------------------------------------------

  @doc """
  The direction of the mouse after a step. A key asks for a direction
  (`want`). The mouse turns back at once. It turns to a side only when
  the next cell on that side is open, and when the mouse is near the
  center of its cell (`reach`): so it turns at the next crossing.
  """
  def turn(grid, pos, dir, want, reach) do
    cell = cell(pos)

    cond do
      want == nil or want == dir -> dir
      dir != nil and want == back(dir) -> want
      not open?(grid, step(cell, want)) -> dir
      dir == nil -> want
      off_center(pos, cell, dir) <= reach -> want
      true -> dir
    end
  end

  defp off_center({x, y}, cell, dir) do
    {cx, cy} = center(cell)
    if dir in [:left, :right], do: abs(x - cx), else: abs(y - cy)
  end

  @doc """
  The velocity that the mouse wants: its speed along its way, and back to
  the middle of the path across its way. Before a hedge, the mouse stops
  at the center of its cell.
  """
  def run(_grid, _pos, nil, _speed), do: {0.0, 0.0}

  def run(grid, {x, y} = pos, dir, speed) do
    cell = cell(pos)
    {cx, cy} = center(cell)
    {di, dj} = Map.fetch!(@dirs, dir)

    along =
      if open?(grid, step(cell, dir)),
        do: speed,
        else: clamp(((cx - x) * di + (cy - y) * dj) * 6.0, speed)

    across_x = if di == 0, do: clamp((cx - x) * 6.0, speed), else: 0.0
    across_y = if dj == 0, do: clamp((cy - y) * 6.0, speed), else: 0.0
    {di * along + across_x, dj * along + across_y}
  end

  defp clamp(value, most), do: max(-most, min(most, value))

  @doc "The angle of a direction."
  def angle(:right), do: 0.0
  def angle(:up), do: :math.pi() / 2
  def angle(:left), do: :math.pi()
  def angle(:down), do: -:math.pi() / 2

  defmodule Mouse do
    @moduledoc """
    The mouse. The person gives it a direction with the keys or a swipe.
    The force of the mouse is a rule of its own (`legs/3`): it goes along
    the path at its speed, stays in the middle of the path, and stops at
    a hedge. The option `walkable` keeps it out of the hedges. Its data
    shows its direction: the director reads it for the goal of the
    ambusher.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.HedgeRun

    @impl true
    def init(%{pos: pos, speed: speed}) do
      {:ok,
       %{
         id: :mouse,
         pos: pos,
         group: :mouse,
         perception: 1.0,
         max_speed: speed,
         max_force: 600,
         walkable: {:named, :hedges},
         rules: [{&Mouse.legs/3, 1.0}],
         data: %{dir: nil},
         state: %{want: nil, dir: nil, speed: speed}
       }}
    end

    @doc "The force of the mouse: to the velocity of its way in one step."
    def legs(%{pos: pos, vel: vel, state: %{dir: dir, speed: speed}}, _neighbors, %{grids: %{hedges: grid}, dt: dt}) do
      wanted = HedgeRun.run(grid, pos, dir, speed)
      :boids_vec.scale(:boids_vec.sub(wanted, vel), 1 / max(dt, 0.02))
    end

    def legs(%{vel: {vx, vy}}, _neighbors, _seen), do: {-vx * 10, -vy * 10}

    # Decide: the direction for this step.
    @impl true
    def handle_decide(%{grids: %{hedges: grid}, dt: dt}, %{pos: pos, state: state} = boid) do
      dir = HedgeRun.turn(grid, pos, state.dir, state.want, max(1.8, state.speed * dt))
      {:ok, %{boid | state: %{state | dir: dir}, data: %{dir: dir}}}
    end

    def handle_decide(_seen, boid), do: {:ok, boid}

    @impl true
    def handle_cast({:want, dir}, %{state: state} = boid), do: {:noreply, %{boid | state: %{state | want: dir}}}

    # Back to the nest, after a catch.
    def handle_cast({:reset, pos}, %{state: state} = boid) do
      boid = :boids_boid.update(boid, %{pos: pos, vel: {0.0, 0.0}})
      {:noreply, %{boid | state: %{state | want: nil, dir: nil}, data: %{dir: nil}}}
    end
  end

  defmodule Cat do
    @moduledoc """
    A cat. Each kind of cat hunts in its own way (its mode is in its data):

    - The tracker follows the field `scent` to the cell of the mouse
      (`scent`). Out of the limit of the field, it smells nothing and
      wanders (`roam`).
    - The ambusher follows the field `ahead` to a cell in front of the
      mouse, in the same way.
    - The prowler wanders (`wander`). When it sees the mouse near it, it
      chases the mouse with the rule `pursue` (`chase`).
    - The warden patrols its path with the rule `follow` (`patrol`). When
      it sees the mouse in front of it, it chases the mouse (`chase`).
      When it loses the mouse, it goes back to its path with a field to
      the cells of the path (`back`).

    The director tells all the cats when the mouse eats a berry (`fright`)
    and when the berry ends (`calm`). A cat that is afraid runs from the
    mouse with the rule `evade` (`flee`). A cat that the mouse catches
    goes to its den with a field to the den (`home`), and stays there for
    some seconds (`rest`). Then it hunts again.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.HedgeRun

    # The distance at which the prowler sees the mouse, and the warden.
    @near 24.0
    @far 42.0
    # The warden sees in front of it: the cosine of the half angle.
    @front 0.25
    # The seconds of a cat in its den.
    @rest 2.0
    # The speeds: of the hunt, of a chase, of a cat that is afraid, and of
    # a cat that goes to its den.
    @speeds %{tracker: 11.0, ambusher: 11.0, prowler: 9.5, warden: 9.0}
    @chase 12.0
    @flee 7.0
    @home 20.0
    # The options of wander: a point on a circle of 2 units, 4 units in
    # front of the cat.
    @wander %{distance: 4.0, radius: 2.0, jitter: 3.0}

    @doc "The kinds of cats, in the order of their dens."
    def kinds, do: [:tracker, :ambusher, :prowler, :warden]

    @doc "The distances at which the prowler and the warden see the mouse."
    def sight, do: %{prowler: @near, warden: @far}

    @doc "The seconds of a cat in its den."
    def rest, do: @rest

    @impl true
    def init(%{kind: kind, pos: pos, path: path, pace: pace} = options) do
      state = %{
        kind: kind,
        mode: nil,
        den: pos,
        path: path,
        pace: pace,
        rest: 0.0
      }

      mode = start(kind)
      {rules, speed} = rules(mode, state)

      boid = %{
        id: {:cat, kind},
        pos: pos,
        group: :cats,
        perception: if(kind == :warden, do: @far, else: @near),
        max_speed: speed,
        max_force: 80,
        walkable: {:named, :hedges},
        rules: rules,
        data: %{kind: kind, mode: mode},
        state: %{state | mode: mode}
      }

      {:ok, Map.merge(boid, Map.take(options, [:seed]))}
    end

    # The mode of a cat that starts to hunt.
    defp start(:tracker), do: :scent
    defp start(:ambusher), do: :scent
    defp start(:prowler), do: :wander
    defp start(:warden), do: :back

    @doc "The rules and the speed of a cat in a mode."
    def rules(:scent, %{kind: kind, pace: pace}),
      do: {[{:flow, 4.0, %{field: {:named, field(kind)}, predict: 0.2}}], @speeds[kind] * pace}

    def rules(:roam, %{kind: kind, pace: pace}) do
      {[
         {:flow, 4.0, %{field: {:named, field(kind)}, predict: 0.2}},
         {:wander, 2.0, @wander},
         {:walls, 1.5, %{margin: 3.0}}
       ], @speeds[kind] * pace * 0.8}
    end

    def rules(:wander, %{kind: kind, pace: pace}),
      do: {[{:wander, 2.0, @wander}, {:walls, 1.5, %{margin: 3.0}}], @speeds[kind] * pace}

    def rules(:chase, %{pace: pace}),
      do: {[{:pursue, 4.0, %{target: {:boid, :mouse}}}, {:walls, 1.0, %{margin: 3.0}}], @chase * pace}

    def rules(:patrol, %{kind: kind, pace: pace, path: path}),
      do: {[{:follow, 4.0, %{path: path, loop: true, ahead: 4.0, predict: 0.3}}], @speeds[kind] * pace}

    def rules(:back, %{kind: kind, pace: pace}), do: {[{:flow, 4.0, %{field: {:named, :beat}}}], @speeds[kind] * pace}

    def rules(:flee, _state) do
      {[{:evade, 4.0, %{target: {:boid, :mouse}}}, {:wander, 1.0, @wander}, {:walls, 1.5, %{margin: 3.0}}], @flee}
    end

    def rules(:home, %{kind: kind}), do: {[{:flow, 4.0, %{field: {:named, {:den, kind}}}}], @home}
    def rules(:rest, %{den: den}), do: {[{:arrive, 4.0, %{target: den, slow_radius: 3.0}}], @home}

    @doc "The name of the field that a cat follows to the mouse."
    def field(:tracker), do: :scent
    def field(:ambusher), do: :ahead
    def field(_kind), do: :none

    # A new mode: new rules and a new speed. The same mode keeps the rules,
    # and the memory of the rules (the point of wander).
    defp mode(%{state: %{mode: mode}} = boid, mode), do: boid

    defp mode(%{state: state, data: data} = boid, mode) do
      {rules, speed} = rules(mode, state)
      boid = :boids_boid.update(boid, %{rules: rules, max_speed: speed})
      %{boid | state: %{state | mode: mode}, data: %{data | mode: mode}}
    end

    # Decide: the mode for this step.
    @impl true
    def handle_decide(seen, %{state: state} = boid) do
      case next(state.mode, seen, boid) do
        {mode, state} -> {:ok, mode(%{boid | state: state}, mode)}
        mode -> {:ok, mode(boid, mode)}
      end
    end

    defp next(:flee, _seen, _boid), do: :flee

    defp next(:home, _seen, %{pos: pos, state: state}) do
      if :boids_vec.dist(pos, state.den) < 2.0, do: {:rest, %{state | rest: @rest}}, else: :home
    end

    defp next(:rest, %{dt: dt}, %{state: %{kind: kind} = state}) do
      left = state.rest - dt
      if left <= 0, do: {start(kind), %{state | rest: 0.0}}, else: {:rest, %{state | rest: left}}
    end

    defp next(mode, %{fields: fields}, %{pos: pos, state: %{kind: kind}}) when kind in [:tracker, :ambusher] do
      field = Map.get(fields, field(kind))

      cond do
        field != nil and :boids_field.has_way(field, pos) -> :scent
        field == nil and mode == :scent -> :scent
        true -> :roam
      end
    end

    defp next(_mode, seen, %{state: %{kind: :prowler}} = boid) do
      if sees?(seen, boid, @near, false), do: :chase, else: :wander
    end

    defp next(mode, seen, %{pos: pos, state: %{kind: :warden, path: path}} = boid) do
      cond do
        sees?(seen, boid, @far, mode != :chase) -> :chase
        mode == :chase -> :back
        mode == :back and off_path(pos, path) < 1.0 -> :patrol
        true -> mode
      end
    end

    # True when the cat sees the mouse: at the distance or less, with no
    # hedge between them. With `front`, only in front of the cat, or very
    # near.
    defp sees?(%{neighbors: neighbors, grids: %{hedges: grid}}, %{pos: pos, vel: vel}, distance, front) do
      case Enum.find(neighbors, &(&1.group == :mouse)) do
        %{pos: at, dist: dist} when dist <= distance ->
          HedgeRun.in_sight?(grid, pos, at) and (not front or dist < 9.0 or ahead?(vel, pos, at))

        _ ->
          false
      end
    end

    defp sees?(_seen, _boid, _distance, _front), do: false

    defp ahead?(vel, pos, at) do
      speed = :boids_vec.norm(vel)
      speed < 0.5 or :boids_vec.dot(vel, :boids_vec.sub(at, pos)) / (speed * :boids_vec.dist(pos, at)) >= @front
    end

    @doc "The distance from a position to a path that is a loop."
    def off_path(pos, [first | _] = path) do
      path
      |> Enum.zip(tl(path) ++ [first])
      |> Enum.map(fn {a, b} -> segment(pos, a, b) end)
      |> Enum.min()
    end

    defp segment(p, a, b) do
      ab = :boids_vec.sub(b, a)
      length2 = :boids_vec.dot(ab, ab)
      t = if length2 == 0, do: 0.0, else: max(0.0, min(1.0, :boids_vec.dot(:boids_vec.sub(p, a), ab) / length2))
      :boids_vec.dist(p, :boids_vec.add(a, :boids_vec.scale(ab, t)))
    end

    # The messages of the director.
    @impl true
    def handle_cast(:fright, %{state: %{mode: mode}} = boid) when mode not in [:home, :rest],
      do: {:noreply, mode(boid, :flee)}

    def handle_cast(:calm, %{state: %{mode: :flee, kind: kind}} = boid), do: {:noreply, mode(boid, start(kind))}
    def handle_cast(:home, boid), do: {:noreply, mode(boid, :home)}

    # Back to the den, after a catch of the mouse.
    def handle_cast(:reset, %{state: %{den: den, kind: kind} = state} = boid) do
      boid = :boids_boid.update(boid, %{pos: den, vel: {0.0, 0.0}})
      {:noreply, mode(%{boid | state: %{state | rest: 0.0}}, start(kind))}
    end

    def handle_cast(_message, boid), do: {:noreply, boid}
  end

  defmodule Director do
    @moduledoc """
    The process of a garden: the maze and its grid, the seeds and the
    berries, the lives of the mouse, the time of a berry, and the phase
    (`play`, `caught`, `cleared`, `won` or `lost`).

    At each tick, the director reads the rows of the animals. When the
    cell of the mouse changes, it makes the field `scent` again: its goal
    is that cell. When the cell in front of the mouse changes, it makes
    the field `ahead` again. A field of a goal that does not move is not
    made again. The two fields have a limit, the nose of their cat, so
    the march of a field stops at that cost, and the field has only a
    window of the grid around its goal.

    With the option `manual`, the animals move only with `advance/2`, and
    the time of the game is the sum of the steps. The tests use it.
    """
    use GenServer
    alias BoidsExamples.Games.HedgeRun
    alias BoidsExamples.Games.HedgeRun.{Cat, Mouse}

    # The seconds of the pause after a catch, and of the time after it with
    # no catch: an animal writes its new place in the world at its next
    # step.
    @pause 1.5
    @grace 0.3
    # The speed of the mouse.
    @mouse 13.0
    # The step of the manual mode.
    @dt 0.1

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})
    def gardens(director), do: GenServer.call(director, :gardens)

    @doc "Make steps of the world for `seconds` (only with the option `manual`). The result is the status."
    def advance(director, seconds), do: GenServer.call(director, {:advance, seconds}, 60_000)

    # --- GenServer -------------------------------------------------------

    @impl true
    def init({space, options}) do
      manual = Map.get(options, :manual, false)

      state = %{
        space: space,
        manual: manual,
        # A test can change a garden: its rows, its path, its pace, the
        # seconds of a berry and the noses. And the speed of the mouse, the
        # lives, and the seed of the random numbers of the cats.
        overrides: Map.take(options, [:rows, :path, :pace, :berry, :noses]),
        mouse_speed: Map.get(options, :mouse_speed, @mouse),
        lives_start: Map.get(options, :lives, HedgeRun.lives()),
        seed: Map.get(options, :seed),
        cats_on: Map.get(options, :cats, Cat.kinds()),
        number: 0,
        plan: nil,
        grid: nil,
        phase: :play,
        lives: 0,
        seeds: MapSet.new(),
        berries: MapSet.new(),
        bits: "",
        fright: 0.0,
        clock: 0.0,
        pause: 0.0,
        grace: 0.0,
        mouse_cell: nil,
        ahead_cell: nil,
        scent: "",
        made: 0,
        work: 0,
        caught: 0,
        sent: 0,
        last: now()
      }

      # The director stops with the world.
      Process.monitor(space.owner)
      if not manual, do: send(self(), :tick)
      {:ok, start_garden(%{state | lives: state.lives_start}, Map.get(options, :garden, 1))}
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, report(state), state}

    def handle_call(:gardens, _from, state) do
      {:reply, for(n <- 1..length(HedgeRun.gardens()), do: plan(state, n)), state}
    end

    def handle_call(:state, _from, state), do: {:reply, state, state}

    def handle_call({:advance, seconds}, _from, %{manual: true} = state) do
      steps = max(round(seconds / @dt), 1)

      state =
        Enum.reduce(1..steps, state, fn _step, state ->
          :ok = :boids.step(state.space, @dt)
          check(state, @dt)
        end)

      {:reply, report(state), state}
    end

    @impl true
    def handle_cast({:input, message}, state), do: {:noreply, apply_input(message, state)}

    @impl true
    def handle_info(:tick, state) do
      Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
      now = now()
      {:noreply, check(%{state | last: now}, min((now - state.last) / 1000, 0.25))}
    end

    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    # --- The input of the person --------------------------------------------

    @keys %{"left" => :left, "right" => :right, "up" => :up, "down" => :down}

    # The keys that are down: the last direction is the newest key.
    defp apply_input(%{"keys" => names}, state) when is_list(names) do
      case for(name <- names, Map.has_key?(@keys, name), do: Map.fetch!(@keys, name)) do
        [] -> state
        dirs -> want(state, List.last(dirs))
      end
    end

    # A swipe on the field.
    defp apply_input(%{"go" => name}, state) when is_map_key(@keys, name), do: want(state, Map.fetch!(@keys, name))

    # The button at the end: the next garden, the first garden after the
    # last one, or the same garden again after a loss.
    defp apply_input(%{"next" => true}, %{phase: :cleared} = state), do: start_garden(state, state.number + 1)

    defp apply_input(%{"next" => true}, %{phase: :won} = state),
      do: start_garden(%{state | lives: state.lives_start}, 1)

    defp apply_input(%{"next" => true}, %{phase: :lost} = state),
      do: start_garden(%{state | lives: state.lives_start}, state.number)

    defp apply_input(_message, state), do: state

    defp want(%{phase: phase} = state, dir) when phase in [:play, :caught] do
      with {:ok, %{pid: pid}} <- :boids.lookup(state.space, :mouse), do: :gen_boid.cast(pid, {:want, dir})
      state
    end

    defp want(state, _dir), do: state

    # --- A garden --------------------------------------------------------

    # A garden of the list, with the changes of a test.
    defp plan(state, number) do
      garden = Map.merge(HedgeRun.garden(number), state.overrides)
      rows = garden.rows
      corners = for corner <- garden.path, do: HedgeRun.from_top(corner, rows)

      Map.merge(garden, %{
        nest: hd(HedgeRun.cells(rows, ["M"])),
        dens: Map.new(Enum.zip(Cat.kinds(), for(char <- ["T", "A", "P", "W"], do: hd(HedgeRun.cells(rows, [char]))))),
        corners: corners
      })
    end

    defp start_garden(%{space: space} = state, number) do
      plan = plan(state, number)
      grid = HedgeRun.grid(plan.rows)
      for %{id: id} <- :boids.snapshot(space, :local), do: :boids.remove(space, id)
      :ok = :boids.set_time_scale(space, 1.0)
      :ok = :boids.set_grid(space, :hedges, grid)

      # The fields that do not change in a garden: to each den, and to the
      # path of the warden.
      for {kind, den} <- plan.dens, do: :ok = :boids.set_field(space, {:den, kind}, :boids_field.new(grid, [den]))
      :ok = :boids.set_field(space, :beat, :boids_field.new(grid, HedgeRun.path_cells(plan.corners)))

      seeds = MapSet.new(HedgeRun.cells(plan.rows, ["."]))

      state = %{
        state
        | number: number,
          plan: plan,
          grid: grid,
          phase: :play,
          seeds: seeds,
          berries: MapSet.new(HedgeRun.cells(plan.rows, ["o"])),
          fright: 0.0,
          clock: 0.0,
          pause: 0.0,
          mouse_cell: nil,
          ahead_cell: nil,
          made: 0,
          work: 0,
          caught: 0,
          sent: 0
      }

      {:ok, _} = :gen_boid.start(space, Mouse, %{pos: HedgeRun.center(plan.nest), speed: state.mouse_speed})
      path = for corner <- plan.corners, do: HedgeRun.center(corner)

      for {kind, n} <- Enum.with_index(Cat.kinds()), kind in state.cats_on do
        options = %{kind: kind, pos: HedgeRun.center(plan.dens[kind]), path: path, pace: plan.pace}
        options = if state.seed, do: Map.put(options, :seed, state.seed + n), else: options
        {:ok, _} = :gen_boid.start(space, Cat, options)
      end

      state |> seed_bits() |> goals(plan.nest, nil)
    end

    # --- A tick ------------------------------------------------------------

    defp check(%{phase: :play, clock: clock, grace: grace} = state, dt) when clock < grace,
      do: %{state | clock: clock + dt}

    defp check(%{phase: :play} = state, dt) do
      rows = :boids.snapshot(state.space, :local)
      state = %{state | clock: state.clock + dt}

      case Enum.find(rows, &(&1.group == :mouse)) do
        %{pos: pos, data: %{dir: dir}} ->
          cell = HedgeRun.cell(pos)

          state
          |> eat(cell)
          |> goals(cell, dir)
          |> berry(dt)
          |> catches(pos, for(%{group: :cats} = row <- rows, do: row))
          |> cleared()

        nil ->
          state
      end
    end

    # After a catch: a pause, then the mouse and the cats start again.
    defp check(%{phase: :caught} = state, dt) do
      state = %{state | clock: state.clock + dt}
      if state.clock >= state.pause, do: restart(state), else: state
    end

    defp check(state, _dt), do: state

    # The mouse eats the seed or the berry of its cell.
    defp eat(state, cell) do
      cond do
        MapSet.member?(state.seeds, cell) ->
          seed_bits(%{state | seeds: MapSet.delete(state.seeds, cell)})

        MapSet.member?(state.berries, cell) ->
          cast_cats(state, :fright)
          %{state | berries: MapSet.delete(state.berries, cell), fright: state.plan.berry}

        true ->
          state
      end
    end

    # The goals of the two fields that move: the cell of the mouse, and the
    # cell in front of it. A field is made again only when its goal changes.
    defp goals(state, cell, dir) do
      ahead = HedgeRun.ahead(state.grid, cell, dir, HedgeRun.ahead_cells())
      {nose, front} = state.plan.noses

      state
      |> field(:scent, :mouse_cell, cell, nose)
      |> field(:ahead, :ahead_cell, ahead, front)
    end

    defp field(state, name, key, goal, limit) do
      if Map.fetch!(state, key) == goal do
        state
      else
        {:reductions, before} = Process.info(self(), :reductions)
        field = :boids_field.new(state.grid, [goal], %{limit: limit})
        {:reductions, later} = Process.info(self(), :reductions)
        :ok = :boids.set_field(state.space, name, field)
        state = %{state | key => goal, made: state.made + 1, work: state.work + later - before}
        if name == :scent, do: %{state | scent: way_bits(state, field)}, else: state
      end
    end

    # The time of a berry. At its end, the cats hunt again.
    defp berry(%{fright: fright} = state, dt) when fright > 0 do
      left = fright - dt
      if left <= 0, do: cast_cats(state, :calm)
      %{state | fright: max(left, 0.0)}
    end

    defp berry(state, _dt), do: state

    # A cat at the mouse: a cat that is afraid goes to its den; another cat
    # catches the mouse.
    defp catches(state, pos, cats) do
      near = Enum.filter(cats, &(:boids_vec.dist(&1.pos, pos) <= HedgeRun.catch_at()))

      Enum.reduce(near, state, fn
        %{data: %{mode: :flee}, pid: pid}, state ->
          :gen_boid.cast(pid, :home)
          %{state | sent: state.sent + 1}

        %{data: %{mode: mode}}, %{phase: :play} = state when mode not in [:home, :rest] ->
          caught(state)

        _cat, state ->
          state
      end)
    end

    defp caught(state) do
      lives = state.lives - 1
      :ok = :boids.set_time_scale(state.space, 0.0)
      state = %{state | lives: lives, caught: state.caught + 1}
      if lives <= 0, do: %{state | phase: :lost}, else: %{state | phase: :caught, pause: state.clock + @pause}
    end

    defp restart(%{plan: plan} = state) do
      with {:ok, %{pid: pid}} <- :boids.lookup(state.space, :mouse),
           do: :gen_boid.cast(pid, {:reset, HedgeRun.center(plan.nest)})

      cast_cats(state, :reset)
      :ok = :boids.set_time_scale(state.space, 1.0)
      goals(%{state | phase: :play, fright: 0.0, grace: state.clock + @grace}, plan.nest, nil)
    end

    # All the seeds: the next garden, or the end of the game.
    defp cleared(%{phase: :play, seeds: seeds} = state) do
      if MapSet.size(seeds) == 0 do
        :ok = :boids.set_time_scale(state.space, 0.0)
        %{state | phase: if(state.number >= length(HedgeRun.gardens()), do: :won, else: :cleared)}
      else
        state
      end
    end

    defp cleared(state), do: state

    defp cast_cats(state, message) do
      for %{group: :cats, pid: pid} <- :boids.snapshot(state.space, :local), do: :gen_boid.cast(pid, message)
      :ok
    end

    # --- The page ------------------------------------------------------------

    # A map of the cells, row after row from the row 0, as hexadecimal
    # digits: each digit has 4 cells, the first cell in its high bit.
    defp bits(test) do
      {cols, rows} = HedgeRun.size()
      bits = for j <- 0..(rows - 1), i <- 0..(cols - 1), into: <<>>, do: <<if(test.({i, j}), do: 1, else: 0)::1>>
      pad = rem(4 - rem(bit_size(bits), 4), 4)
      Base.encode16(<<bits::bitstring, 0::size(pad)>>, case: :lower)
    end

    defp seed_bits(%{seeds: seeds} = state), do: %{state | bits: bits(&MapSet.member?(seeds, &1))}

    # The cells where the tracker smells the mouse: the cells of the field
    # with a way, in its limit.
    defp way_bits(%{grid: grid}, field) do
      bits(&(HedgeRun.open?(grid, &1) and :boids_field.has_way(field, HedgeRun.center(&1))))
    end

    defp report(state) do
      {ai, aj} = state.ahead_cell || {0, 0}

      %{
        r: [
          ["Garden", "#{state.number} of #{length(HedgeRun.gardens())}"],
          ["Seeds", MapSet.size(state.seeds)],
          ["Lives", state.lives],
          ["Berry", if(state.fright > 0, do: "#{ceil(state.fright)} s", else: "-")],
          ["Fields", state.made]
        ],
        x: %{
          phase: state.phase,
          garden: state.number,
          gardens: length(HedgeRun.gardens()),
          name: state.plan.name,
          seeds: state.bits,
          left: MapSet.size(state.seeds),
          berries: for({i, j} <- state.berries, do: [i, j]),
          scent: state.scent,
          ahead: [ai, aj],
          lives: state.lives,
          fright: Float.round(state.fright * 1.0, 1),
          sent: state.sent,
          made: state.made
        }
      }
    end

    defp now, do: System.monotonic_time(:millisecond)
  end

  @doc "The number of the columns and of the rows of a maze."
  def size, do: {@cols, @rows}

  @doc "A garden, from its number (1 is the first)."
  def garden(number), do: Enum.at(gardens(), number - 1)

  # --- The scene -------------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: the garden, `manual`, and the changes of a garden.
  @impl true
  def start(options) do
    options = options || %{}
    tick = if Map.get(options, :manual, false), do: :manual, else: BoidsExamples.Scene.tick()
    {width, height} = box()

    {:ok, world} =
      :boids.start_world(bounds: {{0, 0}, {width, height}}, wrap: false, cell_size: 12, defaults: %{tick: tick})

    space = :boids.space(world)
    {:ok, director} = Director.start_link(space, options)
    {:ok, %{space: space, director: director}}
  end

  @impl true
  def kinds(_scene) do
    [
      %{name: "mouse", shape: "mouse", color: "fur", size: 2.8},
      %{name: "tracker", shape: "cat", color: "warm", size: 3.8},
      %{name: "ambusher", shape: "cat", color: "plum", size: 3.8},
      %{name: "prowler", shape: "cat", color: "gold", size: 3.8},
      %{name: "warden", shape: "cat", color: "cool", size: 3.8},
      %{name: "a cat that runs from the mouse", shape: "cat", color: "rock", size: 3.6},
      %{name: "a cat that goes to its den", shape: "cat", color: "rock", size: 3.2}
    ]
  end

  # The mazes of all the gardens: the page draws the maze of the garden of
  # each moment.
  @impl true
  def header(%{director: director}) do
    gardens =
      for plan <- Director.gardens(director) do
        %{
          name: plan.name,
          rows: plan.rows,
          path: for({i, j} <- plan.corners, do: [i, j]),
          nest: Tuple.to_list(plan.nest),
          dens: for(kind <- Cat.kinds(), do: Tuple.to_list(plan.dens[kind]))
        }
      end

    %{ground: "grass", cell: @cell, gardens: gardens}
  end

  @impl true
  def look(_scene, %{group: :mouse, data: %{dir: nil}}), do: {0, angle(:right), 0}
  def look(_scene, %{group: :mouse, data: %{dir: dir}}), do: {0, angle(dir), 0}

  def look(_scene, %{group: :cats, vel: vel, data: %{kind: kind, mode: mode}}) do
    number = Enum.find_index(Cat.kinds(), &(&1 == kind)) + 1

    case mode do
      :flee -> {5, BoidsExamples.Scene.angle(vel), number}
      home when home in [:home, :rest] -> {6, BoidsExamples.Scene.angle(vel), number}
      :chase -> {number, BoidsExamples.Scene.angle(vel), 1}
      _ -> {number, BoidsExamples.Scene.angle(vel), 0}
    end
  end

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
