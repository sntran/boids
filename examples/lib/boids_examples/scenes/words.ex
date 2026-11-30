defmodule BoidsExamples.Scenes.Words do
  @moduledoc """
  The scene of the home page (the README, `BoidsExamples.Docs`): all the
  text of the page, but the navigation, the tables and the blocks of
  code, is boids, and a hawk hunts them. Each kind of text has its
  behavior, and shows another part of the library.

  | Kind | When the danger comes near | What it shows |
  |---|---|---|
  | `title` (a heading) | Heavy: slow, it flies only when the danger is very near, and it goes back first. | `max_speed`, the weight of a rule |
  | `prose` (`p`, the footer) | A flock for each sentence. | `separation`, `alignment` and `cohesion` in a group |
  | `note` (an item of a list) | The first word of the note leads. Each other word has a relation to it, and keeps its place in the note near it: the note flies as a group. | a relation, a rule that is a function (`Word.near/3`) |
  | `rule` (a row of the table of the rules) | It does not fly. Its row acts out its rule, one row at a time (`BoidsExamples.Scenes.Rules`). | each rule of the library |

  The page measures the place of each word, and sends the places as the
  definition of the scene (the scene waits for it, as the playground):

      {"box": [240, 175], "page": [50, 190], "words": [[62.5, 7.1, 13.4, 4.6, 0, "title", 0], ...],
       "sections": [0, 1, 2], "view": [0, 100], "rules": [[7, ["separation"], [62, 16.5, 164.5, 20.9]], ...],
       "blocks": [[52, 84.6, 154.5, 161.3], ...]}

  `box` is the width of the window and the height of the page, and
  `page` is the x of the left and the right side of the page in the box:
  the words stay in the page, and the hawk flies also in the margins at
  its sides (with no `page`, the page is all the box). Each word is
  `[X, Y, WIDTH, HEIGHT, GROUP, KIND, SECTION]`: the center of the word and its size, the number of its
  group (a sentence, a note, a row of the table of the rules), its kind, and the number
  of its section (a part of the page that the page watches). The unit
  is 8 pixels of the page, and y goes down, as on the page. `rules` has
  the group of each row of the table of the rules, with the names of the
  rules in its first cell, and the rectangle of the row. `blocks` has
  the rectangle of each block of code and of the table of the rules: the
  hawk does not fly there (`Hawk`, `BoidsExamples.Scenes.Blocks`).

  - Only the sections that are on the screen, or near it, have boids:
    the page sends `{"sections": [N], "view": [TOP, BOTTOM]}` when they
    change. The scene starts the boids of a section that comes, and
    stops the boids of a section that goes. It has `most/0` boids of
    words at most: the sections nearest to the view get boids first, and
    the sections farther than that number stay still. A word
    with no boid shows at its place.
  - A word at its place has one rule, `arrive` to its place
    (`Word.back/3`), and it sees no neighbor: a step costs little. It
    reads the rows of the hawk and of the hand (or the row of its
    leader) to know when to fly.
  - The hawk hunts the words in the view while it has energy (about
    5 seconds), then it rests at a place with no words in the view
    (about 30 seconds). The words do not fear a hawk that rests.
  - `{"scare": [X, Y]}` puts a hand at the point for 1 second: the
    words near it fly, as from the hawk. The hawk flies to the point, as
    to a cursor (a phone has no cursor).
  - `{"cursor": [X, Y]}` (the mouse that moves on the page, out of the
    blocks) wakes the hawk: it follows the cursor, and the words near it
    fly. After 3 seconds with no cursor, or with `{"cursor": null}`, the
    hawk flies on its own again. A point that is not two numbers in the
    box changes nothing.
  - A word of a row of the rules has no boid, but in the demo of its
    row. The words of a row are the words of its description: the names
    of the rules in its first cell stay still, and the page does not send
    them as words. The rows take turns while the table is on the screen, and
    `{"demo": GROUP}` (a tap on a row) starts the demo of a row at once.
    The demo counts in the limit of the boids: while the table is near
    the screen, the sections get the boids of the largest row less.
  - In a row whose rule has a target (`seek`, `arrive`, `pursue`,
    `avoid`; the header has their groups in `aims`), the pointer is the
    target: `{"aim": [GROUP, X, Y]}` starts the demo of the row with the
    point as its target (in the stage of the row), or moves the target,
    and the turns wait. `{"aim": [GROUP, X, Y], "away": true}` (a click,
    or a finger that goes up) makes the words flee or evade from the
    point. `{"aim": null}` (the pointer leaves the row) ends the demo
    after 1 second. A message with no numbers, with a group of no such
    row, or with a point out of the box changes nothing.
  - `{"scene": null}` stops the scene, and starts no other one. The
    answer is a text in `error`.

  The page gets the index of each word as its size in the moments
  (`c:BoidsExamples.Scene.look/2`), and what the demo of a row needs in
  `x.demo` (`c:BoidsExamples.Scene.more/2`). The definition `"hawk":
  false` gives a page with no hawk (the tests use it).
  """
  @behaviour BoidsExamples.Scene
  alias BoidsExamples.Scenes.{Blocks, Rules}

  # The most words of a page, the longest side of a page, the most
  # sections and groups of a page, and the most boids of words at one
  # time. The home page is the README: about 900 words in 40 sections,
  # and 650 units long on a phone.
  @most_words 3000
  @longest 5000
  @most_sections 1000
  @most_groups 10_000
  @most_boids 240
  @most_blocks 200
  @kinds %{"title" => :title, "prose" => :prose, "note" => :note, "rule" => :rule}

  @doc "The most boids of words at one time."
  def most, do: @most_boids

  defmodule Word do
    @moduledoc """
    A word of the page. It stays at its place. A title, a word of prose,
    and the leader of a note fly from the hawk and from a hand. A
    follower flies while its leader is not at its place.
    """
    @behaviour :gen_boid

    # For each kind: the distance at which the danger makes it fly, its
    # speed, its force and the weight of evade when it flies, the seconds
    # with no danger before it goes back, and its speed on the way back.
    @kinds %{
      title: %{radius: 5.0, speed: 6.0, force: 15.0, evade: 1.5, calm: 0.3, back: 8.0},
      prose: %{radius: 9.0, speed: 13.0, force: 30.0, evade: 3.0, calm: 0.8, back: 12.0},
      note: %{radius: 9.0, speed: 10.0, force: 30.0, evade: 3.0, calm: 1.0, back: 12.0}
    }
    # The distance of the hand at which a word flies.
    @hand 8.0
    # A word nearer to its place than this is at home: its followers go
    # back.
    @home 6.0

    @impl true
    def init(%{id: id, place: place, kind: kind, group: group} = args) do
      state = %{
        place: place,
        kind: kind,
        group: group,
        leader: args[:leader],
        offset: args[:offset],
        area: args[:area],
        bounds: args[:bounds],
        mode: :home,
        calm: 0.0
      }

      {:ok,
       Map.merge(%{id: id, pos: place, combine: :priority, hibernate: false, data: :home, state: state}, home(state))}
    end

    # The options of a word at its place, or on its way back there.
    defp home(%{kind: kind, group: group}) do
      %{
        group: group,
        perception: 0.0,
        max_speed: @kinds[kind].back,
        min_speed: 0.0,
        max_force: 40.0,
        rules: [{&__MODULE__.back/3, 1.0}]
      }
    end

    # The options of a word that flies. A word of a note keeps its place
    # near the title, so the note flies as a group (Word.near/3). A leader
    # evades the danger and wanders. A title or a word of prose flocks with
    # the words of its group that fly too.
    defp flies(%{leader: leader, group: group} = state) when leader != nil do
      %{
        group: {:flies, group},
        perception: 0.0,
        max_speed: 14.0,
        min_speed: 0.0,
        max_force: 40.0,
        rules: [contain(state), {&__MODULE__.near/3, 1.0}]
      }
    end

    defp flies(%{kind: kind, place: place, group: group} = state) do
      %{radius: radius, speed: speed, force: force, evade: evade} = @kinds[kind]

      flock =
        case kind do
          :note -> [{:wander, 0.6}]
          _ -> [{:separation, 2.0, %{radius: 4.0}}, {:alignment, 1.0}, {:cohesion, 1.0}]
        end

      %{
        group: {:flies, group},
        perception: radius + 1,
        max_speed: speed,
        min_speed: 2.0,
        max_force: force,
        rules:
          [
            contain(state),
            {:evade, evade, %{target: {:group, :hawks}, radius: radius}},
            {{:evade, :hand}, evade, %{target: {:group, :hands}, radius: @hand}}
          ] ++ flock ++ [{:arrive, 0.4, %{target: place, slow_radius: 4.0}}]
      }
    end

    # A word that flies stays in the page.
    defp contain(%{bounds: nil}), do: {:contain, 4.0, %{margin: 2.0}}
    defp contain(%{bounds: bounds}), do: {:contain, 4.0, %{margin: 2.0, bounds: bounds}}

    @doc """
    The rule of a word on its way back: the force of `arrive` to its
    place, with a weight that gives 0.8 of the wanted velocity in one
    step, for each length of step. So the word stops at its place, and
    does not go past it, also when a step comes late.
    """
    def back(%{state: %{place: place}} = boid, _neighbors, %{dt: dt}) do
      :boids_vec.scale(:boids_steer.arrive(boid, place, 6.0), 0.8 / max(dt, 0.001))
    end

    @doc """
    The rule of a word of a note in flight: `arrive` to the point near
    its leader (the boid of its relation `follows`) where the word is in
    the note. The weight gives half of the wanted velocity in one step:
    the words follow the title with a short delay.
    """
    def near(%{id: id, state: %{place: place, offset: offset}} = boid, _neighbors, %{dt: dt} = seen) do
      with [leader] <- seen.related.(id, :follows), {:ok, %{pos: at}} <- seen.lookup.(leader) do
        target = :boids_vec.add(at, offset)
        :boids_vec.scale(:boids_steer.arrive(boid, target, 3.0), 0.5 / max(dt, 0.001))
      else
        _ -> :boids_vec.scale(:boids_steer.arrive(boid, place, 6.0), 0.5 / max(dt, 0.001))
      end
    end

    # Decide: a follower flies while its leader is not at its place. Another
    # word flies when the danger comes near, and goes back when the danger
    # is gone for a short time.
    @impl true
    def handle_decide(%{lookup: lookup}, %{state: %{leader: leader, mode: mode} = state} = boid)
        when leader != nil do
      want =
        case lookup.(leader) do
          {:ok, %{data: data}} when data != :home -> :flies
          _ -> :home
        end

      cond do
        want == mode -> {:ok, boid}
        want == :flies -> {:ok, change(boid, :flies, flies(state))}
        true -> {:ok, change(boid, :home, home(state))}
      end
    end

    def handle_decide(%{lookup: lookup, dt: dt}, %{pos: pos, state: %{mode: mode, calm: calm} = state} = boid) do
      gone = calm + dt >= @kinds[state.kind].calm

      case {mode, danger(lookup, pos, state)} do
        {:home, :near} -> {:ok, change(boid, :flies, flies(state))}
        {:home, _} -> {:ok, boid}
        {:flies, :none} when gone -> {:ok, change(boid, :home, home(state))}
        {:flies, :none} -> {:ok, %{boid | state: %{state | calm: calm + dt}}}
        {:flies, _} -> {:ok, %{boid | state: %{state | calm: 0.0}}}
      end
    end

    # The data of a word tells its followers where it is: at its place
    # (home), on its way back, or in flight.
    @impl true
    def handle_act(%{pos: pos, state: %{mode: mode, place: place}} = boid) do
      data =
        cond do
          mode == :flies -> :flies
          :boids_vec.dist(pos, place) <= @home -> :home
          true -> :back
        end

      {:ok, %{boid | data: data}}
    end

    defp change(%{state: state} = boid, mode, options) do
      %{:boids_boid.update(boid, options) | state: %{state | mode: mode, calm: 0.0}}
    end

    # The danger for a word: :near (in its radius), :around (a little
    # farther), or :none. The word reads the rows of the hawk and of the
    # hand, with no search of its neighbors. A leader also measures from
    # the place of its group (its area): its followers are there.
    defp danger(lookup, pos, %{kind: kind, area: area}) do
      far =
        min(
          case lookup.(:hawk) do
            {:ok, %{pos: at, data: {mode, _heading}}} when mode in [:hunts, :follows] ->
              distance(pos, area, at) - @kinds[kind].radius

            _ ->
              1.0e9
          end,
          case lookup.(:hand) do
            {:ok, %{pos: at}} -> distance(pos, area, at) - @hand
            _ -> 1.0e9
          end
        )

      cond do
        far < 0 -> :near
        far < 3 -> :around
        true -> :none
      end
    end

    defp distance(pos, nil, at), do: :boids_vec.dist(pos, at)

    defp distance(pos, {x0, y0, x1, y1}, {x, y} = at) do
      dx = max(max(x0 - x, x - x1), 0.0)
      dy = max(max(y0 - y, y - y1), 0.0)
      min(:boids_vec.dist(pos, at), :math.sqrt(dx * dx + dy * dy))
    end
  end

  defmodule Hawk do
    @moduledoc """
    The hawk hunts the words in the view while it has energy: it pursues
    a word, and then another. With no energy, it rests at a place with
    no words in the view. The page tells the view (`{:view, Top, Bottom}`).

    The hawk does not fly in the blocks of the page (each block of code
    and the table of the rules, `BoidsExamples.Scenes.Blocks`). A grid
    with the blocks blocked is its hard limit (`walkable`), and the rule
    `walls` turns it away from them. It takes only a word and a place of
    rest that it can reach: on its side of a block, or on the other side
    when the block has a way around it. When it is out of the view, and
    cannot reach its place of rest (on a phone, the blocks divide the
    page), it goes to the side of that place at once, out of the view.

    The cursor (`{:cursor, Point}`, a mouse that moves, or a tap on a
    phone) wakes the hawk: it follows the cursor (the rule `arrive`), and
    the words near it fly, as from a hawk that hunts. A cursor in a
    block, or on the other side of a block with no way around it, changes
    nothing. With no move of the cursor for 3 seconds, or `:autopilot`
    (the cursor left the page, or is on the table of the rules), the
    hawk flies on its own again.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Scenes.Blocks

    # The energy that a second of a hunt uses (a hunt of 5 s), and that a
    # second of rest gives (a rest of 30 s).
    @use 2.0
    @gain 1 / 3
    # The seconds with no move of the cursor before the hawk flies on its
    # own again.
    @idle 3.0

    @impl true
    def init(%{words: words, box: box, view: view, energy: energy} = args) do
      blocks = Map.get(args, :blocks, [])

      state = %{
        mode: :rests,
        energy: energy,
        words: words,
        box: box,
        view: view,
        rest: nil,
        prey: nil,
        chase: 0.0,
        blocks: blocks,
        cursor: nil
      }

      rest = rest(state, nil)
      {width, _height} = box
      {_x, y} = rest
      # At rest, the hawk looks at the text.
      heading = BoidsExamples.Scene.angle(:boids_vec.sub({width / 2, y + 1}, rest))
      state = %{state | rest: rest}

      hawk = %{
        id: :hawk,
        pos: rest,
        group: :hawks,
        perception: 0.0,
        combine: :priority,
        rules: walls(state) ++ [{:arrive, 1.0, %{target: rest, slow_radius: 6.0}}],
        max_speed: 8.0,
        max_force: 25.0,
        data: {:rests, heading},
        state: state
      }

      {:ok, if(blocks == [], do: hawk, else: Map.put(hawk, :walkable, {:named, :hawk}))}
    end

    # The rule walls: away from the blocks, before the hawk touches them.
    defp walls(%{blocks: []}), do: []
    defp walls(_state), do: [{:walls, 8.0, %{margin: 4.0}}]

    # The rules of this step, for the mode and the place of the hawk. A
    # target on the other side of a block is reached around it.
    defp steer(%{pos: pos, rules: now, state: %{blocks: blocks} = state} = boid, lookup) do
      goal =
        case state.mode do
          :follows ->
            [{:arrive, 6.0, %{target: Blocks.route(blocks, pos, state.cursor.at), slow_radius: 6.0}}]

          :rests ->
            [{:arrive, 1.0, %{target: Blocks.route(blocks, pos, state.rest), slow_radius: 6.0}}]

          :hunts ->
            case lookup.(state.prey) do
              {:ok, %{pos: at}} when blocks != [] ->
                if Blocks.clear?(blocks, pos, at),
                  do: hunt_rules(state),
                  else: [{:seek, 1.0, %{target: Blocks.route(blocks, pos, at)}}]

              _ ->
                hunt_rules(state)
            end
        end

      rules = walls(state) ++ goal
      if rules == now, do: boid, else: :boids_boid.update(boid, %{rules: rules})
    end

    defp hunt_rules(%{prey: prey, box: {width, _height}, view: {top, bottom}}) do
      [
        {:contain, 3.0, %{margin: 4.0, bounds: {{0, top}, {width, bottom}}}},
        {:pursue, 1.0, %{target: {:boid, prey}}}
      ]
    end

    # Decide: hunt with energy, rest with no energy. A hunt uses energy
    # only near the words: the flight from the place of the rest is free.
    # In a hunt, the hawk pursues another word when it is near its word,
    # or after 2 s.
    @impl true
    def handle_decide(%{lookup: lookup, dt: dt}, %{state: %{mode: mode, energy: energy} = state} = boid) do
      energy =
        cond do
          mode == :rests -> min(energy + @gain * dt, 10.0)
          mode == :follows -> energy
          near?(lookup, boid, 20) -> max(energy - @use * dt, 0.0)
          true -> energy
        end

      cursor = state.cursor && %{state.cursor | idle: state.cursor.idle + dt}
      boid = %{boid | state: %{state | energy: energy, chase: state.chase + dt, cursor: cursor}}

      boid =
        cond do
          # Autopilot: the hawk flies on its own again.
          mode == :follows and cursor.idle >= @idle -> auto(boid, lookup)
          mode == :follows -> boid
          mode == :hunts and energy <= 0.0 -> to(boid, :rests, 8.0)
          mode == :rests and energy >= 10.0 -> hunt(boid, lookup)
          mode == :hunts and (boid.state.chase > 2.0 or near?(lookup, boid, 2.5)) -> hunt(boid, lookup)
          true -> boid
        end

      {:ok, boid |> jump() |> steer(lookup)}
    end

    # The end of a follow: a hunt with energy, else a rest.
    defp auto(%{state: state} = boid, lookup) do
      boid = %{boid | state: %{state | cursor: nil, chase: 0.0}}
      if state.energy > 0, do: hunt(boid, lookup), else: to(boid, :rests, 8.0)
    end

    # The page shows another part of the page: the hawk stays in it.
    @impl true
    def handle_cast({:view, top, bottom}, %{state: %{view: {old, _}} = state} = boid) when abs(top - old) < 2 do
      {:noreply, %{boid | state: %{state | view: {top, bottom}}}}
    end

    def handle_cast({:view, top, bottom}, %{pos: pos, state: state} = boid) do
      state = %{state | view: {top, bottom}}
      {:noreply, %{boid | state: %{state | rest: rest(state, pos)}}}
    end

    # The cursor moves: the hawk follows it, if it can reach it.
    def handle_cast({:cursor, point}, %{pos: pos, state: %{blocks: blocks} = state} = boid) do
      cond do
        Blocks.inside?(blocks, point) or not Blocks.reachable?(blocks, pos, point) ->
          {:noreply, boid}

        state.mode == :follows ->
          {:noreply, %{boid | state: %{state | cursor: %{at: point, idle: 0.0}}}}

        true ->
          boid = %{boid | state: %{state | cursor: %{at: point, idle: 0.0}}}
          {:noreply, to(boid, :follows, 24.0)}
      end
    end

    # The cursor left the page, or is on the table of the rules.
    def handle_cast(:autopilot, %{state: %{cursor: %{} = cursor} = state} = boid),
      do: {:noreply, %{boid | state: %{state | cursor: %{cursor | idle: @idle}}}}

    def handle_cast(:autopilot, boid), do: {:noreply, boid}

    # The data of the hawk tells its mode and its heading to the words and
    # to the page. A hawk that stands keeps its heading.
    @impl true
    def handle_act(%{vel: vel, data: {_mode, heading}, state: %{mode: mode}} = boid) do
      heading = if :boids_vec.norm(vel) > 0.5, do: BoidsExamples.Scene.angle(vel), else: heading
      {:ok, %{boid | data: {mode, heading}}}
    end

    # True when the word that the hawk pursues is near, or gone.
    defp near?(lookup, %{pos: pos, state: %{prey: prey}}, distance) do
      case lookup.(prey) do
        {:ok, %{pos: at}} -> :boids_vec.dist(pos, at) < distance
        :error -> true
      end
    end

    # A new word to pursue: a word with a boid in the view that the hawk
    # can reach, on its side of the blocks if there is one, and at a short
    # distance if there is one. With no such word, the hawk rests.
    defp hunt(%{pos: pos, state: %{words: words, view: {top, bottom}, blocks: blocks}} = boid, lookup) do
      seen =
        for {id, {_x, y, _w, _h}} <- words,
            y >= top and y <= bottom,
            {:ok, %{pos: at}} <- [lookup.(id)],
            Blocks.reachable?(blocks, pos, at),
            do: {id, at}

      direct = for {id, at} <- seen, Blocks.clear?(blocks, pos, at), do: {id, at}
      seen = if direct == [], do: seen, else: direct

      near =
        for {id, at} <- seen, :boids_vec.dist(pos, at) >= 10 and :boids_vec.dist(pos, at) <= 45, do: {id, at}

      case {near, seen} do
        {[], []} ->
          to(boid, :rests, 8.0)

        _ ->
          {prey, _at} = Enum.random(if near == [], do: seen, else: near)
          boid = to(boid, :hunts, 15.0)
          %{boid | state: %{boid.state | prey: prey, chase: 0.0}}
      end
    end

    # A hawk that follows the cursor has more force: it stops at the cursor.
    defp to(%{state: state} = boid, mode, speed) do
      force = if mode == :follows, do: 60.0, else: 25.0
      %{:boids_boid.update(boid, %{max_speed: speed, max_force: force}) | state: %{state | mode: mode}}
    end

    # Out of the view, with a place of rest on the other side of a block
    # with no way around it: the hawk goes to that side at once, to a point
    # out of the view.
    defp jump(%{state: %{blocks: []}} = boid), do: boid
    defp jump(%{state: %{mode: :follows}} = boid), do: boid

    defp jump(
           %{pos: {_x, y} = pos, state: %{blocks: blocks, rest: rest, view: {top, bottom}, box: {_w, height}}} = boid
         ) do
      if (y < top or y > bottom) and not Blocks.reachable?(blocks, pos, rest) do
        {x, _} = rest

        at =
          Enum.find([{x, top - 5.0}, {x, bottom + 5.0}], rest, fn {_, py} = point ->
            py >= 0 and py <= height and not Blocks.inside?(blocks, point) and Blocks.clear?(blocks, point, rest)
          end)

        :boids_boid.update(boid, %{pos: at, vel: {0.0, 0.0}})
      else
        boid
      end
    end

    # The place of the rest: the point near a side of the view that is
    # farthest from the words and from the blocks, out of the blocks, and
    # that the hawk can reach (from its position, if it is given).
    defp rest(%{words: words, box: {width, height}, view: {top, bottom}, blocks: blocks}, pos) do
      inset = 3.0
      xs = Enum.map(0..20, &(inset + (width - 2 * inset) * &1 / 20))
      ys = Enum.map(0..20, &(top + inset + max(bottom - top - 2 * inset, 0) * &1 / 20))

      sides =
        for(x <- xs, y <- [top + inset, bottom - inset], do: {x, y}) ++
          for(y <- ys, x <- [inset, width - inset], do: {x, y})

      open = Enum.reject(sides, &Blocks.inside?(blocks, &1))
      reach = if pos, do: Enum.filter(open, &Blocks.reachable?(blocks, pos, &1)), else: open

      points =
        cond do
          reach != [] -> reach
          open != [] -> open
          # The view is all in a block: a point above it or below it.
          true -> Enum.reject([{width / 2, top - 5.0}, {width / 2, bottom + 5.0}], &Blocks.inside?(blocks, &1))
        end
        |> Enum.filter(fn {_x, y} -> y >= 0 and y <= height end)

      near =
        for({_id, {_x, y, _w, h} = word} <- words, y + h >= top - 10 and y - h <= bottom + 10, do: word) ++
          for %{rect: {x0, y0, x1, y1}} <- blocks,
              y1 >= top - 10 and y0 <= bottom + 10,
              do: {(x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0}

      cond do
        points == [] -> hd(sides)
        near == [] -> hd(points)
        true -> Enum.max_by(points, fn point -> Enum.min(for word <- near, do: clear(point, word)) end)
      end
    end

    # The distance from a point to the rectangle of a word.
    defp clear({px, py}, {x, y, w, h}) do
      dx = max(abs(px - x) - w / 2, 0.0)
      dy = max(abs(py - y) - h / 2, 0.0)
      :math.sqrt(dx * dx + dy * dy)
    end
  end

  defmodule Hand do
    @moduledoc "The hand of the visitor: it stays at a point for 1 second. A new touch moves it."
    @behaviour :gen_boid

    @hold 1.0

    @impl true
    def init(point) do
      {:ok, %{id: :hand, pos: point, group: :hands, perception: 0.0, max_speed: 0.0, rules: [], state: 0.0}}
    end

    @impl true
    def handle_decide(%{dt: dt}, %{state: time} = boid) do
      if time + dt >= @hold, do: {:stop, :normal, boid}, else: {:ok, %{boid | state: time + dt}}
    end

    @impl true
    def handle_cast({:move, point}, boid), do: {:noreply, %{:boids_boid.update(boid, %{pos: point}) | state: 0.0}}
  end

  @impl true
  def waits, do: true

  # The home page reads well with no scene: it does not wait in the line
  # of the visitors, and it never takes a free scene before a visitor of
  # a game (BoidsExamples.Line.take/0).
  @impl true
  def line, do: false

  @impl true
  def start(definition) do
    {:ok, build(definition)}
  catch
    {:bad, text} -> {:error, text}
  end

  defp build(%{"box" => box, "words" => words} = definition) when is_list(words) do
    {width, height} = box(box)
    count = length(words)
    check(count >= 1, "The page has no word.")
    check(count <= @most_words, "A page has #{@most_words} words at most, and this one has #{count}.")
    {left, right} = page(definition, width)
    bounds = {{left, 0}, {right, height}}
    words = words |> Enum.map(&word(&1, width, height)) |> plan() |> Enum.map(&Map.put(&1, :bounds, bounds))
    hawk = Map.get(definition, "hawk", true)
    check(is_boolean(hawk), "The key hawk is true or false.")
    {sections, view} = view(definition, height)
    rows = Rules.rows(words, rules(definition, width, height), {width, height})
    blocks = definition |> blocks(width, height) |> Blocks.prepare({width, height})
    # The words of the text, and not the words of the table of the rules.
    text = for word <- words, word.kind != :rule, do: word

    {:ok, world} =
      :boids.start_world(bounds: {{0, 0}, {width, height}}, defaults: %{tick: BoidsExamples.Scene.tick()})

    space = :boids.space(world)

    scene = %{
      space: space,
      box: {width, height},
      words: List.to_tuple(words),
      sections: Enum.group_by(text, & &1.section, & &1.index),
      spans: spans(text),
      rows: rows,
      blocks: blocks,
      table: MapSet.new(for(%{kind: :rule, section: section} <- words, do: section)),
      reserve: Enum.max(for(%{words: members} <- rows, do: length(members)), fn -> 0 end)
    }

    if hawk do
      rects = for %{id: id, place: {x, y}, size: {w, h}} <- words, do: {id, {x, y, w, h}}
      # The grid of the hawk: it does not fly in the blocks.
      if blocks != [], do: :ok = :boids.set_grid(space, :hawk, Blocks.grid(blocks, {width, height}))
      # The first hunt starts 2 seconds after the start of the page.
      {:ok, _} =
        :gen_boid.start(space, Hawk, %{words: rects, box: {width, height}, view: view, energy: 9.4, blocks: blocks})
    end

    if rows != [] do
      {:ok, _} = :gen_boid.start(space, Rules.Turns, %{space: space, rows: rows, view: view})
    end

    show(scene, sections, view)
    scene
  end

  defp build(:null), do: throw({:bad, "No scene: the page stopped it."})
  defp build(_definition), do: throw({:bad, "The page is {\"box\": [WIDTH, HEIGHT], \"words\": [WORD]}."})

  defp box([width, height]) when is_number(width) and is_number(height) do
    check(
      width >= 10 and width <= @longest and height >= 10 and height <= @longest,
      "The sides of the page are from 10 to #{@longest}."
    )

    {width, height}
  end

  defp box(_other), do: throw({:bad, "The box is [WIDTH, HEIGHT]."})

  defp word([x, y, w, h, group, kind, section], width, height)
       when is_number(x) and is_number(y) and is_number(w) and is_number(h) and is_integer(group) and
              is_integer(section) do
    check(x >= 0 and x <= width and y >= 0 and y <= height, "The center of each word is in the box.")

    check(
      w > 0 and w <= width and h > 0 and h <= height,
      "The size of each word is more than 0, and less than the box."
    )

    check(group >= 0 and group < @most_groups, "A group is a number from 0 to #{@most_groups - 1}.")
    check(section >= 0 and section < @most_sections, "A section is a number from 0 to #{@most_sections - 1}.")
    check(Map.has_key?(@kinds, kind), "A kind is one of: #{Enum.join(Map.keys(@kinds), ", ")}.")
    %{place: {x, y}, size: {w, h}, group: group, kind: @kinds[kind], section: section}
  end

  defp word(_other, _width, _height), do: throw({:bad, "A word is [X, Y, WIDTH, HEIGHT, GROUP, KIND, SECTION]."})

  # The x of the sides of the page in the box: all the box, with no "page".
  defp page(definition, width) do
    case Map.get(definition, "page", [0, width]) do
      [left, right] when is_number(left) and is_number(right) and left >= 0 and left < right and right <= width ->
        {left, right}

      _ ->
        throw({:bad, "The page is [X0, X1], in the box."})
    end
  end

  defp check(true, _text), do: :ok
  defp check(false, text), do: throw({:bad, text})

  # The rows of the table of the rules: [GROUP, [NAME], [X0, Y0, X1, Y1]]
  # for each row.
  defp rules(definition, width, height) do
    rules = Map.get(definition, "rules", [])
    most = Rules.most_rows()
    check(is_list(rules) and length(rules) <= most, "The rules are a list of #{most} rows at most.")

    for row <- rules do
      case row do
        [group, names, [x0, y0, x1, y1] = rect] when is_integer(group) and is_list(names) ->
          check(group >= 0 and group < @most_groups, "A group is a number from 0 to #{@most_groups - 1}.")

          check(
            length(names) <= 4 and Enum.all?(names, &(is_binary(&1) and byte_size(&1) <= 40)),
            "A row of the rules has 4 names at most, each a text of 40 bytes at most."
          )

          check(
            Enum.all?(rect, &is_number/1) and x0 >= 0 and y0 >= 0 and x0 < x1 and y0 < y1 and x1 <= width and
              y1 <= height,
            "The rectangle of a row is in the box."
          )

          row

        _ ->
          throw({:bad, "A row of the rules is [GROUP, [NAME], [X0, Y0, X1, Y1]]."})
      end
    end
  end

  # The blocks of the page: [X0, Y0, X1, Y1] for each block of code and for
  # the table of the rules.
  defp blocks(definition, width, height) do
    blocks = Map.get(definition, "blocks", [])
    check(is_list(blocks) and length(blocks) <= @most_blocks, "The blocks are a list of #{@most_blocks} at most.")

    for block <- blocks do
      check(
        match?([_, _, _, _], block) and Enum.all?(block, &is_number/1) and
          (fn [x0, y0, x1, y1] -> x0 >= 0 and y0 >= 0 and x0 < x1 and y0 < y1 and x1 <= width and y1 <= height end).(
            block
          ),
        "A block is [X0, Y0, X1, Y1], in the box."
      )

      block
    end
  end

  # The sections and the view of a definition or of a message.
  defp view(message, height) do
    sections = Map.get(message, "sections", [])
    check(is_list(sections) and Enum.all?(sections, &is_integer/1), "The sections are a list of numbers.")

    case Map.get(message, "view", [0, height]) do
      [top, bottom] when is_number(top) and is_number(bottom) and top < bottom -> {sections, {top, bottom}}
      _ -> throw({:bad, "The view is [TOP, BOTTOM]."})
    end
  end

  # The relations of the words. In a note, each word follows the first
  # word of its group (the first word of the title). The first word of a
  # note leads, and it knows the area of its group.
  defp plan(words) do
    words
    |> Enum.with_index(fn word, index -> Map.merge(word, %{index: index, id: {:word, index}}) end)
    |> Enum.chunk_by(&{&1.group, &1.section})
    |> Enum.flat_map(fn [first | _] = members ->
      if first.kind == :note do
        [Map.put(first, :area, area(members)) | follow(members, first)]
      else
        members
      end
    end)
  end

  defp follow(members, first) do
    for word <- tl(members), do: Map.merge(word, %{leader: first.id, offset: :boids_vec.sub(word.place, first.place)})
  end

  defp area(members) do
    {xs, ys} =
      Enum.reduce(members, {[], []}, fn %{place: {x, y}, size: {w, h}}, {xs, ys} ->
        {[x - w / 2, x + w / 2 | xs], [y - h / 2, y + h / 2 | ys]}
      end)

    {Enum.min(xs), Enum.min(ys), Enum.max(xs), Enum.max(ys)}
  end

  # The top and the bottom of each section.
  defp spans(words) do
    words
    |> Enum.group_by(& &1.section, fn %{place: {_x, y}, size: {_w, h}} -> {y - h / 2, y + h / 2} end)
    |> Map.new(fn {section, ends} ->
      {section, {ends |> Enum.map(&elem(&1, 0)) |> Enum.min(), ends |> Enum.map(&elem(&1, 1)) |> Enum.max()}}
    end)
  end

  # The boids of the sections: the scene starts the words of a section
  # that comes, and stops the words of a section that goes. The sections
  # nearest to the view come first (a section in the view is at 0), and
  # the sections after the most boids stay still. So a long section near
  # the top of the screen does not take the boids of the text on the
  # screen.
  defp show(%{space: space, words: words, sections: all, spans: spans} = scene, wanted, {from, to}) do
    # The words of a demo of a row count in the limit too.
    most = if Enum.any?(wanted, &MapSet.member?(scene.table, &1)), do: @most_boids - scene.reserve, else: @most_boids

    {keep, _count} =
      wanted
      |> Enum.uniq()
      |> Enum.filter(&Map.has_key?(all, &1))
      |> Enum.sort_by(fn section ->
        {top, bottom} = spans[section]
        {max(max(from - bottom, top - to), 0), section}
      end)
      |> Enum.reduce_while({[], 0}, fn section, {keep, count} ->
        size = length(all[section])
        if count + size <= most, do: {:cont, {[section | keep], count + size}}, else: {:halt, {keep, count}}
      end)

    running = for {section, [first | _]} <- all, match?({:ok, _}, :boids.lookup(space, {:word, first})), do: section

    for section <- running -- keep, index <- all[section], do: :boids.remove(space, {:word, index})

    for section <- keep -- running do
      members = for index <- all[section], do: elem(words, index)
      for word <- members, do: {:ok, _} = :gen_boid.start(space, Word, word)
      for %{leader: leader, id: id} <- members, do: :ok = :boids.relate(space, id, :follows, leader)
    end

    :ok
  end

  # --- The scene ---------------------------------------------------------

  @impl true
  def kinds(_scene) do
    [
      %{name: "words", shape: "word", color: "ink", size: 1},
      %{name: "hawk", shape: "bird", color: "warm", size: 2.8},
      %{name: "hand", shape: "dot", color: "cool", size: 1},
      %{name: "mark", shape: "dot", color: "warm", size: 1}
    ]
  end

  # A word gives its index as its size, also in the demo of its row. The
  # hawk gives 1 when it hunts.
  @impl true
  def look(_scene, %{id: {:word, index}, vel: vel}), do: {0, BoidsExamples.Scene.angle(vel), index}
  def look(_scene, %{id: {:demo, index}, vel: vel}), do: {0, BoidsExamples.Scene.angle(vel), index}
  def look(_scene, %{id: :mark, vel: vel}), do: {3, BoidsExamples.Scene.angle(vel), 0}
  def look(_scene, %{group: :hawks, data: {mode, heading}}), do: {1, heading, if(mode == :rests, do: 0, else: 1)}
  def look(_scene, _row), do: {2, 0, 0}

  # The header has the groups of the rows whose target can be the pointer.
  @impl true
  def header(%{rows: rows}), do: %{most: @most_boids, aims: for(%{group: g, demo: d} <- rows, Rules.aims?(d), do: g)}

  # The demo of a row: what the page draws (the data of Rules.Turns).
  @impl true
  def more(%{rows: []}, _number), do: %{}

  def more(%{space: space}, _number) do
    case :boids.lookup(space, :demo) do
      {:ok, %{data: data}} -> %{x: %{demo: data}}
      :error -> %{}
    end
  end

  @impl true
  # A touch scares the words near it, and the hawk flies to its point: on
  # a phone, a tap is the only cursor.
  def input(%{space: space, box: {width, height}}, %{"scare" => [x, y]}) when is_number(x) and is_number(y) do
    point = {min(max(x, 0), width), min(max(y, 0), height)}

    case :gen_boid.start(space, Hand, point) do
      {:ok, _pid} ->
        :ok

      {:error, {:exists, :hand}} ->
        case :boids.whereis(space, :hand) do
          pid when is_pid(pid) -> :gen_boid.cast(pid, {:move, point})
          _ -> :ok
        end
    end

    tell(space, :hawk, {:cursor, point})
  end

  def input(%{space: space, box: {_width, height}} = scene, %{"sections" => _} = message) do
    {sections, {top, bottom}} = view(message, height)
    show(scene, sections, {top, bottom})
    for id <- [:hawk, :demo], do: tell(space, id, {:view, top, bottom})
    :ok
  catch
    {:bad, _text} -> :ok
  end

  # A tap on a row of the table of the rules.
  def input(%{space: space}, %{"demo" => group}) when is_integer(group), do: tell(space, :demo, {:play, group})

  # The pointer on a row whose target can be the pointer, or out of it.
  def input(%{space: space, box: {width, height}}, %{"aim" => [group, x, y]} = message)
      when is_integer(group) and is_number(x) and is_number(y) and x >= 0 and x <= width and y >= 0 and y <= height do
    case Map.get(message, "away", false) do
      away when is_boolean(away) -> tell(space, :demo, {:aim, group, {x, y}, away})
      _ -> :ok
    end
  end

  def input(%{space: space}, %{"aim" => :null}), do: tell(space, :demo, {:aim, nil})

  # The cursor out of the table of the rules: the hawk follows it.
  def input(%{space: space, box: {width, height}}, %{"cursor" => [x, y]})
      when is_number(x) and is_number(y) and x >= 0 and x <= width and y >= 0 and y <= height,
      do: tell(space, :hawk, {:cursor, {x, y}})

  def input(%{space: space}, %{"cursor" => :null}), do: tell(space, :hawk, :autopilot)

  def input(_scene, _message), do: :ok

  defp tell(space, id, message) do
    case :boids.whereis(space, id) do
      pid when is_pid(pid) -> :gen_boid.cast(pid, message)
      _ -> :ok
    end
  end
end
