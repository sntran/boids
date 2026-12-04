defmodule BoidsExamples.Games.BloomGuard do
  @moduledoc """
  Bloom Guard: a calm garden game with a trackball. Swarms of locusts
  drift in from the hedge to eat the flower beds of a garden. The person
  moves a rain cloud over the garden, and drops showers on the swarms.

  The control is a trackball (`sense.js`): a flick of the field spins a
  virtual ball, so the cloud moves with the speed of the flick and slows
  down; a drag rolls the ball, and a finger on the ball holds it. A tap
  makes a shower under the cloud, a tap of two fingers a large shower,
  and a pinch sets the size of the next shower. On a computer the cloud
  goes to the mouse with inertia, and the arrows push it. A controller:
  the left stick pushes the cloud, and A makes a shower.

  Each thing that moves is a boid: one process with the behavior
  `gen_boid`.

  - `Cloud`: the rain cloud of the person. Its rule is a function of its
    own (`Cloud.steer/3`): the velocity of the trackball, with inertia.
  - `Locust`: a locust of a swarm. Its mode gives its rules: it drifts to
    a bed (`arrive`, `cohesion` with its swarm, `separation`, `wander`),
    flies away from a shower (`flee`), gathers again (`cohesion` and
    `arrive`) and comes back. A locust on a bed eats a flower, and then
    leaves the garden.
  - `Shower`: a shower of rain. It stays at its place and grows. At its
    start it scares the locusts near it (`{scare, Point}`); from its full
    size it washes each locust that it covers fully, and that locust
    leaves the garden for good.

  The `Director` is the process of the game: the waves, the swarms, the
  beds and their flowers, the water of the cloud, the large showers and
  the score.
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "bloom-guard",
      title: "Bloom Guard",
      tag: "Trackball",
      pitch:
        "Guard a garden from swarms of locusts with a rain cloud. Flick the field as a trackball: the cloud glides on and slows down. Tap for a shower under the cloud, and pinch to set its size. A shower makes a swarm fly away, and the locusts that it covers leave the garden for good.",
      shows:
        "arrive at a flower bed, cohesion and separation that keep a swarm together, wander, flee from a shower, and a swarm that gathers again with cohesion and arrive and comes back. The rain cloud has a rule of its own: a trackball with inertia.",
      icon:
        ~S(<circle class="fill-warm" cx="12" cy="44" r="3.4"/><circle class="fill-warm" cx="20" cy="47" r="3.4"/><circle class="fill-warm" cx="15" cy="51" r="3"/><circle class="fill-rock" cx="16" cy="47" r="1.6"/><path d="M17 33 L19 25 M24 35 L28 27 M31 37 L35 29" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" opacity="0.45"/><path class="fill-cool" d="M10 20 Q10 12 18 12 Q20 5 29 6 Q37 4 40 12 Q48 12 47 20 Z"/><path class="fill-ink" d="M40 40 L48 36 L46 41 L50 44 L44 44 Z"/><path class="fill-ink" d="M44 52 L51 48 L49 53 L53 55 L47 56 Z"/>),
      order: 220
    }
  end

  @width 160
  @height 90

  # The flower beds: their middles, their radius and their flowers.
  @beds [{36.0, 25.0}, {80.0, 17.0}, {124.0, 25.0}, {36.0, 65.0}, {80.0, 73.0}, {124.0, 65.0}]
  @bed_radius 7.0
  @flowers 12

  # The size of a shower (its radius) from a pinch, and a large shower.
  @smallest 5.0
  @largest 14.0
  @storm 20.0

  # The water of the cloud: the most, the water that comes back in a
  # second, and the large showers of a game.
  @water 100.0
  @refill 9.0
  @storms 3

  # The most locusts in the garden at one time: a swarm comes only when
  # the garden has room for it.
  @most 50

  # The points: a washed locust, a locust of a chain (washed by another
  # shower than the shower that scared it), and each bed in bloom at the
  # end of a wave.
  @washed 10
  @chain 20
  @bloom 100
  # The flowers that a bed in bloom grows again after a wave.
  @regrow 3

  @doc "The box of the world."
  def box, do: {@width, @height}

  @doc "The middles of the flower beds."
  def beds, do: @beds

  @doc "The radius of a flower bed."
  def bed_radius, do: @bed_radius

  @doc "The flowers of a bed at the start."
  def flowers, do: @flowers

  @doc "The smallest and the largest radius of a shower, and the radius of a large shower."
  def sizes, do: {@smallest, @largest, @storm}

  @doc "The most locusts in the garden at one time."
  def most, do: @most

  @doc "The time now, in milliseconds."
  def now, do: System.monotonic_time(:millisecond)

  @doc """
  The waves of the game: the swarms of a wave (`swarms`), the locusts of
  a swarm (`size`), the milliseconds between two swarms (`every`), and
  the speed of a locust that drifts (`speed`).
  """
  def waves do
    [
      %{swarms: 2, size: 7, every: 7000, speed: 9.0},
      %{swarms: 3, size: 7, every: 6500, speed: 9.5},
      %{swarms: 3, size: 9, every: 6000, speed: 10.0},
      %{swarms: 4, size: 9, every: 5500, speed: 10.5},
      %{swarms: 4, size: 11, every: 5000, speed: 11.0},
      %{swarms: 5, size: 12, every: 4500, speed: 11.5}
    ]
  end

  @doc """
  The seconds that a shower of a radius takes to grow to its full size:
  a larger shower grows slower, so the locusts near its edge have time to
  fly out of it. A large shower grows in 1 second.
  """
  def grow(radius) when radius >= @storm, do: 1.0
  def grow(radius), do: 0.08 * radius

  @doc "The water that a shower of a radius takes: about its area."
  def cost(radius), do: 4.0 + radius * radius / 8

  @doc "A radius of a shower in the limits of a pinch."
  def size(radius), do: min(max(radius * 1.0, @smallest), @largest)

  @doc "True for the group of a locust of a swarm."
  def swarm?({:swarm, _n}), do: true
  def swarm?(_group), do: false

  @doc "True for a point out of the garden, more than `margin` past its side."
  def out?({x, y}, margin), do: x < -margin or x > @width + margin or y < -margin or y > @height + margin

  defp clamp(value, low, high), do: min(max(value * 1.0, low), high)

  @doc "A point in the garden, `margin` or more from its sides."
  def inside({x, y}, margin), do: {clamp(x, margin, @width - margin), clamp(y, margin, @height - margin)}

  @doc "A vector with a length of `most` or less."
  def limit(vector, most) do
    case :boids_vec.norm(vector) do
      size when size > most -> :boids_vec.scale(vector, most / size)
      _ -> vector
    end
  end

  defmodule Cloud do
    @moduledoc """
    The rain cloud of the person: a trackball. Its force is a rule of its
    own (`steer/3`): the velocity that `handle_decide/2` wants for this
    step. That velocity comes from the input of the person:

    - `{roll, N, Vector}`: a drag of a finger, from the start of the drag
      number N. The ball rolls with the finger: the cloud goes to the
      point where it was at the start of the drag, plus the drag times
      the gain. A finger that stops holds the ball, and the cloud stops.
    - `{fling, Velocity}`: a flick. The ball spins with the speed of the
      flick, and slows down: the cloud glides on (inertia).
    - `{push, Vector}`: the arrows or the left stick of a controller
      (from -1 to 1). They push the cloud, and it glides on when they go
      up.
    - `{place, Point}`: the mouse. The cloud goes to the point as a mass
      on a spring: it comes with inertia, and goes past the point a
      little.

    The cloud bounces on the hedge at the sides of the garden.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.BloomGuard, as: Game

    # The fastest cloud, and the friction of the ball: the speed becomes
    # 1/e of its value in 1 / @friction seconds.
    @top 100.0
    @friction 1.1
    # The gain of a drag, and of a flick (in units of the world for one
    # unit of the flick).
    @roll 1.5
    @fling 0.35
    # The push of the keys and of a stick (units in a second, each second),
    # and its fastest cloud.
    @push 110.0
    @push_top 45.0
    # The spring to the mouse, and its damping.
    @spring 10.0
    @damping 4.4
    # The cloud keeps this far from a side, and keeps this part of its
    # speed after a bounce.
    @edge 3.0
    @bounce 0.6

    @doc "The fastest cloud, the friction of the ball, and the gains of a drag and of a flick."
    def physics, do: %{top: @top, friction: @friction, roll: @roll, fling: @fling, push: @push, push_top: @push_top}

    @impl true
    def init(args) do
      {width, height} = Game.box()

      {:ok,
       %{
         id: :cloud,
         pos: Map.get(args, :pos, {width / 2, height / 2}),
         vel: {0.0, 0.0},
         group: :cloud,
         perception: 1.0,
         max_speed: @top,
         max_force: 1.0e6,
         rules: [{&Cloud.steer/3, 1.0}],
         state: %{want: {0.0, 0.0}, push: {0.0, 0.0}, place: nil, grip: nil}
       }}
    end

    @doc """
    The force of the cloud, a rule that is a function: to the velocity
    that it wants, in one step.
    """
    def steer(%{vel: vel, state: %{want: want}}, _neighbors, seen) do
      case Map.get(seen, :dt, 0.0) do
        dt when dt > 0 -> :boids_vec.scale(:boids_vec.sub(want, vel), 1 / dt)
        _ -> {0.0, 0.0}
      end
    end

    @doc """
    The velocity that the cloud wants for a step of `dt` seconds, from
    its position, its velocity and the input of the person.
    """
    def want(pos, _vel, %{grip: %{to: to}}, dt), do: Game.limit(:boids_vec.scale(:boids_vec.sub(to, pos), 1 / dt), @top)

    def want(pos, vel, %{place: place}, dt) when place != nil do
      # A mass on a spring, with damping.
      pull = :boids_vec.sub(:boids_vec.scale(:boids_vec.sub(place, pos), @spring), :boids_vec.scale(vel, @damping))
      Game.limit(:boids_vec.add(vel, :boids_vec.scale(pull, dt)), @top)
    end

    def want(_pos, vel, %{push: push}, dt) do
      glide = :boids_vec.scale(vel, :math.exp(-@friction * dt))

      if push == {0.0, 0.0} do
        glide
      else
        Game.limit(:boids_vec.add(glide, :boids_vec.scale(push, @push * dt)), max(@push_top, :boids_vec.norm(glide)))
      end
    end

    @impl true
    def handle_decide(%{dt: dt}, %{pos: pos, vel: vel, state: state} = boid) when dt > 0,
      do: {:ok, %{boid | state: %{state | want: want(pos, vel, state, dt)}}}

    def handle_decide(_seen, boid), do: {:ok, boid}

    # Act: the cloud bounces on the hedge.
    @impl true
    def handle_act(%{pos: {x, y}, vel: {vx, vy}} = boid) do
      {width, height} = Game.box()
      {x, vx} = side(x, vx, @edge, width - @edge)
      {y, vy} = side(y, vy, @edge, height - @edge)
      {:ok, %{boid | pos: {x, y}, vel: {vx, vy}}}
    end

    defp side(p, v, low, _high) when p < low, do: {low, abs(v) * @bounce}
    defp side(p, v, _low, high) when p > high, do: {high, -abs(v) * @bounce}
    defp side(p, v, _low, _high), do: {p, v}

    @impl true
    # A new drag: the finger catches the ball, and the cloud rolls from here.
    def handle_cast({:roll, n, drag}, %{pos: pos, state: state} = boid) do
      from = if match?(%{n: ^n}, state.grip), do: state.grip.from, else: pos
      to = Game.inside(:boids_vec.add(from, :boids_vec.scale(drag, @roll)), @edge)
      {:noreply, %{boid | state: %{state | grip: %{n: n, from: from, to: to}, place: nil}}}
    end

    def handle_cast({:fling, velocity}, %{state: state} = boid) do
      vel = Game.limit(:boids_vec.scale(velocity, @fling), @top)
      {:noreply, %{boid | vel: vel, state: %{state | grip: nil, place: nil, want: vel}}}
    end

    def handle_cast({:push, push}, %{state: state} = boid) do
      if push == {0.0, 0.0},
        do: {:noreply, %{boid | state: %{state | push: push}}},
        else: {:noreply, %{boid | state: %{state | push: push, grip: nil, place: nil}}}
    end

    def handle_cast({:place, point}, %{state: state} = boid),
      do: {:noreply, %{boid | state: %{state | place: Game.inside(point, @edge), grip: nil}}}

    def handle_cast(_request, boid), do: {:noreply, boid}
  end

  defmodule Locust do
    @moduledoc """
    A locust of a swarm. Its group is its swarm (`{swarm, N}`), so
    `cohesion` sees only the locusts of its swarm. Its mode gives its
    rules (see `rules/2`):

    - `drift`: to its bed, with its swarm. On the bed its mode is `eat`
      (the same rules): after 2 seconds there it eats a flower (it tells
      the director `bite`), and then it is `fed`.
    - `flee`: a shower scared it (`{scare, Point, Radius, Shower}`). It
      flies away from the middle of the shower, for 1.3 seconds.
    - `gather`: the swarm gathers again (a strong `cohesion`), and comes
      back to its bed. After 1.8 seconds it drifts again.
    - `fed`: it ate. It flies away from its bed, out of the garden, and
      stops (its group is `fed`: no shower scares it).

    `{wash, Shower}`: a shower covers the locust fully. It tells the
    director, and stops: it left the garden for good. `{bed, Index,
    Point}` gives it a new bed.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.BloomGuard, as: Game

    @flee_speed 10.0
    # The largest force of a locust that drifts, and of a locust that
    # flies away from a shower.
    @force 40.0
    @flee_force 18.0
    @gather_speed 8.0
    # A locust sees 10 units, and 20 while its swarm gathers again.
    @sight 10.0
    @gather_sight 20.0
    @fed_speed 9.0
    # The seconds of a flight from a shower, of a gathering, and on a bed
    # for one flower.
    @flight 1.3
    @gathering 1.8
    @bite 2.0

    @doc "The seconds of a flight from a shower, of a gathering, and on a bed for one flower."
    def times, do: %{flight: @flight, gathering: @gathering, bite: @bite}

    @doc """
    The rules of a locust in a mode, with their weights (`combine =>
    sum`). The argument is the middle of its bed (`drift`, `eat`,
    `gather`, `fed`), or the middle and the radius of the shower that
    scared it (`flee`).
    """
    def rules(mode, bed) when mode in [:drift, :eat] do
      [
        {:arrive, 2.5, %{target: bed, slow_radius: 6.0}},
        {:cohesion, 0.8, %{radius: 10.0}},
        {:separation, 1.6, %{radius: 2.6}},
        {:wander, 1.2, %{radius: 2.0, jitter: 3.0}}
      ]
    end

    def rules(:flee, {point, radius}) do
      [
        {:flee, 4.0, %{target: point, radius: radius + 14.0}},
        {:separation, 1.5, %{radius: 2.6}},
        {:cohesion, 0.5, %{radius: 10.0}}
      ]
    end

    def rules(:gather, bed) do
      [
        {:cohesion, 1.2, %{radius: 20.0}},
        {:arrive, 0.6, %{target: bed, slow_radius: 6.0}},
        {:separation, 2.5, %{radius: 2.6}},
        {:wander, 0.4}
      ]
    end

    def rules(:fed, bed), do: [{:flee, 2.0, %{target: bed}}, {:separation, 1.0, %{radius: 2.6}}, {:wander, 0.5}]

    @impl true
    def init(%{id: id, pos: pos, swarm: swarm, bed: {index, point}, speed: speed, director: director} = args) do
      state = %{
        swarm: swarm,
        bed: index,
        point: point,
        speed: speed,
        director: director,
        since: 0.0,
        at_bed: 0.0,
        hunger: Map.get(args, :hunger, 1),
        scare: nil,
        by: []
      }

      {:ok,
       %{
         id: id,
         pos: pos,
         vel: Map.get(args, :vel, {0.0, 0.0}),
         group: {:swarm, swarm},
         perception: @sight,
         search: 2,
         max_speed: speed,
         max_force: @force,
         rules: rules(:drift, point),
         data: %{mode: :drift, face: 0.0},
         state: state
       }}
    end

    @impl true
    def handle_decide(%{dt: dt}, %{data: %{mode: mode}, state: state} = boid) do
      {:ok, decide(mode, %{boid | state: %{state | since: state.since + dt}}, dt)}
    end

    defp decide(:flee, %{state: %{since: since}} = boid, _dt) when since >= @flight, do: switch(boid, :gather)
    defp decide(:gather, %{state: %{since: since}} = boid, _dt) when since >= @gathering, do: switch(boid, :drift)

    # A locust on its bed eats; off its bed, it drifts.
    defp decide(mode, %{pos: pos, data: data, state: state} = boid, dt) when mode in [:drift, :eat] do
      if :boids_vec.dist(pos, state.point) <= Game.bed_radius(),
        do: eat(boid, state.at_bed + dt),
        else: %{boid | data: %{data | mode: :drift}, state: %{state | at_bed: 0.0}}
    end

    defp decide(_mode, boid, _dt), do: boid

    # Act: the direction for the page, and the end of a fed locust out of
    # the garden.
    @impl true
    def handle_act(%{pos: pos, vel: {vx, vy}, data: data, state: state} = boid) do
      data = if vx * vx + vy * vy > 0.25, do: %{data | face: Float.round(:math.atan2(vy, vx), 2)}, else: data
      boid = %{boid | data: data}

      if data.mode == :fed and (Game.out?(pos, 3.0) or state.since > 15.0) do
        GenServer.cast(state.director, {:left, boid.id})
        {:stop, :normal, boid}
      else
        {:ok, boid}
      end
    end

    # A locust on its bed: it eats a flower after @bite seconds there.
    defp eat(%{data: data, state: state} = boid, at_bed) when at_bed >= @bite do
      GenServer.cast(state.director, {:bite, boid.id, state.bed, boid.pos})
      boid = %{boid | data: %{data | mode: :eat}, state: %{state | at_bed: 0.0, hunger: state.hunger - 1}}
      if boid.state.hunger <= 0, do: switch(boid, :fed), else: boid
    end

    defp eat(%{data: data, state: state} = boid, at_bed),
      do: %{boid | data: %{data | mode: :eat}, state: %{state | at_bed: at_bed}}

    @impl true
    # A shower scares the locust. It keeps the showers that scared it
    # since it drifted.
    def handle_cast({:scare, point, radius, by}, %{data: %{mode: mode}, state: state} = boid) when mode != :fed,
      do: {:noreply, switch(%{boid | state: %{state | scare: {point, radius}, by: [by | state.by]}}, :flee)}

    # A shower covers the locust: a chain when another shower scared it
    # before, and it is still away from its bed.
    def handle_cast({:wash, by}, %{id: id, pos: pos, data: %{mode: mode}, state: state} = boid) when mode != :fed do
      chain = mode in [:flee, :gather] and Enum.any?(state.by, &(&1 != by))
      GenServer.cast(state.director, {:washed, id, pos, chain})
      {:stop, :normal, boid}
    end

    # A new bed: a locust that flies away from a shower or that ate takes
    # it at its next mode.
    def handle_cast({:bed, index, point}, %{data: %{mode: mode}, state: state} = boid) do
      boid = %{boid | state: %{state | bed: index, point: point, at_bed: 0.0}}
      if mode in [:flee, :fed], do: {:noreply, boid}, else: {:noreply, switch(boid, mode)}
    end

    def handle_cast(:full, boid), do: {:noreply, switch(boid, :fed)}
    def handle_cast(_request, boid), do: {:noreply, boid}

    # A new mode: its rules, its speed, its group, and the time in the
    # mode from 0.
    defp switch(%{data: data, state: state} = boid, mode) do
      {argument, speed} =
        case mode do
          :flee -> {state.scare, @flee_speed}
          :gather -> {state.point, @gather_speed}
          :fed -> {state.point, @fed_speed}
          _ -> {state.point, state.speed}
        end

      group = if mode == :fed, do: :fed, else: {:swarm, state.swarm}
      force = if mode == :flee, do: @flee_force, else: @force
      sight = if mode == :gather, do: @gather_sight, else: @sight
      changes = %{rules: rules(mode, argument), max_speed: speed, max_force: force, group: group, perception: sight}
      boid = :boids_boid.update(boid, changes)
      by = if mode in [:flee, :gather], do: state.by, else: []
      %{boid | data: %{data | mode: mode}, state: %{state | since: 0.0, by: by}}
    end
  end

  defmodule Shower do
    @moduledoc """
    A shower of rain: a boid with no rule, which stays at its place. It
    grows in `grow` seconds to its radius, stays 1.4 seconds more, and
    stops. At its first step it scares the locusts of a swarm in its
    radius and 6 more: `{scare, Point, Radius, Id}`. From its full size,
    at each step, it washes each locust of a swarm that it covers fully:
    `{wash, Id}`. Its data is its radius now, and true from its full
    size, for the page.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.BloomGuard, as: Game

    # The seconds of a shower at its full size, the distance past its
    # radius where it scares the locusts, and the half size of a locust.
    @linger 1.4
    @scare 6.0
    @body 0.9

    @doc "The seconds of a shower at its full size, the distance past its radius of its scare, and the half size of a locust."
    def sizes, do: %{linger: @linger, scare: @scare, body: @body}

    @impl true
    def init(%{id: id, pos: pos, radius: radius} = args) do
      {:ok,
       %{
         id: id,
         pos: pos,
         vel: {0.0, 0.0},
         group: :rain,
         perception: radius + @scare + 2,
         max_speed: 0,
         rules: [],
         data: %{r: 0.0, full: false, storm: Map.get(args, :storm, false)},
         state: %{age: 0.0, radius: radius, grow: Map.get(args, :grow, Game.grow(radius)), scared: false}
       }}
    end

    @impl true
    def handle_decide(
          %{neighbors: neighbors, dt: dt, lookup: lookup},
          %{id: id, pos: pos, data: data, state: state} = boid
        ) do
      age = state.age + dt
      locusts = Enum.filter(neighbors, &Game.swarm?(&1.group))

      tell = fn neighbor, message ->
        with {:ok, %{pid: pid}} <- lookup.(neighbor.id), do: :gen_boid.cast(pid, message)
      end

      if not state.scared do
        for n <- locusts, n.dist <= state.radius + @scare, do: tell.(n, {:scare, pos, state.radius, id})
      end

      full = age >= state.grow

      if full do
        for n <- locusts, n.dist + @body <= state.radius, do: tell.(n, {:wash, id})
      end

      r = Float.round(state.radius * min(age / state.grow, 1.0), 1)
      boid = %{boid | data: %{data | r: r, full: full}, state: %{state | age: age, scared: true}}
      if age >= state.grow + @linger, do: {:stop, :normal, boid}, else: {:ok, boid}
    end
  end

  defmodule Director do
    @moduledoc """
    The process of the game: the waves and their swarms, the beds and
    their flowers, the water of the cloud, the large showers, and the
    score.

    - A wave sends its swarms one by one, from a side of the garden, each
      to a bed in bloom. A swarm comes only when the garden has room for
      its locusts (`BloomGuard.most/0`).
    - `bite`: a locust ate a flower of a bed. A bed with no flower is
      lost: the swarms of that bed go to the nearest bed in bloom. When no
      bed is in bloom, the game ends.
    - A tap makes a shower under the cloud, with the water of the cloud
      (`BloomGuard.cost/1`). The water comes back with the time. A tap of
      two fingers makes a large shower: 3 in a game.
    - A wave ends when all its swarms came and left the garden. Each bed
      in bloom gives points, and grows some flowers again. The game is won
      after the last wave.
    """
    use GenServer
    alias BoidsExamples.Games.BloomGuard, as: Game
    alias BoidsExamples.Games.BloomGuard.{Cloud, Locust, Shower}

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})

    # --- GenServer -------------------------------------------------------

    # The options are from a test: the waves, the first wave, the time of
    # the first swarm (`first`, nil for no swarm), the entry of the swarms
    # (`entry`, a point) and their bed (`bed`, an index), the flowers of
    # the beds (`flowers`), the water, the large showers, and the place of
    # the cloud (`pos`).
    @impl true
    def init({space, options}) do
      state = %{
        space: space,
        options: options,
        waves: Map.get(options, :waves, Game.waves()),
        number: 0,
        wave: nil,
        plan: 0,
        next: nil,
        swarms: %{},
        owner: %{},
        made: 0,
        count: 0,
        flowers: flowers(options),
        water: Map.get(options, :water, Game.water()),
        storms: Map.get(options, :storms, Game.storms()),
        size: 8.0,
        showers: 0,
        score: 0,
        best: 0,
        washed: 0,
        state: :play,
        events: [],
        seq: 0,
        last: Game.now()
      }

      # The director stops with the world.
      Process.monitor(space.owner)
      {:ok, _cloud} = :gen_boid.start(space, Cloud, Map.take(options, [:pos]))
      send(self(), :tick)
      {:ok, wave(state, Map.get(options, :wave, 1))}
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, show(state), state}

    @impl true
    def handle_cast({:bite, _id, index, _pos}, %{state: :play} = state) do
      case Enum.at(state.flowers, index) do
        left when left > 0 ->
          state = %{state | flowers: List.replace_at(state.flowers, index, left - 1)}
          {x, y} = Enum.at(Game.beds(), index)
          state = event(state, :bite, {x, y}, 0, left - 1)
          {:noreply, if(left == 1, do: lost(state, index), else: state)}

        _ ->
          {:noreply, state}
      end
    end

    def handle_cast({:washed, id, pos, chain}, state) do
      state = forget(state, id)

      if state.state == :play do
        points = if chain, do: Game.points(:chain), else: Game.points(:washed)
        score = state.score + points
        state = %{state | score: score, best: max(state.best, score), washed: state.washed + 1}
        {:noreply, event(state, :washed, pos, points, if(chain, do: 1, else: 0))}
      else
        {:noreply, state}
      end
    end

    def handle_cast({:left, id}, state), do: {:noreply, forget(state, id)}

    def handle_cast({:input, message}, state) when is_map(message) do
      {:noreply, Enum.reduce(~w(push to roll fling size rain storm go), state, &take(&2, &1, Map.get(message, &1)))}
    end

    def handle_cast(_message, state), do: {:noreply, state}

    @impl true
    def handle_info(:tick, state) do
      Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
      now = Game.now()
      dt = (now - state.last) / 1000
      water = min(state.water + Game.refill() * dt, Game.water())
      {:noreply, %{state | water: water, last: now} |> arrive(now) |> finish()}
    end

    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    # --- The input of the person -------------------------------------------

    # The names of the parts of a message. A part with another value
    # changes nothing: the director makes no atom from the input.
    defp take(state, "push", [x, y]) when is_number(x) and is_number(y),
      do: cloud(state, {:push, Game.limit({x * 1.0, y * 1.0}, 1.0)})

    defp take(state, "to", [x, y]) when is_number(x) and is_number(y), do: cloud(state, {:place, {x * 1.0, y * 1.0}})

    defp take(state, "roll", [x, y, n]) when is_number(x) and is_number(y) and is_integer(n),
      do: cloud(state, {:roll, n, Game.limit({x * 1.0, y * 1.0}, 400.0)})

    defp take(state, "fling", [x, y]) when is_number(x) and is_number(y),
      do: cloud(state, {:fling, Game.limit({x * 1.0, y * 1.0}, 2000.0)})

    defp take(state, "size", r) when is_number(r), do: %{state | size: Game.size(r)}
    defp take(%{state: :play} = state, "rain", true), do: shower(state, state.size, false)

    defp take(%{state: :play} = state, "rain", r) when is_number(r),
      do: shower(%{state | size: Game.size(r)}, Game.size(r), false)

    defp take(%{state: :play} = state, "storm", true), do: shower(state, elem(Game.sizes(), 2), true)
    defp take(%{state: :clear} = state, "go", true), do: wave(state, state.number + 1)
    defp take(%{state: done} = state, "go", true) when done in [:over, :won], do: again(state)
    defp take(state, _name, _value), do: state

    defp cloud(state, message) do
      with {:ok, %{pid: pid}} <- :boids.lookup(state.space, :cloud), do: :gen_boid.cast(pid, message)
      state
    end

    # A shower under the cloud: with the water of the cloud, or a large
    # shower of the game.
    defp shower(state, radius, storm) do
      case :boids.lookup(state.space, :cloud) do
        {:ok, %{pos: pos}} ->
          cond do
            storm and state.storms <= 0 ->
              event(state, :dry, pos, 0, 1)

            not storm and state.water < Game.cost(radius) ->
              event(state, :dry, pos, 0, 0)

            true ->
              id = {:shower, state.showers}
              {:ok, _} = :gen_boid.start(state.space, Shower, %{id: id, pos: pos, radius: radius, storm: storm})
              state = %{state | showers: state.showers + 1}

              state =
                if storm,
                  do: %{state | storms: state.storms - 1},
                  else: %{state | water: state.water - Game.cost(radius)}

              event(state, if(storm, do: :storm, else: :rain), pos, 0, radius)
          end

        _ ->
          state
      end
    end

    # --- The waves, the swarms and the beds --------------------------------

    # The flowers of each bed at the start: the option `flowers` of a test
    # is a number for each bed, or a list.
    defp flowers(%{flowers: list}) when is_list(list), do: list
    defp flowers(options), do: List.duplicate(Map.get(options, :flowers, Game.flowers()), length(Game.beds()))

    # Start a wave: its swarms come one by one.
    defp wave(state, number) do
      wave = Enum.at(state.waves, number - 1)
      first = Map.get(state.options, :first, 1000)

      %{
        state
        | number: number,
          wave: wave,
          plan: wave.swarms,
          next: if(first, do: Game.now() + first),
          washed: 0,
          state: :play
      }
    end

    # Play again: the first wave, the beds in bloom, all the water and the
    # large showers, and no points. The world keeps the cloud.
    defp again(state) do
      for %{id: id, group: group} <- :boids.snapshot(state.space, :local),
          group != :cloud,
          do: :boids.remove(state.space, id)

      state = %{
        state
        | swarms: %{},
          owner: %{},
          flowers: flowers(state.options),
          water: Game.water(),
          storms: Map.get(state.options, :storms, Game.storms()),
          score: 0
      }

      wave(state, 1)
    end

    # The next swarm of the wave comes, when the garden has room for it.
    defp arrive(%{state: :play, plan: plan, next: at} = state, now) when plan > 0 and is_integer(at) and now >= at do
      if map_size(state.owner) + state.wave.size <= Game.most(),
        do: %{swarm(state) | plan: plan - 1, next: now + state.wave.every},
        else: state
    end

    defp arrive(state, _now), do: state

    defp swarm(state) do
      n = state.made
      bed = Map.get(state.options, :bed) || Enum.random(blooming(state))
      point = Enum.at(Game.beds(), bed)
      entry = Map.get(state.options, :entry) || entry()
      toward = :boids_vec.scale(:boids_vec.normalize(:boids_vec.sub(point, entry)), state.wave.speed)

      ids =
        for k <- 1..state.wave.size do
          id = {:locust, state.count + k}
          angle = :rand.uniform() * 2 * :math.pi()
          far = 3.0 * :math.sqrt(:rand.uniform())
          pos = :boids_vec.add(entry, {far * :math.cos(angle), far * :math.sin(angle)})

          args = %{
            id: id,
            pos: pos,
            vel: toward,
            swarm: n,
            bed: {bed, point},
            speed: state.wave.speed,
            director: self()
          }

          {:ok, _pid} = :gen_boid.start(state.space, Locust, args)
          id
        end

      state = %{
        state
        | count: state.count + state.wave.size,
          made: n + 1,
          swarms: Map.put(state.swarms, n, %{bed: bed, ids: MapSet.new(ids)}),
          owner: Enum.reduce(ids, state.owner, &Map.put(&2, &1, n))
      }

      event(state, :swarm, Game.inside(entry, 2.0), 0, bed)
    end

    # A point out of a side of the garden, at random.
    defp entry do
      {width, height} = Game.box()

      case Enum.random([:left, :right, :bottom, :top]) do
        :left -> {-3.0, 12.0 + :rand.uniform() * (height - 24.0)}
        :right -> {width + 3.0, 12.0 + :rand.uniform() * (height - 24.0)}
        :bottom -> {16.0 + :rand.uniform() * (width - 32.0), -3.0}
        :top -> {16.0 + :rand.uniform() * (width - 32.0), height + 3.0}
      end
    end

    defp blooming(state), do: for({left, index} <- Enum.with_index(state.flowers), left > 0, do: index)

    # A locust left the garden: washed, or fed.
    defp forget(state, id) do
      case Map.pop(state.owner, id) do
        {nil, _owner} ->
          state

        {n, owner} ->
          swarm = state.swarms[n]
          ids = MapSet.delete(swarm.ids, id)

          swarms =
            if MapSet.size(ids) == 0,
              do: Map.delete(state.swarms, n),
              else: Map.put(state.swarms, n, %{swarm | ids: ids})

          %{state | owner: owner, swarms: swarms}
      end
    end

    # A bed lost its last flower. Its swarms go to the nearest bed in
    # bloom; with no bed in bloom, the game ends and the locusts leave.
    defp lost(state, index) do
      from = Enum.at(Game.beds(), index)
      state = event(state, :bare, from, 0, index)

      case blooming(state) do
        [] ->
          for {id, _n} <- state.owner, do: locust(state, id, :full)
          %{state | state: :over}

        beds ->
          next = Enum.min_by(beds, &:boids_vec.dist(from, Enum.at(Game.beds(), &1)))
          point = Enum.at(Game.beds(), next)

          swarms =
            Map.new(state.swarms, fn
              {n, %{bed: ^index, ids: ids} = swarm} ->
                for id <- ids, do: locust(state, id, {:bed, next, point})
                {n, %{swarm | bed: next}}

              other ->
                other
            end)

          %{state | swarms: swarms}
      end
    end

    defp locust(state, id, message) do
      with {:ok, %{pid: pid}} <- :boids.lookup(state.space, id), do: :gen_boid.cast(pid, message)
    end

    # A wave ends when all its swarms came and left the garden. Each bed
    # in bloom gives points, and grows flowers again.
    defp finish(%{state: :play, plan: 0, swarms: swarms} = state) when map_size(swarms) == 0 do
      blooming = blooming(state)
      points = Game.points(:bloom) * length(blooming)
      score = state.score + points
      last = state.number >= length(state.waves)

      flowers =
        Enum.map(state.flowers, fn
          0 -> 0
          left -> min(left + Game.regrow(), Game.flowers())
        end)

      state = %{
        state
        | score: score,
          best: max(state.best, score),
          flowers: flowers,
          state: if(last, do: :won, else: :clear)
      }

      {width, height} = Game.box()
      event(state, :bloom, {width / 2, height / 2}, points, length(blooming))
    end

    defp finish(state), do: state

    # --- The page ----------------------------------------------------------

    # The last events, for the effects of the page: a swarm that comes (with
    # its bed), a shower and a large shower (with the radius), a tap with no
    # water (1 for no large shower), a washed locust (with its points, and
    # 1 for a chain), a bite (with the flowers left), a bed lost, and the
    # points of the beds in bloom at the end of a wave. Each one has a
    # number, so the page draws it one time.
    defp event(state, kind, {x, y}, points, extra) do
      seq = state.seq + 1
      item = [seq, kind, Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), points, extra]
      %{state | seq: seq, events: Enum.take([item | state.events], 10)}
    end

    defp show(state) do
      blooming = length(blooming(state))
      beds = length(Game.beds())

      %{
        r: [
          ["Score", state.score],
          ["Wave", "#{state.number} of #{length(state.waves)}"],
          ["Beds", "#{blooming} of #{beds}"],
          ["Rain", "#{round(state.water)}%"],
          ["Large", state.storms]
        ],
        x: %{
          state: state.state,
          wave: state.number,
          waves: length(state.waves),
          score: state.score,
          best: state.best,
          flowers: state.flowers,
          blooming: blooming,
          water: round(state.water),
          storms: state.storms,
          size: state.size,
          cost: round(Game.cost(state.size)),
          coming: state.plan,
          locusts: map_size(state.owner),
          washed: state.washed,
          events: state.events
        }
      }
    end
  end

  @doc "The points of a washed locust (`washed`), of a chain (`chain`), and of a bed in bloom at the end of a wave (`bloom`)."
  def points(:washed), do: @washed
  def points(:chain), do: @chain
  def points(:bloom), do: @bloom

  @doc "The water of the cloud: the most."
  def water, do: @water

  @doc "The water that comes back in a second."
  def refill, do: @refill

  @doc "The large showers of a game."
  def storms, do: @storms

  @doc "The flowers that a bed in bloom grows again after a wave."
  def regrow, do: @regrow

  # --- The scene ---------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director (see Director.init/1).
  @impl true
  def start(options) do
    {:ok, world} =
      :boids.start_world(
        bounds: {{0, 0}, {@width, @height}},
        wrap: false,
        cell_size: 12,
        defaults: %{tick: BoidsExamples.Scene.tick()}
      )

    space = :boids.space(world)
    {:ok, director} = Director.start_link(space, options || %{})
    {:ok, %{space: space, director: director}}
  end

  @impl true
  def kinds(_scene) do
    [
      # The page draws the cloud, the showers and the locusts (the option
      # shapes of Boids.scene).
      %{name: "cloud", shape: "raincloud", color: "wool", size: 6.0},
      %{name: "shower", shape: "shower", color: "cool", size: 1.0},
      %{name: "downpour", shape: "shower", color: "cool", size: 1.0},
      %{name: "locust", shape: "locust", color: "leaf", size: 1.5},
      %{name: "eating", shape: "locust", color: "gold", size: 1.5},
      %{name: "scared", shape: "locust", color: "warm", size: 1.5},
      %{name: "fed", shape: "locust", color: "rock", size: 1.5}
    ]
  end

  @impl true
  def header(_scene) do
    %{
      beds: for({x, y} <- @beds, do: [x, y, @bed_radius]),
      flowers: @flowers,
      sizes: [@smallest, @largest, @storm],
      bloom: @bloom
    }
  end

  # The size of a shower is its radius now; a large shower has its radius
  # as a negative number. The size of a locust is the number of its swarm.
  @impl true
  def look(_scene, %{group: :cloud}), do: {0, 0.0, 0}

  def look(_scene, %{group: :rain, data: %{r: r, full: full, storm: storm}}),
    do: {if(full, do: 2, else: 1), 0.0, if(storm, do: -r, else: r)}

  def look(_scene, %{group: :fed, data: %{face: face}}), do: {6, face, 0}

  def look(_scene, %{group: {:swarm, n}, data: %{mode: mode, face: face}}) do
    kind = %{drift: 3, gather: 3, eat: 4, flee: 5}[mode]
    {kind, face, rem(n, 10)}
  end

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
