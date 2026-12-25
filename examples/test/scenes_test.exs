defmodule BoidsExamples.ScenesTest do
  # The scenes of the site: each one starts, gives moments, and stops.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene

  # Each test starts with no scene, and its scenes stop before the next test.
  setup do
    assert no_scenes()
    on_exit(&no_scenes/0)
  end

  # Start a scene in a process of its own. The scene stops with that process.
  defp scene(module, definition) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(module, definition)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, result}, 5000
    {pid, result}
  end

  defp moments(scene, count) do
    for number <- 1..count do
      Process.sleep(Scene.tick())
      moment = Scene.frame(scene, number)
      assert rem(length(moment.b), 6) == 0
      assert Enum.all?(moment.b, &is_number/1)
      # The page gets JSON.
      assert is_binary(IO.iodata_to_binary(:json.encode(moment)))
      moment
    end
  end

  describe "the words of the home page" do
    alias BoidsExamples.Scenes.Words

    # 0.5 pixel of the page, in units of the world (8 pixels).
    @exact 0.0625

    # A page as the page sends it: for each word its center, its size,
    # its group, its kind and its section. Section 0 is a title, 1 is
    # prose (two sentences), 2 is a note (a title of 3 words, and its
    # text), and 3 is prose (two sentences).
    defp home_page(options \\ %{}) do
      words =
        for(column <- 0..3, do: [10 + column * 12, 5, 10, 4, 0, "title", 0]) ++
          for(line <- 0..1, column <- 0..5, do: [8 + column * 10, 14 + line * 5, 8, 3, 1 + line, "prose", 1]) ++
          for(column <- 0..2, do: [8 + column * 8, 30, 7, 3, 3, "note", 2]) ++
          for(line <- 0..1, column <- 0..3, do: [8 + column * 10, 35 + line * 4, 8, 3, 3, "note", 2]) ++
          for(line <- 0..1, column <- 0..4, do: [8 + column * 9, 52 + line * 4, 7, 3, 4 + line, "prose", 3])

      Map.merge(%{"box" => [130, 80], "words" => words, "sections" => [0, 1, 2, 3], "hawk" => false}, options)
    end

    defp places(definition) do
      for {[x, y | _], index} <- Enum.with_index(definition["words"]), into: %{}, do: {{:word, index}, {x, y}}
    end

    # The indexes of the words of a kind, or of a group.
    defp indexes(definition, test) do
      for {word, index} <- Enum.with_index(definition["words"]), test.(word), do: index
    end

    # The distance of each word with a boid from its place, by its id.
    defp away(space, places) do
      for %{id: {:word, _} = id, pos: pos} <- :boids.snapshot(space),
          into: %{},
          do: {id, :boids_vec.dist(pos, places[id])}
    end

    defp at_home?(space, places), do: Enum.all?(Map.values(away(space, places)), &(&1 <= @exact))

    defp word_boids(space), do: for(%{id: {:word, index}} <- :boids.snapshot(space), do: index)

    # True when the test is true in the time, at most.
    defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

    test "a definition of places starts one boid for each word of its sections, in its group" do
      definition = home_page()
      {_pid, {:ok, %{space: space} = scene}} = scene(Words, definition)
      header = Scene.header(scene)
      assert header.box == [130, 80] and header.most == Words.most()
      assert [%{name: "words"}, %{name: "hawk"}, %{name: "hand"}, %{name: "mark"}] = header.kinds
      assert is_binary(IO.iodata_to_binary(:json.encode(header)))

      rows = :boids.snapshot(space)
      assert length(rows) == length(definition["words"])
      places = places(definition)

      for %{id: {:word, index} = id, pos: pos, group: group} <- rows do
        assert pos == places[id]
        assert group == Enum.at(Enum.at(definition["words"], index), 4)
      end

      # The page gets the index of each word as its size. The words have
      # no relation: each word flies on its own.
      moment = Enum.find(moments(scene, div(1000, Scene.tick()) + 1), &Map.has_key?(&1, :l))
      sizes = for [_number, _x, _y, _angle, 0, size] <- Enum.chunk_every(moment.b, 6), do: size
      assert Enum.sort(sizes) == Enum.to_list(0..(length(definition["words"]) - 1))
      assert moment.l == []
    end

    test "with no danger, each word comes to its place (to 0.5 px or less) in some seconds, and stays" do
      definition = home_page()
      {_pid, {:ok, %{space: space}}} = scene(Words, definition)
      places = places(definition)

      # Each word goes to another point, 5 to 15 units from its place.
      for {id, place} <- places do
        point = :boids_vec.add(place, :boids_vec.scale(:boids_vec.random_unit(2), 5 + :rand.uniform() * 10))
        assert :ok = :boids.update(space, id, %{pos: point})
      end

      assert Enum.all?(Map.values(away(space, places)), &(&1 > 4))
      assert within(12_000, fn -> at_home?(space, places) end)

      # The words stay: the page does not shake.
      for _ <- 1..20 do
        Process.sleep(50)
        assert at_home?(space, places)
      end
    end

    test "a scare moves the words near its point, and not the far words, and they come back" do
      definition = home_page()
      {_pid, {:ok, %{space: space} = scene}} = scene(Words, definition)
      places = places(definition)
      prose = indexes(definition, &(Enum.at(&1, 5) == "prose"))
      # A point between 4 words of prose.
      point = {23, 16.5}
      :ok = Scene.input(scene, %{"scare" => Tuple.to_list(point)})

      near = for index <- prose, :boids_vec.dist(places[{:word, index}], point) < 7, do: {:word, index}
      far = for {id, place} <- places, :boids_vec.dist(place, point) > 20, do: id
      assert length(near) == 4 and length(far) >= 10
      assert within(2000, fn -> Enum.all?(near, &(away(space, places)[&1] > 1)) end)
      assert Enum.all?(far, &(away(space, places)[&1] == 0.0))

      # The hand goes after 1 second, and the words go back to their places.
      assert within(3000, fn -> :boids.whereis(space, :hand) == :undefined end)
      assert within(8000, fn -> at_home?(space, places) end)
    end

    test "the hawk makes the words near it move" do
      definition = home_page(%{"hawk" => true, "view" => [0, 80]})
      {_pid, {:ok, %{space: space} = scene}} = scene(Words, definition)
      places = places(definition)
      assert {:ok, %{data: {:rests, _heading}}} = :boids.lookup(space, :hawk)

      # The hawk rests 2 seconds, then it hunts. A word near a hawk that
      # hunts flies. Alone, this takes about 8.5 seconds; with the other
      # tests, more.
      assert within(20_000, fn ->
               case :boids.lookup(space, :hawk) do
                 {:ok, %{pos: at, data: {:hunts, _heading}}} ->
                   distances = away(space, places)
                   Enum.any?(places, fn {id, place} -> :boids_vec.dist(place, at) < 5 and distances[id] > 1 end)

                 _ ->
                   false
               end
             end)

      assert [_ | _] = for([_, _, _, _, 1, 1] <- Enum.chunk_every(Scene.frame(scene, 1).b, 6), do: :hunts)
    end

    test "a section that comes on the screen starts its boids, and a section that goes out stops them" do
      definition = home_page(%{"sections" => [0, 1]})
      {_pid, {:ok, %{space: space} = scene}} = scene(Words, definition)
      in_section = fn sections -> indexes(definition, &(Enum.at(&1, 6) in sections)) end
      assert Enum.sort(word_boids(space)) == in_section.([0, 1])

      :ok = Scene.input(scene, %{"sections" => [1, 2], "view" => [10, 60]})
      assert Enum.sort(word_boids(space)) == in_section.([1, 2])

      :ok = Scene.input(scene, %{"sections" => [], "view" => [70, 80]})
      assert word_boids(space) == []
    end

    test "the sections nearest to the view get the most boids, and the other sections stay still" do
      most = Words.most()
      # Sections of 100 words: only the first sections that the most
      # boids holds have boids.
      words =
        for section <- 0..3,
            index <- 0..99,
            do: [5 + rem(index, 20) * 6, 5 + section * 20 + div(index, 20) * 3, 5, 2, section, "prose", section]

      definition = %{"box" => [130, 90], "words" => words, "sections" => [3, 0, 1, 2], "hawk" => false}
      {_pid, {:ok, %{space: space} = scene}} = scene(Words, definition)
      count = div(most, 100) * 100
      assert Enum.sort(word_boids(space)) == Enum.to_list(0..(count - 1))
      assert length(word_boids(space)) <= most

      :ok = Scene.input(scene, %{"sections" => [2, 3], "view" => [40, 90]})
      assert length(word_boids(space)) == min(200, count)

      # The sections nearest to the view come first: the view is at the
      # end of the page, so the first sections stay still.
      :ok = Scene.input(scene, %{"sections" => [0, 1, 2, 3], "view" => [60, 90]})
      assert Enum.sort(word_boids(space)) == Enum.to_list((400 - count)..399)
    end

    # A page with the sizes of a computer: a sentence of prose in two
    # lines, and a note (an item of a list) 12 units under it. Each word is
    # 4 units long, with a space of 0.6 units.
    defp text_page do
      line = fn group, kind, section, top ->
        for row <- 0..1, column <- 0..7, do: [22 + column * 4.6, top + row * 2.75, 4.0, 2.6, group, kind, section]
      end

      %{
        "box" => [100, 60],
        "words" => line.(1, "prose", 0, 20) ++ line.(2, "note", 1, 32),
        "sections" => [0, 1],
        "hawk" => false
      }
    end

    # A scare at the middle of a group: each 50 ms for 2 seconds, the words
    # of the group near the scare that move, the length of the mean of
    # their unit headings (1 when they all go one way, near 0 when they
    # scatter), and the mean distance between those words.
    defp scatter(group, point) do
      definition = text_page()
      {_pid, {:ok, %{space: space} = scene}} = scene(Words, definition)
      places = places(definition)

      ids =
        for index <- indexes(definition, &(Enum.at(&1, 4) == group)),
            :boids_vec.dist(places[{:word, index}], point) < 8,
            do: {:word, index}

      spread = fn positions -> mean(for a <- positions, b <- positions, a < b, do: :boids_vec.dist(a, b)) end
      rest = spread.(Enum.map(ids, &places[&1]))
      :ok = Scene.input(scene, %{"scare" => Tuple.to_list(point)})

      samples =
        for _ <- 1..40 do
          Process.sleep(50)
          rows = Map.new(:boids.snapshot(space), &{&1.id, &1})
          moving = for id <- ids, :boids_vec.norm(rows[id].vel) > 1.0, do: :boids_vec.normalize(rows[id].vel)

          heading =
            if moving == [],
              do: 1.0,
              else: :boids_vec.norm(:boids_vec.scale(Enum.reduce(moving, &:boids_vec.add/2), 1 / length(moving)))

          {length(moving), heading, spread.(for id <- ids, do: rows[id].pos)}
        end

      {space, places, ids, rest, samples}
    end

    defp mean(list), do: Enum.sum(list) / max(length(list), 1)

    for {name, group, point} <- [{"a sentence of prose", 1, {38.1, 21.4}}, {"a note", 2, {38.1, 33.4}}] do
      @group group
      @point point
      test "in a scare, the words of #{name} scatter in different directions, and each goes back to its place" do
        {space, places, ids, rest, samples} = scatter(@group, @point)
        assert length(ids) >= 6
        flying = for {count, heading, _spread} <- samples, count >= 3, do: heading
        assert length(flying) >= 10, inspect(samples)
        # With the flock of before (alignment, cohesion, a leader), near 1.
        assert mean(flying) < 0.5, inspect(flying)
        assert Enum.max(for {_count, _heading, spread} <- samples, do: spread) > 1.5 * rest

        # The hand goes after 1 second: each word is at its place again (to
        # 0.5 units) in 6 seconds, and at the place exactly later.
        assert within(6000, fn -> Enum.all?(Map.values(away(space, places)), &(&1 <= 0.5)) end)
        assert within(6000, fn -> at_home?(space, places) end)
      end
    end

    test "a word far from the scare does not move" do
      definition = home_page()
      {_pid, {:ok, %{space: space} = scene}} = scene(Words, definition)
      places = places(definition)
      point = {28, 14}
      far = for {id, place} <- places, :boids_vec.dist(place, point) > 18, do: id
      :ok = Scene.input(scene, %{"scare" => Tuple.to_list(point)})

      for _ <- 1..30 do
        Process.sleep(50)
        away = away(space, places)
        assert Enum.all?(far, &(away[&1] == 0.0))
      end
    end

    test "a title moves less than the prose near the same danger, and goes back first" do
      words = [[40, 20, 10, 4, 0, "title", 0], [40, 28, 10, 3, 1, "prose", 1]]
      definition = %{"box" => [80, 50], "words" => words, "sections" => [0, 1], "hawk" => false}
      places = places(definition)
      # Six pages at one time, and the means: in one page of 46, the title
      # and the prose were at their places at the same time.
      spaces =
        for _ <- 1..6 do
          {_pid, {:ok, %{space: space} = scene}} = scene(Words, definition)
          :ok = Scene.input(scene, %{"scare" => [40, 24]})
          space
        end

      # The largest distance of each word from its place, and the time at
      # which it is at its place again.
      {most, home} =
        Enum.reduce(1..300, {%{}, %{}}, fn step, {most, home} ->
          Process.sleep(20)

          for {space, page} <- Enum.with_index(spaces),
              {{:word, word}, far} <- away(space, places),
              reduce: {most, home} do
            {most, home} ->
              id = {word, page}
              home = if far <= @exact and Map.get(most, id, 0) > 0.3, do: Map.put_new(home, id, step), else: home
              {Map.update(most, id, far, &max(&1, far)), home}
          end
        end)

      mean = fn values, word -> Enum.sum(for page <- 0..5, do: values[{word, page}]) / 6 end
      {title, prose} = {0, 1}
      assert Enum.all?(0..5, &(most[{title, &1}] > 0.3 and most[{prose, &1}] > 1))
      assert mean.(most, title) < mean.(most, prose) / 2
      assert mean.(home, title) < mean.(home, prose)
    end

    test "a bad definition gets a text for the visitor" do
      count = :persistent_term.get(BoidsExamples.Scene)
      assert no_scenes()

      bad = fn definition ->
        {_pid, {:error, text}} = scene(Words, definition)
        text
      end

      many = for index <- 1..3001, do: [rem(index, 100) + 1, 10, 2, 2, 0, "prose", 0]

      word = fn changes ->
        %{
          "words" => [
            Enum.reduce(changes, [10, 10, 4, 2, 0, "prose", 0], fn {at, value}, word ->
              List.replace_at(word, at, value)
            end)
          ]
        }
      end

      assert bad.(%{"box" => [130, 40], "words" => many}) =~ "3000 words at most, and this one has 3001"
      assert bad.(home_page(%{"words" => []})) =~ "no word"
      assert bad.(home_page(%{"box" => [5, 40]})) =~ "sides of the page"
      assert bad.(home_page(%{"box" => [130, 5001]})) =~ "sides of the page are from 10 to 5000"
      assert bad.(home_page(%{"box" => "large"})) =~ "box is"
      assert bad.(home_page(word.(%{0 => 200}))) =~ "center of each word is in the box"
      assert bad.(home_page(word.(%{2 => 0}))) =~ "size of each word"
      assert bad.(home_page(word.(%{4 => 10_000}))) =~ "group is a number"
      assert bad.(home_page(word.(%{5 => "poem"}))) =~ "A kind is one of"
      # A block of code stays still: it has no words.
      assert bad.(home_page(word.(%{5 => "code"}))) =~ "A kind is one of: note, prose, rule, title."
      assert bad.(home_page(word.(%{6 => 1000}))) =~ "section is a number"
      assert bad.(home_page(word.(%{4 => "lead"}))) =~ "A word is"
      assert bad.(home_page(%{"sections" => "all"})) =~ "sections are a list"
      assert bad.(home_page(%{"view" => [50, 10]})) =~ "view is"
      assert bad.(home_page(%{"hawk" => "yes"})) =~ "hawk"
      assert bad.(home_page(%{"page" => [40, 10]})) =~ "The page is [X0, X1], in the box."
      assert bad.(home_page(%{"page" => [0, 500]})) =~ "The page is [X0, X1], in the box."
      assert bad.(%{"words" => []}) =~ "The page is"
      # The page sends null to stop its scene: no other scene starts.
      assert bad.(:null) =~ "No scene"
      assert :counters.get(count, 1) == 0
    end
  end

  describe "the playground" do
    @birds %{
      "name" => "birds",
      "count" => 12,
      "speed" => [6, 12],
      "search" => 2,
      "rules" => [["separation", 1.5, %{"radius" => 3}], ["alignment", 1], ["cohesion", 1]],
      "when" => [%{"sees" => "hawks", "rules" => [["evade", 3, %{"target" => "hawks"}]]}]
    }
    @hawks %{
      "name" => "hawks",
      "count" => 1,
      "speed" => 14,
      "perception" => 30,
      "color" => "warm",
      "rules" => [["pursue", 1, %{"target" => "birds"}]]
    }

    test "starts the kinds of a definition" do
      definition = %{"box" => [100, 60], "rocks" => [[50, 30, 5]], "kinds" => [@birds, @hawks]}
      {_pid, {:ok, %{space: space} = scene}} = scene(BoidsExamples.Scenes.Playground, definition)
      header = Scene.header(scene)
      assert header.box == [100, 60] and header.rocks == [[50, 30, 5]]
      assert [%{name: "birds", shape: "dart"}, %{name: "hawks", color: "warm"}] = header.kinds
      assert Enum.frequencies_by(:boids.snapshot(space), & &1.group) == %{"birds" => 12, "hawks" => 1}

      # A bird that sees the hawk has the other rules.
      for _ <- 1..40, do: Process.sleep(Scene.tick())
      rules = for %{group: "birds", pid: pid} <- :boids.snapshot(space), do: :gen_boid.which_rules(pid)
      assert Enum.all?(rules, &(&1 in [[:separation, :alignment, :cohesion], [:evade]]))
      assert [_ | _] = moments(scene, div(1000, Scene.tick()) + 1) |> Enum.filter(&(&1[:r] != nil))
    end

    test "a chain gives each boid the relation follows to the boid before it" do
      chain = %{
        "name" => "convoy",
        "count" => 5,
        "follows" => "chain",
        "rules" => [["leader", 2, %{"target" => "leader"}]]
      }

      {_pid, {:ok, %{space: space}}} = scene(BoidsExamples.Scenes.Playground, %{"kinds" => [chain]})
      relations = :boids.relations(space)
      assert :graph.no_edges(relations) == 4

      assert :graph.is_arborescence(:graph.subgraph(relations, :graph.vertices(relations))) or
               :graph.is_acyclic(relations)
    end

    test "refuses a bad definition with a text for the visitor" do
      bad = fn definition ->
        {_pid, {:error, text}} = scene(BoidsExamples.Scenes.Playground, definition)
        text
      end

      assert bad.(%{}) =~ "list of kinds"
      assert bad.(%{"kinds" => [%{"count" => 3}]}) =~ "needs a name"
      assert bad.(%{"kinds" => [Map.put(@birds, "count", 5000)]}) =~ "boids at most"
      assert bad.(%{"kinds" => List.duplicate(@hawks, 7)}) =~ "6 kinds"
      assert bad.(%{"kinds" => [Map.put(@hawks, "rules", [["fly", 1]])]}) =~ "not a rule"
      assert bad.(%{"kinds" => [Map.put(@hawks, "rules", [["seek", 1, %{"speed" => 2}]])]}) =~ "bad rules"
      assert bad.(%{"kinds" => [Map.put(@hawks, "rules", [["seek", 1, %{"atom" => 2}]])]}) =~ "not an option"
      assert bad.(%{"kinds" => [Map.put(@hawks, "perception", -1)]}) =~ "bad perception"
      assert bad.(%{"kinds" => [Map.put(@hawks, "shape", "star")]}) =~ "shape"
      assert bad.(%{"box" => [10, 10], "kinds" => [@hawks]}) =~ "sides of the box"
      assert bad.(%{"rocks" => [[1, 2]], "kinds" => [@hawks]}) =~ "rock is"
      # A scene that the site refuses starts no world.
      assert no_scenes()
    end
  end

  test "the site has a limit of the scenes at one time, and a scene stops with its visitor" do
    count = :persistent_term.get(BoidsExamples.Scene)
    limit = String.to_integer(System.get_env("BOIDS_SCENES", "8"))
    # The scenes of earlier tests stop first.
    assert no_scenes()
    started = for _ <- 1..limit, do: scene(BoidsExamples.Scenes.Playground, %{"kinds" => [@hawks]})
    assert Enum.all?(started, &match?({_pid, {:ok, _}}, &1))
    # A visitor above the limit waits in the line.
    assert {waiter, {:wait, text}} = scene(BoidsExamples.Scenes.Playground, %{"kinds" => [@hawks]})
    assert text =~ "All #{limit} scenes are in use. You are number 1 in the line."
    Process.exit(waiter, :kill)

    for {pid, _} <- started, do: Process.exit(pid, :kill)
    assert no_scenes()
    assert {_pid, {:ok, scene}} = scene(BoidsExamples.Scenes.Playground, %{"kinds" => [@hawks]})
    # A visitor can stop a scene, for a new one.
    # The stop waits for the end of the world, so the count is right at once.
    assert Scene.stop(scene) == :ok
    assert :counters.get(count, 1) == 0
  end

  # The socket of a page, with the client of the tests (page/1). The
  # scenes are of the playground, with one boid.
  describe "the socket of a page" do
    test "bye stops the scene at once: with the limit full, a new page gets a scene at once" do
      count = :persistent_term.get(BoidsExamples.Scene)
      limit = String.to_integer(System.get_env("BOIDS_SCENES", "8"))
      [first | _] = for _ <- 1..limit, do: playground()
      assert :counters.get(count, 1) == limit

      send(first, {:send, %{bye: true}})
      assert_receive {:closed, ^first}, 1000
      # The server stopped the scene before it closed the socket.
      assert :counters.get(count, 1) == limit - 1
      {time, _page} = :timer.tc(&playground/0)
      assert time < 1_000_000
      assert :counters.get(count, 1) == limit
    end

    test "a socket with no message for 30 seconds stops its scene, and a ping each 10 seconds keeps it" do
      count = :persistent_term.get(BoidsExamples.Scene)
      silent = playground()
      # The last message of the silent page was its definition.
      sent = System.monotonic_time(:millisecond)
      pinging = playground()

      for _ <- 1..2 do
        Process.sleep(10_000)
        send(pinging, {:send, %{ping: 1}})
        refute_received {:closed, ^silent}
      end

      assert_receive {:closed, ^silent}, 12_000
      idle = System.monotonic_time(:millisecond) - sent
      assert idle > 26_000 and idle < 30_500
      assert Enum.any?(1..50, fn _ -> :counters.get(count, 1) == 1 or (Process.sleep(100) && false) end)
      # The page that sends a ping keeps its scene, and gets its moments.
      refute_received {:closed, ^pinging}
      before = moments(pinging)
      Process.sleep(500)
      assert moments(pinging) > before
    end

    test "a socket that waits for a free scene gets one when a scene stops, first in, first out" do
      count = :persistent_term.get(BoidsExamples.Scene)
      limit = String.to_integer(System.get_env("BOIDS_SCENES", "8"))
      [one, two, three | _] = for _ <- 1..limit, do: playground()

      first = page("/ws/playground")
      send(first, {:send, %{scene: %{"kinds" => [@hawks]}}})
      assert_receive {:page, ^first, %{"wait" => text}}, 2000
      assert text =~ "You are number 1 in the line."
      second = page("/ws/playground")
      send(second, {:send, %{scene: %{"kinds" => [@hawks]}}})
      assert_receive {:page, ^second, %{"wait" => text}}, 2000
      assert text =~ "You are number 2 in the line."

      # A new definition of a page with a scene keeps its place.
      send(one, {:send, %{scene: %{"kinds" => [@hawks]}}})
      assert_receive {:page, ^one, %{"start" => _}}, 2000

      # A page that leaves gives its scene to the first page of the line.
      send(two, {:send, %{bye: true}})
      assert_receive {:page, ^first, %{"start" => _}}, 1000
      assert_receive {:page, ^second, %{"wait" => text}}, 1000
      assert text =~ "You are number 1 in the line."

      # A network that stops: the socket closes with no bye.
      send(three, :drop)
      assert_receive {:page, ^second, %{"start" => _}}, 2000
      assert :counters.get(count, 1) == limit
      assert moments(first) > 0
    end
  end

  describe "the home page and the limit of the scenes" do
    test "the home page does not wait in the line, and never takes a free scene before a game" do
      count = :persistent_term.get(BoidsExamples.Scene)
      limit = String.to_integer(System.get_env("BOIDS_SCENES", "8"))
      [one, two | _] = for _ <- 1..limit, do: playground()

      # All the scenes are in use: the home page gets a text at once, and
      # is not in the line.
      home = page("/ws/words")
      send(home, {:send, %{scene: home_page()}})
      assert_receive {:page, ^home, %{"error" => text}}, 2000
      assert text == "All #{limit} scenes are in use."
      game = page("/ws/playground")
      send(game, {:send, %{scene: %{"kinds" => [@hawks]}}})
      assert_receive {:page, ^game, %{"wait" => text}}, 2000
      assert text =~ "You are number 1 in the line."

      # A scene stops: the game gets it.
      send(one, {:send, %{bye: true}})
      assert_receive {:page, ^game, %{"start" => _}}, 1000
      assert :counters.get(count, 1) == limit

      # A free scene and no visitor in the line: the home page gets it when
      # it asks again.
      send(two, {:send, %{bye: true}})
      assert_receive {:closed, ^two}, 1000
      assert :counters.get(count, 1) == limit - 1
      send(home, {:send, %{scene: home_page()}})
      assert_receive {:page, ^home, %{"start" => _}}, 2000
      assert :counters.get(count, 1) == limit
      assert Enum.any?(1..20, fn _ -> moments(home) > 0 or (Process.sleep(100) && false) end)
      refute_received {:page, ^home, %{"wait" => _}}
    end
  end

  # The definition of the home page (the README) has a place for each of
  # its words: about 900 words, more than the largest message of a game.
  test "the home page can send the places of 1,200 words (more than 32 KB), and a game cannot send 32 KB" do
    assert no_scenes()

    words =
      for index <- 0..1199,
          do: [rem(index, 100) + 1.25, 10 + div(index, 100) * 4.25, 2.5, 2.25, div(index, 10), "prose", div(index, 100)]

    definition = %{"box" => [130, 80], "words" => words, "sections" => [0, 1], "hawk" => false}
    assert byte_size(IO.iodata_to_binary(:json.encode(%{scene: definition}))) > 32_768
    home = page("/ws/words")
    send(home, {:send, %{scene: definition}})
    assert_receive {:page, ^home, %{"start" => %{"most" => _}}}, 5000
    send(home, {:send, %{bye: true}})
    assert_receive {:closed, ^home}, 2000

    game = page("/ws/playground")
    send(game, {:send, %{scene: %{"kinds" => [@hawks], "note" => String.duplicate("x", 33_000)}}})
    assert_receive {:closed, ^game}, 2000
    assert no_scenes()
  end

  # A page of the playground with a scene of one boid.
  defp playground do
    page = page("/ws/playground")
    send(page, {:send, %{scene: %{"kinds" => [@hawks]}}})
    assert_receive {:page, ^page, %{"start" => _}}, 5000
    page
  end

  # A WebSocket of a page: a process with a connection of gen_tcp. It sends
  # to the test each message of the server, but not the moments: it counts
  # them (moments/1). It takes {:send, MESSAGE}, and :drop (a network that
  # stops: no close frame). It sends {:closed, PID} when the connection
  # closes.
  defp page(path) do
    test = self()
    pid = spawn(fn -> connect(test, path) end)
    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:open, ^pid}, 5000
    pid
  end

  defp moments(page) do
    send(page, {:moments, self()})
    assert_receive {:moments, ^page, count}, 1000
    count
  end

  defp connect(test, path) do
    port = :ranch.get_port(:boids_examples_http)
    {:ok, tcp} = :gen_tcp.connect(~c"127.0.0.1", port, [:binary, active: false])
    key = Base.encode64(:crypto.strong_rand_bytes(16))

    :ok =
      :gen_tcp.send(
        tcp,
        "GET #{path} HTTP/1.1\r\nhost: localhost\r\nconnection: Upgrade\r\nupgrade: websocket\r\n" <>
          "sec-websocket-version: 13\r\nsec-websocket-key: #{key}\r\n\r\n"
      )

    {"HTTP/1.1 101" <> _, rest} = head(tcp, "")
    :ok = :inet.setopts(tcp, active: true)
    send(test, {:open, self()})
    loop(test, tcp, rest, 0)
  end

  defp head(tcp, buffer) do
    case String.split(buffer, "\r\n\r\n", parts: 2) do
      [head, rest] ->
        {head, rest}

      [_] ->
        {:ok, data} = :gen_tcp.recv(tcp, 0, 5000)
        head(tcp, buffer <> data)
    end
  end

  defp loop(test, tcp, buffer, count) do
    {frames, buffer} = frames(buffer, [])

    count =
      Enum.reduce_while(frames, count, fn
        {1, text}, count ->
          case :json.decode(text) do
            %{"m" => _} ->
              {:cont, count + 1}

            message ->
              send(test, {:page, self(), message})
              {:cont, count}
          end

        # A close frame of the server.
        {8, _payload}, count ->
          {:halt, {:close, count}}

        _frame, count ->
          {:cont, count}
      end)

    with {:close, _count} <- count do
      :gen_tcp.close(tcp)
      send(test, {:closed, self()})
      exit(:normal)
    end

    receive do
      {:tcp, ^tcp, data} ->
        loop(test, tcp, buffer <> data, count)

      {:tcp_closed, ^tcp} ->
        send(test, {:closed, self()})

      {:send, message} ->
        :ok = :gen_tcp.send(tcp, frame(IO.iodata_to_binary(:json.encode(message))))
        loop(test, tcp, buffer, count)

      {:moments, from} ->
        send(from, {:moments, self(), count})
        loop(test, tcp, buffer, count)

      :drop ->
        :gen_tcp.close(tcp)
    end
  end

  # The frames of the server: no mask, and all in one frame.
  defp frames(buffer, frames) do
    with <<_fin_rsv::4, code::4, 0::1, length::7, rest::binary>> <- buffer,
         {:ok, size, rest} <- size(length, rest),
         <<payload::binary-size(^size), rest::binary>> <- rest do
      frames(rest, [{code, payload} | frames])
    else
      _ -> {Enum.reverse(frames), buffer}
    end
  end

  defp size(126, <<size::16, rest::binary>>), do: {:ok, size, rest}
  defp size(127, <<size::64, rest::binary>>), do: {:ok, size, rest}
  defp size(length, rest) when length < 126, do: {:ok, length, rest}
  defp size(_length, _rest), do: :more

  # A text frame of a client, with a mask.
  defp frame(text) do
    mask = :crypto.strong_rand_bytes(4)
    size = byte_size(text)
    length = if size < 126, do: <<size::7>>, else: <<126::7, size::16>>
    masked = :crypto.exor(text, binary_part(String.duplicate(mask, div(size, 4) + 1), 0, size))
    <<1::1, 0::3, 1::4, 1::1, length::bitstring, mask::binary, masked::binary>>
  end

  # True when the site has no scene, in 5 seconds at most. A scene stops a
  # short time after the process of its visitor.
  defp no_scenes do
    count = :persistent_term.get(BoidsExamples.Scene)
    Enum.any?(1..50, fn _ -> :counters.get(count, 1) == 0 or (Process.sleep(100) && false) end)
  end
end
