defmodule BoidsExamples.RulesTest do
  # The table of the rules on the home page: each row acts out its rule
  # (BoidsExamples.Scenes.Rules). A test starts the scene of the words
  # with the rows of the table of the README, plays the demo of one row,
  # and measures what its rule does. The scenes start with
  # Words.start/1, and not in the limit of the scenes of the site.
  use ExUnit.Case, async: true
  alias BoidsExamples.Scenes.{Rules, Words}

  @readme Path.expand("../../README.md", __DIR__)
  @external_resource @readme

  # The rows of the table "The rules" of the README: the names of the
  # rules in the first cell (`name`), and the words of each cell.
  @table (
           [_, text] = String.split(File.read!(@readme), "## The rules\n", parts: 2)

           text
           |> String.split("\n")
           |> Enum.drop_while(&(not String.starts_with?(&1, "|---")))
           |> Enum.drop(1)
           |> Enum.take_while(&String.starts_with?(&1, "|"))
           |> Enum.map(fn line ->
             [_, first, second | _] = String.split(line, "|")
             names = for [_, name] <- Regex.scan(~r/`([a-z_]+)`/, first), do: name
             {names, String.split(first), String.split(second)}
           end)
         )

  # A page with the table, as the page sends it: a title, then the rows,
  # with the size of the words of a computer (one line for each row, 1280
  # pixels wide) or of a phone (390 pixels: the text of a row wraps). The
  # page sends the names of the rules of a row, and the words of its
  # description: the words of the first cell stay still.
  defp page(options \\ []) do
    phone = Keyword.get(options, :phone, false)
    {left, second, right} = if phone, do: {2.0, 15.25, 46.75}, else: {12.0, 34.4, 114.5}

    {words, rules, _top} =
      @table
      |> Enum.with_index()
      |> Enum.reduce({[[20.0, 6.0, 12.0, 4.0, 0, "title", 0]], [], 10.0}, fn {{names, _first, rest}, row},
                                                                             {words, rules, top} ->
        group = 10 + row
        word = fn x, y, w -> [x + w / 2, y, w, 2.6, group, "rule", 1] end
        y = top + 2.05

        {line, {_x, last}} =
          Enum.map_reduce(rest, {second, y}, fn text, {x, y} ->
            w = String.length(text) * 0.85
            {x, y} = if x + w > right, do: {second, y + 2.75}, else: {x, y}
            {word.(x, y, w), {x + w + 0.55, y}}
          end)

        bottom = last + 2.05
        {words ++ line, rules ++ [[group, names, [left, top, right, bottom]]], bottom}
      end)

    Map.merge(
      %{"box" => [if(phone, do: 48.75, else: 140), 200], "words" => words, "sections" => [0, 1], "view" => [0, 200]},
      %{"hawk" => false, "rules" => rules}
    )
    |> Map.merge(Map.new(Keyword.get(options, :more, [])))
  end

  # Start the scene of the words. Its world stops at the end of the test.
  defp start(definition \\ page()) do
    {:ok, scene} = Words.start(definition)
    on_exit(fn -> :boids.stop_world(scene.space) end)
    scene
  end

  defp row(scene, demo), do: Enum.find(scene.rows, &(&1.demo == demo))

  # Play the demo of a row: the words with a boid each 50 ms, for the
  # seconds of the act. Each sample is {SECONDS, %{INDEX => {POS, VEL}},
  # MARK}, with the position of the target that moves (or nil). The
  # result has the row with what the page draws (`data`), and the grid
  # and the field of the demo.
  defp play(demo, definition \\ page()), do: sample(start(definition), demo)

  # Three plays of a demo at one time: the words start with random
  # directions, and one play can be an unusual one.
  defp plays(demo) do
    scenes = for _ <- 1..3, do: start(page())
    Task.await_many(for(scene <- scenes, do: Task.async(fn -> sample(scene, demo) end)), 30_000)
  end

  defp sample(scene, demo) do
    row = row(scene, demo)
    :ok = Words.input(scene, %{"demo" => row.group})
    start = System.monotonic_time(:millisecond)
    true = within(500, fn -> data(scene) != :null end)

    facts =
      for name <- [:grid, :field],
          {:ok, fact} <- [apply(:boids, name, [scene.space, :demo])],
          into: %{},
          do: {name, fact}

    row = Map.merge(row, Map.merge(facts, %{data: data(scene), obstacles: :boids.obstacles(scene.space)}))

    samples =
      for _ <- 1..trunc(row.act * 20 - 1) do
        Process.sleep(50)
        rows = :boids.snapshot(scene.space)
        words = for %{id: {:demo, index}, pos: pos, vel: vel} <- rows, into: %{}, do: {index, {pos, vel}}
        mark = Enum.find_value(rows, fn row -> if row.id == :mark, do: row.pos end)
        {(System.monotonic_time(:millisecond) - start) / 1000, words, mark}
      end

    {scene, row, samples}
  end

  # The sample nearest to a time of the demo.
  defp at(samples, seconds), do: Enum.min_by(samples, fn {time, _words, _mark} -> abs(time - seconds) end)

  defp positions({_time, words, _mark}), do: for({_index, {pos, _vel}} <- words, do: pos)
  defp speeds({_time, words, _mark}), do: for({_index, {_pos, vel}} <- words, do: :boids_vec.norm(vel))

  defp mean([]), do: 0.0
  defp mean(list), do: Enum.sum(list) / length(list)

  defp centroid(points) do
    {xs, ys} = Enum.unzip(points)
    {mean(xs), mean(ys)}
  end

  # The mean distance of the words to a point.
  defp spread(sample, point \\ nil) do
    points = positions(sample)
    at = point || centroid(points)
    mean(for p <- points, do: :boids_vec.dist(p, at))
  end

  # The mean of the distances of each word to its nearest word.
  defp nearest(sample) do
    points = positions(sample)

    mean(
      for {p, i} <- Enum.with_index(points) do
        Enum.min(for {q, j} <- Enum.with_index(points), i != j, do: :boids_vec.dist(p, q))
      end
    )
  end

  # The length of the mean of the directions: 1 when all the words go in
  # one direction.
  defp order({_time, words, _mark}) do
    units = for {_index, {_pos, vel}} <- words, :boids_vec.norm(vel) > 0.01, do: :boids_vec.normalize(vel)
    :boids_vec.norm(Enum.reduce(units, {0.0, 0.0}, &:boids_vec.add/2)) / length(units)
  end

  # The distance from a point to a closed path.
  defp to_path(point, path) do
    path
    |> Enum.zip(tl(path) ++ [hd(path)])
    |> Enum.map(fn {a, b} ->
      ab = :boids_vec.sub(b, a)
      t = max(0.0, min(1.0, :boids_vec.dot(:boids_vec.sub(point, a), ab) / max(:boids_vec.norm2(ab), 1.0e-9)))
      :boids_vec.dist(point, :boids_vec.add(a, :boids_vec.scale(ab, t)))
    end)
    |> Enum.min()
  end

  defp data(scene) do
    {:ok, %{data: data}} = :boids.lookup(scene.space, :demo)
    data
  end

  describe "the table of the README" do
    test "each row of the table of the rules has a demo, of 20 words at most" do
      assert length(@table) == 16

      for {names, _first, rest} <- @table do
        assert Rules.demo(names) != nil, "no demo for #{inspect(names)}"
        assert length(rest) <= Rules.most_words()
      end

      scene = start()
      assert length(scene.rows) == 16
      assert scene.reserve <= Rules.most_words()
    end

    test "the home page has the table of the rules, with no part that scrolls" do
      home = BoidsExamples.Docs.html(:home)
      assert [table] = Regex.run(~r/<table data-flock="rules">.*?<\/table>/s, home)
      refute home =~ ~s(<div class="wide"><table data-flock="rules">)
      assert length(Regex.scan(~r/<tr>/, table)) == length(@table) + 1
      # The cells of the table have no kind of their own.
      refute table =~ ~r/<t[dh][^>]* data-flock/
      # The blocks of code stay still too: the page sends no word of code.
      assert home =~ "<pre><code"
      refute home =~ ~s(data-flock="code")
    end
  end

  describe "each rule" do
    test "separation: the words move apart" do
      {_scene, _row, samples} = play(:separation)
      before = nearest(at(samples, 0.05))
      later = nearest(at(samples, 3.0))
      assert later > 1.3 * before, "the nearest word: #{before} then #{later}"
    end

    test "alignment: the words start in different directions, and turn to one direction" do
      {_scene, _row, samples} = play(:alignment)
      assert order(at(samples, 0.05)) < 0.4
      assert order(at(samples, 2.5)) > 0.95
      assert order(at(samples, 3.0)) > 0.95
    end

    test "cohesion: the words come together to their center" do
      plays = plays(:cohesion)
      [before, later] = for time <- [0.05, 3.0], do: mean(for {_, _, samples} <- plays, do: spread(at(samples, time)))
      assert later < 0.4 * before, "the distance to the center: #{before} then #{later}"
    end

    test "seek, flee: the words go to the target, then away from it" do
      {_scene, row, samples} = play(:seek)
      target = List.to_tuple(row.data.target)
      assert target == {(elem(row.rect, 0) + elem(row.rect, 2)) / 2, (elem(row.rect, 1) + elem(row.rect, 3)) / 2}
      start = spread(at(samples, 0.05), target)
      near = spread(at(samples, 1.55), target)
      later = spread(at(samples, 3.1), target)
      assert near < 0.5 * start, "seek: #{start} then #{near}"
      assert later > 2 * near, "flee: #{near} then #{later}"
    end

    test "arrive: the words go to the target, slow down, and stop at it" do
      {_scene, row, samples} = play(:arrive)
      target = List.to_tuple(row.data.target)
      last = at(samples, 3.1)
      assert Enum.max(for {_t, _w, _m} = sample <- samples, do: Enum.max(speeds(sample))) > 10
      assert Enum.all?(positions(last), &(:boids_vec.dist(&1, target) < 1.0))
      assert Enum.all?(speeds(last), &(&1 < 1.5))
    end

    test "pursue, evade: a target moves, and the words go to it, then away from it" do
      {_scene, _row, samples} = play(:pursue)
      distance = fn {_t, _w, mark} = sample -> spread(sample, mark) end
      marks = for {time, _w, mark} <- samples, time < 3.1, do: mark
      assert Enum.all?(marks)
      # The target moves.
      assert :boids_vec.dist(hd(marks), List.last(marks)) > 5
      start = distance.(at(samples, 0.05))
      near = distance.(at(samples, 1.75))
      later = distance.(at(samples, 3.1))
      assert near < 0.6 * start, "pursue: #{start} then #{near}"
      assert later > 1.5 * near, "evade: #{near} then #{later}"
    end

    test "wander: the words move, in directions that change slowly" do
      {_scene, row, samples} = play(:wander)
      places = Map.new(row.words, &{&1.index, &1.place})
      {_t, last, _m} = at(samples, 3.1)
      assert Enum.all?(last, fn {index, {pos, _vel}} -> :boids_vec.dist(pos, places[index]) > 1 end)

      # Each direction changes, but slowly: by less than 10 degrees in 50 ms
      # on average.
      turns =
        for {index, _} <- last do
          angles = for {_t, words, _m} <- samples, do: BoidsExamples.Scene.angle(elem(words[index], 1))
          steps = for {a, b} <- Enum.zip(angles, tl(angles)), do: abs(:math.atan2(:math.sin(b - a), :math.cos(b - a)))
          {mean(steps), Enum.sum(steps)}
        end

      assert Enum.all?(turns, fn {step, _all} -> step < 10 * :math.pi() / 180 end), inspect(turns)
      assert Enum.all?(turns, fn {_step, all} -> all > 0.5 end), inspect(turns)
    end

    test "avoid: the words go around the obstacle on their way, and never into it" do
      {_scene, row, samples} = play(:avoid)
      [ox, oy, radius] = row.data.obstacle
      assert [%{pos: {^ox, ^oy}, radius: ^radius}] = row.obstacles
      start = positions(at(samples, 0.05))
      # The words go to the right, and start before the obstacle.
      assert Enum.all?(start, fn {x, _y} -> x < ox end)
      inside = for {_t, _w, _m} = sample <- samples, p <- positions(sample), do: :boids_vec.dist(p, {ox, oy})
      assert Enum.min(inside) > radius
      # Some words go past the obstacle.
      assert Enum.count(positions(at(samples, 3.1)), fn {x, _y} -> x > ox + radius end) >= 2
    end

    test "contain: the words move fast, and each word stays in the box" do
      definition = page()
      {_scene, row, samples} = play(:contain, definition)
      [x0, y0, x1, y1] = row.data.box
      assert {x0, y0, x1, y1} == row.stage
      sizes = for [_x, _y, w, h | _] <- definition["words"], do: {w, h}

      for {_t, words, _m} <- samples, {index, {{x, y}, _vel}} <- words do
        {w, h} = Enum.at(sizes, index)
        assert x - w / 2 >= x0 - 0.25 and x + w / 2 <= x1 + 0.25 and y - h / 2 >= y0 - 0.25 and y + h / 2 <= y1 + 0.25
      end

      assert mean(for {_t, _w, _m} = sample <- samples, do: mean(speeds(sample))) > 7
    end

    test "follow: the words come to the path, and move along it" do
      {_scene, row, samples} = play(:follow)
      path = for [x, y] <- row.data.path, do: {x, y}

      for time <- [1.5, 2.0, 2.5, 3.1] do
        distances = for p <- positions(at(samples, time)), do: to_path(p, path)
        assert mean(distances) < 1.0 and Enum.max(distances) < 2.0, inspect(distances)
      end

      # Along the path, not across it: the words move. The samples are
      # at times of the clock, so a slow computer makes fewer steps
      # before each one; the best sample after 2 s counts.
      moving = for {time, _w, _m} = sample <- samples, time >= 2.0, do: mean(speeds(sample))
      assert Enum.max(moving) > 4, inspect(moving)
    end

    test "cruise: the words start with different speeds, and keep one speed" do
      {_scene, _row, samples} = play(:cruise)
      start = speeds(at(samples, 0.05))
      assert Enum.max(start) - Enum.min(start) > 3

      later =
        for {time, _w, _m} = sample <- samples,
            time > 1.5 and time < 3.05,
            speed <- speeds(sample),
            do: abs(speed - 6.0)

      assert Enum.count(later, &(&1 < 0.3)) > 0.9 * length(later)
      assert Enum.max(later) < 1.0
    end

    test "leader: the first word of the description leads, and the other words stay behind it" do
      {_scene, row, samples} = play(:leader)
      [%{index: first} | _] = row.words

      behind =
        for time <- [3.0, 3.5, 3.9] do
          {_t, words, _m} = at(samples, time)
          {lead, vel} = words[first]
          heading = :boids_vec.normalize(vel)
          others = for {index, {pos, _vel}} <- words, index != first, do: :boids_vec.sub(pos, lead)
          Enum.count(others, &(:boids_vec.dot(&1, heading) < 0)) / length(others)
        end

      assert mean(behind) > 0.85, inspect(behind)
      # The followers come near the leader.
      {_t, words, _m} = at(samples, 3.9)
      {lead, _vel} = words[first]
      assert mean(for {index, {pos, _vel}} <- words, index != first, do: :boids_vec.dist(pos, lead)) < 8
    end

    test "dodge: the words go in two directions, and around each other" do
      {_scene, row, samples} = play(:dodge)
      indexes = for %{index: index} <- row.words, do: index

      gaps =
        for {_t, words, _m} <- samples, {a, i} <- Enum.with_index(indexes), b <- Enum.drop(indexes, i + 1) do
          :boids_vec.dist(elem(words[a], 0), elem(words[b], 0))
        end

      assert Enum.min(gaps) > 1.0
      # Words that came from the two sides passed each other.
      {_t, start, _m} = at(samples, 0.05)
      {_t, last, _m} = at(samples, 3.1)

      crossed =
        for {a, i} <- Enum.with_index(indexes),
            b <- Enum.drop(indexes, i + 1),
            elem(elem(start[a], 0), 0) < elem(elem(start[b], 0), 0) !=
              elem(elem(last[a], 0), 0) < elem(elem(last[b], 0), 0),
            do: {a, b}

      assert length(crossed) >= 3
    end

    test "flow: the words go to the goal around the wall, in the direction of the field" do
      {_scene, %{grid: grid, field: field} = row, samples} = play(:flow)
      %{goal: [gx, gy], walls: [[wx0, _wy0, wx1, wy1]]} = row.data

      # No word goes into the wall.
      for {_t, _w, _m} = sample <- Enum.take(samples, 60),
          p <- positions(sample),
          do: assert(:boids_grid.walkable(grid, p))

      # The words come near the goal: the cost of their way to it decreases.
      distance = fn sample -> mean(for p <- positions(sample), do: :boids_field.distance(field, p)) end
      assert distance.(at(samples, 3.1)) < 0.4 * distance.(at(samples, 0.05))
      assert spread(at(samples, 3.1), {gx, gy}) < 0.4 * spread(at(samples, 0.05), {gx, gy})

      # The words before the wall go below it, and past it.
      {_t, start, _m} = at(samples, 0.05)
      before = for {index, {{x, _y}, _vel}} <- start, x < wx0, do: index
      assert before != []
      went = for {_t, words, _m} <- samples, index <- before, {x, y} = elem(words[index], 0), x > wx0 and x < wx1, do: y
      assert went != [] and Enum.all?(went, &(&1 > wy1))
      {_t, last, _m} = at(samples, 3.1)
      assert Enum.any?(before, fn index -> elem(elem(last[index], 0), 0) > wx1 end)
    end

    test "walls: the words move in the grid, and turn away from its walls" do
      {_scene, %{grid: grid}, samples} = play(:walls)
      near = fn p -> Enum.min([2.0 | for(w <- :boids_grid.walls(grid, p, 2.0), do: :boids_vec.dist(p, w))]) end
      distances = for {_t, _w, _m} = sample <- Enum.take(samples, 60), p <- positions(sample), do: near.(p)

      assert Enum.all?(
               for {_t, _w, _m} = sample <- Enum.take(samples, 60),
                   p <- positions(sample),
                   do: :boids_grid.walkable(grid, p)
             )

      # The words turn before they touch a wall.
      assert Enum.min(distances) > 0.1
      assert mean(for {_t, _w, _m} = sample <- samples, do: mean(speeds(sample))) > 5
    end

    test "a function of yours: the function makes a wave of the words" do
      {_scene, row, samples} = play(:own)
      places = Map.new(row.words, &{&1.index, &1.place})

      for %{index: index} <- row.words do
        heights = for {_t, words, _m} <- samples, do: elem(elem(words[index], 0), 1) - elem(places[index], 1)
        assert Enum.max(heights) - Enum.min(heights) > 3.0
      end

      # The words make the wave of the function: at each time, all the
      # words are near one wave. Each boid has its own clock, so the wave
      # is at a time near the time of the test.
      for time <- [1.0, 1.5, 2.0, 2.5, 3.0] do
        {t, words, _m} = at(samples, time)

        far =
          for shift <- -6..6 do
            Enum.max(
              for {index, {{_x, y}, _vel}} <- words do
                {x, py} = places[index]
                abs(y - (py - 2.0 * :math.sin(2 * :math.pi() * ((t + shift * 0.02) / 1.4 - x / 18.0))))
              end
            )
          end

        assert Enum.min(far) < 0.4, inspect(far)
      end
    end
  end

  describe "the turns of the rows" do
    test "with no tap, the rows on the screen take turns, one at a time" do
      definition = page()
      [_group, _names, [_, _top, _, bottom]] = Enum.at(definition["rules"], 1)
      # The first two rows are on the screen.
      scene = start(Map.put(definition, "view", [0, bottom + 0.5]))
      [first, second | _] = scene.rows

      seen =
        for _ <- 1..320, reduce: [] do
          seen ->
            Process.sleep(50)
            rows = :boids.snapshot(scene.space)

            playing =
              for %{id: {:demo, index}} <- rows,
                  row <- scene.rows,
                  Enum.any?(row.words, &(&1.index == index)),
                  uniq: true,
                  do: row.group

            assert length(playing) <= 1
            if playing != [] and playing != Enum.take(seen, 1), do: playing ++ seen, else: seen
        end

      assert Enum.reverse(seen) |> Enum.take(3) == [first.group, second.group, first.group]
    end

    test "a tap on a row starts its demo at once, and stops the demo of another row" do
      scene = start()
      five = Enum.at(scene.rows, 5)
      eight = Enum.at(scene.rows, 8)
      :ok = Words.input(scene, %{"demo" => five.group})
      assert within(500, fn -> data(scene) != :null and data(scene).row == five.group end)
      assert Enum.all?(five.words, &match?({:ok, _}, :boids.lookup(scene.space, {:demo, &1.index})))

      :ok = Words.input(scene, %{"demo" => eight.group})
      assert within(500, fn -> data(scene).row == eight.group end)
      assert Enum.all?(five.words, &(:boids.lookup(scene.space, {:demo, &1.index}) == :error))
      assert Enum.all?(eight.words, &match?({:ok, _}, :boids.lookup(scene.space, {:demo, &1.index})))
      # A group with no row does nothing.
      :ok = Words.input(scene, %{"demo" => 9999})
      assert data(scene).row == eight.group
    end

    test "after its demo, the words of a row are at their places, and have no boid" do
      scene = start(Map.put(page(), "view", [0, 1]))
      row = Enum.at(scene.rows, 2)
      :ok = Words.input(scene, %{"demo" => row.group})
      last = fn -> for %{id: {:demo, index}, pos: pos} <- :boids.snapshot(scene.space), into: %{}, do: {index, pos} end
      Process.sleep(trunc(row.act * 1000))
      assert map_size(last.()) == length(row.words)

      # Each word stops when it is at its place.
      positions =
        Enum.reduce_while(1..100, %{}, fn _, seen ->
          Process.sleep(50)
          now = last.()
          if now == %{}, do: {:halt, seen}, else: {:cont, Map.merge(seen, now)}
        end)

      assert last.() == %{}
      for %{index: index, place: place} <- row.words, do: assert(:boids_vec.dist(positions[index], place) < 0.25)
      assert within(1000, fn -> data(scene) == :null end)
      assert :boids.obstacles(scene.space) == []
    end

    test "a demo whose row goes out of the screen stops, and the rows rest" do
      scene = start()
      row = Enum.at(scene.rows, 0)
      :ok = Words.input(scene, %{"demo" => row.group})
      assert within(500, fn -> data(scene) != :null end)
      :ok = Words.input(scene, %{"sections" => [0], "view" => [150, 200]})
      assert within(500, fn -> data(scene) == :null end)
      assert Enum.all?(row.words, &(:boids.lookup(scene.space, {:demo, &1.index}) == :error))
      Process.sleep(2000)
      assert data(scene) == :null
    end
  end

  describe "the limits" do
    test "the words of a demo count in the limit of the boids of the words" do
      # 300 sections of one word of prose, below the table.
      prose =
        for section <- 2..301,
            do: [5 + rem(section, 20) * 6, 110 + div(section, 20) * 3, 5, 2, 200 + section, "prose", section]

      definition =
        page() |> Map.update!("words", &(&1 ++ prose)) |> Map.merge(%{"box" => [140, 210], "view" => [0, 210]})

      scene = start(Map.put(definition, "sections", Enum.to_list(0..301)))
      count = fn -> length(for %{id: {kind, _}} <- :boids.snapshot(scene.space), kind in [:word, :demo], do: kind) end
      # Near the table, the sections get the boids of the largest row less.
      assert count.() == Words.most() - scene.reserve
      flow = Enum.find(scene.rows, &(length(&1.words) == scene.reserve))
      :ok = Words.input(scene, %{"demo" => flow.group})
      assert within(500, fn -> count.() == Words.most() end)

      # With the table far from the screen, the sections get all the boids.
      :ok = Words.input(scene, %{"sections" => Enum.to_list(2..301), "view" => [150, 210]})
      assert within(1000, fn -> count.() == Words.most() and data(scene) == :null end)
    end

    test "on a phone, the words of each demo stay in the stage of their row" do
      definition = page(phone: true)
      scene = start(definition)
      sizes = for [_x, _y, w, h | _] <- definition["words"], do: {w, h}

      for row <- scene.rows, row.demo in [:separation, :contain, :seek, :leader, :dodge, :own] do
        :ok = Words.input(scene, %{"demo" => row.group})
        {x0, y0, x1, y1} = row.stage

        for _ <- 1..40 do
          Process.sleep(50)

          for %{id: {:demo, index}, pos: {x, y}} <- :boids.snapshot(scene.space),
              Enum.any?(row.words, &(&1.index == index)) do
            {w, h} = Enum.at(sizes, index)
            assert x - w / 2 >= x0 - 0.5 and x + w / 2 <= x1 + 0.5, "#{row.demo}: x #{x}"
            assert y - h / 2 >= y0 - 0.5 and y + h / 2 <= y1 + 0.5, "#{row.demo}: y #{y}"
          end
        end
      end
    end

    test "a bad table of the rules gets a text for the visitor" do
      bad = fn rules ->
        {:error, text} = Words.start(Map.put(page(), "rules", rules))
        text
      end

      assert bad.("all") =~ "The rules are a list"
      assert bad.(List.duplicate([10, [], [1, 1, 2, 2]], Rules.most_rows() + 1)) =~ "rows at most"
      assert bad.([[10, ["seek"]]]) =~ "A row of the rules is"
      assert bad.([[-1, ["seek"], [1, 1, 2, 2]]]) =~ "A group is a number"
      assert bad.([[10, ["seek", "flee", "a", "b", "c"], [1, 1, 2, 2]]]) =~ "4 names at most"
      assert bad.([[10, [String.duplicate("x", 41)], [1, 1, 2, 2]]]) =~ "40 bytes"
      assert bad.([[10, ["seek"], [1, 1, 500, 2]]]) =~ "rectangle of a row"
      assert bad.([[10, ["seek"], [3, 1, 2, 2]]]) =~ "rectangle of a row"
      # A row with no demo, or with no words, plays nothing.
      {:ok, scene} = Words.start(Map.put(page(), "rules", [[10, ["fly"], [1, 1, 2, 2]], [99, ["seek"], [1, 1, 2, 2]]]))
      assert scene.rows == []
      assert :boids.whereis(scene.space, :demo) == :undefined
      :boids.stop_world(scene.space)
    end
  end

  describe "the pointer as the target" do
    # The positions and the velocities of the words of a row with a boid.
    defp row_words(scene, row) do
      ids = MapSet.new(for %{index: index} <- row.words, do: {:demo, index})
      for %{id: id, pos: pos, vel: vel} <- :boids.snapshot(scene.space), MapSet.member?(ids, id), do: {pos, vel}
    end

    defp mean_to(scene, row, point), do: mean(for {pos, _vel} <- row_words(scene, row), do: :boids_vec.dist(pos, point))

    defp aim(scene, row, {x, y}, away \\ false), do: Words.input(scene, %{"aim" => [row.group, x, y], "away" => away})

    # Keep the pointer at a point for some time: the page sends it again.
    defp hold(scene, row, point, ms) do
      for _ <- 1..div(ms, 250) do
        :ok = aim(scene, row, point)
        Process.sleep(250)
      end
    end

    # A point of the stage of the row, far from the center of its text.
    defp corner(%{stage: {x0, y0, _x1, y1}, rect: {rx0, _, rx1, _}}),
      do: {max(x0 + 4, rx0 + 0.1 * (rx1 - rx0)), (y0 + y1) / 2 + 1}

    test "seek: the words go to an aim that is not the center of the row, and a click makes them flee from it" do
      scene = start(Map.put(page(), "view", [190, 200]))
      row = row(scene, :seek)
      point = corner(row)
      {cx, _} = center = {(elem(row.rect, 0) + elem(row.rect, 2)) / 2, (elem(row.rect, 1) + elem(row.rect, 3)) / 2}
      assert :boids_vec.dist(point, center) > 10 and elem(point, 0) < cx
      :ok = aim(scene, row, point)
      assert within(500, fn -> match?({:ok, %{pos: ^point}}, :boids.lookup(scene.space, :mark)) end)
      Process.sleep(100)
      start = mean_to(scene, row, point)
      hold(scene, row, point, 2500)
      near = mean_to(scene, row, point)
      assert near < 0.4 * start, "seek: #{start} then #{near}"
      assert data(scene).aim and data(scene).row == row.group

      :ok = aim(scene, row, point, true)
      Process.sleep(1700)
      later = mean_to(scene, row, point)
      assert later > 2 * near, "flee: #{near} then #{later}"
    end

    test "arrive: the words end at the aim with a small speed" do
      scene = start(Map.put(page(), "view", [190, 200]))
      row = row(scene, :arrive)
      point = corner(row)
      hold(scene, row, point, 4500)
      words = row_words(scene, row)
      assert Enum.all?(words, fn {pos, _vel} -> :boids_vec.dist(pos, point) < 1.0 end)
      assert Enum.all?(words, fn {_pos, vel} -> :boids_vec.norm(vel) < 1.5 end)
    end

    test "pursue: the words come to an aim that moves, nearer than to its old place; a click makes them evade it" do
      scene = start(Map.put(page(), "view", [190, 200]))
      row = row(scene, :pursue)
      {x0, y} = first = corner(row)
      # The pointer moves along the row at 6 units a second, a point each 50 ms.
      last =
        Enum.reduce(1..40, first, fn step, _ ->
          point = {x0 + step * 0.3, y}
          :ok = aim(scene, row, point)
          Process.sleep(50)
          point
        end)

      # The target has the velocity of the pointer.
      {:ok, %{vel: {vx, _vy}}} = :boids.lookup(scene.space, :mark)
      assert vx > 3 and vx < 9
      near = mean_to(scene, row, last)
      assert near < 0.6 * mean_to(scene, row, first), "pursue: the words are nearer to the aim than to its old place"

      :ok = aim(scene, row, last, true)
      Process.sleep(1700)
      assert mean_to(scene, row, last) > 1.5 * near, "evade"
    end

    test "avoid: the words move along the row, and stay out of the obstacle at the aim" do
      scene = start(Map.put(page(), "view", [190, 200]))
      row = row(scene, :avoid)
      %{place: {_, lane}} = hd(row.words)
      {_x0, _y0, x1, _y1} = row.rect
      point = {x1 + 3, lane}
      :ok = aim(scene, row, point)
      assert within(500, fn -> match?([%{pos: ^point, radius: 1.5}], :boids.obstacles(scene.space)) end)

      gaps =
        for _ <- 1..30 do
          :ok = aim(scene, row, point)
          Process.sleep(100)
          for {pos, _vel} <- row_words(scene, row), do: :boids_vec.dist(pos, point)
        end

      assert Enum.min(List.flatten(gaps)) > 1.5
      # The words move along the row: some go past the obstacle.
      assert Enum.count(row_words(scene, row), fn {{x, _}, _} -> x > elem(point, 0) + 1.5 end) >= 2 or
               Enum.any?(List.flatten(gaps), &(&1 > 10))
    end

    test "a new aim moves the target, and the obstacle of avoid" do
      scene = start(Map.put(page(), "view", [190, 200]))
      row = row(scene, :avoid)
      {x, y} = corner(row)
      :ok = aim(scene, row, {x, y})
      assert within(500, fn -> match?([%{pos: {^x, ^y}}], :boids.obstacles(scene.space)) end)
      :ok = aim(scene, row, {x + 20, y})
      assert within(500, fn -> match?([%{pos: {px, ^y}}] when px == x + 20, :boids.obstacles(scene.space)) end)
      # The target is a boid that flies to the point.
      near = fn -> match?({:ok, %{pos: {px, _}}} when abs(px - x - 20) < 1, :boids.lookup(scene.space, :mark)) end
      assert within(500, near)

      # A point out of the stage of the row goes to its side.
      {_x0, _y0, sx1, _y1} = row.stage
      :ok = aim(scene, row, {sx1 + 10, y})
      assert within(500, fn -> match?({:ok, %{pos: {^sx1, _}}}, :boids.lookup(scene.space, :mark)) end)
    end

    test "aim null ends the demo, and the words go back to their places" do
      scene = start(Map.put(page(), "view", [190, 200]))
      row = row(scene, :seek)
      hold(scene, row, corner(row), 1000)
      assert length(row_words(scene, row)) == length(row.words)
      :ok = Words.input(scene, %{"aim" => :null})
      # The words stay 1 second, then they go back.
      Process.sleep(700)
      assert length(row_words(scene, row)) == length(row.words)
      assert within(5000, fn -> row_words(scene, row) == [] end)
      assert within(1000, fn -> data(scene) == :null end)
      assert :boids.lookup(scene.space, :mark) == :error
    end

    test "a bad aim changes nothing" do
      scene = start(Map.put(page(), "view", [190, 200]))
      seek = row(scene, :seek)
      separation = row(scene, :separation)
      {x, y} = corner(seek)

      for message <- [
            %{"aim" => [seek.group, "x", y]},
            %{"aim" => ["seek", x, y]},
            %{"aim" => [seek.group, x]},
            %{"aim" => [separation.group, x, y]},
            %{"aim" => [9999, x, y]},
            %{"aim" => [seek.group, -1, y]},
            %{"aim" => [seek.group, x, 5000]},
            %{"aim" => [seek.group, x, y], "away" => "yes"},
            %{"aim" => "all"}
          ] do
        :ok = Words.input(scene, message)
      end

      Process.sleep(300)
      assert data(scene) == :null
      assert :boids.lookup(scene.space, :mark) == :error
      assert for(%{id: {:demo, _}} <- :boids.snapshot(scene.space), do: 1) == []
    end

    test "the turns wait while a row has an aim, and continue after" do
      scene = start()
      seek = row(scene, :seek)
      point = corner(seek)

      playing =
        for _ <- 1..24 do
          :ok = aim(scene, seek, point)
          Process.sleep(250)
          data(scene).row
        end

      assert Enum.uniq(playing) == [seek.group]
      :ok = Words.input(scene, %{"aim" => :null})
      # After the way back and a pause, another row plays.
      assert within(8000, fn -> data(scene) != :null and data(scene).row != seek.group end)
    end
  end

  describe "the hawk and the blocks" do
    # A page for the hawk: three lines of prose above a block and three
    # below it, all in the view. The block is a block of code, or the
    # table of the rules (with its rows), on a computer or on a phone.
    defp hawk_page(options) do
      phone = Keyword.get(options, :phone, false)
      {width, right} = if phone, do: {48.75, 46.75}, else: {140, 104.5}
      table = Keyword.get(options, :table, false)
      count = trunc((right - 6) / 7)

      prose =
        for {y, line} <- Enum.with_index([6, 10, 14, 58, 62, 66]),
            column <- 0..(count - 1),
            do: [6 + column * 7, y, 5, 2.6, line, "prose", if(y < 30, do: 0, else: 1)]

      rows =
        if table,
          do: for(row <- 0..5, word <- 0..3, do: [6 + word * 8, 24 + row * 4.4, 6, 2.6, 10 + row, "rule", 2]),
          else: []

      rules =
        if table, do: for(row <- 0..5, do: [10 + row, ["seek"], [2, 22 + row * 4.4, right, 26.4 + row * 4.4]]), else: []

      %{
        "box" => [width, 72],
        "words" => prose ++ rows,
        "sections" => [0, 1, 2],
        "view" => [0, 72],
        "rules" => rules,
        "blocks" => [[2, 20, right, 50]]
      }
    end

    # The hawk in a run of the scene: its position and its mode each 50 ms,
    # and the most words that were away from their places.
    defp fly(definition, seconds) do
      scene = start(definition)
      places = for {[x, y | _], index} <- Enum.with_index(definition["words"]), into: %{}, do: {{:word, index}, {x, y}}

      track =
        for _ <- 1..(seconds * 20) do
          Process.sleep(50)
          rows = :boids.snapshot(scene.space)
          {:ok, %{pos: pos, data: {mode, _heading}}} = :boids.lookup(scene.space, :hawk)

          away =
            Enum.count(rows, fn %{id: id, pos: at} -> match?({:word, _}, id) and :boids_vec.dist(at, places[id]) > 1 end)

          {pos, mode, away}
        end

      {scene, track}
    end

    defp in_rect?({x, y}, [x0, y0, x1, y1]), do: x >= x0 and x <= x1 and y >= y0 and y <= y1

    # The longest time (in samples of 50 ms) that the hawk hunts near the
    # block and moves less than 1.5 units.
    defp stuck(track, [x0, y0, x1, y1]) do
      near = fn {x, y} -> x >= x0 - 7 and x <= x1 + 7 and y >= y0 - 7 and y <= y1 + 7 end
      points = Enum.map(track, fn {pos, mode, _away} -> {pos, mode == :hunts and near.(pos)} end)

      points
      |> Enum.with_index()
      |> Enum.map(fn {{pos, _}, i} ->
        points
        |> Enum.drop(i)
        |> Enum.take_while(fn {at, near} -> near and :boids_vec.dist(at, pos) < 1.5 end)
        |> length()
      end)
      |> Enum.max()
    end

    for {name, options} <- [
          {"a block of code on a computer", []},
          {"a block of code on a phone", [phone: true]},
          {"the table of the rules on a computer", [table: true]},
          {"the table of the rules on a phone", [phone: true, table: true]}
        ] do
      @options options
      test "the hawk hunts, is never in #{name}, and does not stay at its edge" do
        definition = hawk_page(@options)
        [block] = definition["blocks"]
        {_scene, track} = fly(definition, 12)
        assert Enum.all?(track, fn {pos, _mode, _away} -> not in_rect?(pos, block) end)
        # It hunts the words of the other sections.
        assert Enum.any?(track, fn {_pos, mode, _away} -> mode == :hunts end)
        assert Enum.max(for {_pos, _mode, away} <- track, do: away) >= 3
        # It does not stay at the edge of the block: 2.5 seconds at most.
        assert stuck(track, block) <= 50
      end
    end

    test "on a computer, the hawk goes around a block to the other side" do
      definition = hawk_page([])
      scene = start(definition)
      # The view shows only the part above the block, then only the part
      # below it.
      :ok = Words.input(scene, %{"sections" => [0], "view" => [0, 18]})
      assert within(8000, fn -> match?({:ok, %{pos: {_, y}}} when y < 18, :boids.lookup(scene.space, :hawk)) end)
      :ok = Words.input(scene, %{"sections" => [1], "view" => [52, 72]})

      path =
        Enum.reduce_while(1..300, [], fn _, path ->
          Process.sleep(50)
          {:ok, %{pos: {_x, y} = pos}} = :boids.lookup(scene.space, :hawk)
          if y > 53, do: {:halt, [pos | path]}, else: {:cont, [pos | path]}
        end)

      [{_x, y} | _] = path
      assert y > 53, "the hawk is below the block"
      assert Enum.all?(path, &(not in_rect?(&1, hd(definition["blocks"]))))
      # Around the block: through the room at its right side.
      assert Enum.any?(path, fn {x, _y} -> x > 104.5 end)
    end

    test "on a phone, the hawk out of the view goes to the side of the view at once" do
      definition = hawk_page(phone: true)
      scene = start(definition)
      {:ok, %{pos: {_, y0}}} = :boids.lookup(scene.space, :hawk)
      # The view shows only the other side of the block.
      view = if y0 < 20, do: [52, 72], else: [0, 18]
      :ok = Words.input(scene, %{"sections" => [0, 1], "view" => view})

      assert within(1000, fn ->
               {:ok, %{pos: {_, y}}} = :boids.lookup(scene.space, :hawk)
               if y0 < 20, do: y > 50, else: y < 20
             end)
    end

    test "a bad list of blocks gets a text for the visitor" do
      bad = fn blocks ->
        {:error, text} = Words.start(Map.put(hawk_page([]), "blocks", blocks))
        text
      end

      assert bad.("all") =~ "The blocks are a list"
      assert bad.(List.duplicate([1, 1, 2, 2], 201)) =~ "200 at most"
      assert bad.([[1, 1, 2]]) =~ "A block is"
      assert bad.([[1, 1, 2, "x"]]) =~ "A block is"
      assert bad.([[3, 1, 2, 2]]) =~ "A block is"
      assert bad.([[1, 1, 200, 2]]) =~ "in the box"
    end
  end

  describe "the hawk follows the cursor" do
    defp hawk(scene) do
      {:ok, %{pos: pos, data: {mode, _heading}}} = :boids.lookup(scene.space, :hawk)
      {pos, mode}
    end

    defp cursor(scene, {x, y}), do: Words.input(scene, %{"cursor" => [x, y]})

    # The y of the lines of the page on the side of the block where the
    # hawk is.
    defp side(scene), do: if(elem(elem(hawk(scene), 0), 1) < 20, do: 10, else: 62)

    test "the cursor wakes the hawk, and the hawk comes to it" do
      scene = start(hawk_page([]))
      assert {_pos, :rests} = hawk(scene)
      point = {60, side(scene)}

      for _ <- 1..50 do
        :ok = cursor(scene, point)
        Process.sleep(100)
      end

      {pos, mode} = hawk(scene)
      assert mode == :follows
      assert :boids_vec.dist(pos, point) < 2.0
    end

    test "a cursor that moves is followed" do
      scene = start(hawk_page([]))
      y = side(scene)

      for _ <- 1..50 do
        :ok = cursor(scene, {20, y})
        Process.sleep(100)
      end

      # The cursor moves along a line of the page at 8 units a second.
      track =
        for step <- 0..39 do
          point = {20 + step * 0.8, y}
          :ok = cursor(scene, point)
          Process.sleep(100)
          {pos, _mode} = hawk(scene)
          :boids_vec.dist(pos, point)
        end

      assert Enum.max(Enum.take(track, -10)) < 4.0
    end

    test "with no move of the cursor for 3 seconds, the hawk flies on its own again" do
      scene = start(hawk_page([]))
      point = {60, side(scene)}

      for _ <- 1..20 do
        :ok = cursor(scene, point)
        Process.sleep(100)
      end

      assert {_pos, :follows} = hawk(scene)
      Process.sleep(2500)
      assert {_pos, :follows} = hawk(scene)
      assert within(1500, fn -> elem(hawk(scene), 1) != :follows end)
      # It leaves the last point of the cursor.
      assert within(6000, fn -> :boids_vec.dist(elem(hawk(scene), 0), point) > 8 end)
    end

    test "a cursor that leaves the page gives the autopilot at once" do
      scene = start(hawk_page([]))
      :ok = cursor(scene, {60, 10})
      assert within(500, fn -> elem(hawk(scene), 1) == :follows end)
      :ok = Words.input(scene, %{"cursor" => :null})
      assert within(500, fn -> elem(hawk(scene), 1) != :follows end)
    end

    for {name, options} <- [{"on a computer", [table: true]}, {"on a phone", [phone: true, table: true]}] do
      @options options
      test "a cursor in the table of the rules does not take the hawk into the table, #{name}" do
        definition = hawk_page(@options)
        [[x0, y0, x1, y1] = block] = definition["blocks"]
        scene = start(definition)

        track =
          for _ <- 1..30 do
            :ok = cursor(scene, {(x0 + x1) / 2, (y0 + y1) / 2})
            Process.sleep(100)
            hawk(scene)
          end

        assert Enum.all?(track, fn {_pos, mode} -> mode != :follows end)

        # A cursor at the edge of the table: the hawk stops out of it.
        track =
          for _ <- 1..30 do
            :ok = cursor(scene, {(x0 + x1) / 2, y0 - 1})
            Process.sleep(100)
            hawk(scene)
          end

        assert Enum.all?(track, fn {pos, _mode} -> not in_rect?(pos, block) end)
      end
    end

    # A window of 1920 pixels (240 units), with the page (140 units) in its
    # middle: a margin of 50 units at each side of the page.
    defp wide_page do
      definition = hawk_page([])

      %{
        definition
        | "box" => [240, 72],
          "words" => for([x | rest] <- definition["words"], do: [x + 50 | rest]),
          "blocks" => for([x0, y0, x1, y1] <- definition["blocks"], do: [x0 + 50, y0, x1 + 50, y1])
      }
      |> Map.put("page", [50, 190])
    end

    test "a cursor in the margin at the left of the page: the hawk comes to it, and the words stay in the page" do
      scene = start(wide_page())
      y = side(scene)

      # The hawk comes to the cursor in the middle of the page. Then the
      # cursor moves slowly to the left side of the window, and stays there.
      for step <- -80..100 do
        :ok = cursor(scene, {min(max(120 - step * 1.5, 2), 120), y})
        Process.sleep(100)
      end

      {{x, hy}, mode} = hawk(scene)
      assert mode == :follows
      # Half of the hawk is 4 units: it is as near to the side as that.
      assert x < 7 and abs(hy - y) < 3, inspect({x, hy})

      for %{id: {:word, _}, pos: {wx, _}} <- :boids.snapshot(scene.space) do
        assert wx >= 49 and wx <= 191, "a word at x #{wx}, out of the page"
      end
    end

    test "a bad cursor changes nothing" do
      scene = start(hawk_page([]))

      for message <- [["x", 10], [10], [-1, 10], [10, 5000], [200, 10], "all"] do
        :ok = Words.input(scene, %{"cursor" => message})
      end

      Process.sleep(300)
      assert {_pos, :rests} = hawk(scene)
    end

    test "a tap on a phone scares the words near it, and the hawk flies to its point" do
      definition = hawk_page(phone: true)
      scene = start(definition)
      {{_x, y}, :rests} = hawk(scene)
      # A point on the side of the block where the hawk is.
      point = if y < 20, do: {24, 10}, else: {24, 62}
      :ok = Words.input(scene, %{"scare" => Tuple.to_list(point)})
      assert within(500, fn -> elem(hawk(scene), 1) == :follows end)
      assert within(3000, fn -> :boids_vec.dist(elem(hawk(scene), 0), point) < 2.0 end)
    end
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)
end
