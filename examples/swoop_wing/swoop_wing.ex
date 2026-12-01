defmodule BoidsExamples.Games.SwoopWing do
  @moduledoc """
  Swoop Wing: a formation shooter. The ship of the person moves along
  the ground and shoots sparks at the sky. Wings of swifts fly in, take
  their places in a formation, and dive at the ship behind their leaders.

  Each thing in the game is a boid: one process with the behavior
  `gen_boid`.

  - `Bird`: a swift. Its mode gives its rules:
    - `enter`: it flies in along a curved path (the rule `follow`);
    - `form`: it stays at its place in the formation (the rule `arrive`).
      The formation moves slowly from side to side, and the places move
      with it: the target of `arrive` changes at each step;
    - `dive`: the leader of a wing dives at the ship (the rule `pursue`,
      with the target `{boid, ship}`), and throws quills at it;
    - `escort`: a swift of the wing follows its leader in the dive (the
      rule `leader`, with the target `{related, follows}`);
    - `back`: after a dive, the swift goes back to its place (`arrive`);
    - `scatter`: the leader of the wing fell. The swifts of the wing fly
      away from that point and from each other (`flee`, `separation` and
      `contain`), then they go back to their places.
  - `Ship`: the boid that the person controls. Its force is a rule of its
    own (a function that reads the keys). A swift or a quill that touches
    it costs one of the 3 ships.
  - `Shot`: a spark of the ship or a quill of a swift. It senses the boids
    on its way in this step, and sends `hit` to the first one that it
    touches.

  Each swift of a wing has the relation `follows` to the leader of its
  wing (`boids:relate/4`). When a spark hits a leader, its wing scatters.
  Then the `Director` gives the wing a new leader: it removes the old
  relations and makes new ones while the game runs.

  The `Director` is the process of the game: the levels, the waves and
  their wings, the dives, the score and the ships. The page draws the
  ship, the swifts, the quills, the places of the formation and the
  effects (`swoop_wing.html`).
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "swoop-wing",
      title: "Swoop Wing",
      tag: "Keys",
      pitch:
        "Wings of swifts fly in on curved paths and take their places in a formation. Then a wing dives at your ship behind its leader. Shoot a leader, and its wing scatters until a new leader takes it.",
      shows:
        "the rule follow along a curved path, arrive at a place that moves, pursue of the ship, the rule leader with a relation to the leader of a wing, separation and flee when a leader falls, and relations that change while the game runs (a new leader).",
      icon:
        ~S(<path class="fill-boid" d="M6 16 Q11 10 15 15 Q19 10 24 16 L15 18 Z"/><path class="fill-boid" d="M32 16 Q37 10 41 15 Q45 10 50 16 L41 18 Z"/><path class="fill-cool" d="M18 8 Q23 1 28 7 Q33 1 38 8 L28 11 Z"/><path d="M28 12 Q36 24 30 33" stroke="currentColor" stroke-width="1.5" fill="none" opacity="0.4"/><circle class="fill-warm" cx="24" cy="31" r="1.8"/><path class="fill-warm" d="M24 41 L31 52 L24 49 L17 52 Z"/>),
      order: 140
    }
  end

  @width 160
  @height 90

  # The ship moves along the ground, at this height.
  @ground 6.0

  # The formation: 3 rows of 12 places, 8 apart. Each half of a row has
  # one wing of 6 swifts at most. The formation moves this far from its
  # middle, and back, in this time.
  @cols 12
  @gap 8.0
  @rows {80.0, 72.0, 64.0}
  @sway 10.0
  @period 8000

  # A leader has its place this much higher than the places of its wing.
  @crest 2.0

  @doc "The height of the ground: the ship moves along it."
  def ground, do: @ground

  @doc "The steps of a boid in a time in milliseconds."
  def steps(milliseconds), do: max(div(milliseconds, BoidsExamples.Scene.tick()), 1)

  @doc "The time now, in milliseconds."
  def now, do: System.monotonic_time(:millisecond)

  @doc """
  The levels of the game. Each wave is a list of wings, and each wing is
  its number of swifts. `dive_every` is the time between two dives, in
  milliseconds; `together` is the number of wings that dive at one time;
  `escorts` is the number of swifts that dive with the leader; `quills`
  is the number of quills that a leader throws in a dive (each escort
  throws one less); `dive_speed` is the speed of a dive. With `enter:
  false`, the swifts start at their places (for the tests).
  """
  def levels do
    [
      %{
        name: "Dawn",
        waves: [[5, 5], [5, 5, 6]],
        dive_every: 4500,
        together: 1,
        escorts: 2,
        quills: 1,
        dive_speed: 22.0
      },
      %{
        name: "Noon",
        waves: [[6, 6, 5], [6, 6, 6, 6]],
        dive_every: 3600,
        together: 1,
        escorts: 3,
        quills: 1,
        dive_speed: 25.0
      },
      %{
        name: "Storm",
        waves: [[6, 6, 6, 6], [6, 6, 6, 6, 6, 6]],
        dive_every: 2800,
        together: 2,
        escorts: 5,
        quills: 2,
        dive_speed: 28.0
      }
    ]
  end

  @doc "The points for a swift: more for a swift that dives, and more for a leader."
  def points(mode, leader) do
    50 * if(mode in [:dive, :escort], do: 2, else: 1) * if(leader, do: 3, else: 1)
  end

  @doc "The place in the formation of a row and a column: its distance from the middle, and its height."
  def slot(row, col), do: {(col - (@cols - 1) / 2) * @gap, elem(@rows, row)}

  @doc """
  The places of the wing `k` of a wave, with `size` swifts: the wing `k`
  has the half `rem(k, 2)` of the row `div(k, 2)`. The first place is
  the place of the leader, in the middle of the wing.
  """
  def wing_slots(k, size) when k < 2 * tuple_size(@rows) and size in 1..6 do
    half = div(@cols, 2)
    cols = if rem(k, 2) == 0, do: Enum.to_list((half - size)..(half - 1)), else: Enum.to_list(half..(half + size - 1))
    middle = Enum.at(cols, div(size, 2))
    Enum.map([middle | cols -- [middle]], &slot(div(k, 2), &1))
  end

  @doc "The distance of the formation from its middle at a time: it moves slowly from side to side."
  def center(t0, now), do: @sway * :math.sin(2 * :math.pi() * (now - t0) / @period)

  @doc "The point of a place of the formation now. The place of a leader is a little higher."
  def place({dx, y}, t0, leader, now \\ now()) do
    {@width / 2 + center(t0, now) + dx, y + if(leader, do: @crest, else: 0.0)}
  end

  @doc """
  The path of a wing that flies in: two curves, down from a side or from
  the top, then up to the formation. The path does not cross itself, so
  the rule `follow` does not take a short way.
  """
  def path(:side_a),
    do: curves([{2.0, 80.0}, {44.0, 82.0}, {36.0, 30.0}, {80.0, 28.0}], [{118.0, 26.0}, {120.0, 52.0}, {100.0, 56.0}])

  def path(:top_a),
    do: curves([{40.0, 88.0}, {40.0, 50.0}, {14.0, 34.0}, {44.0, 24.0}], [{74.0, 14.0}, {96.0, 36.0}, {78.0, 50.0}])

  def path(:side_b), do: mirror(path(:side_a))
  def path(:top_b), do: mirror(path(:top_a))

  @doc "The path of the wing `k` of a wave: the two halves of a row come from the two sides."
  def wing_path(k) do
    case {rem(div(k, 2), 2), rem(k, 2)} do
      {0, 0} -> path(:side_a)
      {0, 1} -> path(:side_b)
      {1, 0} -> path(:top_a)
      {1, 1} -> path(:top_b)
    end
  end

  defp mirror(points), do: for({x, y} <- points, do: {@width - x, y})

  # Two cubic curves, each as 7 points.
  defp curves([p0, p1, p2, p3], [q1, q2, q3]), do: bezier(p0, p1, p2, p3) ++ tl(bezier(p3, q1, q2, q3))

  defp bezier({x0, y0}, {x1, y1}, {x2, y2}, {x3, y3}) do
    for k <- 0..6 do
      t = k / 6
      a = (1 - t) ** 3
      b = 3 * (1 - t) ** 2 * t
      c = 3 * (1 - t) * t ** 2
      d = t ** 3
      {Float.round(a * x0 + b * x1 + c * x2 + d * x3, 2), Float.round(a * y0 + b * y1 + c * y2 + d * y3, 2)}
    end
  end

  @doc """
  True when a shot that moves `reach` in the `direction` (a vector of
  length 1) in this step touches a boid at the `offset` from the shot, of
  the radius `radius`. A shot is fast: it can go past a swift between two
  steps, so it checks all of its way, not only its point.
  """
  def crossed?({ox, oy}, {dx, dy}, reach, radius) do
    along = ox * dx + oy * dy
    across = ox * ox + oy * oy - along * along
    along >= -radius and along <= reach + radius and across <= radius * radius
  end

  defmodule Bird do
    @moduledoc """
    A swift. Its mode (`enter`, `form`, `dive`, `escort`, `back` or
    `scatter`) gives its rules: see `rules/2`. Its data shows its wing,
    if it leads the wing, and its mode to its neighbors and to the page.

    The `Director` sends `dive` to a leader, `escort` to the swifts that
    dive with it, `{scatter, Point}` to a wing that lost its leader, and
    `{lead, true}` to a new leader. A shot sends `hit`, and the ship sends
    `crash`: the swift tells the director, and stops.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SwoopWing, as: Game

    # The speed of a swift that flies in, stays in the formation or goes
    # back to it, and of a swift that scatters.
    @cruise 24.0
    @flight 20.0
    # A dive ends at this height, or after this time.
    @low 12.0
    @longest 5000
    # The time of a scatter.
    @scatter 1200
    # The time, in milliseconds, between the place now and the target of
    # arrive.
    @ahead 200

    @doc """
    The rules of a swift in a mode, with their weights. The argument is
    the path (`enter`), the place in the formation (`form`, `back`), or
    the point where the leader fell (`scatter`).
    """
    def rules(:enter, path),
      do: [
        {:follow, 3.0, %{path: path, ahead: 6.0, predict: 0.3}},
        {:separation, 1.5, %{radius: 2.5, groups: [:birds]}}
      ]

    def rules(mode, place) when mode in [:form, :back],
      do: [{:arrive, 3.0, %{target: place, slow_radius: 5.0}}, {:separation, 1.0, %{radius: 2.5, groups: [:birds]}}]

    def rules(:dive, _),
      do: [
        {:pursue, 3.0, %{target: {:boid, :ship}, max_time: 1.5}},
        {:separation, 1.0, %{radius: 2.5, groups: [:birds]}}
      ]

    def rules(:escort, _) do
      [
        {:leader, 3.0, %{target: {:related, :follows}, distance: 3.0, slow_radius: 4.0}},
        {:separation, 1.5, %{radius: 2.5, groups: [:birds]}}
      ]
    end

    def rules(:scatter, point) do
      [
        {:flee, 3.0, %{target: point, radius: 20.0}},
        {:separation, 3.0, %{radius: 9.0, groups: [:birds]}},
        {:contain, 2.0, %{margin: 8.0}}
      ]
    end

    # The state: the place (`slot`), the time of the formation (`t0`),
    # the director, the space (to start a quill), the path, the steps in
    # this mode (`since`), the quills of a dive (`quills`, and `left` in
    # this dive), the steps before the next quill (`wait`), the direction
    # of the next quill (`aim`), the point of a scatter (`point`), and the
    # speed of a dive.
    @impl true
    def init(%{id: id, pos: pos, path: path, slot: slot, leader: leader, wing: wing} = args) do
      %{director: director, t0: t0, space: space, level: level} = args
      mode = if path, do: :enter, else: :form

      state = %{
        slot: slot,
        t0: t0,
        director: director,
        space: space,
        path: path,
        since: 0,
        quills: level.quills,
        left: 0,
        wait: 0,
        aim: nil,
        point: nil,
        dive: level.dive_speed
      }

      data = %{wing: wing, leader: leader, mode: mode}

      vel =
        if path,
          do: :boids_vec.scale(:boids_vec.normalize(:boids_vec.sub(Enum.at(path, 1), pos)), 16.0),
          else: {0.0, 0.0}

      boid = %{id: id, pos: pos, vel: vel, data: data, state: state}
      rules = if path, do: rules(:enter, path), else: rules(:form, place(boid))

      {:ok, Map.merge(boid, %{group: :birds, perception: 9.5, max_speed: @cruise, max_force: 60.0, rules: rules})}
    end

    @impl true
    def handle_decide(seen, %{data: %{mode: mode}, state: state} = boid) do
      boid = %{boid | state: %{state | since: state.since + 1, wait: max(state.wait - 1, 0)}}
      {:ok, decide(mode, seen, boid)}
    end

    # Act: throw a quill at the ship.
    @impl true
    def handle_act(%{state: %{aim: nil}} = boid), do: {:ok, boid}

    def handle_act(%{pos: pos, state: %{aim: aim, space: space} = state} = boid) do
      quill = %{
        pos: :boids_vec.add(pos, :boids_vec.scale(aim, 2.0)),
        vel: :boids_vec.scale(aim, 30.0),
        group: :quills,
        hits: [:ship],
        radius: 2.6,
        life: 3000
      }

      {:ok, _} = :gen_boid.start(space, Game.Shot, quill)
      {:ok, %{boid | state: %{state | aim: nil, left: state.left - 1, wait: Game.steps(600)}}}
    end

    @impl true
    def handle_cast(:dive, %{data: %{mode: :form}, state: state} = boid),
      do: {:noreply, switch(%{boid | state: %{state | left: state.quills}}, :dive)}

    def handle_cast(:escort, %{data: %{mode: :form}, state: state} = boid),
      do: {:noreply, switch(%{boid | state: %{state | left: state.quills - 1}}, :escort)}

    def handle_cast({:scatter, point}, %{state: state} = boid),
      do: {:noreply, switch(%{boid | state: %{state | point: point}}, :scatter)}

    def handle_cast({:lead, leader}, %{data: data} = boid), do: {:noreply, %{boid | data: %{data | leader: leader}}}

    # A spark hit the swift (`hit`), or the swift touched the ship (`crash`).
    def handle_cast(cause, %{id: id, pos: pos, data: data, state: %{director: director}} = boid)
        when cause in [:hit, :crash] do
      GenServer.cast(director, {:down, id, Map.put(data, :pos, pos), cause})
      {:stop, :normal, boid}
    end

    def handle_cast(_request, boid), do: {:noreply, boid}

    # Fly in along the path, then take the place in the formation.
    defp decide(:enter, _seen, %{pos: pos, state: %{path: path}} = boid) do
      if :boids_vec.dist(pos, List.last(path)) < 6.0, do: switch(boid, :form), else: boid
    end

    defp decide(:form, _seen, boid), do: follow_place(boid)

    defp decide(:back, _seen, %{pos: pos} = boid) do
      boid = follow_place(boid)
      if :boids_vec.dist(pos, place(boid)) < 2.5, do: switch(boid, :form), else: boid
    end

    # The leader dives until it is low, or for 5 seconds at most.
    defp decide(:dive, seen, %{pos: {_x, y}, state: %{since: since}} = boid) do
      if y < @low or since > Game.steps(@longest), do: switch(boid, :back), else: take_aim(boid, seen)
    end

    # An escort dives while its leader dives. It reads the relation and
    # the row of its leader from the world, and asks no process.
    defp decide(:escort, %{related: related, lookup: lookup} = seen, %{id: id, pos: {_x, y}} = boid) do
      diving =
        case related.(id, :follows) do
          [leader | _] -> match?({:ok, %{data: %{mode: :dive}}}, lookup.(leader))
          [] -> false
        end

      if diving and y >= @low, do: take_aim(boid, seen), else: switch(boid, :back)
    end

    defp decide(:scatter, _seen, %{state: %{since: since}} = boid) do
      if since >= Game.steps(@scatter), do: switch(boid, :back), else: boid
    end

    # The place in the formation moves: the target of the rule arrive
    # moves with it, at each step.
    defp follow_place(%{rules: [{:arrive, weight, options} | rest]} = boid),
      do: :boids_boid.update(boid, %{rules: [{:arrive, weight, %{options | target: place(boid)}} | rest]})

    # The target is the place a little later (@ahead): arrive slows the
    # swift near its target, so a swift that aims at the place now comes
    # late to a place that moves.
    defp place(%{data: %{leader: leader}, state: %{slot: slot, t0: t0}}),
      do: Game.place(slot, t0, leader, Game.now() + @ahead)

    # A new mode: its rules, its speed, and the time in the mode from 0.
    defp switch(%{data: data, state: state} = boid, mode) do
      argument =
        case mode do
          :scatter -> state.point
          _ -> place(boid)
        end

      speed =
        case mode do
          :dive -> state.dive
          :escort -> state.dive * 1.5
          :scatter -> @flight
          _ -> @cruise
        end

      # An escort turns faster, to catch its leader.
      force = if mode == :escort, do: 100.0, else: 60.0
      boid = :boids_boid.update(boid, %{rules: rules(mode, argument), max_speed: speed, max_force: force})
      %{boid | data: %{data | mode: mode}, state: %{state | since: 0, aim: nil}}
    end

    # A swift that dives throws a quill at the ship when the ship is below
    # it and not too far. The row of the ship comes from the world.
    defp take_aim(%{pos: {x, y} = pos, state: %{left: left, wait: 0} = state} = boid, %{lookup: lookup})
         when left > 0 do
      case lookup.(:ship) do
        {:ok, %{group: :ship, pos: {sx, sy} = ship}} when y - sy > 16 and y - sy < 50 and abs(x - sx) < 14 ->
          %{boid | state: %{state | aim: :boids_vec.normalize(:boids_vec.sub(ship, pos))}}

        _ ->
          boid
      end
    end

    defp take_aim(boid, _seen), do: boid
  end

  defmodule Shot do
    @moduledoc """
    A spark of the ship or a quill of a swift. It moves in a line for its
    life in milliseconds (`life`), or until it leaves the box. At each
    step it senses the boids of the groups `hits` on its way, sends `hit`
    to the first one that it touches (at the distance `radius`), and
    stops.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SwoopWing, as: Game

    @impl true
    def init(%{pos: pos, vel: vel, group: group, hits: hits, radius: radius, life: life}) do
      speed = :boids_vec.norm(vel)
      state = %{hits: hits, radius: radius, steps: Game.steps(life)}

      {:ok,
       %{
         pos: pos,
         vel: vel,
         group: group,
         perception: 12.0,
         rules: [],
         min_speed: speed,
         max_speed: speed,
         state: state
       }}
    end

    @impl true
    def handle_decide(%{neighbors: neighbors, lookup: lookup, dt: dt}, %{vel: vel, state: state} = boid) do
      %{hits: hits, radius: radius} = state
      reach = :boids_vec.norm(vel) * dt
      direction = :boids_vec.normalize(vel)

      case Enum.find(neighbors, &(&1.group in hits and Game.crossed?(&1.offset, direction, reach, radius))) do
        nil ->
          {:ok, boid}

        target ->
          # The id of a boid is not its process: the row of the boid has it.
          with {:ok, %{pid: pid}} <- lookup.(target.id), do: :gen_boid.cast(pid, :hit)
          {:stop, :normal, boid}
      end
    end

    @impl true
    def handle_act(%{pos: {x, y}, state: %{steps: steps} = state} = boid) do
      if steps <= 0 or y > 92 or y < -2 or x < -2 or x > 162,
        do: {:stop, :normal, boid},
        else: {:ok, %{boid | state: %{state | steps: steps - 1}}}
    end
  end

  defmodule Ship do
    @moduledoc """
    The ship. The person moves it along the ground with the keys, and
    shoots sparks at the sky. Its force is a rule of its own: a function
    that reads the keys.

    A swift that touches the ship, or a quill that hits it, costs one
    ship: the ship is then a wreck (a boid of the group `wreck`, which
    the page does not show), and the `Director` sends `again` for the next
    ship. The next ship is safe for 2 seconds.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SwoopWing, as: Game

    @speed 34.0
    @spark 64.0
    @sparks 2
    # A swift this near touches the ship.
    @touch 3.0

    @impl true
    def init(%{space: space, director: director}) do
      state = %{space: space, director: director, keys: %{}, wait: 0, sparks: [], safe: Game.steps(2000)}

      {:ok,
       %{
         id: :ship,
         pos: {80.0, Game.ground()},
         vel: {0.0, 0.0},
         group: :ship,
         perception: 6.0,
         max_speed: 40.0,
         max_force: 400.0,
         rules: [{&Ship.drive/3, 1.0}],
         data: %{mode: :fly, safe: true},
         state: state
       }}
    end

    @doc "The rule of the ship: a function. It gives the ship the speed of the keys along the ground."
    def drive(%{vel: {vx, _vy}, state: %{keys: keys}}, _neighbors, _seen) do
      want = if(keys[:right], do: @speed, else: 0.0) - if keys[:left], do: @speed, else: 0.0
      {(want - vx) * 6.0, 0.0}
    end

    # Decide: a swift that touches the ship crashes into it.
    @impl true
    def handle_decide(_seen, %{data: %{mode: :down}} = boid), do: {:ok, boid}

    def handle_decide(%{neighbors: neighbors, lookup: lookup}, %{state: state} = boid) do
      touch = state.safe == 0 && Enum.find(neighbors, &(&1.group == :birds and &1.dist <= @touch))

      if touch do
        with {:ok, %{pid: pid}} <- lookup.(touch.id), do: :gen_boid.cast(pid, :crash)
        {:ok, down(boid)}
      else
        {:ok, %{boid | state: %{state | safe: max(state.safe - 1, 0)}}}
      end
    end

    # Act: stay on the ground and in the box, and shoot.
    @impl true
    def handle_act(%{data: %{mode: :down}} = boid), do: {:ok, boid}

    def handle_act(%{pos: {x, _y}, vel: {vx, _vy}, state: state} = boid) do
      along = min(max(x, 4.0), 156.0)
      boid = %{boid | pos: {along, Game.ground()}, vel: {if(along == x, do: vx, else: 0.0), 0.0}}
      {:ok, %{fire(boid) | data: %{mode: :fly, safe: state.safe > 0}}}
    end

    @impl true
    def handle_cast({:keys, keys}, %{data: %{mode: :fly}, state: state} = boid),
      do: {:noreply, %{boid | state: %{state | keys: keys}}}

    # A quill hit the ship.
    def handle_cast(:hit, %{data: %{mode: :fly}, state: %{safe: 0}} = boid), do: {:noreply, down(boid)}

    # The next ship, in the middle of the ground.
    def handle_cast(:again, %{data: %{mode: :down}, state: state} = boid) do
      boid = :boids_boid.update(boid, %{group: :ship, pos: {80.0, Game.ground()}, vel: {0.0, 0.0}})
      {:noreply, %{boid | data: %{mode: :fly, safe: true}, state: %{state | safe: Game.steps(2000), wait: 0}}}
    end

    def handle_cast(_request, boid), do: {:noreply, boid}

    # The ship shoots a spark each 0.28 seconds while the key is down, with
    # 2 sparks in the sky at most: a spark that misses costs time.
    defp fire(%{pos: {x, y}, state: %{keys: %{fire: true}, wait: 0} = state} = boid) do
      case Enum.filter(state.sparks, &Process.alive?/1) do
        sparks when length(sparks) < @sparks ->
          spark = %{pos: {x, y + 2.5}, vel: {0.0, @spark}, group: :sparks, hits: [:birds], radius: 2.2, life: 1500}
          {:ok, pid} = :gen_boid.start(state.space, Game.Shot, spark)
          %{boid | state: %{state | wait: Game.steps(280), sparks: [pid | sparks]}}

        sparks ->
          %{boid | state: %{state | sparks: sparks}}
      end
    end

    defp fire(%{state: state} = boid), do: %{boid | state: %{state | wait: max(state.wait - 1, 0)}}

    # The ship is a wreck: the director counts it, and sends `again`.
    defp down(%{pos: pos, state: state} = boid) do
      GenServer.cast(state.director, {:lost, self(), pos})
      boid = :boids_boid.update(boid, %{group: :wreck, vel: {0.0, 0.0}})
      %{boid | data: %{mode: :down, safe: false}, state: %{state | keys: %{}, safe: 0}}
    end
  end

  defmodule Director do
    @moduledoc """
    The process of the game: the level, its waves and their wings, the
    dives, the score and the ships.

    - A wave starts when the wave before it is gone. Its wings fly in
      one after the other, and the first swift of a wing is its leader.
      Each other swift of the wing gets the relation `follows` to the
      leader.
    - Each few seconds, a wing in the formation dives: the director
      sends `dive` to its leader and `escort` to some of its swifts.
    - When a spark hits a leader, the director sends `{scatter, Point}`
      to its wing. After the scatter, it gives the wing a new leader: the
      swift nearest to the place of the old leader. It removes the old
      relations of the wing (`boids:unrelate/4`), and makes the new ones.
    - A level is won when all its waves are gone, and the game ends when
      the 3 ships are gone.
    """
    use GenServer
    alias BoidsExamples.Games.SwoopWing, as: Game
    alias BoidsExamples.Games.SwoopWing.{Bird, Ship}

    # The names of the keys from the page. A name that is not here is not
    # a key: the director makes no atom from the input.
    @keys %{"left" => :left, "right" => :right, "fire" => :fire}
    @ships 3

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})

    # --- GenServer -------------------------------------------------------

    # The options are from a test: the levels, the first level and the
    # ships.
    @impl true
    def init({space, options}) do
      state = %{
        space: space,
        options: options,
        levels: Map.get(options, :levels, Game.levels()),
        t0: Game.now(),
        number: 0,
        level: nil,
        waves: [],
        wave: 0,
        queue: [],
        wings: %{},
        slots: %{},
        pids: %{},
        count: 0,
        next_wave: nil,
        next_dive: nil,
        wreck: nil,
        ship: nil,
        ships: Map.get(options, :ships, @ships),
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
    def handle_cast({:down, id, %{wing: wing, leader: leader, mode: mode, pos: pos}, cause}, state) do
      points = if cause == :hit, do: Game.points(mode, leader), else: 0
      score = state.score + points

      state = %{
        state
        | score: score,
          best: max(state.best, score),
          slots: Map.delete(state.slots, id),
          pids: Map.delete(state.pids, id)
      }

      {:noreply, state |> event(:pop, pos, points, leader) |> lose(wing, id, pos)}
    end

    # A ship of this level is a wreck. The game ends with the last ship.
    def handle_cast({:lost, ship, pos}, %{ship: ship, state: :play} = state) do
      state = event(%{state | ships: state.ships - 1}, :boom, pos, 0, false)

      if state.ships <= 0,
        do: {:noreply, %{state | state: :over}},
        else: {:noreply, %{state | wreck: Game.now() + 2000}}
    end

    def handle_cast({:input, %{"keys" => names}}, state) when is_list(names) do
      keys =
        for name <- names, is_binary(name), Map.has_key?(@keys, name), into: %{}, do: {Map.fetch!(@keys, name), true}

      :gen_boid.cast(state.ship, {:keys, keys})
      {:noreply, state}
    end

    # The next level after a win, or the first level after the end.
    def handle_cast({:input, %{"go" => true}}, %{state: :clear} = state), do: {:noreply, level(state, state.number + 1)}

    def handle_cast({:input, %{"go" => true}}, %{state: done} = state) when done in [:over, :won] do
      ships = Map.get(state.options, :ships, @ships)
      {:noreply, level(%{state | score: 0, ships: ships}, 1)}
    end

    def handle_cast(_message, state), do: {:noreply, state}

    @impl true
    def handle_info(:tick, state) do
      Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
      now = Game.now()
      {:noreply, state |> arrive(now) |> wave(now) |> reform(now) |> dive(now) |> again(now) |> finish()}
    end

    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    # --- The level and its waves -----------------------------------------

    # Start a level: clear the world, then a new ship. The first wave
    # comes after 1 second.
    defp level(%{space: space} = state, number) do
      for %{id: id} <- :boids.snapshot(space, :local), do: :boids.remove(space, id)
      {:ok, ship} = :gen_boid.start(space, Ship, %{space: space, director: self()})

      %{
        state
        | number: number,
          level: Enum.at(state.levels, number - 1),
          waves: Enum.at(state.levels, number - 1).waves,
          wave: 0,
          queue: [],
          wings: %{},
          slots: %{},
          pids: %{},
          next_wave: Game.now() + 1000,
          next_dive: nil,
          wreck: nil,
          ship: ship,
          state: :play
      }
    end

    # The next wave, when the wave before it is gone.
    defp wave(%{state: :play, queue: [], wings: wings, waves: [sizes | rest], next_wave: at} = state, now)
         when map_size(wings) == 0 do
      cond do
        at == nil -> %{state | next_wave: now + 1500}
        now >= at -> start_wave(%{state | waves: rest, next_wave: nil}, sizes, now)
        true -> state
      end
    end

    defp wave(state, _now), do: state

    # The wings of a wave fly in one after the other: a wing each 1.8
    # seconds, and a swift each 0.3 seconds. The leader comes first.
    defp start_wave(%{level: level} = state, sizes, now) do
      number = state.wave + 1
      enter = Map.get(level, :enter, true)

      {queue, wings} =
        sizes
        |> Enum.with_index()
        |> Enum.reduce({[], %{}}, fn {size, k}, {queue, wings} ->
          wing = {number, k, state.count}
          slots = Game.wing_slots(k, size)
          path = if enter, do: Game.wing_path(k)

          swifts =
            for {slot, i} <- Enum.with_index(slots),
                do: %{at: if(enter, do: now + k * 1800 + i * 300, else: now), wing: wing, slot: slot, path: path}

          record = %{leader: nil, birds: MapSet.new(), pending: size, scatter: nil, home: hd(slots)}
          {queue ++ swifts, Map.put(wings, wing, record)}
        end)

      %{state | wave: number, queue: queue, wings: wings, next_dive: now + level.dive_every}
    end

    # The swifts whose time came.
    defp arrive(%{queue: queue} = state, now) do
      {due, later} = Enum.split_with(queue, &(&1.at <= now))
      Enum.reduce(due, %{state | queue: later}, &start_bird(&2, &1))
    end

    # The first swift of a wing is its leader. A swift of a wing that has
    # no leader now (it scatters) gets its relation from the new leader.
    defp start_bird(%{space: space} = state, %{wing: key, slot: slot, path: path}) do
      wing = Map.fetch!(state.wings, key)
      id = {:swift, state.count}
      leader = wing.leader == nil and wing.scatter == nil
      pos = if path, do: hd(path), else: Game.place(slot, state.t0, leader)

      args = %{id: id, pos: pos, path: path, slot: slot, leader: leader, wing: key}
      args = Map.merge(args, %{director: self(), t0: state.t0, space: space, level: state.level})
      {:ok, pid} = :gen_boid.start(space, Bird, args)
      if not leader and wing.leader != nil, do: :ok = :boids.relate(space, id, :follows, wing.leader)

      wing = %{wing | birds: MapSet.put(wing.birds, id), pending: wing.pending - 1}
      wing = if leader, do: %{wing | leader: id}, else: wing

      %{
        state
        | count: state.count + 1,
          wings: Map.put(state.wings, key, wing),
          slots: Map.put(state.slots, id, slot),
          pids: Map.put(state.pids, id, pid)
      }
    end

    # A swift is gone. When it was the leader of its wing, the wing
    # scatters. A wing with no swifts is gone.
    defp lose(state, key, id, point) do
      case state.wings do
        %{^key => wing} ->
          wing = %{wing | birds: MapSet.delete(wing.birds, id)}
          wing = if wing.leader == id, do: scatter(state, wing, point), else: wing

          if MapSet.size(wing.birds) == 0 and wing.pending == 0,
            do: %{state | wings: Map.delete(state.wings, key)},
            else: %{state | wings: Map.put(state.wings, key, wing)}

        _ ->
          state
      end
    end

    defp scatter(state, wing, point) do
      for id <- wing.birds, do: :gen_boid.cast(state.pids[id], {:scatter, point})
      %{wing | leader: nil, scatter: Game.now() + 1400}
    end

    # After a scatter, the wing gets a new leader: the swift nearest to the
    # place of the old leader. Each other swift of the wing loses its old
    # relation, and gets the relation follows to the new leader.
    defp reform(state, now) do
      Enum.reduce(state.wings, state, fn
        {key, %{scatter: at} = wing}, state when is_integer(at) and at <= now -> new_leader(state, key, wing)
        _wing, state -> state
      end)
    end

    defp new_leader(%{space: space} = state, key, %{home: {hx, hy}} = wing) do
      nearest = fn id -> abs(elem(state.slots[id], 0) - hx) + abs(elem(state.slots[id], 1) - hy) end

      case Enum.sort_by(wing.birds, nearest) do
        [] ->
          %{state | wings: Map.put(state.wings, key, %{wing | scatter: nil})}

        [leader | others] ->
          for id <- others do
            for old <- :boids.related(space, id, :follows), do: :boids.unrelate(space, id, :follows, old)
            :ok = :boids.relate(space, id, :follows, leader)
          end

          :gen_boid.cast(state.pids[leader], {:lead, true})
          state = %{state | wings: Map.put(state.wings, key, %{wing | scatter: nil, leader: leader})}

          case :boids.lookup(space, leader) do
            {:ok, %{pos: pos}} -> event(state, :lead, pos, 0, true)
            _ -> state
          end
      end
    end

    # A dive: a wing that is all in the formation, with its leader. Its
    # leader dives at the ship, and some of its swifts dive with it.
    defp dive(%{state: :play, wreck: nil, next_dive: at, level: level} = state, now)
         when is_integer(at) and now >= at do
      ready =
        for {_key, %{leader: leader, scatter: nil, pending: 0} = wing} <- state.wings,
            leader != nil,
            formed?(state, wing),
            do: wing

      case ready |> Enum.shuffle() |> Enum.take(level.together) do
        [] ->
          %{state | next_dive: now + 500}

        wings ->
          for %{leader: leader, birds: birds} <- wings do
            :gen_boid.cast(state.pids[leader], :dive)
            escorts = birds |> MapSet.delete(leader) |> Enum.shuffle() |> Enum.take(level.escorts)
            for id <- escorts, do: :gen_boid.cast(state.pids[id], :escort)
          end

          %{state | next_dive: now + level.dive_every}
      end
    end

    defp dive(state, _now), do: state

    defp formed?(%{space: space}, %{birds: birds}),
      do: Enum.all?(birds, &match?({:ok, %{data: %{mode: :form}}}, :boids.lookup(space, &1)))

    # The next ship, 2 seconds after a wreck. The swifts do not dive for
    # 2.5 more seconds.
    defp again(%{wreck: at, state: :play} = state, now) when is_integer(at) and now >= at do
      :gen_boid.cast(state.ship, :again)
      %{state | wreck: nil, next_dive: now + 2500}
    end

    defp again(state, _now), do: state

    # A win: all the waves of the level are gone.
    defp finish(%{state: :play, waves: [], queue: [], wings: wings, wave: wave} = state)
         when map_size(wings) == 0 and wave > 0 do
      %{state | state: if(state.number >= length(state.levels), do: :won, else: :clear)}
    end

    defp finish(state), do: state

    # --- The page ----------------------------------------------------------

    # The last events, for the effects of the page: a swift that falls
    # (pop, with its points), a ship that is lost (boom), and a new leader
    # (lead). Each one has a number, so the page draws it one time.
    defp event(state, kind, {x, y}, points, leader) do
      seq = state.seq + 1
      item = [seq, kind, Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), points, if(leader, do: 1, else: 0)]
      %{state | seq: seq, events: Enum.take([item | state.events], 8)}
    end

    defp show(%{level: level} = state) do
      swifts = Enum.reduce(state.wings, 0, fn {_key, wing}, sum -> sum + MapSet.size(wing.birds) end)
      waves = length(level.waves)

      # The places of the swifts, for the page: the place of a leader is
      # a little higher.
      places =
        for {_key, wing} <- state.wings, id <- wing.birds do
          {dx, y} = state.slots[id]
          [dx, if(id == wing.leader, do: y + 2.0, else: y)]
        end

      %{
        r: [
          ["Score", state.score],
          ["Best", state.best],
          ["Ships", state.ships],
          ["Level", "#{state.number} of #{length(state.levels)}"],
          ["Wave", "#{state.wave} of #{waves}"],
          ["Swifts", swifts]
        ],
        x: %{
          state: state.state,
          level: state.number,
          levels: length(state.levels),
          name: level.name,
          wave: state.wave,
          waves: waves,
          score: state.score,
          ships: state.ships,
          center: Float.round(80 + Game.center(state.t0, Game.now()), 2),
          places: places,
          events: state.events
        }
      }
    end
  end

  # --- The scene ---------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: the levels, the first level and the ships.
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
      # The page draws the ship, the swifts and the quills (the option
      # shapes of Boids.scene).
      %{name: "ship", shape: "skiff", color: "warm", size: 2.6},
      %{name: "swifts", shape: "swift", color: "wool", size: 2.0},
      %{name: "leaders", shape: "swift", color: "gold", size: 2.4},
      %{name: "sparks", shape: "spark", color: "warm", size: 0.55},
      %{name: "quills", shape: "quill", color: "plum", size: 1.1}
    ]
  end

  @impl true
  def header(_scene), do: %{ground: "night"}

  # The size of the ship: 0 for a wreck (the page does not show it), 1,
  # or 2 while it is safe. The size of a swift is its mode: 0 in the
  # formation and on its way, 1 in a dive, 2 in a scatter.
  @impl true
  def look(_scene, %{group: group, data: %{mode: mode, safe: safe}}) when group in [:ship, :wreck] do
    size = if mode == :down, do: 0, else: if(safe, do: 2, else: 1)
    {0, :math.pi() / 2, size}
  end

  def look(_scene, %{group: :birds, vel: vel, data: %{leader: leader, mode: mode}}) do
    size =
      case mode do
        dive when dive in [:dive, :escort] -> 1
        :scatter -> 2
        _ -> 0
      end

    {if(leader, do: 2, else: 1), BoidsExamples.Scene.angle(vel), size}
  end

  def look(_scene, %{group: :sparks}), do: {3, :math.pi() / 2, 0}
  def look(_scene, %{group: :quills, vel: vel}), do: {4, BoidsExamples.Scene.angle(vel), 0}

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
