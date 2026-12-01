defmodule BoidsExamples.Games.SpinWell do
  @moduledoc """
  Spin Well: a tube shooter with a spinner. A well, seen from above, has
  a ring of 16 lanes from the deep water in the middle to the rim. The
  lantern of the person rides the rim, a lane at a time, and shoots
  sparks down its lane. Creatures of the dark climb the lanes to the rim.

  Each thing in the game is a boid: one process with the behavior
  `gen_boid`.

  - `Creature`: a beetle or a bat. Its mode gives its rules:
    - `climb`: the leader of a flock of beetles climbs its lane (the rule
      `follow`, with the lane as the path). When the lantern stands over
      its lane, the leader jumps to the next lane;
    - `trail`: each other beetle of the flock has the relation `follows`
      to the leader, and follows it with the rule `leader`. So the flock
      goes to the next lane behind its leader;
    - `swarm`: a bat flies up with the rule `flow`, in a field that is a
      function: the field turns the bats away from the lane of the
      lantern, to the dark lanes. When the lantern changes its lane,
      each bat makes its field again;
    - `rim`: a beetle or a bat at the rim walks along the rim to the
      lantern (the rule `follow`, with the rim as the path).
  - `Lantern`: the boid of the person. It rides the rim at the lane that
    the person turns it to, and shoots sparks while the person holds the
    fire. A creature that touches it puts out one of its 3 flames.
  - `Spark`: a spark of the lantern. It flies down its lane, and sends
    `hit` to the first creature that it meets in the lane.

  The `Director` is the process of the game: the wells and their flocks
  and swarms, the spinner of the person, the score and the flames. When
  a leader falls, the director gives its flock a new leader: it changes
  the relations while the game runs. When the creatures of a well are
  gone, the lantern dives to the next well, of another shape. The page
  draws the well, the light of the lantern and the creatures
  (`spin_well.html`).
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "spin-well",
      title: "Spin Well",
      tag: "Spinner",
      pitch:
        "Ride the rim of a deep well with your lantern, and shoot sparks down the lanes. Flocks of beetles climb behind their leaders, and bats fly up the dark lanes. Turn the lantern with a finger that circles the well, or with the phone flat on a table as a dial.",
      shows:
        "the rule follow along a lane and along the rim, the rule leader with a relation to the leader of a flock (a leader that jumps to the next lane takes its flock with it), relations that change while the game runs (a new leader), the rule flow with a field that is a function (the dark lanes, made again when the lantern changes its lane), and separation.",
      icon:
        ~S'<circle class="fill-rock" cx="28" cy="28" r="25" opacity="0.45"/><circle class="fill-boid" cx="28" cy="28" r="17" opacity="0.25"/><circle class="fill-boid" cx="28" cy="28" r="5"/><path d="M28 3V23M28 33V53M3 28H23M33 28H53M10 10L24.5 24.5M31.5 31.5L46 46M46 10L31.5 24.5M24.5 31.5L10 46" stroke="currentColor" stroke-width="1" opacity="0.35"/><path class="fill-gold" d="M28 13 L33 3 L23 3 Z" opacity="0.45"/><rect class="fill-gold" x="24" y="0.5" width="8" height="6" rx="1.5"/><circle class="fill-warm" cx="28" cy="16" r="1.8"/><ellipse class="fill-cool" cx="40.5" cy="37" rx="3" ry="2" transform="rotate(45 40.5 37)"/><ellipse class="fill-cool" cx="37" cy="33.5" rx="2.4" ry="1.6" transform="rotate(45 37 33.5)"/><path class="fill-warm" d="M12 33 Q15 30 17 33 Q19 30 22 33 L17 35 Z"/>',
      order: 200
    }
  end

  @width 160
  @height 90
  @lanes 16
  # The deep water: the inner end of each lane is at this part of the
  # distance from the middle to the rim.
  @deep 0.15

  @doc "The number of the lanes of a well."
  def lanes, do: @lanes

  @doc "The middle of the well, and of the world."
  def center, do: {@width / 2, @height / 2}

  @doc "The angle of one lane, in radians."
  def step, do: 2 * :math.pi() / @lanes

  @doc "The time now, in milliseconds."
  def now, do: System.monotonic_time(:millisecond)

  @doc "The shapes of the wells."
  def shapes, do: [:ring, :star, :square]

  @doc """
  The distance from the middle to the corner `k` of the rim of a shape.
  The corners are at equal angles: the corner `k` is at the angle
  `k * step()`, counter-clockwise from +x.
  """
  def radius(:ring, _k), do: 40.0
  def radius(:star, k), do: if(rem(k, 2) == 0, do: 42.0, else: 27.0)
  def radius(:square, k), do: 34.0 / max(abs(:math.cos(k * step())), abs(:math.sin(k * step())))

  @doc """
  A well of a shape: the corners of its rim (`rim`) and of its deep water
  (`deep`), and for each lane the middle of its edge at the rim (`top`)
  and in the deep (`bottom`). The lane `k` is between the corners `k` and
  `k + 1`.
  """
  def well(shape) do
    {cx, cy} = center()

    rim =
      for k <- 0..(@lanes - 1) do
        {cx + radius(shape, k) * :math.cos(k * step()), cy + radius(shape, k) * :math.sin(k * step())}
      end

    deep = for {x, y} <- rim, do: {cx + (x - cx) * @deep, cy + (y - cy) * @deep}
    %{shape: shape, rim: List.to_tuple(rim), deep: List.to_tuple(deep), top: middles(rim), bottom: middles(deep)}
  end

  defp middles(corners) do
    corners
    |> Enum.zip(tl(corners) ++ [hd(corners)])
    |> Enum.map(fn {a, b} -> :boids_vec.lerp(a, b, 0.5) end)
    |> List.to_tuple()
  end

  @doc "The lane of a point: the part of the circle around the middle where the point is."
  def lane_of({x, y}) do
    {cx, cy} = center()
    Integer.mod(floor(:math.atan2(y - cy, x - cx) / step()), @lanes)
  end

  @doc "The middle of a lane at the rim."
  def top(well, k), do: elem(well.top, Integer.mod(k, @lanes))

  @doc "The middle of a lane in the deep water."
  def bottom(well, k), do: elem(well.bottom, Integer.mod(k, @lanes))

  @doc "The path of a lane: from the deep water to the rim."
  def lane_path(well, k), do: [bottom(well, k), top(well, k)]

  @doc "The length of a lane, from the deep water to the rim."
  def lane_length(well, k), do: :boids_vec.dist(bottom(well, k), top(well, k))

  @doc "How far up a lane a point is: 0 in the deep water, 1 at the rim."
  def depth(well, k, pos) do
    a = bottom(well, k)
    ab = :boids_vec.sub(top(well, k), a)
    :boids_vec.dot(:boids_vec.sub(pos, a), ab) / :boids_vec.dot(ab, ab)
  end

  @doc """
  The way around the rim from the lane `from` to the lane `to`: 1
  (counter-clockwise, to the lanes with larger numbers), -1 (clockwise)
  or 0 (the same lane). For half a turn, the way is `prefer`.
  """
  def turn(from, to, prefer \\ 1) do
    d = Integer.mod(to - from, @lanes)

    cond do
      d == 0 -> 0
      d < div(@lanes, 2) -> 1
      d > div(@lanes, 2) -> -1
      true -> prefer
    end
  end

  @doc "The number of lanes between two lanes, the short way around: 0 to 8."
  def apart(a, b) do
    d = Integer.mod(a - b, @lanes)
    min(d, @lanes - d)
  end

  @doc """
  The path along the rim from the lane `from` to the lane `to`, the way
  `turn` (1 or -1): the middle of the first lane at the rim, the corners
  between the lanes, and the middle of the last lane. The middle of a
  lane is on the straight edge between two corners, so the path needs it
  only at its ends: a path with fewer points costs less to the rule
  `follow` at each step.
  """
  def rim_path(well, from, to, _turn) when from == to, do: [top(well, from)]

  def rim_path(well, from, to, turn) when turn in [1, -1] do
    count = Integer.mod((to - from) * turn, @lanes)

    corners =
      for i <- 1..count//1 do
        corner = if turn > 0, do: from + i, else: from - i + 1
        elem(well.rim, Integer.mod(corner, @lanes))
      end

    [top(well, from) | corners] ++ [top(well, to)]
  end

  @doc """
  The field of the bats when the lantern is at the lane `lane`: a function
  of a point, for the rule `flow`. It leads up to the rim, and away from
  the lane of the lantern: a bat near the light turns to the dark lanes
  at its side of the light. Five lanes or more from the light, a bat only
  climbs.
  """
  def dark(lane) do
    {cx, cy} = center()
    light = (lane + 0.5) * step()

    fn {x, y} ->
      angle = :math.atan2(y - cy, x - cx)
      off = wrap(angle - light)
      side = if off >= 0, do: 1.0, else: -1.0
      push = 1.6 * max(0.0, 1.0 - abs(off) / (5 * step()))
      up = {:math.cos(angle), :math.sin(angle)}
      around = {-:math.sin(angle) * side, :math.cos(angle) * side}
      :boids_vec.normalize(:boids_vec.add(:boids_vec.scale(up, 0.7), :boids_vec.scale(around, push)))
    end
  end

  # An angle from -pi to pi.
  defp wrap(angle), do: angle - 2 * :math.pi() * Float.round(angle / (2 * :math.pi()))

  @doc """
  The wells of the game, one for each level. `groups` are the flocks of
  beetles and the swarms of bats, with their sizes, in the order in which
  they come: one each `every` milliseconds. `climb` is the speed of a
  leader, `bats` the speed of a bat, and `rim` the speed of a creature at
  the rim. A leader jumps to the next lane at most once in `jump`
  milliseconds.
  """
  def levels do
    [
      %{
        name: "the ring",
        shape: :ring,
        groups: [flock: 5, flock: 5, swarm: 6, flock: 5, flock: 5],
        every: 4000,
        climb: 5.0,
        bats: 7.0,
        rim: 11.0,
        jump: 3000
      },
      %{
        name: "the star",
        shape: :star,
        groups: [flock: 6, swarm: 7, flock: 6, flock: 6, swarm: 7, flock: 6],
        every: 3500,
        climb: 6.0,
        bats: 8.0,
        rim: 13.0,
        jump: 2500
      },
      %{
        name: "the square",
        shape: :square,
        groups: [flock: 6, swarm: 8, flock: 6, swarm: 8, flock: 6, flock: 6, swarm: 8, flock: 6],
        every: 3000,
        climb: 7.0,
        bats: 9.0,
        rim: 15.0,
        jump: 2000
      }
    ]
  end

  @doc """
  The points for a creature: a bat 80, a beetle 50, and a leader 150. A
  creature at the rim gives no more: a lantern that waits for the
  creatures at the rim has no gain.
  """
  def points(:bat, _leader), do: 80
  def points(:beetle, true), do: 150
  def points(:beetle, false), do: 50

  defmodule Creature do
    @moduledoc """
    A creature of the well: a beetle or a bat. Its mode gives its rules
    (see `rules/2`): `climb` (the leader of a flock), `trail` (a beetle
    that follows its leader), `swarm` (a bat) or `rim` (a creature at the
    rim, in the group `rim`). Its data shows its animal, its group of
    creatures (`band`), if it leads its flock, and its mode.

    The `Director` sends `{lead, Lane}` to a beetle that becomes the leader
    of its flock. A spark sends `hit`, and the lantern sends `burn`: the
    creature tells the director, and stops.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SpinWell, as: Game

    # A creature is at the rim at this part of its lane.
    @rim 0.97
    # A leader jumps only below this part of its lane.
    @high 0.85

    @doc """
    The rules of a creature in a mode, with their weights. The argument is
    the path of the lane (`climb`), the field of the dark lanes (`swarm`),
    or the path along the rim to the lantern (`rim`).
    """
    def rules(:climb, path),
      do: [
        {:follow, 3.0, %{path: path, ahead: 4.0, predict: 0.3}},
        {:separation, 1.0, %{radius: 2.0, groups: [:beetles]}}
      ]

    def rules(:trail, _),
      do: [
        {:leader, 3.0, %{target: {:related, :follows}, distance: 2.5, slow_radius: 1.5}},
        {:separation, 1.5, %{radius: 2.2, groups: [:beetles]}}
      ]

    def rules(:swarm, field),
      do: [
        {:flow, 2.5, %{field: field, predict: 0.3}},
        {:separation, 2.0, %{radius: 2.6, groups: [:bats]}}
      ]

    def rules(:rim, path),
      do: [
        {:follow, 4.0, %{path: path, ahead: 3.0, predict: 0.2}},
        {:separation, 1.0, %{radius: 2.0, groups: [:rim]}}
      ]

    # The state: the well, the director, the lane of a leader, the lane
    # of the light that the field of a bat has (`light`), the lane of the
    # lantern that the path along the rim goes to (`goal`) and its way
    # (`turn`), the steps before a leader can jump again (`wait`), and
    # the level (its speeds).
    @impl true
    def init(%{id: id, pos: pos, animal: animal, mode: mode, lane: lane, band: band} = args) do
      %{well: well, director: director, level: level} = args
      state = %{well: well, director: director, lane: lane, light: nil, goal: nil, turn: 1, wait: 0, level: level}
      group = if animal == :bat, do: :bats, else: :beetles
      data = %{animal: animal, band: band, leader: mode == :climb, mode: mode}
      vel = :boids_vec.scale(:boids_vec.normalize(:boids_vec.sub(Game.top(well, lane), Game.bottom(well, lane))), 2.0)

      argument =
        case mode do
          :climb -> Game.lane_path(well, lane)
          :swarm -> Game.dark(lane + div(Game.lanes(), 2))
          :trail -> nil
        end

      {:ok,
       %{
         id: id,
         pos: pos,
         vel: vel,
         group: group,
         data: data,
         state: state,
         perception: if(animal == :bat, do: 7.0, else: 6.0),
         max_speed: speed(mode, level),
         max_force: 40.0,
         rules: rules(mode, argument)
       }}
    end

    @doc "The speed of a creature in a mode: a beetle that follows is faster, to keep up with its leader."
    def speed(:climb, level), do: level.climb
    def speed(:trail, level), do: level.climb * 1.5
    def speed(:swarm, level), do: level.bats
    def speed(:rim, level), do: level.rim

    @impl true
    def handle_decide(seen, %{data: %{mode: mode}, state: state} = boid) do
      boid = %{boid | state: %{state | wait: max(state.wait - 1, 0)}}
      {:ok, decide(mode, seen, boid)}
    end

    @impl true
    def handle_cast({:lead, lane}, %{data: %{mode: :trail} = data, state: state} = boid) do
      boid = %{boid | data: %{data | leader: true}, state: %{state | lane: lane}}
      {:noreply, switch(boid, :climb, Game.lane_path(state.well, lane))}
    end

    # A spark hit the creature (`hit`), or it touched the lantern (`burn`).
    def handle_cast(cause, %{id: id, pos: pos, data: data, state: %{director: director}} = boid)
        when cause in [:hit, :burn] do
      GenServer.cast(director, {:down, id, Map.put(data, :pos, pos), cause})
      {:stop, :normal, boid}
    end

    def handle_cast(_request, boid), do: {:noreply, boid}

    # A leader climbs its lane. Under the light of the lantern, it jumps
    # to the next lane, and its flock follows it.
    defp decide(:climb, %{lookup: lookup}, %{pos: pos, state: %{lane: lane, well: well} = state} = boid) do
      depth = Game.depth(well, lane, pos)

      cond do
        depth >= @rim -> to_rim(boid, lookup)
        state.wait == 0 and depth < @high and light(lookup) == lane -> jump(boid)
        true -> boid
      end
    end

    # A beetle that follows, or a bat, at the rim walks to the lantern.
    defp decide(:trail, %{lookup: lookup}, boid), do: if(at_rim?(boid), do: to_rim(boid, lookup), else: boid)

    defp decide(:swarm, %{lookup: lookup}, boid),
      do: if(at_rim?(boid), do: to_rim(boid, lookup), else: see_light(boid, lookup))

    defp decide(:rim, %{lookup: lookup}, boid), do: walk(boid, lookup)

    defp at_rim?(%{pos: pos, state: %{well: well}}), do: Game.depth(well, Game.lane_of(pos), pos) >= @rim

    # The lane of the lantern while it rides the rim, or nil. The row of
    # the lantern comes from the world: the creature asks no process.
    defp light(lookup) do
      case lookup.(:lantern) do
        {:ok, %{data: %{mode: :ride, lane: lane}}} -> lane
        _ -> nil
      end
    end

    defp jump(%{state: %{lane: lane, well: well, level: level} = state} = boid) do
      next = Integer.mod(lane + Enum.random([-1, 1]), Game.lanes())
      boid = %{boid | state: %{state | lane: next, wait: Game.steps(level.jump)}}
      :boids_boid.update(boid, %{rules: rules(:climb, Game.lane_path(well, next))})
    end

    # A bat makes its field again when the lantern changes its lane.
    defp see_light(%{state: state} = boid, lookup) do
      case light(lookup) do
        lane when is_integer(lane) and lane != state.light ->
          boid = %{boid | state: %{state | light: lane}}
          :boids_boid.update(boid, %{rules: rules(:swarm, Game.dark(lane))})

        _ ->
          boid
      end
    end

    defp to_rim(%{data: data} = boid, lookup) do
      boid = :boids_boid.update(boid, %{group: :rim, max_speed: speed(:rim, boid.state.level)})
      walk(%{boid | data: %{data | mode: :rim}, state: %{boid.state | goal: nil}}, lookup)
    end

    # The path along the rim to the lantern, made again when the lantern
    # changes its lane. For half a turn, the creature keeps its way.
    defp walk(%{pos: pos, state: state} = boid, lookup) do
      case lookup.(:lantern) do
        {:ok, %{data: %{lane: lane}}} when lane != state.goal ->
          from = Game.lane_of(pos)
          turn = Game.turn(from, lane, state.turn)
          path = Game.rim_path(state.well, from, lane, turn)
          boid = %{boid | state: %{state | goal: lane, turn: if(turn == 0, do: state.turn, else: turn)}}
          :boids_boid.update(boid, %{rules: rules(:rim, path)})

        _ ->
          boid
      end
    end

    defp switch(%{data: data, state: state} = boid, mode, argument) do
      boid = :boids_boid.update(boid, %{rules: rules(mode, argument), max_speed: speed(mode, state.level)})
      %{boid | data: %{data | mode: mode}}
    end
  end

  defmodule Spark do
    @moduledoc """
    A spark of the lantern. It flies down its lane from the rim to the
    deep water. At each step it senses the creatures in its lane, and
    sends `hit` to the first one on its way in this step: the creature
    nearest to the rim. A spark is fast, so it checks all of its way, not
    only its point. At its first step it also hits a creature on the rim
    of its lane: the rim of a star or of a square is not across the lane,
    so a part of it is higher than the middle of the lane.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SpinWell, as: Game

    @speed 80.0
    # A creature this near to the way of the spark, along the lane.
    @reach 3.0
    @hits [:beetles, :bats, :rim]

    @doc "The speed of a spark."
    def speed, do: @speed

    @impl true
    def init(%{well: well, lane: lane}) do
      from = Game.top(well, lane)
      vel = :boids_vec.scale(:boids_vec.normalize(:boids_vec.sub(Game.bottom(well, lane), from)), @speed)
      state = %{well: well, lane: lane, length: Game.lane_length(well, lane), first: true}

      {:ok,
       %{
         pos: from,
         vel: vel,
         group: :sparks,
         perception: 14.0,
         rules: [],
         min_speed: @speed,
         max_speed: @speed,
         state: state
       }}
    end

    @impl true
    def handle_decide(%{neighbors: neighbors, lookup: lookup, dt: dt}, %{pos: pos, state: state} = boid) do
      %{well: well, lane: lane, length: length, first: first} = state
      now = Game.depth(well, lane, pos)
      next = now - @speed * dt / length
      margin = @reach / length

      targets =
        for %{group: group, pos: at} = target <- neighbors,
            group in @hits,
            Game.lane_of(at) == lane,
            depth = Game.depth(well, lane, at),
            depth >= next - margin and (first or depth <= now + margin),
            do: {depth, target}

      case targets do
        [] ->
          {:ok, boid}

        _ ->
          {_depth, target} = Enum.max_by(targets, &elem(&1, 0))
          # The id of a boid is not its process: the row of the boid has it.
          with {:ok, %{pid: pid}} <- lookup.(target.id), do: :gen_boid.cast(pid, :hit)
          {:stop, :normal, boid}
      end
    end

    # The spark stops in the deep water.
    @impl true
    def handle_act(%{pos: pos, state: %{well: well, lane: lane} = state} = boid) do
      if Game.depth(well, lane, pos) <= 0.0,
        do: {:stop, :normal, boid},
        else: {:ok, %{boid | state: %{state | first: false}}}
    end
  end

  defmodule Lantern do
    @moduledoc """
    The lantern of the person. It rides the rim of the well: at each step
    it goes at most 2 lanes to the lane that the `Director` gives it
    (`{control, Lane, Fire}`), the short way around. While the fire is on,
    it shoots a spark down its lane each 0.2 seconds, with 3 sparks in
    the well at most. `shot` shoots one spark.

    A creature that touches the lantern burns, and the lantern loses a
    flame: it tells the director. Then the lantern is safe for 2 seconds:
    a creature that touches it burns, and it loses no flame. The director
    sends `dive` at the end of a well (the lantern goes down its lane to
    the deep water), and `out` at the end of the game.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SpinWell, as: Game

    @touch 3.0
    @stride 2
    @every 200
    @sparks 3
    @safe 2000
    @dive 2000

    @impl true
    def init(%{space: space, director: director, well: well, lane: lane}) do
      # The times are monotonic, and can be less than 0.
      now = Game.now()

      state = %{
        space: space,
        director: director,
        well: well,
        lane: lane,
        fire: false,
        last: now - 1000,
        sparks: [],
        safe: now,
        dive: now
      }

      {:ok,
       %{
         id: :lantern,
         pos: Game.top(well, lane),
         vel: {0.0, 0.0},
         group: :lantern,
         perception: 5.0,
         rules: [],
         data: %{lane: lane, mode: :ride, safe: false},
         state: state
       }}
    end

    # Decide: a creature that touches the lantern burns.
    @impl true
    def handle_decide(%{neighbors: neighbors, lookup: lookup}, %{data: %{mode: :ride}, state: state} = boid) do
      case Enum.find(neighbors, &(&1.group in [:rim, :beetles, :bats] and &1.dist <= @touch)) do
        nil ->
          {:ok, boid}

        creature ->
          with {:ok, %{pid: pid}} <- lookup.(creature.id), do: :gen_boid.cast(pid, :burn)

          if Game.now() < state.safe do
            {:ok, boid}
          else
            GenServer.cast(state.director, {:burn, self(), boid.pos})
            {:ok, %{boid | state: %{state | safe: Game.now() + @safe}}}
          end
      end
    end

    def handle_decide(_seen, boid), do: {:ok, boid}

    # Act: go to the lane, and shoot.
    @impl true
    def handle_act(%{data: %{mode: :ride, lane: at} = data, state: state} = boid) do
      next =
        case Game.turn(at, state.lane) do
          0 -> at
          turn -> Integer.mod(at + turn * min(Game.apart(at, state.lane), @stride), Game.lanes())
        end

      boid = %{
        boid
        | pos: Game.top(state.well, next),
          vel: {0.0, 0.0},
          data: %{data | lane: next, safe: Game.now() < state.safe}
      }

      {:ok, fire(boid, false)}
    end

    def handle_act(%{data: %{mode: :dive, lane: lane}, state: state} = boid) do
      part = min((Game.now() - state.dive) / @dive, 1.0)
      {:ok, %{boid | pos: :boids_vec.lerp(Game.top(state.well, lane), Game.bottom(state.well, lane), part)}}
    end

    def handle_act(boid), do: {:ok, boid}

    @impl true
    def handle_cast({:control, lane, fire}, %{state: state} = boid),
      do: {:noreply, %{boid | state: %{state | lane: lane, fire: fire}}}

    def handle_cast(:shot, %{data: %{mode: :ride}} = boid), do: {:noreply, fire(boid, true)}

    def handle_cast(:dive, %{data: data, state: state} = boid),
      do:
        {:noreply, %{boid | data: %{data | mode: :dive, safe: false}, state: %{state | dive: Game.now(), fire: false}}}

    def handle_cast(:out, %{data: data, state: state} = boid),
      do: {:noreply, %{boid | data: %{data | mode: :out, safe: false}, state: %{state | fire: false}}}

    def handle_cast(_request, boid), do: {:noreply, boid}

    # A spark each 0.2 seconds while the fire is on (or one for `shot`),
    # with 3 sparks in the well at most: a spark that misses costs time.
    defp fire(%{data: %{lane: lane}, state: state} = boid, once) do
      sparks = Enum.filter(state.sparks, &Process.alive?/1)
      now = Game.now()

      if (once or state.fire) and now - state.last >= @every and length(sparks) < @sparks do
        {:ok, pid} = :gen_boid.start(state.space, Game.Spark, %{well: state.well, lane: lane})
        %{boid | state: %{state | sparks: [pid | sparks], last: now}}
      else
        %{boid | state: %{state | sparks: sparks}}
      end
    end
  end

  @doc "The steps of a boid in a time in milliseconds."
  def steps(milliseconds), do: max(div(milliseconds, BoidsExamples.Scene.tick()), 1)

  defmodule Director do
    @moduledoc """
    The process of the game: the wells, their flocks and swarms, the
    spinner of the person, the score and the flames of the lantern.

    - **The spinner.** The page sends `dial`: the angle that the person
      turned (a finger that circles the well, the phone flat on a table,
      the wheel, a controller), with no limit. One lane is 1/16 of a turn.
      The keys `ccw` and `cw` move the lantern one lane at once, then one
      lane each 0.13 seconds. `fire` (the page) and the key `fire` shoot
      while they are on, and `shot` shoots one spark.
    - **A flock** comes from the deep water of a lane, one beetle each
      0.35 seconds. The first beetle is the leader, and each other beetle
      gets the relation `follows` to it. When a leader falls, the beetle
      of the flock nearest to the rim is the new leader: the director
      removes the old relations, and makes new ones.
    - **A swarm** of bats comes from the deep water of a lane far from the
      lantern, all at one time.
    - A well is clear when its creatures are gone. Then the lantern dives
      for 2.5 seconds, and the next well starts. The game ends when the
      3 flames are out.
    """
    use GenServer
    alias BoidsExamples.Games.SpinWell, as: Game
    alias BoidsExamples.Games.SpinWell.{Creature, Lantern}

    # The names of the keys from the page. A name that is not here is not
    # a key: the director makes no atom from the input.
    @keys %{"ccw" => :ccw, "cw" => :cw, "fire" => :fire}
    @flames 3
    # The creatures in the well at one time, at most.
    @most 52
    # The first lane of the lantern: near the top of the well.
    @first_lane 4
    @dive 2500
    # A key of a turn: one lane at once, then one lane each @again
    # milliseconds after @hold milliseconds.
    @hold 260
    @again 130

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})

    # --- GenServer -------------------------------------------------------

    # The options are from a test: the levels, the first level and the
    # flames.
    @impl true
    def init({space, options}) do
      state = %{
        space: space,
        options: options,
        levels: Map.get(options, :levels, Game.levels()),
        number: 0,
        level: nil,
        well: nil,
        groups: [],
        queue: [],
        bands: %{},
        pids: %{},
        count: 0,
        next_group: nil,
        lantern: nil,
        flames: Map.get(options, :flames, @flames),
        score: 0,
        best: 0,
        state: :play,
        dive: nil,
        events: [],
        seq: 0,
        lane: @first_lane,
        dial: nil,
        keys: MapSet.new(),
        repeat: %{},
        touch: false,
        sent: nil
      }

      # The director stops with the world.
      Process.monitor(space.owner)
      send(self(), :tick)
      {:ok, level(state, Map.get(options, :level, 1))}
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, show(state), state}

    @impl true
    def handle_cast({:down, id, %{band: key, animal: animal, leader: leader, pos: pos}, cause}, state) do
      points = if cause == :hit, do: Game.points(animal, leader), else: 0
      score = state.score + points
      state = %{state | score: score, best: max(state.best, score), pids: Map.delete(state.pids, id)}
      {:noreply, state |> event(:pop, pos, points, leader) |> lose(key, id)}
    end

    # A creature touched the lantern of this well. The game ends with the
    # last flame.
    def handle_cast({:burn, lantern, pos}, %{lantern: lantern, state: :play} = state) do
      state = event(%{state | flames: state.flames - 1}, :burn, pos, 0, false)

      if state.flames <= 0 do
        :gen_boid.cast(lantern, :out)
        {:noreply, %{state | state: :over}}
      else
        {:noreply, state}
      end
    end

    def handle_cast({:input, message}, state) when is_map(message) do
      state = state |> dial(message) |> touch(message) |> keys(message) |> shot(message) |> go(message)
      {:noreply, control(state)}
    end

    def handle_cast(_message, state), do: {:noreply, state}

    @impl true
    def handle_info(:tick, state) do
      Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
      now = Game.now()
      {:noreply, state |> repeat(now) |> control() |> arrive(now) |> group(now) |> clear(now) |> dive(now)}
    end

    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    # --- The spinner -----------------------------------------------------

    # The angle that the person turned, in radians: the lantern goes one
    # lane for each 1/16 of a turn. The first angle only starts the count.
    defp dial(state, %{"dial" => angle}) when is_number(angle) and abs(angle) < 1.0e6 do
      lanes = round(angle / Game.step())

      if state.dial == nil,
        do: %{state | dial: lanes},
        else: %{state | dial: lanes, lane: state.lane + lanes - state.dial}
    end

    defp dial(state, _message), do: state

    defp touch(state, %{"fire" => fire}) when is_boolean(fire), do: %{state | touch: fire}
    defp touch(state, _message), do: state

    # A key of a turn that the person presses moves the lantern one lane
    # at once.
    defp keys(state, %{"keys" => names}) when is_list(names) do
      keys =
        for name <- names, is_binary(name), Map.has_key?(@keys, name), into: MapSet.new(), do: Map.fetch!(@keys, name)

      now = Game.now()
      before = state.keys

      Enum.reduce([ccw: 1, cw: -1], %{state | keys: keys}, fn {key, turn}, state ->
        cond do
          key in keys and key not in before ->
            %{state | lane: state.lane + turn, repeat: Map.put(state.repeat, key, now + @hold)}

          key not in keys ->
            %{state | repeat: Map.delete(state.repeat, key)}

          true ->
            state
        end
      end)
    end

    defp keys(state, _message), do: state

    # A key of a turn that the person holds moves the lantern one lane
    # each @again milliseconds.
    defp repeat(state, now) do
      Enum.reduce([ccw: 1, cw: -1], state, fn {key, turn}, state ->
        case state.repeat do
          %{^key => at} when at <= now ->
            %{state | lane: state.lane + turn, repeat: Map.put(state.repeat, key, max(at + @again, now))}

          _ ->
            state
        end
      end)
    end

    defp shot(%{state: :play} = state, %{"shot" => count}) when is_integer(count) and count > 0 do
      :gen_boid.cast(state.lantern, :shot)
      state
    end

    defp shot(state, _message), do: state

    # Play again, after the end of the game.
    defp go(%{state: done} = state, %{"go" => true}) when done in [:over, :won] do
      flames = Map.get(state.options, :flames, @flames)
      level(%{state | score: 0, flames: flames}, 1)
    end

    defp go(state, _message), do: state

    # The lantern gets its lane and the fire when they change.
    defp control(state) do
      lane = Integer.mod(state.lane, Game.lanes())
      fire = state.touch or :fire in state.keys

      if {lane, fire} != state.sent do
        :gen_boid.cast(state.lantern, {:control, lane, fire})
        %{state | lane: lane, sent: {lane, fire}}
      else
        %{state | lane: lane}
      end
    end

    # --- The wells and their creatures ------------------------------------

    # Start a well: clear the world, then a new lantern at the lane of the
    # person. The first group comes after 2 seconds.
    defp level(%{space: space} = state, number) do
      for %{id: id} <- :boids.snapshot(space, :local), do: :boids.remove(space, id)
      level = Enum.at(state.levels, number - 1)
      well = Game.well(level.shape)
      lane = Integer.mod(state.lane, Game.lanes())
      {:ok, lantern} = :gen_boid.start(space, Lantern, %{space: space, director: self(), well: well, lane: lane})

      %{
        state
        | number: number,
          level: level,
          well: well,
          groups: level.groups,
          queue: [],
          bands: %{},
          pids: %{},
          next_group: Game.now() + Map.get(state.options, :first, 2000),
          lantern: lantern,
          state: :play,
          dive: nil,
          lane: lane,
          sent: nil
      }
    end

    # The creatures in the well, and those that come soon.
    defp alive(state), do: map_size(state.pids) + length(state.queue)

    # The next group, at its time, when the well has room for it.
    defp group(%{state: :play, groups: [{kind, size} | rest], next_group: at} = state, now) when now >= at do
      if alive(state) + size <= @most,
        do: start_group(%{state | groups: rest, next_group: now + state.level.every}, kind, size, now),
        else: state
    end

    defp group(state, _now), do: state

    # A flock comes up a lane that is not under the lantern, one beetle
    # after the other. A swarm comes up a lane far from the lantern.
    defp start_group(state, kind, size, now) do
      key = state.count
      far = if kind == :swarm, do: 5, else: 2
      lane = Enum.random(for k <- 0..(Game.lanes() - 1), Game.apart(k, state.lane) >= far, do: k)

      {animal, mode, gap} = if kind == :swarm, do: {:bat, :swarm, 60}, else: {:beetle, :trail, 350}

      members =
        for i <- 0..(size - 1) do
          %{
            at: now + i * gap,
            animal: animal,
            band: key,
            lane: lane,
            mode: if(i == 0 and kind == :flock, do: :climb, else: mode)
          }
        end

      band = %{kind: kind, leader: nil, members: MapSet.new(), pending: size}
      %{state | count: state.count + 1, queue: state.queue ++ members, bands: Map.put(state.bands, key, band)}
    end

    # The creatures whose time came.
    defp arrive(%{queue: queue} = state, now) do
      {due, later} = Enum.split_with(queue, &(&1.at <= now))
      Enum.reduce(due, %{state | queue: later}, &start_creature(&2, &1))
    end

    # A beetle of a flock with no leader now is its leader. A bat starts at
    # a place of its own near the deep water.
    defp start_creature(%{space: space, well: well} = state, %{animal: animal, band: key, lane: lane, mode: mode}) do
      band = Map.fetch!(state.bands, key)
      id = {animal, state.count}
      mode = if mode == :trail and band.leader == nil, do: :climb, else: mode

      pos =
        case animal do
          :bat ->
            :boids_vec.lerp(Game.bottom(well, lane + Enum.random(-1..1)), Game.top(well, lane), :rand.uniform() * 0.15)

          :beetle ->
            Game.bottom(well, lane)
        end

      args = %{id: id, pos: pos, animal: animal, mode: mode, lane: lane, band: key}
      args = Map.merge(args, %{well: well, director: self(), level: state.level})
      {:ok, pid} = :gen_boid.start(space, Creature, args)
      # The leader can be gone now: the director then gives the flock a
      # new leader when it gets the message of the leader.
      if mode == :trail, do: :boids.relate(space, id, :follows, band.leader)

      band = %{band | members: MapSet.put(band.members, id), pending: band.pending - 1}
      band = if mode == :climb, do: %{band | leader: id}, else: band
      %{state | count: state.count + 1, bands: Map.put(state.bands, key, band), pids: Map.put(state.pids, id, pid)}
    end

    # A creature is gone. A flock that lost its leader gets a new one. A
    # group with no creatures is gone.
    defp lose(state, key, id) do
      case state.bands do
        %{^key => band} ->
          band = %{band | members: MapSet.delete(band.members, id)}
          {state, band} = if band.leader == id, do: new_leader(state, %{band | leader: nil}), else: {state, band}

          if MapSet.size(band.members) == 0 and band.pending == 0,
            do: %{state | bands: Map.delete(state.bands, key)},
            else: %{state | bands: Map.put(state.bands, key, band)}

        _ ->
          state
      end
    end

    # The new leader is the beetle of the flock that follows and is
    # nearest to the rim. Each other beetle that follows loses its old
    # relation, and gets the relation follows to the new leader.
    defp new_leader(%{space: space, well: well} = state, band) do
      rows =
        for id <- band.members,
            {:ok, %{data: %{mode: :trail}, pos: pos}} <- [:boids.lookup(space, id)],
            do: {Game.depth(well, Game.lane_of(pos), pos), id, pos}

      case Enum.sort(rows, :desc) do
        [] ->
          {state, band}

        [{_depth, leader, pos} | others] ->
          for {_, id, _} <- others do
            for old <- :boids.related(space, id, :follows), do: :boids.unrelate(space, id, :follows, old)
            :boids.relate(space, id, :follows, leader)
          end

          for old <- :boids.related(space, leader, :follows), do: :boids.unrelate(space, leader, :follows, old)
          :gen_boid.cast(state.pids[leader], {:lead, Game.lane_of(pos)})
          {event(state, :lead, pos, 0, true), %{band | leader: leader}}
      end
    end

    # A well is clear when all its creatures are gone: the lantern dives.
    defp clear(%{state: :play, groups: [], queue: [], bands: bands} = state, now) when map_size(bands) == 0 do
      :gen_boid.cast(state.lantern, :dive)
      event(%{state | state: :dive, dive: now + @dive}, :dive, Game.top(state.well, state.lane), 0, false)
    end

    defp clear(state, _now), do: state

    # After the dive, the next well. After the last well, the person wins.
    defp dive(%{state: :dive, dive: at} = state, now) when now >= at do
      if state.number >= length(state.levels), do: %{state | state: :won}, else: level(state, state.number + 1)
    end

    defp dive(state, _now), do: state

    # --- The page ----------------------------------------------------------

    # The last events, for the effects of the page: a creature that falls
    # (pop, with its points), a flame that goes out (burn), a new leader
    # (lead), and a dive. Each one has a number, so the page draws it one
    # time.
    defp event(state, kind, {x, y}, points, leader) do
      seq = state.seq + 1
      item = [seq, kind, Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), points, if(leader, do: 1, else: 0)]
      %{state | seq: seq, events: Enum.take([item | state.events], 8)}
    end

    defp show(%{level: level} = state) do
      left = alive(state) + Enum.sum(for {_kind, size} <- state.groups, do: size)
      next = Enum.at(state.levels, state.number)

      part =
        case state.state do
          :dive -> Float.round(min(1.0, max(0.0, 1 - (state.dive - Game.now()) / @dive)), 2)
          :won -> 1.0
          _ -> 0.0
        end

      %{
        r: [
          ["Score", state.score],
          ["Best", state.best],
          ["Flames", state.flames],
          ["Well", "#{state.number} of #{length(state.levels)}"],
          ["Creatures", left]
        ],
        x: %{
          state: state.state,
          level: state.number,
          levels: length(state.levels),
          name: level.name,
          shape: level.shape,
          next: if(next, do: next.shape),
          lane: Integer.mod(state.lane, Game.lanes()),
          score: state.score,
          flames: state.flames,
          left: left,
          dive: part,
          events: state.events
        }
      }
    end
  end

  # --- The scene ---------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: the levels, the first level, the flames, and the time of
  # the first group (`first`).
  @impl true
  def start(options) do
    {:ok, world} =
      :boids.start_world(
        bounds: {{0, 0}, {@width, @height}},
        wrap: false,
        cell_size: 10,
        defaults: %{tick: BoidsExamples.Scene.tick()}
      )

    space = :boids.space(world)
    {:ok, director} = Director.start_link(space, options || %{})
    {:ok, %{space: space, director: director}}
  end

  @impl true
  def kinds(_scene) do
    [
      # The page draws the lantern, the beetles and the bats (the option
      # shapes of Boids.scene).
      %{name: "lantern", shape: "lantern", color: "gold", size: 2.4},
      %{name: "beetles", shape: "crawler", color: "leaf", size: 1.5},
      %{name: "leaders", shape: "crawler", color: "gold", size: 1.8},
      %{name: "bats", shape: "bat", color: "plum", size: 1.8},
      %{name: "sparks", shape: "spark", color: "gold", size: 0.6}
    ]
  end

  # The corners of the rim of each shape (the deep water is the same shape
  # at the part `deep`), and the ground around the well.
  @impl true
  def header(_scene) do
    wells =
      for shape <- shapes(), into: %{} do
        corners = for {x, y} <- Tuple.to_list(well(shape).rim), do: [Float.round(x, 2), Float.round(y, 2)]
        {shape, corners}
      end

    %{ground: "grass", deep: @deep, center: Tuple.to_list(center()), wells: wells}
  end

  # The size of the lantern: 0 at the end of the game, 1, 2 while it is
  # safe, and 3 in a dive. The size of a creature: 1 at the rim, else 0.
  @impl true
  def look(_scene, %{group: :lantern, pos: {x, y}, data: %{mode: mode, safe: safe}}) do
    {cx, cy} = center()

    size =
      case mode do
        :out -> 0
        :dive -> 3
        _ -> if safe, do: 2, else: 1
      end

    {0, :math.atan2(cy - y, cx - x), size}
  end

  def look(_scene, %{group: group, vel: vel, data: %{animal: animal, leader: leader}})
      when group in [:beetles, :bats, :rim] do
    kind =
      case {animal, leader} do
        {:bat, _} -> 3
        {:beetle, true} -> 2
        _ -> 1
      end

    {kind, BoidsExamples.Scene.angle(vel), if(group == :rim, do: 1, else: 0)}
  end

  def look(_scene, %{group: :sparks, vel: vel}), do: {4, BoidsExamples.Scene.angle(vel), 0}

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
