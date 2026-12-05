defmodule BoidsExamples.Games.CreekPool do
  @moduledoc """
  Creek Pool: a fishing game. The person walks along the bank of a small
  creek and casts a bait. The fish swim as they do in a real creek: the
  minnows swim in schools, the bluegill stay near cover, the trout hold
  in the slack water behind the rocks, and a pike waits in the weeds. A
  fish that sees the person darts away, and its school goes with it.

  The water has a depth, a current and a clarity. Each cell of the creek
  is a terrain of a grid (`boids_grid`): a shallow riffle, a run, slack
  water behind a rock, a deep pool, a weed bed, a log, and the same water
  when it is muddy. The terrain has these properties:

  - The **opacity**: a fish sees its neighbors through the cells, to the
    distance `perception * clarity` (the sight of `boids_boid`). Muddy
    water and weeds hide the fish from each other. A rock hides a trout
    from the bank.
  - The **sight** (data): how far a fish notices a neighbor that darts
    away. In clear water a startle goes through a school at once. In
    muddy water only the fish near each other notice, so the startle is
    slow, and most of the school stays.
  - The **speed**: a fish is slower in the weeds.
  - The **data**: the depth, the current, and how well the person sees a
    fish there from above. A rule of the game reads the current from the
    grid, and the bait drifts with it.

  The example shows these parts of the library:

  - A grid with terrains (`boids_grid`), and `boids_grid:clarity/3`: a
    fish sees the person on the bank only through clear water, in its
    angle of view (`fov`). Come from downstream, behind the trout.
  - Two grids for one world: rain makes the water muddy, and the
    director gives the world the grid of the muddy creek
    (`boids:set_grid/3`).
  - A field of directions to the cover (`boids_field`): a startled fish
    flows to the weeds, the log and the deep water.
  - A startle that goes from fish to fish through what each fish sees,
    with a short delay, and a pike that lunges at a minnow.

  The `Director` is the process of a morning at the creek: the bait, the
  bite, the fish book, the water, and the signs (a swirl, a splash,
  birds) that show where the fish are.
  """
  @behaviour BoidsExamples.Scene
  use BoidsExamples.Game

  @impl BoidsExamples.Game
  def info do
    %{
      slug: "creek-pool",
      title: "Creek Pool",
      tag: "Tap",
      pitch:
        "Fish a small creek. Read the water for its depth and its current, pick a worm, a fly or a spinner, and cast where the fish are. A fish that sees you darts away, and its school goes with it.",
      shows:
        "a grid with terrains: each cell has an opacity, a speed and data of the game (the depth and the current). A fish sees its neighbors and the person through clear water, so mud slows a startle, and a rock hides a trout.",
      icon:
        ~S(<path class="fill-cool" d="M0 18h56v32H0z" opacity="0.35"/><path class="fill-cool" d="M16 30h26v12H16z" opacity="0.5"/><circle class="fill-rock" cx="12" cy="26" r="4"/><path class="fill-warm" d="M22 36l8-4v8z"/><ellipse class="fill-warm" cx="34" cy="36" rx="7" ry="3"/><circle class="fill-boid" cx="46" cy="8" r="4"/><path class="stroke-boid" d="M46 8L30 24" fill="none" stroke-width="1.5"/><circle class="fill-warm" cx="30" cy="25" r="2"/>),
      order: 250
    }
  end

  @width 160
  @height 90
  @cell 5.0

  # The person sees a fish from far when the person walks, and from near
  # when the person stands still. A wary fish sees a little farther.
  @walk_range 60.0
  @still_range 25.0

  @doc """
  The creek: rows of text, the top first. The person stands on the top
  bank. The water flows to the larger x.

  - `B` is the bank, `R` a rock.
  - `-` is a riffle (shallow and fast), `.` a run, `s` slack water behind
    a rock, `o` the deep pool, `w` weeds, and `L` a log.
  - `:`, `;` and `O` are a run, slack water and a pool of muddy water.
  """
  def rows do
    [
      "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB",
      "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB",
      "------.....BBB.........LLLL::::B",
      "------.....................:::::",
      "------...............Rsss..:::::",
      "------..RRssss.............:R;;;",
      "------..RRssss.ooooo.......:::::",
      "------.......oooooooo......:::::",
      "------......ooooooooo......:OOO:",
      "------.......ooooooo.......:OOO:",
      "------..........ooo........:OOO:",
      "------.....................:::::",
      "------....wwwwwww..........:::::",
      "------...wwwwwwwww.........:::ww",
      "------..wwwwwwwwBB.........::www",
      "BBBBB-....BBBBBBBBBB......BBB:::",
      "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB",
      "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"
    ]
  end

  # The water of each character: its place, its depth in feet, its
  # current in units per second, and true for muddy water.
  @water %{
    ?- => {:riffle, 1.0, 9.0, false},
    ?. => {:run, 2.0, 5.0, false},
    ?s => {:slack, 2.5, 0.6, false},
    ?o => {:pool, 5.0, 2.0, false},
    ?: => {:run, 2.5, 4.5, true},
    ?; => {:slack, 3.0, 0.6, true},
    ?O => {:pool, 5.0, 1.8, true},
    ?w => {:weeds, 2.0, 1.2, false},
    ?L => {:log, 3.0, 2.0, false}
  }

  @doc "The legend of the creek: for each character of water, its place, its depth, its current and if it is muddy."
  def legend do
    for {char, {place, depth, current, muddy}} <- Enum.sort(@water),
        do: %{char: <<char>>, place: place, depth: depth, current: current, muddy: muddy}
  end

  @doc """
  The terrains of the creek in a weather (`:clear` or `:rain`). The
  opacity is what one cell removes from the sight of a fish. The data
  has the depth, the current, and `vis`: the part of the light from a
  fish that comes up to the person, `(1 - O) ^ depth`, less under cover.
  """
  def terrains(water) do
    rain = water == :rain

    land = %{
      ?B => %{blocked: true, opacity: 0.0, data: data(:bank, 0.0, 0.0, 1.0, false, 1.0)},
      ?R => %{blocked: true, opacity: 1.0, data: data(:rock, 0.0, 0.0, 1.0, false, 1.0)}
    }

    Enum.reduce(@water, land, fn {char, {place, depth, current, muddy}}, acc ->
      cover = place in [:weeds, :log]

      opacity =
        case {place, muddy, rain} do
          {:weeds, _, false} -> 0.6
          {:weeds, _, true} -> 0.65
          {:log, _, false} -> 0.5
          {:log, _, true} -> 0.58
          {_, true, false} -> 0.5
          {_, true, true} -> 0.6
          {_, false, false} -> 0.0
          {_, false, true} -> 0.15
        end

      haze =
        case {muddy, rain} do
          {false, false} -> 0.06
          {false, true} -> 0.2
          {true, false} -> 0.3
          {true, true} -> 0.38
        end

      vis = :math.pow(1 - haze, depth) * if(cover, do: 0.45, else: 1.0)
      # How far a fish notices a fish that darts away, as a part of 9
      # units: in muddy water, only a fish that touches it.
      sight = if(muddy, do: if(rain, do: 0.25, else: 0.3), else: if(rain, do: 0.7, else: 1.0))
      speed = if(place == :weeds, do: 0.6, else: if(place == :log, do: 0.8, else: 1.0))

      Map.put(acc, char, %{
        opacity: opacity,
        speed: speed,
        cost: (1 + 0.1 * current) / speed,
        data: data(place, depth, current, Float.round(vis, 3), muddy, sight)
      })
    end)
  end

  defp data(place, depth, current, vis, muddy, sight),
    do: %{place: place, depth: depth, current: current, vis: vis, muddy: muddy, sight: sight}

  @doc "The grid of the creek in a weather. The first row of the text is the top of the world."
  def grid(water) do
    :boids_grid.from_rows(Enum.reverse(rows()), %{cell_size: @cell, terrains: terrains(water)})
  end

  @doc "The cells with one of these characters (`{i, j}`, with `j` from the bottom)."
  def cells(chars) do
    top = length(rows()) - 1

    for {row, r} <- Enum.with_index(rows()),
        {char, i} <- Enum.with_index(String.to_charlist(row)),
        char in chars,
        do: {i, top - r}
  end

  @doc "The data of the terrain at a position (the bank outside the grid)."
  def here(grid, pos), do: :boids_grid.terrain(grid, :boids_grid.cell(grid, pos)).data

  @doc "The box of the world."
  def box, do: {@width, @height}

  @doc "The distance at which a fish notices the person: far when the person walks."
  def range(moving, wary) do
    base = if moving, do: @walk_range, else: @still_range
    if wary, do: base * 1.25, else: base
  end

  @doc """
  The kinds of fish. `cruise` and `flee` are speeds, `perception` the
  sight of the fish, `leash` how far it swims from home, `window` the
  seconds of a bite, and `baits` the baits that it takes, each with the
  distance at which it sees that bait in clear water.
  """
  def species do
    %{
      minnow: %{
        name: "minnow",
        cruise: 6.0,
        flee: 22.0,
        perception: 24,
        leash: 18,
        window: 1.4,
        baits: %{worm: 15, fly: 15}
      },
      bluegill: %{name: "bluegill", cruise: 4.0, flee: 14.0, perception: 24, leash: 14, window: 1.4, baits: %{worm: 18}},
      trout: %{
        name: "rainbow trout",
        cruise: 5.0,
        flee: 26.0,
        perception: 30,
        leash: 8,
        window: 1.2,
        baits: %{worm: 22, fly: 30, spinner: 25}
      },
      pike: %{
        name: "northern pike",
        cruise: 3.0,
        flee: 18.0,
        perception: 45,
        leash: 6,
        window: 1.0,
        baits: %{spinner: 45}
      }
    }
  end

  @doc "The kinds of fish, in the order of the page."
  def kinds_of_fish, do: [:minnow, :bluegill, :trout, :pike]

  @doc "The baits, in the order of the page."
  def baits, do: [:worm, :fly, :spinner]

  @doc """
  The fish of a morning: three schools of minnows, two groups of
  bluegill, three trout behind the rocks, and a pike in the weeds. Each
  is `{kind, home, count}`.
  """
  def stock do
    [
      {:minnow, {48.0, 34.0}, 18},
      {:minnow, {110.0, 60.0}, 16},
      {:minnow, {140.0, 30.0}, 16},
      {:bluegill, {65.0, 32.0}, 4},
      {:bluegill, {122.0, 72.0}, 4},
      {:trout, {53.0, 60.0}, 1},
      {:trout, {113.0, 67.5}, 1},
      {:trout, {148.0, 62.5}, 1},
      {:pike, {62.0, 27.5}, 1}
    ]
  end

  defmodule Fish do
    @moduledoc """
    A fish. Its state has its kind, its home and its mode: `calm` (or
    `lurk` for the pike), `startled`, `chase` (it swims to the bait),
    `hold` (it has the bait), and for the pike `lunge` and `back`. Its
    data shows its neighbors if it is startled, and from where.

    - A calm fish looks for the person each 0.15 second. It sees the
      person in its angle of view, to the distance of the range
      (`BoidsExamples.Games.CreekPool.range/2`) multiplied by the
      clarity of the water between them (`boids_grid:clarity/3`).
    - A fish that sees 2 startled neighbors, or that sees a startled
      fish in 1 of 5 of its neighbors, is startled after a short delay.
      It sees its neighbors only through clear water.
    - A startled fish flees, then swims to cover with the field `cover`.
      For 10 seconds after a startle it is wary: it takes no bait.
    - A calm fish that sees a bait that it likes swims to it, and tells
      the director when it takes it.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.CreekPool

    @fov 4 * :math.pi() / 3

    @impl true
    def init(%{id: id, kind: kind, pos: pos, director: director} = arg) do
      # A test gives a seed: the fish then makes the same choices each time.
      if seed = Map.get(arg, :seed), do: :rand.seed(:exsss, seed)
      spec = Map.fetch!(CreekPool.species(), kind)
      base = if kind == :pike, do: :lurk, else: :calm

      state = %{
        kind: kind,
        home: Map.get(arg, :home, pos),
        director: director,
        mode: base,
        startle: 0.0,
        rest: 0.0,
        wary: 0.0,
        react: -1.0,
        from: nil,
        look: :rand.uniform() * 0.15,
        chase: 0.0,
        heading: :math.pi(),
        cool: 6.0,
        lunge: 0.0,
        prey: nil,
        lure: nil,
        watch: false,
        vis: 1.0,
        sight: 1.0
      }

      boid =
        %{
          id: id,
          pos: pos,
          vel: {-0.1, 0.0},
          group: kind,
          perception: spec.perception,
          fov: @fov,
          grid: :creek,
          max_force: 40,
          state: state
        }
        |> Map.merge(look(base, state))

      {:ok, Map.put(boid, :data, data(state))}
    end

    @doc "The rules and the speed of a fish in a mode."
    def look(mode, %{kind: kind, home: home} = state) do
      spec = Map.fetch!(CreekPool.species(), kind)
      walls = {:walls, 2.0, %{margin: 3}}

      case {mode, kind} do
        {:calm, :minnow} ->
          %{
            max_speed: spec.cruise,
            rules: [
              {:separation, 1.6, %{radius: 2.5}},
              {:alignment, 0.8, %{radius: 12}},
              {:cohesion, 0.7, %{radius: 12}},
              {:wander, 0.6},
              {&Fish.home/3, 1.0},
              {&Fish.current/3, 1.0},
              walls
            ]
          }

        {:calm, :bluegill} ->
          %{
            max_speed: spec.cruise,
            rules: [
              {:separation, 1.5, %{radius: 3}},
              {:alignment, 0.4, %{radius: 10}},
              {:cohesion, 0.6, %{radius: 10}},
              {:wander, 0.5},
              {&Fish.home/3, 1.0},
              {&Fish.current/3, 1.0},
              walls
            ]
          }

        {:calm, :trout} ->
          %{
            max_speed: spec.cruise,
            rules: [
              {:arrive, 1.5, %{target: home, slow_radius: 6}},
              {:separation, 1.0, %{radius: 3}},
              {&Fish.current/3, 1.0},
              walls
            ]
          }

        {:lurk, :pike} ->
          %{max_speed: spec.cruise, rules: [{:arrive, 1.5, %{target: home, slow_radius: 5}}, walls]}

        {:back, :pike} ->
          %{max_speed: 6.0, rules: [{:arrive, 1.5, %{target: home, slow_radius: 5}}, walls]}

        {:lunge, :pike} ->
          %{max_speed: 40.0, rules: [{:pursue, 2.0, %{target: {:boid, state.prey}}}]}

        {:startled, _} ->
          %{
            max_speed: spec.flee,
            rules: [
              {:flee, 3.0, %{target: state.from, radius: 40}},
              {:flow, 1.5, %{field: {:named, :cover}}},
              {:separation, 1.0, %{radius: 2.5}},
              walls
            ]
          }

        # A spinner swims fast: a fish chases it at its full speed.
        {:chase, _} ->
          %{
            max_speed: if(Map.get(state, :lure) == :spinner, do: spec.flee, else: spec.cruise * 1.5),
            rules: [{:seek, 1.5, %{target: {:boid, :bobber}}}, {:walls, 1.0, %{margin: 2}}]
          }

        {:hold, _} ->
          %{max_speed: 6.0, rules: [{:arrive, 2.0, %{target: {:boid, :bobber}, slow_radius: 3}}]}
      end
    end

    @doc "A rule: back to the home of the fish, when it is farther than its leash."
    def home(%{pos: pos, state: %{home: home, kind: kind}}, _neighbors, _seen) do
      leash = Map.fetch!(CreekPool.species(), kind).leash
      off = :boids_vec.sub(home, pos)
      dist = :boids_vec.norm(off)

      if dist > leash,
        do: :boids_vec.scale(:boids_vec.normalize(off), min((dist - leash) * 0.6, 8.0)),
        else: {0.0, 0.0}
    end

    @doc "A rule: the current of the cell of the fish pushes it downstream (the data of the terrain)."
    def current(%{pos: pos}, _neighbors, %{grids: %{creek: grid}}) do
      {CreekPool.here(grid, pos).current * 0.5, 0.0}
    end

    def current(_boid, _neighbors, _seen), do: {0.0, 0.0}

    @impl true
    def handle_decide(%{grids: %{creek: grid}, dt: dt} = seen, %{pos: pos, state: state0} = boid) do
      state = %{
        state0
        | startle: max(state0.startle - dt, 0.0),
          rest: max(state0.rest - dt, 0.0),
          wary: max(state0.wary - dt, 0.0),
          look: state0.look - dt,
          cool: max(state0.cool - dt, 0.0),
          lunge: max(state0.lunge - dt, 0.0),
          chase: if(state0.mode == :chase, do: state0.chase + dt, else: 0.0),
          vis: CreekPool.here(grid, pos).vis,
          sight: CreekPool.here(grid, pos).sight
      }

      boid = decide(seen, grid, %{boid | state: state})
      {:ok, %{boid | data: data(boid.state)}}
    end

    def handle_decide(_seen, boid), do: {:ok, boid}

    # The fish has the bait: the director decides what comes next.
    defp decide(_seen, _grid, %{state: %{mode: :hold}} = boid), do: boid

    # Startled: it flees until the startle ends.
    defp decide(_seen, _grid, %{state: %{mode: :startled, startle: startle} = state} = boid) when startle > 0,
      do: %{boid | state: state}

    defp decide(_seen, _grid, %{state: %{mode: :startled} = state} = boid), do: calm(boid, state)

    # A startle of the neighbors, after a short delay.
    defp decide(seen, grid, %{state: %{react: react} = state} = boid) when react >= 0 do
      react = react - seen.dt

      if react < 0,
        do: startle(boid, %{state | react: -1.0}, state.from),
        else: decide_calm(seen, grid, %{boid | state: %{state | react: react}})
    end

    defp decide(seen, grid, boid), do: decide_calm(seen, grid, boid)

    defp decide_calm(seen, grid, %{pos: pos, state: state} = boid) do
      neighbors = seen.neighbors
      {sees, watch, state} = spot(seen, grid, pos, state)
      pike = lunging_pike(state, neighbors)
      # A pike does not dart away with the minnows: it hunts them. A fish
      # that darted away a short time ago does not dart again for its
      # neighbors, so a startle goes through a school once, as a wave.
      from = if state.react < 0 and state.rest == 0 and state.kind != :pike, do: alarm(neighbors, 9 * state.sight)

      cond do
        sees ->
          startle(boid, state, sees)

        pike != nil ->
          startle(boid, state, pike.pos)

        from != nil ->
          %{boid | state: %{state | react: 0.05 + :rand.uniform() * 0.1, from: from, watch: watch}}

        state.kind == :pike ->
          pike(seen, %{boid | state: %{state | watch: watch}})

        true ->
          bait(seen, %{boid | state: %{state | watch: watch}})
      end
    end

    # Each 0.15 second: does the fish see the person? The result is the
    # point to flee from (or false), and true when the person is near the
    # edge of its sight (the page draws a line from the fish).
    defp spot(seen, grid, pos, %{look: look} = state) when look <= 0 do
      state = %{state | look: 0.15}

      case seen.lookup.(:angler) do
        {:ok, %{pos: at, data: data}} ->
          range = CreekPool.range(Map.get(data, :moving, false), state.wary > 0)
          off = :boids_vec.sub(at, pos)
          dist = :boids_vec.norm(off)

          if dist > range * 1.6 do
            {false, false, state}
          else
            {hx, hy} = {:math.cos(state.heading), :math.sin(state.heading)}
            {ox, oy} = off
            facing = (hx * ox + hy * oy) / max(dist, 1.0e-6)
            clarity = if facing >= :math.cos(@fov / 2), do: :boids_grid.clarity(grid, pos, at), else: 0.0
            sees = if dist <= range * clarity, do: at, else: false
            {sees, dist <= 1.6 * range * clarity, state}
          end

        _ ->
          {false, false, state}
      end
    end

    defp spot(_seen, _grid, _pos, state), do: {false, state.watch, state}

    # A minnow startles when it sees the pike lunge.
    defp lunging_pike(%{kind: :minnow}, neighbors) do
      Enum.find(neighbors, &(&1.group == :pike and match?(%{lunge: true}, &1.data) and &1.dist <= 15))
    end

    defp lunging_pike(_state, _neighbors), do: nil

    # The point of a startle that the neighbors show: a startled fish
    # that it sees in the radius (9 units in clear water, less in muddy
    # water: the `sight` of the terrain). The startle goes from fish to
    # fish, each a moment later.
    defp alarm(neighbors, radius) do
      startled =
        for n <- neighbors,
            n.group in [:minnow, :bluegill, :trout],
            n.dist <= radius,
            match?(%{startled: true}, n.data),
            do: n

      case startled do
        [] -> nil
        [first | _] -> first.data.from || first.pos
      end
    end

    # A calm fish and the bait.
    defp bait(seen, %{state: %{mode: :calm, wary: wary} = state} = boid) when wary <= 0 do
      case seen_bait(seen.neighbors, state) do
        nil -> boid
        %{data: %{bait: lure}} -> mode(boid, :chase, %{state | lure: lure})
      end
    end

    defp bait(seen, %{state: %{mode: :chase} = state} = boid) do
      case seen_bait(seen.neighbors, state) do
        nil ->
          calm(boid, state)

        _bobber when state.chase > 5.0 ->
          calm(boid, state)

        %{dist: dist} when dist < 1.6 ->
          GenServer.cast(state.director, {:take, boid.id, state.kind})
          mode(boid, :hold, state)

        _bobber ->
          boid
      end
    end

    defp bait(_seen, boid), do: boid

    # The bait that the fish sees and likes: a fly only where the fish
    # sees the surface (clear water).
    defp seen_bait(neighbors, %{kind: kind, vis: vis}) do
      baits = Map.fetch!(CreekPool.species(), kind).baits

      Enum.find(neighbors, fn n ->
        with :bobber <- n.group,
             %{bait: bait, free: true} <- n.data,
             sight when is_number(sight) <- Map.get(baits, bait),
             true <- bait != :fly or vis >= 0.5 do
          n.dist <= sight * Map.get(n, :clarity, 1.0)
        else
          _ -> false
        end
      end)
    end

    # The pike waits, lunges at a minnow near it, and goes back.
    defp pike(seen, %{pos: pos, state: state} = boid) do
      case state.mode do
        :lurk ->
          prey =
            state.cool <= 0 &&
              Enum.find(seen.neighbors, fn n ->
                n.group == :minnow and n.dist <= 10 and Map.get(n, :clarity, 1.0) >= 0.35 and
                  not match?(%{startled: true}, n.data)
              end)

          if prey,
            do: mode(boid, :lunge, %{state | lunge: 0.9, prey: prey.id}),
            else: bait(seen, %{boid | state: %{state | mode: :calm}}) |> pike_mode()

        :lunge when state.lunge <= 0 ->
          mode(boid, :back, %{state | cool: 10.0 + :rand.uniform() * 6.0, prey: nil})

        :back ->
          if :boids_vec.dist(pos, state.home) < 3, do: mode(boid, :lurk, state), else: boid

        :chase ->
          bait(seen, boid)

        _ ->
          boid
      end
    end

    # The pike uses the calm mode of bait/2: back to lurk.
    defp pike_mode(%{state: %{mode: :calm} = state} = boid), do: %{boid | state: %{state | mode: :lurk}}
    defp pike_mode(boid), do: boid

    defp calm(%{state: %{kind: :pike}} = boid, state), do: mode(boid, :lurk, state)
    defp calm(boid, state), do: mode(boid, :calm, state)

    defp startle(boid, state, from) do
      if state.mode == :hold, do: GenServer.cast(state.director, {:lost, boid.id})

      mode(boid, :startled, %{
        state
        | startle: 1.0,
          rest: 5.0,
          wary: max(state.wary, 10.0),
          from: from,
          react: -1.0,
          watch: false
      })
    end

    # A change of mode changes the rules.
    defp mode(%{state: %{mode: mode}} = boid, mode, state) when mode != :startled, do: %{boid | state: state}

    defp mode(boid, mode, state) do
      state = %{state | mode: mode}
      %{:boids_boid.update(boid, look(mode, state)) | state: state}
    end

    @doc "The data that the neighbors and the page see."
    def data(state) do
      %{
        kind: state.kind,
        startled: state.startle > 0,
        from: state.from,
        wary: state.wary > 0,
        watch: state.watch,
        vis: state.vis,
        lunge: state.mode == :lunge,
        hooked: state.mode == :hold,
        heading: state.heading
      }
    end

    # Act: the direction of the fish. A fish that holds in the current
    # faces upstream.
    @impl true
    def handle_act(%{vel: vel, state: state} = boid) do
      heading = if :boids_vec.norm(vel) > 0.8, do: BoidsExamples.Scene.angle(vel), else: state.heading
      state = %{state | heading: heading}
      {:ok, %{boid | state: state, data: data(state)}}
    end

    @impl true
    def handle_cast(:denied, %{state: state} = boid), do: {:noreply, calm(boid, state)}

    def handle_cast({:spook, from}, %{state: state} = boid), do: {:noreply, startle(boid, %{state | mode: :calm}, from)}
    def handle_cast({:scare, from}, %{state: state} = boid), do: {:noreply, startle(boid, state, from)}

    def handle_cast({:let_go, wary}, %{state: state} = boid),
      do: {:noreply, calm(boid, %{state | wary: max(state.wary, wary)})}

    def handle_cast({:wary, wary}, %{state: state} = boid),
      do: {:noreply, %{boid | state: %{state | wary: max(state.wary, wary)}}}

    # Caught and let go near the bank: it swims away, and stays wary.
    def handle_cast({:caught, at, from}, %{state: state} = boid) do
      boid = :boids_boid.update(boid, %{pos: at, vel: {0.0, 0.0}})
      {:noreply, startle(boid, %{state | mode: :calm, wary: 25.0}, from)}
    end

    def handle_cast(_message, boid), do: {:noreply, boid}
  end

  defmodule Bobber do
    @moduledoc """
    The bait in the water. A worm hangs under a bobber near the bottom,
    and a fly floats on top: the two drift with the current of their
    cell (the data of the terrain). The water near the bottom is slower,
    so a worm drifts slower than a fly. The bait goes around a rock. A spinner comes back to the person.
    While a fish has the bait, the director holds it. Its data shows the
    bait, if it is free, and the depth of the water under it.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Games.CreekPool

    @impl true
    def init(%{pos: pos, bait: bait}) do
      {:ok,
       %{
         id: :bobber,
         pos: pos,
         vel: {0.0, 0.0},
         group: :bobber,
         perception: 1.0,
         grid: :creek,
         max_speed: if(bait == :spinner, do: 8.0, else: 9.0),
         max_force: 30,
         rules: [{&Bobber.carry/3, 1.0}],
         data: %{bait: bait, free: true, depth: 0.0, place: :run, muddy: false},
         state: %{bait: bait, hold: false}
       }}
    end

    @doc "The force of the bait: with the current, to the person (a spinner), or still (held)."
    def carry(%{vel: {vx, vy}, state: %{hold: true}}, _neighbors, _seen), do: {-vx * 4, -vy * 4}

    def carry(%{pos: pos, vel: vel, state: %{bait: :spinner}}, _neighbors, seen) do
      case seen.lookup.(:angler) do
        {:ok, %{pos: at}} ->
          wanted = :boids_vec.scale(:boids_vec.normalize(:boids_vec.sub(at, pos)), 8.0)
          :boids_vec.scale(:boids_vec.sub(wanted, vel), 2.0)

        _ ->
          {0.0, 0.0}
      end
    end

    # Water near the bottom moves slower than water on top, so a worm
    # drifts at less than half the speed of a fly.
    def carry(%{pos: {x, y} = pos, vel: vel, state: %{bait: bait}}, _neighbors, %{grids: %{creek: grid}}) do
      speed = CreekPool.here(grid, pos).current * if(bait == :worm, do: 0.4, else: 0.9)
      wanted = {speed, around(grid, {x + 4.0, y}, speed)}
      :boids_vec.scale(:boids_vec.sub(wanted, vel), 1.5)
    end

    def carry(_boid, _neighbors, _seen), do: {0.0, 0.0}

    # The water goes around a rock, and the bait goes with it: to the
    # nearer side that is open water.
    defp around(grid, {x, y} = ahead, speed) do
      open = fn at -> not :boids_grid.blocked(grid, :boids_grid.cell(grid, at)) end

      cond do
        open.(ahead) -> 0.0
        open.({x, y + 5.0}) -> speed
        open.({x, y - 5.0}) -> -speed
        true -> 0.0
      end
    end

    @impl true
    def handle_decide(%{grids: %{creek: grid}}, %{pos: pos, data: data} = boid) do
      here = CreekPool.here(grid, pos)
      {:ok, %{boid | data: %{data | depth: here.depth, place: here.place, muddy: here.muddy}}}
    end

    def handle_decide(_seen, boid), do: {:ok, boid}

    @impl true
    def handle_cast(:hold, %{state: state, data: data} = boid),
      do: {:noreply, %{boid | state: %{state | hold: true}, data: %{data | free: false}}}

    def handle_cast(:free, %{state: state, data: data} = boid),
      do: {:noreply, %{boid | state: %{state | hold: false}, data: %{data | free: true}}}

    def handle_cast(_message, boid), do: {:noreply, boid}
  end

  defmodule Angler do
    @moduledoc """
    The person on the bank. The keys move it, or a tap on the bank gives
    it a place to walk to. Its data shows the fish if it moves: a fish
    sees a person who walks from farther away. The person stays moving
    for 0.8 second after a stop.
    """
    @behaviour :gen_boid

    @speed 15.0

    @impl true
    def init(%{pos: pos}) do
      {:ok,
       %{
         id: :angler,
         pos: pos,
         group: :angler,
         perception: 1.0,
         max_speed: @speed,
         max_force: 80,
         rules: [{&Angler.legs/3, 1.0}],
         data: %{moving: false},
         state: %{keys: %{}, target: nil, quiet: 9.0}
       }}
    end

    @doc "The force of the person: to the velocity of the keys, or to the place of a tap."
    def legs(%{pos: {x, y}, vel: vel, state: %{keys: keys, target: target}}, _neighbors, _seen) do
      direction =
        cond do
          keys != %{} ->
            dx = if(keys[:right], do: 1.0, else: 0.0) - if(keys[:left], do: 1.0, else: 0.0)
            dy = if(keys[:up], do: 1.0, else: 0.0) - if(keys[:down], do: 1.0, else: 0.0)
            :boids_vec.normalize({dx, dy})

          target != nil ->
            {tx, ty} = target
            if abs(tx - x) + abs(ty - y) < 0.6, do: {0.0, 0.0}, else: :boids_vec.normalize({tx - x, ty - y})

          true ->
            {0.0, 0.0}
        end

      wanted = :boids_vec.scale(direction, @speed)

      # Slow down at the place of a tap.
      wanted =
        case target do
          {tx, ty} when keys == %{} -> :boids_vec.scale(wanted, min(1.0, :boids_vec.dist({x, y}, {tx, ty}) / 3))
          _ -> wanted
        end

      :boids_vec.scale(:boids_vec.sub(wanted, vel), 6.0)
    end

    @impl true
    def handle_decide(%{dt: dt}, %{pos: pos, vel: vel, state: state} = boid) do
      quiet = if :boids_vec.norm(vel) > 1.5, do: 0.0, else: state.quiet + dt
      target = if state.target != nil and :boids_vec.dist(pos, state.target) < 0.8, do: nil, else: state.target
      {:ok, %{boid | state: %{state | quiet: quiet, target: target}, data: %{moving: quiet < 0.8}}}
    end

    # Act: the person stays on the bank.
    @impl true
    def handle_act(%{pos: {x, y}} = boid), do: {:ok, %{boid | pos: {min(max(x, 3.0), 157.0), min(max(y, 81.0), 88.0)}}}

    @impl true
    def handle_cast({:keys, keys}, %{state: state} = boid) do
      target = if keys == %{}, do: state.target, else: nil
      {:noreply, %{boid | state: %{state | keys: keys, target: target}}}
    end

    def handle_cast({:walk, to}, %{state: state} = boid),
      do: {:noreply, %{boid | state: %{state | target: to, keys: %{}}}}

    def handle_cast(_message, boid), do: {:noreply, boid}
  end

  defmodule Director do
    @moduledoc """
    The process of a morning at the creek: the water, the bait, the phase
    of the line, the fish book and the signs on the water.

    The phase is `none` (no bait in the water), `drift` (the bait is in
    the water), `nibble` (a fish nibbles the worm: wait), or `bite` (the
    fish has the bait: tap now). A fish tells the director when it takes
    the bait.

    - A worm: a nibble of 0.8 to 1.8 seconds, then a bite. A tap during
      the nibble is too soon: the fish darts away.
    - A fly or a spinner: a bite at once, a little shorter for a fly.
    - A bite ends after the window of the fish: it lets go, and is wary.
    - A caught fish is let go at the bank. It is wary for 25 seconds, and
      the fish of its kind near it for 8 seconds.

    With the option `manual`, the fish move only with `advance/2`, and
    the time of the game is the sum of the steps. The tests use it.
    """
    use GenServer
    alias BoidsExamples.Games.CreekPool
    alias BoidsExamples.Games.CreekPool.{Angler, Bobber, Fish}

    # The step of the manual mode.
    @dt 0.1
    # The farthest cast.
    @reach 100.0
    # The splash of a cast: the fish nearer than the first distance dart
    # away, and half of those nearer than the second, in clear water.
    @splash %{worm: {9.0, 22.0}, fly: {4.0, 10.0}, spinner: {9.0, 22.0}}

    def start_link(space, options), do: GenServer.start_link(__MODULE__, {space, options})
    def status(director), do: GenServer.call(director, :status)
    def input(director, message), do: GenServer.cast(director, {:input, message})

    @doc "Make steps of the world for `seconds` (only with the option `manual`). The result is the status."
    def advance(director, seconds), do: GenServer.call(director, {:advance, seconds}, 60_000)

    @impl true
    def init({space, options}) do
      manual = Map.get(options, :manual, false)
      if seed = Map.get(options, :seed), do: :rand.seed(:exsss, {seed, seed, seed})

      state = %{
        space: space,
        options: options,
        manual: manual,
        grids: %{clear: CreekPool.grid(:clear), rain: CreekPool.grid(:rain)},
        water: Map.get(options, :water, :clear),
        bait: Map.get(options, :bait, :worm),
        phase: :none,
        timer: 0.0,
        age: 0.0,
        hooked: nil,
        book: Map.new(CreekPool.kinds_of_fish(), &{&1, 0}),
        last: nil,
        events: [],
        startled: MapSet.new(),
        lunging: MapSet.new(),
        clock: 0.0,
        message: start_message(),
        then: now()
      }

      Process.monitor(space.owner)
      if not manual, do: send(self(), :tick)
      {:ok, morning(state)}
    end

    defp start_message,
      do:
        "Walk with the arrow keys, or tap your bank. Tap the water to cast. A fish that sees you darts away, so move slowly, and come from downstream."

    # A new morning: the grid of the water, the field of the cover, the
    # fish and the person.
    defp morning(%{space: space, options: options} = state) do
      for %{id: id} <- :boids.snapshot(space, :local), do: :boids.remove(space, id)
      :ok = :boids.set_grid(space, :creek, state.grids[state.water])
      cover = CreekPool.cells(~c"wLosO;")
      :ok = :boids.set_field(space, :cover, :boids_field.new(state.grids.clear, cover))
      grid = state.grids.clear

      fish =
        case Map.get(options, :fish) do
          nil ->
            for {kind, home, count} <- CreekPool.stock(), _ <- 1..count//1, do: {kind, home, place(grid, home, count)}

          list ->
            for {kind, pos} <- list, do: {kind, pos, pos}
        end

      fish
      |> Enum.with_index()
      |> Enum.each(fn {{kind, home, pos}, n} ->
        seed = with s when is_integer(s) <- Map.get(options, :seed), do: {s, n, 1}

        {:ok, _} =
          :gen_boid.start(space, Fish, %{id: {:fish, n}, kind: kind, home: home, pos: pos, director: self(), seed: seed})
      end)

      {:ok, _} = :gen_boid.start(space, Angler, %{pos: Map.get(options, :angler, {150.0, 84.5})})
      %{state | phase: :none, hooked: nil, events: [], startled: MapSet.new(), lunging: MapSet.new()}
    end

    # A place in the water near a home: the home for one fish.
    defp place(_grid, home, 1), do: home

    defp place(grid, {hx, hy} = home, count) do
      spread = 4.0 + count * 0.3

      Enum.find_value(1..30, home, fn _ ->
        pos = {hx + (:rand.uniform() * 2 - 1) * spread, hy + (:rand.uniform() * 2 - 1) * spread}
        if :boids_grid.walkable(grid, pos), do: pos
      end)
    end

    @impl true
    def handle_call(:status, _from, state), do: {:reply, report(state), state}
    def handle_call(:state, _from, state), do: {:reply, state, state}

    def handle_call({:advance, seconds}, _from, %{manual: true} = state) do
      state =
        Enum.reduce(1..max(round(seconds / @dt), 1), state, fn _step, state ->
          :ok = :boids.step(state.space, @dt)
          state |> drain() |> check(@dt)
        end)

      {:reply, report(state), state}
    end

    @impl true
    def handle_cast({:input, message}, state), do: {:noreply, apply_input(message, state)}
    def handle_cast(message, state), do: {:noreply, from_fish(message, state)}

    @impl true
    def handle_info(:tick, state) do
      Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
      now = now()
      {:noreply, check(%{state | then: now}, min((now - state.then) / 1000, 0.25))}
    end

    def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

    # In the manual mode, the messages of the fish of a step, before the
    # next step.
    defp drain(state) do
      receive do
        {:"$gen_cast", {:input, _} = message} -> drain(apply_input(elem(message, 1), state))
        {:"$gen_cast", message} -> drain(from_fish(message, state))
      after
        0 -> state
      end
    end

    # --- The fish ------------------------------------------------------

    # A fish takes the bait.
    defp from_fish({:take, id, kind}, %{phase: :drift} = state) do
      :ok = cast(state, :bobber, :hold)
      window = Map.fetch!(CreekPool.species(), kind).window

      case state.bait do
        :worm ->
          %{
            state
            | phase: :nibble,
              timer: 0.8 + :rand.uniform(),
              hooked: {id, kind},
              message: "Something is nibbling. Wait until the bobber goes under."
          }

        :fly ->
          %{state | phase: :bite, timer: window * 0.7, hooked: {id, kind}, message: "A fish took the fly! Tap now!"}

        :spinner ->
          %{state | phase: :bite, timer: window, hooked: {id, kind}, message: "A fish hit the spinner! Tap now!"}
      end
    end

    defp from_fish({:take, id, _kind}, state) do
      :ok = cast(state, id, :denied)
      state
    end

    # The fish with the bait was startled.
    defp from_fish({:lost, id}, %{hooked: {id, _kind}} = state) do
      :ok = cast(state, :bobber, :free)
      %{state | phase: :drift, hooked: nil, message: "Something scared it away."}
    end

    defp from_fish(_message, state), do: state

    # --- The input of the person ---------------------------------------

    @keys %{"left" => :left, "right" => :right, "up" => :up, "down" => :down}

    defp apply_input(%{"keys" => names}, state) when is_list(names) do
      keys = for name <- names, Map.has_key?(@keys, name), into: %{}, do: {Map.fetch!(@keys, name), true}
      :ok = cast(state, :angler, {:keys, keys})
      state
    end

    defp apply_input(%{"tap" => [x, y]}, state) when is_number(x) and is_number(y),
      do: on_tap(state, {x * 1.0, y * 1.0})

    defp apply_input(%{"reel" => true}, state), do: hook(state)

    defp apply_input(%{"bait" => name}, state) when name in ["worm", "fly", "spinner"] do
      bait = String.to_existing_atom(name)
      state = if state.phase == :none, do: state, else: take_in(state)
      %{state | bait: bait, message: bait_message(bait)}
    end

    defp apply_input(%{"water" => name}, state) when name in ["clear", "rain"] do
      water = String.to_existing_atom(name)
      :ok = :boids.set_grid(state.space, :creek, state.grids[water])

      message =
        if water == :rain,
          do:
            "Rain muddied the creek. The fish see less, so you can come closer. But you see less of them too: look for swirls and birds.",
          else: "The water is clear again. You see the fish, and they see you."

      %{state | water: water, message: message}
    end

    defp apply_input(%{"reset" => true}, state) do
      morning(%{state | book: Map.new(CreekPool.kinds_of_fish(), &{&1, 0}), last: nil, message: start_message()})
    end

    defp apply_input(_message, state), do: state

    defp bait_message(:worm),
      do:
        "Worm: it hangs under a bobber near the bottom. Minnows, bluegill and trout nibble it. Wait until the bobber goes under, then tap."

    defp bait_message(:fly),
      do:
        "Fly: it floats on top. Trout and minnows come up for it, but only where they can see the surface. Tap the moment one takes it."

    defp bait_message(:spinner),
      do: "Spinner: it flashes as it comes back to you. Pike and trout chase it. Tap the moment one hits it."

    # A tap: set the hook, walk on the bank, or cast.
    defp on_tap(%{phase: phase} = state, _point) when phase in [:nibble, :bite], do: hook(state)

    defp on_tap(state, {x, y} = point) do
      grid = state.grids[state.water]
      here = CreekPool.here(grid, point)

      cond do
        y >= 80 ->
          :ok = cast(state, :angler, {:walk, {x, min(max(y, 81.0), 88.0)}})
          state

        here.place == :rock ->
          %{state | message: "That is a rock. Cast into the water."}

        here.place == :bank ->
          %{state | message: "You fish from your own bank. Tap the grass on your side of the creek to walk."}

        true ->
          case angler(state) do
            %{pos: from} ->
              if :boids_vec.dist(from, point) > @reach,
                do: %{state | message: "That is too far to cast. Walk closer, or cast nearer."},
                else: throw_bait(state, point, here)

            nil ->
              state
          end
      end
    end

    # A cast: the bait goes into the water with a splash, which startles
    # the fish near it.
    defp throw_bait(state, point, here) do
      state = remove_bobber(state)
      {:ok, _} = :gen_boid.start(state.space, Bobber, %{pos: point, bait: state.bait})
      {near, far} = Map.fetch!(@splash, state.bait)
      grid = state.grids[state.water]

      for %{id: id, pos: pos, group: group} <- :boids.snapshot(state.space, :local),
          group in CreekPool.kinds_of_fish() do
        dist = :boids_vec.dist(pos, point)

        if dist < near or (dist < far and :boids_grid.clarity(grid, point, pos) >= 0.5 and :rand.uniform() < 0.5),
          do: :ok = cast(state, id, {:scare, point})
      end

      %{
        state
        | phase: :drift,
          age: 0.0,
          hooked: nil,
          events: [[:splash, point, state.clock] | state.events],
          message: where(state.bait, here)
      }
    end

    @doc false
    def place_name(:riffle, _muddy), do: "a shallow riffle"
    def place_name(:run, false), do: "a run"
    def place_name(:run, true), do: "a muddy run"
    def place_name(:slack, false), do: "slack water behind a rock"
    def place_name(:slack, true), do: "muddy slack water behind a rock"
    def place_name(:pool, false), do: "the deep pool"
    def place_name(:pool, true), do: "a deep muddy pool"
    def place_name(:weeds, _muddy), do: "the weed bed"
    def place_name(:log, _muddy), do: "the water under the log"
    def place_name(_place, _muddy), do: "the water"

    defp feet(depth), do: if(depth == trunc(depth), do: "#{trunc(depth)} ft", else: "#{depth} ft")

    defp where(:worm, here),
      do: "Your worm sinks to the bottom of #{place_name(here.place, here.muddy)}, #{feet(here.depth)} down."

    defp where(:fly, here),
      do: "Your fly floats on #{place_name(here.place, here.muddy)}. The water under it is #{feet(here.depth)} deep."

    defp where(:spinner, here),
      do:
        "Your spinner flashes through #{place_name(here.place, here.muddy)}, #{feet(here.depth)} deep, and comes back to you."

    # Set the hook, or reel in.
    defp hook(%{phase: :bite, hooked: {id, kind}} = state) do
      at = release_point(state)

      from =
        case angler(state),
          do: (
            %{pos: pos} -> pos
            nil -> at
          )

      :ok = cast(state, id, {:caught, at, from})

      # The fish of its kind near it are wary for a while.
      with %{pos: pos} <- row(state, id) do
        for %{id: other, pos: p, group: ^kind} <- :boids.snapshot(state.space, :local),
            other != id,
            :boids_vec.dist(p, pos) < 25,
            do: :ok = cast(state, other, {:wary, 8.0})
      end

      name = Map.fetch!(CreekPool.species(), kind).name
      state = remove_bobber(state)

      %{
        state
        | phase: :none,
          hooked: nil,
          book: Map.update!(state.book, kind, &(&1 + 1)),
          last: kind,
          message: "You caught #{article(name)} #{name} on a #{state.bait}! You let it go. It will be shy for a while."
      }
    end

    defp hook(%{phase: :nibble, hooked: {id, _kind}} = state) do
      from =
        case row(state, :bobber),
          do: (
            %{pos: pos} -> pos
            nil -> release_point(state)
          )

      :ok = cast(state, id, {:spook, from})
      :ok = cast(state, :bobber, :free)
      %{state | phase: :drift, hooked: nil, message: "Too soon! Wait until the bobber goes under."}
    end

    defp hook(%{phase: :drift} = state), do: %{take_in(state) | message: "Reeled in. Tap the water to cast again."}
    defp hook(state), do: %{state | message: "Nothing is in the water. Tap the water to cast."}

    defp article(name), do: if(String.first(name) in ~w(a e i o u), do: "an", else: "a")

    # The bait comes out of the water.
    defp take_in(state) do
      with {id, _kind} <- state.hooked, do: cast(state, id, {:let_go, 0.0})
      %{remove_bobber(state) | phase: :none, hooked: nil}
    end

    defp remove_bobber(state) do
      if row(state, :bobber), do: :boids.remove(state.space, :bobber)
      state
    end

    # The water near the person, where a caught fish goes back.
    defp release_point(state) do
      grid = state.grids.clear

      {x, _y} =
        case angler(state),
          do: (
            %{pos: pos} -> pos
            nil -> {80.0, 84.5}
          )

      Enum.find([{x, 77.0}, {x, 72.0}, {x, 67.0}, {x, 62.0}], {x, 52.0}, &:boids_grid.walkable(grid, &1))
    end

    # --- Each step -----------------------------------------------------

    defp check(state, dt) do
      rows = :boids.snapshot(state.space, :local)
      state = %{state | clock: state.clock + dt}
      state |> line(rows, dt) |> signs(rows)
    end

    # The line: the timers of a nibble and of a bite, and the bait that
    # drifts out of the pool or comes back to the bank.
    defp line(%{phase: :nibble} = state, _rows, dt) do
      if state.timer - dt <= 0 do
        {_id, kind} = state.hooked
        window = Map.fetch!(CreekPool.species(), kind).window
        %{state | phase: :bite, timer: window, message: "The bobber went under! Tap now!"}
      else
        %{state | timer: state.timer - dt}
      end
    end

    defp line(%{phase: :bite} = state, _rows, dt) do
      if state.timer - dt <= 0 do
        {id, _kind} = state.hooked
        :ok = cast(state, id, {:let_go, 12.0})
        :ok = cast(state, :bobber, :free)

        message =
          if state.bait == :worm,
            do: "It let go. When the bobber goes under, tap right away.",
            else: "It spat out the #{state.bait}. Tap the moment a fish takes it."

        %{state | phase: :drift, hooked: nil, message: message}
      else
        %{state | timer: state.timer - dt}
      end
    end

    defp line(%{phase: :drift} = state, rows, dt) do
      state = %{state | age: state.age + dt}
      bobber = Enum.find(rows, &(&1.id == :bobber))
      angler = Enum.find(rows, &(&1.id == :angler))

      cond do
        bobber == nil ->
          state

        elem(bobber.pos, 0) > 156 ->
          %{take_in(state) | message: "Your bait drifted out of the pool. Tap the water to cast again."}

        state.bait == :spinner and angler != nil and (:boids_vec.dist(bobber.pos, angler.pos) < 12 or state.age > 25) ->
          %{
            take_in(state)
            | message: "The spinner came back with no fish. Cast it past the fish, and let it swim by them."
          }

        state.bait != :spinner and state.age > 40 ->
          %{take_in(state) | message: "Nothing bit. Reeled in. Try another place, or another bait."}

        true ->
          state
      end
    end

    defp line(state, _rows, _dt), do: state

    # The signs on the water: a swirl where a fish in deep or muddy water
    # darts away, and birds where the pike lunges.
    defp signs(state, rows) do
      startled = for %{id: id, data: %{startled: true}} <- rows, into: MapSet.new(), do: id
      lunging = for %{id: id, data: %{lunge: true}} <- rows, into: MapSet.new(), do: id

      swirls =
        for %{id: id, pos: pos, data: %{startled: true, vis: vis}} <- rows,
            vis < 0.45,
            not MapSet.member?(state.startled, id),
            do: [:swirl, pos, state.clock]

      birds =
        for %{id: id, pos: pos, data: %{lunge: true}} <- rows,
            not MapSet.member?(state.lunging, id),
            do: [:birds, pos, state.clock]

      # One swirl for each place: the swirls of a school are near each other.
      swirls = Enum.uniq_by(swirls, fn [_, {x, y}, _] -> {round(x / 8), round(y / 8)} end)

      events =
        for [kind, _pos, at] = event <- birds ++ swirls ++ state.events,
            state.clock - at < life(kind),
            do: event

      %{state | startled: startled, lunging: lunging, events: Enum.take(events, 24)}
    end

    defp life(:birds), do: 5.0
    defp life(:swirl), do: 1.5
    defp life(:splash), do: 1.0

    # --- The status ----------------------------------------------------

    defp report(state) do
      rows = :boids.snapshot(state.space, :local)
      angler = Enum.find(rows, &(&1.id == :angler))
      bobber = Enum.find(rows, &(&1.id == :bobber))
      moving = angler != nil and angler.data.moving
      caught = state.book |> Map.values() |> Enum.sum()

      depth =
        case bobber do
          %{data: %{depth: depth}} -> feet(depth)
          nil -> "-"
        end

      %{
        r: [["Bait", String.capitalize(to_string(state.bait))], ["Water under it", depth], ["Caught", caught]],
        x: %{
          phase: state.phase,
          bait: state.bait,
          water: state.water,
          book: state.book,
          last: state.last,
          message: state.message,
          moving: moving,
          range: CreekPool.range(moving, false),
          angler: if(angler, do: point(angler.pos), else: nil),
          bobber: if(bobber, do: point(bobber.pos), else: nil),
          events: for([kind, pos, at] <- state.events, do: [kind | point(pos)] ++ [Float.round(state.clock - at, 2)])
        }
      }
    end

    defp point({x, y}), do: [Float.round(x * 1.0, 1), Float.round(y * 1.0, 1)]

    defp row(state, id) do
      case :boids.lookup(state.space, id) do
        {:ok, row} -> row
        _ -> nil
      end
    end

    defp angler(state), do: row(state, :angler)

    defp cast(state, id, message) do
      case :boids.lookup(state.space, id) do
        {:ok, %{pid: pid}} when is_pid(pid) -> :gen_boid.cast(pid, message)
        _ -> :ok
      end
    end

    defp now, do: System.monotonic_time(:millisecond)
  end

  # --- The scene -------------------------------------------------------

  # The argument is nil for a visitor. A test gives options of the
  # director: `manual`, the fish (`[{kind, pos}]`), the place of the
  # person, the water, the bait and a seed.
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
      %{name: "minnow", shape: "minnow", color: "rock", size: 1.4},
      %{name: "bluegill", shape: "bluegill", color: "cool", size: 2.0},
      %{name: "rainbow trout", shape: "trout", color: "leaf", size: 3.0},
      %{name: "northern pike", shape: "pike", color: "leaf", size: 4.6},
      %{name: "worm and bobber", shape: "bobber", color: "warm", size: 1.1},
      %{name: "fly", shape: "fly", color: "gold", size: 1.0},
      %{name: "spinner", shape: "spinner", color: "gold", size: 1.0},
      %{name: "you", shape: "angler", color: "warm", size: 2.6}
    ]
  end

  # The creek: its rows and its legend. The page draws the water by its
  # depth.
  @impl true
  def header(_scene) do
    legend =
      for %{char: char, place: place, depth: depth, current: current, muddy: muddy} <- legend(),
          do: [char, Atom.to_string(place), depth, current, muddy]

    %{cell: @cell, rows: rows(), legend: legend}
  end

  @doc """
  The size that the page gets for a fish: how well the person sees it
  (`vis`, from 0 to 10), plus 11 if it sees the person, 22 if it is
  startled, and 44 if it has the bait.
  """
  def size_of(%{vis: vis} = data) do
    flags =
      if(Map.get(data, :watch), do: 1, else: 0) + if(Map.get(data, :startled), do: 2, else: 0) +
        if Map.get(data, :hooked), do: 4, else: 0

    round(vis * 10) + 11 * flags
  end

  @impl true
  def look(_scene, %{group: kind, data: %{heading: heading} = data}) when kind in [:minnow, :bluegill, :trout, :pike] do
    {Enum.find_index(kinds_of_fish(), &(&1 == kind)), heading, size_of(data)}
  end

  def look(_scene, %{group: :bobber, data: %{bait: bait}}), do: {4 + Enum.find_index(baits(), &(&1 == bait)), 0.0, 0}
  def look(_scene, %{group: :angler, vel: vel}), do: {7, BoidsExamples.Scene.angle(vel), 0}
  def look(_scene, %{vel: vel}), do: {0, BoidsExamples.Scene.angle(vel), 0}

  @impl true
  def more(%{director: director}, _number), do: Director.status(director)

  @impl true
  def input(%{director: director}, message), do: Director.input(director, message)
end
