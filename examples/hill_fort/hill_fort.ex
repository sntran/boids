defmodule BoidsExamples.Games.HillFort do
  @moduledoc """
  Hill Fort: a tank battle in a maze of hexagons, for one or two players
  on one device. The players defend their fort on a hill. Waves of enemy
  squads come through the maze to the fort, and the shots of all the
  tanks break the walls of timber and of stone. No shot breaks the rock.

  The example shows these parts of the library:

  - A grid of hexagons (`boids_grid` with `shape => {hex, pointy, odd}`):
    the walls, the rock and the water are blocked hexagons, and each tank
    has the option `walkable`. A shot has the option `walkable` with
    another grid (the walls and the rock, not the water): it flies over
    the water.
  - A door is a new grid for the same name: a shot that breaks a wall
    makes the grids again (`boids:set_grid/3`) while the world runs, and
    new ways open for the players and for the enemy.
  - Fields of directions on the hexagons (`boids_field`) with costs, and
    the rule `flow`. In the fields of the enemy, a wall is not a block but
    a cost (the time to break it), so a squad goes around a wall or
    through it, as its field tells. A tank whose way goes into a wall
    stops and shoots the wall in front of it. The director makes a field
    again after a wall breaks only when the new open cell changes it.
  - A field with costs of its own: the squads that go around follow a
    field whose middle has a higher cost.
  - The rule `leader` with a relation (`boids:relate/4`) and `separation`
    in each squad. When a leader is lost, the director gives the squad a
    new leader, and makes the relations again.
  - The rule `pursue`: a squad that hunts chases a player that it sees.
  - Two boids that two persons control on one device (couch co-op): the
    force of a tank is a rule of its own, a function.

  The `Director` is the process of a battle: the map, the fort, the
  waves and their squads, the players and their tanks, and the fields.
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "hill-fort",
      title: "Hill Fort",
      tag: "Two players",
      pitch:
        "Defend a fort on a hill in a maze of hexagons, with one or two tanks on one device. Waves of enemy squads come through the maze: around a wall, or through it. Shoot through timber and stone to open your own ways.",
      shows:
        "fields of directions where a wall is a cost and not a block, so a squad goes around a wall or breaks through it; a grid of hexagons that changes while the world runs, fields made again only where a broken wall changes them, squads with the rules leader and separation and a relation to the leader, pursue, and two tanks that two persons control.",
      icon:
        ~S(<path class="fill-cool" d="M15 17 L24.5 22.5 L24.5 33.5 L15 39 L5.5 33.5 L5.5 22.5 Z" opacity="0.45"/><path class="fill-rock" d="M28 6 L34 9.5 L34 16.5 L28 20 L22 16.5 L22 9.5 Z" opacity="0.6"/><path class="fill-rock" d="M28 36 L34 39.5 L34 46.5 L28 50 L22 46.5 L22 39.5 Z" opacity="0.6"/><circle class="fill-boid" cx="15" cy="28" r="4.5"/><rect class="fill-warm" x="39" y="9" width="14" height="11" rx="2"/><rect class="fill-warm" x="39" y="36" width="14" height="11" rx="2"/><path class="stroke-boid" d="M45 14.5 L35 19.5 M45 41.5 L35 36.5" stroke-width="3" stroke-linecap="round"/><circle class="fill-gold" cx="31" cy="28" r="2.5"/>),
      order: 180
    }
  end

  # The map: 26 by 17 pointy hexagons of the width 6, the odd rows half a
  # hexagon farther.
  @cell 6.0
  @cols 26
  @rows 17
  @shape {:hex, :pointy, :odd}

  @doc """
  The battlefield: a maze of hexagons. The rows of the text are the rows
  of hexagons, the top first, and the odd rows (from the bottom) are half
  a hexagon farther. `.` is the ground, `#` rock (no shot breaks it), `t`
  a wall of timber (one hit), `s` a wall of stone (two hits), `~` water,
  `K` the keep of the fort, `1` and `2` the places of the tanks of the
  players, and `E` the places where the squads come in.

  The maze is a lattice of rooms of 2 by 2 hexagons with walls of one
  hexagon between them, so each way is 2 hexagons wide or more. The
  lower half and the upper half are mirrors. The keep is at the edge,
  with rock behind it and a palisade of timber in front of it, in a
  bailey with a gate of timber and two gates of stone. A river with three
  fords is in the middle, and the camp of the enemy is at the far side.
  """
  def map do
    [
      "........t........s..#.....",
      "........t........s..#.....",
      ".....####..#~~#..####...E.",
      ".....#.....#~~#...........",
      "###ss#.....#~~#...........",
      ".....#..#ss#~~####..#.....",
      "...1.t..t...~~...s..t..t..",
      "#t...t..t........s..t.....",
      "#Kt..t###......tt###t...E.",
      "#t...t..t........s..t.....",
      "...2.t..t...~~...s..t..t..",
      ".....#..#ss#~~####..#.....",
      "###ss#.....#~~#...........",
      ".....#.....#~~#...........",
      ".....####..#~~#..####...E.",
      "........t........s..#.....",
      "........t........s..#....."
    ]
  end

  @doc """
  The waves: each one is a list of squads, in the order in which they
  come. `ram` goes straight to the fort, `flank` goes around the middle
  of the battlefield, and `hunt` hunts the nearest player.
  """
  def waves do
    [
      [:ram, :ram],
      [:ram, :flank, :flank],
      [:hunt, :ram, :flank],
      [:flank, :hunt, :ram, :flank],
      [:ram, :hunt, :flank, :hunt]
    ]
  end

  # The hits that the fort takes, and the tanks of each player.
  @fort 12
  @tanks 3

  # The cost of a wall in the fields of the enemy: about the hexagons
  # that a tank crosses in the time to break the wall (a shot each 2.4
  # seconds, at 7 units in a second: 2.8 hexagons), and the wall itself.
  # Timber: one shot, 1 + 2.8; stone: two shots, 1 + 5.6.
  @costs %{timber: 4, stone: 7}

  # The cost of rock, water and the keep in the fields of the enemy. It is
  # not a block: on hexagons, a way of a field can go along the edge
  # between a blocked hexagon and a hexagon with a cost, and pay only the
  # cost of the ground. With no blocked hexagon in the grid of a field,
  # each way pays the cost of the walls that it crosses. No way crosses a
  # hexagon of the cost 100: the longest way around costs less.
  @hard 100

  # The cost that the cells in the middle of the battlefield add for the
  # field of the squads that go around. The middle: the rows and the
  # columns of the band.
  @detour 5
  @band_rows 5..11
  @band_cols 5..21

  # A squad that hunts smells a player at this cost or less (about this
  # number of hexagons). The field to a player has no limit: with the
  # cost 100 of the rock, the window of a field with a limit is all the
  # grid, and the march goes farther (see "The limit" in docs/fields.md).
  @nose 10

  @doc "The box of the world: the rectangle around all the hexagons."
  def box do
    {_min, max} = :boids_grid.bounds(grid(map()))
    max
  end

  @doc "The width of a hexagon."
  def cell_size, do: @cell

  @doc "The number of the columns and of the rows."
  def size, do: {@cols, @rows}

  @doc "The hits that the fort takes."
  def fort_hits, do: @fort

  @doc "The tanks of each player."
  def tanks, do: @tanks

  @doc "The cost of the way to a player at which a squad that hunts smells it."
  def nose, do: @nose

  @doc "The cost that a cell of the middle adds in the field of the squads that go around."
  def detour, do: @detour

  @doc "The costs of a wall of timber and of stone in the fields of the enemy."
  def costs, do: @costs

  # --- The map ---------------------------------------------------------------

  @doc "The cells of a map with one of these characters: `{column, row}`, the row 0 at the bottom."
  def cells(rows, chars) do
    top = length(rows) - 1

    for {row, r} <- Enum.with_index(rows),
        {char, i} <- Enum.with_index(String.graphemes(row)),
        char in chars,
        do: {i, top - r}
  end

  @doc "The grid of the tanks: the walls, the rock, the keep and the water are blocked."
  def grid(rows), do: from_rows(rows, ~r/[ts#~K]/)

  @doc "The grid of the shots: the walls, the rock and the keep are blocked. A shot flies over the water."
  def shot_grid(rows), do: from_rows(rows, ~r/[ts#K]/)

  @doc """
  The grid of the fields of the enemy: no cell is blocked. A wall of
  timber or of stone has its cost (`costs/0`), so a way can go through
  it. Rock, water and the keep cost 100, more than the longest way
  around, so no way goes through them.
  """
  def cost_grid(rows) do
    grid = :boids_grid.new(%{size: {@cols, @rows}, cell_size: @cell, shape: @shape})

    [{"t", @costs.timber}, {"s", @costs.stone}, {"#", @hard}, {"~", @hard}, {"K", @hard}]
    |> Enum.reduce(grid, fn {char, cost}, grid -> :boids_grid.set_cost(grid, cells(rows, [char]), cost) end)
  end

  defp from_rows(rows, blocked) do
    rows
    |> Enum.reverse()
    |> Enum.map(&(&1 |> String.replace(blocked, "#") |> String.replace(~r/[^#]/, ".")))
    |> :boids_grid.from_rows(%{cell_size: @cell, shape: @shape})
  end

  @doc "The center of a cell: the same point as `boids_grid:center/2` for this shape."
  def center({i, j}), do: {@cell * (i + 0.5 + 0.5 * Bitwise.band(j, 1)), @cell / :math.sqrt(3) * (1 + 1.5 * j)}

  @doc "The number of hexagons between two cells."
  def hex_distance(a, b) do
    {q0, r0} = axial(a)
    {q1, r1} = axial(b)
    div(abs(q0 - q1) + abs(r0 - r1) + abs(q0 + r0 - q1 - r1), 2)
  end

  # The axial coordinates of a cell of the odd rows in offset.
  defp axial({i, j}), do: {i - div(j - Bitwise.band(j, 1), 2), j}

  @doc "The 6 cells next to a cell (some can be out of the grid)."
  def neighbors(cell) do
    {q, r} = axial(cell)

    for {dq, dr} <- [{1, 0}, {0, 1}, {-1, 1}, {-1, 0}, {0, -1}, {1, -1}] do
      {q2, r2} = {q + dq, r + dr}
      {q2 + div(r2 - Bitwise.band(r2, 1), 2), r2}
    end
  end

  @doc "The cells of the grid at `n` hexagons or less from a cell."
  def around(cell, n) do
    for i <- 0..(@cols - 1), j <- 0..(@rows - 1), hex_distance(cell, {i, j}) <= n, do: {i, j}
  end

  @doc "True for a cell in the middle of the battlefield (the band of the field `flank`)."
  def band?({i, j}), do: i in @band_cols and j in @band_rows

  @doc """
  The grid of the squads that go around: the grid of the fields, where
  each cell of the middle costs `detour/0` more.
  """
  def flank_grid(costs) do
    for i <- @band_cols, j <- @band_rows, not :boids_grid.blocked(costs, {i, j}), reduce: costs do
      grid -> :boids_grid.set_cost(grid, [{i, j}], :boids_grid.cost(costs, {i, j}) + @detour)
    end
  end

  @doc """
  The goals of the squads: the cells next to the keep that are not rock
  or water, the palisade. A squad breaks the palisade, then it shoots the
  keep.
  """
  def goals(rows, keep), do: (around(keep, 1) -- [keep]) -- cells(rows, ["#", "~"])

  @doc "The direction of an angle."
  def direction(angle), do: {:math.cos(angle), :math.sin(angle)}

  @doc "An angle from -pi to pi."
  def wrap_angle(angle), do: :math.atan2(:math.sin(angle), :math.cos(angle))

  @doc """
  The first wall that a line meets on a grid: `{cell, point}` or nil. The
  cell is the blocked hexagon behind the point of the contact.
  """
  def wall_on(grid, from, to) do
    case :boids_grid.hit(grid, from, to) do
      {at, normal} ->
        inside = :boids_vec.add(at, :boids_vec.scale(normal, 0.5))
        {behind(grid, :boids_grid.cell(grid, inside), at, normal), at}

      :inside ->
        {:boids_grid.cell(grid, from), from}

      :none ->
        nil
    end
  end

  # The blocked cell of a contact. At a corner of two blocked hexagons,
  # the point can be in an open cell: then the blocked cell nearest to it.
  defp behind(grid, cell, at, normal) do
    if :boids_grid.blocked(grid, cell) do
      cell
    else
      ahead = :boids_vec.add(at, :boids_vec.scale(normal, @cell / 2))

      around(:boids_grid.cell(grid, at), 1)
      |> Enum.filter(&:boids_grid.blocked(grid, &1))
      |> Enum.min_by(&:boids_vec.dist(center(&1), ahead), fn -> cell end)
    end
  end

  # --- The boids ---------------------------------------------------------------

  defmodule Tank do
    @moduledoc """
    The tank of a player. The keys of the player turn it (`left`,
    `right`), move it forward and back (`forward`, `back`), and shoot
    (`fire`). Its force is a rule of its own (`tracks/3`), and the option
    `walkable` keeps it out of the walls and of the water.

    A hit takes one part of its armor (3 parts). After a hit, the tank is
    safe for some time. The last hit makes it a wreck (the group `wreck`):
    the director then gives the player a new tank at its place near the
    fort, while the player has tanks.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.HillFort

    @speed 11.0
    @back 6.0
    @turn 2.8
    # The seconds between two shots, the speed of a shell and its life.
    @reload 0.45
    @shell 40.0
    @life 1.4
    @armor 3
    @safe 2.0

    @doc "The speed of a tank forward."
    def speed, do: @speed

    @doc "The seconds between two shots."
    def reload, do: @reload

    @impl true
    def init(%{player: n, pos: pos, heading: heading, director: director, space: space}) do
      state = %{
        player: n,
        keys: %{},
        heading: heading,
        armor: @armor,
        safe: @safe,
        reload: 0.0,
        director: director,
        space: space,
        shots: 0
      }

      {:ok,
       %{
         id: {:player, n},
         pos: pos,
         group: :players,
         perception: 1.0,
         max_speed: @speed,
         max_force: 400,
         walkable: {:named, :land},
         rules: [{&Tank.tracks/3, 1.0}],
         state: state,
         data: show(state)
       }}
    end

    @doc "The force of the tank: to the velocity of its keys in one step."
    def tracks(%{vel: vel, state: %{keys: keys, heading: heading}}, _neighbors, %{dt: dt}) do
      throttle =
        cond do
          keys[:forward] -> @speed
          keys[:back] -> -@back
          true -> 0.0
        end

      wanted = :boids_vec.scale(HillFort.direction(heading), throttle)
      :boids_vec.scale(:boids_vec.sub(wanted, vel), 1 / max(dt, 0.02))
    end

    # Decide: turn with the keys, and count down the safe time and the reload.
    @impl true
    def handle_decide(%{dt: dt}, %{group: :players, state: state} = boid) do
      turn = if(state.keys[:left], do: @turn, else: 0.0) - if(state.keys[:right], do: @turn, else: 0.0)

      state = %{
        state
        | heading: HillFort.wrap_angle(state.heading + turn * dt),
          safe: max(state.safe - dt, 0.0),
          reload: max(state.reload - dt, 0.0)
      }

      {:ok, %{boid | state: state, data: show(state)}}
    end

    def handle_decide(_seen, boid), do: {:ok, boid}

    # Act: shoot.
    @impl true
    def handle_act(%{group: :players, pos: pos, state: %{keys: %{fire: true}, reload: reload} = state} = boid)
        when reload <= 0 do
      forward = HillFort.direction(state.heading)
      HillFort.Shell.fire(state.space, state.director, pos, forward, @shell, @life, {:player, state.player})
      state = %{state | reload: @reload, shots: state.shots + 1}
      {:ok, %{boid | state: state, data: show(state)}}
    end

    def handle_act(boid), do: {:ok, boid}

    @impl true
    def handle_cast({:keys, keys}, %{group: :players, state: state} = boid),
      do: {:noreply, %{boid | state: %{state | keys: keys}}}

    # A shell of the enemy hit the tank.
    def handle_cast({:hit, _from}, %{group: :players, state: %{safe: safe}} = boid) when safe > 0,
      do: {:noreply, boid}

    def handle_cast({:hit, _from}, %{group: :players, state: %{armor: 1} = state} = boid) do
      GenServer.cast(state.director, {:lost, state.player, boid.pos})
      state = %{state | armor: 0, keys: %{}}
      boid = :boids_boid.update(boid, %{group: :wreck, rules: [], vel: {0.0, 0.0}})
      {:noreply, %{boid | state: state, data: show(state)}}
    end

    def handle_cast({:hit, _from}, %{group: :players, state: state} = boid) do
      state = %{state | armor: state.armor - 1, safe: @safe}
      {:noreply, %{boid | state: state, data: show(state)}}
    end

    # A new tank, at its place near the fort.
    def handle_cast({:respawn, pos, heading}, %{state: state} = boid) do
      state = %{state | armor: @armor, safe: @safe, keys: %{}, heading: heading, reload: 0.0}
      boid = :boids_boid.update(boid, %{group: :players, pos: pos, vel: {0.0, 0.0}, rules: [{&Tank.tracks/3, 1.0}]})
      {:noreply, %{boid | state: state, data: show(state)}}
    end

    def handle_cast(_message, boid), do: {:noreply, boid}

    defp show(state),
      do: %{player: state.player, heading: state.heading, armor: state.armor, safe: state.safe > 0, shots: state.shots}
  end

  defmodule Enemy do
    @moduledoc """
    A tank of a squad of the enemy. A squad has a leader and 2 tanks that
    follow it, by a relation (`follows`) to the leader. Its mode is in its
    data:

    - `lead`: the leader follows the field of its squad (`flow`), and keeps
      away from the other tanks (`separation`).
    - `follow`: the other tanks stay behind the leader (`leader` with the
      target `{related, follows}`), keep away from each other
      (`separation` in the squad), and follow the same field a little.
    - `rejoin`: a tank that follows, with a wall between it and its
      leader, or too far to see it: it follows the field of its squad, as
      its leader, until it sees its leader again.
    - `chase`: a tank of a squad that hunts sees a player: it chases it
      (`pursue`).
    - `breach`: the way of the field of its squad goes into a wall of
      timber or of stone just in front of the tank. The tank stays at the
      wall and shoots it, and goes on when the wall breaks.

    The turret of a tank aims at a player that it sees, at the wall in
    front of it, or at the keep of the fort when no wall is between them,
    and the tank shoots when the turret is on the target. The leader
    takes 2 hits, and the other tanks one.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.HillFort

    @speed 7.0
    @perception 24.0
    # A tank shoots at a player at this distance or less, and at the keep.
    @range 24.0
    @siege 28.0
    @aim 3.0
    @reload 2.4
    @shell 26.0
    @life 1.6
    # Each tank keeps away from the walls before it touches them.
    @walls {:walls, 1.0, %{margin: 2.5}}
    # A wall on the way of a tank, with its center at this distance or
    # less, is the wall in front of it (a tank at the edge of the wall is
    # half a hexagon from its center).
    @front 4.5

    @doc "The speed of a leader. The other tanks of a squad are faster, so that they keep up with it."
    def speed(:lead), do: @speed
    def speed(:follow), do: @speed * 1.3

    @impl true
    def init(%{id: id, pos: pos, squad: squad, kind: kind, role: role, field: field} = options) do
      state = %{
        squad: squad,
        kind: kind,
        field: field,
        mode: role,
        role: role,
        hp: if(role == :lead, do: 2, else: 1),
        hit: false,
        aim: :math.pi(),
        reload: 1.0 + 0.4 * elem(id, 2),
        fire: false,
        prey: nil,
        wall: nil,
        steps: 0,
        keep: options.keep,
        keep_cell: options.keep_cell,
        space: options.space,
        director: options.director
      }

      {:ok,
       %{
         id: id,
         pos: pos,
         vel: {-1.0, 0.0},
         group: :enemies,
         perception: @perception,
         # A tank searches the world for its neighbors at one step of 3: the
         # search is the largest part of a step.
         search: 3,
         max_speed: speed(role),
         max_force: 30,
         walkable: {:named, :land},
         rules: rules(role, state),
         state: state,
         data: show(state)
       }}
    end

    @doc "The rules of a tank in a mode."
    def rules(:lead, %{field: field}),
      do: [{:flow, 3.0, %{field: {:named, field}}}, {:separation, 1.5, %{radius: 5.0}}, @walls]

    def rules(:follow, %{field: field}) do
      [
        {:leader, 3.0, %{target: {:related, :follows}, distance: 4.0, slow_radius: 2.0}},
        {:separation, 2.0, %{radius: 4.5, groups: [:enemies]}},
        {:flow, 0.5, %{field: {:named, field}}},
        @walls
      ]
    end

    def rules(:rejoin, %{field: field}),
      do: [{:flow, 3.0, %{field: {:named, field}}}, {:separation, 2.0, %{radius: 4.5, groups: [:enemies]}}, @walls]

    def rules(:chase, %{prey: prey}),
      do: [{:pursue, 3.0, %{target: {:boid, prey}}}, {:separation, 1.5, %{radius: 5.0, groups: [:enemies]}}, @walls]

    # At a wall: the field pushes the tank to the wall, which stops it.
    def rules(:breach, %{field: field}),
      do: [{:flow, 1.0, %{field: {:named, field}}}, {:separation, 1.5, %{radius: 4.5, groups: [:enemies]}}]

    # A new mode, or a new field: new rules.
    defp mode(%{state: state} = boid, mode, changes) do
      new = Map.merge(%{state | mode: mode}, changes)

      if new == state,
        do: boid,
        else: %{:boids_boid.update(boid, %{rules: rules(mode, new)}) | state: new, data: show(new)}
    end

    # Decide: the mode (a squad that hunts chases a player that it sees;
    # a tank stops at a wall on its way), the target of the turret, and the
    # turn of the turret.
    @impl true
    def handle_decide(%{neighbors: neighbors, dt: dt} = seen, %{pos: pos, vel: vel, state: state} = boid) do
      player = seen_player(neighbors, state.space, pos)

      boid =
        case {state.kind, player} do
          {:hunt, %{id: id}} -> mode(boid, :chase, %{prey: id, wall: nil})
          {:hunt, nil} when state.mode == :chase -> mode(boid, state.role, %{prey: nil})
          _ -> boid
        end

      # The way, at one step of 2 (the checks read the grid and the field):
      # a tank that follows sees its leader, or follows the field of its
      # squad; a tank stops at a wall on its way.
      boid = if rem(boid.state.steps, 2) == 0, do: way(seen, boid), else: boid
      wall = boid.state.wall

      state = boid.state

      target =
        cond do
          player != nil and player.dist <= @range -> player.offset
          wall != nil -> :boids_vec.sub(HillFort.center(wall), pos)
          siege?(state, pos) -> :boids_vec.sub(state.keep, pos)
          true -> nil
        end

      want =
        cond do
          target != nil -> :math.atan2(elem(target, 1), elem(target, 0))
          :boids_vec.norm(vel) > 0.5 -> :math.atan2(elem(vel, 1), elem(vel, 0))
          true -> state.aim
        end

      error = HillFort.wrap_angle(want - state.aim)
      aim = HillFort.wrap_angle(state.aim + max(min(error, @aim * dt), -@aim * dt))
      fire = target != nil and abs(HillFort.wrap_angle(want - aim)) < 0.12
      state = %{state | aim: aim, fire: fire, reload: max(state.reload - dt, 0.0), steps: state.steps + 1}
      {:ok, %{boid | state: state, data: show(state)}}
    end

    @doc """
    The wall in front of a tank: a cell next to the cell of the tank that
    is blocked for the tank, in the direction of the field of its squad
    (60 degrees or less from it), with its center at `@front` or less from
    the tank, and with a cost to the goal of not more than the cost of the
    cell of the tank and 12; or nil. The field pushes the tank into that
    wall. Rock and water cost 100 in the field, so they are never the
    wall in front: it is timber or stone.
    """
    def wall_ahead(%{fields: fields, grids: %{land: land}}, %{pos: pos, state: %{field: name}}) do
      with field when field != nil <- Map.get(fields, name),
           {dx, dy} when dx != 0 or dy != 0 <- :boids_field.direction(field, pos),
           own = :boids_grid.cell(land, pos),
           here when is_number(here) <- :boids_field.distance(field, HillFort.center(own)) do
        own
        |> HillFort.neighbors()
        |> Enum.filter(&(:boids_grid.blocked(land, &1) and breakable?(field, &1, here)))
        |> Enum.map(fn cell ->
          to = :boids_vec.sub(HillFort.center(cell), pos)
          {cell, :boids_vec.dot(to, {dx, dy}) / max(:boids_vec.norm(to), 1.0e-9), :boids_vec.norm(to)}
        end)
        |> Enum.filter(fn {_cell, cos, dist} -> cos >= 0.5 and dist <= @front end)
        |> Enum.max_by(fn {_cell, cos, _dist} -> cos end, fn -> {nil, 0, 0} end)
        |> elem(0)
      else
        _ -> nil
      end
    end

    def wall_ahead(_seen, _boid), do: nil

    defp breakable?(field, cell, here) do
      case :boids_field.distance(field, HillFort.center(cell)) do
        :infinity -> false
        cost -> cost < here + 12
      end
    end

    # The keep is near, and the first wall on the line to it is the keep.
    defp siege?(state, pos) do
      :boids_vec.dist(pos, state.keep) <= @siege and
        case :boids.grid(state.space, :shots) do
          {:ok, grid} -> match?({cell, _at} when cell == state.keep_cell, HillFort.wall_on(grid, pos, state.keep))
          :error -> false
        end
    end

    defp way(seen, boid) do
      boid =
        case boid.state.mode do
          mode when mode in [:follow, :rejoin] ->
            mode(boid, if(leader_seen?(seen, boid), do: :follow, else: :rejoin), %{})

          _mode ->
            boid
        end

      wall = if boid.state.mode == :chase, do: nil, else: wall_ahead(seen, boid)

      case {boid.state.mode, wall} do
        {:breach, nil} -> mode(boid, back(boid), %{wall: nil})
        {:chase, _} -> boid
        {_mode, nil} -> boid
        {_mode, cell} -> mode(boid, :breach, %{wall: cell})
      end
    end

    # The mode after a wall breaks: a leader leads, and a tank that follows
    # follows its leader again when it sees it.
    defp back(%{state: %{role: :lead}}), do: :lead
    defp back(_boid), do: :rejoin

    # True when a tank sees the leader of its squad: near, with no wall
    # between them.
    defp leader_seen?(%{neighbors: neighbors, grids: %{land: land}}, %{id: id, pos: pos, state: state}) do
      case :boids.related(state.space, id, :follows) do
        [leader] ->
          case Enum.find(neighbors, &(&1.id == leader)) do
            %{pos: at} -> :boids_grid.hit(land, pos, at) == :none
            nil -> false
          end

        _none ->
          false
      end
    end

    defp leader_seen?(_seen, _boid), do: false

    # The nearest player that the tank sees: no wall between them. A shot
    # flies over the water, so the grid of the shots tells it.
    defp seen_player(neighbors, space, pos) do
      case Enum.find(neighbors, &(&1.group == :players)) do
        %{pos: at} = player ->
          case :boids.grid(space, :shots) do
            {:ok, grid} -> if :boids_grid.hit(grid, pos, at) == :none, do: player
            _ -> player
          end

        nil ->
          nil
      end
    end

    # Act: shoot when the turret is on the target.
    @impl true
    def handle_act(%{pos: pos, state: %{fire: true, reload: reload} = state} = boid) when reload <= 0 do
      forward = HillFort.direction(state.aim)
      HillFort.Shell.fire(state.space, state.director, pos, forward, @shell, @life, :enemy)
      state = %{state | reload: @reload, fire: false}
      {:ok, %{boid | state: state}}
    end

    def handle_act(boid), do: {:ok, boid}

    # A shell of a player hit the tank.
    @impl true
    def handle_cast({:hit, from}, %{state: %{hp: 1} = state} = boid) do
      GenServer.cast(state.director, {:down, boid.id, from, boid.pos})
      {:stop, :normal, boid}
    end

    def handle_cast({:hit, _from}, %{state: state} = boid) do
      state = %{state | hp: state.hp - 1, hit: true}
      {:noreply, %{boid | state: state, data: show(state)}}
    end

    # The director makes this tank the new leader of its squad. A tank
    # that chases a player chases on.
    def handle_cast(:lead, %{state: state} = boid) do
      mode = if state.mode == :chase, do: :chase, else: :lead
      state = %{state | role: :lead, mode: mode}
      boid = :boids_boid.update(boid, %{rules: rules(mode, state), max_speed: speed(:lead)})
      {:noreply, %{boid | state: state, data: show(state)}}
    end

    # The director gives the squad another field.
    def handle_cast({:field, field}, %{state: state} = boid), do: {:noreply, mode(boid, state.mode, %{field: field})}

    def handle_cast(_message, boid), do: {:noreply, boid}

    defp show(state),
      do: %{
        squad: state.squad,
        kind: state.kind,
        role: state.role,
        mode: state.mode,
        aim: state.aim,
        hit: state.hit,
        wall: state.wall
      }
  end

  defmodule Shell do
    @moduledoc """
    A shell: it flies in a line for a short time. Its option `walkable`
    is the grid of the shots, so it gets that grid in each step. When its
    line in a step meets a wall, it tells the director which wall it hit,
    and stops. When it passes near a tank of the other side, it tells
    that tank, and stops. It flies over the water.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.HillFort

    # The distance from a tank at which a shell hits it.
    @radius 2.4

    @doc "The distance from a tank at which a shell hits it."
    def radius, do: @radius

    @doc """
    Shoot a shell from a tank at `pos` in the direction `forward`. A wall
    just in front of the tank takes the shell at once.
    """
    def fire(space, director, pos, forward, speed, life, from) do
      muzzle = :boids_vec.add(pos, :boids_vec.scale(forward, 2.6))

      with {:ok, grid} <- :boids.grid(space, :shots),
           {cell, _at} <- HillFort.wall_on(grid, pos, muzzle) do
        GenServer.cast(director, {:shell, cell, from})
      else
        _ ->
          options = %{pos: muzzle, vel: :boids_vec.scale(forward, speed), from: from, life: life, director: director}
          {:ok, _} = :gen_boid.start(space, Shell, options)
      end

      :ok
    end

    @impl true
    def init(%{pos: pos, vel: vel, from: from, life: life, director: director}) do
      speed = :boids_vec.norm(vel)

      {:ok,
       %{
         pos: pos,
         vel: vel,
         group: :shells,
         perception: 8.0,
         min_speed: speed,
         max_speed: speed,
         rules: [],
         walkable: {:named, :shots},
         data: from,
         state: %{from: from, life: life, director: director}
       }}
    end

    # Decide: a tank of the other side near the line of this step, or a
    # wall on it.
    @impl true
    def handle_decide(
          %{neighbors: neighbors, dt: dt, grids: %{shots: grid}} = seen,
          %{pos: pos, vel: vel, state: state} = boid
        ) do
      to = :boids_vec.add(pos, :boids_vec.scale(vel, dt))
      targets = if state.from == :enemy, do: [:players], else: [:enemies]

      tank =
        neighbors
        |> Enum.filter(&(&1.group in targets and near_line?(&1.pos, pos, to)))
        |> Enum.min_by(& &1.dist, fn -> nil end)

      wall = HillFort.wall_on(grid, pos, to)

      cond do
        tank != nil and (wall == nil or :boids_vec.dist(pos, tank.pos) <= :boids_vec.dist(pos, elem(wall, 1))) ->
          with {:ok, %{pid: pid}} <- seen.lookup.(tank.id), do: :gen_boid.cast(pid, {:hit, state.from})
          {:stop, :normal, boid}

        wall != nil ->
          GenServer.cast(state.director, {:shell, elem(wall, 0), state.from})
          {:stop, :normal, boid}

        state.life <= 0 ->
          {:stop, :normal, boid}

        true ->
          {:ok, %{boid | state: %{state | life: state.life - dt}}}
      end
    end

    # No grid of the shots: the battle ends.
    def handle_decide(_seen, boid), do: {:stop, :normal, boid}

    # True when a point is at the radius or less from the segment from A to B.
    defp near_line?(p, a, b) do
      ab = :boids_vec.sub(b, a)
      length2 = :boids_vec.dot(ab, ab)
      t = if length2 == 0, do: 0.0, else: max(0.0, min(1.0, :boids_vec.dot(:boids_vec.sub(p, a), ab) / length2))
      :boids_vec.dist(p, :boids_vec.add(a, :boids_vec.scale(ab, t))) <= @radius
    end
  end

  defmodule Director do
    @moduledoc """
    The process of a battle: the map and its grids, the walls and their
    hits, the fort, the waves and their squads, the players, the fields,
    and the phase (`play`, `between`, `won` or `lost`).

    At each tick, the director reads the rows of the tanks:

    - A squad whose leader is gone gets a new leader: the tank of the
      squad nearest to its goal. The director tells it (`lead`), and
      relates the other tanks of the squad to it.
    - A squad that hunts follows the field of the player nearest to its
      leader when the way to it costs the nose or less, and else the
      field of the fort. When that player is 2 hexagons or more from the
      goal of its field, the director makes the field again.

    A shell that hits a wall tells the director. A wall of timber breaks
    at the first hit, and a wall of stone at the second; rock does not
    break. Then the director makes the grids again (`boids:set_grid/3`
    with the same names), gives the cell the cost of the ground in the
    grids of the fields, and makes again only the fields that the new
    open cell changes: at once, then at most once in 2 seconds.

    With the option `manual`, the boids move only with `advance/2`, and
    the time of the battle is the sum of the steps. The tests use it.
    """
    use GenServer
    alias BoidsExamples.Games.HillFort
    alias BoidsExamples.Games.HillFort.{Enemy, Tank}

    # The seconds between two squads of a wave, before the first squad,
    # and between two waves. The seconds before a new tank of a player.
    @gap 5.0
    @first 1.0
    @rest 4.0
    @respawn 2.5
    # The seconds between two times that the director makes the fields
    # that broken walls changed.
    @again 2.0
    # The seconds between two fields to the same player, at least.
    @regoal 1.5
    # The step of the manual mode.
    @dt 0.1

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})
    def plan(director), do: GenServer.call(director, :plan)

    @doc "Make steps of the world for `seconds` (only with the option `manual`). The result is the status."
    def advance(director, seconds), do: GenServer.call(director, {:advance, seconds}, 60_000)

    # --- GenServer -------------------------------------------------------

    @impl true
    def init({space, options}) do
      manual = Map.get(options, :manual, false)
      rows = Map.get(options, :map, HillFort.map())
      grid = HillFort.grid(rows)
      [keep] = HillFort.cells(rows, ["K"])

      walls =
        Map.new(HillFort.cells(rows, ["t"]), &{&1, :timber})
        |> Map.merge(Map.new(HillFort.cells(rows, ["s"]), &{&1, :stone}))

      state = %{
        space: space,
        manual: manual,
        rows: rows,
        # The walls in a fixed order: the page gets their state in this order.
        order: Enum.sort_by(Map.keys(walls), fn {i, j} -> {-j, i} end),
        walls0: walls,
        keep: keep,
        spawns: HillFort.cells(rows, ["E"]) |> Enum.sort_by(fn {_i, j} -> -j end),
        places: %{1 => hd(HillFort.cells(rows, ["1"])), 2 => hd(HillFort.cells(rows, ["2"]))},
        # A test can change the waves, the hits of the fort, the tanks of
        # a player, the wave of the start, the players of the start, and
        # the seconds before a squad.
        waves: Map.get(options, :waves, HillFort.waves()),
        fort_start: Map.get(options, :fort, HillFort.fort_hits()),
        tanks_start: Map.get(options, :tanks, HillFort.tanks()),
        wave_start: Map.get(options, :wave, 1),
        players_start: Map.get(options, :players, 1),
        gap: Map.get(options, :gap, @gap),
        first: Map.get(options, :first, @first),
        grid: grid,
        shots: HillFort.shot_grid(rows),
        costs: HillFort.cost_grid(rows),
        flank: HillFort.flank_grid(HillFort.cost_grid(rows)),
        walls: walls,
        fields: %{},
        cells: %{},
        phase: :play,
        reason: nil,
        wave: 0,
        queue: [],
        next: 0.0,
        squads: %{},
        number: 0,
        players: %{},
        fort: 0,
        clock: 0.0,
        until: 0.0,
        made: 0,
        work: 0,
        broken: 0,
        breached: 0,
        remade: 0,
        changes: 0,
        skipped: 0,
        dirty: MapSet.new(),
        again_at: 0.0,
        hunted: %{},
        formed: 0,
        last: now()
      }

      # The director stops with the world.
      Process.monitor(space.owner)
      if not manual, do: send(self(), :tick)
      {:ok, new_battle(state)}
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, report(state), state}
    def handle_call(:state, _from, state), do: {:reply, state, state}

    def handle_call(:plan, _from, state) do
      plan = %{rows: state.rows, keep: state.keep, order: state.order, spawns: state.spawns, places: state.places}
      {:reply, plan, state}
    end

    def handle_call({:advance, seconds}, _from, %{manual: true} = state) do
      steps = max(round(seconds / @dt), 1)

      state =
        Enum.reduce(1..steps, state, fn _step, state ->
          :ok = :boids.step(state.space, @dt)
          # The messages of the boids in this step: the shells and the hits.
          state = drain(state)
          check(state, @dt)
        end)

      {:reply, report(state), state}
    end

    @impl true
    def handle_cast({:input, message}, state), do: {:noreply, apply_input(message, state)}
    def handle_cast(message, state), do: {:noreply, event(message, state)}

    @impl true
    def handle_info(:tick, state) do
      Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
      now = now()
      {:noreply, check(%{state | last: now}, min((now - state.last) / 1000, 0.25))}
    end

    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    # In the manual mode, the casts of the boids of a step come before the
    # next step: a test sees each shell and each hit at once.
    defp drain(state) do
      receive do
        {:"$gen_cast", {:input, message}} -> drain(apply_input(message, state))
        {:"$gen_cast", message} -> drain(event(message, state))
      after
        0 -> state
      end
    end

    # --- The input of the players --------------------------------------------

    @keys %{"left" => :left, "right" => :right, "forward" => :forward, "back" => :back, "fire" => :fire}

    # The keys that are down, for the two players: the keys of player 2 end
    # with 2. A key of player 2 brings player 2 into the battle.
    defp apply_input(%{"keys" => names}, state) when is_list(names) do
      names = Enum.filter(names, &is_binary/1)
      one = for name <- names, Map.has_key?(@keys, name), into: %{}, do: {@keys[name], true}

      two =
        for name <- names,
            String.ends_with?(name, "2"),
            Map.has_key?(@keys, String.trim_trailing(name, "2")),
            into: %{},
            do: {@keys[String.trim_trailing(name, "2")], true}

      state = if two != %{} and not Map.has_key?(state.players, 2), do: join(state, 2), else: state
      keys(state, 1, one)
      keys(state, 2, two)
      state
    end

    # The button at the end: a new battle.
    defp apply_input(%{"again" => true}, %{phase: phase} = state) when phase in [:won, :lost],
      do: new_battle(%{state | players_start: map_size(state.players)})

    defp apply_input(_message, state), do: state

    defp keys(%{phase: phase} = state, n, keys) when phase in [:play, :between] do
      if Map.has_key?(state.players, n) do
        with {:ok, %{pid: pid}} <- :boids.lookup(state.space, {:player, n}), do: :gen_boid.cast(pid, {:keys, keys})
      end
    end

    defp keys(_state, _n, _keys), do: :ok

    # --- The messages of the boids ------------------------------------------

    # A shell hit a wall, or the keep.
    defp event({:shell, cell, from}, %{phase: phase} = state) when phase in [:play, :between] do
      cond do
        cell == state.keep and from == :enemy -> hit_fort(state)
        Map.has_key?(state.walls, cell) -> hit_wall(state, cell, from)
        true -> state
      end
    end

    # A tank of the enemy is down: the shell of a player hit it.
    defp event({:down, _id, from, _pos}, state) do
      case from do
        {:player, n} when is_map_key(state.players, n) ->
          update_in(state, [:players, n, :downs], &(&1 + 1))

        _ ->
          state
      end
    end

    # A tank of a player is a wreck.
    defp event({:lost, n, _pos}, %{phase: phase} = state) when phase in [:play, :between] do
      update_in(state, [:players, n], fn player ->
        tanks = player.tanks - 1
        %{player | tanks: tanks, back: if(tanks > 0, do: state.clock + @respawn)}
      end)
      |> lost()
    end

    defp event(_message, state), do: state

    defp hit_fort(state) do
      fort = state.fort - 1
      state = %{state | fort: max(fort, 0)}
      if fort <= 0, do: finish(state, :lost, :fort), else: state
    end

    # A wall of timber breaks; a wall of stone cracks, and breaks at the
    # second hit.
    defp hit_wall(state, cell, from) do
      case Map.fetch!(state.walls, cell) do
        :stone -> %{state | walls: Map.put(state.walls, cell, :cracked)}
        _timber_or_cracked when from == :enemy -> break(%{state | breached: state.breached + 1}, cell)
        _timber_or_cracked -> break(state, cell)
      end
    end

    # The wall breaks: a new grid for the same names (the grids of the
    # tanks and of the shots), new costs in the grids of the fields, and
    # the fields that the new open cell changes (see `again/1`).
    defp break(state, cell) do
      grid = :boids_grid.set_cost(state.grid, [cell], 1)
      shots = :boids_grid.set_cost(state.shots, [cell], 1)
      costs = :boids_grid.set_cost(state.costs, [cell], 1)
      flank = :boids_grid.set_cost(state.flank, [cell], if(HillFort.band?(cell), do: 1 + HillFort.detour(), else: 1))
      :ok = :boids.set_grid(state.space, :land, grid)
      :ok = :boids.set_grid(state.space, :shots, shots)
      walls = Map.delete(state.walls, cell)
      state = %{state | grid: grid, shots: shots, costs: costs, flank: flank, walls: walls, broken: state.broken + 1}

      Enum.reduce(Map.keys(state.fields), state, fn name, state ->
        grid = if name == :flank, do: flank, else: costs

        if shorter?(state.fields[name], grid, :infinity, cell) do
          %{state | dirty: MapSet.put(state.dirty, name), changes: state.changes + 1}
        else
          %{state | skipped: state.skipped + 1}
        end
      end)
    end

    # The fields that a broken wall changed: made again at once, and then
    # at most once in 2 seconds. The walls that break in that time share
    # one field again. Until then, the old field leads through the broken
    # wall with its old cost.
    defp again(%{dirty: dirty, clock: clock} = state) do
      if MapSet.size(dirty) > 0 and clock >= state.again_at do
        dirty
        |> Enum.filter(&Map.has_key?(state.fields, &1))
        |> Enum.reduce(
          %{state | dirty: MapSet.new(), again_at: clock + @again},
          &make(%{&2 | remade: &2.remade + 1}, &1)
        )
      else
        state
      end
    end

    @doc """
    True when a new open cell changes a field: through the new cell, the
    way from one of the open cells next to it to another one costs less
    than the way of the field, by more than a quarter of a hexagon, in the
    limit of the field. Or a cell next to it with no way gets a way in the
    limit. `costs` is the grid of the field, with the new open cell. The
    costs of a field are 0 to 8 % more than the costs of the shortest ways
    (see `docs/fields.md`), so a smaller change is not a change of the
    field.
    """
    def shorter?(field, costs, limit, cell) do
      own = :boids_grid.cost(costs, cell)

      next =
        for {near, _step} <- :boids_grid.steps(costs, cell),
            do: {near, :boids_grid.cost(costs, near), :boids_field.distance(field, HillFort.center(near))}

      Enum.any?(next, fn
        {_n, _cn, :infinity} ->
          false

        {n, cn, cost} ->
          Enum.any?(next, fn {m, cm, other} ->
            # From the center of n to the center of m through the new cell.
            via = cost + 0.5 * cn + own + 0.5 * cm
            m != n and via <= limit and (other == :infinity or other > via + 0.25)
          end)
      end)
    end

    # --- A field ---------------------------------------------------------------

    # Make a field, give it to the world, and count its work.
    defp make(state, name) do
      {:reductions, before} = Process.info(self(), :reductions)

      field =
        case name do
          :fort -> :boids_field.new(state.costs, HillFort.goals(state.rows, state.keep))
          :flank -> :boids_field.new(state.flank, HillFort.goals(state.rows, state.keep))
          {:hunt, n} -> :boids_field.new(state.costs, [state.cells[n]])
        end

      {:reductions, later} = Process.info(self(), :reductions)
      :ok = :boids.set_field(state.space, name, field)
      %{state | fields: Map.put(state.fields, name, field), made: state.made + 1, work: state.work + later - before}
    end

    # --- A battle --------------------------------------------------------------

    defp new_battle(%{space: space} = state) do
      for %{id: id} <- :boids.snapshot(space, :local), do: :boids.remove(space, id)
      :ok = :boids.set_time_scale(space, 1.0)
      grid = HillFort.grid(state.rows)
      shots = HillFort.shot_grid(state.rows)
      :ok = :boids.set_grid(space, :land, grid)
      :ok = :boids.set_grid(space, :shots, shots)
      for name <- Map.keys(state.fields), do: :boids.remove_field(space, name)

      state = %{
        state
        | grid: grid,
          shots: shots,
          costs: HillFort.cost_grid(state.rows),
          flank: HillFort.flank_grid(HillFort.cost_grid(state.rows)),
          walls: state.walls0,
          fields: %{},
          cells: %{},
          phase: :play,
          reason: nil,
          squads: %{},
          players: %{},
          fort: state.fort_start,
          clock: 0.0,
          made: 0,
          work: 0,
          broken: 0,
          breached: 0,
          remade: 0,
          changes: 0,
          skipped: 0,
          dirty: MapSet.new(),
          again_at: 0.0,
          hunted: %{},
          formed: 0
      }

      state = state |> make(:fort) |> make(:flank)
      state = Enum.reduce(1..state.players_start, state, &join(&2, &1))
      start_wave(state, state.wave_start)
    end

    # A player comes into the battle: a tank at its place near the fort.
    defp join(state, n) do
      pos = HillFort.center(state.places[n])
      options = %{player: n, pos: pos, heading: 0.0, director: self(), space: state.space}
      {:ok, _} = :gen_boid.start(state.space, Tank, options)
      player = %{tanks: state.tanks_start, back: nil, downs: 0}
      %{state | players: Map.put(state.players, n, player)}
    end

    defp start_wave(state, wave) do
      %{state | wave: wave, queue: Enum.at(state.waves, wave - 1), next: state.clock + state.first, phase: :play}
    end

    # --- A tick ------------------------------------------------------------

    defp check(%{phase: :play} = state, dt) do
      rows = :boids.snapshot(state.space, :local)
      state = %{state | clock: state.clock + dt}

      # A squad that comes in now is in the rows of the next tick.
      state
      |> again()
      |> respawn()
      |> squads(Enum.filter(rows, &(&1.group == :enemies)))
      |> hunts(rows)
      |> cleared(rows)
      |> enter()
    end

    defp check(%{phase: :between} = state, dt) do
      state = %{state | clock: state.clock + dt} |> again() |> respawn()
      if state.clock >= state.until, do: start_wave(state, state.wave + 1), else: state
    end

    defp check(state, _dt), do: state

    # A new tank for a player whose tank is a wreck, at its place.
    defp respawn(state) do
      Enum.reduce(state.players, state, fn
        {n, %{back: back} = player}, state when is_number(back) and back <= state.clock ->
          with {:ok, %{pid: pid}} <- :boids.lookup(state.space, {:player, n}),
               do: :gen_boid.cast(pid, {:respawn, HillFort.center(state.places[n]), 0.0})

          put_in(state, [:players, n], %{player | back: nil})

        _player, state ->
          state
      end)
    end

    # The next squad of the wave comes in.
    defp enter(%{queue: [kind | rest], next: next, clock: clock} = state) when clock >= next do
      state = spawn_squad(state, kind)
      %{state | queue: rest, next: clock + state.gap}
    end

    defp enter(state), do: state

    @doc false
    # A squad of 3 tanks at a place of the enemy: a leader, and 2 tanks
    # behind it that follow it.
    def spawn_squad(state, kind, at \\ nil) do
      squad = state.number + 1
      place = at || place(state, kind, squad)
      behind = for {cell, _cost} <- :boids_grid.steps(state.grid, place), do: cell
      [one, two | _] = Enum.sort_by(behind, fn cell -> -elem(HillFort.center(cell), 0) end)
      field = field_of(kind)
      leader = {:enemy, squad, 0}

      for {cell, k} <- Enum.with_index([place, one, two]) do
        options = %{
          id: {:enemy, squad, k},
          pos: HillFort.center(cell),
          squad: squad,
          kind: kind,
          role: if(k == 0, do: :lead, else: :follow),
          field: field,
          keep: HillFort.center(state.keep),
          keep_cell: state.keep,
          space: state.space,
          director: self()
        }

        {:ok, _} = :gen_boid.start(state.space, Enemy, options)
        if k > 0, do: :ok = :boids.relate(state.space, {:enemy, squad, k}, :follows, leader)
      end

      squads = Map.put(state.squads, squad, %{kind: kind, leader: leader, field: field})
      %{state | number: squad, squads: squads}
    end

    # The place of a squad: the middle for a squad that goes to the fort,
    # the two sides in turn for a squad that goes around, and each place
    # in turn for a squad that hunts.
    defp place(%{spawns: [top, middle, bottom]}, kind, squad) do
      case kind do
        :ram -> middle
        :flank -> if rem(squad, 2) == 0, do: top, else: bottom
        :hunt -> Enum.at([top, middle, bottom], rem(squad, 3))
      end
    end

    defp field_of(:flank), do: :flank
    defp field_of(_ram_or_hunt), do: :fort

    # The squads: a squad whose leader is gone forms again under a new
    # leader; a squad with no tank is gone.
    defp squads(state, enemies) do
      by_squad = Enum.group_by(enemies, & &1.data.squad)

      Enum.reduce(state.squads, state, fn {squad, info}, state ->
        case Map.get(by_squad, squad, []) do
          [] ->
            %{state | squads: Map.delete(state.squads, squad)}

          tanks ->
            if Enum.any?(tanks, &(&1.id == info.leader)), do: state, else: reform(state, squad, info, tanks)
        end
      end)
    end

    defp reform(state, squad, info, tanks) do
      field = Map.get(state.fields, info.field)
      cost = fn %{pos: pos} -> if field, do: :boids_field.distance(field, pos), else: 0 end
      %{id: leader, pid: pid} = Enum.min_by(tanks, cost)
      :gen_boid.cast(pid, :lead)
      for %{id: id} <- tanks, id != leader, do: :boids.relate(state.space, id, :follows, leader)
      squads = Map.put(state.squads, squad, %{info | leader: leader})
      %{state | squads: squads, formed: state.formed + 1}
    end

    # The squads that hunt: each one hunts the player nearest to its
    # leader. The field to a player that a squad hunts is made again when
    # the player is 2 hexagons or more from the goal of the field, and 1.5
    # seconds or more after the last field to that player: a squad that
    # sees the player chases it with pursue, and needs no field. When the
    # way to the player costs more than the nose, a squad follows the
    # field of the fort.
    defp hunts(state, rows) do
      players = for %{group: :players, id: {:player, n}, pos: pos} <- rows, into: %{}, do: {n, pos}

      hunters =
        for {squad, %{kind: :hunt, leader: leader} = info} <- state.squads,
            %{pos: pos} <- [Enum.find(rows, &(&1.id == leader))],
            do: {squad, info, pos, nearest(players, pos)}

      state =
        hunters
        |> Enum.map(fn {_squad, _info, _pos, prey} -> prey end)
        |> Enum.uniq()
        |> Enum.reject(&is_nil/1)
        |> Enum.reduce(state, &follow_player(&2, &1, :boids_grid.cell(&2.grid, players[&1])))

      Enum.reduce(hunters, state, fn {squad, info, pos, prey}, state ->
        field = if prey && smells?(state.fields[{:hunt, prey}], pos), do: {:hunt, prey}, else: :fort

        if field == info.field do
          state
        else
          for %{pid: pid, data: %{squad: ^squad}} <- rows, do: :gen_boid.cast(pid, {:field, field})
          put_in(state, [:squads, squad, :field], field)
        end
      end)
    end

    # A squad smells a player when the cost of the way to it is the nose
    # or less. The field has no limit (see `HillFort.nose/0`).
    defp smells?(field, pos) do
      case :boids_field.distance(field, pos) do
        :infinity -> false
        cost -> cost <= HillFort.nose()
      end
    end

    # The number of the player nearest to a position, or nil.
    defp nearest(players, pos) do
      case Enum.min_by(players, fn {_n, at} -> :boids_vec.dist(pos, at) end, fn -> nil end) do
        {n, _at} -> n
        nil -> nil
      end
    end

    defp follow_player(state, n, cell) do
      goal = state.cells[n]

      cond do
        goal == nil -> regoal(state, n, cell)
        HillFort.hex_distance(goal, cell) < 2 -> state
        state.clock < Map.get(state.hunted, n, 0.0) + @regoal -> state
        true -> regoal(state, n, cell)
      end
    end

    defp regoal(state, n, cell) do
      state = %{
        state
        | cells: Map.put(state.cells, n, cell),
          hunted: Map.put(state.hunted, n, state.clock),
          dirty: MapSet.delete(state.dirty, {:hunt, n})
      }

      make(state, {:hunt, n})
    end

    # All the squads of the wave came, and no tank of the enemy is left:
    # the next wave, or the end of the battle.
    defp cleared(%{phase: :play, queue: []} = state, rows) do
      cond do
        Enum.any?(rows, &(&1.group == :enemies)) -> state
        state.wave >= length(state.waves) -> finish(state, :won, nil)
        true -> %{state | phase: :between, until: state.clock + @rest}
      end
    end

    defp cleared(state, _rows), do: state

    # All the players have no tank: the battle is lost.
    defp lost(state) do
      if Enum.all?(state.players, fn {_n, player} -> player.tanks <= 0 end),
        do: finish(state, :lost, :tanks),
        else: state
    end

    defp finish(state, phase, reason) do
      :ok = :boids.set_time_scale(state.space, 0.0)
      %{state | phase: phase, reason: reason}
    end

    # --- The page ------------------------------------------------------------

    defp report(state) do
      rows = :boids.snapshot(state.space, :local)
      enemies = Enum.count(rows, &(&1.group == :enemies))

      safe =
        for n <- [1, 2], do: Enum.any?(rows, &match?(%{group: :players, id: {:player, ^n}, data: %{safe: true}}, &1))

      waves = length(state.waves)
      tanks = for n <- [1, 2], do: if(p = state.players[n], do: p.tanks, else: -1)

      %{
        r: [
          ["Wave", "#{state.wave} of #{waves}"],
          ["Fort", state.fort],
          ["Tanks", tanks |> Enum.reject(&(&1 < 0)) |> Enum.join(" + ")],
          ["Enemy", enemies],
          ["Fields", state.made]
        ],
        x: %{
          phase: state.phase,
          reason: state.reason || false,
          wave: state.wave,
          waves: waves,
          fort: state.fort,
          most: state.fort_start,
          walls: walls(state),
          tanks: tanks,
          safe: safe,
          downs: for(n <- [1, 2], do: if(p = state.players[n], do: p.downs, else: 0)),
          enemies: enemies,
          coming: length(state.queue),
          formed: state.formed,
          broken: state.broken,
          made: state.made
        }
      }
    end

    # The state of each wall, in the order of the header: 0 broken, 1
    # cracked, 2 whole.
    defp walls(state) do
      for cell <- state.order, into: "" do
        case Map.get(state.walls, cell) do
          nil -> "0"
          :cracked -> "1"
          _whole -> "2"
        end
      end
    end

    defp now, do: System.monotonic_time(:millisecond)
  end

  # --- The scene ---------------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: `manual`, the waves, the wave of the start, the players.
  @impl true
  def start(options) do
    options = options || %{}
    tick = if Map.get(options, :manual, false), do: :manual, else: BoidsExamples.Scene.tick()
    {width, height} = box()

    {:ok, world} =
      :boids.start_world(bounds: {{0, 0}, {width, height}}, wrap: false, cell_size: 24, defaults: %{tick: tick})

    space = :boids.space(world)
    {:ok, director} = Director.start_link(space, options)
    {:ok, %{space: space, director: director}}
  end

  @impl true
  def kinds(_scene) do
    [
      %{name: "player 1", shape: "tank", color: "cool", size: 2.6},
      %{name: "player 2", shape: "tank", color: "leaf", size: 2.6},
      %{name: "a tank that goes to the fort", shape: "tank", color: "warm", size: 2.4},
      %{name: "a tank that goes around", shape: "tank", color: "plum", size: 2.4},
      %{name: "a tank that hunts", shape: "tank", color: "gold", size: 2.4},
      %{name: "a wreck", shape: "tank", color: "rock", size: 2.6},
      %{name: "a shell of player 1", shape: "shell", color: "cool", size: 0.7},
      %{name: "a shell of player 2", shape: "shell", color: "leaf", size: 0.7},
      %{name: "a shell of the enemy", shape: "shell", color: "warm", size: 0.7}
    ]
  end

  # The map, the order of the walls in the moments, and the places.
  @impl true
  def header(%{director: director}) do
    plan = Director.plan(director)
    {i, j} = plan.keep

    %{
      ground: "grass",
      cell: @cell,
      size: [@cols, @rows],
      rows: plan.rows,
      walls: for({{wi, wj}, kind} <- Enum.map(plan.order, &{&1, wall_kind(plan.rows, &1)}), do: [wi, wj, kind]),
      keep: [i, j],
      spawns: for({si, sj} <- plan.spawns, do: [si, sj]),
      places: for(n <- [1, 2], {pi, pj} = plan.places[n], do: [pi, pj])
    }
  end

  defp wall_kind(rows, {i, j}) do
    rows |> Enum.at(length(rows) - 1 - j) |> String.at(i)
  end

  # The size of a tank of a player is its armor; of a tank of the enemy,
  # 1 for a leader (2 for a leader that took a hit) and 0 for another
  # tank. The direction of a tank of the enemy is its turret.
  @impl true
  def look(_scene, %{group: :players, data: %{player: n, heading: heading, armor: armor}}), do: {n - 1, heading, armor}
  def look(_scene, %{group: :wreck, data: %{heading: heading}}), do: {5, heading, 0}

  def look(_scene, %{group: :enemies, data: %{kind: kind, role: role, aim: aim, hit: hit}}) do
    number = %{ram: 2, flank: 3, hunt: 4}[kind]

    size =
      cond do
        role != :lead -> 0
        hit -> 2
        true -> 1
      end

    {number, aim, size}
  end

  def look(_scene, %{group: :shells, vel: vel, data: from}) do
    number = %{{:player, 1} => 6, {:player, 2} => 7}[from] || 8
    {number, BoidsExamples.Scene.angle(vel), 0}
  end

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
