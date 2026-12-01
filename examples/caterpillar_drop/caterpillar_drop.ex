defmodule BoidsExamples.Games.CaterpillarDrop do
  @moduledoc """
  Caterpillar Drop: a chain shooter in a garden. A caterpillar comes
  down from the top of the garden, row by row, to the bed of the
  gardener. The person is the gardener: walk in the bed, and spray drops
  of water up at the caterpillar.

  The caterpillar is a chain of boids, and each segment is one process:

  - The head crawls across the garden. At a side of the garden, or at a
    stone or a leaf in its way, it turns and goes one row down. The rules
    `avoid` and `contain` of the library keep it out of the stones and in
    the garden.
  - Each other segment has the relation `follows` to the segment before
    it (`boids:relate/4`), and the rule `leader` with the target
    `{related, follows}`. It does not know the chain: it follows its
    leader only.
  - A drop that hits a segment sends it the message `hit`. The segment
    stops, and the world removes it and its relations. So the segment
    behind it has no leader: at its next step, it becomes the head of a
    new chain, with the rules of a head. Each head goes on alone.

  A garden is clear when all the segments are gone. The next garden has
  a longer or a faster caterpillar. A head that touches the gardener
  takes one of 3 lives, and the rest of the caterpillar climbs back to
  the top.

  The `Director` is the process of a game: the garden, the score, the
  lives, and the start of the boids.
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "caterpillar-drop",
      title: "Caterpillar Drop",
      tag: "Keys",
      pitch:
        "A caterpillar comes out of the hedge and winds through a garden of stones and leaves to your bed. Spray it with water: a hit removes one segment and cuts the caterpillar in two, and each part crawls on with a head of its own.",
      shows:
        "a chain of boids with the rule leader and the target {related, follows}, relations that change while the game runs (a hit splits a chain, and a segment with no leader becomes a head with new rules), the rules avoid and contain, and drops that send a message to the segment that they hit.",
      icon:
        ~S(<circle class="fill-rock" cx="46" cy="30" r="5"/><path d="M8 10 L15 10 L22 11 L29 13 L34 19" stroke="currentColor" stroke-width="1" fill="none" opacity="0.4"/><circle class="fill-boid" cx="8" cy="10" r="3.5"/><circle class="fill-boid" cx="15" cy="10" r="3.5"/><circle class="fill-boid" cx="22" cy="11" r="3.5"/><circle class="fill-boid" cx="29" cy="13" r="3.5"/><circle class="fill-boid" cx="34" cy="20" r="4.5"/><path class="fill-cool" d="M24 28 Q28 34 24 37 Q20 34 24 28 Z"/><path class="fill-warm" d="M24 42 L31 52 L17 52 Z"/>),
      order: 160
    }
  end

  @width 160
  @height 90

  # The garden: the box of the segments.
  @garden {{2.0, 3.0}, {158.0, 88.0}}
  # The bed of the gardener, at the bottom of the garden.
  @bed {{3.0, 2.0}, {157.0, 20.0}}
  # The rows of a head: the top row, the distance between two rows, the
  # lowest row, and the highest row of a head in the bed. A head in the
  # bed goes down to the lowest row, then up to the highest row of the
  # bed, then down again.
  @top 84.0
  @row 7.0
  @bottom 7.0
  @bed_top 21.0
  # The distance between two segments of a chain, and the distance of
  # the option `distance` of the rule `leader`. The speed of a segment
  # adds to the second one: a segment that follows at the speed v stays
  # about v / 12 more behind its point.
  @gap 2.8
  @trail 2.0
  # A head turns at this distance from a side of the garden, or from the
  # edge of a stone or a leaf in its way.
  @edge 7.0
  @near 2.5
  # Half the width of a segment, and a small space more.
  @clear 1.3
  # A drop hits a segment at this distance, and a head touches the
  # gardener at this distance.
  @hit 2.0
  @bite 2.6

  @doc "The box of the segments: `{{X0, Y0}, {X1, Y1}}`."
  def garden, do: @garden

  @doc "The bed of the gardener: `{{X0, Y0}, {X1, Y1}}`."
  def bed, do: @bed

  @doc "The distance between two segments of a chain."
  def gap, do: @gap

  @doc "The distance behind its leader where a segment goes: the option `distance` of the rule `leader`."
  def trail, do: @trail

  @doc "The distance at which a drop hits a segment."
  def hit_distance, do: @hit

  @doc "The distance at which a head touches the gardener."
  def bite_distance, do: @bite

  @doc "The distance between two rows."
  def row_step, do: @row

  @doc "The steps of a boid in a time in milliseconds."
  def steps(milliseconds), do: max(div(milliseconds, BoidsExamples.Scene.tick()), 1)

  @doc "The row nearest to a height."
  def row(y) do
    row = @top - Float.round((@top - y) / @row) * @row
    min(max(row, @bottom), @top)
  end

  @doc """
  The next row of a head, and its new vertical direction (-1 down, 1 up).
  A head goes down to the lowest row. In the bed, it then goes up to the
  highest row of the bed, and down again.
  """
  def next_row(row, -1) when row - @row < @bottom - 0.01, do: {row + @row, 1}
  def next_row(row, 1) when row + @row > @bed_top + 0.01, do: {row - @row, -1}
  def next_row(row, way), do: {row + way * @row, way}

  @doc """
  True when a head that crawls in the direction `dir` (1 or -1) must
  turn: it is near the side of the garden in its way, or a stone or a
  leaf is just in front of it.
  """
  def turn?({x, y}, dir, obstacles) do
    {{x0, _}, {x1, _}} = @garden
    side = if dir > 0, do: x >= x1 - @edge, else: x <= x0 + @edge

    side or
      Enum.any?(obstacles, fn %{pos: {ox, oy}, radius: r} ->
        ahead = (ox - x) * dir
        ahead > 0 and ahead - r < @near and abs(oy - y) < r + @clear
      end)
  end

  @doc """
  The distance from the point `offset` to the line from the origin to
  `path`: what a drop that moves by `path` in a step passes nearest to.
  """
  def pass(offset, path) do
    case :boids_vec.dot(path, path) do
      long when long > 0 ->
        t = :boids_vec.dot(offset, path) / long
        :boids_vec.dist(offset, :boids_vec.scale(path, min(max(t, 0.0), 1.0)))

      _ ->
        :boids_vec.norm(offset)
    end
  end

  defmodule Segment do
    @moduledoc """
    A segment of a caterpillar. Its look is `head` or `body`, and its
    data shows it to the other boids and to the page.

    - A body segment has the relation `follows` to the segment before it.
      It makes the relation at its first step. With the rule `leader` and
      the target `{related, follows}`, it stays behind its leader.
    - A body segment with no leader (the segment before it is gone) is a
      head from that step: it changes its rules.
    - A head crawls across its row with a rule of its own (`crawl/3`). At
      a side of the garden, or at a stone or a leaf in its way, it turns
      and goes to the next row. `avoid` moves it around the stones, and
      `contain` keeps it in the garden.
    - The message `hit` (from a drop) stops the segment. It first tells
      the director.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.CaterpillarDrop, as: Game

    @impl true
    def init(%{id: id, pos: pos, dir: dir, leader: leader, speed: speed} = options) do
      look = if leader == nil, do: :head, else: :body

      state = %{
        space: options.space,
        director: options.director,
        round: options.round,
        speed: speed,
        look: look,
        leader: leader,
        linked: false,
        dir: dir,
        row: Game.row(elem(pos, 1)),
        way: -1
      }

      boid = %{
        id: id,
        pos: pos,
        vel: {dir * speed, 0.0},
        group: :segments,
        perception: 6,
        max_force: 600,
        state: state,
        data: %{head: look == :head}
      }

      {:ok, Map.merge(boid, rules(look, speed))}
    end

    @doc "The rules and the speed of a head or of a body segment."
    def rules(:head, speed) do
      %{
        max_speed: speed * 1.15,
        rules: [
          {:avoid, 4.0, %{lookahead: 0.5, clearance: 1.2}},
          {:contain, 3.0, %{bounds: Game.garden(), margin: 2.0}},
          {&Segment.crawl/3, 1.0},
          {:separation, 1.0, %{radius: 1.6, groups: [:segments]}}
        ]
      }
    end

    # A body segment: the speed and the slow radius of the rule `leader`
    # keep a chain tight, and do not make it swing, with a step of 50 ms
    # and of 100 ms.
    def rules(:body, speed) do
      %{
        max_speed: speed * 1.8,
        rules: [
          {:avoid, 3.0, %{lookahead: 0.4, clearance: 1.0}},
          {:contain, 3.0, %{bounds: Game.garden(), margin: 1.0}},
          {:leader, 10.0, %{target: {:related, :follows}, distance: Game.trail(), slow_radius: speed * 0.15}},
          {:separation, 1.0, %{radius: 1.5, groups: [:segments]}}
        ]
      }
    end

    @doc """
    The rule of a head: a force to the velocity across its row, in its
    direction, and to the height of its row.
    """
    def crawl(%{pos: {_x, y}, vel: vel, state: %{dir: dir, row: row, speed: speed}}, _neighbors, _seen) do
      down = min(max((row - y) * 3.0, -speed), speed)
      :boids_vec.scale(:boids_vec.sub({dir * speed, down}, vel), 5.0)
    end

    # A head: it turns at a side or at an obstacle.
    @impl true
    def handle_decide(%{obstacles: obstacles}, %{pos: pos, state: %{look: :head} = state} = boid) do
      if Game.turn?(pos, state.dir, obstacles) do
        {row, way} = Game.next_row(state.row, state.way)
        {:ok, %{boid | state: %{state | dir: -state.dir, row: row, way: way}}}
      else
        {:ok, boid}
      end
    end

    # A body segment: it makes its relation at its first step. After that,
    # with no leader, it is a head.
    def handle_decide(%{related: related}, %{id: id, state: state} = boid) do
      case related.(id, :follows) do
        [_leader | _] ->
          {:ok, boid}

        [] when not state.linked ->
          case :boids.relate(state.space, id, :follows, state.leader) do
            :ok -> {:ok, %{boid | state: %{state | linked: true}}}
            {:error, _} -> {:ok, head(boid)}
          end

        [] ->
          {:ok, head(boid)}
      end
    end

    # A body segment becomes a head: it crawls on in the direction that it
    # moves, on the row nearest to it.
    defp head(%{pos: {_x, y}, vel: {vx, _vy}, state: state} = boid) do
      dir = if vx < 0, do: -1, else: 1
      state = %{state | look: :head, linked: true, dir: dir, row: Game.row(y), way: -1}
      %{:boids_boid.update(boid, rules(:head, state.speed)) | state: state, data: %{head: true}}
    end

    # A drop hit the segment: it tells the director, and stops. The world
    # removes it and its relations.
    @impl true
    def handle_cast(:hit, %{pos: pos, data: %{head: head}, state: state} = boid) do
      GenServer.cast(state.director, {:fell, state.round, head, pos})
      {:stop, :normal, boid}
    end
  end

  defmodule Drop do
    @moduledoc """
    A drop of water that the gardener sprays. It flies up in a line. At
    each step it looks along its way for this step: a segment near that
    way gets the message `hit`, and the drop stops. A stone or a leaf on
    that way stops the drop too. A drop that leaves the garden stops.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.CaterpillarDrop, as: Game

    @impl true
    def init(%{pos: pos, vel: vel, director: director}) do
      speed = :boids_vec.norm(vel)

      {:ok,
       %{
         pos: pos,
         vel: vel,
         group: :drops,
         perception: 9,
         rules: [],
         min_speed: speed,
         max_speed: speed,
         state: %{director: director}
       }}
    end

    @impl true
    def handle_decide(%{neighbors: neighbors, obstacles: obstacles, lookup: lookup, dt: dt}, boid) do
      path = :boids_vec.scale(boid.vel, dt)
      segments = for %{group: :segments} = n <- neighbors, Game.pass(n.offset, path) <= Game.hit_distance(), do: n

      blocked =
        Enum.any?(obstacles, fn %{pos: at, radius: r} ->
          Game.pass(:boids_vec.sub(at, boid.pos), path) <= r
        end)

      case segments do
        [target | _] ->
          # The id of a boid is not its process: the row of the boid has it.
          with {:ok, %{pid: pid}} <- lookup.(target.id), do: :gen_boid.cast(pid, :hit)
          {:stop, :normal, boid}

        [] when blocked ->
          GenServer.cast(boid.state.director, {:splash, boid.pos})
          {:stop, :normal, boid}

        [] ->
          {:ok, boid}
      end
    end

    @impl true
    def handle_act(%{pos: {_x, y}} = boid) do
      {{_, _}, {_, top}} = Game.garden()
      if y > top + 2, do: {:stop, :normal, boid}, else: {:ok, boid}
    end
  end

  defmodule Gardener do
    @moduledoc """
    The gardener. The person moves it in the bed with the keys `left`,
    `right`, `up` and `down`, and sprays drops with `spray`. Its force
    is a rule of its own (`walk/3`), a function that reads the keys, and
    `contain` keeps it in the bed.

    A head that touches the gardener takes a life: the gardener tells
    the director, and is then safe for 2.5 seconds.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.CaterpillarDrop, as: Game

    @walk 24.0
    @drop 70.0

    @impl true
    def init(%{pos: pos, space: space, director: director}) do
      state = %{space: space, director: director, keys: %{}, wait: 0, safe: Game.steps(2000)}

      {:ok,
       %{
         id: :gardener,
         pos: pos,
         vel: {0.0, 0.0},
         group: :gardener,
         perception: 6,
         max_speed: @walk,
         max_force: 300,
         rules: [{&Gardener.walk/3, 1.0}, {:contain, 2.0, %{bounds: Game.bed(), margin: 1.0}}],
         state: state,
         data: %{safe: true}
       }}
    end

    @doc "The force of the gardener: to the velocity that the keys ask for. With no key, it stops."
    def walk(%{vel: vel, state: %{keys: keys}}, _neighbors, _seen) do
      x = if(keys[:right], do: 1.0, else: 0.0) - if(keys[:left], do: 1.0, else: 0.0)
      y = if(keys[:up], do: 1.0, else: 0.0) - if(keys[:down], do: 1.0, else: 0.0)
      :boids_vec.scale(:boids_vec.sub(:boids_vec.scale(:boids_vec.normalize({x, y}), @walk), vel), 8.0)
    end

    # A head that touches the gardener takes a life.
    @impl true
    def handle_decide(%{neighbors: neighbors}, %{pos: pos, state: %{safe: 0} = state} = boid) do
      if Enum.any?(
           neighbors,
           &(match?(%{group: :segments, data: %{head: true}}, &1) and &1.dist <= Game.bite_distance())
         ) do
        GenServer.cast(state.director, {:bitten, pos})
        {:ok, %{boid | state: %{state | safe: Game.steps(2500)}}}
      else
        {:ok, boid}
      end
    end

    def handle_decide(_seen, boid), do: {:ok, boid}

    # The gardener stays in the bed, and sprays a drop each 250 ms while
    # the person holds the key.
    @impl true
    def handle_act(%{pos: {x, y}, state: state} = boid) do
      {{x0, y0}, {x1, y1}} = Game.bed()
      pos = {min(max(x, x0), x1), min(max(y, y0), y1)}

      wait =
        if state.keys[:spray] == true and state.wait == 0 do
          drop = %{pos: :boids_vec.add(pos, {0.0, 2.0}), vel: {0.0, @drop}, director: state.director}
          {:ok, _} = :gen_boid.start(state.space, Drop, drop)
          Game.steps(250)
        else
          max(state.wait - 1, 0)
        end

      safe = max(state.safe - 1, 0)
      {:ok, %{boid | pos: pos, state: %{state | wait: wait, safe: safe}, data: %{safe: safe > 0}}}
    end

    @impl true
    def handle_cast({:keys, keys}, %{state: state} = boid), do: {:noreply, %{boid | state: %{state | keys: keys}}}
  end

  defmodule Director do
    @moduledoc """
    The process of a game: the garden, the state (`playing`, `clear`,
    `won` or `lost`), the score, the lives, and the boids of a garden.

    The segments tell the director when a drop hits them, and the
    gardener tells it when a head touches it. Each start of the
    caterpillar is a round: a message of a segment of an old round
    changes nothing.
    """
    use GenServer
    alias BoidsExamples.Games.CaterpillarDrop, as: Game

    # The names of the keys from the page. A name that is not here is
    # not a key: the director makes no atom from the input.
    @keys %{"left" => :left, "right" => :right, "up" => :up, "down" => :down, "spray" => :spray}
    @lives 3

    @doc """
    The gardens of the game. A chain has its length, the side where its
    tail starts, and its row (0 is the top row). A stone and a leaf are
    `{X, Y, Radius}`: obstacles of the world. `speed` is the speed of the
    heads, in units for each second.
    """
    def gardens do
      [
        %{
          name: "Lettuce bed",
          speed: 20.0,
          chains: [%{length: 10, side: :left, row: 0}],
          stones: [{30, 70, 2.5}, {118, 56, 3}, {66, 42, 2.5}, {136, 35, 2.5}],
          leaves: [{92, 77, 3.5}, {46, 56, 3.5}, {100, 31, 3}, {22, 35, 3}]
        },
        %{
          name: "Bean rows",
          speed: 21.0,
          chains: [%{length: 12, side: :right, row: 0}],
          stones: [{40, 74, 2.5}, {120, 74, 2.5}, {80, 46, 2.5}, {40, 32, 2.5}, {120, 32, 2.5}],
          leaves: [{80, 67, 3}, {40, 53, 3}, {120, 53, 3}, {80, 28, 3}, {140, 63, 3}]
        },
        %{
          name: "Herb spiral",
          speed: 22.0,
          chains: [%{length: 14, side: :left, row: 0}],
          stones: [{80, 52, 4}, {94, 60, 2.5}, {66, 44, 2.5}, {98, 40, 2.5}, {58, 66, 2.5}],
          leaves: [{80, 72, 3.5}, {108, 50, 3}, {52, 52, 3}, {78, 33, 3.5}, {24, 70, 3}, {136, 34, 3}]
        },
        %{
          name: "Cabbage patch",
          speed: 23.0,
          chains: [%{length: 16, side: :right, row: 0}],
          stones: [{20, 60, 3}, {140, 44, 3}, {100, 77, 2.5}],
          leaves: [
            {40, 70, 4},
            {80, 70, 4},
            {120, 66, 4},
            {60, 52, 4},
            {100, 50, 4},
            {40, 34, 4},
            {80, 33, 4},
            {120, 30, 4}
          ]
        },
        %{
          name: "Old orchard",
          speed: 24.0,
          chains: [%{length: 12, side: :left, row: 0}, %{length: 10, side: :right, row: 1}],
          stones: [{18, 62, 3}, {142, 62, 3}, {62, 48, 2.5}, {98, 48, 2.5}, {80, 30, 3}],
          leaves: [{40, 72, 3.5}, {120, 72, 3.5}, {80, 60, 4}, {36, 34, 3.5}, {124, 34, 3.5}, {80, 77, 3}]
        }
      ]
    end

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})

    # --- GenServer -------------------------------------------------------

    @impl true
    def init({space, options}) do
      state = %{
        space: space,
        options: options,
        number: 0,
        garden: nil,
        state: :playing,
        round: 0,
        score: 0,
        best: 0,
        lives: Map.get(options, :lives, @lives),
        left: 0,
        hits: 0,
        bitten: nil,
        pops: [],
        pop: 0
      }

      # The director stops with the world.
      Process.monitor(space.owner)
      {:ok, garden(state, Map.get(options, :garden, 1))}
    end

    @impl true
    def handle_call(:status, _from, state) do
      rows = :boids.snapshot(state.space, :local)
      segments = for %{group: :segments} = row <- rows, do: row
      chains = Enum.count(segments, &match?(%{data: %{head: true}}, &1))

      status = %{
        r: [
          ["Garden", "#{state.number} of #{length(gardens())}"],
          ["Score", state.score],
          ["Lives", state.lives],
          ["Segments", length(segments)],
          ["Chains", chains]
        ],
        h: header(state.garden),
        x: %{
          state: state.state,
          garden: state.number,
          gardens: length(gardens()),
          name: state.garden.name,
          score: state.score,
          best: state.best,
          lives: state.lives,
          left: state.left,
          segments: length(segments),
          chains: chains,
          leaves: for({x, y, r} <- state.garden.leaves, do: [x, y, r]),
          bitten: state.bitten != nil and now() - state.bitten < 4000,
          pops: state.pops
        }
      }

      {:reply, status, state}
    end

    # A drop hit a segment of this round: 10 points, or 50 for a head.
    @impl true
    def handle_cast({:fell, round, head, pos}, %{state: :playing, round: round} = state) do
      score = state.score + if(head, do: 50, else: 10)
      state = %{state | score: score, best: max(state.best, score), left: state.left - 1, hits: state.hits + 1}
      state = pop(state, pos, if(head, do: 1, else: 0))
      {:noreply, if(state.left <= 0, do: clear(state), else: state)}
    end

    def handle_cast({:splash, pos}, %{state: :playing} = state), do: {:noreply, pop(state, pos, 2)}

    # A head touched the gardener: one life less. The rest of the
    # caterpillar climbs back to the top, or the game is lost.
    def handle_cast({:bitten, pos}, %{state: :playing} = state) do
      state = pop(%{state | lives: state.lives - 1, bitten: now()}, pos, 3)

      if state.lives <= 0 do
        keys(state, %{})
        {:noreply, %{state | state: :lost}}
      else
        {:noreply, back(state)}
      end
    end

    def handle_cast({:input, %{"keys" => names}}, %{state: :playing} = state) when is_list(names) do
      keys = for name <- names, Map.has_key?(@keys, name), into: %{}, do: {Map.fetch!(@keys, name), true}
      keys(state, keys)
      {:noreply, state}
    end

    # The next garden after a clear garden. After the end of the game, a
    # new game.
    def handle_cast({:input, %{"go" => true}}, %{state: :clear} = state),
      do: {:noreply, garden(state, state.number + 1)}

    def handle_cast({:input, %{"go" => true}}, %{state: done} = state) when done in [:won, :lost],
      do: {:noreply, new(state)}

    def handle_cast({:input, %{"again" => true}}, state), do: {:noreply, new(state)}
    def handle_cast(_message, state), do: {:noreply, state}

    @impl true
    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    # A new game: the first garden, a score of 0, and all the lives.
    defp new(state) do
      garden(%{state | score: 0, lives: Map.get(state.options, :lives, @lives)}, Map.get(state.options, :garden, 1))
    end

    # All the segments are gone: the garden is clear, or the game is won
    # after the last garden.
    defp clear(state) do
      keys(state, %{})
      %{state | state: if(state.number >= length(gardens()), do: :won, else: :clear)}
    end

    # The keys of the person go to the gardener.
    defp keys(state, keys) do
      case :boids.whereis(state.space, :gardener) do
        pid when is_pid(pid) -> :gen_boid.cast(pid, {:keys, keys})
        :undefined -> :ok
      end
    end

    # An event for the page: a segment or a head that a drop hit (0, 1), a
    # drop that hit a stone or a leaf (2), and a bite (3). The page draws
    # each new event one time.
    defp pop(state, {x, y}, kind) do
      pop = state.pop + 1

      %{
        state
        | pop: pop,
          pops: Enum.take([[pop, Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), kind] | state.pops], 8)
      }
    end

    # Start a garden: clear the world, then the stones and the leaves,
    # the gardener and the caterpillar.
    defp garden(%{space: space, options: options} = state, number) do
      for %{id: id} <- :boids.snapshot(space, :local), do: :boids.remove(space, id)
      for %{id: id} <- :boids.obstacles(space), do: :boids.remove_obstacle(space, id)

      setting = Map.merge(Enum.at(gardens(), number - 1), Map.take(options, [:speed, :chains, :stones, :leaves]))

      for {{x, y, r}, n} <- Enum.with_index(setting.stones),
          do: :ok = :boids.set_obstacle(space, {:stone, n}, {x, y}, r)

      for {{x, y, r}, n} <- Enum.with_index(setting.leaves), do: :ok = :boids.set_obstacle(space, {:leaf, n}, {x, y}, r)

      gardener = %{pos: Map.get(options, :gardener, {80.0, 6.0}), space: space, director: self()}
      {:ok, _} = :gen_boid.start(space, Gardener, gardener)

      state = %{state | number: number, garden: setting, state: :playing, bitten: nil, pops: []}
      round = state.round + 1

      left =
        setting.chains
        |> Enum.with_index()
        |> Enum.reduce(0, fn {chain, c}, sum -> sum + chain(state, round, c, chain) end)

      %{state | round: round, left: left}
    end

    # The rest of the caterpillar climbs back to the top: one chain with
    # all the segments that are left.
    defp back(%{space: space} = state) do
      for %{id: id, group: group} <- :boids.snapshot(space, :local), group in [:segments, :drops] do
        :boids.remove(space, id)
      end

      round = state.round + 1
      side = Enum.random([:left, :right])
      chain(state, round, 0, %{length: state.left, side: side, row: 0})
      %{state | round: round}
    end

    # Start the chain number c of a round: the head first, then each
    # segment with the id of the segment before it. The result is the
    # number of segments.
    defp chain(%{space: space, garden: setting}, round, c, %{at: places, dir: dir}) do
      places
      |> Enum.with_index()
      |> Enum.reduce(nil, fn {pos, n}, leader ->
        id = {:segment, round, c, n}

        options = %{
          id: id,
          pos: pos,
          dir: dir,
          leader: leader,
          speed: setting.speed,
          space: space,
          director: self(),
          round: round
        }

        {:ok, _} = :gen_boid.start(space, Segment, options)
        id
      end)

      length(places)
    end

    # A chain of a garden lies along its row, with its tail at its side.
    defp chain(state, round, c, %{length: count, side: side, row: row}) do
      {{x0, _}, {x1, _}} = Game.garden()
      y = 84.0 - row * Game.row_step()
      {from, dir} = if side == :left, do: {x0 + 2.0, 1}, else: {x1 - 2.0, -1}
      places = for k <- (count - 1)..0//-1, do: {from + dir * k * Game.gap(), y}
      chain(state, round, c, %{at: places, dir: dir})
    end

    defp now, do: System.monotonic_time(:millisecond)

    # The header for the page: the ground, the bed, the stones (the page
    # draws the leaves), and the leaves.
    defp header(setting) do
      {{x0, y0}, {x1, y1}} = Game.bed()

      %{
        ground: "grass",
        zones: [[x0, y0, x1, y1, "fur"]],
        rocks: for({x, y, r} <- setting.stones, do: [x, y, r]),
        leaves: for({x, y, r} <- setting.leaves, do: [x, y, r])
      }
    end
  end

  # --- The scene ---------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: the garden, the lives, the speed, the chains (each one a
  # list of places, the head first, and a direction), the stones, the
  # leaves and the place of the gardener.
  @impl true
  def start(options) do
    {:ok, world} =
      :boids.start_world(
        bounds: {{0, 0}, {@width, @height}},
        wrap: false,
        cell_size: 10,
        relations: :acyclic,
        defaults: %{tick: BoidsExamples.Scene.tick()}
      )

    space = :boids.space(world)
    {:ok, director} = Director.start_link(space, options || %{})
    {:ok, %{space: space, director: director}}
  end

  @impl true
  def kinds(_scene) do
    [
      %{name: "gardener", shape: "gardener", color: "warm", size: 2.8},
      %{name: "heads", shape: "caterpillar", color: "plum", size: 1.5},
      %{name: "segments", shape: "caterpillar", color: "leaf", size: 1.5},
      %{name: "drops", shape: "drop", color: "cool", size: 0.85}
    ]
  end

  @impl true
  def header(%{director: director}), do: Director.status(director).h

  # The size of the gardener is 1 while it is safe: the page makes it blink.
  @impl true
  def look(_scene, %{group: :gardener, data: %{safe: safe}}), do: {0, :math.pi() / 2, if(safe, do: 1, else: 0)}
  def look(_scene, %{group: :segments, data: %{head: true}, vel: vel}), do: {1, BoidsExamples.Scene.angle(vel), 0}
  def look(_scene, %{group: :segments, vel: vel}), do: {2, BoidsExamples.Scene.angle(vel), 0}
  def look(_scene, %{vel: vel}), do: {3, BoidsExamples.Scene.angle(vel), 0}

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
