defmodule BoidsExamples.TutorialTest do
  # The tutorial (docs/tutorial.md): the chapters of Penguin Trek, each a
  # script of a code fork in examples/tutorial/ (BoidsExamples.Tutorial).
  # Each chapter starts in the playground, and does what its part of the
  # tutorial tells.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Scene, Tutorial}
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  # Start a chapter in a process of its own, as the socket of a page does.
  defp start(code) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(Playground, %{"code" => code, "language" => "elixir"})})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 10_000
    scene
  end

  defp chapter(number), do: Enum.find(Tutorial.all(), &(&1.number == number)).elixir

  defp game(scene) do
    [{:game, game}] = :ets.lookup(scene.session.table, :game)
    game
  end

  defp rows(scene, group), do: Enum.filter(:boids.snapshot(scene.space), &(&1.group == group))

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  defp leader(scene) do
    {:ok, %{pos: pos}} = :boids.lookup(scene.space, :leader)
    pos
  end

  test "the chapters have their numbers in order, a slug, a title, and a script in Elixir" do
    chapters = Tutorial.all()
    assert Enum.map(chapters, & &1.number) == Enum.to_list(1..length(chapters))
    assert %{slug: "tutorial-1", title: "One penguin"} = hd(chapters)

    for %{number: n, slug: slug, title: title, elixir: code} = chapter <- chapters do
      assert slug == "tutorial-#{n}" and Tutorial.find(slug) == chapter
      assert String.starts_with?(code, "# Penguin Trek, chapter #{n}: #{title}.\n"), slug
      assert %{"elixir" => ^code, "erlang" => "%" <> _} = Tutorial.scripts(chapter)
    end
  end

  for chapter <- Tutorial.all() do
    @chapter chapter
    test "chapter #{chapter.number}, #{chapter.title}: it starts, its boids move, and nothing stops" do
      scene = start(@chapter.elixir)
      assert is_binary(IO.iodata_to_binary(:json.encode(Scene.header(scene))))
      first = Map.new(:boids.snapshot(scene.space), &{&1.id, &1.pos})
      Fork.input(scene, %{"keys" => ["right", "up"]})
      Process.sleep(1500)
      later = :boids.snapshot(scene.space)
      assert Enum.any?(later, fn %{id: id, pos: pos} -> first[id] && :boids_vec.dist(pos, first[id]) > 1.0 end)
      moment = Scene.frame(scene, 40)
      assert is_binary(IO.iodata_to_binary(:json.encode(moment)))
      assert moment.x.stops == [] and moment.x.error == :null
    end
  end

  test "chapter 1: the penguin walks, and comes back at the other side of the world" do
    scene = start(chapter(1))
    [%{pos: start}] = rows(scene, :penguins)
    assert within(3000, fn -> [%{pos: now}] = rows(scene, :penguins); :boids_vec.dist(now, start) > 2.0 end)
    assert Scene.header(scene).ground == "snow"
  end

  test "chapter 2: the arrows move the leader, and with no arrow it stops" do
    scene = start(chapter(2))
    {x0, y0} = leader(scene)
    Fork.input(scene, %{"keys" => ["right"]})
    assert within(3000, fn -> elem(leader(scene), 0) > x0 + 5 end)
    {_x, y} = leader(scene)
    assert abs(y - y0) < 1.0
    Fork.input(scene, %{"keys" => []})
    Process.sleep(1200)
    {:ok, %{vel: vel}} = :boids.lookup(scene.space, :leader)
    assert :boids_vec.norm(vel) < 0.3
  end

  test "chapter 3: the penguins near the leader follow it" do
    scene = start(chapter(3))
    # Five penguins beside the leader: they see it.
    {lx, ly} = leader(scene)

    for {%{id: id}, k} <- Enum.with_index(Enum.take(rows(scene, :penguins), 5)),
        do: :ok = :boids.update(scene.space, id, %{pos: {lx - 4.0, ly - 4.0 + 2 * k}})

    near = Enum.take(rows(scene, :penguins), 5) |> Enum.map(& &1.id)
    Fork.input(scene, %{"keys" => ["down"]})
    Process.sleep(2500)
    {_lx2, ly2} = leader(scene)
    assert ly2 < ly - 10

    following =
      Enum.count(near, fn id ->
        {:ok, %{pos: pos}} = :boids.lookup(scene.space, id)
        :boids_vec.dist(pos, leader(scene)) < 15
      end)

    assert following >= 3
  end

  test "chapter 4: a rock stops the leader, and the world does not wrap" do
    scene = start(chapter(4))
    # The leader in front of the rock at {70, 42}, with the arrow to the rock.
    :ok = :boids.update(scene.space, :leader, %{pos: {58.0, 42.0}, vel: {0.0, 0.0}})
    Fork.input(scene, %{"keys" => ["right"]})
    Process.sleep(1500)
    {x, y} = leader(scene)
    assert :boids_vec.dist({x, y}, {70.0, 42.0}) >= 5.9
    refute scene.space.wrap
    # At the edge, the leader stays in the world.
    :ok = :boids.update(scene.space, :leader, %{pos: {150.0, 80.0}})
    Fork.input(scene, %{"keys" => ["right", "up"]})
    Process.sleep(1500)
    {x, y} = leader(scene)
    assert x <= 159.0 and y <= 89.0
  end

  test "chapter 5: a penguin in the nest stays there and counts, and all 20 win" do
    scene = start(chapter(5))
    [a, b, c | _] = rows(scene, :penguins)
    for {%{id: id}, k} <- Enum.with_index([a, b, c]), do: :ok = :boids.update(scene.space, id, %{pos: {149.0, 40.0 + 4 * k}})
    assert within(2000, fn -> length(rows(scene, :home)) == 3 end)
    assert within(1000, fn -> {"In the nest", 3} in game(scene).readings end)
    assert game(scene).message == "Lead the penguins to the nest."
    # Two seconds later, the three are still in the nest.
    Process.sleep(2000)
    assert Enum.all?(rows(scene, :home), fn %{pos: {x, y}} -> x > 140 and x < 158 and y > 30 and y < 60 end)

    for {%{id: id}, k} <- Enum.with_index(rows(scene, :penguins)),
        do: :ok = :boids.update(scene.space, id, %{pos: {143.0 + rem(k, 6) * 2.5, 34.0 + div(k, 6) * 6}})

    assert within(3000, fn -> game(scene).message == "All the penguins are in the nest. You win!" end)
    clock = game(scene).clock
    Process.sleep(1200)
    assert game(scene).clock == clock
  end

  test "chapter 6: the water stops the leader, and the deep snow makes it slow" do
    scene = start(chapter(6))
    # The river is at X 80 to 95 here.
    :ok = :boids.update(scene.space, :leader, %{pos: {70.0, 37.0}, vel: {0.0, 0.0}})
    Fork.input(scene, %{"keys" => ["right"]})
    Process.sleep(2500)
    {x, _y} = leader(scene)
    assert x > 74 and x < 80.5
    # On the snow, then on the deep snow, for one second each.
    [snow, deep] =
      for start <- [{20.0, 87.0}, {110.5, 72.5}] do
        Fork.input(scene, %{"keys" => []})
        :ok = :boids.update(scene.space, :leader, %{pos: start, vel: {0.0, 0.0}})
        Process.sleep(300)
        {x0, _} = leader(scene)
        Fork.input(scene, %{"keys" => ["right"]})
        Process.sleep(1000)
        {x1, _} = leader(scene)
        x1 - x0
      end

    assert deep < snow * 0.7, "#{snow} and #{deep}"
    %{grids: [grid]} = Scene.header(scene)
    assert %{paints: ["cool", "rock"]} = grid
  end

  test "chapter 7: a seal stays in the water, and catches a penguin near it" do
    scene = start(chapter(7))
    {:ok, sea} = :boids.grid(scene.space, :sea)
    Process.sleep(1500)
    for %{pos: pos} <- rows(scene, :seals), do: assert(:boids_grid.walkable(sea, pos))
    # A penguin at the edge of the water (X 80 here), and a seal 2 from it.
    [%{id: seal} | _] = rows(scene, :seals)
    {:ok, land} = :boids.grid(scene.space, :land)
    assert :boids_grid.walkable(land, {79.0, 42.5}) and :boids_grid.walkable(sea, {81.0, 42.5})
    [%{id: penguin} | _] = rows(scene, :penguins)
    :ok = :boids.update(scene.space, seal, %{pos: {81.0, 42.5}, vel: {0.0, 0.0}})
    :ok = :boids.update(scene.space, penguin, %{pos: {79.0, 42.5}, vel: {0.0, 0.0}})
    assert within(3000, fn -> game(scene).lost >= 1 end)
    assert :boids.lookup(scene.space, penguin) == :error
    assert Enum.any?(game(scene).readings, &match?({"Lost", n} when n >= 1, &1))
  end
end
