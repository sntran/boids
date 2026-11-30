defmodule BoidsExamples.Scenes.Rules do
  @moduledoc """
  The table of the rules on the home page, in the scene of the words
  (`BoidsExamples.Scenes.Words`): each row of the table acts out its
  rule. For some seconds, the words of a row are boids that act out the
  rule of the row with the rule of the library and its options. Then
  they go back to their places, and the table is a normal table again.

  - One row at a time. A tap on a row starts its demo at once. With no
    tap, the rows on the screen take turns: a demo of 3.2 seconds (4 for
    `leader`), the way back to the places, and a pause of 1.5 seconds
    (`Rules.Turns`).
  - Each word of the description of the row is a boid (`Rules.Actor`);
    the names of the rules in the first cell stay still. A word acts out
    the rule in the stage of the row: the row from the left of its
    description (the page sends this rectangle), and 2 units (16 pixels)
    above and below it, and 1.5 units at its sides, in the page. The rule `contain`
    (or the walls of a grid) keeps the word in the stage, so no word goes
    out of the page.
  - The page draws what a rule needs: the target, the obstacle, the
    path, the box, the walls and the goal (the moments have them in
    `x.demo`). A target that moves is a boid (`Rules.Mark`).

  | Row | Demo |
  |---|---|
  | `separation` | The words move apart, and stop. |
  | `alignment` | The words start in different directions, and turn to one direction together. |
  | `cohesion` | The words come together to their center. |
  | `seek`, `flee` | The words go to a target point (`seek`), then away from it (`flee`). |
  | `arrive` | The words go to a target point, slow down, and stop at it. |
  | `pursue`, `evade` | A target moves on a loop. The words go to where it will be (`pursue`), then away (`evade`). |
  | `wander` | The words wander. |
  | `avoid` | The words move along the row, and go around an obstacle on their way. |
  | `contain` | The words move fast, and stay in the box of the row. |
  | `follow` | The words move along a path: a loop around the row. |
  | `cruise` | The words start with different speeds, and keep one speed. |
  | `leader` | The first word of the description leads. The other words move out of its way, and stay behind it. |
  | `dodge` | The words move in two directions, and go around each other. |
  | `flow` | The words go to a goal around a wall, in the direction of a field (`boids_field`). |
  | `walls` | The words move in a grid with walls, and turn away from the walls. |
  | a function of yours | A function (`wave/3`) makes a wave of the words. |
  """

  # The seconds of a demo, before the way back. The followers of the
  # leader need more time to come behind it.
  @act 3.2
  @acts %{leader: 4.0}
  # The units above and below a row where its words can move (16 pixels),
  # and at its sides: a word at a side of the row is not in the margin of
  # contain.
  @room 2.0
  @side 1.5
  # The most words of a row with a demo, and the most rows.
  @most_words 20
  @most_rows 100

  # The demo of each name of a rule in the first cell of a row.
  @demos %{
    "separation" => :separation,
    "alignment" => :alignment,
    "cohesion" => :cohesion,
    "seek" => :seek,
    "flee" => :seek,
    "arrive" => :arrive,
    "pursue" => :pursue,
    "evade" => :pursue,
    "wander" => :wander,
    "avoid" => :avoid,
    "contain" => :contain,
    "follow" => :follow,
    "cruise" => :cruise,
    "leader" => :leader,
    "dodge" => :dodge,
    "flow" => :flow,
    "walls" => :walls
  }

  @doc "The seconds of the demo of a rule, before the way back: 3.2, and 4 for `leader`."
  def act(demo), do: Map.get(@acts, demo, @act)

  @doc "The most words of a row with a demo."
  def most_words, do: @most_words

  @doc "The most rows of a table."
  def most_rows, do: @most_rows

  @doc """
  The demo of a row, from the names of the rules in its first cell: the
  demo of the first name that has one. A row with no name is "a function
  of yours" (`:own`). A row with names and no demo has none (`nil`).
  """
  def demo([]), do: :own
  def demo(names), do: Enum.find_value(names, &@demos[&1])

  @doc """
  The rows of the table, in the order of `rules` (`[GROUP, [NAME], [X0,
  Y0, X1, Y1]]` for each row: its group, the names of the rules in its
  first cell, and its rectangle on the page). A row has its words (the
  words of the kind `:rule` and its group), the rectangle of its words,
  its stage, its demo and the seconds of its act. A row with no demo, no
  words, or more than `most_words/0` words has no demo, and is not in
  the list.
  """
  def rows(words, rules, {width, height}) do
    members = words |> Enum.filter(&(&1.kind == :rule)) |> Enum.group_by(& &1.group)

    Enum.flat_map(rules, fn [group, names, [x0, y0, x1, y1]] ->
      row = Map.get(members, group, [])
      demo = demo(names)

      if demo != nil and row != [] and length(row) <= @most_words do
        stage =
          {max(x0 - @side, 0.0), max(y0 - @room, 0.0), min(x1 + @side, width * 1.0), min(y1 + @room, height * 1.0)}

        [%{group: group, demo: demo, act: act(demo), words: row, rect: rect(row), stage: stage}]
      else
        []
      end
    end)
  end

  # The rectangle around words: {X0, Y0, X1, Y1}.
  defp rect(words) do
    Enum.reduce(words, {1.0e9, 1.0e9, -1.0e9, -1.0e9}, fn %{place: {x, y}, size: {w, h}}, {x0, y0, x1, y1} ->
      {min(x0, x - w / 2), min(y0, y - h / 2), max(x1, x + w / 2), max(y1, y + h / 2)}
    end)
  end

  # --- The rule of a function of yours ---------------------------------

  # The wave: its height, its time and its length.
  @amplitude 2.0
  @period 1.4
  @length 18.0

  @doc """
  The rule of the row "a function of yours": a wave. Each word goes up
  and down around its place, a little later for a word more to the
  right, so the row is a wave. The function reads the place of the word
  and the time of its demo in the state of the boid.

  The wanted velocity is the velocity of the point of the wave, and a
  part to that point (the distance in 0.15 second). The force gives 0.8
  of the wanted velocity in one step, for each length of step.
  """
  def wave(%{pos: {px, py}, vel: vel, state: %{place: {x, y}, time: time}}, _neighbors, %{dt: dt}) do
    # The wave grows in the first half second.
    height = @amplitude * min(time / 0.5, 1.0)
    phase = 2 * :math.pi() * (time / @period - x / @length)
    at = y - height * :math.sin(phase)
    speed = -height * 2 * :math.pi() / @period * :math.cos(phase)
    want = {(x - px) / 0.15, speed + (at - py) / 0.15}
    :boids_vec.scale(:boids_vec.sub(want, vel), 0.8 / max(dt, 0.001))
  end

  @doc """
  The rule of a word on its way back after the act: the force of `arrive`
  to its place, with a weight that gives 0.8 of the wanted velocity in
  one step, for each length of step (as `Word.back/3`, with a shorter
  distance to slow down). So the word comes back in about a second, and
  does not go past its place.
  """
  def back(%{state: %{place: place}} = boid, _neighbors, %{dt: dt}) do
    :boids_vec.scale(:boids_steer.arrive(boid, place, 2.5), 0.8 / max(dt, 0.001))
  end

  # --- The plans of the demos --------------------------------------------

  @doc """
  The plan of the demo of a row: the boids of its words (`actors`), what
  the page draws (`draw`), and what the world needs for the demo: a
  target that moves (`mark`), an obstacle, a grid and a field.
  """
  def plan(%{demo: demo} = row),
    do: Map.merge(%{draw: %{}, mark: nil, obstacle: nil, grid: nil, field: nil}, plan(demo, row))

  defp plan(:separation, row) do
    %{
      actors:
        actors(row, fn word, _i ->
          %{
            vel: drift(0.5),
            perception: 12.0,
            max_speed: 10.0,
            max_force: 30.0,
            rules: [contain(word, row), {:separation, 3.0, %{radius: 12.0, groups: :same}}, brake(1.5)]
          }
        end)
    }
  end

  # The words start in directions from -150 to 150 degrees around the side
  # of the stage with more room, in a random order.
  defp plan(:alignment, row) do
    count = length(row.words)
    base = if side(row) > 0, do: 0.0, else: :math.pi()
    spread = Enum.shuffle(for i <- 0..(count - 1), do: (i / max(count - 1, 1) - 0.5) * 300 * :math.pi() / 180)

    %{
      actors:
        actors(row, fn word, i ->
          %{
            vel: polar(5.0, base + Enum.at(spread, i)),
            perception: width(row) + 2,
            max_speed: 6.0,
            min_speed: 3.0,
            max_force: 16.0,
            rules: [contain(word, row), {:alignment, 4.0, %{groups: :same}}, {:cruise, 1.0, %{speed: 5.0}}]
          }
        end)
    }
  end

  defp plan(:cohesion, row) do
    %{
      actors:
        actors(row, fn word, _i ->
          %{
            vel: drift(0.5),
            perception: width(row) + 2,
            max_speed: 10.0,
            max_force: 20.0,
            rules: [
              contain(word, row),
              {:separation, 1.5, %{radius: 2.0, groups: :same}},
              {:cohesion, 2.0, %{groups: :same}},
              brake(0.5)
            ]
          }
        end)
    }
  end

  # seek to the center of the row, then flee from it.
  defp plan(:seek, row) do
    target = center(row.rect)

    %{
      draw: %{target: list(target)},
      actors:
        actors(row, fn word, _i ->
          %{
            vel: drift(0.5),
            max_speed: 12.0,
            max_force: 30.0,
            rules: [contain(word, row), {:seek, 3.0, %{target: target}}],
            then: [{1.6, %{rules: [contain(word, row), {:flee, 4.0, %{target: target, radius: 16.0}}, brake(1.0)]}}]
          }
        end)
    }
  end

  defp plan(:arrive, row) do
    target = center(row.rect)

    %{
      draw: %{target: list(target)},
      actors:
        actors(row, fn word, _i ->
          %{
            vel: drift(0.5),
            max_speed: 16.0,
            max_force: 40.0,
            rules: [contain(word, row), {:arrive, 6.0, %{target: target, slow_radius: 6.0}}]
          }
        end)
    }
  end

  # A target moves on a loop around the row. The words pursue it, then
  # evade it.
  defp plan(:pursue, row) do
    {_, sy0, _, sy1} = row.stage
    path = loop(row, 14.0, (sy1 - sy0) / 2 - 1.2)
    [first, second | _] = path
    mark = %{path: path, pos: first, vel: :boids_vec.set_norm(:boids_vec.sub(second, first), 5.0)}
    hunt = [{:pursue, 3.0, %{target: {:boid, :mark}}}, {:separation, 1.0, %{radius: 2.0, groups: :same}}]
    away = [{:evade, 3.0, %{target: {:boid, :mark}, radius: 10.0}}, brake(1.0)]

    %{
      mark: mark,
      actors:
        actors(row, fn word, _i ->
          %{
            vel: drift(0.5),
            perception: 2.0,
            max_speed: 12.0,
            max_force: 30.0,
            rules: [contain(word, row) | hunt],
            then: [{1.8, %{rules: [contain(word, row) | away]}}]
          }
        end)
    }
  end

  defp plan(:wander, row) do
    %{
      actors:
        actors(row, fn word, _i ->
          %{
            vel: polar(3.0, :rand.uniform() * 2 * :math.pi()),
            max_speed: 3.5,
            min_speed: 2.5,
            max_force: 8.0,
            rules: [contain(word, row), {:wander, 1.0, %{distance: 2.0, radius: 1.2, jitter: 3.0}}]
          }
        end)
    }
  end

  # The words move along the row to the side with more room. The obstacle
  # is on their way: on the middle line of the row, after its last word.
  defp plan(:avoid, row) do
    side = side(row)
    {sx0, _, sx1, _} = row.stage
    lane = lane(row)
    line = for %{place: {_x, y}} = word <- row.words, abs(y - lane) < 0.5, do: word
    {x0, _, x1, _} = rect(line)
    obstacle = {min(max(if(side > 0, do: x1 + 3.0, else: x0 - 3.0), sx0 + 3.0), sx1 - 3.0), lane}

    %{
      obstacle: {obstacle, 1.0},
      draw: %{obstacle: list(obstacle) ++ [1.0]},
      actors:
        actors(row, fn %{size: {_w, h}} = word, _i ->
          %{
            vel: {8.0 * side, 0.0},
            perception: 1.0,
            max_speed: 10.0,
            max_force: 50.0,
            # avoid first: near the obstacle, it gets the force before contain.
            rules: [
              {:avoid, 6.0, %{lookahead: 1.0, clearance: h / 2 + 0.3}},
              contain(word, row, 1.0),
              {:cruise, 1.0, %{speed: 8.0}}
            ]
          }
        end)
    }
  end

  defp plan(:contain, row) do
    %{
      draw: %{box: list(row.stage)},
      actors:
        actors(row, fn word, _i ->
          %{
            vel: polar(10.0, :rand.uniform() * 2 * :math.pi()),
            max_speed: 10.0,
            max_force: 80.0,
            rules: [contain(word, row, 2.0), {:wander, 1.0, %{jitter: 4.0}}, {:cruise, 1.0, %{speed: 10.0}}]
          }
        end)
    }
  end

  # The loop is in the part of the stage where contain gives no force.
  defp plan(:follow, row) do
    {_, sy0, _, sy1} = row.stage
    path = loop(row, max(width(row) / 2 + 2, 10.0), (sy1 - sy0 - 2.6) / 2 - 0.7)

    %{
      draw: %{path: Enum.map(path, &list/1)},
      actors:
        actors(row, fn word, _i ->
          %{
            vel: drift(0.3),
            perception: 2.0,
            max_speed: 7.0,
            max_force: 20.0,
            rules: [
              contain(word, row, 0.5),
              {:follow, 3.0, %{path: path, loop: true, ahead: 3.0, predict: 0.3}},
              {:separation, 1.0, %{radius: 2.0, groups: :same}}
            ]
          }
        end)
    }
  end

  # The words start to the side with more room, with speeds from 1 to 11
  # in a random order.
  defp plan(:cruise, row) do
    base = if side(row) > 0, do: 0.0, else: :math.pi()
    count = length(row.words)
    speeds = Enum.shuffle(for i <- 0..(count - 1), do: 1.0 + 10 * i / max(count - 1, 1))

    %{
      actors:
        actors(row, fn word, i ->
          %{
            vel: polar(Enum.at(speeds, i), base + (:rand.uniform() - 0.5) * 16 * :math.pi() / 180),
            max_speed: 12.0,
            max_force: 12.0,
            rules: [contain(word, row, 0.5), {:cruise, 4.0, %{speed: 6.0}}]
          }
        end)
    }
  end

  # The first word of the description leads: it moves to the side with
  # more room. The other words follow it.
  defp plan(:leader, row) do
    [%{index: first} | _] = row.words
    side = side(row)

    %{
      actors:
        actors(row, fn word, i ->
          if i == 0 do
            %{
              vel: {7.0 * side, 0.0},
              max_speed: 7.5,
              max_force: 20.0,
              rules: [contain(word, row), {:cruise, 2.0, %{speed: 7.0}}]
            }
          else
            %{
              vel: drift(0.3),
              perception: 3.0,
              max_speed: 14.0,
              max_force: 50.0,
              rules: [
                contain(word, row),
                {:leader, 4.0, %{target: {:boid, {:demo, first}}, distance: 4.0, slow_radius: 4.0}},
                {:separation, 2.0, %{radius: 3.0, groups: :same}}
              ]
            }
          end
        end)
    }
  end

  # One word of two moves to the right, the other to the left.
  defp plan(:dodge, row) do
    %{
      actors:
        actors(row, fn word, i ->
          %{
            vel: {if(rem(i, 2) == 0, do: 4.0, else: -4.0), 0.0},
            perception: 15.0,
            max_speed: 5.0,
            max_force: 30.0,
            rules: [
              contain(word, row, 0.5),
              {:dodge, 8.0, %{radius: 3.5, horizon: 2.0, groups: :same, brake: false}},
              {:cruise, 1.0, %{speed: 4.0}}
            ]
          }
        end)
    }
  end

  # A grid of the stage, with a wall from its top to below the text of the
  # row, between two words, at 30 % of the text. The goal is on the middle
  # line of the row, at 65 % of the text. The field of the goal goes
  # around the wall: the words before the wall go below it. The grid keeps
  # the words in the stage: contain would not let them go below the wall.
  defp plan(:flow, row) do
    {x0, _, x1, _} = row.rect
    {grid, wall} = grid(row, :down, x0 + 0.3 * (x1 - x0))
    goal = {x0 + 0.65 * (x1 - x0), lane(row)}
    field = :boids_field.new(grid, [:boids_grid.cell(grid, goal)])

    %{
      grid: grid,
      field: field,
      draw: %{walls: [list(wall)], goal: list(goal)},
      actors:
        actors(row, fn _word, _i ->
          %{
            vel: drift(0.3),
            perception: 1.5,
            max_speed: 10.0,
            max_force: 30.0,
            walkable: {:named, :demo},
            rules: [{:flow, 1.0, %{field: {:named, :demo}}}, {:separation, 1.0, %{radius: 1.5, groups: :same}}]
          }
        end)
    }
  end

  # A grid of the stage: its sides are walls, and a wall is in its middle,
  # between two words.
  defp plan(:walls, row) do
    {x0, _, x1, _} = row.rect
    {grid, wall} = grid(row, :middle, (x0 + x1) / 2)

    %{
      grid: grid,
      draw: %{box: list(row.stage), walls: [list(wall)]},
      actors:
        actors(row, fn _word, _i ->
          %{
            vel: polar(6.0, :rand.uniform() * 2 * :math.pi()),
            max_speed: 7.0,
            max_force: 60.0,
            walkable: {:named, :demo},
            rules: [{:walls, 8.0, %{margin: 2.0}}, {:cruise, 2.0, %{speed: 6.0}}]
          }
        end)
    }
  end

  defp plan(:own, row) do
    %{
      actors:
        actors(row, fn word, _i ->
          %{max_speed: 14.0, max_force: 60.0, rules: [contain(word, row, 0.5), {&__MODULE__.wave/3, 1.0}]}
        end)
    }
  end

  # --- The pointer as the target ---------------------------------------

  # The demos whose target can be the pointer, and the radius of the
  # obstacle at the pointer (avoid).
  @aims [:seek, :arrive, :pursue, :avoid]
  @radius 1.5

  @doc "True for a demo whose target can be the pointer: `seek`, `arrive`, `pursue` and `avoid`."
  def aims?(demo), do: demo in @aims

  @doc """
  The plan of the demo of a row whose target is the pointer: the boids
  of its words (`actors`), and for each one its options for the pointer
  (`to`: seek, arrive, pursue, or move along the row and avoid) and after
  a click or a finger that goes up (`away`: flee, evade; the same options
  for arrive and avoid). The target is the boid `:mark` at the pointer
  (`Rules.Aim`). For avoid, the obstacle of the world is at the pointer,
  with the radius `radius`.
  """
  def aim_plan(%{demo: demo} = row) do
    row = %{row | act: 1.0e9}
    mark = %{target: {:boid, :mark}}

    {to, away} =
      case demo do
        :seek ->
          {&%{max_speed: 16.0, max_force: 40.0, rules: [contain(&1, row), {:seek, 3.0, mark}]},
           &%{rules: [contain(&1, row), {:flee, 4.0, Map.put(mark, :radius, 16.0)}, brake(1.0)]}}

        :arrive ->
          to =
            &%{
              max_speed: 18.0,
              max_force: 50.0,
              rules: [contain(&1, row), {:arrive, 6.0, Map.put(mark, :slow_radius, 6.0)}]
            }

          {to, to}

        :pursue ->
          {&%{
             perception: 2.0,
             max_speed: 16.0,
             max_force: 40.0,
             rules: [contain(&1, row), {:pursue, 3.0, mark}, {:separation, 1.0, %{radius: 2.0, groups: :same}}]
           }, &%{rules: [contain(&1, row), {:evade, 3.0, Map.put(mark, :radius, 10.0)}, brake(1.0)]}}

        :avoid ->
          to = fn %{size: {_w, h}} = word ->
            %{
              perception: 1.0,
              max_speed: 10.0,
              max_force: 50.0,
              rules: [
                {:avoid, 6.0, %{lookahead: 1.0, clearance: h / 2 + 0.3}},
                contain(word, row, 1.0),
                {:cruise, 1.0, %{speed: 8.0}}
              ]
            }
          end

          {to, to}
      end

    side = side(row)
    start = fn _word -> if demo == :avoid, do: %{vel: {8.0 * side, 0.0}}, else: %{vel: drift(0.3)} end
    actors = actors(row, fn word, _i -> Map.merge(to.(word), start.(word)) end)

    %{
      actors: actors,
      to: Map.new(Enum.zip(actors, row.words), fn {%{id: id}, word} -> {id, to.(word)} end),
      away: Map.new(Enum.zip(actors, row.words), fn {%{id: id}, word} -> {id, away.(word)} end),
      radius: if(demo == :avoid, do: @radius)
    }
  end

  # The boid of each word of a row. The function gives its options, with
  # `vel` and `then` (the changes of the options at a time of the demo).
  defp actors(%{group: group, words: words, act: act}, options) do
    for {%{index: index, place: place} = word, i} <- Enum.with_index(words) do
      {start, boid} = Map.split(options.(word, i), [:vel, :then])

      %{
        id: {:demo, index},
        place: place,
        vel: Map.get(start, :vel, {0.0, 0.0}),
        then: Map.get(start, :then, []),
        act: act,
        options: Map.merge(%{group: {:row, group}, perception: 0.0, min_speed: 0.0}, boid)
      }
    end
  end

  # The rule contain in the stage of the row: all the word stays in the
  # stage, not only its center.
  defp contain(word, row, margin \\ 1.5) do
    {:contain, 8.0, %{bounds: inner(row.stage, word.size), margin: margin}}
  end

  defp inner({x0, y0, x1, y1}, {w, h}) do
    {ax, bx} = {x0 + w / 2, x1 - w / 2}
    {ay, by} = {y0 + h / 2, y1 - h / 2}
    {{min(ax, bx - 0.01), min(ay, by - 0.01)}, {max(bx, ax + 0.01), max(by, ay + 0.01)}}
  end

  # The rule cruise to the speed 0: the word slows down when the other
  # rules give no force.
  defp brake(weight), do: {:cruise, weight, %{speed: 0.0}}

  defp drift(speed), do: :boids_vec.scale(:boids_vec.random_unit(2), speed)

  defp polar(speed, angle), do: {speed * :math.cos(angle), speed * :math.sin(angle)}

  # 1 when the stage has more room to the right of the row than to the left.
  defp side(%{rect: {x0, _, x1, _}, stage: {sx0, _, sx1, _}}), do: if(sx1 - x1 >= x0 - sx0, do: 1, else: -1)

  defp width(%{rect: {x0, _, x1, _}}), do: x1 - x0

  defp center({x0, y0, x1, y1}), do: {(x0 + x1) / 2, (y0 + y1) / 2}

  # The y of the line of the row that is nearest to its middle.
  defp lane(%{rect: rect, words: words}) do
    {_cx, cy} = center(rect)
    %{place: {_x, y}} = Enum.min_by(words, fn %{place: {_x, y}} -> abs(y - cy) end)
    y
  end

  # A loop around the row, in the stage: an ellipse of 24 points with the
  # half width `half` and the half height `b`.
  defp loop(%{rect: rect, stage: {sx0, sy0, sx1, sy1}}, half, b) do
    a = min(half, (sx1 - sx0) / 2 - 2)
    {cx, _} = center(rect)
    cx = min(max(cx, sx0 + a + 1), sx1 - a - 1)
    cy = (sy0 + sy1) / 2
    for k <- 0..23, do: {cx + a * :math.cos(k * :math.pi() / 12), cy + b * :math.sin(k * :math.pi() / 12)}
  end

  # The grid of the stage (cells of 1 unit), with a wall of one cell wide
  # in the column with no center of a word in it that is nearest to x:
  # `:down` from the top of the stage to below the text, `:middle` across
  # the text, with room above and below. The result has the rectangle of
  # the wall.
  defp grid(%{stage: {sx0, sy0, sx1, sy1}, rect: {_rx0, ry0, _rx1, ry1}, words: words}, kind, middle) do
    cols = max(ceil(sx1 - sx0), 1)
    rows = max(ceil(sy1 - sy0), 1)

    column =
      0..(cols - 1)
      |> Enum.filter(fn i ->
        x = sx0 + i
        Enum.all?(words, fn %{place: {wx, _}} -> wx < x - 0.6 or wx > x + 1.6 end)
      end)
      |> Enum.min_by(fn i -> abs(sx0 + i + 0.5 - middle) end, &<=/2, fn -> div(cols, 2) end)

    {top, bottom} =
      case kind do
        :down -> {0, min(floor(ry1 - sy0 + 0.5), rows - 3)}
        :middle -> {max(floor(ry0 - sy0) - 1, 1), min(ceil(ry1 - sy0), rows - 2)}
      end

    blocked = for j <- top..bottom, do: {column, j}
    grid = :boids_grid.new(%{size: {cols, rows}, origin: {sx0, sy0}, blocked: blocked})
    {grid, {sx0 + column, sy0 + top, sx0 + column + 1, sy0 + bottom + 1}}
  end

  defp list(tuple), do: Tuple.to_list(tuple)

  # --- The rows take turns -----------------------------------------------

  defmodule Turns do
    @moduledoc """
    The rows of the table take turns: a boid with no body, which starts
    the demo of one row at a time (`BoidsExamples.Scenes.Rules`).

    - With no tap, the rows on the screen play in the order of the table:
      the first demo starts 1 second after the table comes on the screen,
      and the next demo 1.5 seconds after the words of a demo are back.
    - `{:play, Group}` (a tap) stops the demo that plays, and starts the
      demo of that row at once. The turns continue after that row.
    - `{:view, Top, Bottom}` is the part of the page on the screen. A
      demo whose row goes out of the screen stops.
    - `{:aim, Group, Point, Away}` (the pointer on a row whose rule has a
      target, `Rules.aims?/1`) starts the demo of that row with the
      pointer as its target, or moves the target. The turns wait. With
      `Away` (a click, or a finger that goes up), the words do the second
      rule (flee, evade) from the point for 2 seconds. `{:aim, nil}` (the
      pointer leaves the row) ends the demo after 1 second: the words go
      back. With no `aim` for 3 seconds (the page sends the point again
      each second while the pointer is on the row), the demo ends too.

    Its data is what the page draws (`more/2` of the scene): the row,
    the rule and the stage, with the target, the obstacle, the path, the
    box, the walls and the goal of the demo. After the demo (when the
    words go back), it has only the row and the rule, and with no demo it
    is `null`.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Scenes.Rules

    # The seconds of the pause between two demos, and before the first
    # demo when the table comes on the screen. A demo ends after @longest
    # seconds, also when a word did not come back.
    @pause 1.5
    @first 1.0
    @longest 8.0
    # The seconds of the second rule after a click, before the end of a
    # demo when the pointer left the row, and before the end of a demo
    # with no point.
    @away 2.0
    @leave 1.0
    @silent 3.0

    @impl true
    def init(%{space: space, rows: rows, view: view}) do
      state = %{
        space: space,
        rows: rows,
        view: view,
        next: 0,
        mode: :rests,
        wait: @first,
        row: nil,
        time: 0.0,
        set: [],
        aim: nil
      }

      {:ok,
       %{
         id: :demo,
         pos: {0.0, 0.0},
         group: :demo,
         perception: 0.0,
         max_speed: 0.0,
         rules: [],
         hibernate: false,
         data: :null,
         state: state
       }}
    end

    # Decide: at rest, wait, then start the next row on the screen. In a
    # demo, remove the props after the act, and end the demo when its
    # words are back.
    @impl true
    def handle_decide(%{dt: dt}, %{state: %{mode: :rests, wait: wait} = state} = boid) do
      case wait - dt do
        left when left > 0 -> {:ok, %{boid | state: %{state | wait: left}}}
        _ -> {:ok, next(boid)}
      end
    end

    def handle_decide(%{lookup: lookup, dt: dt}, %{state: %{mode: :plays, row: row, time: time} = state} = boid) do
      time = time + dt
      boid = %{boid | state: %{state | time: time}}
      boid = if time >= row.act and state.set != [], do: props_off(boid), else: boid
      gone = Enum.all?(row.words, fn %{index: index} -> lookup.({:demo, index}) == :error end)

      if (time >= row.act and gone) or time >= @longest,
        do: {:ok, finish(boid, @pause)},
        else: {:ok, boid}
    end

    # The pointer: the second rule ends, or the demo ends when the pointer
    # left the row, or when no point comes.
    def handle_decide(%{dt: dt}, %{state: %{mode: :aims, aim: aim} = state} = boid) do
      aim = %{
        aim
        | idle: aim.idle + dt,
          left: aim.left && aim.left + dt,
          away: aim.away && aim.away - dt
      }

      boid = %{boid | state: %{state | aim: aim}}

      cond do
        aim.away != nil and aim.away <= 0 and aim.left != nil -> {:ok, go_back(boid)}
        aim.away != nil and aim.away <= 0 -> {:ok, phase(boid, :to)}
        aim.away == nil and aim.left != nil and aim.left >= @leave -> {:ok, go_back(boid)}
        aim.away == nil and aim.idle >= @silent -> {:ok, go_back(boid)}
        true -> {:ok, boid}
      end
    end

    @impl true
    def handle_cast({:play, group}, %{state: state} = boid) do
      case Enum.find_index(state.rows, &(&1.group == group)) do
        nil -> {:noreply, boid}
        index -> {:noreply, play(finish(boid, @first), index)}
      end
    end

    def handle_cast({:aim, group, point, away}, %{state: state} = boid) do
      case Enum.find(state.rows, &(&1.group == group and Rules.aims?(&1.demo))) do
        nil ->
          {:noreply, boid}

        row ->
          point = within(point, row.stage)
          playing = state.mode == :aims and state.row.group == group
          boid = if playing, do: boid, else: aim_start(finish(boid, @first), row, point)
          {:noreply, aim_at(boid, point, away)}
      end
    end

    def handle_cast({:aim, nil}, %{state: %{mode: :aims, aim: aim} = state} = boid),
      do: {:noreply, %{boid | state: %{state | aim: %{aim | left: aim.left || 0.0}}}}

    def handle_cast({:aim, nil}, boid), do: {:noreply, boid}

    def handle_cast({:view, top, bottom}, %{state: state} = boid) do
      boid = %{boid | state: %{state | view: {top, bottom}}}

      cond do
        state.mode in [:plays, :aims] and not seen?(state.row, {top, bottom}) -> {:noreply, finish(boid, @first)}
        state.mode == :rests and not Enum.any?(state.rows, &seen?(&1, {top, bottom})) -> {:noreply, wait(boid, @first)}
        true -> {:noreply, boid}
      end
    end

    # True when the row is on the screen.
    defp seen?(%{rect: {_x0, y0, _x1, y1}}, {top, bottom}), do: y0 >= top and y1 <= bottom

    defp wait(%{state: state} = boid, seconds), do: %{boid | state: %{state | wait: max(state.wait, seconds)}}

    # The next row on the screen, in the order of the table. With no row on
    # the screen, wait.
    defp next(%{state: %{rows: rows, next: next, view: view} = state} = boid) do
      count = length(rows)

      case Enum.find(0..(count - 1)//1, &seen?(Enum.at(rows, rem(next + &1, count)), view)) do
        nil -> %{boid | state: %{state | wait: @first}}
        step -> play(boid, rem(next + step, count))
      end
    end

    # Start the demo of a row: its props, then its words.
    defp play(%{state: %{rows: rows, space: space} = state} = boid, index) do
      row = Enum.at(rows, index)
      plan = Rules.plan(row)
      set = props_on(space, plan)
      for actor <- plan.actors, do: {:ok, _} = :gen_boid.start(space, Rules.Actor, actor)

      data =
        Map.merge(plan.draw, %{
          row: row.group,
          rule: Atom.to_string(row.demo),
          stage: Tuple.to_list(row.stage)
        })

      %{
        boid
        | data: data,
          state: %{state | mode: :plays, row: row, time: 0.0, set: set, next: rem(index + 1, length(rows))}
      }
    end

    defp props_on(space, plan) do
      mark = if plan.mark, do: [{:ok, _} = :gen_boid.start(space, Rules.Mark, plan.mark)], else: []
      obstacle = with {at, radius} <- plan.obstacle, do: :ok = :boids.set_obstacle(space, :demo, at, radius)
      grid = if plan.grid, do: :ok = :boids.set_grid(space, :demo, plan.grid)
      field = if plan.field, do: :ok = :boids.set_field(space, :demo, plan.field)

      for {name, done} <- [mark: mark != [], obstacle: obstacle == :ok, grid: grid == :ok, field: field == :ok],
          done,
          do: name
    end

    # After the act: the props go, and the page draws them no more.
    defp props_off(%{state: %{space: space, set: set, row: row} = state} = boid) do
      for name <- set do
        case name do
          :mark -> :boids.remove(space, :mark)
          :obstacle -> :boids.remove_obstacle(space, :demo)
          :grid -> :boids.remove_grid(space, :demo)
          :field -> :boids.remove_field(space, :demo)
        end
      end

      %{boid | data: %{row: row.group, rule: Atom.to_string(row.demo)}, state: %{state | set: []}}
    end

    # The end of a demo: the words that are not back stop (the page puts
    # them at their places), and the rows rest.
    defp finish(%{state: %{mode: mode, row: row, space: space}} = boid, wait) when mode in [:plays, :aims] do
      %{state: state} = boid = props_off(boid)
      for %{index: index} <- row.words, do: :boids.remove(space, {:demo, index})
      %{boid | data: :null, state: %{state | mode: :rests, row: nil, wait: wait, aim: nil}}
    end

    defp finish(boid, _wait), do: boid

    # The point in the stage of the row.
    defp within({x, y}, {x0, y0, x1, y1}), do: {min(max(x, x0), x1), min(max(y, y0), y1)}

    # Start the demo of a row with the pointer as its target.
    defp aim_start(%{state: %{rows: rows, space: space} = state} = boid, row, point) do
      plan = Rules.aim_plan(row)
      {:ok, _} = :gen_boid.start(space, Rules.Aim, %{pos: point, stage: row.stage})
      if plan.radius, do: :ok = :boids.set_obstacle(space, :demo, point, plan.radius)
      for actor <- plan.actors, do: {:ok, _} = :gen_boid.start(space, Rules.Actor, actor)
      index = Enum.find_index(rows, &(&1.group == row.group))
      data = %{row: row.group, rule: Atom.to_string(row.demo), stage: Tuple.to_list(row.stage), aim: true}
      data = if plan.radius, do: Map.put(data, :radius, plan.radius), else: data
      set = if plan.radius, do: [:mark, :obstacle], else: [:mark]
      # to and second: the options of the words for the pointer, and after
      # a click. away: the seconds of the second rule that stay. left: the
      # seconds since the pointer left the row. idle: since the last point.
      aim = %{to: plan.to, second: plan.away, radius: plan.radius, away: nil, left: nil, idle: 0.0}

      %{
        boid
        | data: data,
          state: %{state | mode: :aims, row: row, time: 0.0, set: set, next: rem(index + 1, length(rows)), aim: aim}
      }
    end

    # A new point of the pointer: the target goes there. With away, the
    # words do the second rule from that point.
    defp aim_at(%{state: %{space: space, aim: aim, set: set} = state} = boid, point, away) do
      case :boids.whereis(space, :mark) do
        pid when is_pid(pid) -> :gen_boid.cast(pid, {:aim, point, away})
        _ -> :ok
      end

      if :obstacle in set, do: :ok = :boids.set_obstacle(space, :demo, point, aim.radius)
      boid = %{boid | state: %{state | aim: %{aim | idle: 0.0, left: nil}}}
      if away, do: phase(boid, :away), else: boid
    end

    # The options of the words for the pointer (to), or after a click (away).
    defp phase(%{state: %{space: space, aim: aim} = state} = boid, phase) do
      options = if phase == :away, do: aim.second, else: aim.to

      for {id, changes} <- options do
        case :boids.whereis(space, id) do
          pid when is_pid(pid) -> :gen_boid.cast(pid, {:update, changes})
          _ -> :ok
        end
      end

      %{boid | state: %{state | aim: %{aim | away: if(phase == :away, do: @away)}}}
    end

    # The end of a demo with the pointer: the target goes, and the words go
    # back to their places. Then the rows rest, and the turns continue.
    defp go_back(%{state: %{space: space, row: row}} = boid) do
      %{state: state} = boid = props_off(boid)

      for %{index: index} <- row.words do
        case :boids.whereis(space, {:demo, index}) do
          pid when is_pid(pid) -> :gen_boid.cast(pid, :back)
          _ -> :ok
        end
      end

      %{boid | state: %{state | mode: :plays, time: row.act, aim: nil}}
    end
  end

  defmodule Actor do
    @moduledoc """
    A word of a row in its demo. It acts out the rule of the demo: its
    options change at the times of `then`. After the act, it goes back to
    its place with the rule `Rules.back/3`, and it stops at its place.
    """
    @behaviour :gen_boid
    alias BoidsExamples.Scenes.Rules

    # A word nearer to its place than this is back: the page shows a word
    # at 2 pixels or less from its place exactly at its place. A word that
    # is not back after @late seconds stops: the page puts it at its place.
    @back 0.2
    @late 4.0

    @impl true
    def init(%{id: id, place: place, vel: vel, options: options, then: then, act: act}) do
      state = %{place: place, time: 0.0, then: then, act: act, mode: :acts}

      {:ok,
       Map.merge(options, %{
         id: id,
         pos: place,
         vel: vel,
         combine: :priority,
         hibernate: false,
         data: :acts,
         state: state
       })}
    end

    # Decide: the changes of the act at their times, then the way back,
    # and the stop at the place.
    @impl true
    def handle_decide(%{dt: dt}, %{state: %{mode: :acts, time: time, then: then, act: act} = state} = boid) do
      time = time + dt
      {now, later} = Enum.split_while(then, fn {at, _options} -> at <= time end)
      boid = Enum.reduce(now, boid, fn {_at, options}, boid -> :boids_boid.update(boid, options) end)

      if time >= act do
        back = %{
          rules: [{&Rules.back/3, 1.0}],
          max_speed: 18.0,
          min_speed: 0.0,
          max_force: 80.0,
          perception: 0.0,
          walkable: :all
        }

        {:ok, %{:boids_boid.update(boid, back) | data: :back, state: %{state | time: time, then: [], mode: :back}}}
      else
        {:ok, %{boid | state: %{state | time: time, then: later}}}
      end
    end

    def handle_decide(%{dt: dt}, %{pos: pos, state: %{place: place, time: time} = state} = boid) do
      if :boids_vec.dist(pos, place) <= @back or time - state.act >= @late,
        do: {:stop, :normal, boid},
        else: {:ok, %{boid | state: %{state | time: time + dt}}}
    end

    # The demo with the pointer: new options (the second rule after a
    # click), or the way back now.
    @impl true
    def handle_cast({:update, options}, %{state: %{mode: :acts}} = boid),
      do: {:noreply, :boids_boid.update(boid, options)}

    def handle_cast(:back, %{state: %{mode: :acts, time: time} = state} = boid),
      do: {:noreply, %{boid | state: %{state | act: time}}}

    def handle_cast(_message, boid), do: {:noreply, boid}
  end

  defmodule Aim do
    @moduledoc """
    The target of a demo with the pointer: a boid at the point of the
    pointer, in the stage of the row. Its velocity is the velocity of the
    pointer, from the last points and the times when they came (a mean),
    so `pursue` and `evade` go to where the pointer will be. With no new
    point for 0.2 second, it stops. After a click, it stays at the point
    of the click.
    """
    @behaviour :gen_boid

    # The seconds with no new point before the target stops, the most
    # speed of the target, and the part of a new velocity in the mean.
    @still 0.2
    @fastest 30.0
    @part 0.5

    @impl true
    def init(%{pos: pos, stage: {x0, y0, x1, y1}}) do
      state = %{clock: 0.0, last: 0.0, point: pos, bounds: {{x0, y0}, {x1, y1}}}

      {:ok,
       %{
         id: :mark,
         pos: pos,
         vel: {0.0, 0.0},
         group: :mark,
         perception: 0.0,
         max_speed: @fastest,
         hibernate: false,
         rules: [],
         state: state
       }}
    end

    @impl true
    def handle_decide(
          %{dt: dt},
          %{pos: {x, y}, state: %{clock: clock, last: last, bounds: {{x0, y0}, {x1, y1}}} = state} = boid
        ) do
      out = x < x0 or x > x1 or y < y0 or y > y1

      boid =
        if clock + dt - last > @still or out,
          do: :boids_boid.update(boid, %{pos: {min(max(x, x0), x1), min(max(y, y0), y1)}, vel: {0.0, 0.0}}),
          else: boid

      {:ok, %{boid | state: %{state | clock: clock + dt}}}
    end

    @impl true
    def handle_cast({:aim, point, away}, %{vel: vel, state: %{clock: clock, last: last, point: before} = state} = boid) do
      time = clock - last

      vel =
        cond do
          away ->
            {0.0, 0.0}

          time > 0.3 or time <= 0 ->
            {0.0, 0.0}

          true ->
            :boids_vec.limit(
              :boids_vec.lerp(vel, :boids_vec.scale(:boids_vec.sub(point, before), 1 / time), @part),
              @fastest
            )
        end

      {:noreply, %{:boids_boid.update(boid, %{pos: point, vel: vel}) | state: %{state | last: clock, point: point}}}
    end
  end

  defmodule Mark do
    @moduledoc "A target that moves: it follows a loop around the row, until the demo ends."
    @behaviour :gen_boid

    @impl true
    def init(%{path: path, pos: pos, vel: vel}) do
      {:ok,
       %{
         id: :mark,
         pos: pos,
         vel: vel,
         group: :mark,
         perception: 0.0,
         max_speed: 5.0,
         min_speed: 4.0,
         max_force: 30.0,
         hibernate: false,
         rules: [{:follow, 2.0, %{path: path, loop: true, ahead: 2.0, predict: 0.2}}]
       }}
    end
  end
end
