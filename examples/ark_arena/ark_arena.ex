defmodule BoidsExamples.Games.ArkArena do
  @moduledoc """
  Ark Arena: an arena shooter with two sticks. The person drives a rover
  in an arena of sand: the left stick moves it, and the right stick aims
  and fires while it is held. A shake of the phone sends a shockwave.
  Waves of hordes come in from the sides of the arena, and herds of goats
  graze in it. Touch a goat to save it: each goat of a wave gives 100
  points more than the goat before it. A horde that reaches a goat takes
  it. The third hit on the rover ends the game, and the game is won after
  the last wave.

  Each thing that moves is a boid (`gen_boid`):

  - `Rover`: the boid of the person. Its force is a rule of its own (a
    function): the velocity of the left stick. It fires in the direction
    of the right stick, and it starts the shockwaves.
  - `Sight`: the aim of the rover, a boid 12 units in front of the rover.
    Its force is a rule of its own that keeps it there.
  - `Shot`: it flies in a line for a short time, and tells the horde that
    it hits.
  - `Shockwave`: a ring that grows from the rover, and hits each horde
    that it reaches.
  - `Horde`: a grunt or a runner. The grunts hunt the rover in packs
    (`pursue`, `separation` and `cohesion`), and take the goats that are
    near. The runners are fast: they hunt the rover too, and `evade` its
    sight, so they come from the flanks.
  - `Splitter`: a hit makes two smaller splitters of it: it becomes
    smaller, and starts one more splitter, which makes the relation
    `made_by` to it. A splitter with a maker follows it with the rule
    `leader`. A splitter whose maker is gone hunts the rover.
  - `Goat`: the goats of a herd `flee` the hordes, and keep together with
    `cohesion`, `alignment` and `separation`.

  The `Director` is the process of a game: the waves, the score, the hull
  of the rover and its shockwaves.
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "ark-arena",
      title: "Ark Arena",
      tag: "Two sticks",
      pitch:
        "Drive a rover in an arena with two thumbs: one moves it, and one aims and fires. Hordes come in waves from the sides. Save the goats of the herds before a horde takes them, and shake the phone for a shockwave.",
      shows:
        "pursue in packs with separation and cohesion, evade of a boid that moves (the sight of the rover), herds that flee and keep together with cohesion and alignment, a boid that starts boids (a hit splits a splitter), a relation to the boid that made it with the rule leader, and boids that a person controls with rules that are functions.",
      icon:
        ~S(<circle class="fill-cool" cx="22" cy="31" r="17" opacity="0.15"/><circle class="fill-cool" cx="22" cy="31" r="7"/><path class="fill-cool" d="M20.5 29 L31.5 20.5 L34 23.5 L23.5 32.5 Z"/><circle class="fill-gold" cx="39" cy="17" r="2"/><circle class="fill-gold" cx="45" cy="12" r="2"/><path class="fill-warm" d="M46 36 L48 40 L52 39 L50 43 L53 46 L49 47 L48 51 L45 48 L41 50 L42 46 L39 43 L43 42 Z"/><ellipse class="fill-fur" cx="9" cy="48" rx="5" ry="3.2"/><circle class="fill-fur" cx="14.5" cy="45.5" r="2.2"/>),
      order: 190
    }
  end

  @width 160.0
  @height 90.0
  @kinds [:rover, :sight, :shots, :grunts, :runners, :splitters, :goats, :waves]
  @hordes [:grunts, :runners, :splitters]

  @doc "The box of the arena: 160 by 90 units."
  def box, do: {@width, @height}

  @doc "The groups of the hordes."
  def hordes, do: @hordes

  @doc """
  The waves of a game: the packs of hordes, in the order in which they
  come, and the goats of the herd that comes with the wave. A splitter
  starts with the size 3, so it makes 4 splitters of the size 1.
  """
  def waves do
    [
      %{packs: [grunts: 4, grunts: 4, grunts: 5], herd: 5},
      %{packs: [grunts: 4, runners: 3, grunts: 5, runners: 3], herd: 5},
      %{packs: [grunts: 5, splitters: 1, runners: 4, grunts: 5, splitters: 1], herd: 6},
      %{packs: [grunts: 6, runners: 4, splitters: 2, grunts: 6, runners: 4], herd: 6},
      %{packs: [grunts: 6, splitters: 2, runners: 5, grunts: 7, splitters: 1, runners: 5], herd: 6},
      %{packs: [grunts: 7, runners: 5, splitters: 2, grunts: 7, runners: 6, splitters: 2, grunts: 8], herd: 6}
    ]
  end

  @doc "The distance from the middle of a boid to its edge, for a touch."
  def reach(%{group: :grunts}), do: 1.5
  def reach(%{group: :runners}), do: 1.3
  def reach(%{group: :splitters, data: size}) when is_number(size), do: 0.7 + 0.5 * size
  def reach(%{group: :rover}), do: 1.8
  def reach(_other), do: 1.0

  @doc "A vector of the length 1 in the direction of an angle."
  def direction(angle), do: {:math.cos(angle), :math.sin(angle)}

  @doc "A vector with the length `most` at most."
  def limit({x, y} = vector, most) do
    size = :math.sqrt(x * x + y * y)
    if size > most, do: {x * most / size, y * most / size}, else: vector
  end

  defmodule Rover do
    @moduledoc """
    The rover of the person. Its force is a rule of its own (`drive/3`):
    the velocity of the left stick. The right stick gives the aim, and the
    rover fires in that direction while the stick is held. A horde that
    touches the rover hits it: the rover tells the director, the horde
    stops, and the rover is safe for 2 seconds. The rover stays in the
    arena: it has no rule for that, it stops at the sides.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.ArkArena, as: Game

    @speed 20.0
    # The seconds between two shots, the speed of a shot and its life.
    @every 0.12
    @shot_speed 50.0
    @shot_life 0.65
    # The seconds that the rover is safe after a hit.
    @safe 2.0
    # The rover keeps this far from a side of the arena.
    @edge 1.5

    @impl true
    def init(%{director: director, space: space} = args) do
      state = %{
        director: director,
        space: space,
        move: {0.0, 0.0},
        aim: 0.0,
        fire: false,
        wait: 0.0,
        safe: Map.get(args, :safe, @safe),
        shoot: false,
        blasts: []
      }

      {:ok,
       %{
         id: :rover,
         pos: Map.get(args, :pos, {80.0, 45.0}),
         vel: {0.0, 0.0},
         group: :rover,
         perception: 6,
         max_speed: @speed,
         max_force: 400,
         rules: [{&Rover.drive/3, 1.0}],
         state: state,
         data: show(state)
       }}
    end

    @doc """
    The force of the rover, a rule that is a function: to the velocity of
    the left stick. The gain is lower for a long step, so the rover does
    not go past that velocity.
    """
    def drive(%{vel: vel, state: %{move: {mx, my}}}, _neighbors, seen) do
      dt = Map.get(seen, :dt, 0.0)
      gain = if dt > 0, do: min(8.0, 0.9 / dt), else: 8.0
      :boids_vec.scale(:boids_vec.sub({mx * @speed, my * @speed}, vel), gain)
    end

    # Decide: the hits of the hordes that touch the rover, and the shots.
    @impl true
    def handle_decide(%{neighbors: neighbors, dt: dt, lookup: lookup}, %{pos: pos, state: state} = boid) do
      state = %{state | wait: state.wait - dt, safe: max(state.safe - dt, 0.0)}
      touching = Enum.filter(neighbors, &(&1.group in Game.hordes() and &1.dist <= Game.reach(boid) + Game.reach(&1)))

      state =
        if touching != [] and state.safe <= 0 do
          GenServer.cast(state.director, {:hit, pos})
          for horde <- touching, {:ok, %{pid: pid}} <- [lookup.(horde.id)], do: :gen_boid.cast(pid, :crash)
          %{state | safe: @safe}
        else
          state
        end

      # One shot each 0.12 second on average, at most one in a step.
      state =
        cond do
          state.fire and state.wait <= 0 -> %{state | wait: max(state.wait, -@every) + @every, shoot: true}
          state.wait < 0 -> %{state | wait: 0.0}
          true -> state
        end

      {:ok, %{boid | state: state, data: show(state)}}
    end

    # Act: stay in the arena, then start a shot and a shockwave.
    @impl true
    def handle_act(%{pos: {x, y}, vel: {vx, vy}, state: state} = boid) do
      {width, height} = Game.box()
      {x, vx} = inside(x, vx, width)
      {y, vy} = inside(y, vy, height)
      pos = {x, y}

      if state.shoot do
        forward = Game.direction(state.aim)
        from = :boids_vec.add(pos, :boids_vec.scale(forward, 2.2))
        shot = %{pos: from, vel: :boids_vec.scale(forward, @shot_speed), life: @shot_life}
        {:ok, _} = :gen_boid.start(state.space, Game.Shot, shot)
      end

      for strength <- state.blasts do
        {:ok, _} = :gen_boid.start(state.space, Game.Shockwave, %{pos: pos, strength: strength})
      end

      {:ok, %{boid | pos: pos, vel: {vx, vy}, state: %{state | shoot: false, blasts: []}}}
    end

    # A part of the position at a side of the arena: the rover stops there.
    defp inside(value, speed, size) do
      cond do
        value < @edge -> {@edge, max(speed, 0.0)}
        value > size - @edge -> {size - @edge, min(speed, 0.0)}
        true -> {value, speed}
      end
    end

    # The sticks of the person: the velocity, the aim (nil keeps the aim)
    # and the trigger.
    @impl true
    def handle_cast({:controls, move, aim, fire}, %{state: state} = boid) do
      aim = if aim, do: :math.atan2(elem(aim, 1), elem(aim, 0)), else: state.aim
      {:noreply, %{boid | state: %{state | move: move, aim: aim, fire: fire}}}
    end

    def handle_cast({:shockwave, strength}, %{state: state} = boid),
      do: {:noreply, %{boid | state: %{state | blasts: [strength | state.blasts]}}}

    defp show(state), do: %{aim: state.aim, safe: state.safe > 0}
  end

  defmodule Sight do
    @moduledoc """
    The sight of the rover: a boid 12 units in front of the rover, along
    the aim. Its force is a rule of its own (`keep/3`), which reads the
    row of the rover and moves the sight to its place in one step. So the
    sight has the velocity of the aim, and the runners evade it: they
    keep out of the way of the shots.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.ArkArena, as: Game

    @ahead 12.0

    @impl true
    def init(_args) do
      {:ok,
       %{
         id: :sight,
         pos: {80.0 + @ahead, 45.0},
         vel: {0.0, 0.0},
         group: :sight,
         perception: 0,
         max_speed: 500,
         max_force: 1.0e6,
         rules: [{&Sight.keep/3, 1.0}]
       }}
    end

    @doc "The distance from the rover to its sight."
    def ahead, do: @ahead

    @doc "The force that moves the sight to its place in front of the rover in one step."
    def keep(%{pos: pos, vel: vel}, _neighbors, %{dt: dt, lookup: lookup}) when dt > 0 do
      case lookup.(:rover) do
        {:ok, %{pos: rover, data: %{aim: aim}}} ->
          place = :boids_vec.add(rover, :boids_vec.scale(Game.direction(aim), @ahead))
          wanted = :boids_vec.scale(:boids_vec.sub(place, pos), 1 / dt)
          :boids_vec.scale(:boids_vec.sub(wanted, vel), 1 / dt)

        _no_rover ->
          :boids_vec.scale(vel, -1 / dt)
      end
    end

    def keep(_boid, _neighbors, _seen), do: {0.0, 0.0}
  end

  defmodule Shot do
    @moduledoc """
    A shot flies in a line for its life in seconds (`life`). Before each
    move, it looks for a horde near the line of the move: it tells that
    horde `hit`, and stops.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.ArkArena, as: Game

    @impl true
    def init(%{pos: pos, vel: vel, life: life}) do
      speed = :boids_vec.norm(vel)

      {:ok,
       %{
         pos: pos,
         vel: vel,
         group: :shots,
         perception: 9,
         rules: [],
         min_speed: speed,
         max_speed: speed,
         state: %{life: life}
       }}
    end

    @impl true
    def handle_decide(%{neighbors: neighbors, dt: dt, lookup: lookup}, %{vel: vel, state: %{life: life}} = boid) do
      case Enum.find(neighbors, &(&1.group in Game.hordes() and near_move?(&1, vel, dt))) do
        nil when life <= 0 ->
          {:stop, :normal, boid}

        nil ->
          {:ok, %{boid | state: %{life: life - dt}}}

        target ->
          # The id of a boid is not its process: the row of the boid has it.
          with {:ok, %{pid: pid}} <- lookup.(target.id), do: :gen_boid.cast(pid, :hit)
          {:stop, :normal, boid}
      end
    end

    # The nearest point of the move of this step to the neighbor: a fast
    # shot does not jump over a horde.
    defp near_move?(%{offset: offset} = neighbor, vel, dt) do
      speed2 = :boids_vec.dot(vel, vel)
      t = if speed2 > 0, do: min(max(:boids_vec.dot(offset, vel) / speed2, 0.0), dt), else: 0.0
      :boids_vec.norm(:boids_vec.sub(offset, :boids_vec.scale(vel, t))) <= Game.reach(neighbor) + 0.5
    end
  end

  defmodule Shockwave do
    @moduledoc """
    A shockwave: a ring that grows from the place of the rover for 0.45
    second, to a radius of 12 to 28 units (the strength of the shake). It
    tells each horde that the ring reaches `hit`, one time. Its data is
    the radius now, for the page.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.ArkArena, as: Game

    @grow 0.45

    @doc "The largest radius of a shockwave of a strength from 0 to 1."
    def radius(strength), do: 12.0 + 16.0 * min(max(strength, 0.0), 1.0)

    @impl true
    def init(%{pos: pos, strength: strength}) do
      radius = radius(strength)

      {:ok,
       %{
         pos: pos,
         vel: {0.0, 0.0},
         group: :waves,
         perception: radius + 3,
         max_speed: 0,
         rules: [],
         data: 0.0,
         state: %{age: 0.0, radius: radius, done: MapSet.new()}
       }}
    end

    @impl true
    def handle_decide(%{neighbors: neighbors, dt: dt, lookup: lookup}, %{state: state} = boid) do
      age = state.age + dt
      now = state.radius * min(age / @grow, 1.0)

      reached =
        for %{group: group, id: id} = horde <- neighbors,
            group in Game.hordes(),
            not MapSet.member?(state.done, id),
            horde.dist <= now + Game.reach(horde),
            do: id

      for id <- reached, {:ok, %{pid: pid}} <- [lookup.(id)], do: :gen_boid.cast(pid, :hit)
      done = Enum.reduce(reached, state.done, &MapSet.put(&2, &1))

      if age >= @grow + 0.15,
        do: {:stop, :normal, boid},
        else: {:ok, %{boid | data: Float.round(now, 1), state: %{state | age: age, done: done}}}
    end
  end

  defmodule Horde do
    @moduledoc """
    A grunt or a runner (the argument `kind`).

    - A grunt hunts the rover in a pack: `pursue` of the rover, with
      `separation` from the hordes and `cohesion` with the grunts near
      it. A goat that it sees is a target too (`pursue` of the group
      `goats`, with a larger weight): a pack takes the goats on its way.
    - A runner is fast. It hunts the rover, and it `evade`s the sight of
      the rover (the aim) in a radius of 12 units: it keeps out of the way
      of the shots. In front of the rover, the two rules push against each
      other, and `wander` takes the runner to a side: it comes to the
      rover from a flank, where the sight is farther than 12 units.

    Each one stays in the arena (`contain`). A hit stops it, and it tells
    the director (`down`). A horde that touches the rover stops too
    (`crash`), with no points.
    """
    @behaviour :gen_boid

    @doc "The rules of a kind of horde."
    def rules(:grunts) do
      [
        {:pursue, 3.0, %{target: {:boid, :rover}}},
        {{:pursue, :goats}, 3.5, %{target: {:group, :goats}}},
        {:separation, 1.5, %{radius: 2.6, groups: [:grunts, :runners, :splitters]}},
        {:cohesion, 0.6, %{radius: 12}},
        {:contain, 3.0, %{margin: 4}}
      ]
    end

    def rules(:runners) do
      [
        {:pursue, 2.0, %{target: {:boid, :rover}}},
        {:evade, 4.0, %{target: {:boid, :sight}, radius: 12, max_time: 0.5}},
        {:wander, 1.5},
        {:separation, 2.0, %{radius: 3.0, groups: [:grunts, :runners, :splitters]}},
        {:contain, 3.0, %{margin: 4}}
      ]
    end

    @impl true
    def init(%{kind: kind, pos: pos, vel: vel, speed: speed, director: director}) do
      {:ok,
       %{
         pos: pos,
         vel: vel,
         group: kind,
         perception: if(kind == :runners, do: 16, else: 14),
         max_speed: speed,
         max_force: if(kind == :runners, do: 45, else: 30),
         rules: rules(kind),
         state: %{director: director}
       }}
    end

    @impl true
    def handle_cast(:hit, %{group: group, pos: pos, state: %{director: director}} = boid) do
      GenServer.cast(director, {:down, group, pos})
      {:stop, :normal, boid}
    end

    def handle_cast(:crash, %{group: group, pos: pos, state: %{director: director}} = boid) do
      GenServer.cast(director, {:crash, group, pos})
      {:stop, :normal, boid}
    end
  end

  defmodule Splitter do
    @moduledoc """
    A splitter: a slow blob of the size 3, 2 or 1 (its data). A hit on a
    splitter of the size 1 stops it. A hit on a larger one makes two
    smaller splitters of it: it becomes one size smaller, and starts one
    more splitter of that size, a boid that starts a boid. At its first
    step, the new splitter makes the relation `made_by` to its maker
    (`boids:relate/4`), and follows it with the rule `leader` and the
    target `{related, made_by}`. A family of splitters is a tree of
    relations. When the maker goes, its relations go with it: the
    splitter then hunts the rover alone (`pursue`).
    """
    @behaviour :gen_boid

    @separate {:separation, 1.5, %{radius: 3.0, groups: [:grunts, :runners, :splitters]}}
    @inside {:contain, 3.0, %{margin: 5}}

    @doc "The rules of a splitter that hunts alone (`hunt`), and of one that follows its maker (`follow`)."
    def rules(:hunt), do: [{:pursue, 1.5, %{target: {:boid, :rover}}}, {:wander, 0.8}, @separate, @inside]

    def rules(:follow),
      do: [{:leader, 4.0, %{target: {:related, :made_by}, distance: 3.5, slow_radius: 4.0}}, @separate, @inside]

    @impl true
    def init(%{pos: pos, vel: vel, size: size, speed: speed, director: director, space: space} = args) do
      maker = Map.get(args, :maker)
      mode = if maker, do: :new, else: :hunt

      {:ok,
       %{
         id: Map.get(args, :id, make_ref()),
         pos: pos,
         vel: vel,
         group: :splitters,
         data: size,
         perception: 12,
         max_speed: if(maker, do: speed * 1.5, else: speed),
         max_force: 30,
         rules: rules(if maker, do: :follow, else: :hunt),
         state: %{director: director, space: space, maker: maker, mode: mode, speed: speed}
       }}
    end

    # Decide: at the first step, the relation to the maker. Then follow the
    # maker while it is in the world, and hunt alone when it is gone.
    @impl true
    def handle_decide(_seen, %{id: id, state: %{mode: :new, space: space, maker: maker} = state} = boid) do
      case :boids.relate(space, id, :made_by, maker) do
        :ok -> {:ok, %{boid | state: %{state | mode: :follow}}}
        {:error, _gone} -> {:ok, hunt(boid)}
      end
    end

    def handle_decide(%{related: related}, %{id: id, state: %{mode: :follow}} = boid) do
      if related.(id, :made_by) == [], do: {:ok, hunt(boid)}, else: {:ok, boid}
    end

    def handle_decide(_seen, boid), do: {:ok, boid}

    defp hunt(%{state: state} = boid) do
      boid = :boids_boid.update(boid, %{rules: rules(:hunt), max_speed: state.speed})
      %{boid | state: %{state | mode: :hunt, maker: nil}}
    end

    @impl true
    def handle_cast(:hit, %{data: 1, pos: pos, state: %{director: director}} = boid) do
      GenServer.cast(director, {:down, :splitters, pos})
      {:stop, :normal, boid}
    end

    def handle_cast(:hit, %{id: id, data: size, pos: pos, vel: vel, state: state} = boid) do
      # The new splitter starts at a side of its maker, and goes out.
      side = BoidsExamples.Games.ArkArena.direction(:rand.uniform() * 2 * :math.pi())

      child = %{
        pos: :boids_vec.add(pos, :boids_vec.scale(side, 1.5)),
        vel: :boids_vec.add(vel, :boids_vec.scale(side, 6.0)),
        size: size - 1,
        speed: state.speed,
        director: state.director,
        space: state.space,
        maker: id
      }

      {:ok, _} = :gen_boid.start(state.space, Splitter, child)
      GenServer.cast(state.director, {:split, pos})
      {:noreply, %{boid | data: size - 1}}
    end

    def handle_cast(:crash, %{pos: pos, state: %{director: director}} = boid) do
      GenServer.cast(director, {:crash, :splitters, pos})
      {:stop, :normal, boid}
    end
  end

  defmodule Goat do
    @moduledoc """
    A goat of a herd. It `flee`s each kind of horde that it sees, and keeps
    with its herd (`separation`, `alignment` and `cohesion` with the
    goats), with a little `wander`, in the arena (`contain`). The rover
    that touches it saves it, and a horde that touches it takes it: it
    tells the director, and stops.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.ArkArena, as: Game

    @rules [
      {{:flee, :grunts}, 3.0, %{target: {:group, :grunts}, radius: 12}},
      {{:flee, :runners}, 3.0, %{target: {:group, :runners}, radius: 12}},
      {{:flee, :splitters}, 3.0, %{target: {:group, :splitters}, radius: 12}},
      {:separation, 1.5, %{radius: 2.6, groups: [:goats]}},
      {:alignment, 0.8},
      {:cohesion, 1.0},
      {:wander, 0.5},
      {:contain, 4.0, %{margin: 10}}
    ]

    @doc "The rules of a goat."
    def rules, do: @rules

    @impl true
    def init(%{pos: pos, director: director} = args) do
      {:ok,
       %{
         pos: pos,
         vel: Map.get(args, :vel, :boids_vec.scale(:boids_vec.random_unit(2), 2.0)),
         group: :goats,
         perception: 13,
         max_speed: 8.5,
         max_force: 25,
         rules: @rules,
         state: %{director: director}
       }}
    end

    @impl true
    def handle_decide(%{neighbors: neighbors}, %{pos: pos, state: %{director: director}} = boid) do
      touch = fn group -> Enum.any?(neighbors, &(&1.group in group and &1.dist <= 1.0 + Game.reach(&1))) end

      cond do
        touch.([:rover]) ->
          GenServer.cast(director, {:saved, pos})
          {:stop, :normal, boid}

        touch.(Game.hordes()) ->
          GenServer.cast(director, {:taken, pos})
          {:stop, :normal, boid}

        true ->
          {:ok, boid}
      end
    end
  end

  defmodule Director do
    @moduledoc """
    The process of a game: the waves and their packs, the herds, the
    score, the hull of the rover and its shockwaves, and the phase
    (`between`, `play`, `won` or `lost`).

    At each tick, the director starts the packs of the wave that are due,
    when the arena has room for them (36 hordes at most), and checks the
    end of the wave: no pack is left to come, and no horde is in the
    arena. The boids tell the director what happens (`cast`): a horde that
    a hit stops, a splitter that splits, a hit on the rover, and a goat
    that is saved or taken.

    With the option `manual`, the boids move only with `advance/2`, and
    the time of the game is the sum of the steps. The tests use it.
    """
    use GenServer
    alias BoidsExamples.Games.ArkArena, as: Game

    # The seconds before the first wave, and between two waves.
    @first 2.5
    @rest 3.0
    # The hits that the rover takes, and its shockwaves.
    @hull 3
    @blasts 3
    # The hordes and the goats in the arena at one time, at most.
    @cap 36
    @goats 10
    # The step of the manual mode.
    @dt 0.1
    # The points of each kind of horde, and of the first goat of a wave.
    @points %{grunts: 10, runners: 25, splitters: 20}
    @split 10
    @goat 100

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})

    @doc "Make steps of the world for `seconds` (only with the option `manual`). The result is the status."
    def advance(director, seconds), do: GenServer.call(director, {:advance, seconds}, 60_000)

    @doc "The state of the director, for the tests."
    def state(director), do: GenServer.call(director, :state)

    # --- GenServer -----------------------------------------------------------

    @impl true
    def init({space, options}) do
      manual = Map.get(options, :manual, false)

      state = %{
        space: space,
        manual: manual,
        # A test can change the waves, the hull, the shockwaves, the wave
        # of the start, the seconds before it, and the safe time of the
        # rover at the start.
        waves: Map.get(options, :waves, Game.waves()),
        hull_start: Map.get(options, :hull, @hull),
        blasts_start: Map.get(options, :blasts, @blasts),
        wave_start: Map.get(options, :wave, 1),
        first: Map.get(options, :first, @first),
        safe: Map.get(options, :safe, 2.0),
        phase: :between,
        wave: 0,
        clock: 0.0,
        until: 0.0,
        queue: [],
        hull: 0,
        blasts: 0,
        score: 0,
        best: 0,
        saved_wave: 0,
        saved: 0,
        taken: 0,
        kills: 0,
        crashes: 0,
        hits: 0,
        events: [],
        number: 0,
        most: 0,
        last: now()
      }

      # The director stops with the world.
      Process.monitor(space.owner)
      if not manual, do: send(self(), :tick)
      {:ok, new_game(state)}
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, report(state), state}
    def handle_call(:state, _from, state), do: {:reply, state, state}

    def handle_call({:advance, seconds}, _from, %{manual: true} = state) do
      steps = max(round(seconds / @dt), 1)

      state =
        Enum.reduce(1..steps, state, fn _step, state ->
          :ok = :boids.step(state.space, @dt)
          # The messages of the boids in this step: the hits, the saves.
          state |> drain() |> check(@dt)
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
    # next step: a test sees each hit and each save at once.
    defp drain(state) do
      receive do
        {:"$gen_cast", {:input, message}} -> drain(apply_input(message, state))
        {:"$gen_cast", message} -> drain(event(message, state))
      after
        0 -> state
      end
    end

    # --- The input of the person ---------------------------------------------

    # One message can have the sticks (`move`, `aim`, `fire`), a shockwave
    # (`wave`, the strength of the shake) and `again`.
    defp apply_input(message, state) when is_map(message) do
      state
      |> sticks(message)
      |> shockwave(message)
      |> again(message)
    end

    defp apply_input(_message, state), do: state

    defp sticks(%{phase: phase} = state, message) when phase in [:between, :play] do
      if Enum.any?(["move", "aim", "fire"], &Map.has_key?(message, &1)) do
        move = vector(message["move"]) || {0.0, 0.0}
        aim = vector(message["aim"])
        aim = if aim && :boids_vec.norm(aim) > 0.2, do: aim, else: nil
        rover(state, {:controls, move, aim, message["fire"] == true})
      end

      state
    end

    defp sticks(state, _message), do: state

    defp shockwave(%{phase: phase, blasts: blasts} = state, %{"wave" => strength})
         when phase in [:between, :play] and blasts > 0 and is_number(strength) do
      rover(state, {:shockwave, min(max(strength * 1.0, 0.0), 1.0)})
      %{state | blasts: blasts - 1}
    end

    defp shockwave(state, _message), do: state

    # The button at the end: a new game.
    defp again(%{phase: phase} = state, %{"again" => true}) when phase in [:won, :lost], do: new_game(state)
    defp again(state, _message), do: state

    # A vector of the page, with the length 1 at most.
    defp vector([x, y]) when is_number(x) and is_number(y), do: Game.limit({x * 1.0, y * 1.0}, 1.0)
    defp vector(_other), do: nil

    defp rover(state, message) do
      with {:ok, %{pid: pid}} <- :boids.lookup(state.space, :rover), do: :gen_boid.cast(pid, message)
    end

    # --- The messages of the boids -------------------------------------------

    defp event({:down, group, pos}, state) do
      state = %{state | score: state.score + @points[group], kills: state.kills + 1}
      note(state, "down", pos, @points[group])
    end

    defp event({:split, pos}, state), do: note(%{state | score: state.score + @split}, "split", pos, @split)
    defp event({:crash, _group, pos}, state), do: note(%{state | crashes: state.crashes + 1}, "crash", pos, 0)

    defp event({:hit, pos}, %{phase: phase} = state) when phase in [:between, :play] do
      state = note(%{state | hull: state.hull - 1, hits: state.hits + 1}, "hit", pos, 0)
      if state.hull <= 0, do: finish(state, :lost), else: state
    end

    # A goat that the rover touches: each goat of a wave gives 100 points
    # more than the goat before it.
    defp event({:saved, pos}, %{phase: phase} = state) when phase in [:between, :play] do
      count = state.saved_wave + 1
      points = @goat * count
      state = %{state | saved_wave: count, saved: state.saved + 1, score: state.score + points}
      note(state, "saved", pos, points)
    end

    defp event({:taken, pos}, state), do: note(%{state | taken: state.taken + 1}, "taken", pos, 0)
    defp event(_message, state), do: state

    # The last events, for the page: a number, a kind, a place and points.
    defp note(state, kind, {x, y}, value) do
      number = state.number + 1
      events = Enum.take([[number, kind, Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), value] | state.events], 12)
      %{state | number: number, events: events, best: max(state.best, state.score)}
    end

    # --- A game ----------------------------------------------------------------

    defp new_game(%{space: space} = state) do
      for %{id: id} <- :boids.snapshot(space, :local), do: :boids.remove(space, id)
      :ok = :boids.set_time_scale(space, 1.0)
      {:ok, _} = :gen_boid.start(space, Game.Rover, %{director: self(), space: space, safe: state.safe})
      {:ok, _} = :gen_boid.start(space, Game.Sight, nil)
      # The herd of the first wave comes at once: it grazes while the
      # person waits for the wave.
      herd(state, Enum.at(state.waves, state.wave_start - 1).herd)

      %{
        state
        | phase: :between,
          wave: state.wave_start - 1,
          clock: 0.0,
          until: state.first,
          queue: [],
          hull: state.hull_start,
          blasts: state.blasts_start,
          score: 0,
          saved_wave: 0,
          saved: 0,
          taken: 0,
          kills: 0,
          crashes: 0,
          hits: 0,
          events: [],
          most: 0
      }
    end

    # A wave: its packs come one after the other, from the sides, and its
    # herd comes at once (the herd of the first wave of a game came with
    # the game). A later wave has less time between two packs, and faster
    # hordes.
    defp start_wave(state, wave) do
      spec = Enum.at(state.waves, wave - 1)
      gap = max(3.7 - 0.2 * wave, 2.0)
      queue = spec.packs |> Enum.with_index() |> Enum.map(fn {pack, n} -> {state.clock + 0.5 + n * gap, pack} end)
      state = %{state | wave: wave, phase: :play, queue: queue, saved_wave: 0}
      if wave != state.wave_start, do: herd(state, spec.herd)
      state
    end

    # A herd of goats at a place far from the sides and from the rover.
    defp herd(state, count) do
      rows = :boids.snapshot(state.space, :local)
      count = min(count, @goats - Enum.count(rows, &(&1.group == :goats)))
      rover = Enum.find_value(rows, {80.0, 45.0}, &(&1.group == :rover && &1.pos))
      places = for _ <- 1..12, do: {30.0 + :rand.uniform() * 100.0, 22.0 + :rand.uniform() * 46.0}
      center = Enum.max_by(places, &:boids_vec.dist(&1, rover))

      for _ <- 1..count//1 do
        pos = :boids_vec.add(center, {(:rand.uniform() - 0.5) * 8.0, (:rand.uniform() - 0.5) * 8.0})
        {:ok, _} = :gen_boid.start(state.space, Game.Goat, %{pos: pos, director: self()})
      end
    end

    # A pack comes in from a side of the arena, just outside the arena, at
    # one of the three sides that are farthest from the rover. The rule
    # contain brings it in.
    defp pack(state, {kind, count}, rover) do
      {width, height} = Game.box()

      sides = [
        {{-2.0, height / 2}, {0.0, 1.0}, {1.0, 0.0}},
        {{width + 2.0, height / 2}, {0.0, 1.0}, {-1.0, 0.0}},
        {{width / 2, -2.0}, {1.0, 0.0}, {0.0, 1.0}},
        {{width / 2, height + 2.0}, {1.0, 0.0}, {0.0, -1.0}}
      ]

      {{x, y}, along, inward} =
        sides |> Enum.sort_by(&(-:boids_vec.dist(elem(&1, 0), rover))) |> Enum.take(3) |> Enum.random()

      span = if elem(along, 0) > 0, do: width * 0.35, else: height * 0.35
      center = :boids_vec.add({x, y}, :boids_vec.scale(along, (:rand.uniform() - 0.5) * 2 * span))
      speed = speed(kind, state.wave)

      for n <- 1..count do
        offset =
          :boids_vec.add(
            :boids_vec.scale(along, (n - (count + 1) / 2) * 2.5),
            :boids_vec.scale(inward, -:rand.uniform() * 3)
          )

        pos = :boids_vec.add(center, offset)
        vel = :boids_vec.scale(inward, speed * 0.8)

        args =
          if kind == :splitters,
            do: %{pos: pos, vel: vel, size: 3, speed: speed, director: self(), space: state.space},
            else: %{kind: kind, pos: pos, vel: vel, speed: speed, director: self()}

        module = if kind == :splitters, do: Game.Splitter, else: Game.Horde
        {:ok, _} = :gen_boid.start(state.space, module, args)
      end
    end

    @doc false
    def speed(:grunts, wave), do: 10.0 + 0.5 * (wave - 1)
    def speed(:runners, wave), do: 14.0 + 0.5 * (wave - 1)
    def speed(:splitters, wave), do: 5.5 + 0.3 * (wave - 1)

    # --- A tick ----------------------------------------------------------------

    defp check(%{phase: :between} = state, dt) do
      state = %{state | clock: state.clock + dt}
      if state.clock < state.until, do: state, else: start_wave(state, state.wave + 1)
    end

    defp check(%{phase: :play} = state, dt) do
      rows = :boids.snapshot(state.space, :local)
      state = %{state | clock: state.clock + dt, most: max(state.most, length(rows))}
      hordes = Enum.count(rows, &(&1.group in Game.hordes()))
      rover = Enum.find_value(rows, {80.0, 45.0}, &(&1.group == :rover && &1.pos))

      case state.queue do
        # The next pack is due, and the arena has room for it.
        [{at, {_kind, count} = pack} | rest] when at <= state.clock and hordes + count <= @cap ->
          pack(state, pack, rover)
          %{state | queue: rest}

        # All the packs came, and no horde is left: the end of the wave,
        # or of the game after the last wave.
        [] when hordes == 0 and state.wave >= length(state.waves) ->
          finish(state, :won)

        [] when hordes == 0 ->
          %{state | phase: :between, until: state.clock + @rest}

        _wait ->
          state
      end
    end

    defp check(state, _dt), do: state

    # The end of a game: the world stops.
    defp finish(state, phase) do
      :ok = :boids.set_time_scale(state.space, 0.0)
      %{state | phase: phase, best: max(state.best, state.score)}
    end

    # --- The page --------------------------------------------------------------

    defp report(state) do
      waves = length(state.waves)
      coming = Enum.sum(for {_at, {_kind, count}} <- state.queue, do: count)

      %{
        r: [
          ["Wave", "#{max(state.wave, 1)} of #{waves}"],
          ["Score", state.score],
          ["Hull", state.hull],
          ["Shockwaves", state.blasts],
          ["Goats saved", state.saved]
        ],
        x: %{
          phase: state.phase,
          wave: state.wave,
          waves: waves,
          hull: state.hull,
          most: state.hull_start,
          blasts: state.blasts,
          score: state.score,
          best: state.best,
          saved: state.saved,
          taken: state.taken,
          kills: state.kills,
          next: @goat * (state.saved_wave + 1),
          coming: coming,
          wait: Float.round(max(state.until - state.clock, 0.0), 1),
          ev: state.events
        }
      }
    end

    defp now, do: System.monotonic_time(:millisecond)
  end

  # --- The scene -----------------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: `manual`, the waves, the hull, the shockwaves.
  @impl true
  def start(options) do
    options = options || %{}
    tick = if Map.get(options, :manual, false), do: :manual, else: BoidsExamples.Scene.tick()

    {:ok, world} =
      :boids.start_world(bounds: {{0, 0}, {@width, @height}}, wrap: false, cell_size: 12, defaults: %{tick: tick})

    space = :boids.space(world)
    {:ok, director} = Director.start_link(space, options)
    {:ok, %{space: space, director: director}}
  end

  @impl true
  def kinds(_scene) do
    [
      %{name: "rover", shape: "rover", color: "cool", size: 2.8},
      %{name: "sight", shape: "sight", color: "cool", size: 1.8},
      %{name: "shots", shape: "spark", color: "gold", size: 0.6},
      %{name: "grunts", shape: "grunt", color: "warm", size: 1.8},
      %{name: "runners", shape: "runner", color: "plum", size: 1.7},
      %{name: "splitters", shape: "splitter", color: "leaf", size: 1.0},
      %{name: "goats", shape: "goat", color: "fur", size: 1.7},
      %{name: "shockwaves", shape: "ring", color: "cool", size: 1.0}
    ]
  end

  @impl true
  def header(_scene), do: %{ground: "sand"}

  # The rover: its aim, and 1 while it is safe. A splitter: its size. A
  # shockwave: its radius now.
  @impl true
  def look(_scene, %{group: :rover, data: %{aim: aim, safe: safe}}), do: {0, aim, if(safe, do: 1, else: 0)}
  def look(_scene, %{group: :splitters, vel: vel, data: size}), do: {5, BoidsExamples.Scene.angle(vel), size}
  def look(_scene, %{group: :waves, data: radius}), do: {7, 0.0, radius}

  def look(_scene, %{group: group, vel: vel}),
    do: {Enum.find_index(@kinds, &(&1 == group)) || 0, BoidsExamples.Scene.angle(vel), 0}

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
