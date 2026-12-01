defmodule BoidsExamples.Games.SkyGallery do
  @moduledoc """
  Sky Gallery: a light gun. Flocks of balloon drones fly over a fair, and
  the person shoots at them. On a phone, the phone is the gun: the sight
  follows where the phone points (the input `aim` of `sense.js`), a tap
  fires, and the phone turned face down and up again loads the 6 shots
  again. On a computer, the mouse aims and a click fires. A round is 60
  seconds, with a score to reach.

  Each thing that moves is a boid: one process with the behavior
  `gen_boid`.

  - `Sight`: the sight of the gun. The page sends the point where the
    person aims, and the sight goes there at each step. Its velocity is
    its move in the last step, so the drones see where it goes.
  - `Drone`: a balloon drone. Its role and its mode give its rules
    (`rules/3`):
    - a leader flies from one point of the sky to the next (`arrive`,
      with a little `wander`), and leaves the sky after its last point;
    - the other drones of its flock follow it (`leader`, with the target
      `{related, follows}`);
    - each drone sees the sight, and moves out of its way (`dodge`): an
      aim that waits loses its target;
    - a shot near a drone scatters it (`flee` from the point of the
      shot). Its leader then holds its place (`arrive` at that place) and
      calls the flock back: the drones go back to it (`leader`);
    - the drones of a leader that falls are lost: they drift (`wander`),
      and then leave the sky;
    - the racers of a bonus flock cross the sky fast.
  - `Decoy`: a decoy balloon. A leader that sees the sight near it for
    some time lets one go, and the decoy goes to the sight (`arrive` with
    the target `{boid, sight}`). A hit on a decoy costs points.

  The `Director` is the process of the game: the rounds and their time,
  the flocks, the shots and the score.
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "sky-gallery",
      title: "Sky Gallery",
      tag: "Light gun",
      pitch:
        "Point your phone like a light gun: the sight follows it. Tap to fire, and turn the phone face down and up again to load. Flocks of balloon drones fly over a fair. Each drone sees your sight and dodges it, so aim and fire fast, and do not hit the decoys.",
      shows:
        "dodge of a boid that the person moves (the sight), flee from a shot, a leader that holds its place with arrive while its flock comes back with the rule leader and the target {related, follows}, wander of a lost flock, and decoys that arrive at the sight.",
      icon:
        ~S(<circle class="fill-rock" cx="28" cy="28" r="26" opacity="0.25"/><circle class="fill-gold" cx="41" cy="40" r="6"/><circle class="fill-boid" cx="35" cy="34" r="2"/><circle class="fill-boid" cx="47" cy="34" r="2"/><circle class="fill-boid" cx="35" cy="46" r="2"/><circle class="fill-boid" cx="47" cy="46" r="2"/><circle class="fill-boid" cx="14" cy="14" r="2.5"/><circle class="fill-boid" cx="28" cy="14" r="2.5"/><circle class="fill-boid" cx="14" cy="28" r="2.5"/><circle class="fill-boid" cx="28" cy="28" r="2.5"/><circle class="fill-cool" cx="21" cy="21" r="7"/><circle class="stroke-warm" cx="21" cy="21" r="12" fill="none" stroke-width="2.5"/><path class="stroke-warm" d="M21 4v8M21 30v8M4 21h8M30 21h8" stroke-width="2.5"/>),
      order: 210
    }
  end

  @width 160
  @height 90

  # The shots of the gun.
  @shots 6
  # The points of a hit, and the largest distance from a shot to the way
  # of a boid that it hits, for each group.
  @points %{drones: 100, leaders: 300, racers: 250, decoys: -300}
  @reach %{drones: 3.0, leaders: 3.6, racers: 2.8, decoys: 3.2}
  # The points of the last drone of a flock, when the gun took all of it.
  @all 500
  # A shot scatters the drones at this distance or nearer.
  @startle 16.0
  # The speed of the racers of a bonus flock.
  @racer 26.0

  @doc "The size of the world."
  def box, do: {@width, @height}

  @doc "The shots of the gun when it is full."
  def shots, do: @shots

  @doc "The points of a hit on a boid of a group."
  def points(group), do: Map.fetch!(@points, group)

  @doc "The largest distance from a shot to the way of a boid of a group that it hits."
  def reach(group), do: Map.fetch!(@reach, group)

  @doc "The points of the last drone of a flock, when the gun took all of it."
  def all, do: @all

  @doc "A shot scatters the drones at this distance or nearer."
  def startle, do: @startle

  @doc "The speed of the racers of a bonus flock."
  def racer, do: @racer

  @doc "The time now, in milliseconds."
  def now, do: System.monotonic_time(:millisecond)

  @doc """
  The seconds that a shot looks back on the way of a boid. The page draws
  a boid between the last two moments, and its shot goes to the server
  with the next moment: the boid moved on in that time. A shot hits a boid
  that was under the sight in this time (`gap/4`).
  """
  def rewind, do: (2 * BoidsExamples.Scene.tick() + 50) / 1000

  @doc """
  The distance from the point of a shot to the way of a boid in the last
  `rewind` seconds: the line from `pos - vel * rewind` to `pos`.
  """
  def gap(point, pos, vel, rewind) do
    from = :boids_vec.sub(pos, :boids_vec.scale(vel, rewind))
    way = :boids_vec.sub(pos, from)
    length2 = :boids_vec.dot(way, way)

    part =
      if length2 > 0,
        do: min(max(:boids_vec.dot(:boids_vec.sub(point, from), way) / length2, 0.0), 1.0),
        else: 1.0

    :boids_vec.dist(point, :boids_vec.add(from, :boids_vec.scale(way, part)))
  end

  @doc """
  The rounds of the game. Each round is `length` milliseconds, and the
  person must make `goal` points in it. The sky has `flocks` flocks at one
  time, each with a leader and `size` drones, at the speed `speed`. A
  leader flies to `stations` points of the sky, then leaves. `alert`
  multiplies the weight of `dodge`. A bonus flock crosses the sky at each
  time of `bonus` (milliseconds from the start). The sky has `decoys`
  decoys at most, and a leader lets a decoy go each `decoy_every`
  milliseconds at most.
  """
  def rounds do
    [
      %{
        name: "Gates open",
        length: 60_000,
        goal: 1500,
        flocks: 2,
        size: 4,
        speed: 8.0,
        alert: 1.0,
        stations: 3,
        bonus: [26_000],
        decoys: 1,
        decoy_every: 8000
      },
      %{
        name: "Lantern hour",
        length: 60_000,
        goal: 2200,
        flocks: 3,
        size: 4,
        speed: 9.0,
        alert: 1.1,
        stations: 3,
        bonus: [18_000, 44_000],
        decoys: 2,
        decoy_every: 6500
      },
      %{
        name: "Night parade",
        length: 60_000,
        goal: 3000,
        flocks: 3,
        size: 5,
        speed: 10.0,
        alert: 1.2,
        stations: 4,
        bonus: [14_000, 32_000, 50_000],
        decoys: 3,
        decoy_every: 5000
      },
      %{
        name: "Last ride",
        length: 60_000,
        goal: 3800,
        flocks: 4,
        size: 5,
        speed: 11.0,
        alert: 1.3,
        stations: 4,
        bonus: [12_000, 28_000, 46_000],
        decoys: 4,
        decoy_every: 4000
      }
    ]
  end

  @doc "A point in the box."
  def clamp({x, y}), do: {min(max(x * 1.0, 0.0), @width * 1.0), min(max(y * 1.0, 0.0), @height * 1.0)}

  @doc "True for a point in the box."
  def inside?({x, y}), do: x >= 0 and x <= @width and y >= 0 and y <= @height

  @doc "True for a point out of the box by more than 6: a drone that leaves stops there."
  def out?({x, y}), do: x < -6 or x > @width + 6 or y < -6 or y > @height + 6

  @doc """
  A point just out of the box, at a side of the box (`:low_x`, `:high_x`,
  `:low_y` or `:high_y`), at a random place along it: a flock comes into
  the sky there.
  """
  def entry(:low_x), do: {-4.0, 12.0 + :rand.uniform() * 66}
  def entry(:high_x), do: {@width + 4.0, 12.0 + :rand.uniform() * 66}
  def entry(:low_y), do: {16.0 + :rand.uniform() * 128, -4.0}
  def entry(:high_y), do: {16.0 + :rand.uniform() * 128, @height + 4.0}

  @doc "The point out of the box past the side that is nearest to a point: a drone that leaves flies there."
  def exit({x, y}) do
    [{x, {-14.0, y}}, {@width - x, {@width + 14.0, y}}, {y, {x, -14.0}}, {@height - y, {x, @height + 14.0}}]
    |> Enum.min_by(&elem(&1, 0))
    |> elem(1)
  end

  @doc "Random points of the sky for a leader: each one 30 or more from the point before it, when it can be."
  def stations(count, from) do
    {points, _last} =
      Enum.reduce(1..count//1, {[], from}, fn _, {points, last} ->
        point = station(last, 20)
        {[point | points], point}
      end)

    Enum.reverse(points)
  end

  defp station(from, tries) do
    point = {18.0 + :rand.uniform() * 124, 14.0 + :rand.uniform() * 62}
    if tries == 0 or :boids_vec.dist(point, from) >= 30, do: point, else: station(from, tries - 1)
  end

  @doc """
  The rules of a drone for its role and its mode, with their weights.
  `target` is the point of the mode: a point of the sky (a leader that
  cruises), its place (a leader that calls its flock), the point of a
  shot (a drone that scatters), or a point out of the box (a drone that
  leaves). `alert` multiplies the weight of `dodge`.
  """
  def rules(:leader, :cruise, %{target: station, alert: alert}),
    do: [
      {:arrive, 2.0, %{target: station, slow_radius: 10.0}},
      {:wander, 0.6},
      dodge(alert, 9.0),
      {:separation, 1.0, %{radius: 10.0, groups: [:leaders]}},
      {:contain, 2.0, %{margin: 8.0}}
    ]

  def rules(:leader, :call, %{target: place, alert: alert}),
    do: [{:arrive, 3.0, %{target: place, slow_radius: 6.0}}, dodge(alert, 9.0), {:contain, 2.0, %{margin: 8.0}}]

  def rules(:leader, :leave, %{target: exit, alert: alert}),
    do: [{:arrive, 2.0, %{target: exit, slow_radius: 1.0}}, {:wander, 0.3}, dodge(alert, 9.0)]

  def rules(:drone, :flock, %{alert: alert}),
    do: [
      follow(2.5, 3.0, 3.0),
      {:separation, 1.5, %{radius: 3.0, groups: [:drones, :leaders]}},
      dodge(alert, 8.0),
      {:wander, 0.4},
      {:contain, 2.0, %{margin: 6.0}}
    ]

  def rules(:drone, :scatter, %{target: point}),
    do: [
      {:flee, 3.0, %{target: point, radius: 20.0}},
      {:separation, 2.0, %{radius: 5.0, groups: [:drones]}},
      {:contain, 2.0, %{margin: 6.0}}
    ]

  def rules(:drone, :rejoin, %{alert: alert}),
    do: [
      follow(4.0, 5.0, 4.0),
      {:separation, 1.5, %{radius: 3.0, groups: [:drones, :leaders]}},
      dodge(alert, 8.0),
      {:contain, 2.0, %{margin: 6.0}}
    ]

  def rules(:drone, :lost, %{alert: alert}),
    do: [
      {:wander, 1.5, %{jitter: 3.0}},
      {:separation, 1.2, %{radius: 4.0, groups: [:drones]}},
      dodge(alert / 2, 8.0),
      {:contain, 2.0, %{margin: 6.0}}
    ]

  def rules(:drone, :leave, %{target: exit}),
    do: [
      follow(2.0, 6.0, 4.0),
      {:arrive, 1.0, %{target: exit, slow_radius: 1.0}},
      {:separation, 1.0, %{radius: 3.0, groups: [:drones]}}
    ]

  def rules(:racer_lead, _mode, %{target: exit, alert: alert}),
    do: [{:arrive, 2.0, %{target: exit, slow_radius: 1.0}}, dodge(alert / 2, 6.0)]

  def rules(:racer, _mode, %{target: exit, alert: alert}),
    do: [
      follow(3.0, 4.0, 3.0),
      {:arrive, 0.5, %{target: exit, slow_radius: 1.0}},
      {:separation, 1.5, %{radius: 2.5, groups: [:racers]}},
      dodge(alert / 2, 6.0)
    ]

  def rules(:decoy, _mode, _argument),
    do: [
      {:arrive, 2.0, %{target: {:boid, :sight}, slow_radius: 8.0}},
      {:wander, 0.5},
      {:separation, 1.0, %{radius: 3.0, groups: [:decoys]}}
    ]

  defp follow(weight, slow, distance),
    do: {:leader, weight, %{target: {:related, :follows}, distance: distance, slow_radius: slow}}

  defp dodge(alert, radius), do: {:dodge, 6.0 * alert, %{groups: [:sight], radius: radius, horizon: 1.0}}

  @doc """
  The speed of a drone in a mode, as a part of the speed of its flock: a
  drone of a flock is a little faster than its leader, so it keeps up; a
  drone that scatters or goes back to its leader is fast; a lost drone is
  slow.
  """
  def pace(:leader, :leave), do: 1.3
  def pace(:leader, _mode), do: 1.0
  def pace(:drone, :flock), do: 1.25
  def pace(:drone, :scatter), do: 1.7
  def pace(:drone, :rejoin), do: 1.5
  def pace(:drone, :lost), do: 0.6
  def pace(:drone, :leave), do: 1.4
  def pace(:racer_lead, _mode), do: 1.0
  def pace(:racer, _mode), do: 1.15

  @doc "The number of a kind of the page for a group."
  def kind(:sight), do: 0
  def kind(:drones), do: 1
  def kind(:leaders), do: 2
  def kind(:racers), do: 3
  def kind(:decoys), do: 4

  defmodule Sight do
    @moduledoc """
    The sight of the gun. The director sends the point where the person
    aims (`{aim, Point}`), and the sight goes there at each step. Its
    velocity is its move in the last step, at most `@fastest`: the drones
    read it, and `dodge` moves them out of the way of a sight that comes.
    """
    @behaviour :gen_boid

    @fastest 45.0

    @impl true
    def init(_args) do
      {:ok,
       %{
         id: :sight,
         pos: {80.0, 45.0},
         vel: {0.0, 0.0},
         group: :sight,
         perception: 1.0,
         max_speed: 1000.0,
         rules: [],
         state: %{aim: {80.0, 45.0}, from: {80.0, 45.0}, dt: 0.0}
       }}
    end

    # Decide: keep the place before the step, and the time of the step.
    @impl true
    def handle_decide(%{dt: dt}, %{pos: pos, state: state} = boid),
      do: {:ok, %{boid | state: %{state | from: pos, dt: dt}}}

    # Act: the sight is at the aim, and its velocity is its move.
    @impl true
    def handle_act(%{state: %{aim: aim, from: from, dt: dt}} = boid) do
      vel = if dt > 0, do: :boids_vec.scale(:boids_vec.sub(aim, from), 1 / dt), else: {0.0, 0.0}
      vel = if :boids_vec.norm(vel) > @fastest, do: :boids_vec.set_norm(vel, @fastest), else: vel
      {:ok, %{boid | pos: aim, vel: vel}}
    end

    @impl true
    def handle_cast({:aim, point}, %{state: state} = boid), do: {:noreply, %{boid | state: %{state | aim: point}}}
    def handle_cast(_request, boid), do: {:noreply, boid}
  end

  defmodule Drone do
    @moduledoc """
    A balloon drone: a leader (`leader`), a drone of a flock (`drone`), or
    a racer of a bonus flock (`racer_lead` and `racer`). Its role and its
    mode give its rules (`SkyGallery.rules/3`). Its data shows its flock,
    its role and its mode to the director and to the page.

    - A leader flies to its points of the sky one after the other. After
      the last one, it leaves the sky, and tells the director. The
      director sends `call` when a shot scatters its flock (the leader
      holds its place), and `go` when the flock is back. A leader that
      sees the sight near it for some time asks the director for a decoy.
    - A drone follows its leader. The director sends `{scatter, Point}`
      for a shot near it. After the scatter, the drone goes back to its
      leader (`rejoin`), or it is lost when its leader is gone. A lost
      drone leaves the sky after some seconds.
    - The director sends `{leave, Point}` at the end of a round.
    - A drone that leaves stops when it is out of the box, and tells the
      director.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SkyGallery, as: Game

    # The milliseconds of a scatter, of a lost drone before it leaves, and
    # of the sight near a leader before it lets a decoy go.
    @scatter 800
    @lost 5000
    @watch 600
    # The sight is near a leader at this distance or nearer.
    @near 14.0
    # A leader goes to its next point after this time at most.
    @station 9000
    # A drone that goes back to its leader is back at this distance.
    @back 8.0

    @impl true
    def init(%{id: id, pos: pos, role: role, flock: flock, director: director, speed: speed} = args) do
      now = Game.now()
      every = Map.get(args, :decoy_every, 6000)

      state = %{
        director: director,
        speed: speed,
        alert: Map.get(args, :alert, 1.0),
        stations: Map.get(args, :stations, []),
        target: nil,
        since: now,
        watched: 0,
        next_decoy: now + every,
        decoy_every: every,
        entered: Game.inside?(pos)
      }

      {mode, target, state} =
        case role do
          :leader ->
            [first | rest] = state.stations
            {:cruise, first, %{state | stations: rest}}

          :drone ->
            {:flock, nil, state}

          _racer ->
            {:race, Map.fetch!(args, :exit), state}
        end

      group = Map.fetch!(%{leader: :leaders, drone: :drones, racer_lead: :racers, racer: :racers}, role)
      heading = Map.get(args, :heading, :boids_vec.normalize(:boids_vec.sub({80.0, 45.0}, pos)))
      fastest = speed * Game.pace(role, mode)

      {:ok,
       %{
         id: id,
         pos: pos,
         vel: :boids_vec.scale(heading, fastest * 0.8),
         group: group,
         perception: if(role == :leader, do: @near, else: 12.0),
         max_speed: fastest,
         max_force: if(role in [:racer_lead, :racer], do: 60.0, else: 40.0),
         rules: Game.rules(role, mode, %{target: target, alert: state.alert}),
         data: %{flock: flock, role: role, mode: mode},
         state: %{state | target: target}
       }}
    end

    @impl true
    def handle_decide(seen, %{pos: pos, data: %{role: role, mode: mode}, state: state} = boid) do
      boid = if state.entered, do: boid, else: %{boid | state: %{state | entered: Game.inside?(pos)}}
      {:ok, decide(role, mode, seen, boid)}
    end

    # Act: a drone that leaves stops out of the box, after it was in it.
    @impl true
    def handle_act(%{id: id, pos: pos, data: %{mode: mode}, state: %{entered: true} = state} = boid)
        when mode in [:leave, :race] do
      if Game.out?(pos) do
        GenServer.cast(state.director, {:gone, id})
        {:stop, :normal, boid}
      else
        {:ok, boid}
      end
    end

    def handle_act(boid), do: {:ok, boid}

    @impl true
    def handle_cast({:scatter, point}, %{data: %{role: :drone, mode: mode}} = boid)
        when mode in [:flock, :rejoin, :lost],
        do: {:noreply, switch(boid, :scatter, point)}

    # A shot scattered the flock: the leader holds its place, and keeps its
    # point of the sky for later.
    def handle_cast(:call, %{pos: pos, data: %{role: :leader, mode: :cruise}, state: state} = boid),
      do: {:noreply, switch(%{boid | state: %{state | stations: [state.target | state.stations]}}, :call, pos)}

    def handle_cast(:go, %{data: %{role: :leader, mode: :call}, state: %{stations: [next | rest]} = state} = boid),
      do: {:noreply, switch(%{boid | state: %{state | stations: rest}}, :cruise, next)}

    def handle_cast({:leave, exit}, %{pos: pos, data: %{mode: mode}} = boid) when mode not in [:leave, :race],
      do: {:noreply, switch(boid, :leave, exit || Game.exit(pos))}

    def handle_cast(_request, boid), do: {:noreply, boid}

    # A leader: the sight near it, and its next point of the sky.
    defp decide(:leader, mode, %{neighbors: neighbors, dt: dt}, boid) when mode in [:cruise, :call] do
      boid |> watch(neighbors, dt) |> next()
    end

    # A drone that scattered goes back to its leader, or is lost.
    defp decide(:drone, :scatter, seen, %{state: state} = boid) do
      cond do
        Game.now() - state.since < @scatter -> boid
        leader(seen, boid) -> switch(boid, :rejoin, nil)
        true -> switch(boid, :lost, nil)
      end
    end

    # A drone reads the row of its leader from the world, and asks no
    # process: it is back near it, or the leader is gone.
    defp decide(:drone, mode, seen, %{pos: pos} = boid) when mode in [:flock, :rejoin] do
      case leader(seen, boid) do
        nil ->
          switch(boid, :lost, nil)

        %{pos: at} when mode == :rejoin ->
          if :boids_vec.dist(pos, at) <= @back, do: switch(boid, :flock, nil), else: boid

        _row ->
          boid
      end
    end

    defp decide(:drone, :lost, _seen, %{pos: pos, state: state} = boid) do
      if Game.now() - state.since >= @lost, do: switch(boid, :leave, Game.exit(pos)), else: boid
    end

    defp decide(_role, _mode, _seen, boid), do: boid

    # The sight near a leader for some time: the leader asks for a decoy.
    defp watch(%{id: id, pos: pos, state: state} = boid, neighbors, dt) do
      near = Enum.any?(neighbors, &(&1.group == :sight and &1.dist <= @near))
      watched = if near, do: state.watched + round(dt * 1000), else: 0
      now = Game.now()

      if watched >= @watch and now >= state.next_decoy do
        GenServer.cast(state.director, {:decoy, id, pos})
        %{boid | state: %{state | watched: 0, next_decoy: now + state.decoy_every}}
      else
        %{boid | state: %{state | watched: watched}}
      end
    end

    # A leader near its point of the sky, or late: its next point, or the
    # leader leaves after the last one.
    defp next(%{pos: pos, data: %{mode: :cruise, flock: flock}, state: state} = boid) do
      if :boids_vec.dist(pos, state.target) < 5.0 or Game.now() - state.since > @station do
        case state.stations do
          [point | rest] ->
            switch(%{boid | state: %{state | stations: rest}}, :cruise, point)

          [] ->
            exit = Game.exit(pos)
            GenServer.cast(state.director, {:leaving, flock, exit})
            switch(boid, :leave, exit)
        end
      else
        boid
      end
    end

    defp next(boid), do: boid

    # The row of the leader of a drone: its relation, and the world.
    defp leader(%{related: related, lookup: lookup}, %{id: id}) do
      with [leader | _] <- related.(id, :follows),
           {:ok, row} <- lookup.(leader) do
        row
      else
        _ -> nil
      end
    end

    # A new mode: its rules, its speed, and the time in the mode from 0.
    defp switch(%{data: %{role: role} = data, state: state} = boid, mode, target) do
      rules = Game.rules(role, mode, %{target: target, alert: state.alert})
      boid = :boids_boid.update(boid, %{rules: rules, max_speed: state.speed * Game.pace(role, mode)})
      %{boid | data: %{data | mode: mode}, state: %{state | target: target, since: Game.now()}}
    end
  end

  defmodule Decoy do
    @moduledoc """
    A decoy balloon. A leader lets it go when the sight waits near the
    leader. It goes to the sight (`arrive` with the target `{boid,
    sight}`), so it draws the aim, and it does not dodge the sight. After
    its life (`life`, milliseconds), it stops, and tells the director.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.SkyGallery, as: Game

    @impl true
    def init(%{id: id, pos: pos, life: life, director: director}) do
      {:ok,
       %{
         id: id,
         pos: pos,
         vel: {0.0, 0.0},
         group: :decoys,
         perception: 6.0,
         max_speed: 7.0,
         max_force: 20.0,
         rules: Game.rules(:decoy, :draw, nil),
         data: %{until: Game.now() + life, life: life},
         state: %{director: director}
       }}
    end

    @impl true
    def handle_act(%{id: id, data: %{until: until}, state: %{director: director}} = boid) do
      if Game.now() >= until do
        GenServer.cast(director, {:gone, id})
        {:stop, :normal, boid}
      else
        {:ok, boid}
      end
    end
  end

  defmodule Director do
    @moduledoc """
    The process of the game: the rounds and their time, the flocks, the
    gun and the score.

    - At the start of a round, the sky is empty. The director keeps the
      number of flocks of the round in the sky: a new flock comes in at a
      side of the box, 1.5 seconds after the last one. Each drone of a
      flock gets the relation `follows` to its leader. A bonus flock
      crosses the sky at the times of the round.
    - A shot (a point of the world) hits the boid nearest to it, on the
      way of the boid in the last moments (`SkyGallery.gap/4`). The
      director removes that boid, and counts its points. A shot that
      misses costs a shot too.
    - A shot scatters the drones near it (`{scatter, Point}`), and their
      leader calls them back (`call`, then `go` when 3 of 4 are back, after
      1.2 seconds at least). A hit on a leader scatters all its flock, and
      the flock is lost.
    - After the time of a round, the flocks leave. The person made the
      goal of the round, or the game is over.
    """
    use GenServer
    alias BoidsExamples.Games.SkyGallery, as: Game
    alias BoidsExamples.Games.SkyGallery.{Decoy, Drone, Sight}

    # The groups that a shot can hit.
    @targets [:drones, :leaders, :racers, :decoys]
    # The boids of a scene at most (the sight too).
    @most 56
    # A leader calls its flock for this time at least (the drones scatter
    # first) and at most, and a drone at this distance from it is back.
    @shortest 1200
    @calling 4000
    @near 9.0
    # The life of a decoy.
    @decoy 5000

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})

    @doc """
    Start a flock now (for a test): `pos`, `stations` (a leader) or `exit`
    (a bonus flock with `kind: :racers`), and `size`. The result is the id
    of the leader and the ids of the other drones.
    """
    def flock(director, spec), do: GenServer.call(director, {:flock, spec})

    # --- GenServer -------------------------------------------------------

    # The options are from a test: the rounds and the first round.
    @impl true
    def init({space, options}) do
      # The director stops with the world.
      Process.monitor(space.owner)
      {:ok, sight} = :gen_boid.start(space, Sight, %{})

      state = %{
        space: space,
        rounds: Map.get(options, :rounds, Game.rounds()),
        number: 0,
        round: nil,
        state: :play,
        t0: 0,
        score: 0,
        points: 0,
        best: 0,
        ammo: Game.shots(),
        seq: 0,
        fired: 0,
        hits: 0,
        aim: {80.0, 45.0},
        sight: sight,
        flocks: %{},
        owners: %{},
        decoys: %{},
        count: 0,
        next_flock: 0,
        bonus: [],
        events: [],
        eseq: 0
      }

      send(self(), :tick)
      {:ok, start_round(state, Map.get(options, :round, 1))}
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, show(state), state}

    def handle_call({:flock, spec}, _from, %{round: round} = state) do
      state = start_flock(state, Map.merge(%{size: round.size, kind: :flock}, spec))
      %{leader: leader, members: members} = Map.fetch!(state.flocks, state.count)
      {:reply, {leader, Map.keys(members) -- [leader]}, state}
    end

    @impl true
    def handle_cast({:input, message}, state) when is_map(message) do
      {:noreply, state |> aim(message) |> reload(message) |> shots(message) |> fire(message) |> go(message)}
    end

    # A leader asks for a decoy: the director starts it, while the sky has
    # fewer decoys than the round permits.
    def handle_cast({:decoy, _leader, pos}, %{state: :play, round: round} = state)
        when map_size(state.decoys) < round.decoys do
      id = {:decoy, state.count + 1}
      {:ok, pid} = :gen_boid.start(state.space, Decoy, %{id: id, pos: pos, life: @decoy, director: self()})
      state = %{state | count: state.count + 1, decoys: Map.put(state.decoys, id, pid)}
      {:noreply, event(state, :decoy, pos, 0, 0)}
    end

    # A leader leaves the sky after its last point: its drones go with it.
    def handle_cast({:leaving, key, exit}, state) do
      case state.flocks do
        %{^key => flock} ->
          for {id, pid} <- flock.members, id != flock.leader, do: :gen_boid.cast(pid, {:leave, exit})
          {:noreply, keep(state, key, %{flock | leaving: true, call: nil})}

        _ ->
          {:noreply, state}
      end
    end

    # A boid stopped: a drone out of the box, or a decoy at the end of its life.
    def handle_cast({:gone, id}, state) do
      state = %{state | decoys: Map.delete(state.decoys, id)}

      case state.owners do
        %{^id => key} ->
          flock = Map.fetch!(state.flocks, key)

          flock = %{
            flock
            | members: Map.delete(flock.members, id),
              leader: if(flock.leader == id, do: nil, else: flock.leader)
          }

          {:noreply, keep(%{state | owners: Map.delete(state.owners, id)}, key, flock)}

        _ ->
          {:noreply, state}
      end
    end

    def handle_cast(_message, state), do: {:noreply, state}

    @impl true
    def handle_info(:tick, state) do
      Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
      now = Game.now()
      {:noreply, state |> clock(now) |> arrive(now) |> bonus(now) |> regroup(now)}
    end

    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    # --- The input of the page ---------------------------------------------

    # The point where the person aims: the sight goes there.
    defp aim(state, %{"aim" => [x, y]}) when is_number(x) and is_number(y) do
      point = Game.clamp({x, y})
      :gen_boid.cast(state.sight, {:aim, point})
      %{state | aim: point}
    end

    defp aim(state, _message), do: state

    defp reload(%{state: :play} = state, %{"reload" => true}) do
      if state.ammo < Game.shots(), do: event(%{state | ammo: Game.shots()}, :reload, state.aim, 0, 0), else: state
    end

    defp reload(state, _message), do: state

    # The shots of the page: [number, x, y]. The page sends its last shots
    # again with each message, so the director takes only the new numbers.
    defp shots(state, %{"shots" => list}) when is_list(list) do
      list
      |> Enum.take(-8)
      |> Enum.reduce(state, fn
        [seq, x, y], acc when is_integer(seq) and seq > acc.seq and is_number(x) and is_number(y) ->
          shoot(%{acc | seq: seq}, Game.clamp({x, y}))

        _shot, acc ->
          acc
      end)
    end

    defp shots(state, _message), do: state

    # The key fire (the space bar, a button of a controller): a shot at the
    # sight.
    defp fire(state, %{"fire" => true}), do: shoot(state, state.aim)
    defp fire(state, _message), do: state

    # The next round after a round that is clear, or the first round again.
    defp go(%{state: :clear} = state, %{"go" => true}), do: start_round(state, state.number + 1)
    defp go(%{state: done} = state, %{"go" => true}) when done in [:over, :won], do: start_round(%{state | score: 0}, 1)
    defp go(state, _message), do: state

    # --- The gun -------------------------------------------------------------

    defp shoot(%{state: :play, ammo: 0} = state, point), do: event(state, :empty, point, 0, 0)

    defp shoot(%{state: :play, space: space} = state, point) do
      rows = :boids.snapshot(space, :local)
      rewind = Game.rewind()
      state = %{state | ammo: state.ammo - 1, fired: state.fired + 1}

      hits =
        for %{group: group, pos: pos, vel: vel} = row <- rows,
            group in @targets,
            gap <- [Game.gap(point, pos, vel, rewind)],
            gap <= Game.reach(group),
            do: {gap, row}

      case hits do
        [] ->
          state |> event(:miss, point, 0, 0) |> startle(rows, point)

        _ ->
          {_gap, row} = Enum.min_by(hits, &elem(&1, 0))
          state |> hit(row) |> startle(List.delete(rows, row), point)
      end
    end

    defp shoot(state, _point), do: state

    defp hit(%{space: space} = state, %{id: id, group: group, pos: pos} = row) do
      # The boid can stop in this time (a decoy at the end of its life).
      _ = :boids.remove(space, id)
      points = Game.points(group)
      state = %{score(state, points) | hits: state.hits + 1} |> event(:hit, pos, points, Game.kind(group))
      if group == :decoys, do: %{state | decoys: Map.delete(state.decoys, id)}, else: down(state, row)
    end

    # A drone of a flock fell. A leader that falls leaves its flock lost:
    # all of it scatters. The last drone of a flock that the gun took all
    # of gives more points.
    defp down(state, %{id: id, group: group, pos: pos}) do
      case state.owners do
        %{^id => key} ->
          flock = Map.fetch!(state.flocks, key)
          flock = %{flock | members: Map.delete(flock.members, id), shot: flock.shot + 1}
          flock = if group == :leaders, do: lose(flock, pos), else: flock
          state = %{state | owners: Map.delete(state.owners, id)}

          state =
            if flock.shot == flock.size,
              do: state |> score(Game.all()) |> event(:all, pos, Game.all(), 0),
              else: state

          keep(state, key, flock)

        _ ->
          state
      end
    end

    defp lose(flock, point) do
      for {_id, pid} <- flock.members, do: :gen_boid.cast(pid, {:scatter, point})
      %{flock | leader: nil, lost: true, call: nil}
    end

    # A shot scatters the drones near it, and their leaders call them back.
    defp startle(state, rows, point) do
      near =
        for %{group: :drones, pos: pos, pid: pid, data: %{flock: key, mode: mode}} <- rows,
            mode in [:flock, :rejoin, :lost],
            :boids_vec.dist(pos, point) <= Game.startle() do
          :gen_boid.cast(pid, {:scatter, point})
          key
        end

      near |> Enum.uniq() |> Enum.reduce(state, &call/2)
    end

    defp call(key, state) do
      case state.flocks do
        %{^key => %{kind: :flock, leader: leader, call: nil, leaving: false} = flock} when leader != nil ->
          :gen_boid.cast(Map.fetch!(flock.members, leader), :call)
          keep(state, key, %{flock | call: Game.now()})

        _ ->
          state
      end
    end

    # The flocks that call: a flock that is back (3 drones of 4 near the
    # leader) after the scatter, or that called for long enough, goes on.
    defp regroup(state, now) do
      Enum.reduce(state.flocks, state, fn
        {key, %{call: at, leader: leader} = flock}, acc when is_integer(at) and leader != nil ->
          if now - at >= @calling or (now - at >= @shortest and back?(acc.space, flock)) do
            :gen_boid.cast(Map.fetch!(flock.members, leader), :go)
            keep(acc, key, %{flock | call: nil})
          else
            acc
          end

        _flock, acc ->
          acc
      end)
    end

    defp back?(space, %{leader: leader, members: members}) do
      case :boids.lookup(space, leader) do
        {:ok, %{pos: at}} ->
          far =
            for {id, _pid} <- members,
                id != leader,
                {:ok, %{pos: pos}} <- [:boids.lookup(space, id)],
                do: :boids_vec.dist(pos, at)

          Enum.count(far, &(&1 <= @near)) >= 0.75 * length(far)

        _ ->
          true
      end
    end

    # --- The rounds and the flocks -------------------------------------------

    # Start a round: an empty sky (but the sight), and a full gun.
    defp start_round(%{space: space} = state, number) do
      for %{id: id} <- :boids.snapshot(space, :local), id != :sight, do: :boids.remove(space, id)
      round = Enum.at(state.rounds, number - 1)
      now = Game.now()

      %{
        state
        | number: number,
          round: round,
          state: :play,
          t0: now,
          points: 0,
          ammo: Game.shots(),
          flocks: %{},
          owners: %{},
          decoys: %{},
          next_flock: now + 500,
          bonus: round.bonus,
          events: []
      }
    end

    # The end of the time of a round: the flocks leave.
    defp clock(%{state: :play, round: round, t0: t0} = state, now) do
      if now - t0 >= round.length, do: finish(state), else: state
    end

    defp clock(state, _now), do: state

    defp finish(%{points: points, round: %{goal: goal}} = state) do
      result =
        cond do
          points < goal -> :over
          state.number >= length(state.rounds) -> :won
          true -> :clear
        end

      flocks =
        Map.new(state.flocks, fn {key, flock} ->
          exit =
            case flock.leader && :boids.lookup(state.space, flock.leader) do
              {:ok, %{pos: pos}} -> Game.exit(pos)
              _ -> nil
            end

          for {_id, pid} <- flock.members, do: :gen_boid.cast(pid, {:leave, exit})
          {key, %{flock | leaving: true, call: nil}}
        end)

      %{state | state: result, flocks: flocks}
    end

    # A new flock, while the sky has fewer flocks than the round.
    defp arrive(%{state: :play, round: round, next_flock: at} = state, now) when now >= at do
      active = Enum.count(state.flocks, fn {_key, f} -> f.kind == :flock and f.leader != nil and not f.leaving end)

      if active < round.flocks and boids(state) + round.size + 1 <= @most do
        pos = Game.entry(Enum.random([:low_x, :high_x, :low_y, :high_y]))

        state =
          start_flock(state, %{kind: :flock, pos: pos, size: round.size, stations: Game.stations(round.stations, pos)})

        %{state | next_flock: now + 1500}
      else
        state
      end
    end

    defp arrive(state, _now), do: state

    # A bonus flock at its time: it crosses the sky from a side to the
    # other.
    defp bonus(%{state: :play, bonus: [at | rest], t0: t0} = state, now) when now - t0 >= at do
      state = %{state | bonus: rest}

      if boids(state) + 4 <= @most do
        side = Enum.random([:low_x, :high_x])
        {x, y} = Game.entry(side)
        exit = {if(side == :low_x, do: 174.0, else: -14.0), min(max(y + :rand.uniform() * 40 - 20, 10.0), 80.0)}
        start_flock(state, %{kind: :racers, pos: {x, y}, size: 3, exit: exit})
      else
        state
      end
    end

    defp bonus(state, _now), do: state

    defp boids(state), do: map_size(state.owners) + map_size(state.decoys) + 1

    # A flock: its leader, then its drones behind it, each with the
    # relation follows to the leader.
    defp start_flock(%{space: space, round: round} = state, spec) do
      key = state.count + 1
      racers = spec.kind == :racers
      {lead, role} = if racers, do: {:racer_lead, :racer}, else: {:leader, :drone}
      %{pos: pos, size: size} = spec
      to = if racers, do: spec.exit, else: hd(spec.stations)
      heading = :boids_vec.normalize(:boids_vec.sub(to, pos))

      common = %{
        flock: key,
        director: self(),
        speed: if(racers, do: Game.racer(), else: round.speed),
        alert: round.alert,
        decoy_every: round.decoy_every,
        heading: heading,
        exit: Map.get(spec, :exit)
      }

      leader = {lead, key}
      args = Map.merge(common, %{id: leader, pos: pos, role: lead, stations: Map.get(spec, :stations, [])})
      {:ok, leader_pid} = :gen_boid.start(space, Drone, args)

      members =
        for k <- 1..size//1, into: %{leader => leader_pid} do
          id = {role, key, k}
          jitter = {:rand.uniform() * 3 - 1.5, :rand.uniform() * 3 - 1.5}
          at = pos |> :boids_vec.sub(:boids_vec.scale(heading, 2.5 * k)) |> :boids_vec.add(jitter)
          {:ok, pid} = :gen_boid.start(space, Drone, Map.merge(common, %{id: id, pos: at, role: role}))
          :ok = :boids.relate(space, id, :follows, leader)
          {id, pid}
        end

      flock = %{
        kind: spec.kind,
        leader: leader,
        members: members,
        size: map_size(members),
        shot: 0,
        call: nil,
        leaving: racers,
        lost: false
      }

      owners = Enum.reduce(Map.keys(members), state.owners, &Map.put(&2, &1, key))
      %{state | count: key, flocks: Map.put(state.flocks, key, flock), owners: owners}
    end

    # A flock with no drone is gone.
    defp keep(state, key, %{members: members}) when map_size(members) == 0,
      do: %{state | flocks: Map.delete(state.flocks, key)}

    defp keep(state, key, flock), do: %{state | flocks: Map.put(state.flocks, key, flock)}

    defp score(state, points) do
      score = state.score + points
      %{state | score: score, points: state.points + points, best: max(state.best, score)}
    end

    # --- The page --------------------------------------------------------------

    # The last events, for the effects of the page: a hit (with its points
    # and the kind of the boid), a flock that the gun took all of, a miss,
    # a shot with no shots left, a load of the gun, and a decoy that a
    # leader lets go. Each one has a number, so the page draws it one time.
    defp event(state, kind, {x, y}, points, extra) do
      seq = state.eseq + 1
      item = [seq, kind, Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), points, extra]
      %{state | eseq: seq, events: Enum.take([item | state.events], 10)}
    end

    defp show(%{round: round} = state) do
      left = left(state)

      %{
        r: [
          ["Round", "#{state.number} of #{length(state.rounds)}"],
          ["Score", state.score],
          ["Goal", "#{state.points} of #{round.goal}"],
          ["Time", "#{left} s"],
          ["Shots", "#{state.ammo} of #{Game.shots()}"]
        ],
        x: %{
          state: state.state,
          round: state.number,
          rounds: length(state.rounds),
          name: round.name,
          goal: round.goal,
          points: state.points,
          score: state.score,
          best: state.best,
          left: left,
          ammo: state.ammo,
          shots: Game.shots(),
          fired: state.fired,
          hits: state.hits,
          seq: state.seq,
          events: state.events
        }
      }
    end

    defp left(%{state: :play, t0: t0, round: round}), do: max(0, div(round.length - (Game.now() - t0) + 999, 1000))
    defp left(_state), do: 0
  end

  # --- The scene ---------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: the rounds and the first round.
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
      # The page draws the sight where the person aims, at once: the boid
      # of the sight has no shape of its own on the field.
      %{name: "sight", shape: "sight", color: "warm", size: 3.0},
      %{name: "drones", shape: "drone", color: "cool", size: 2.2},
      %{name: "leaders", shape: "leader", color: "gold", size: 2.8},
      %{name: "racers", shape: "racer", color: "leaf", size: 1.9},
      %{name: "decoys", shape: "decoy", color: "plum", size: 2.4}
    ]
  end

  @impl true
  def header(_scene), do: %{ground: "grass"}

  # The size of a drone is its mode: 0 in its flock, 1 when it scatters,
  # 2 when it goes back to its leader, 3 when it is lost, 4 when it
  # leaves. The size of a leader is 1 while it calls its flock. The size
  # of a decoy is its life, from 10 to 0.
  @impl true
  def look(_scene, %{group: :sight}), do: {0, 0.0, 0}

  def look(_scene, %{group: :drones, vel: vel, data: %{mode: mode}}),
    do: {1, BoidsExamples.Scene.angle(vel), Map.get(%{flock: 0, scatter: 1, rejoin: 2, lost: 3, leave: 4}, mode, 0)}

  def look(_scene, %{group: :leaders, vel: vel, data: %{mode: mode}}),
    do: {2, BoidsExamples.Scene.angle(vel), if(mode == :call, do: 1, else: 0)}

  def look(_scene, %{group: :racers, vel: vel, data: %{role: role}}),
    do: {3, BoidsExamples.Scene.angle(vel), if(role == :racer_lead, do: 1, else: 0)}

  def look(_scene, %{group: :decoys, vel: vel, data: %{until: until, life: life}}),
    do: {4, BoidsExamples.Scene.angle(vel), round(10 * max(0, until - now()) / life)}

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
