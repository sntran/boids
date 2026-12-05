defmodule BoidsExamples.CaterpillarDropTest do
  # The game Caterpillar Drop: the start, the keys, the drops, the chain
  # of relations and its split, the rules leader, avoid and contain, a
  # bite, a loss and a win.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene
  alias BoidsExamples.Games.CaterpillarDrop, as: Game
  alias BoidsExamples.Games.CaterpillarDrop.Director

  # Start a game in a process of its own, as a visitor. The game stops
  # with that process.
  defp run(options) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(Game, options)})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
  end

  # Wait until the function gives a true value, for 10 seconds at most.
  defp wait(fun, what, tries \\ 200) do
    case fun.() do
      value when value in [false, nil] ->
        if tries == 0, do: flunk("No #{what} in 10 seconds.")
        Process.sleep(50)
        wait(fun, what, tries - 1)

      value ->
        value
    end
  end

  # Read the world each 100 ms for a time, and give the results.
  defp sample(milliseconds, fun) do
    for _ <- 1..div(milliseconds, 100) do
      Process.sleep(100)
      fun.()
    end
  end

  defp status(scene), do: Director.status(scene.director).x
  defp reading(scene, name), do: Director.status(scene.director).r |> Enum.find(&(hd(&1) == name)) |> List.last()
  defp segments(scene), do: for(%{group: :segments} = row <- :boids.snapshot(scene.space, :local), do: row)
  defp drops(scene), do: for(%{group: :drops} = row <- :boids.snapshot(scene.space, :local), do: row)
  defp row(scene, id), do: elem(:boids.lookup(scene.space, id), 1)
  defp boid(scene, id), do: elem(:boids.boid(scene.space, id), 1)
  defp follows(scene), do: for({from, to, :follows} <- :graph.edges(:boids.relations(scene.space)), do: {from, to})
  defp segment(n, round \\ 1, chain \\ 0), do: {:segment, round, chain, n}
  defp keys(scene, keys), do: Director.input(scene.director, %{"keys" => keys})

  # A chain of segments along a row, the head first, that crawls in the
  # direction dir.
  defp chain(count, {x, y}, dir), do: %{at: for(k <- 0..(count - 1), do: {x - dir * k * Game.gap(), y}), dir: dir}

  # A garden with no stone and no leaf.
  @open %{stones: [], leaves: []}

  test "a garden starts with the gardener, the stones, the leaves, and a caterpillar that is a chain of relations" do
    scene = run(%{})
    garden = hd(Director.gardens())
    assert length(segments(scene)) == 10
    assert {:ok, %{group: :gardener}} = :boids.lookup(scene.space, :gardener)
    assert length(:boids.obstacles(scene.space)) == length(garden.stones) + length(garden.leaves)

    # Each segment makes its relation to the segment before it at its
    # first step. The head has no leader.
    wait(fn -> length(follows(scene)) == 9 end, "chain of 9 relations")
    assert Enum.sort(follows(scene)) == Enum.sort(for n <- 1..9, do: {segment(n), segment(n - 1)})
    assert :graph.is_acyclic(:boids.relations(scene.space))
    assert [%{id: {:segment, 1, 0, 0}}] = for(%{data: %{head: true}} = row <- segments(scene), do: row)
    assert reading(scene, "Chains") == 1
    assert reading(scene, "Lives") == 3

    # The header has the ground, the bed, the stones and the leaves.
    header = Scene.header(scene)
    assert header.ground == "grass"
    assert [[_, _, _, _, "fur"]] = header.zones
    assert length(header.rocks) == length(garden.stones)
    assert length(header.leaves) == length(garden.leaves)
    assert length(header.kinds) == 4
    assert %{state: :playing, garden: 1, name: "Lettuce bed", lives: 3, score: 0} = status(scene)
  end

  test "the keys move the gardener in its bed, and bad input changes nothing" do
    scene = run(Map.merge(@open, %{chains: [chain(1, {150.0, 84.0}, 1)]}))
    {{x0, y0}, {x1, y1}} = Game.bed()

    keys(scene, ["right", "nothing", 5])
    wait(fn -> elem(row(scene, :gardener).vel, 0) > 15.0 end, "walk")

    # The rule contain and the bed keep the gardener in its bed.
    keys(scene, ["up", "left"])
    places = sample(1500, fn -> row(scene, :gardener).pos end)
    assert Enum.all?(places, fn {x, y} -> x >= x0 and x <= x1 and y >= y0 and y <= y1 end)
    assert elem(List.last(places), 1) > y1 - 2.0

    keys(scene, [])
    wait(fn -> :boids_vec.norm(row(scene, :gardener).vel) < 1.0 end, "stop")

    # Bad messages, and a next garden while the garden is not clear.
    Director.input(scene.director, %{"keys" => "right"})
    Director.input(scene.director, %{"go" => true})
    Director.input(scene.director, %{"other" => 1})
    assert %{garden: 1, state: :playing} = status(scene)
  end

  test "spray starts drops that fly to the hedge, and a stone stops a drop" do
    scene = run(%{chains: [chain(1, {150.0, 84.0}, 1)], stones: [{80.0, 40.0, 3.0}], leaves: [], gardener: {80.0, 6.0}})
    keys(scene, ["spray"])
    drops = wait(fn -> drops(scene) != [] and drops(scene) end, "drop")
    assert Enum.all?(drops, fn %{vel: {vx, vy}} -> vx == 0.0 and vy > 60.0 end)

    # Each drop stops at the stone: a splash of kind 2 for the page.
    wait(fn -> Enum.any?(status(scene).pops, &match?([_, _, _, 2], &1)) end, "splash")
    Process.sleep(500)
    assert Enum.all?(drops(scene), fn %{pos: {_, y}} -> y < 40.0 end)
    assert status(scene).score == 0
  end

  test "a drop that hits a segment sends it hit: 50 points for a head, and the segment behind it is the new head" do
    # A slow chain just above the gardener. The head stays in the way of
    # the drops for about 6 seconds: a drop that comes late (a slow
    # computer) also hits the head, and not the segment behind it.
    options = %{chains: [chain(3, {80.0, 40.0}, 1)], speed: 0.3, gardener: {80.0, 6.0}}
    scene = run(Map.merge(@open, options))
    wait(fn -> length(follows(scene)) == 2 end, "chain")
    keys(scene, ["spray"])

    wait(fn -> status(scene).score == 50 end, "hit on the head")
    keys(scene, [])
    assert Enum.any?(status(scene).pops, &match?([_, _, _, 1], &1))
    wait(fn -> length(segments(scene)) == 2 end, "the head is gone")
    wait(fn -> row(scene, segment(1)).data.head end, "new head")
    assert follows(scene) == [{segment(2), segment(1)}]
  end

  test "a hit splits a chain: the relations change, and the segment behind the hit becomes a head with new rules" do
    scene = run(Map.merge(@open, %{chains: [chain(5, {100.0, 60.0}, 1)], speed: 4.0}))
    wait(fn -> length(follows(scene)) == 4 end, "chain of 4 relations")
    assert boid(scene, segment(3)).state.look == :body

    # A drop sends hit to the third segment (number 2).
    :gen_boid.cast(row(scene, segment(2)).pid, :hit)
    wait(fn -> length(follows(scene)) == 2 end, "split")

    # The world removed the relations of the hit segment: two relations
    # of four stay, and the segment behind it has no leader.
    assert Enum.sort(follows(scene)) == [{segment(1), segment(0)}, {segment(4), segment(3)}]
    wait(fn -> row(scene, segment(3)).data.head end, "head of the new chain")
    assert reading(scene, "Chains") == 2
    assert reading(scene, "Segments") == 4
    assert status(scene).score == 10

    # The new head has the rules of a head: no rule leader, and its own
    # rule crawl. It crawls on alone, in the direction that it moved.
    new = boid(scene, segment(3))
    names = for {name, _weight, _options} <- new.rules, do: name
    assert names == [:avoid, :contain, &Game.Segment.crawl/3, :separation]
    assert new.state.look == :head and new.state.dir == 1
    refute :leader in names
  end

  test "the rule leader keeps each segment behind its leader: the gaps of a chain in 4 seconds" do
    scene = run(Map.merge(@open, %{chains: [chain(10, {60.0, 84.0}, 1)]}))
    wait(fn -> length(follows(scene)) == 9 end, "chain")

    gaps =
      sample(4000, fn ->
        rows = Map.new(segments(scene), &{&1.id, &1.pos})
        for {from, to} <- follows(scene), do: :boids_vec.dist(rows[from], rows[to])
      end)
      |> List.flatten()

    mean = Enum.sum(gaps) / length(gaps)
    # The option distance of the rule is 2.0, and a segment that moves at
    # 20 units for each second stays a little more behind.
    assert mean > Game.trail() and mean < 4.5, "mean gap #{mean}"
    assert Enum.max(gaps) < 10.0, "largest gap #{Enum.max(gaps)}"
    assert Enum.min(gaps) > 0.8, "smallest gap #{Enum.min(gaps)}"
  end

  test "contain: a head turns at a side of the garden and goes one row nearer to the bed, and no segment leaves the garden" do
    scene = run(Map.merge(@open, %{chains: [chain(4, {140.0, 84.0}, 1)]}))
    {{x0, y0}, {x1, y1}} = Game.garden()

    places = sample(3000, fn -> for %{pos: pos} <- segments(scene), do: pos end) |> List.flatten()
    most = places |> Enum.map(&elem(&1, 0)) |> Enum.max()
    assert most <= x1, "a segment at x #{most}"
    assert Enum.all?(places, fn {x, y} -> x >= x0 and y >= y0 and y <= y1 end)

    head = boid(scene, segment(0))
    assert head.state.dir == -1
    assert head.state.row == 84.0 - Game.row_step()
    assert_in_delta elem(head.pos, 1), head.state.row, 2.0
  end

  test "avoid: a head turns at a stone in its way, and the segments do not go into the stone" do
    stone = {60.0, 63.0, 3.0}
    scene = run(%{chains: [chain(6, {36.0, 63.0}, 1)], stones: [stone], leaves: []})
    {sx, sy, r} = stone

    samples =
      sample(4000, fn ->
        head = boid(scene, segment(0))
        {for(%{pos: pos} <- segments(scene), do: pos), {elem(head.pos, 0), head.state.dir, head.state.row}}
      end)

    nearest = samples |> Enum.flat_map(&elem(&1, 0)) |> Enum.map(&(:boids_vec.dist(&1, {sx, sy}) - r)) |> Enum.min()
    assert nearest > 0.0, "a segment #{-nearest} into the stone"
    # The head did not pass the stone: it turned, and crawled back on the
    # next row.
    heads = Enum.map(samples, &elem(&1, 1))
    assert heads |> Enum.map(&elem(&1, 0)) |> Enum.max() < sx - r
    assert Enum.any?(heads, &match?({_, -1, row} when row == 63.0 - 7.0, &1))
  end

  test "the rows of a head: down to the lowest row, then up and down in the bed" do
    assert Game.row(84.0) == 84.0
    assert Game.row(80.0) == 84.0 - Game.row_step()
    assert Game.row(-5.0) == 7.0
    assert Game.row(200.0) == 84.0
    assert Game.next_row(84.0, -1) == {77.0, -1}
    assert Game.next_row(14.0, -1) == {7.0, -1}
    assert Game.next_row(7.0, -1) == {14.0, 1}
    assert Game.next_row(14.0, 1) == {21.0, 1}
    assert Game.next_row(21.0, 1) == {14.0, -1}

    # A stone in the way turns a head; a stone behind it, or on another
    # row, does not.
    stone = [%{pos: {60.0, 63.0}, radius: 3.0}]
    assert Game.turn?({55.0, 63.0}, 1, stone)
    refute Game.turn?({55.0, 63.0}, -1, stone)
    refute Game.turn?({40.0, 63.0}, 1, stone)
    refute Game.turn?({55.0, 56.0}, 1, stone)
    assert Game.turn?({154.0, 40.0}, 1, [])
    refute Game.turn?({154.0, 40.0}, -1, [])

    # The way of a drop in a step passes a point at this distance.
    assert Game.pass({1.0, 5.0}, {0.0, 7.0}) == 1.0
    assert Game.pass({0.0, -2.0}, {0.0, 7.0}) == 2.0
    assert Game.pass({3.0, 4.0}, {0.0, 0.0}) == 5.0
  end

  test "a head that touches the gardener takes a life, and the rest of the caterpillar goes back to the hedge" do
    options = Map.merge(@open, %{chains: [chain(3, {150.0, 7.0}, -1)], gardener: {80.0, 6.0}})
    scene = run(options)

    wait(fn -> status(scene).lives == 2 end, "bite")
    assert status(scene).bitten
    assert Enum.any?(status(scene).pops, &match?([_, _, _, 3], &1))
    # The same 3 segments, in a new round, at the top row.
    rows = wait(fn -> length(segments(scene)) == 3 and segments(scene) end, "the caterpillar back")
    assert Enum.all?(rows, &match?(%{id: {:segment, 2, 0, _}, pos: {_, y}} when y > 80.0, &1))
    assert status(scene).state == :playing
  end

  test "a loss: the last life ends the game, and go starts a new game" do
    options = Map.merge(@open, %{chains: [chain(1, {150.0, 7.0}, -1)], gardener: {80.0, 6.0}, lives: 1})
    scene = run(options)
    # The gardener walks to the head when its safe time at the start (2
    # seconds) ends. With no spray, no drop can hit the head just before
    # it bites.
    wait(fn -> row(scene, :gardener).data.safe == false end, "the end of the safe time")
    keys(scene, ["right"])

    wait(fn -> status(scene).state == :lost end, "the end of the game")
    assert status(scene).lives == 0
    # The gardener stops: the keys go up.
    wait(fn -> :boids.lookup(scene.space, :gardener) |> elem(1) |> Map.get(:vel) |> :boids_vec.norm() < 1.0 end, "stop")
    keys(scene, ["right"])

    Director.input(scene.director, %{"go" => true})
    wait(fn -> status(scene).state == :playing end, "a new game")
    assert %{lives: 1, score: 0, garden: 1} = status(scene)
  end

  test "a clear garden: go starts the next garden, and each garden has a longer or a faster caterpillar" do
    scene = run(Map.merge(@open, %{chains: [chain(1, {80.0, 40.0}, 1)], speed: 1.0, gardener: {80.0, 6.0}}))
    keys(scene, ["spray"])
    wait(fn -> status(scene).state == :clear end, "a clear garden")
    assert status(scene).score == 50

    Director.input(scene.director, %{"go" => true})
    wait(fn -> status(scene).garden == 2 end, "the next garden")
    assert %{state: :playing, name: "Bean rows", score: 50} = status(scene)

    for [a, b] <- Enum.chunk_every(Director.gardens(), 2, 1, :discard) do
      count = fn garden -> garden.chains |> Enum.map(& &1.length) |> Enum.sum() end
      assert count.(b) > count.(a) or b.speed > a.speed
    end

    # At most about 60 boids: the caterpillars, the gardener and the drops.
    for garden <- Director.gardens(), do: assert(Enum.sum(Enum.map(garden.chains, & &1.length)) + 1 + 6 <= 60)
  end

  test "a win: the last garden is clear when its last segment is gone, and again starts a new game" do
    options = Map.merge(@open, %{garden: 5, chains: [chain(1, {80.0, 40.0}, 1)], speed: 1.0, gardener: {80.0, 6.0}})
    scene = run(options)
    assert status(scene).name == "Old orchard"
    keys(scene, ["spray"])

    wait(fn -> status(scene).state == :won end, "a win")
    assert status(scene).lives == 3
    Director.input(scene.director, %{"again" => true})
    wait(fn -> status(scene).state == :playing and status(scene).score == 0 end, "a new game")
  end

  test "each garden has its caterpillars in the garden, and its stones and leaves out of the bed" do
    {{_, _}, {_, bed}} = Game.bed()

    for {garden, number} <- Enum.with_index(Director.gardens(), 1) do
      scene = run(%{garden: number})
      assert length(segments(scene)) == garden.chains |> Enum.map(& &1.length) |> Enum.sum()
      assert reading(scene, "Garden") == "#{number} of 5"

      for {_x, y, r} <- garden.stones ++ garden.leaves, do: assert(y - r > bed + 4)
    end
  end

  test "the look of each boid for the page" do
    scene = run(Map.merge(@open, %{chains: [chain(1, {150.0, 84.0}, 1)]}))
    assert {0, _, 1} = Game.look(scene, %{group: :gardener, data: %{safe: true}})
    assert {0, _, 0} = Game.look(scene, %{group: :gardener, data: %{safe: false}})
    assert {1, _, 0} = Game.look(scene, %{group: :segments, data: %{head: true}, vel: {1.0, 0.0}})
    assert {2, _, 0} = Game.look(scene, %{group: :segments, data: %{head: false}, vel: {1.0, 0.0}})
    assert {3, _, 0} = Game.look(scene, %{group: :drops, vel: {0.0, 1.0}})
    assert %{r: [_ | _], x: %{state: :playing, leaves: [], pops: []}} = Game.more(scene, 1)
    assert Game.info().slug == "caterpillar-drop"
  end
end
