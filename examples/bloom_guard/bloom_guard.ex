defmodule BoidsExamples.Games.BloomGuard do
  @moduledoc """
  Bloom Guard: an arcade game with a trackball, in a garden. Swarms of
  locusts dive from the sky at the flower beds and the rain barrels on
  the ground. The person moves a rain cloud over the garden, and drops
  showers in the way of the swarms.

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
  - `Locust`: a locust of a swarm. Its mode gives its rules: it dives at
    a bed or a barrel (`seek`, `cohesion` with its swarm, `separation`),
    flies away from a shower (`flee`), forms the swarm again (`cohesion`
    and `arrive`) and dives again. A swarm that reaches its bed or its
    barrel eats there, and flies away.
  - `Shower`: a shower of rain. It stays at its place and grows. At its
    start it scares the locusts near it (`{scare, Point}`); from its full
    size it washes each locust that it covers fully, and that locust
    leaves the garden for good.

  The `Director` is the process of the game: the waves, the swarms, the
  beds and the barrels, the water of the cloud, the large showers and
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
        "Swarms of locusts dive from the sky at the flower beds of a garden. Flick the field as a trackball: the rain cloud glides on and slows down. Tap for a shower under the cloud, and pinch to set its size. A shower scatters a swarm, and the locusts that it covers leave for good. Guard the rain barrels too: they fill the cloud.",
      shows:
        "seek a bed or a barrel, cohesion and separation that keep a swarm together in a dive, flee from a shower, and a swarm that forms again with cohesion and arrive and dives again. The rain cloud has a rule of its own: a trackball with inertia.",
      icon:
        ~S(<rect class="fill-fur" x="6" y="50" width="16" height="6" rx="1"/><circle class="fill-warm" cx="10" cy="46" r="2.6"/><circle class="fill-gold" cx="17" cy="45" r="2.6"/><rect class="fill-fur" x="42" y="42" width="10" height="14" rx="3"/><path d="M42 47 H52 M42 52 H52" stroke="currentColor" stroke-width="1.2" opacity="0.5"/><path d="M17 33 L19 25 M24 35 L28 27 M31 37 L35 29" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" opacity="0.45"/><path class="fill-cool" d="M10 20 Q10 12 18 12 Q20 5 29 6 Q37 4 40 12 Q48 12 47 20 Z"/><path class="fill-ink" d="M40 26 L48 22 L46 27 L50 30 L44 30 Z"/><path class="fill-ink" d="M50 34 L57 30 L55 35 L59 37 L53 38 Z"/>),
      order: 220
    }
  end

  @width 160
  @height 90

  # The ground: 5 flower beds and 2 rain barrels in one row, at the
  # bottom of the field, with the barrels between the beds. Each one is a
  # box on the ground: the middle of its width, and its half width and its
  # height (`bounds/1`).
  @beds [12.0, 34.0, 80.0, 126.0, 148.0]
  @barrels [57.0, 103.0]
  @bed {8.0, 6.0}
  @barrel {4.0, 8.0}
  # The flowers of a bed, for the page.
  @flowers 7

  # The size of a shower (its radius) from a pinch, and a large shower.
  @smallest 5.0
  @largest 14.0
  @storm 20.0

  # The water of the cloud: the most, the water that comes back in a
  # second from the 2 barrels (each barrel that stands gives half), and
  # the large showers of a game.
  @water 100.0
  @refill 12.0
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

  @doc "The box of the world."
  def box, do: {@width, @height}

  @doc "The middles of the flower beds, on the ground."
  def beds, do: @beds

  @doc "The middles of the rain barrels, on the ground."
  def barrels, do: @barrels

  @doc "The smallest and the largest radius of a shower, and the radius of a large shower."
  def sizes, do: {@smallest, @largest, @storm}

  @doc "The most locusts in the garden at one time."
  def most, do: @most

  @doc "The time now, in milliseconds."
  def now, do: System.monotonic_time(:millisecond)

  @doc """
  The waves of the game: the swarms of a wave (`swarms`), the locusts of
  a swarm (`size`), the milliseconds between two swarms (`every`), and
  the speed of a locust that dives (`speed`). Each wave is faster: a
  swarm of the first wave comes down from the top of the field in about
  7 seconds, and a swarm of the last wave in about 3 seconds.
  """
  def waves do
    [
      %{swarms: 4, size: 6, every: 5000, speed: 17.0},
      %{swarms: 5, size: 6, every: 4200, speed: 20.5},
      %{swarms: 6, size: 7, every: 3600, speed: 24.5},
      %{swarms: 7, size: 7, every: 3100, speed: 29.5},
      %{swarms: 8, size: 8, every: 2700, speed: 35.5},
      %{swarms: 9, size: 8, every: 2400, speed: 43.0}
    ]
  end

  @doc """
  The beds and the barrels: `{bed, I}` and `{barrel, I}`, from the left
  of the ground to the right.
  """
  def targets do
    row =
      for({x, i} <- Enum.with_index(@beds), do: {x, {:bed, i}}) ++
        for({x, i} <- Enum.with_index(@barrels), do: {x, {:barrel, i}})

    row |> Enum.sort() |> Enum.map(&elem(&1, 1))
  end

  @doc "The point that a swarm dives at: the middle of a bed or a barrel, on the ground."
  def point({:bed, i}), do: {Enum.at(@beds, i), 2.0}
  def point({:barrel, i}), do: {Enum.at(@barrels, i), 2.0}

  @doc "The half width and the height of a bed or a barrel."
  def bounds({:bed, _i}), do: @bed
  def bounds({:barrel, _i}), do: @barrel

  @doc "True for a point in the box of a bed or a barrel (or 0.5 from it): a locust there reaches it."
  def reach?({x, y}, target) do
    {middle, _} = point(target)
    {half, high} = bounds(target)
    abs(x - middle) <= half + 0.5 and y <= high + 0.5
  end

  @doc """
  The seconds that a shower of a radius takes to grow to its full size:
  a larger shower grows slower, so the locusts near its edge have time to
  fly out of it. A large shower grows in 0.6 second: it also washes a
  fast swarm in its middle.
  """
  def grow(radius) when radius >= @storm, do: 0.6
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
      on a spring: it comes with inertia, in less than a second, and
      stops at the point.

    The cloud bounces on the sides of the field.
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
    @spring 20.0
    @damping 7.0
    # The cloud keeps this far from a side, and keeps this part of its
    # speed after a bounce.
    @edge 3.0
    @bounce 0.6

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

    # Act: the cloud bounces on the sides of the field.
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
    `cohesion` sees only the locusts of its swarm. Its target is a bed or
    a barrel (`{bed, I}` or `{barrel, I}`). Its mode gives its rules (see
    `rules/2`):

    - `dive`: to its target, fast, with its swarm.
    - `flee`: a shower scared it (`{scare, Point, Radius, Shower}`). It
      flies away from the middle of the shower, for 1 second.
    - `gather`: the swarm forms again (`cohesion`, and it sees farther),
      and comes to its target slowly. After 1.5 seconds it dives again.
    - `leave`: its swarm reached its target and ate there, or the rain
      washed most of its swarm. It flies away from the target, out of
      the garden, and stops (its group is `away`: no shower scares it).

    A locust that reaches its target tells the director (`{reach, Id,
    Target}`), and leaves. `{wash, Shower}`: a shower covers the locust
    fully. It tells the director, and stops: it left the garden for good.
    `{target, Target, Point}` gives it a new target, and `leave` tells it
    to leave.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.BloomGuard, as: Game

    # A locust sees 10 units, and 20 while its swarm forms again.
    @sight 10.0
    @gather_sight 20.0
    # The largest force of a locust, for each unit of its speed: in a
    # flight from a shower, the force is smaller, so a locust near the
    # middle of a shower does not fly out of it in time.
    @force 4.0
    @flee_force 1.8
    # The seconds of a flight from a shower, and of a gathering.
    @flight 1.0
    @gathering 1.5
    # The ground: a locust does not go lower.
    @floor 0.5

    @doc """
    The rules of a locust in a mode, with their weights (`combine =>
    sum`). The argument is the point of its target (`dive`, `gather`,
    `leave`), or the middle and the radius of the shower that scared it
    (`flee`).
    """
    def rules(:dive, point) do
      [
        {:seek, 3.0, %{target: point}},
        {:cohesion, 0.8, %{radius: 10.0}},
        {:separation, 1.6, %{radius: 2.6}}
      ]
    end

    def rules(:flee, {point, radius}) do
      [
        {:flee, 4.0, %{target: point, radius: radius + 14.0}},
        {:separation, 1.5, %{radius: 2.6}},
        {:cohesion, 0.5, %{radius: 10.0}}
      ]
    end

    def rules(:gather, point) do
      [
        {:cohesion, 1.2, %{radius: 20.0}},
        {:arrive, 0.6, %{target: point, slow_radius: 6.0}},
        {:separation, 2.5, %{radius: 2.6}}
      ]
    end

    def rules(:leave, point), do: [{:flee, 2.0, %{target: point}}, {:separation, 1.0, %{radius: 2.6}}]

    @doc """
    The speed of a locust in a mode, from the speed of the dive of its
    wave: a swarm of a fast wave also flies away fast.
    """
    def speed(:dive, speed), do: speed
    def speed(:flee, speed), do: 4.0 + 0.6 * speed
    def speed(:gather, speed), do: max(8.0, 0.4 * speed)
    def speed(:leave, speed), do: max(12.0, 0.8 * speed)

    @impl true
    def init(%{id: id, pos: pos, swarm: swarm, target: {target, point}, speed: speed, director: director} = args) do
      state = %{
        swarm: swarm,
        target: target,
        point: point,
        speed: speed,
        director: director,
        since: 0.0,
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
         max_force: @force * speed,
         rules: rules(:dive, point),
         data: %{mode: :dive, face: 0.0},
         state: state
       }}
    end

    @impl true
    def handle_decide(%{dt: dt}, %{pos: pos, data: %{mode: mode}, state: state} = boid) do
      boid = %{boid | state: %{state | since: state.since + dt}}

      if mode != :leave and Game.reach?(pos, state.target) do
        GenServer.cast(state.director, {:reach, boid.id, state.target})
        {:ok, switch(boid, :leave)}
      else
        {:ok, decide(mode, boid)}
      end
    end

    defp decide(:flee, %{state: %{since: since}} = boid) when since >= @flight, do: switch(boid, :gather)
    defp decide(:gather, %{state: %{since: since}} = boid) when since >= @gathering, do: switch(boid, :dive)
    defp decide(_mode, boid), do: boid

    # Act: the direction for the page, the ground, and the end of a locust
    # that leaves, out of the garden.
    @impl true
    def handle_act(%{pos: {x, y}, vel: {vx, vy}, data: data, state: state} = boid) do
      data = if vx * vx + vy * vy > 0.25, do: %{data | face: Float.round(:math.atan2(vy, vx), 2)}, else: data
      boid = if y < @floor, do: %{boid | pos: {x, @floor}, vel: {vx, abs(vy) * 0.3}}, else: boid
      boid = %{boid | data: data}

      if data.mode == :leave and (Game.out?(boid.pos, 3.0) or state.since > 15.0) do
        GenServer.cast(state.director, {:left, boid.id})
        {:stop, :normal, boid}
      else
        {:ok, boid}
      end
    end

    @impl true
    # A shower scares the locust. It keeps the showers that scared it
    # since it dived.
    def handle_cast({:scare, point, radius, by}, %{data: %{mode: mode}, state: state} = boid) when mode != :leave,
      do: {:noreply, switch(%{boid | state: %{state | scare: {point, radius}, by: [by | state.by]}}, :flee)}

    # A shower covers the locust: a chain when another shower scared it
    # before, and it did not dive again.
    def handle_cast({:wash, by}, %{id: id, pos: pos, data: %{mode: mode}, state: state} = boid) when mode != :leave do
      chain = mode in [:flee, :gather] and Enum.any?(state.by, &(&1 != by))
      GenServer.cast(state.director, {:washed, id, pos, chain})
      {:stop, :normal, boid}
    end

    # A new target: a locust that flies away from a shower takes it at
    # its next mode.
    def handle_cast({:target, target, point}, %{data: %{mode: mode}, state: state} = boid) when mode != :leave do
      boid = %{boid | state: %{state | target: target, point: point}}
      if mode == :flee, do: {:noreply, boid}, else: {:noreply, switch(boid, mode)}
    end

    # Its swarm ate, or lost most of its locusts: it flies away.
    def handle_cast(:leave, %{data: %{mode: mode}} = boid) when mode != :leave, do: {:noreply, switch(boid, :leave)}
    def handle_cast(_request, boid), do: {:noreply, boid}

    # A new mode: its rules, its speed, its group, and the time in the
    # mode from 0.
    defp switch(%{data: data, state: state} = boid, mode) do
      argument = if mode == :flee, do: state.scare, else: state.point
      speed = speed(mode, state.speed)
      group = if mode == :leave, do: :away, else: {:swarm, state.swarm}
      force = if mode == :flee, do: @flee_force * speed, else: @force * speed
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
    the barrels, the water of the cloud, the large showers, and the
    score.

    - A wave sends its swarms one by one, from the top of the field, each
      to a bed or a barrel that stands. A swarm comes only when the garden
      has room for its locusts (`BloomGuard.most/0`).
    - `reach`: a locust reached its target. The swarm eats there, and all
      its locusts leave. A bed that a swarm reaches is lost at once,
      for all the game. A barrel that a swarm reaches is empty until the
      next wave. The swarms to that target go to the nearest bed or barrel
      that stands. When no bed is in bloom, the game ends.
    - `washed`: a shower washed a locust. A swarm that keeps a third of
      its locusts or less gives up, and its last locusts leave.
    - A tap makes a shower under the cloud, with the water of the cloud
      (`BloomGuard.cost/1`). The water comes back only from the barrels
      that stand. A tap of two fingers makes a large shower: 3 in a game.
    - A wave ends when all its swarms came and left the garden. Each bed
      in bloom gives points. The next wave starts with all the barrels
      full. The game is won after the last wave.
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
    # (`entry`, a point) and their target (`target`), the beds and the
    # barrels that stand at the start (`beds`, `barrels`: lists of true
    # and false), the water, the large showers, and the place of the
    # cloud (`pos`).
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
        beds: beds(options),
        barrels: [],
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
      state = wave(state, Map.get(options, :wave, 1))
      {:ok, %{state | barrels: Map.get(options, :barrels, state.barrels)}}
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, show(state), state}

    @impl true
    def handle_cast({:reach, id, target}, %{state: :play} = state) do
      state =
        case Map.get(state.owner, id) do
          nil -> state
          n -> leave(state, n)
        end

      {:noreply, if(target in standing(state), do: lose(state, target), else: state)}
    end

    def handle_cast({:washed, id, pos, chain}, state) do
      state = state |> forget(id) |> remnant(Map.get(state.owner, id))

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
      water = min(state.water + refill(state) * dt, Game.water())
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

    # The water that comes back in a second: half of the refill from each
    # barrel that stands.
    defp refill(state), do: Game.refill() * Enum.count(state.barrels, & &1) / length(Game.barrels())

    # --- The waves, the swarms, the beds and the barrels -------------------

    # The beds in bloom at the start of a game: all of them, or the option
    # `beds` of a test.
    defp beds(options), do: Map.get(options, :beds, List.duplicate(true, length(Game.beds())))

    # Start a wave: its swarms come one by one, and the barrels are full
    # again.
    defp wave(state, number) do
      wave = Enum.at(state.waves, number - 1)
      first = Map.get(state.options, :first, 1000)

      %{
        state
        | number: number,
          wave: wave,
          plan: wave.swarms,
          next: if(first, do: Game.now() + first),
          barrels: List.duplicate(true, length(Game.barrels())),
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
          beds: beds(state.options),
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
      target = Map.get(state.options, :target) || Enum.random(standing(state))
      point = Game.point(target)
      entry = Map.get(state.options, :entry) || entry(point)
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
            target: {target, point},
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
          swarms: Map.put(state.swarms, n, %{target: target, ids: MapSet.new(ids), size: state.wave.size}),
          owner: Enum.reduce(ids, state.owner, &Map.put(&2, &1, n))
      }

      event(state, :swarm, Game.inside(entry, 2.0), 0, 0)
    end

    # A point over the top of the garden, at random, at most 50 units to a
    # side of the target: a swarm dives straight or at a slope.
    defp entry({x, _y}) do
      {width, height} = Game.box()
      {min(max(x + (2 * :rand.uniform() - 1) * 50, 8.0), width - 8.0), height + 3.0}
    end

    # The beds and the barrels that stand.
    defp standing(state) do
      Enum.filter(Game.targets(), fn
        {:bed, i} -> Enum.at(state.beds, i)
        {:barrel, i} -> Enum.at(state.barrels, i)
      end)
    end

    defp blooming(state), do: Enum.count(state.beds, & &1)

    # A locust left the garden: washed, or away.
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

    # A swarm reached its target and ate there, or lost most of its
    # locusts: all its locusts leave. It has no target now.
    defp leave(state, n) do
      case state.swarms[n] do
        %{target: target, ids: ids} = swarm when target != nil ->
          for id <- ids, do: locust(state, id, :leave)
          %{state | swarms: Map.put(state.swarms, n, %{swarm | target: nil})}

        _ ->
          state
      end
    end

    # A swarm that the rain washed down to a third of its locusts or less
    # gives up: its last locusts leave.
    defp remnant(state, n) do
      case state.swarms[n] do
        %{ids: ids, size: size} -> if MapSet.size(ids) * 3 <= size, do: leave(state, n), else: state
        nil -> state
      end
    end

    # A swarm reached a bed or a barrel that stood. The swarms to it go to
    # the nearest bed or barrel that stands; with no bed in bloom, the
    # game ends and the locusts leave.
    defp lose(state, {kind, i} = target) do
      {x, _} = Game.point(target)
      {_half, high} = Game.bounds(target)

      state =
        case kind do
          :bed -> event(%{state | beds: List.replace_at(state.beds, i, false)}, :bare, {x, high}, 0, i)
          :barrel -> event(%{state | barrels: List.replace_at(state.barrels, i, false)}, :spill, {x, high}, 0, i)
        end

      if blooming(state) == 0 do
        for {id, _n} <- state.owner, do: locust(state, id, :leave)
        %{state | state: :over}
      else
        from = Game.point(target)
        next = Enum.min_by(standing(state), &:boids_vec.dist(from, Game.point(&1)))
        point = Game.point(next)

        swarms =
          Map.new(state.swarms, fn
            {n, %{target: ^target, ids: ids} = swarm} ->
              for id <- ids, do: locust(state, id, {:target, next, point})
              {n, %{swarm | target: next}}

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
    # in bloom gives points.
    defp finish(%{state: :play, plan: 0, swarms: swarms} = state) when map_size(swarms) == 0 do
      blooming = blooming(state)
      points = Game.points(:bloom) * blooming
      score = state.score + points
      last = state.number >= length(state.waves)
      state = %{state | score: score, best: max(state.best, score), state: if(last, do: :won, else: :clear)}
      {width, height} = Game.box()
      event(state, :bloom, {width / 2, height / 2}, points, blooming)
    end

    defp finish(state), do: state

    # --- The page ----------------------------------------------------------

    # The last events, for the effects of the page: a swarm that comes, a
    # shower and a large shower (with the radius), a tap with no water (1
    # for no large shower), a washed locust (with its points, and 1 for a
    # chain), a bed lost and a barrel lost (with its number), and the
    # points of the beds in bloom at the end of a wave. Each one has a
    # number, so the page draws it one time.
    defp event(state, kind, {x, y}, points, extra) do
      seq = state.seq + 1
      item = [seq, kind, Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), points, extra]
      %{state | seq: seq, events: Enum.take([item | state.events], 10)}
    end

    defp show(state) do
      blooming = blooming(state)
      barrels = Enum.count(state.barrels, & &1)

      %{
        r: [
          ["Score", state.score],
          ["Wave", "#{state.number} of #{length(state.waves)}"],
          ["Beds", "#{blooming} of #{length(state.beds)}"],
          ["Barrels", "#{barrels} of #{length(state.barrels)}"],
          ["Rain", "#{round(state.water)}%"],
          ["Large", state.storms]
        ],
        x: %{
          state: state.state,
          wave: state.number,
          waves: length(state.waves),
          score: state.score,
          best: state.best,
          beds: state.beds,
          barrels: state.barrels,
          blooming: blooming,
          water: round(state.water),
          refill: Float.round(refill(state), 1),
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

  @doc "The water that comes back in a second from the 2 barrels."
  def refill, do: @refill

  @doc "The large showers of a game."
  def storms, do: @storms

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
      %{name: "scared", shape: "locust", color: "warm", size: 1.5},
      %{name: "leaving", shape: "locust", color: "rock", size: 1.5}
    ]
  end

  # The ground for the page: each bed and each barrel as [x, half width,
  # height].
  @impl true
  def header(_scene) do
    {bed_half, bed_high} = @bed
    {barrel_half, barrel_high} = @barrel

    %{
      beds: for(x <- @beds, do: [x, bed_half, bed_high]),
      barrels: for(x <- @barrels, do: [x, barrel_half, barrel_high]),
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

  def look(_scene, %{group: :away, data: %{face: face}}), do: {5, face, 0}

  def look(_scene, %{group: {:swarm, n}, data: %{mode: mode, face: face}}) do
    kind = if mode == :flee, do: 4, else: 3
    {kind, face, rem(n, 10)}
  end

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
