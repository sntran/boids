defmodule BoidsExamples.Games.SwarmTable do
  @moduledoc """
  Swarm Table: a pinball. The person pulls back the plunger to launch
  the ball, keeps the ball on the table with two flippers, and nudges
  the table. Swarms of wasps live on the table, each one at its nest.

  Each thing that moves is a boid: one process with the behavior
  `gen_boid`.

  - `Ball`: a boid with a physics of its own. The slope of the table is a
    rule of its own (a function): the library moves the ball with it. Then
    the ball checks its way along the step, in parts shorter than half its
    radius, for the walls, the bumpers and the flippers (`Table.travel/6`).
    So a fast ball does not go through a wall or a flipper, also with a
    step of 100 ms.
  - `Flipper`: a flipper that turns on its pivot. Its angle comes from the
    times of the presses of the person (`Flip`). The ball gets the same
    times, so it knows where the flipper is at each part of its step.
  - `Plunger`: the plunger at the bottom of the lane. The pull of the
    person moves it down.
  - `Wasp`: a wasp of a swarm. It wanders near its nest (`wander`, and
    `arrive` with a large slow radius), flees the ball (`flee`), and after
    a scatter it builds the nest again (`arrive` and `cohesion`).

  A ball that crosses a swarm scores for each wasp on its way. A ball that
  goes through a built nest hits it, and a nest that the ball hits three
  times opens. The person wins when the three nests are open, and loses
  when the three balls drain.

  The `Director` is the process of the game: the balls, the score, the
  lanes, the nests, the nudges and the tilt, and the input of the page.
  The page draws the table, the ball, the flippers, the plunger and the
  wasps (`swarm_table.html`).
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game
  alias BoidsExamples.Scene

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "swarm-table",
      title: "Swarm Table",
      tag: "Pinball",
      pitch:
        "A pinball table with three swarms of wasps on it. Pull back the plunger, keep the ball up with the flippers, and shake the phone to nudge the table. A ball that crosses a swarm scores. Hit a nest three times to open it, and open the three nests to win.",
      shows:
        "a boid with a physics of its own (the slope is a rule that is a function, and the ball checks its way along each step for the walls and the flippers), and swarms that wander near their nests, flee the ball, and build their nests again with arrive and cohesion.",
      icon:
        ~S(<path d="M10 52 L10 22 Q10 4 28 4 Q46 4 46 22 L46 52" stroke="currentColor" stroke-width="2" fill="none" opacity="0.45"/><path class="fill-warm" d="M12 44 L24 49 L23 51 L11 47 Z"/><path class="fill-warm" d="M44 44 L32 49 L33 51 L45 47 Z"/><circle class="fill-cool" cx="22" cy="20" r="4"/><circle class="fill-cool" cx="35" cy="24" r="4"/><circle class="fill-rock" cx="28" cy="36" r="2.6"/><ellipse class="fill-gold" cx="18" cy="31" rx="2" ry="1.2"/><ellipse class="fill-gold" cx="15" cy="34" rx="2" ry="1.2"/><ellipse class="fill-gold" cx="20" cy="35" rx="2" ry="1.2"/>),
      order: 240
    }
  end

  @width 160
  @height 90

  # The ball: its radius, the slope of the table (the acceleration down
  # the table, in units in a second for each second) and its top speed.
  @radius 1.6
  @slope 40.0
  @top 120.0

  @doc "The radius of the ball."
  def radius, do: @radius

  @doc "The acceleration of the slope, down the table."
  def slope, do: @slope

  @doc "The top speed of the ball."
  def top_speed, do: @top

  @doc "The steps of a boid in a time in milliseconds."
  def steps(milliseconds), do: max(div(milliseconds, Scene.tick()), 1)

  @doc "The time now, in milliseconds, with fractions."
  def now, do: System.monotonic_time(:microsecond) / 1000

  @doc """
  A point of the world for a point of the table: `u` goes across the
  table from its left wall (0 to 90), and `v` goes up the table from the
  drain (0 to 160). Up the table is +x of the world, so on a phone in
  portrait (the world turns) the table is upright.
  """
  def at(u, v), do: {v * 1.0, 90.0 - u}

  @doc "The place of the ball on the plunger."
  def rest, do: at(85, 5)

  defmodule Flip do
    @moduledoc """
    The angle of a flipper from the times of the presses. The model has an
    anchor (the angle at a time, and if the flipper is held then) and the
    events after the anchor: `{time, held}`. The flipper turns up at 15
    radians in a second while it is held, and down at 9 when it is not.
    The angle at each time comes from the anchor and the events, so the
    ball and the flipper agree on it with no message between them.
    """

    @up 15.0
    @down 9.0

    @doc "The speed of a flipper that turns up, in radians in a second."
    def up_speed, do: @up

    @doc "A flipper at rest at the time `t` (milliseconds)."
    def new(spec, t), do: %{angle: spec.rest, at: t, held: false, events: []}

    @doc "The flipper is held (or not) from the time `at`. An event before the anchor starts at the anchor."
    def push(%{events: events, at: anchor} = model, held, at),
      do: %{model | events: events ++ [{max(at * 1.0, anchor), held}]}

    @doc "The angle of the flipper at the time `t`."
    def angle(model, spec, t) do
      {a, at, held} = replay(model, spec, t)
      move(a, held, spec, t - at)
    end

    @doc "The speed of the turn of the flipper at the time `t`, in radians in a second (counter-clockwise)."
    def omega(model, spec, t) do
      {a, at, held} = replay(model, spec, t)
      a = move(a, held, spec, t - at)
      sign = if spec.up > spec.rest, do: 1.0, else: -1.0

      cond do
        held and a != spec.up -> sign * @up
        not held and a != spec.rest -> -sign * @down
        true -> 0.0
      end
    end

    @doc "The model at the time `t`: the events until `t` go into its anchor."
    def advance(%{events: events} = model, spec, t) do
      {a, at, held} = replay(model, spec, t)
      later = Enum.drop_while(events, fn {time, _held} -> time <= t end)
      %{model | angle: move(a, held, spec, t - at), at: max(t * 1.0, model.at), held: held, events: later}
    end

    @doc "True when the flipper turns between the times `t0` and `t1`: a press or a release, or a turn."
    def turns?(%{events: events} = model, spec, t0, t1) do
      Enum.any?(events, fn {time, _held} -> time > t0 and time <= t1 end) or
        angle(model, spec, t0) != angle(model, spec, t1)
    end

    defp replay(%{angle: a, at: at, held: held, events: events}, spec, t) do
      Enum.reduce_while(events, {a, at, held}, fn {time, now_held}, {a, at, held} ->
        if time <= t,
          do: {:cont, {move(a, held, spec, time - at), time, now_held}},
          else: {:halt, {a, at, held}}
      end)
    end

    defp move(a, held, spec, ms) do
      target = if held, do: spec.up, else: spec.rest
      step = if(held, do: @up, else: @down) * max(ms, 0) / 1000
      if a < target, do: min(a + step, target), else: max(a - step, target)
    end
  end

  defmodule Table do
    @moduledoc """
    The table in the points of the world: its walls, bumpers, flippers,
    lanes and nests. `travel/6` is the way of the ball in one step.

    - A wall is a line with a thickness: the outer wall with its arch at
      the top, the two slings above the flippers (they kick the ball), the
      guides to the flippers, the wall of the lane of the plunger, a gate
      that lets the ball out of the lane and not back, and the posts of the
      three lanes at the top.
    - A bumper is a circle that kicks the ball away.
    - A flipper is a line with a thickness that turns on its pivot.
    """
    alias BoidsExamples.Games.SwarmTable, as: Game
    alias BoidsExamples.Games.SwarmTable.Flip

    # The half thickness of a wall, and the bounce and the kick of each
    # kind of wall.
    @thick 0.5
    @kinds %{wall: {0.45, 0.0}, floor: {0.2, 0.0}, sling: {0.5, 24.0}, post: {0.5, 0.0}, gate: {0.3, 0.0}}

    # Each part of the way of the ball moves it (and the face of a flipper
    # that turns) by less than this, 0.45 of the radius of the ball: so the
    # ball cannot go through a wall or a flipper.
    @part 0.72

    @doc "The table."
    def build do
      at = &Game.at/2

      arch =
        for k <- 0..14, do: at.(45 + 43 * :math.cos(:math.pi() * k / 14), 115 + 43 * :math.sin(:math.pi() * k / 14))

      outer = [at.(88, 0), at.(88, 115) | tl(arch)] ++ [at.(2, 56)]

      walls =
        line(:wall, outer) ++
          line(:sling, [at.(2, 56), at.(17, 30)]) ++
          line(:wall, [at.(17, 30), at.(26, 20), at.(26, 0)]) ++
          line(:wall, [at.(58, 0), at.(58, 20), at.(67, 30)]) ++
          line(:sling, [at.(67, 30), at.(82, 56)]) ++
          line(:wall, [at.(82, 0), at.(82, 108)]) ++
          line(:floor, [at.(82, 2.9), at.(88, 2.9)]) ++
          gate(at.(82, 108), at.(88, 114)) ++
          Enum.flat_map([24, 36, 48, 60], &line(:post, [at.(&1, 128), at.(&1, 138)]))

      %{
        walls: walls |> Enum.with_index() |> Enum.map(fn {wall, i} -> Map.put(wall, :index, i) end),
        bumpers:
          for(
            {c, i} <- Enum.with_index([at.(30, 106), at.(54, 106), at.(42, 118)]),
            do: %{c: c, r: 3.4, e: 0.6, kick: 26.0, index: i}
          ),
        flippers: [
          %{side: :left, pivot: at.(26, 20), rest: rad(-118), up: rad(-60), length: 13.0, radius: 1.3, e: 0.3},
          %{side: :right, pivot: at.(58, 20), rest: rad(118), up: rad(60), length: 13.0, radius: 1.3, e: 0.3}
        ],
        lanes: for(u <- [24, 36, 48], do: {at.(u + 0.6, 133), at.(u + 11.4, 133)}),
        nests: [at.(16, 78), at.(68, 78), at.(42, 96)],
        # The edge of the playfield and of the lane, for the page.
        playfield:
          outer ++
            Enum.map([{17, 30}, {26, 20}, {26, 0}, {58, 0}, {58, 20}, {67, 30}, {82, 56}, {82, 0}], fn {u, v} ->
              at.(u, v)
            end)
      }
    end

    defp rad(degrees), do: degrees * :math.pi() / 180

    defp line(kind, points) do
      {e, kick} = Map.fetch!(@kinds, kind)
      for {a, b} <- Enum.zip(points, tl(points)), do: %{a: a, b: b, kind: kind, e: e, kick: kick}
    end

    # A gate: a wall that the ball crosses from one side only. `block` is
    # the side that it blocks: a ball on that side stays there.
    defp gate(a, b) do
      [wall] = line(:gate, [a, b])
      {dx, dy} = :boids_vec.normalize(:boids_vec.sub(b, a))
      [Map.put(wall, :block, {-dy, dx})]
    end

    @doc "The table for the page: the walls (with the kind), the bumpers, the flippers, the lanes and the nests."
    def header(table) do
      %{
        walls: for(%{a: {ax, ay}, b: {bx, by}, kind: kind} <- table.walls, do: [r(ax), r(ay), r(bx), r(by), kind]),
        bumpers: for(%{c: {x, y}, r: radius} <- table.bumpers, do: [r(x), r(y), radius]),
        flippers:
          for(
            f <- table.flippers,
            do: [r(elem(f.pivot, 0)), r(elem(f.pivot, 1)), f.length, f.radius, r(f.rest), r(f.up)]
          ),
        lanes: for({{ax, ay}, {bx, by}} <- table.lanes, do: [r(ax), r(ay), r(bx), r(by)]),
        nests: for({x, y} <- table.nests, do: [r(x), r(y)]),
        playfield: for({x, y} <- table.playfield, do: [r(x), r(y)]),
        ball: Game.radius(),
        thick: @thick
      }
    end

    defp r(x), do: Float.round(x * 1.0, 3)

    @doc """
    The way of the ball in one step: from the point `from`, with the
    velocity `vel`, for `dt` seconds from the time `t0` (milliseconds).
    `flips` has the model of each flipper (`Flip`).

    The ball moves in parts. Each part moves the ball, and the face of a
    flipper that turns, by less than half the radius of the ball, so the
    ball touches each wall and flipper on its way: it cannot go through
    one between two parts. At a contact the ball goes back out of the
    wall, and bounces. A flipper gives the ball the speed of its face.

    The result is `{point, velocity, contacts, way}`: the contacts with a
    bumper or a sling (`{kind, index, point}`), and the way as a list of
    points (the start, each point of a contact, and the end).
    """
    def travel(table, flips, from, vel, dt, t0) do
      reach = Game.top_speed() * dt + Game.radius() + 2.0
      walls = Enum.filter(table.walls, &(distance(from, &1.a, &1.b) <= reach + @thick))
      bumpers = Enum.filter(table.bumpers, &(:boids_vec.dist(from, &1.c) <= reach + &1.r))

      flippers =
        for f <- table.flippers, :boids_vec.dist(from, f.pivot) <= reach + f.length + f.radius do
          {f, Map.fetch!(flips, f.side)}
        end

      t1 = t0 + dt * 1000
      turning = Enum.any?(flippers, fn {f, model} -> Flip.turns?(model, f, t0, t1) end)
      sweep = if turning, do: Flip.up_speed() * 13.0, else: 0.0

      run = %{p: from, v: vel, t: t0, contacts: [], way: [from], sweep: sweep, from: from, touched: false}
      %{p: p, v: v, contacts: contacts, way: way} = parts(run, dt, walls, bumpers, flippers, 400)
      {p, v, Enum.reverse(contacts), Enum.reverse([p | way])}
    end

    defp parts(run, left, _walls, _bumpers, _flippers, n) when left <= 1.0e-9 or n == 0, do: run

    defp parts(%{p: p, v: v} = run, left, walls, bumpers, flippers, n) do
      h = min(left, @part / max(:boids_vec.norm(v) + run.sweep, 1.0e-6))
      t = run.t + h * 1000
      moved = %{run | p: :boids_vec.add(p, :boids_vec.scale(v, h)), t: t, from: p, touched: false}
      moved = Enum.reduce(walls, moved, &wall/2)
      moved = Enum.reduce(bumpers, moved, &bumper/2)
      moved = Enum.reduce(flippers, moved, &flipper/2)
      moved = %{moved | v: :boids_vec.limit(moved.v, Game.top_speed())}
      way = if moved.touched, do: [moved.p | run.way], else: run.way
      parts(%{moved | way: way}, left - h, walls, bumpers, flippers, n - 1)
    end

    # A wall: the ball goes back out of it, to the side where it came
    # from, and bounces. A gate blocks only a ball on its blocked side.
    defp wall(%{kind: :gate, a: a, block: side} = w, %{from: from} = run) do
      if :boids_vec.dot(:boids_vec.sub(from, a), side) >= 0, do: touch(w, run), else: run
    end

    defp wall(w, run), do: touch(w, run)

    defp touch(%{a: a, b: b, e: e, kick: kick} = w, %{p: p, from: from, v: v} = run) do
      {c, inside} = closest(p, a, b)
      d = :boids_vec.dist(p, c)
      reach = Game.radius() + @thick

      if d >= reach do
        run
      else
        n = if inside or d < 1.0e-9, do: face(a, b, from, p), else: :boids_vec.scale(:boids_vec.sub(p, c), 1 / d)
        vn = :boids_vec.dot(v, n)
        kicked = kick > 0 and vn < -4.0
        v = if vn < 0, do: :boids_vec.sub(v, :boids_vec.scale(n, (1 + e) * vn)), else: v
        v = if kicked, do: :boids_vec.add(v, :boids_vec.scale(n, kick)), else: v
        run = %{run | p: :boids_vec.add(c, :boids_vec.scale(n, reach)), v: v, touched: true}
        if kicked, do: %{run | contacts: [{w.kind, w.index, c} | run.contacts]}, else: run
      end
    end

    # A bumper kicks the ball away at each contact.
    defp bumper(%{c: c, r: radius, e: e, kick: kick, index: index}, %{p: p, v: v} = run) do
      d = :boids_vec.dist(p, c)
      reach = Game.radius() + radius

      if d >= reach do
        run
      else
        n = if d < 1.0e-9, do: {1.0, 0.0}, else: :boids_vec.scale(:boids_vec.sub(p, c), 1 / d)
        vn = :boids_vec.dot(v, n)
        v = if vn < 0, do: :boids_vec.sub(v, :boids_vec.scale(n, (1 + e) * vn)), else: v
        point = :boids_vec.add(c, :boids_vec.scale(n, radius))

        %{
          run
          | p: :boids_vec.add(c, :boids_vec.scale(n, reach)),
            v: :boids_vec.add(v, :boids_vec.scale(n, kick)),
            touched: true,
            contacts: [{:bumper, index, point} | run.contacts]
        }
      end
    end

    # A flipper at the time of this part. The ball bounces on it with the
    # velocity of its face at the point of the contact.
    defp flipper({spec, model}, %{p: p, v: v, t: t, from: from} = run) do
      angle = Flip.angle(model, spec, t)
      tip = :boids_vec.add(spec.pivot, :boids_vec.scale({:math.cos(angle), :math.sin(angle)}, spec.length))
      {c, _inside} = closest(p, spec.pivot, tip)
      d = :boids_vec.dist(p, c)
      reach = Game.radius() + spec.radius

      if d >= reach do
        run
      else
        n = if d < 1.0e-9, do: face(spec.pivot, tip, from, p), else: :boids_vec.scale(:boids_vec.sub(p, c), 1 / d)
        {rx, ry} = :boids_vec.sub(c, spec.pivot)
        face = :boids_vec.scale({-ry, rx}, Flip.omega(model, spec, t))
        rn = :boids_vec.dot(:boids_vec.sub(v, face), n)
        v = if rn < 0, do: :boids_vec.sub(v, :boids_vec.scale(n, (1 + spec.e) * rn)), else: v
        %{run | p: :boids_vec.add(c, :boids_vec.scale(n, reach)), v: v, touched: true}
      end
    end

    # The normal of the line from a to b, to the side of the point `from`
    # (where the ball was before this part), or of `p`.
    defp face(a, b, from, p) do
      {dx, dy} = :boids_vec.normalize(:boids_vec.sub(b, a))
      n = {-dy, dx}
      side = :boids_vec.dot(:boids_vec.sub(from, a), n)
      side = if side == 0, do: :boids_vec.dot(:boids_vec.sub(p, a), n), else: side
      if side < 0, do: :boids_vec.scale(n, -1.0), else: n
    end

    @doc "The point of the line from `a` to `b` nearest to `p`, and true when it is not an end."
    def closest(p, a, b) do
      ab = :boids_vec.sub(b, a)
      length2 = :boids_vec.dot(ab, ab)
      t = if length2 == 0, do: 0.0, else: :boids_vec.dot(:boids_vec.sub(p, a), ab) / length2

      cond do
        t <= 0 -> {a, false}
        t >= 1 -> {b, false}
        true -> {:boids_vec.add(a, :boids_vec.scale(ab, t)), true}
      end
    end

    @doc "The distance from the point `p` to the line from `a` to `b`."
    def distance(p, a, b), do: :boids_vec.dist(p, elem(closest(p, a, b), 0))

    @doc "The distance from the point `p` to a way (a list of points)."
    def to_way(p, [only]), do: :boids_vec.dist(p, only)
    def to_way(p, way), do: way |> Enum.zip(tl(way)) |> Enum.map(fn {a, b} -> distance(p, a, b) end) |> Enum.min()

    @doc "True when the way (a list of points) crosses the line from `a` to `b`."
    def crosses?(way, a, b), do: way |> Enum.zip(tl(way)) |> Enum.any?(fn {p, q} -> cut?(p, q, a, b) end)

    defp cut?(p, q, a, b) do
      d1 = cross(a, b, p)
      d2 = cross(a, b, q)
      d3 = cross(p, q, a)
      d4 = cross(p, q, b)
      d1 * d2 < 0 and d3 * d4 < 0
    end

    defp cross({ax, ay}, {bx, by}, {px, py}), do: (bx - ax) * (py - ay) - (by - ay) * (px - ax)
  end

  defmodule Ball do
    @moduledoc """
    The ball. Its mode: `ready` (on the plunger), `play`, or `gone` (it
    drained, or the game ended: the page does not show it).

    In play, the ball has one rule: the slope of the table, a function
    (`slope/3`). The library moves the ball with it for the step. Then
    `handle_act/1` puts the ball on its true way: from the point where the
    step started, along the walls and the flippers (`Table.travel/6`).
    The ball also tells the wasps on its way that it struck them, and
    tells the `Director` what it hit: the bumpers, the slings, the wasps,
    the nests and the lanes, and if it drained.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SwarmTable, as: Game
    alias BoidsExamples.Games.SwarmTable.{Flip, Table}

    # A wasp at this distance from the way of the ball is struck, and a
    # nest at this distance is hit.
    @strike 2.5
    @nest 6.0

    @impl true
    def init(%{table: table, director: director}) do
      t = Game.now()

      state = %{
        mode: :ready,
        director: director,
        table: table,
        flips: Map.new(table.flippers, &{&1.side, Flip.new(&1, t)}),
        pull: 0.0,
        tilt: false,
        step: nil,
        inside: []
      }

      {:ok,
       %{
         id: :ball,
         pos: Game.rest(),
         vel: {0.0, 0.0},
         group: :ball,
         perception: 16.0,
         max_speed: Game.top_speed(),
         max_force: 100.0,
         rules: [],
         data: %{mode: :ready},
         state: state
       }}
    end

    @doc "The slope of the table: a rule of its own. It pulls the ball down the table."
    def slope(_ball, _neighbors, _seen), do: {-Game.slope(), 0.0}

    # Decide: keep the start of the step, and the wasps that the ball sees
    # and that are not in a scatter.
    @impl true
    def handle_decide(
          %{neighbors: neighbors, lookup: lookup, dt: dt},
          %{pos: pos, state: %{mode: :play} = state} = boid
        ) do
      wasps = for %{group: {:wasps, _}, data: %{mode: mode}} = wasp <- neighbors, mode != :scatter, do: wasp
      step = %{from: pos, dt: dt, t1: Game.now(), wasps: wasps, lookup: lookup}
      {:ok, %{boid | state: %{state | step: step}}}
    end

    def handle_decide(_seen, %{state: state} = boid), do: {:ok, %{boid | state: %{state | step: nil}}}

    # Act: the true way of the ball in this step.
    @impl true
    def handle_act(%{vel: vel, state: %{mode: :play, step: %{dt: dt} = step} = state} = boid) when dt > 0 do
      t0 = step.t1 - dt * 1000
      {pos, vel, contacts, way} = Table.travel(state.table, state.flips, step.from, vel, dt, t0)
      state = %{state | flips: advance(state, step.t1)}

      struck = for wasp <- step.wasps, Table.to_way(wasp.pos, way) <= @strike, do: wasp
      for wasp <- struck, {:ok, %{pid: pid}} <- [step.lookup.(wasp.id)], do: :gen_boid.cast(pid, {:struck, vel})

      nests = for {center, i} <- Enum.with_index(state.table.nests), Table.to_way(center, way) <= @nest, do: i
      lanes = for {{a, b}, i} <- Enum.with_index(state.table.lanes), Table.crosses?(way, a, b), do: {:lane, i}

      events =
        Enum.map(contacts, fn {kind, index, point} -> {kind, index, point} end) ++
          for({nest, struck} <- Enum.group_by(struck, &elem(&1.group, 1)), do: {:wasps, nest, length(struck), pos}) ++
          for(i <- nests, i not in state.inside, do: {:nest, i, pos}) ++ lanes

      boid = %{boid | pos: pos, vel: vel, state: %{state | inside: nests}}
      finish(boid, events)
    end

    # On the plunger, the ball goes down with the pull.
    def handle_act(%{state: %{mode: :ready} = state} = boid) do
      {x, y} = Game.rest()
      state = %{state | flips: advance(state, Game.now())}
      {:ok, %{boid | pos: {x - 3.0 * state.pull, y}, vel: {0.0, 0.0}, state: state, data: %{mode: :ready}}}
    end

    def handle_act(%{state: state} = boid), do: {:ok, %{boid | state: %{state | flips: advance(state, Game.now())}}}

    @impl true
    def handle_cast({:flip, side, held, at}, %{state: %{tilt: tilt, flips: flips} = state} = boid) do
      if tilt and held,
        do: {:noreply, boid},
        else: {:noreply, %{boid | state: %{state | flips: Map.update!(flips, side, &Flip.push(&1, held, at))}}}
    end

    def handle_cast({:pull, pull}, %{state: %{mode: :ready} = state} = boid),
      do: {:noreply, %{boid | state: %{state | pull: pull}}}

    def handle_cast({:launch, strength}, %{state: %{mode: :ready} = state} = boid) do
      vel = {45.0 + 75.0 * strength, 0.0}
      {:noreply, play(%{boid | pos: Game.rest(), vel: vel, state: %{state | pull: 0.0, inside: []}})}
    end

    # A nudge moves the table: the ball gets a push up the table, and a
    # small push across it.
    def handle_cast({:nudge, strength}, %{state: %{mode: :play}, vel: vel} = boid) do
      push = {12.0 + 16.0 * strength, (:rand.uniform() - 0.5) * 10.0}
      {:noreply, %{boid | vel: :boids_vec.limit(:boids_vec.add(vel, push), Game.top_speed())}}
    end

    # A tilt: the flippers go down, and stay down until the ball drains.
    def handle_cast(:tilt, %{state: state} = boid) do
      t = Game.now()
      flips = Map.new(state.flips, fn {side, model} -> {side, Flip.push(model, false, t)} end)
      {:noreply, %{boid | state: %{state | tilt: true, flips: flips}}}
    end

    # A new ball on the plunger.
    def handle_cast(:ready, %{state: state} = boid), do: {:noreply, ready(%{boid | state: %{state | tilt: false}})}

    # The end of the game: no ball on the table.
    def handle_cast(:stop, boid), do: {:noreply, gone(boid)}

    def handle_cast(_request, boid), do: {:noreply, boid}

    # A ball at a point with a velocity, for the tests.
    @impl true
    def handle_call({:place, pos, vel}, _from, %{state: state} = boid),
      do: {:reply, :ok, play(%{boid | pos: pos, vel: vel, state: %{state | inside: []}})}

    defp advance(%{flips: flips, table: table}, t),
      do: Map.new(table.flippers, &{&1.side, Flip.advance(Map.fetch!(flips, &1.side), &1, t)})

    defp play(%{state: state} = boid) do
      boid = :boids_boid.update(boid, %{rules: [{&Ball.slope/3, 1.0}]})
      %{boid | data: %{mode: :play}, state: %{state | mode: :play}}
    end

    defp ready(%{state: state} = boid) do
      boid = :boids_boid.update(boid, %{rules: []})
      %{boid | pos: Game.rest(), vel: {0.0, 0.0}, data: %{mode: :ready}, state: %{state | mode: :ready, pull: 0.0}}
    end

    defp gone(%{state: state} = boid) do
      boid = :boids_boid.update(boid, %{rules: []})
      %{boid | pos: Game.rest(), vel: {0.0, 0.0}, data: %{mode: :gone}, state: %{state | mode: :gone}}
    end

    # The ball drains below the flippers. A ball that comes back down the
    # lane stops on the plunger, and waits for a new launch.
    defp finish(%{pos: {x, y} = pos, vel: vel, state: state} = boid, events) do
      {rx, ry} = Game.rest()

      {boid, events} =
        cond do
          x < 1.0 and y > ry + 3.0 -> {gone(boid), events ++ [{:drained, pos}]}
          x < rx + 4.0 and y <= ry + 3.0 and :boids_vec.norm(vel) < 6.0 -> {ready(boid), events ++ [:back]}
          # A ball out of the table (it does not happen): back on the plunger.
          x > 165 or x < -10 or y < -5 or y > 95 -> {ready(boid), events ++ [:back]}
          true -> {boid, events}
        end

      if events != [], do: GenServer.cast(state.director, {:ball, events})
      {:ok, boid}
    end
  end

  defmodule Flipper do
    @moduledoc """
    A flipper. It stays at its pivot, and its angle comes from the times
    of the presses (`Flip`): the `Director` sends the same times to the
    flipper and to the ball. Its data is its angle, for the page.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SwarmTable, as: Game
    alias BoidsExamples.Games.SwarmTable.Flip

    @impl true
    def init(spec) do
      {:ok,
       %{
         id: {:flipper, spec.side},
         pos: spec.pivot,
         vel: {0.0, 0.0},
         group: :flippers,
         perception: 0,
         rules: [],
         data: %{angle: spec.rest},
         state: %{spec: spec, model: Flip.new(spec, Game.now()), tilt: false}
       }}
    end

    @impl true
    def handle_act(%{state: %{spec: spec, model: model} = state} = boid) do
      model = Flip.advance(model, spec, Game.now())
      {:ok, %{boid | data: %{angle: model.angle}, state: %{state | model: model}}}
    end

    @impl true
    def handle_cast({:flip, held, at}, %{state: %{tilt: tilt, model: model} = state} = boid) do
      if tilt and held,
        do: {:noreply, boid},
        else: {:noreply, %{boid | state: %{state | model: Flip.push(model, held, at)}}}
    end

    def handle_cast(:tilt, %{state: state} = boid),
      do: {:noreply, %{boid | state: %{state | tilt: true, model: Flip.push(state.model, false, Game.now())}}}

    def handle_cast(:ready, %{state: state} = boid), do: {:noreply, %{boid | state: %{state | tilt: false}}}
  end

  defmodule Plunger do
    @moduledoc "The plunger at the bottom of the lane. The pull of the person moves it down, and the launch moves it back."
    @behaviour :gen_boid
    alias BoidsExamples.Games.SwarmTable, as: Game

    @doc "The top of the plunger at rest: under the ball."
    def top do
      {x, y} = Game.rest()
      {x - Game.radius(), y}
    end

    @impl true
    def init(_args) do
      {:ok,
       %{id: :plunger, pos: top(), vel: {0.0, 0.0}, group: :plunger, perception: 0, rules: [], data: 0, state: 0.0}}
    end

    @impl true
    def handle_act(%{state: pull} = boid) do
      {x, y} = top()
      {:ok, %{boid | pos: {x - 3.0 * pull, y}, data: round(pull * 10)}}
    end

    @impl true
    def handle_cast({:pull, pull}, boid), do: {:noreply, %{boid | state: pull}}
  end

  defmodule Wasp do
    @moduledoc """
    A wasp of a swarm. Its group is `{wasps, NEST}`, so `cohesion` sees
    only the wasps of its own swarm. Its mode gives its rules
    (`combine => sum`):

    - `home`: it wanders near its nest: `wander` 1.2, `arrive` 0.8 at the
      nest with a slow radius of 7, `cohesion` 0.5, `separation` 1.2, and
      `flee` 5 of the ball at 9 or less. Speed 6.
    - `scatter`: the ball struck it, or hit its nest. It flies away from
      that point for 1.5 to 2.5 seconds: `flee` 3 of the point,
      `separation` 1, `wander` 0.6 and `contain` 2 in the table. Speed 16.
    - `build`: it goes back, and builds the nest again: `arrive` 2.5 at the
      nest with a slow radius of 6, `cohesion` 1, and `flee` 5 of the
      ball. Speed 10. Near the nest (3.5 or less), it is `home` again. A
      wasp at home that is 9 or more from its nest builds. This mode has
      no `separation`: two wasps that come back side by side can stop
      when separation pushes each one back as much as arrive pulls it.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SwarmTable, as: Game

    # The box of the playfield, for the rule contain: from the table point
    # u 80, v 24 to the point u 4, v 150.
    @box {{24.0, 10.0}, {150.0, 86.0}}

    @doc "The rules of a wasp in a mode, with its nest and the point that it flees in a scatter."
    def rules(:home, nest, _from) do
      [
        {:wander, 1.2},
        {:arrive, 0.8, %{target: nest, slow_radius: 7}},
        {:cohesion, 0.5},
        {:separation, 1.2, %{radius: 1.8}},
        {:flee, 5.0, %{target: {:group, :ball}, radius: 9}}
      ]
    end

    def rules(:scatter, _nest, from) do
      [
        {:flee, 3.0, %{target: from}},
        {:separation, 1.0, %{radius: 2.5}},
        {:wander, 0.6},
        {:contain, 2.0, %{margin: 4, bounds: @box}}
      ]
    end

    def rules(:build, nest, _from) do
      [
        {:arrive, 2.5, %{target: nest, slow_radius: 6}},
        {:cohesion, 1.0},
        {:flee, 5.0, %{target: {:group, :ball}, radius: 9}}
      ]
    end

    @speeds %{home: 6.0, scatter: 16.0, build: 10.0}

    @impl true
    def init(%{nest: i, center: center, pos: pos}) do
      {:ok,
       %{
         pos: pos,
         vel: :boids_vec.scale(:boids_vec.random_unit(2), 2.0),
         group: {:wasps, i},
         perception: 10.0,
         max_speed: @speeds.home,
         max_force: 30.0,
         rules: rules(:home, center, nil),
         data: %{mode: :home},
         state: %{center: center, until: 0}
       }}
    end

    # Decide: the end of a scatter, a wasp that comes home, and a wasp
    # that went too far from its nest.
    @impl true
    def handle_decide(_seen, %{pos: pos, data: %{mode: mode}, state: %{center: center, until: until}} = boid) do
      far = :boids_vec.dist(pos, center)

      cond do
        mode == :scatter and Game.now() >= until -> {:ok, mode(boid, :build, nil)}
        mode == :build and far <= 3.5 -> {:ok, mode(boid, :home, nil)}
        mode == :home and far >= 9.0 -> {:ok, mode(boid, :build, nil)}
        true -> {:ok, boid}
      end
    end

    # The ball struck the wasp: it goes the way of the ball, and scatters.
    @impl true
    def handle_cast({:struck, vel}, %{pos: pos} = boid) do
      kick =
        :boids_vec.add(
          :boids_vec.scale(:boids_vec.normalize(vel), 12.0),
          :boids_vec.scale(:boids_vec.random_unit(2), 5.0)
        )

      boid = scatter(boid, :boids_vec.sub(pos, :boids_vec.scale(:boids_vec.normalize(vel), 2.0)), 1500)
      {:noreply, %{boid | vel: kick}}
    end

    # The ball hit the nest: the swarm scatters from that point.
    def handle_cast({:scatter, point, ms}, boid), do: {:noreply, scatter(boid, point, ms)}

    def handle_cast(_request, boid), do: {:noreply, boid}

    defp scatter(%{state: state} = boid, point, ms) do
      boid = mode(boid, :scatter, point)
      %{boid | state: %{state | until: Game.now() + ms + :rand.uniform(1000)}}
    end

    defp mode(%{state: %{center: center}} = boid, mode, from) do
      boid = :boids_boid.update(boid, %{rules: rules(mode, center, from), max_speed: Map.fetch!(@speeds, mode)})
      %{boid | data: %{mode: mode}}
    end
  end

  defmodule Director do
    @moduledoc """
    The process of the game: the balls, the score, the multiplier, the
    lanes, the nests, the nudges and the tilt, and the input of the page.

    - The flippers: the keys `left` and `right` of the page. A change of
      a flipper gets the time now, and goes to the flipper and to the ball.
    - The plunger: the pull of the page (`plunger`, from 0 to 1) moves it,
      and `launch` launches the ball with that strength. The key `launch`
      of a controller does the same: its strength grows for one second.
    - A nudge (`nudge`, from 0 to 1) pushes the ball. A nudge of 0.9 or
      more, or the third nudge in 4 seconds, is a tilt: the flippers stop
      until the ball drains, and the ball scores nothing.
    - A nest is built when half of its wasps or more are at home near it.
      A ball that goes through a built nest hits it, and the swarm
      scatters. The third hit opens the nest. When the three nests are
      open, the person wins. When the last ball drains, the game ends.
    """
    use GenServer
    alias BoidsExamples.Games.SwarmTable, as: Game
    alias BoidsExamples.Games.SwarmTable.{Ball, Flipper, Plunger, Table, Wasp}

    @balls 3
    @hits 3
    # A ball that drains in this time after its launch comes back, one time.
    @save 8000
    @swarm 12
    @window 4000

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})

    # The options are from a test: the balls (`balls`), the hits that open
    # a nest (`hits`), the wasps of a swarm (`swarm`) and the time of the
    # ball save in milliseconds (`save`).
    @impl true
    def init({space, options}) do
      table = Table.build()
      {:ok, ball} = :gen_boid.start(space, Ball, %{table: table, director: self()})
      flippers = Map.new(table.flippers, fn spec -> {spec.side, elem(:gen_boid.start(space, Flipper, spec), 1)} end)
      {:ok, plunger} = :gen_boid.start(space, Plunger, nil)
      size = Map.get(options, :swarm, @swarm)

      wasps =
        for {center, i} <- Enum.with_index(table.nests), into: %{} do
          pids =
            for _ <- 1..size do
              pos = :boids_vec.add(center, :boids_vec.scale(:boids_vec.random_unit(2), :rand.uniform() * 4.0))
              {:ok, pid} = :gen_boid.start(space, Wasp, %{nest: i, center: center, pos: pos})
              pid
            end

          {i, pids}
        end

      state = %{
        space: space,
        table: table,
        options: options,
        ball: ball,
        flippers: flippers,
        plunger: plunger,
        wasps: wasps,
        size: size,
        need: Map.get(options, :hits, @hits),
        nests: for(_ <- table.nests, do: %{hits: 0, open: false, built: size}),
        score: 0,
        best: 0,
        balls: Map.get(options, :balls, @balls),
        number: 1,
        mult: 1,
        lanes: [false, false, false],
        state: :ready,
        tilt: false,
        nudges: [],
        warn: false,
        held: MapSet.new(),
        launch_at: nil,
        pull: 0.0,
        until: nil,
        save: nil,
        saved: false,
        kept: false,
        events: [],
        seq: 0
      }

      # The director stops with the world.
      Process.monitor(space.owner)
      send(self(), :tick)
      {:ok, state}
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, show(state), state}

    @impl true
    def handle_cast({:input, message}, state) when is_map(message) do
      state =
        state
        |> keys(message["keys"])
        |> pull(message["plunger"])
        |> launch(message["launch"])
        |> nudge(message["nudge"])
        |> again(message["go"])

      {:noreply, state}
    end

    def handle_cast({:ball, events}, state), do: {:noreply, Enum.reduce(events, state, &ball/2)}

    def handle_cast(_message, state), do: {:noreply, state}

    @impl true
    def handle_info(:tick, state) do
      Process.send_after(self(), :tick, Scene.tick())
      {:noreply, state |> count() |> hold() |> next()}
    end

    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    # --- The input ------------------------------------------------------

    # The keys that the page holds: the flippers, and the launch of a
    # controller. A name that is not here is not a key.
    defp keys(state, names) when is_list(names) do
      held = for name <- names, name in ["left", "right", "launch"], into: MapSet.new(), do: name
      t = Game.now()

      state =
        Enum.reduce([{"left", :left}, {"right", :right}], state, fn {name, side}, state ->
          on = MapSet.member?(held, name)
          if on != MapSet.member?(state.held, name), do: flip(state, side, on, t), else: state
        end)

      state =
        cond do
          MapSet.member?(held, "launch") and state.launch_at == nil -> %{state | launch_at: t}
          not MapSet.member?(held, "launch") and state.launch_at != nil -> launch(%{state | launch_at: nil}, state.pull)
          true -> state
        end

      %{state | held: held}
    end

    defp keys(state, _names), do: state

    # A tilt stops the flippers: they do not go up again until the ball
    # drains.
    defp flip(%{tilt: true} = state, _side, true, _t), do: state

    defp flip(state, side, on, t) do
      :gen_boid.cast(state.ball, {:flip, side, on, t})
      :gen_boid.cast(Map.fetch!(state.flippers, side), {:flip, on, t})
      state
    end

    defp pull(%{state: :ready} = state, pull) when is_number(pull) do
      pull = min(max(pull * 1.0, 0.0), 1.0)
      :gen_boid.cast(state.ball, {:pull, pull})
      :gen_boid.cast(state.plunger, {:pull, pull})
      %{state | pull: pull}
    end

    defp pull(state, _pull), do: state

    defp launch(%{state: :ready} = state, strength) when is_number(strength) and strength > 0.05 do
      strength = min(strength * 1.0, 1.0)
      :gen_boid.cast(state.ball, {:launch, strength})
      :gen_boid.cast(state.plunger, {:pull, 0.0})
      save = if state.saved, do: nil, else: Game.now() + Map.get(state.options, :save, @save)
      %{state | state: :play, pull: 0.0, launch_at: nil, save: save}
    end

    defp launch(%{state: :ready} = state, strength) when is_number(strength) do
      :gen_boid.cast(state.ball, {:pull, 0.0})
      :gen_boid.cast(state.plunger, {:pull, 0.0})
      %{state | pull: 0.0}
    end

    defp launch(state, _strength), do: state

    defp nudge(%{state: :play, tilt: false} = state, strength) when is_number(strength) and strength > 0 do
      t = Game.now()
      recent = [t | Enum.filter(state.nudges, &(t - &1 < @window))]

      if strength >= 0.9 or length(recent) >= 3 do
        :gen_boid.cast(state.ball, :tilt)
        for {_side, pid} <- state.flippers, do: :gen_boid.cast(pid, :tilt)
        event(%{state | tilt: true, nudges: [], warn: false}, :tilt, state.table.nests |> Enum.at(2), 0)
      else
        :gen_boid.cast(state.ball, {:nudge, min(strength * 1.0, 1.0)})
        %{state | nudges: recent, warn: length(recent) == 2}
      end
    end

    defp nudge(state, _strength), do: state

    defp again(%{state: done} = state, true) when done in [:over, :won] do
      :gen_boid.cast(state.ball, :ready)
      for {_side, pid} <- state.flippers, do: :gen_boid.cast(pid, :ready)

      %{
        state
        | score: 0,
          balls: Map.get(state.options, :balls, @balls),
          number: 1,
          mult: 1,
          lanes: [false, false, false],
          nests: Enum.map(state.nests, &%{&1 | hits: 0, open: false}),
          state: :ready,
          tilt: false,
          nudges: [],
          warn: false,
          save: nil,
          saved: false,
          kept: false
      }
    end

    defp again(state, _go), do: state

    # --- The ball -------------------------------------------------------

    # What the ball hit in a step. A ball scores nothing after a tilt. A
    # ball that drains in its first seconds comes back one time (the ball
    # save), but not after a tilt.
    defp ball({:drained, point}, %{state: :play} = state) do
      t = Game.now()

      if state.save != nil and t < state.save and not state.tilt do
        state = %{state | state: :drain, until: t + 1500, save: nil, saved: true, kept: true}
        event(state, :saved, point, 0)
      else
        state = %{state | balls: state.balls - 1, state: :drain, until: t + 1500, save: nil, kept: false}
        event(%{state | best: max(state.best, state.score)}, :drain, point, 0)
      end
    end

    defp ball(:back, %{state: :play} = state), do: %{state | state: :ready}
    defp ball(_event, %{state: playing} = state) when playing != :play, do: state
    defp ball(_event, %{tilt: true} = state), do: state
    defp ball({:bumper, i, point}, state), do: state |> score(50) |> event(:bumper, point, 50, i)
    defp ball({:sling, i, point}, state), do: state |> score(10) |> event(:sling, point, 10, i)

    defp ball({:wasps, _nest, count, point}, state) do
      points = 10 * count * state.mult
      state |> score(points) |> event(:wasps, point, points, count)
    end

    defp ball({:lane, i}, %{lanes: lanes} = state) do
      lanes = List.replace_at(lanes, i, true)
      {x, y} = Enum.at(state.table.lanes, i) |> elem(0)
      state = state |> score(100) |> event(:lane, {x, y}, 100, i)

      if Enum.all?(lanes),
        do:
          event(%{state | lanes: [false, false, false], mult: min(state.mult + 1, 6)}, :mult, {x, y}, 0, state.mult + 1),
        else: %{state | lanes: lanes}
    end

    defp ball({:nest, i, point}, %{nests: nests, need: need} = state) do
      nest = Enum.at(nests, i)
      center = Enum.at(state.table.nests, i)

      if nest.built * 2 >= state.size do
        for pid <- Map.fetch!(state.wasps, i), do: :gen_boid.cast(pid, {:scatter, point, 1500})
        hits = nest.hits + 1
        points = 250 * state.mult
        state = state |> score(points) |> event(:nest, center, points, i)

        if hits >= need do
          # The nest opens: a bonus, and a higher multiplier.
          nest = %{nest | hits: 0, open: true, built: 0}
          state = %{state | nests: List.replace_at(nests, i, nest), mult: min(state.mult + 1, 6)}
          state |> score(2000) |> event(:open, center, 2000, i) |> win()
        else
          %{state | nests: List.replace_at(nests, i, %{nest | hits: hits, built: 0})}
        end
      else
        state
      end
    end

    defp ball(_event, state), do: state

    defp score(state, points) do
      score = state.score + points
      %{state | score: score, best: max(state.best, score)}
    end

    # The three nests are open: the person wins, with 1,000 points for
    # each ball that is left.
    defp win(%{nests: nests} = state) do
      if Enum.all?(nests, & &1.open) do
        :gen_boid.cast(state.ball, :stop)
        state = score(state, 1000 * state.balls)
        event(%{state | state: :won}, :won, Enum.at(state.table.nests, 2), 1000 * state.balls)
      else
        state
      end
    end

    # --- Each tick --------------------------------------------------------

    # The wasps of each swarm at home near the nest: the nest is built
    # when half of them or more are there.
    defp count(%{space: space, table: table} = state) do
      nests =
        for {{nest, center}, i} <- Enum.with_index(Enum.zip(state.nests, table.nests)) do
          group = {:wasps, i}
          home = for %{group: ^group, data: %{mode: :home}} <- :boids.near(space, center, 5.5), do: 1
          %{nest | built: length(home)}
        end

      %{state | nests: nests}
    end

    # The key launch of a controller: the pull grows for one second.
    defp hold(%{state: :ready, launch_at: at} = state) when is_number(at),
      do: pull(state, min((Game.now() - at) / 1000, 1.0))

    defp hold(state), do: state

    # After a drain: the next ball, or the end of the game.
    defp next(%{state: :drain, until: until} = state) do
      cond do
        Game.now() < until ->
          state

        state.balls <= 0 ->
          :gen_boid.cast(state.ball, :stop)
          %{state | state: :over}

        state.kept ->
          :gen_boid.cast(state.ball, :ready)
          %{state | state: :ready, kept: false}

        true ->
          :gen_boid.cast(state.ball, :ready)
          for {_side, pid} <- state.flippers, do: :gen_boid.cast(pid, :ready)
          lanes = [false, false, false]
          %{state | state: :ready, number: state.number + 1, tilt: false, mult: 1, lanes: lanes, saved: false}
      end
    end

    defp next(state), do: state

    # --- The page -------------------------------------------------------

    # The last events, for the effects of the page: a bumper, a sling, the
    # wasps that the ball struck, a lane, a new multiplier, a nest hit, an
    # open nest, a tilt, a drain and a win. Each one has a number, so the
    # page draws it one time.
    defp event(state, kind, point, points, more \\ 0) do
      {x, y} = point
      seq = state.seq + 1
      item = [seq, kind, Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), points, more]
      %{state | seq: seq, events: Enum.take([item | state.events], 10)}
    end

    defp show(state) do
      open = Enum.count(state.nests, & &1.open)

      %{
        r: [
          ["Score", state.score],
          ["Best", state.best],
          ["Balls", state.balls],
          ["Multiplier", "×#{state.mult}"],
          ["Nests open", "#{open} of #{length(state.nests)}"]
        ],
        x: %{
          state: state.state,
          number: state.number,
          balls: state.balls,
          score: state.score,
          mult: state.mult,
          tilt: state.tilt,
          warn: state.warn,
          save: state.save != nil and Game.now() < state.save,
          kept: state.kept,
          need: state.need,
          size: state.size,
          lanes: Enum.map(state.lanes, &if(&1, do: 1, else: 0)),
          nests: for(nest <- state.nests, do: [nest.built, nest.hits, if(nest.open, do: 1, else: 0)]),
          pull: Float.round(state.pull, 2),
          events: state.events
        }
      }
    end
  end

  # --- The scene ---------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: the balls, the hits that open a nest, the wasps of a swarm,
  # and the time of the ball save.
  @impl true
  def start(options) do
    {:ok, world} =
      :boids.start_world(
        bounds: {{0, 0}, {@width, @height}},
        wrap: false,
        cell_size: 12,
        defaults: %{tick: Scene.tick()}
      )

    space = :boids.space(world)
    {:ok, director} = Director.start_link(space, options || %{})
    {:ok, %{space: space, director: director}}
  end

  @impl true
  def kinds(_scene) do
    [
      # The page draws the ball, the flippers, the plunger and the wasps
      # (the option shapes of Boids.scene).
      %{name: "ball", shape: "ball", color: "wool", size: @radius},
      %{name: "flippers", shape: "flipper", color: "warm", size: 1.3},
      %{name: "plunger", shape: "plunger", color: "rock", size: 1.0},
      %{name: "wasps", shape: "wasp", color: "gold", size: 1.1}
    ]
  end

  @impl true
  def header(_scene), do: %{ground: "night", table: Table.header(Table.build())}

  # The size of the ball: 1 on the table, 0 when it is gone (the page does
  # not show it). The size of a wasp is its mode: 0 at home, 1 in a
  # scatter, 2 when it builds. The size of the plunger is its pull, in
  # tenths.
  @impl true
  def look(_scene, %{group: :ball, data: %{mode: mode}, vel: vel}),
    do: {0, Scene.angle(vel), if(mode == :gone, do: 0, else: 1)}

  def look(_scene, %{group: :flippers, data: %{angle: angle}}), do: {1, angle, 0}
  def look(_scene, %{group: :plunger, data: pull}), do: {2, :math.pi() / 2, pull}

  def look(_scene, %{group: {:wasps, _}, vel: vel, data: %{mode: mode}}) do
    {3, Scene.angle(vel), %{home: 0, scatter: 1, build: 2}[mode]}
  end

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
