defmodule BoidsExamples.Games.FlockWall do
  @moduledoc """
  Flock Wall: a brick breaker where the wall is a flock. The person
  moves a paddle along the ground (the tilt of the phone, the mouse, the
  keys or the left stick of a controller), and bounces a ball at a wall
  of birds. A swipe on the field as the ball meets the paddle curves the
  ball.

  Each thing in the game is a boid: one process with the behavior
  `gen_boid`.

  - `Bird`: a bird of the wall. Its mode gives its rules:
    - `hold` and `back`: it holds its place in the wall (the rule
      `arrive`). The wall moves as one: the places move, and the target
      of `arrive` changes at each step;
    - `scatter`: the ball hit a bird near it. The bird flies away from
      the point of the hit and from the other birds (`flee` and
      `separation`), and the scattered birds keep together as a small
      flock (`alignment` and `cohesion`). Then it goes `back` to a place;
    - `away`: the ball hit it two times. It flies away from the point of
      the hit (`flee`), out of the box, and stops.
  - `Ball`: the ball. It moves in a line, and a rule of its own (a
    function) curves its way when it has spin. At each step it finds the
    first thing on its way (a bird, the paddle or a side of the box), and
    bounces. It sends `hit` to the bird that it touches.
  - `Paddle`: the boid that the person controls. Its rule is `arrive`,
    with the place from the person as the target.

  The `Director` is the process of the game: the levels and their walls,
  the places of the birds, the ball, the spin, the score and the balls
  that are left. After a hit, it gives the scattered birds new places:
  the wall has the first places of its shape for the birds that are in
  it, so it closes the gap of a bird that flew away.
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "flock-wall",
      title: "Flock Wall",
      tag: "Paddle",
      pitch:
        "Tilt your phone to move a paddle, and break a wall of birds with a ball. Each bird holds its place in the wall. A hit scatters the birds near it, and they come back to new places, so the wall closes its gaps. Swipe as the ball meets the paddle, and the ball curves.",
      shows:
        "arrive at a place that moves (the birds of the wall, and the paddle), flee and separation when a hit scatters the birds, alignment and cohesion that keep the scattered birds together, and a rule of its own (the curve of the ball).",
      icon:
        ~S(<path class="fill-cool" d="M6 12 Q10 7 14 11 L18 10 L15 14 Q10 17 6 12 Z"/><path class="fill-cool" d="M21 12 Q25 7 29 11 L33 10 L30 14 Q25 17 21 12 Z"/><path class="fill-warm" d="M36 12 Q40 7 44 11 L48 10 L45 14 Q40 17 36 12 Z"/><path class="fill-cool" d="M13 22 Q17 17 21 21 L25 20 L22 24 Q17 27 13 22 Z"/><path class="fill-cool" d="M29 22 Q33 17 37 21 L41 20 L38 24 Q33 27 29 22 Z"/><path d="M30 46 Q38 38 34 28" stroke="currentColor" stroke-width="1.5" fill="none" opacity="0.4"/><circle class="fill-boid" cx="30" cy="46" r="3"/><rect class="fill-rock" x="14" y="50" width="28" height="4" rx="2"/>),
      order: 230
    }
  end

  @width 160
  @height 90

  # The paddle: its middle moves along the ground at this height. Its
  # half width, its half thickness, and the speed of the keys.
  @deck 5.0
  @half 10.0
  @thick 1.0
  @keys_speed 100.0

  # The radius of the ball, and of a bird for a hit.
  @radius 1.2
  @body 2.3

  @doc "The height of the middle of the paddle."
  def deck, do: @deck

  @doc "The half width of the paddle."
  def half, do: @half

  @doc "The radius of the ball."
  def radius, do: @radius

  @doc "The radius of a bird for a hit of the ball."
  def body, do: @body

  @doc "The speed of the paddle while a key or a stick moves it, in units in a second."
  def keys_speed, do: @keys_speed

  @doc "The box of the world."
  def box, do: {@width, @height}

  @doc "The steps of a boid in a time in milliseconds."
  def steps(milliseconds), do: max(div(milliseconds, BoidsExamples.Scene.tick()), 1)

  @doc "The time now, in milliseconds."
  def now, do: System.monotonic_time(:millisecond)

  @doc """
  The levels of the game. Each level has a shape of the wall (`shape`,
  a name of `shape/1` or a list of places), the height of its middle
  (`y`), its motion, and the speed of the ball (`speed`). The wall moves
  from side to side (`sway`: a distance and the time of one cycle in
  milliseconds) and up and down (`bob`). It turns (`turn`, in radians in
  a second), and the parts of a shape with two parts go around their
  middle (`orbit`). With `enter: false`, the birds start at their places
  (for the tests).
  """
  def levels do
    [
      %{
        name: "Ridge",
        shape: :ridge,
        y: 60.0,
        sway: {6.0, 10_000},
        bob: {0.0, 1000},
        turn: 0.0,
        orbit: 0.0,
        speed: 60.0
      },
      %{
        name: "Skein",
        shape: :skein,
        y: 58.0,
        sway: {12.0, 9000},
        bob: {3.0, 6000},
        turn: 0.0,
        orbit: 0.0,
        speed: 64.0
      },
      %{
        name: "Wheel",
        shape: :wheel,
        y: 58.0,
        sway: {14.0, 11_000},
        bob: {4.0, 7000},
        turn: 0.3,
        orbit: 0.0,
        speed: 68.0
      },
      %{
        name: "Twins",
        shape: :twins,
        y: 56.0,
        sway: {8.0, 10_000},
        bob: {2.0, 6000},
        turn: -0.5,
        orbit: 0.4,
        speed: 72.0
      }
    ]
  end

  @doc """
  The places of a shape, in their order. A place is `{ox, oy, dx, dy}`:
  a point of its part (`ox`, `oy`, from the middle of the wall: it goes
  around the middle with the orbit), and the place from that point
  (`dx`, `dy`: it turns with the wall).

  A wall with N birds has the first N places. The first places are the
  front of the wall (the line that the ball meets) and its outer ring,
  and the last places are at its back and in its middle. So a bird of
  the back comes to the gap of a bird that flew away: the wall keeps
  its outline, and becomes thin from the back.
  """
  # Two lines of 12, the front line first, each from its middle out.
  def shape(:ridge) do
    for(line <- [-1, 1], col <- 0..11, do: {0.0, 0.0, (col - 5.5) * 6.6, line * 2.7})
    |> Enum.sort_by(fn {_, _, dx, dy} -> {dy, abs(dx), dx} end)
  end

  # A V of two arms, with its point down. The outer line of each arm has
  # 9 birds and the point, and its inner line 8: the outer line first,
  # each from the point out.
  def shape(:skein) do
    arms =
      for side <- [-1, 1], i <- 1..9, line <- [0, 1], line == 0 or i >= 2 do
        {line, i, side, {0.0, 0.0, side * (i * 4.4 - line * 3.05) * 1.0, -15.0 + i * 3.4 + line * 3.95}}
      end

    [{0.0, 0.0, 0.0, -15.0} | arms |> Enum.sort() |> Enum.map(&elem(&1, 3))]
  end

  # A disk of rings: rings of 18, 12 and 6, and a bird in the middle.
  def shape(:wheel), do: disk({0.0, 0.0}, 3)

  # Two disks of 19 birds that go around their middle. The places of the
  # two disks alternate in the order, so the two lose birds together.
  def shape(:twins) do
    [a, b] = for side <- [-1, 1], do: disk({side * 15.0, 0.0}, 2)
    a |> Enum.zip(b) |> Enum.flat_map(fn {p, q} -> [p, q] end)
  end

  # The outer ring first, then the inner rings, and the middle last.
  defp disk({ox, oy}, rings) do
    places =
      for ring <- rings..1//-1, k <- 0..(6 * ring - 1) do
        angle = 2 * :math.pi() * k / (6 * ring)
        {ox, oy, Float.round(6.2 * ring * :math.cos(angle), 3), Float.round(6.2 * ring * :math.sin(angle), 3)}
      end

    places ++ [{ox, oy, 0.0, 0.0}]
  end

  @doc "The places of the wall of a level."
  def slots(%{shape: shape}) when is_list(shape), do: shape
  def slots(%{shape: shape}), do: shape(shape)

  @doc """
  The motion of the wall `t` milliseconds after the start of its level:
  its middle, the angle of its turn and the angle of its orbit.
  """
  def motion(level, t) do
    {sway, sway_period} = level.sway
    {bob, bob_period} = level.bob
    seconds = t / 1000

    {
      {@width / 2 + sway * :math.sin(2 * :math.pi() * t / sway_period),
       level.y + bob * :math.sin(2 * :math.pi() * t / bob_period)},
      level.turn * seconds,
      level.orbit * seconds
    }
  end

  @doc "The point of a place of the wall at a time (`t0` is the start of the level)."
  def place(level, {ox, oy, dx, dy}, t0, now \\ now()) do
    {center, turn, orbit} = motion(level, now - t0)
    :boids_vec.add(center, :boids_vec.add(rotate({ox, oy}, orbit), rotate({dx, dy}, turn)))
  end

  defp rotate({x, y}, angle) when angle == 0, do: {x, y}

  defp rotate({x, y}, angle) do
    {c, s} = {:math.cos(angle), :math.sin(angle)}
    {x * c - y * s, x * s + y * c}
  end

  @doc """
  The first time, from 0 to `dt`, when a ball at the `offset` from the
  middle of a circle (the ball minus the middle), with the velocity
  `vel`, touches the circle of the radius `radius`; or nil. A ball in
  the circle that goes into it touches it at once. A ball is fast: it
  can go past a bird in one step, so it checks all of its way.
  """
  def contact({ox, oy}, {vx, vy}, dt, radius) do
    a = vx * vx + vy * vy
    b = 2 * (ox * vx + oy * vy)
    c = ox * ox + oy * oy - radius * radius
    root = b * b - 4 * a * c

    cond do
      c <= 0 and b < 0 -> 0.0
      a == 0 or root < 0 or b >= 0 -> nil
      true -> if (t = (-b - :math.sqrt(root)) / (2 * a)) <= dt, do: t
    end
  end

  @doc "A velocity after a bounce on a surface with the `normal` (a vector of length 1 out of the surface)."
  def bounce(vel, normal) do
    case :boids_vec.dot(vel, normal) do
      into when into < 0 -> :boids_vec.sub(vel, :boids_vec.scale(normal, 2 * into))
      _ -> vel
    end
  end

  @doc """
  The direction of the ball after the paddle: `part` is the point of the
  touch on the paddle, from -1 (one end) to 1 (the other end). The
  middle sends the ball straight up, and an end sends it at 60 degrees.
  """
  def from_paddle(part, speed) do
    angle = max(min(part, 1.0), -1.0) * :math.pi() / 3
    {speed * :math.sin(angle), speed * :math.cos(angle)}
  end

  @doc """
  A velocity that does not go too flat: its part up or down is 0.3 of the
  speed or more, so the ball does not bounce from side to side for a
  long time.
  """
  def steep({vx, vy} = vel) do
    speed = :boids_vec.norm(vel)

    if speed > 0 and abs(vy) < 0.3 * speed do
      {sign(vx) * speed * :math.sqrt(1 - 0.09), sign(vy) * speed * 0.3}
    else
      vel
    end
  end

  defp sign(value) when value < 0, do: -1.0
  defp sign(_value), do: 1.0

  @doc "The points for a hit (`:hit`) or a bird that flies away (`:away`) in a level, two times more with a curve."
  def points(what, level, curve) do
    base = if what == :away, do: 25, else: 10
    base * level * if(curve, do: 2, else: 1)
  end

  defmodule Bird do
    @moduledoc """
    A bird of the wall. Its mode (`hold`, `back`, `scatter` or `away`)
    gives its rules: see `rules/2`. Its data shows its mode, its hits and
    its direction to its neighbors and to the page.

    The ball sends `{hit, Point, Curve}`: the bird tells the director,
    and scatters, or flies away after its second hit. The director sends
    `{scatter, Point}` to the birds near a hit, and `{place, Slot}` to a
    bird that has a new place.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.FlockWall, as: Game

    # The speed of a bird in the wall, and of a bird that scatters or
    # flies away.
    @cruise 30.0
    @flight 34.0
    # The time of a scatter.
    @scatter 900
    # The time, in milliseconds, between the place now and the target of
    # arrive.
    @ahead 200

    @doc """
    The rules of a bird in a mode, with their weights. The argument is
    the place in the wall (`hold`, `back`), or the point of the hit
    (`scatter`, `away`).
    """
    def rules(mode, place) when mode in [:hold, :back],
      do: [{:arrive, 3.0, %{target: place, slow_radius: 6.0}}, {:separation, 1.0, %{radius: 2.6, groups: [:birds]}}]

    def rules(:scatter, point) do
      [
        {:flee, 3.0, %{target: point, radius: 14.0}},
        {:separation, 2.5, %{radius: 6.0, groups: [:birds]}},
        {:alignment, 1.0, %{radius: 9.0}},
        {:cohesion, 0.4, %{radius: 9.0}},
        {:contain, 2.0, %{margin: 6.0}}
      ]
    end

    def rules(:away, point), do: [{:flee, 3.0, %{target: point}}, {:separation, 1.0, %{radius: 3.0, groups: [:away]}}]

    # The state: the place (`slot`), the level and its start (`t0`), the
    # director, the steps in this mode (`since`) and the point of the hit.
    @impl true
    def init(%{id: id, pos: pos, slot: slot, level: level, t0: t0, director: director}) do
      state = %{slot: slot, level: level, t0: t0, director: director, since: 0, point: nil}
      boid = %{id: id, pos: pos, vel: {0.0, 0.0}, data: %{mode: :back, hits: 0, face: 0.0}, state: state}

      {:ok,
       Map.merge(boid, %{
         group: :birds,
         perception: 9.5,
         search: 2,
         max_speed: @cruise,
         max_force: 80.0,
         rules: rules(:back, place(boid))
       })}
    end

    @impl true
    def handle_decide(_seen, %{data: %{mode: mode}, state: state} = boid) do
      {:ok, decide(mode, %{boid | state: %{state | since: state.since + 1}})}
    end

    # Act: the direction of the bird for the page, and the end of a bird
    # that flew out of the box.
    @impl true
    def handle_act(%{pos: {x, y}, vel: {vx, vy}, data: data} = boid) do
      data = if vx * vx + vy * vy > 1.0, do: %{data | face: Float.round(:math.atan2(vy, vx), 2)}, else: data
      boid = %{boid | data: data}

      if data.mode == :away and (x < -4 or x > 164 or y < -4 or y > 94 or boid.state.since > Game.steps(5000)),
        do: {:stop, :normal, boid},
        else: {:ok, boid}
    end

    @impl true
    def handle_cast(
          {:hit, point, curve},
          %{id: id, pos: pos, data: %{mode: mode, hits: hits} = data, state: state} = boid
        )
        when mode != :away do
      hits = hits + 1
      GenServer.cast(state.director, {:hit, id, pos, point, hits, curve})
      boid = %{boid | data: %{data | hits: hits}, state: %{state | point: point}}
      if hits >= 2, do: {:noreply, switch(boid, :away)}, else: {:noreply, switch(boid, :scatter)}
    end

    def handle_cast({:scatter, point}, %{data: %{mode: mode}, state: state} = boid) when mode != :away,
      do: {:noreply, switch(%{boid | state: %{state | point: point}}, :scatter)}

    # A new place: a bird in the wall goes to it, and a bird that scatters
    # goes to it after the scatter.
    def handle_cast({:place, slot}, %{data: %{mode: mode}, state: state} = boid) when mode != :away do
      boid = %{boid | state: %{state | slot: slot}}
      if mode == :scatter, do: {:noreply, boid}, else: {:noreply, switch(boid, :back)}
    end

    def handle_cast(_request, boid), do: {:noreply, boid}

    # In the wall: the place moves with the wall, so the target of arrive
    # moves with it. A new target is a change of the rules, which the
    # library checks: about a third of the work of a step. So the bird
    # gives a new target only when the place moved 0.25 or more from the
    # target. A bird near its place holds it.
    defp decide(mode, %{pos: pos, rules: [{:arrive, weight, %{target: target} = options} | rest]} = boid)
         when mode in [:hold, :back] do
      place = place(boid)

      boid =
        if :boids_vec.dist(place, target) >= 0.25,
          do: :boids_boid.update(boid, %{rules: [{:arrive, weight, %{options | target: place}} | rest]}),
          else: boid

      if mode == :back and :boids_vec.dist(pos, place) < 1.5, do: %{boid | data: %{boid.data | mode: :hold}}, else: boid
    end

    defp decide(:scatter, %{state: %{since: since}} = boid) do
      if since >= Game.steps(@scatter), do: switch(boid, :back), else: boid
    end

    defp decide(:away, boid), do: boid

    # The target is the place a little later (@ahead): arrive slows the
    # bird near its target, so a bird that aims at the place now comes
    # late to a place that moves.
    defp place(%{state: %{level: level, slot: slot, t0: t0}}), do: Game.place(level, slot, t0, Game.now() + @ahead)

    # A new mode: its rules, its speed, its group, and the time in the
    # mode from 0.
    defp switch(%{data: data, state: state} = boid, mode) do
      argument = if mode in [:scatter, :away], do: state.point, else: place(boid)
      speed = if mode in [:scatter, :away], do: @flight, else: @cruise
      group = if mode == :away, do: :away, else: :birds
      boid = :boids_boid.update(boid, %{rules: rules(mode, argument), max_speed: speed, group: group})
      %{boid | data: %{data | mode: mode}, state: %{state | since: 0}}
    end
  end

  defmodule Ball do
    @moduledoc """
    The ball. It moves in a line at the speed of its level. Its rule is a
    function of its own (`curve/3`): with spin, it turns the velocity of
    the ball, and the spin becomes less with the time.

    At each step, the ball finds the first thing on its way in this step:
    a bird (a circle), the paddle (its top) or a side of the box. It
    bounces there, and goes on in its new direction for the rest of the
    step. It sends `{hit, Point, Curve}` to the bird that it touches, and
    `bounce` to the director at the paddle. A ball under the paddle
    is lost: it tells the director, and stops.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.FlockWall, as: Game

    # The largest spin, in radians in a second, and the time in which a
    # spin becomes 1/e of its value.
    @twist 1.5
    @fade 1.2

    @impl true
    def init(%{pos: pos, vel: vel, speed: speed, director: director} = args) do
      state = %{director: director, spin: Map.get(args, :spin, 0.0), last: nil, wait: 0}

      {:ok,
       %{
         id: :ball,
         pos: pos,
         vel: vel,
         group: :ball,
         perception: 16.0,
         min_speed: speed,
         max_speed: speed,
         max_force: 1000.0,
         rules: [{&Ball.curve/3, 1.0}],
         data: %{spin: Map.get(args, :spin, 0.0)},
         state: state
       }}
    end

    @doc """
    The rule of the ball: a function. A force across the velocity of the
    ball turns it: counter-clockwise for a positive spin.
    """
    def curve(%{vel: {vx, vy}, state: %{spin: spin}}, _neighbors, _seen), do: {-spin * vy, spin * vx}

    @doc "The spin of the ball for a swipe from -1 to 1: a swipe to +x turns the ball to +x."
    def spin_of(swipe), do: -max(min(swipe, 1.0), -1.0) * @twist

    @impl true
    def handle_decide(%{neighbors: neighbors, lookup: lookup, dt: dt}, %{pos: pos, vel: vel, state: state} = boid) do
      events = walls(pos, vel, dt) ++ paddle(pos, vel, dt, lookup) ++ birds(neighbors, vel, dt, state)
      spin = state.spin * :math.exp(-dt / @fade)
      spin = if abs(spin) < 0.05, do: 0.0, else: spin
      boid = %{boid | state: %{state | spin: spin, wait: max(state.wait - 1, 0)}, data: %{spin: Float.round(spin, 1)}}

      case events do
        [] ->
          {:ok, boid}

        _ ->
          {t, what, normal} = Enum.min_by(events, &elem(&1, 0))
          {:ok, touch(boid, t, what, normal, lookup)}
      end
    end

    # Act: a ball under the paddle is lost. A ball that met two things in
    # one step stays in the box.
    @impl true
    def handle_act(%{pos: {x, y}, state: state} = boid) when y < -2 do
      GenServer.cast(state.director, {:lost, x})
      {:stop, :normal, boid}
    end

    def handle_act(%{pos: {x, y}, vel: {vx, vy}} = boid) do
      {width, height} = Game.box()
      r = Game.radius()
      {x, vx} = if x < r, do: {r, abs(vx)}, else: if(x > width - r, do: {width - r, -abs(vx)}, else: {x, vx})
      {y, vy} = if y > height - r, do: {height - r, -abs(vy)}, else: {y, vy}
      {:ok, %{boid | pos: {x, y}, vel: {vx, vy}}}
    end

    @impl true
    def handle_cast({:spin, swipe}, %{state: state} = boid),
      do: {:noreply, %{boid | state: %{state | spin: spin_of(swipe)}, data: %{spin: Float.round(spin_of(swipe), 1)}}}

    def handle_cast(_request, boid), do: {:noreply, boid}

    # The sides of the box: a time, what, and the normal of the side.
    defp walls({x, y}, {vx, vy}, dt) do
      {width, height} = Game.box()
      r = Game.radius()

      [
        vx < 0 and {(x - r) / -vx, :side, {1.0, 0.0}},
        vx > 0 and {(width - r - x) / vx, :side, {-1.0, 0.0}},
        vy > 0 and {(height - r - y) / vy, :side, {0.0, -1.0}}
      ]
      |> Enum.filter(&((&1 && elem(&1, 0) <= dt) and elem(&1, 0) >= 0))
    end

    # The top of the paddle: the ball goes down through it in this step,
    # between its two ends. The part is the point of the touch, from -1
    # to 1.
    defp paddle({x, y}, {vx, vy}, dt, lookup) when vy < 0 do
      r = Game.radius()

      with {:ok, %{pos: {px, py}}} <- lookup.(:paddle),
           top = py + 1.0 + r,
           true <- y >= top - 0.6,
           t = max((y - top) / -vy, 0.0),
           true <- t <= dt,
           part = (x + vx * t - px) / (Game.half() + r),
           true <- abs(part) <= 1.0 do
        [{t, {:paddle, part}, {0.0, 1.0}}]
      else
        _ -> []
      end
    end

    defp paddle(_pos, _vel, _dt, _lookup), do: []

    # The birds of the wall on the way of the ball in this step. The ball
    # does not touch the bird of its last hit again for some steps.
    defp birds(neighbors, vel, dt, %{last: last, wait: wait}) do
      neighbors
      |> Enum.filter(&(&1.group == :birds and not (&1.id == last and wait > 0)))
      |> Enum.flat_map(fn %{id: id, offset: {ox, oy}} ->
        case Game.contact({-ox, -oy}, vel, dt, Game.body() + Game.radius()) do
          nil -> []
          t -> [{t, {:bird, id, {ox, oy}}, nil}]
        end
      end)
    end

    # The ball touches a thing at the time t of the step: its new
    # velocity, and a position from which the movement of the step ends
    # at the right point (the point of the touch, then the rest of the
    # step in the new direction).
    defp touch(%{pos: pos, vel: vel, state: state} = boid, t, what, normal, lookup) do
      at = :boids_vec.add(pos, :boids_vec.scale(vel, t))
      speed = :boids_vec.norm(vel)

      {new, state} =
        case what do
          :side ->
            {bounce_off(vel, normal), state}

          {:paddle, part} ->
            GenServer.cast(state.director, :bounce)
            # A small random part (2.4 degrees at most) breaks a loop of
            # the ball that comes back to the same point again and again.
            {Game.from_paddle(part + (:rand.uniform() - 0.5) * 0.08, speed), state}

          {:bird, id, offset} ->
            # The normal at the point of the touch: from the middle of the
            # bird to the ball.
            normal = :boids_vec.normalize(:boids_vec.sub(at, :boids_vec.add(pos, offset)))
            with {:ok, %{pid: pid}} <- lookup.(id), do: :gen_boid.cast(pid, {:hit, at, abs(state.spin) >= 0.25})
            {bounce_off(vel, normal), %{state | last: id, wait: 3}}
        end

      %{boid | vel: new, pos: :boids_vec.sub(at, :boids_vec.scale(new, t)), state: state}
    end

    defp bounce_off(vel, normal), do: Game.steep(Game.bounce(vel, normal))
  end

  defmodule Paddle do
    @moduledoc """
    The paddle. The person gives it a place (`{place, X}`: the tilt of
    the phone or the mouse) or a speed (`{move, V}`, from -1 to 1: the
    keys or a stick). Its rule is `arrive`, with that place as the target.
    It stays on the ground and in the box. Its data tells the page when it
    holds the ball.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.FlockWall, as: Game

    # The fastest paddle, in units in a second.
    @speed 130.0

    @impl true
    def init(_args) do
      {width, _height} = Game.box()

      {:ok,
       %{
         id: :paddle,
         pos: {width / 2, Game.deck()},
         vel: {0.0, 0.0},
         group: :paddle,
         perception: 4.0,
         max_speed: @speed,
         max_force: 3000.0,
         rules: rules(width / 2),
         data: %{held: true},
         state: %{target: width / 2, move: 0.0}
       }}
    end

    @doc """
    The rule of the paddle: arrive at the place of the person, on the
    ground. The force of a rule changes the velocity by the force times
    the time of the step, so the weight 1 / step gives the paddle the
    velocity of the rule in one step. The slow radius is the way of one
    step at the full speed: the paddle comes to a near place in one step,
    and does not go past it.
    """
    def rules(x) do
      step = BoidsExamples.Scene.tick() / 1000
      [{:arrive, 1 / step, %{target: {x, Game.deck()}, slow_radius: @speed * step}}]
    end

    # Decide: with a speed, the target moves.
    @impl true
    def handle_decide(%{dt: dt}, %{state: %{target: target, move: move} = state} = boid) do
      target = if move == 0.0, do: target, else: limit(target + move * Game.keys_speed() * dt)
      boid = %{boid | state: %{state | target: target}}
      {:ok, :boids_boid.update(boid, %{rules: rules(target)})}
    end

    # Act: stay on the ground and in the box.
    @impl true
    def handle_act(%{pos: {x, _y}, vel: {vx, _vy}} = boid) do
      along = limit(x)
      {:ok, %{boid | pos: {along, Game.deck()}, vel: {if(along == x, do: vx, else: 0.0), 0.0}}}
    end

    @impl true
    def handle_cast({:place, x}, %{state: state} = boid),
      do: {:noreply, %{boid | state: %{state | target: limit(x), move: 0.0}}}

    def handle_cast({:move, v}, %{state: state} = boid), do: {:noreply, %{boid | state: %{state | move: v}}}
    def handle_cast({:held, held}, boid), do: {:noreply, %{boid | data: %{held: held}}}
    def handle_cast(_request, boid), do: {:noreply, boid}

    defp limit(x) do
      {width, _height} = Game.box()
      min(max(x * 1.0, Game.half()), width - Game.half())
    end
  end

  defmodule Director do
    @moduledoc """
    The process of the game: the level, its wall, the places of the
    birds, the ball, the spin, the score and the balls that are left.

    - A level starts with its wall: one bird for each place of its shape.
      The paddle holds the ball. A tap, a key or the time launches it.
    - A hit: the bird tells the director. The director scatters the birds
      near the point (`{scatter, Point}`), and one second later it gives
      places again: the wall has the first N places of its shape for its
      N birds. A bird that did not move keeps its place; the scattered
      birds and a bird out of the first N places take the free places,
      the nearest first. So the wall closes the gap of a bird that flew
      away, and the scattered birds come back to new places.
    - The spin: a swipe of the person in the 0.45 seconds before the ball
      meets the paddle, or in the 0.3 seconds after, gives the ball spin.
    - A level ends when its wall is gone. The game ends when the last
      ball is lost.
    """
    use GenServer
    alias BoidsExamples.Games.FlockWall, as: Game
    alias BoidsExamples.Games.FlockWall.{Ball, Bird, Paddle}

    @balls 3
    # The radius of a scatter around a hit.
    @scatter 9.0
    # The time from a hit to the new places.
    @regroup 1000
    # The time of a swipe before and after the ball meets the paddle.
    @early 450
    @late 300
    # The paddle launches the ball after this time.
    @launch 5000

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})

    # --- GenServer -------------------------------------------------------

    # The options are from a test: the levels, the first level, the
    # balls, and the time before the paddle launches the ball (`launch`,
    # nil for never).
    @impl true
    def init({space, options}) do
      state = %{
        space: space,
        options: options,
        levels: Map.get(options, :levels, Game.levels()),
        number: 0,
        level: nil,
        slots: [],
        t0: 0,
        birds: %{},
        loose: MapSet.new(),
        regroup: nil,
        count: 0,
        paddle: nil,
        ball: nil,
        launch: nil,
        swipe: nil,
        bounced: nil,
        balls: Map.get(options, :balls, @balls),
        after: Map.get(options, :launch, @launch),
        score: 0,
        best: 0,
        state: :play,
        events: [],
        seq: 0
      }

      # The director stops with the world.
      Process.monitor(space.owner)
      send(self(), :tick)
      {:ok, level(state, Map.get(options, :level, 1))}
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, show(state), state}

    @impl true
    def handle_cast({:hit, id, pos, point, hits, curve}, %{state: :play} = state) do
      case state.birds do
        %{^id => _bird} ->
          kind = if hits >= 2, do: :away, else: :hit
          points = Game.points(kind, state.number, curve)
          score = state.score + points
          state = %{state | score: score, best: max(state.best, score)}
          state = event(state, kind, pos, points, if(curve, do: 1, else: 0))
          {:noreply, state |> scatter(id, pos, point) |> lose(id, hits)}

        _ ->
          {:noreply, state}
      end
    end

    # The ball met the paddle: a swipe just before it gives spin.
    def handle_cast(:bounce, %{state: :play} = state), do: {:noreply, served(state)}

    def handle_cast({:lost, x}, %{state: :play} = state) do
      state = event(%{state | ball: nil, balls: state.balls - 1}, :lost, {x, 0.0}, 0, 0)

      if state.balls <= 0 do
        {:noreply, %{state | state: :over}}
      else
        :gen_boid.cast(state.paddle, {:held, true})
        {:noreply, %{state | launch: later(state)}}
      end
    end

    def handle_cast({:input, message}, state) when is_map(message) do
      {:noreply, Enum.reduce(~w(paddle move spin launch go), state, &take(&2, &1, Map.get(message, &1)))}
    end

    def handle_cast(_message, state), do: {:noreply, state}

    @impl true
    def handle_info(:tick, state) do
      Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
      now = Game.now()
      {:noreply, state |> regroup(now) |> auto(now) |> finish()}
    end

    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    # --- The input of the person -------------------------------------------

    # The names of the parts of a message. A part with another value
    # changes nothing: the director makes no atom from the input.
    defp take(state, "paddle", x) when is_number(x) do
      :gen_boid.cast(state.paddle, {:place, x * 1.0})
      state
    end

    defp take(state, "move", v) when is_number(v) do
      :gen_boid.cast(state.paddle, {:move, max(min(v * 1.0, 1.0), -1.0)})
      state
    end

    defp take(%{state: :play} = state, "spin", s) when is_number(s) and abs(s) >= 0.1,
      do: swipe(state, max(min(s * 1.0, 1.0), -1.0))

    defp take(%{state: :play, ball: nil} = state, "launch", true), do: launch(state)
    defp take(%{state: :clear} = state, "go", true), do: level(state, state.number + 1)

    defp take(%{state: done} = state, "go", true) when done in [:over, :won],
      do: level(%{state | score: 0, balls: Map.get(state.options, :balls, @balls)}, 1)

    defp take(state, _name, _value), do: state

    # A swipe: the ball that met the paddle just before gets the spin now,
    # else the swipe waits for the ball.
    defp swipe(%{bounced: at, ball: ball} = state, s) when is_integer(at) and ball != nil do
      if Game.now() - at <= @late,
        do: spin(%{state | bounced: nil}, s),
        else: %{state | swipe: {s, Game.now()}, bounced: nil}
    end

    defp swipe(state, s), do: %{state | swipe: {s, Game.now()}}

    # The ball leaves the paddle (a bounce or a launch): a swipe just
    # before gives the spin; else a swipe can come just after.
    defp served(%{swipe: {s, at}} = state) do
      if Game.now() - at <= @early,
        do: spin(%{state | swipe: nil}, s),
        else: %{state | swipe: nil, bounced: Game.now()}
    end

    defp served(state), do: %{state | bounced: Game.now()}

    defp spin(%{ball: ball} = state, s) when ball != nil do
      :gen_boid.cast(ball, {:spin, s})

      case :boids.lookup(state.space, :ball) do
        {:ok, %{pos: pos}} -> event(state, :curve, pos, 0, s)
        _ -> state
      end
    end

    defp spin(state, _s), do: state

    # --- The level, the ball and the wall -----------------------------------

    # Start a level: clear the world, then the paddle with the ball, and
    # the birds. The birds come in from the sky, to their places.
    defp level(%{space: space} = state, number) do
      for %{id: id} <- :boids.snapshot(space, :local), do: :boids.remove(space, id)
      level = Enum.at(state.levels, number - 1)
      {:ok, paddle} = :gen_boid.start(space, Paddle, %{})
      now = Game.now()
      slots = Game.slots(level)

      state = %{
        state
        | number: number,
          level: level,
          slots: slots,
          t0: now,
          birds: %{},
          loose: MapSet.new(),
          regroup: nil,
          paddle: paddle,
          ball: nil,
          launch: later(state),
          swipe: nil,
          bounced: nil,
          state: :play
      }

      slots
      |> Enum.with_index()
      |> Enum.reduce(state, fn {slot, index}, state -> start_bird(state, slot, index, now) end)
    end

    defp start_bird(state, slot, index, now) do
      {x, y} = Game.place(state.level, slot, state.t0, now)

      pos =
        if Map.get(state.level, :enter, true),
          do: {x + (:rand.uniform() - 0.5) * 30, 94.0 + :rand.uniform() * 4},
          else: {x, y}

      id = {:bird, state.count}
      args = %{id: id, pos: pos, slot: slot, level: state.level, t0: state.t0, director: self()}
      {:ok, pid} = :gen_boid.start(state.space, Bird, args)
      %{state | count: state.count + 1, birds: Map.put(state.birds, id, %{pid: pid, index: index})}
    end

    # The paddle launches the ball, a little to a side at random.
    defp launch(%{space: space, level: level} = state) do
      with {:ok, %{pos: {px, py}}} <- :boids.lookup(space, :paddle) do
        vel = Game.from_paddle((:rand.uniform() - 0.5) * 0.5, level.speed)
        pos = {px, py + 1.0 + Game.radius() + 0.2}
        {:ok, ball} = :gen_boid.start(space, Ball, %{pos: pos, vel: vel, speed: level.speed, director: self()})
        :gen_boid.cast(state.paddle, {:held, false})
        served(event(%{state | ball: ball, launch: nil}, :launch, pos, 0, 0))
      else
        _ -> state
      end
    end

    # The time when the paddle launches the ball, if the person does not.
    defp later(%{after: nil}), do: nil
    defp later(%{after: ms}), do: Game.now() + ms

    # The paddle launches the ball when the person does not.
    defp auto(%{state: :play, ball: nil, launch: at} = state, now) when is_integer(at) and now >= at, do: launch(state)
    defp auto(state, _now), do: state

    # A hit scatters the birds near the bird of the hit, away from the
    # point where the ball touched it. They and the bird of the hit are
    # loose: they get places again at the next regroup.
    defp scatter(%{space: space} = state, id, pos, point) do
      near = for %{id: other, group: :birds} <- :boids.near(space, pos, @scatter), other != id, do: other

      for other <- near, Map.has_key?(state.birds, other), do: :gen_boid.cast(state.birds[other].pid, {:scatter, point})
      regroup = state.regroup || Game.now() + @regroup
      %{state | loose: Enum.into([id | near], state.loose), regroup: regroup}
    end

    # The second hit: the bird flies away, and is no more in the wall.
    defp lose(state, id, hits) when hits >= 2,
      do: %{state | birds: Map.delete(state.birds, id), loose: MapSet.delete(state.loose, id)}

    defp lose(state, _id, _hits), do: state

    # The new places. The wall has the first N places of its shape for
    # its N birds.
    defp regroup(%{regroup: at} = state, now) when is_integer(at) and now >= at do
      n = map_size(state.birds)

      {loose, fixed} =
        Enum.split_with(state.birds, fn {id, %{index: index}} -> index >= n or MapSet.member?(state.loose, id) end)

      taken = MapSet.new(fixed, fn {_id, %{index: index}} -> index end)
      free = for index <- 0..(n - 1)//1, not MapSet.member?(taken, index), do: index
      places = Map.new(free, &{&1, Game.place(state.level, Enum.at(state.slots, &1), state.t0, now)})

      where =
        Map.new(loose, fn {id, %{index: index}} ->
          case :boids.lookup(state.space, id) do
            {:ok, %{pos: pos}} -> {id, pos}
            _ -> {id, Game.place(state.level, Enum.at(state.slots, index), state.t0, now)}
          end
        end)

      pairs =
        for {id, _bird} <- loose, index <- free do
          {:boids_vec.dist(where[id], places[index]), id, index}
        end
        |> Enum.sort()

      {chosen, _, _} =
        Enum.reduce(pairs, {%{}, MapSet.new(), MapSet.new()}, fn {_d, id, index}, {chosen, ids, used} ->
          if MapSet.member?(ids, id) or MapSet.member?(used, index),
            do: {chosen, ids, used},
            else: {Map.put(chosen, id, index), MapSet.put(ids, id), MapSet.put(used, index)}
        end)

      birds =
        Enum.reduce(chosen, state.birds, fn {id, index}, birds ->
          bird = birds[id]
          :gen_boid.cast(bird.pid, {:place, Enum.at(state.slots, index)})
          Map.put(birds, id, %{bird | index: index})
        end)

      %{state | birds: birds, loose: MapSet.new(), regroup: nil}
    end

    defp regroup(state, _now), do: state

    # A level is won when its wall is gone: the ball stops.
    defp finish(%{state: :play, birds: birds} = state) when map_size(birds) == 0 do
      if state.ball, do: :boids.remove(state.space, :ball)
      :gen_boid.cast(state.paddle, {:held, false})
      %{state | ball: nil, launch: nil, state: if(state.number >= length(state.levels), do: :won, else: :clear)}
    end

    defp finish(state), do: state

    # --- The page ----------------------------------------------------------

    # The last events, for the effects of the page: a hit (with its
    # points, and 1 for a curve), a bird that flies away, a launch, a
    # curve (with the swipe) and a lost ball. Each one has a number, so
    # the page draws it one time.
    defp event(state, kind, {x, y}, points, extra) do
      seq = state.seq + 1
      item = [seq, kind, Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), points, extra]
      %{state | seq: seq, events: Enum.take([item | state.events], 8)}
    end

    defp show(%{level: level} = state) do
      %{
        r: [
          ["Score", state.score],
          ["Best", state.best],
          ["Balls", state.balls],
          ["Level", "#{state.number} of #{length(state.levels)}"],
          ["Birds", map_size(state.birds)]
        ],
        x: %{
          state: state.state,
          level: state.number,
          levels: length(state.levels),
          name: level.name,
          score: state.score,
          balls: state.balls,
          birds: map_size(state.birds),
          held: state.ball == nil,
          speed: level.speed,
          events: state.events
        }
      }
    end
  end

  # --- The scene ---------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: the levels, the first level and the balls.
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
      # The page draws the paddle, the ball and the birds (the option
      # shapes of Boids.scene).
      %{name: "paddle", shape: "bough", color: "fur", size: 1.0},
      %{name: "ball", shape: "seed", color: "gold", size: 1.2},
      %{name: "birds", shape: "starling", color: "cool", size: 2.7},
      %{name: "hurt", shape: "starling", color: "warm", size: 2.7},
      %{name: "away", shape: "starling", color: "rock", size: 2.7}
    ]
  end

  @impl true
  def header(_scene), do: %{half: @half, deck: @deck, thick: @thick, radius: @radius}

  # The size of the paddle is 1 while it holds the ball. The size of the
  # ball is its spin. The size of a bird is its mode: 0 when it holds its
  # place, 1 on its way back, 2 in a scatter, 3 when it flies away.
  @impl true
  def look(_scene, %{group: :paddle, data: %{held: held}}), do: {0, 0.0, if(held, do: 1, else: 0)}
  def look(_scene, %{group: :ball, vel: vel, data: %{spin: spin}}), do: {1, BoidsExamples.Scene.angle(vel), spin}

  def look(_scene, %{group: group, data: %{mode: mode, hits: hits, face: face}}) do
    kind = if group == :away, do: 4, else: if(hits >= 1, do: 3, else: 2)
    {kind, face, %{hold: 0, back: 1, scatter: 2, away: 3}[mode]}
  end

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
