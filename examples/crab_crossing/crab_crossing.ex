defmodule BoidsExamples.Games.CrabCrossing do
  @moduledoc """
  Crab Crossing: a race of crabs across lanes of fish. Each visitor is a
  crab on a beach. Between the beach and the rocks, schools of fish swim
  along their lanes, and the lanes go in alternate directions. The first
  crab on the rocks wins the round. A round starts with a count from 3,
  and a new round starts some seconds after the end of a round.

  This is the shared world of the site: all the visitors of the page are
  in one world (`c:BoidsExamples.Scene.shared/0`, `BoidsExamples.World`).
  A round has 6 crabs at most. A visitor that comes when the race is
  full, or while a round runs, watches, and races in the next round. A
  player who is alone races 2 crabs of the computer.

  The example shows these parts of the library:

  - Two streams in a narrow way (`docs/streams.md`): each lane is a
    stream, and `contain` with the box of the lane keeps the fish in it.
    `alignment` and `cohesion` with `oncoming: false` keep a school
    together, and do not see the fish of the next lane, which come from
    the front.
  - `dodge` and `separation`: a school parts around a crab, so each
    crossing is different. A slow school sees a crab 1.5 seconds ahead
    and parts. A fast school sees it only 0.3 second ahead (the option
    `horizon` of `dodge`): it hits the crab, and the crab goes back to
    the beach.
  - Boids that people control: the force of a crab is a rule of its own,
    a function that reads the keys of its player.

  The `Director` is the process of the race: the rounds, the players and
  the visitors that watch, the crabs, the wins, and the check of each
  message of a page.
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "crab-crossing",
      title: "Crab Crossing",
      tag: "Race",
      pitch:
        "Race other people across lanes of fish, from the beach to the rocks. A slow school parts around your crab, but a fast school sends it back to the beach. The first crab on the rocks wins the round.",
      shows:
        "one world that all the visitors share. Lanes of fish as two streams in a narrow way (contain, and alignment and cohesion with oncoming false), and schools that part around a crab with dodge and separation.",
      icon:
        ~S(<rect class="fill-warm" x="10" y="4" width="10" height="48" rx="2" opacity="0.25"/><rect class="fill-cool" x="24" y="4" width="10" height="48" rx="2" opacity="0.25"/><circle class="fill-rock" cx="48" cy="14" r="5"/><circle class="fill-rock" cx="47" cy="40" r="4"/><path class="fill-warm" d="M15 10 L11 18 L15 16 L19 18 Z"/><path class="fill-warm" d="M15 30 L11 38 L15 36 L19 38 Z"/><path class="fill-cool" d="M29 46 L25 38 L29 40 L33 38 Z"/><path class="fill-cool" d="M29 26 L25 18 L29 20 L33 18 Z"/><ellipse class="fill-boid" cx="40" cy="28" rx="4" ry="5.5"/><path class="fill-boid" d="M44 23 L48 21 L46 25 Z M44 33 L48 35 L46 31 Z"/>),
      order: 170
    }
  end

  @width 160
  @height 90

  # The beach is from 0 to @beach, and the rocks from @finish to the end.
  # A crab starts at the x @start, and wins on the rocks.
  @beach 20
  @finish 140
  @start 9.0

  # The most crabs in a round.
  @most 6

  # The lanes: from, to, the direction of the stream (+1 or -1 along y),
  # the speed of the fish, and the schools as {Y, Count}. A lane with fish
  # at a speed of 9 or more is fast.
  @lanes [
    %{from: 20, to: 40, dir: 1, speed: 5.0, schools: [{18, 5}, {63, 5}]},
    %{from: 40, to: 60, dir: -1, speed: 11.0, schools: [{25, 5}, {70, 5}]},
    %{from: 60, to: 80, dir: 1, speed: 6.0, schools: [{40, 5}, {85, 5}]},
    %{from: 80, to: 100, dir: -1, speed: 12.5, schools: [{10, 5}, {55, 5}]},
    %{from: 100, to: 120, dir: 1, speed: 5.5, schools: [{30, 5}, {75, 5}]},
    %{from: 120, to: 140, dir: -1, speed: 11.5, schools: [{48, 5}, {88, 5}]}
  ]
  @fast 9.0

  # The rocks of the far side: {Id, {X, Y}, Radius}.
  @rocks [{:north, {150, 76}, 4}, {:middle, {154, 46}, 5}, {:south, {149, 17}, 4}]

  # The distance at which a fish touches a crab.
  @touch 2.0

  @doc "The steps of a boid in a time in milliseconds."
  def steps(milliseconds), do: max(div(milliseconds, BoidsExamples.Scene.tick()), 1)

  @doc "The lanes of the fish (see `rules/1`)."
  def lanes, do: @lanes

  @doc "The x of the start of a crab, of the end of the beach, and of the rocks."
  def marks, do: %{start: @start, beach: @beach, finish: @finish}

  @doc "The most crabs in a round."
  def most, do: @most

  @doc "True for a lane of fast fish."
  def fast?(%{speed: speed}), do: speed >= @fast

  @doc """
  The rules of a fish of a lane. Each lane is a stream: the fish swim
  along it (`flow`), and stay in it (`contain` with the box of the lane).
  A school stays together with `alignment` and `cohesion`, which do not
  see the fish that come from the front (`oncoming: false`): the next
  lanes go the other way. A school parts around a crab with `dodge` and
  `separation`. A fast school sees a crab later (the `horizon` of `dodge`),
  so it hits the crab.
  """
  def rules(%{from: from, to: to, dir: dir} = lane) do
    [
      {:flow, 1.0, %{field: {0.0, dir * 1.0}}},
      {:contain, 4.0, %{bounds: {{from * 1.0, -1000.0}, {to * 1.0, 1000.0}}, margin: 3}},
      {:dodge, 3.0, %{groups: [:crab], radius: 3.0, horizon: if(fast?(lane), do: 0.3, else: 1.5)}},
      {:separation, 1.5, %{radius: 2.5}},
      {:alignment, 0.6, %{oncoming: false}},
      {:cohesion, 0.8, %{oncoming: false}}
    ]
  end

  @doc """
  The fast fish that touches a crab, from the neighbors of the crab, or
  nil. A slow fish does not hurt a crab.
  """
  def hit(neighbors) do
    Enum.find(neighbors, fn n -> n.group == :fish and match?(%{fast: true}, n.data) and n.dist <= @touch end)
  end

  defmodule Fish do
    @moduledoc """
    A fish of a lane (`BoidsExamples.Games.CrabCrossing.rules/1`). A fish
    that swims out of the box at one end of its lane comes in again at
    the other end. Its data tells if its school is fast.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.CrabCrossing, as: Crossing

    @impl true
    def init(%{pos: pos, lane: %{dir: dir, speed: speed} = lane} = options) do
      fast = Crossing.fast?(lane)

      {:ok,
       %{
         pos: pos,
         vel: {0.0, dir * speed},
         group: :fish,
         perception: 8,
         min_speed: speed * 0.4,
         max_speed: speed,
         max_force: if(fast, do: 12, else: 24),
         rules: Map.get(options, :rules, Crossing.rules(lane)),
         data: %{fast: fast},
         state: %{dir: dir}
       }}
    end

    @impl true
    def handle_act(%{pos: {x, y}} = boid) do
      cond do
        y > 90 -> {:ok, %{boid | pos: {x, y - 90}}}
        y < 0 -> {:ok, %{boid | pos: {x, y + 90}}}
        true -> {:ok, boid}
      end
    end
  end

  defmodule Crab do
    @moduledoc """
    A crab. A player moves it with the keys `up`, `down`, `left` and
    `right` (`right` goes to the rocks), and the computer moves its own
    crabs. A crab waits for the start of the round. A fast fish that
    touches it sends it back to the beach, where it waits 0.8 second. On
    the rocks, it tells the director, and stops. Its data has its number
    and its owner (the process of its player, or `computer`).
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.CrabCrossing, as: Crossing

    @impl true
    def init(%{pos: pos, number: number, owner: owner, director: director} = options) do
      computer = owner == :computer

      state = %{
        keys: %{},
        number: number,
        director: director,
        computer: computer,
        speed: if(computer, do: Map.get(options, :computer_speed, 7.0), else: 9.0),
        waits: true,
        done: false,
        daze: 0,
        hit: nil,
        think: 0
      }

      {:ok,
       %{
         pos: pos,
         group: :crab,
         # A crab of the computer looks farther, to see the schools that come.
         perception: if(computer, do: 16, else: 5),
         max_speed: 9.0,
         max_force: 90,
         rules: [{&Crab.legs/3, 1.0}],
         data: %{number: number, owner: owner},
         state: state
       }}
    end

    @doc """
    The force of a crab: to the velocity that its keys ask for. A crab
    that waits, is dazed or is on the rocks stops.
    """
    def legs(%{vel: vel, state: state}, _neighbors, _seen) do
      wanted =
        if state.waits or state.done or state.daze > 0 do
          {0.0, 0.0}
        else
          keys = state.keys
          x = if(keys[:right], do: 1.0, else: 0.0) - if(keys[:left], do: 1.0, else: 0.0)
          y = if(keys[:up], do: 1.0, else: 0.0) - if(keys[:down], do: 1.0, else: 0.0)
          :boids_vec.scale(:boids_vec.normalize({x, y}), state.speed)
        end

      :boids_vec.scale(:boids_vec.sub(wanted, vel), 8.0)
    end

    @doc """
    The keys of a crab of the computer: to the rocks, but it waits when a
    fast school comes to the lane ahead, and it goes back when a fast
    school comes in its lane and the lane ahead is not clear.
    """
    def plan({_x, _y}, neighbors) do
      threats = for n <- neighbors, n.group == :fish, match?(%{fast: true}, n.data), comes?(n), do: n
      here = Enum.any?(threats, fn %{offset: {dx, _}} -> abs(dx) < 3.0 end)
      ahead = Enum.any?(threats, fn %{offset: {dx, _}} -> dx >= 3.0 and dx <= 9.0 end)

      cond do
        here and ahead -> %{left: true}
        here -> %{right: true}
        ahead -> %{}
        true -> %{right: true}
      end
    end

    # A fish that will pass the line of the crab in the next 1.4 seconds.
    defp comes?(%{offset: {_dx, dy}, vel: {_vx, vy}}) do
      dy * vy < 0 and abs(dy) < abs(vy) * 1.4 + 3.0
    end

    @impl true
    def handle_decide(_seen, %{state: %{waits: true}} = boid), do: {:ok, boid}
    def handle_decide(_seen, %{state: %{done: true}} = boid), do: {:ok, boid}

    def handle_decide(_seen, %{state: %{daze: daze} = state} = boid) when daze > 0 do
      {:ok, %{boid | state: %{state | daze: daze - 1}}}
    end

    def handle_decide(%{neighbors: neighbors}, %{pos: pos, state: state} = boid) do
      state =
        case Crossing.hit(neighbors) do
          nil -> state
          fish -> %{state | hit: fish.pos}
        end

      # The computer thinks again each 0.3 second.
      state =
        cond do
          not state.computer -> state
          state.think > 0 -> %{state | think: state.think - 1}
          true -> %{state | keys: plan(pos, neighbors), think: Crossing.steps(300)}
        end

      {:ok, %{boid | state: state}}
    end

    # Act: the crab stays in the box, goes back to the beach after a hit,
    # and tells the director when it is on the rocks.
    @impl true
    def handle_act(%{pos: {x, y}, state: state} = boid) do
      pos = {min(max(x, 1.0), 159.0), min(max(y, 1.0), 89.0)}
      finish = Crossing.marks().finish

      cond do
        state.hit != nil ->
          GenServer.cast(state.director, {:hit, state.number, pos})
          back = {Crossing.marks().start, elem(pos, 1)}
          {:ok, %{boid | pos: back, vel: {0.0, 0.0}, state: %{state | hit: nil, daze: Crossing.steps(800)}}}

        not state.done and not state.waits and elem(pos, 0) >= finish ->
          GenServer.cast(state.director, {:across, state.number})
          {:ok, %{boid | pos: pos, state: %{state | done: true}}}

        true ->
          {:ok, %{boid | pos: pos}}
      end
    end

    @impl true
    def handle_cast({:keys, keys}, %{state: %{computer: false} = state} = boid),
      do: {:noreply, %{boid | state: %{state | keys: keys}}}

    def handle_cast(:go, %{state: state} = boid), do: {:noreply, %{boid | state: %{state | waits: false}}}
    def handle_cast(:stop, %{state: state} = boid), do: {:noreply, %{boid | state: %{state | waits: true, keys: %{}}}}
    def handle_cast(_message, boid), do: {:noreply, boid}
  end

  defmodule Director do
    @moduledoc """
    The process of the race. Its phases: `count` (3 seconds, the crabs
    wait on the beach), `race` (90 seconds at most), and `over` (5
    seconds, with the winner). Then a new round starts.

    - The visitors are in the order of their arrival. At the start of a
      round, the first 6 are the players, each with a crab. A visitor
      that comes during the count gets a crab at once. The others watch.
    - A player who is alone races 2 crabs of the computer.
    - A player who goes takes their crab from the world. When no player
      stays in a race, a new round starts for the visitors that watch.
    - Each message of a page is checked: a known kind (`keys` with known
      names, or `ping`), and at most one message for each moment, with a
      reserve of 10 for fast keys. A bad message gives `{:close, TEXT}`.
    """
    use GenServer
    alias BoidsExamples.Games.CrabCrossing, as: Crossing
    alias BoidsExamples.Games.CrabCrossing.{Crab, Fish}

    @keys ~w(up down left right)
    @reserve 10

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def join(director, visitor), do: GenServer.call(director, {:join, visitor})
    def leave(director, visitor), do: GenServer.call(director, {:leave, visitor})
    def input(director, visitor, message), do: GenServer.call(director, {:input, visitor, message})
    def status(director, visitor), do: GenServer.call(director, {:status, visitor})

    @doc """
    The keys of a message of a page, or an error: `{:ok, KEYS}` for the
    keys, `:ok` for a ping, or `{:bad, TEXT}`.
    """
    def check(%{"keys" => names} = message) when is_list(names) and map_size(message) == 1 do
      if length(names) <= 4 and names == Enum.uniq(names) and Enum.all?(names, &(&1 in @keys)),
        do: {:ok, Map.new(names, &{String.to_existing_atom(&1), true})},
        else: {:bad, "A key of an unknown kind."}
    end

    def check(%{"ping" => _} = message) when map_size(message) == 1, do: :ok
    def check(_message), do: {:bad, "A message of an unknown kind."}

    # --- GenServer -------------------------------------------------------

    @impl true
    def init({space, options}) do
      state = %{
        space: space,
        options: options,
        phase: :count,
        round: 1,
        since: now(),
        visitors: [],
        players: %{},
        crabs: %{},
        wins: %{},
        computer: 0,
        winner: nil,
        hits: %{},
        splashes: [],
        seq: 0,
        reserve: %{}
      }

      lanes = Map.get(options, :lanes, Crossing.lanes())

      for lane <- lanes, {y, count} <- lane.schools, i <- 1..count//1 do
        # The fish of a school start in a small group in the middle of the lane.
        x = (lane.from + lane.to) / 2 + 2.0 * :math.cos(i * 2.4) * :math.sqrt(i) / 2
        pos = {x, y + 1.6 * :math.sin(i * 2.4) * :math.sqrt(i)}
        fish = Map.merge(%{pos: pos, lane: lane}, Map.take(options, [:rules]))
        {:ok, _} = :gen_boid.start(space, Fish, fish)
      end

      # The director stops with the world.
      Process.monitor(space.owner)
      send(self(), :tick)
      {:ok, state}
    end

    @impl true
    def handle_call({:join, visitor}, _from, state) do
      state =
        if visitor in state.visitors do
          state
        else
          state = %{state | visitors: state.visitors ++ [visitor]}
          if state.phase == :count, do: line_up(state), else: state
        end

      {:reply, :ok, state}
    end

    def handle_call({:leave, visitor}, _from, state) do
      state = %{
        state
        | visitors: List.delete(state.visitors, visitor),
          reserve: Map.delete(state.reserve, visitor),
          wins: Map.delete(state.wins, visitor),
          hits: Map.delete(state.hits, visitor)
      }

      state =
        case Map.pop(state.players, visitor) do
          {nil, _players} ->
            state

          {number, players} ->
            state = %{remove(state, number) | players: players}

            cond do
              state.phase == :count -> line_up(state)
              state.phase == :race and players == %{} -> new_round(state)
              true -> state
            end
        end

      {:reply, :ok, state}
    end

    def handle_call({:input, visitor, message}, _from, state) do
      case spend(state, visitor) do
        :empty ->
          {:reply, {:close, "Too many messages."}, state}

        {:ok, state} ->
          case check(message) do
            {:bad, text} ->
              {:reply, {:close, text}, state}

            :ok ->
              {:reply, :ok, state}

            {:ok, keys} ->
              with number when number != nil <- state.players[visitor],
                   %{pid: pid} <- state.crabs[number],
                   do: :gen_boid.cast(pid, {:keys, keys})

              {:reply, :ok, state}
          end
      end
    end

    def handle_call({:status, visitor}, _from, state), do: {:reply, report(state, visitor), state}

    @impl true
    def handle_cast({:across, number}, %{phase: :race, crabs: crabs} = state) do
      case crabs[number] do
        %{owner: owner} ->
          for {_number, %{pid: pid}} <- crabs, do: :gen_boid.cast(pid, :stop)

          state =
            if owner == :computer,
              do: %{state | computer: state.computer + 1},
              else: %{state | wins: Map.update(state.wins, owner, 1, &(&1 + 1))}

          {:noreply, %{state | phase: :over, since: now(), winner: number}}

        nil ->
          {:noreply, state}
      end
    end

    def handle_cast({:hit, number, {x, y}}, %{crabs: crabs} = state) do
      hits =
        case crabs[number] do
          %{owner: owner} when is_pid(owner) -> Map.update(state.hits, owner, 1, &(&1 + 1))
          _ -> state.hits
        end

      splash = {state.seq + 1, Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), now()}
      {:noreply, %{state | hits: hits, seq: state.seq + 1, splashes: [splash | state.splashes]}}
    end

    def handle_cast(_message, state), do: {:noreply, state}

    @impl true
    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    def handle_info(:tick, state) do
      Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
      {:noreply, step(state)}
    end

    # The phases of a round, at each tick.
    defp step(%{phase: :count} = state) do
      cond do
        state.players == %{} -> %{state | since: now()}
        now() - state.since < seconds(state, :count, 3) -> state
        true -> go(state)
      end
    end

    defp step(%{phase: :race} = state) do
      if now() - state.since >= seconds(state, :race, 90) do
        for {_number, %{pid: pid}} <- state.crabs, do: :gen_boid.cast(pid, :stop)
        %{state | phase: :over, since: now(), winner: nil}
      else
        state
      end
    end

    defp step(%{phase: :over} = state) do
      if now() - state.since >= seconds(state, :pause, 5), do: new_round(state), else: state
    end

    defp seconds(%{options: options}, key, default), do: round(Map.get(options, key, default) * 1000)

    # The race starts: the crabs go.
    defp go(state) do
      for {_number, %{pid: pid}} <- state.crabs, do: :gen_boid.cast(pid, :go)
      %{state | phase: :race, since: now()}
    end

    defp new_round(state) do
      line_up(%{state | phase: :count, round: state.round + 1, since: now(), winner: nil, hits: %{}})
    end

    # The crabs of a round on the beach: the first visitors are the players.
    # A player who is alone races 2 crabs of the computer. The crabs start
    # in the half of the beach from y 6 to 44: on a phone in portrait, the
    # keys cover the other half.
    defp line_up(state) do
      state = Enum.reduce(Map.keys(state.crabs), state, &remove(&2, &1))
      players = Enum.take(state.visitors, Crossing.most())
      computer = if length(players) == 1 and Map.get(state.options, :computer, true), do: 2, else: 0
      owners = players ++ List.duplicate(:computer, computer)
      count = length(owners)

      crabs =
        for {owner, number} <- Enum.with_index(owners, 1), into: %{} do
          y = if count == 1, do: 25.0, else: 6 + 38 * (number - 1) / (count - 1)
          start = Map.get(state.options, :start, Crossing.marks().start)

          options =
            Map.merge(
              %{pos: {start, y}, number: number, owner: owner, director: self()},
              Map.take(state.options, [:computer_speed])
            )

          {:ok, pid} = :gen_boid.start(state.space, Crab, options)
          {number, %{pid: pid, owner: owner}}
        end

      players = for {number, %{owner: owner}} <- crabs, is_pid(owner), into: %{}, do: {owner, number}
      %{state | crabs: crabs, players: players}
    end

    # Take a crab from the world.
    defp remove(%{crabs: crabs} = state, number) do
      case Map.pop(crabs, number) do
        {%{pid: pid}, rest} ->
          stop(pid)
          %{state | crabs: rest}

        {nil, _crabs} ->
          state
      end
    end

    defp stop(pid) do
      :gen_boid.stop(pid)
    catch
      # The crab stopped before.
      :exit, _reason -> :ok
    end

    # A page sends at most one message for each moment: each moment adds
    # one message to a reserve of 10, and each message takes one.
    defp spend(%{reserve: reserve} = state, visitor) do
      at = now()
      {left, before} = Map.get(reserve, visitor, {@reserve, at})
      left = min(@reserve, left + (at - before) / BoidsExamples.Scene.tick())

      if left < 1,
        do: :empty,
        else: {:ok, %{state | reserve: Map.put(reserve, visitor, {left - 1, at})}}
    end

    # What a visitor sees: the readings, and the state of the round for
    # the page.
    defp report(state, visitor) do
      you = state.players[visitor]
      players = map_size(state.players)
      time = div(now() - state.since, 1000)

      watch =
        cond do
          you != nil -> nil
          length(state.visitors) > Crossing.most() and state.phase == :count -> "full"
          players >= Crossing.most() -> "full"
          true -> "late"
        end

      won =
        case state.crabs[state.winner] do
          nil -> nil
          %{owner: ^visitor} -> "you"
          %{owner: :computer} -> "computer"
          _ -> "player"
        end

      count = max(seconds(state, :count, 3) - (now() - state.since), 0)
      splash = for {seq, x, y, at} <- state.splashes, now() - at < 2000, do: [seq, x, y]

      %{
        r: [
          ["Round", state.round],
          ["Players", "#{players} of #{Crossing.most()}"],
          ["You", if(you, do: "Crab #{you}", else: "Watching")],
          ["Your wins", Map.get(state.wins, visitor, 0)],
          ["Time", "#{if state.phase == :race, do: time, else: 0} s"]
        ],
        x: %{
          phase: state.phase,
          round: state.round,
          count: div(count + 999, 1000),
          time: time,
          you: you,
          watch: watch,
          winner: state.winner,
          won: won,
          wins: Map.get(state.wins, visitor, 0),
          players: players,
          visitors: length(state.visitors),
          computer: Enum.any?(state.crabs, fn {_number, crab} -> crab.owner == :computer end),
          hits: Map.get(state.hits, visitor, 0),
          splash: splash
        }
      }
    end

    defp now, do: System.monotonic_time(:millisecond)
  end

  # --- The scene ---------------------------------------------------------

  @impl BoidsExamples.Scene
  def shared, do: true

  # The argument is nil for a visitor. A test gives options of the
  # director: the lanes, the seconds of the count, of a race and of the
  # pause after a race, no crabs of the computer (`computer: false`), the
  # x of the start of the crabs, the speed of the crabs of the computer,
  # and other rules for the fish.
  @impl BoidsExamples.Scene
  def start(options) do
    {:ok, world} =
      :boids.start_world(
        bounds: {{0, 0}, {@width, @height}},
        wrap: false,
        cell_size: 10,
        defaults: %{tick: BoidsExamples.Scene.tick()}
      )

    for {id, pos, radius} <- @rocks, do: :ok = :boids.set_obstacle(world, id, pos, radius)
    space = :boids.space(world)
    {:ok, director} = Director.start_link(space, options || %{})
    {:ok, %{space: space, director: director}}
  end

  @impl BoidsExamples.Scene
  def join(%{director: director}, visitor), do: Director.join(director, visitor)

  @impl BoidsExamples.Scene
  def leave(%{director: director}, visitor), do: Director.leave(director, visitor)

  @impl BoidsExamples.Scene
  def kinds(_scene) do
    [
      %{name: "fish", shape: "fish", color: "cool", size: 0.9},
      %{name: "fast fish", shape: "fish", color: "warm", size: 1.0},
      %{name: "you", shape: "crab", color: "gold", size: 1.8},
      %{name: "crab", shape: "crab", color: "plum", size: 1.8},
      %{name: "rival", shape: "crab", color: "fur", size: 1.8}
    ]
  end

  @impl BoidsExamples.Scene
  def header(_scene) do
    %{
      ground: "water",
      # The page draws the label of the beach: at the top of the field, the
      # label of a zone is under the note of the connection.
      zones: [[0, 0, @beach, @height, "gold"], [@finish, 0, @width, @height, "rock", "Rocks"]],
      lanes: for(lane <- @lanes, do: [lane.from, lane.to, lane.dir, if(fast?(lane), do: 1, else: 0)])
    }
  end

  # A crab is "you" for its player. Its size is its number.
  @impl BoidsExamples.Scene
  def look(%{player: player}, %{group: :crab, data: %{number: number, owner: owner}}) do
    kind =
      cond do
        owner == player -> 2
        owner == :computer -> 4
        true -> 3
      end

    {kind, 0.0, number}
  end

  def look(_scene, %{data: %{fast: fast}, vel: vel}), do: {if(fast, do: 1, else: 0), BoidsExamples.Scene.angle(vel), 0}

  @impl BoidsExamples.Scene
  def more(%{director: director, player: player}, _number), do: Director.status(director, player)

  @impl BoidsExamples.Scene
  def input(%{director: director, player: player}, message), do: Director.input(director, player, message)
end
