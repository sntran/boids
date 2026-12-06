defmodule PenguinTrekTest do
  # The tests of Penguin Trek: the map, the boids, the score and the
  # terminal. Each test starts a game of its own.
  use ExUnit.Case, async: true
  import ExUnit.CaptureIO
  alias PenguinTrek.{Ice, Terminal}

  # Start a game that stops at the end of the test.
  defp start(options) do
    game = start_supervised!(Supervisor.child_spec({PenguinTrek, options}, id: make_ref()))
    {game, PenguinTrek.world(game)}
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  defp pos(world, id) do
    {:ok, %{pos: pos}} = :boids.lookup(world, id)
    pos
  end

  defp group(world, group), do: for(%{group: ^group} = boid <- :boids.snapshot(world), do: boid)

  test "the map: the water stops a penguin, but not a seal, and the nest is at the right" do
    land = Ice.land()
    sea = Ice.sea()
    # The river at X 85, and the lower bridge at Y 20.
    refute :boids_grid.walkable(land, {87.5, 37.5})
    assert :boids_grid.walkable(sea, {87.5, 37.5})
    assert :boids_grid.walkable(land, {90.0, 20.0})
    refute :boids_grid.walkable(sea, {90.0, 20.0})
    assert Ice.in_nest?({150, 45}) and not Ice.in_nest?({20, 45})
  end

  test "the game starts the leader, the penguins and the seals" do
    {_game, world} = start([])
    groups = Enum.frequencies_by(:boids.snapshot(world), & &1.group)
    assert groups == %{leader: 1, penguins: 20, seals: 3}
    assert length(:boids.obstacles(world)) == length(Ice.rocks())
  end

  test "with all the penguins near it, the leader walks along its route, and the penguins follow it" do
    {_game, world} = start(penguins: 6, seals: [])

    for n <- 1..6 do
      :ok = :boids.update(world, {:penguin, n}, %{pos: {16.0 + n, 41.0}, vel: {0.0, 0.0}})
    end

    # The first place of the route is {78, 21}.
    assert within(3000, fn -> :boids_vec.dist(pos(world, :leader), {20.0, 45.0}) > 6.0 end)
    leader = pos(world, :leader)
    assert :boids_vec.dist(leader, {78, 21}) < :boids_vec.dist({20, 45}, {78, 21})
    assert Enum.count(group(world, :penguins), &(:boids_vec.dist(&1.pos, leader) < 15.0)) >= 4
  end

  test "the leader goes to get a penguin that is far from it" do
    {_game, world} = start(penguins: 1, seals: [])
    :ok = :boids.update(world, {:penguin, 1}, %{pos: {20.0, 80.0}, vel: {0.0, 0.0}})
    # The penguin is to the north, and the route goes to the south east.
    assert within(3000, fn -> elem(pos(world, :leader), 1) > 48.0 end)
  end

  test "the leader does not go to a penguin on the other side of the river" do
    {_game, world} = start(penguins: 1, seals: [])
    :ok = :boids.update(world, {:penguin, 1}, %{pos: {120.0, 45.0}, vel: {0.0, 0.0}})
    # The penguin is to the east: the leader walks along its route.
    assert within(3500, fn -> elem(pos(world, :leader), 1) < 42.0 end)
  end

  test "a penguin in the nest goes home and rests, and the score counts it" do
    {game, world} = start(penguins: 2, seals: [])
    :ok = :boids.update(world, {:penguin, 1}, %{pos: {150.0, 45.0}, vel: {0.0, 0.0}})
    assert within(2000, fn -> PenguinTrek.score(game).safe == 1 end)
    assert [%{id: {:penguin, 1}}] = group(world, :home)
    # It stays in the nest.
    Process.sleep(1000)
    assert Ice.in_nest?(pos(world, {:penguin, 1}))
  end

  test "a seal catches a penguin near it, tells the game, and then it is full" do
    {game, world} = start(penguins: 1, seals: [{81.0, 42.5}])
    [%{pid: seal}] = group(world, :seals)
    assert :gen_boid.call(seal, :full) == 0.0
    :ok = :boids.update(world, {:penguin, 1}, %{pos: {79.5, 42.5}, vel: {0.0, 0.0}})
    assert within(2000, fn -> PenguinTrek.score(game).lost == 1 end)
    assert :boids.lookup(world, {:penguin, 1}) == :error
    assert :gen_boid.call(seal, :full) > 3.0
  end

  test "the end of the game: the message tells if you win" do
    {game, world} = start(penguins: 2, seals: [])
    for n <- 1..2, do: :ok = :boids.update(world, {:penguin, n}, %{pos: {148.0 + 4 * n, 45.0}})

    assert within(2000, fn ->
             PenguinTrek.score(game).message == "Only 2 penguins are in the nest. Change the code, and try again."
           end)

    # The game is over, and the clock stops.
    %{over: true, time: time} = PenguinTrek.score(game)
    Process.sleep(1200)
    assert PenguinTrek.score(game).time == time

    {game, world} = start(penguins: 12, seals: [])
    for n <- 1..12, do: :ok = :boids.update(world, {:penguin, n}, %{pos: {143.0 + rem(n, 4) * 4, 34.0 + div(n, 4) * 6}})
    assert within(2000, fn -> PenguinTrek.score(game).message == "12 penguins are in the nest. You win!" end)
  end

  test "at the night, the game is over, also with penguins on the way" do
    {game, world} = start(penguins: 3, seals: [], night: 2)
    for n <- 1..2, do: :ok = :boids.update(world, {:penguin, n}, %{pos: {148.0 + 4 * n, 45.0}})
    :ok = :boids.update(world, {:penguin, 3}, %{pos: {20.0, 80.0}})
    assert PenguinTrek.score(game).message == "The night comes in 2 seconds."
    refute PenguinTrek.score(game).over
    assert within(3000, fn -> PenguinTrek.score(game).over end)

    assert %{safe: 2, message: "Only 2 penguins are in the nest. Change the code, and try again."} =
             PenguinTrek.score(game)
  end

  test "the terminal draws the map, the rocks, the nest, the boids and the score" do
    {game, world} = start(seals: [{87.5, 80.0}])
    rows = Terminal.draw(world, PenguinTrek.score(game))
    {map, [score]} = Enum.split(rows, 23)
    assert Enum.all?(map, &(String.length(&1) == 80))
    text = Enum.join(map)
    for letter <- ["@", "p", "S", "~", "=", ":", "O", "#"], do: assert(text =~ letter, letter)
    assert score == "In the nest: 0  Lost: 0  Time: 0  The night comes in 180 seconds."

    # watch shows the game for some seconds, or until its end.
    output = capture_io(fn -> Terminal.watch(seconds: 0.5, penguins: 3) end)
    assert output =~ "\e[H\e[2J" and output =~ "In the nest: 0"
    {time, output} = :timer.tc(fn -> capture_io(fn -> Terminal.watch(seconds: 10, penguins: 0) end) end)
    assert output =~ "Only 0 penguins are in the nest." and time < 3_000_000
  end
end
