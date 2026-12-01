defmodule BoidsExamples.Games.HillFortTest do
  # Hill Fort: the battlefield, the controls of one and of two players, a
  # wall that breaks, the squads (a leader and a relation, a squad that
  # forms again, a squad that goes around, a squad that hunts), a win and
  # a loss, with measurements. The tests use the option manual: the boids
  # move only with Director.advance/2, in steps of 0.1 second.
  use ExUnit.Case, async: false
  alias BoidsExamples.Games.HillFort
  alias BoidsExamples.Games.HillFort.Director

  @keep {2, 8}
  @places %{1 => {4, 10}, 2 => {4, 6}}

  # Start a scene in a process of its own. The scene stops with that
  # process. With no other option, no squad comes for 60 seconds.
  defp start(options) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, BoidsExamples.Scene.start(HillFort, Map.merge(%{manual: true, first: 60.0}, options))})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 10_000
    scene
  end

  defp rows(scene), do: :boids.snapshot(scene.space, :local)
  defp tank(scene, n), do: Enum.find(rows(scene), &(&1.id == {:player, n}))
  defp enemies(scene), do: Enum.filter(rows(scene), &(&1.group == :enemies))
  defp shells(scene, from), do: Enum.filter(rows(scene), &(&1.group == :shells and &1.data == from))
  defp advance(scene, seconds), do: Director.advance(scene.director, seconds)
  defp state(scene), do: GenServer.call(scene.director, :state)
  defp keys(scene, names), do: HillFort.input(scene, %{"keys" => names})
  defp pid(scene, id), do: elem(:boids.lookup(scene.space, id), 1).pid

  # Put the tank of a player at the center of a cell, in a direction (the
  # message of a new tank).
  defp put(scene, n, cell, heading) do
    :gen_boid.cast(pid(scene, {:player, n}), {:respawn, HillFort.center(cell), heading})
    advance(scene, 0.1)
  end

  # Steps of a scene until the function gives true, for some seconds at most.
  defp until(scene, seconds, fun) do
    Enum.reduce_while(1..round(seconds * 10), false, fn _n, _found ->
      advance(scene, 0.1)
      if fun.(), do: {:halt, true}, else: {:cont, false}
    end)
  end

  # The open cells that a cell reaches, step by step, on a grid.
  defp reach(grid, from) do
    Stream.iterate({[from], MapSet.new([from])}, fn {edge, seen} ->
      next = for cell <- edge, {n, _cost} <- :boids_grid.steps(grid, cell), n not in seen, uniq: true, do: n
      {next, Enum.into(next, seen)}
    end)
    |> Enum.find(fn {edge, _seen} -> edge == [] end)
    |> elem(1)
  end

  test "the battlefield has the keep in its palisade, a river with three fords, and the places of the tanks" do
    rows = HillFort.map()
    {cols, height} = HillFort.size()
    assert length(rows) == height and Enum.all?(rows, &(String.length(&1) == cols))
    assert HillFort.cells(rows, ["K"]) == [@keep]
    assert HillFort.cells(rows, ["1"]) == [@places[1]] and HillFort.cells(rows, ["2"]) == [@places[2]]
    assert length(HillFort.cells(rows, ["E"])) == 3

    # The box of the world is the box of the hexagons, near 16 by 9.
    {width, h} = HillFort.box()
    assert_in_delta width, 159.0, 0.01
    assert_in_delta width / h, 16 / 9, 0.02

    # The ring around the keep is walls; each open cell is one battlefield.
    grid = HillFort.grid(rows)
    assert Enum.all?(HillFort.around(@keep, 1) -- [@keep], &:boids_grid.blocked(grid, &1))
    open = for i <- 0..(cols - 1), j <- 0..(height - 1), not :boids_grid.blocked(grid, {i, j}), do: {i, j}
    assert MapSet.size(reach(grid, @places[1])) == length(open)

    # The river: only three fords join its two banks.
    river = HillFort.cells(rows, ["~"]) |> Enum.filter(fn {i, _j} -> i in 12..13 end)
    fords = for j <- 0..(height - 1), {12, j} not in river, do: j
    assert fords == [2, 8, 14]

    # The grid of the shots has the walls, and not the water.
    shots = HillFort.shot_grid(rows)
    refute :boids_grid.blocked(shots, {12, 5})
    assert :boids_grid.blocked(shots, {7, 8}) and :boids_grid.blocked(grid, {12, 5})

    # The centers of the page are the centers of the library.
    for cell <- [{0, 0}, {3, 1}, {25, 16}, {12, 7}] do
      {x, y} = HillFort.center(cell)
      {lx, ly} = :boids_grid.center(grid, cell)
      assert_in_delta x, lx, 1.0e-9
      assert_in_delta y, ly, 1.0e-9
    end
  end

  test "a battle starts with the tank of player 1 at its place, the fort, the waves, and the fields to the fort" do
    scene = start(%{})
    %{pos: pos, data: data} = tank(scene, 1)
    assert :boids_grid.cell(state(scene).grid, pos) == @places[1]
    assert data.armor == 2
    assert enemies(scene) == []

    status = Director.status(scene.director)
    assert Enum.map(status.r, &hd/1) == ["Wave", "Fort", "Tanks", "Enemy", "Fields"]
    assert status.x.phase == :play and status.x.wave == 1 and status.x.waves == 5
    assert status.x.fort == HillFort.fort_hits() and status.x.tanks == [3, -1]
    # The two fields that do not move: to the fort, and around the middle.
    assert status.x.made == 2 and Enum.sort(Map.keys(state(scene).fields)) == [:flank, :fort]
    assert byte_size(status.x.walls) == length(HillFort.cells(HillFort.map(), ["t", "s"]))
    assert status.x.walls =~ ~r/^2+$/
    assert IO.iodata_to_binary(:json.encode(status))

    header = BoidsExamples.Scene.header(scene)
    assert header.ground == "grass" and header.size == [26, 17] and header.keep == [2, 8]
    assert length(header.walls) == byte_size(status.x.walls) and length(header.kinds) == 9
    assert List.last(hd(header.walls)) in ["t", "s"]
    assert IO.iodata_to_binary(:json.encode(header))
  end

  test "the keys of player 1 turn the tank, move it forward and back, and shoot shells" do
    scene = start(%{})
    {x0, y0} = tank(scene, 1).pos

    # Forward: in the direction of the tank (0, along +x).
    keys(scene, ["forward"])
    advance(scene, 1.0)
    {x1, y1} = tank(scene, 1).pos
    assert x1 - x0 > 8.0 and abs(y1 - y0) < 0.1

    # Left turns the tank, at 2.8 radians each second.
    keys(scene, ["left"])
    advance(scene, 0.5)
    assert_in_delta tank(scene, 1).data.heading, 1.4, 0.15

    # Back: the other way, slower.
    keys(scene, ["back"])
    {x2, y2} = tank(scene, 1).pos
    advance(scene, 1.0)
    {x3, y3} = tank(scene, 1).pos
    assert y3 < y2 - 3.0 and abs(x3 - x2) < 1.5

    # Fire: a shell each 0.45 second, in the direction of the tank.
    keys(scene, ["fire"])
    advance(scene, 1.1)
    keys(scene, [])
    assert tank(scene, 1).data.shots == 3
    [%{vel: {vx, vy}} | _] = shells(scene, {:player, 1})
    assert_in_delta :math.atan2(vy, vx), tank(scene, 1).data.heading, 0.01
    assert_in_delta :boids_vec.norm({vx, vy}), 40.0, 0.01
  end

  test "a key of player 2 brings a second tank, and each tank takes only the keys of its player" do
    scene = start(%{})
    assert tank(scene, 2) == nil

    keys(scene, ["forward2"])
    advance(scene, 0.1)
    assert %{pos: pos} = tank(scene, 2)
    assert :boids_grid.cell(state(scene).grid, pos) == @places[2]
    assert Director.status(scene.director).x.tanks == [3, 3]
    assert ["Tanks", "3 + 3"] in Director.status(scene.director).r

    # Player 2 goes forward, and player 1 stays.
    {a, _} = tank(scene, 1).pos
    {b, _} = tank(scene, 2).pos
    advance(scene, 1.0)
    assert elem(tank(scene, 2).pos, 0) - b > 8.0
    assert_in_delta elem(tank(scene, 1).pos, 0), a, 0.01

    # The two players at one time: player 1 turns, player 2 shoots.
    keys(scene, ["left", "fire2"])
    advance(scene, 0.5)
    keys(scene, [])
    assert tank(scene, 1).data.heading > 1.0 and tank(scene, 2).data.heading == 0.0
    assert shells(scene, {:player, 2}) != [] and shells(scene, {:player, 1}) == []

    # A battle again with two players has two tanks.
    scene2 = start(%{players: 2})
    assert tank(scene2, 1) != nil and tank(scene2, 2) != nil
  end

  test "a tank does not go into the water, and a shell flies over it" do
    scene = start(%{})
    grid = state(scene).grid
    # The bank of the river, the tank in the direction of the water.
    put(scene, 1, {11, 5}, 0.0)
    keys(scene, ["forward", "fire"])

    {inside, over} =
      Enum.reduce(1..20, {0, 0}, fn _step, {inside, over} ->
        advance(scene, 0.1)
        blocked = if :boids_grid.blocked(grid, :boids_grid.cell(grid, tank(scene, 1).pos)), do: 1, else: 0
        water = Enum.count(shells(scene, {:player, 1}), &:boids_grid.blocked(grid, :boids_grid.cell(grid, &1.pos)))
        {inside + blocked, over + water}
      end)

    assert inside == 0
    assert over > 0
    # The tank slides along the edge of the water, and stays on its bank.
    {x, _y} = tank(scene, 1).pos
    assert x < elem(HillFort.center({12, 5}), 0)
  end

  test "a shell breaks a wall of timber: a new grid of the same name, and a way that opens" do
    scene = start(%{})
    wall = {7, 8}
    assert {:ok, land} = :boids.grid(scene.space, :land)
    assert :boids_grid.blocked(land, wall)
    fort = state(scene).fields.fort
    behind = HillFort.center({8, 8})
    before = :boids_field.distance(fort, behind)
    {dx, dy} = :boids_field.direction(fort, behind)
    # The way goes around the wall.
    assert abs(:math.atan2(dy, dx)) < 2.8

    # The tank at the wall, and one shell.
    put(scene, 1, {5, 8}, 0.0)
    keys(scene, ["fire"])
    advance(scene, 0.1)
    keys(scene, [])
    assert until(scene, 2.0, fn -> not Map.has_key?(state(scene).walls, wall) end)

    # The two grids of the world have the new open cell.
    {:ok, land} = :boids.grid(scene.space, :land)
    {:ok, shots} = :boids.grid(scene.space, :shots)
    refute :boids_grid.blocked(land, wall) or :boids_grid.blocked(shots, wall)
    status = Director.status(scene.director)
    assert String.at(status.x.walls, Enum.find_index(state(scene).order, &(&1 == wall))) == "0"
    assert status.x.broken == 1

    # A shorter way to the fort, straight through the cell of the wall.
    later = :boids_field.distance(state(scene).fields.fort, behind)
    assert later < before
    {dx, dy} = :boids_field.direction(state(scene).fields.fort, behind)
    assert abs(:math.atan2(dy, dx)) > 3.0

    # The tank drives through the cell of the wall.
    keys(scene, ["forward"])
    advance(scene, 1.5)
    assert elem(tank(scene, 1).pos, 0) > elem(HillFort.center(wall), 0)
  end

  test "a wall of stone cracks at the first hit, and breaks at the second" do
    scene = start(%{})
    wall = {9, 7}
    index = Enum.find_index(state(scene).order, &(&1 == wall))
    put(scene, 1, {7, 7}, 0.0)
    keys(scene, ["fire"])
    advance(scene, 0.1)
    keys(scene, [])
    assert until(scene, 1.0, fn -> state(scene).walls[wall] == :cracked end)
    assert String.at(Director.status(scene.director).x.walls, index) == "1"
    {:ok, land} = :boids.grid(scene.space, :land)
    assert :boids_grid.blocked(land, wall)

    # The next shell, after the reload of the gun.
    advance(scene, 0.5)
    keys(scene, ["fire"])
    advance(scene, 0.1)
    keys(scene, [])
    assert until(scene, 1.0, fn -> not Map.has_key?(state(scene).walls, wall) end)
    assert String.at(Director.status(scene.director).x.walls, index) == "0"
  end

  # A field is made again only when the new open cell gives a shorter
  # way through it, or when the goals of the fort change.
  test "after a wall breaks, the director makes again only the fields that the new open cell changes" do
    scene = start(%{waves: [[:hunt]], first: 0.1})
    advance(scene, 0.5)
    assert Enum.sort(Map.keys(state(scene).fields)) == [:flank, :fort, {:hunt, 1}]
    %{work: work} = state(scene)

    # The same shell as a shell of a player that hits the wall.
    break = fn cell ->
      before = state(scene)
      GenServer.cast(scene.director, {:shell, cell, {:player, 1}})
      later = state(scene)
      refute Map.has_key?(later.walls, cell)
      for {name, field} <- later.fields, field != before.fields[name], do: name
    end

    # A wall far from all the ways: no field changes.
    assert break.({18, 15}) == []
    # A wall on the way to the fort, and a wall on the way around the middle.
    assert break.({7, 8}) == [:fort]
    assert break.({6, 12}) == [:flank]
    # A wall of the palisade: the goals of the squads change.
    assert Enum.sort(break.({1, 8})) == [:flank, :fort]
    later = state(scene)
    assert later.broken == 4 and later.remade == 4 and later.skipped == 8

    # The work of a field again: about 80,000 reductions, 0.9 ms on a
    # computer.
    per_field = div(later.work - work, 4)
    assert per_field > 10_000 and per_field < 150_000, "#{per_field} reductions for each field"
  end

  test "the two tanks of a squad stay behind their leader by a relation, and apart" do
    scene = start(%{waves: [[:ram]], first: 0.1})
    advance(scene, 0.3)
    leader = {:enemy, 1, 0}
    followers = [{:enemy, 1, 1}, {:enemy, 1, 2}]
    for id <- followers, do: assert(:boids.related(scene.space, id, :follows) == [leader])
    assert Enum.sort(:boids.related_to(scene.space, leader, :follows)) == followers

    {behind, apart} =
      Enum.reduce(1..80, {[], []}, fn _step, {behind, apart} ->
        advance(scene, 0.1)
        squad = Map.new(enemies(scene), &{&1.id, &1.pos})
        lead = squad[leader]
        [a, b] = for id <- followers, do: squad[id]
        {[:boids_vec.dist(a, lead), :boids_vec.dist(b, lead) | behind], [:boids_vec.dist(a, b) | apart]}
      end)

    # After the start, the tanks stay near their leader, and apart.
    late = Enum.take(behind, 100)
    mean = Enum.sum(late) / length(late)
    # About 7.6 units on average, and 3.4 units apart at least.
    assert mean > 4.0 and mean < 10.0, "#{mean} units from the leader"
    assert Enum.min(apart) > 3.0, "#{Enum.min(apart)} units apart"
  end

  test "a squad whose leader is lost forms again under a new leader" do
    scene = start(%{waves: [[:ram]], first: 0.1})
    advance(scene, 2.0)
    leader = {:enemy, 1, 0}
    # The leader takes two hits.
    for _ <- 1..2, do: :gen_boid.cast(pid(scene, leader), {:hit, {:player, 1}})
    assert until(scene, 0.5, fn -> Enum.all?(enemies(scene), &(&1.id != leader)) end)
    advance(scene, 0.1)

    [new] = for %{id: id, data: %{role: :lead}} <- enemies(scene), do: id
    [other] = Enum.map(enemies(scene), & &1.id) -- [new]
    assert :boids.related(scene.space, other, :follows) == [new]
    assert {:flow, 3.0, _} = Enum.find(elem(:boids.boid(scene.space, new), 1).rules, &(elem(&1, 0) == :flow))
    assert state(scene).formed == 1 and state(scene).squads[1].leader == new
    assert Director.status(scene.director).x.formed == 1
    # The new leader is the tank of the squad nearest to the fort, and its
    # look has the flag.
    assert {2, _aim, 1} = HillFort.look(scene, hd(for(%{id: ^new} = row <- enemies(scene), do: row)))

    # The other tank follows the new leader.
    advance(scene, 4.0)
    squad = Map.new(enemies(scene), &{&1.id, &1.pos})
    assert :boids_vec.dist(squad[other], squad[new]) < 12.0

    # A squad with no tank is gone.
    for %{pid: pid} <- enemies(scene), _ <- 1..2, do: :gen_boid.cast(pid, {:hit, {:player, 1}})
    advance(scene, 0.3)
    assert state(scene).squads == %{}
  end

  test "a squad that goes around takes a ford at a side, and a squad that goes to the fort takes the middle ford" do
    scene = start(%{waves: [[:flank, :ram]], first: 0.1, gap: 0.5})
    [top, middle, _bottom] = state(scene).spawns
    fields = state(scene).fields
    # The ways of the two fields from their places: where they cross the river.
    crossing = fn field, from ->
      field
      |> :boids_field.path(HillFort.center(from))
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.find_value(fn [{x0, y0}, {x1, y1}] ->
        if x0 >= 79.5 and x1 < 79.5, do: y0 + (y1 - y0) * (x0 - 79.5) / (x0 - x1)
      end)
    end

    {_x, ford_middle} = HillFort.center({12, 8})
    assert abs(crossing.(fields.fort, middle) - ford_middle) < 4.0
    assert abs(crossing.(fields.flank, middle) - ford_middle) > 20.0
    assert abs(crossing.(fields.flank, top) - ford_middle) > 20.0

    length = fn path ->
      path |> Enum.chunk_every(2, 1, :discard) |> Enum.map(fn [a, b] -> :boids_vec.dist(a, b) end) |> Enum.sum()
    end

    around = length.(:boids_field.path(fields.flank, HillFort.center(middle)))
    straight = length.(:boids_field.path(fields.fort, HillFort.center(middle)))
    # The squads go: the leader that goes around crosses the river at a side.
    {_mx, my} = HillFort.center({12, 8})

    ys =
      Enum.reduce(1..400, %{}, fn _step, ys ->
        advance(scene, 0.1)

        Enum.reduce(enemies(scene), ys, fn
          %{data: %{role: :lead, kind: kind}, pos: {x, y}}, ys when x > 76 and x < 84 -> Map.put_new(ys, kind, y)
          _row, ys -> ys
        end)
      end)

    assert abs(ys.ram - my) < 6.0
    assert abs(ys.flank - my) > 20.0

    # The way around is 19 % longer, and the leaders cross the river at
    # about 1 and 31 units from the middle ford.
    assert around > straight * 1.1, "#{around} and #{straight}"
  end

  test "a squad that hunts follows the field to the nearest player, and chases a player that it sees" do
    scene = start(%{waves: [[:hunt]], first: 0.1})
    # Player 1 waits on the bank of the river, in front of the middle ford.
    put(scene, 1, {10, 8}, :math.pi())
    leader = {:enemy, 1, 0}
    advance(scene, 0.3)
    assert state(scene).cells[1] == {10, 8}

    # Out of the limit, the squad goes to the fort; in the limit, it
    # follows the field to the player.
    far = :boids_field.has_way(state(scene).fields[{:hunt, 1}], elem(:boids.lookup(scene.space, leader), 1).pos)
    assert state(scene).squads[1].field == if(far, do: {:hunt, 1}, else: :fort)
    assert until(scene, 20.0, fn -> state(scene).squads[1].field == {:hunt, 1} end)

    # It sees the player: pursue.
    assert until(scene, 20.0, fn ->
             Enum.any?(enemies(scene), &(&1.data.mode == :chase))
           end)

    chaser = Enum.find(enemies(scene), &(&1.data.mode == :chase))
    {:ok, boid} = :boids.boid(scene.space, chaser.id)
    assert Enum.any?(boid.rules, &match?({:pursue, 3.0, %{target: {:boid, {:player, 1}}}}, &1))
    d0 = :boids_vec.dist(chaser.pos, tank(scene, 1).pos)
    advance(scene, 1.0)
    d1 = :boids_vec.dist(elem(:boids.lookup(scene.space, chaser.id), 1).pos, tank(scene, 1).pos)
    # From about 29 to 22 units in one second.
    assert d1 < d0 - 2.0, "from #{d0} to #{d1} units"
  end

  test "a win: the players stop all the squads of all the waves, and a new battle starts" do
    scene = start(%{waves: [[:ram], [:ram]], first: 0.1})
    advance(scene, 0.3)

    for wave <- 1..2 do
      assert length(enemies(scene)) == 3
      for %{pid: pid} <- enemies(scene), _ <- 1..2, do: :gen_boid.cast(pid, {:hit, {:player, 1}})
      advance(scene, 0.2)
      assert enemies(scene) == []

      if wave == 1 do
        assert Director.status(scene.director).x.phase == :between
        assert until(scene, 6.0, fn -> enemies(scene) != [] end)
        assert Director.status(scene.director).x.wave == 2
      end
    end

    status = Director.status(scene.director)
    assert status.x.phase == :won and status.x.downs == [6, 0]

    HillFort.input(scene, %{"again" => true})
    status = Director.status(scene.director)
    assert status.x.phase == :play and status.x.wave == 1 and status.x.downs == [0, 0]
  end

  test "a loss: the squads that go to the fort break its walls, and shoot its keep" do
    scene = start(%{waves: [[:ram, :ram]], first: 0.1, gap: 2.0, fort: 3})
    # Player 1 waits far from the way of the squads.
    put(scene, 1, {0, 0}, 0.0)
    assert until(scene, 120.0, fn -> Director.status(scene.director).x.phase == :lost end)
    status = Director.status(scene.director)
    assert status.x.reason == :fort and status.x.fort == 0
    # The shells broke walls of the palisade first.
    # The fort with 3 hits falls after about 20 seconds.
    assert Enum.any?(HillFort.around(@keep, 1) -- [@keep], &(not Map.has_key?(state(scene).walls, &1)))
  end

  test "a loss: the players have no tanks left" do
    scene = start(%{tanks: 2, players: 2})
    hit = fn n -> :gen_boid.cast(pid(scene, {:player, n}), {:hit, :enemy}) end

    # The first hit takes a part of the armor; the tank is then safe for
    # 2 seconds, and the next hit takes the last part.
    kill = fn n ->
      hit.(n)
      advance(scene, 0.1)
      assert tank(scene, n).data.armor == 1 and tank(scene, n).data.safe
      hit.(n)
      advance(scene, 2.1)
      assert tank(scene, n).data.armor == 1
      hit.(n)
      advance(scene, 0.1)
      assert tank(scene, n).group == :wreck
    end

    # A new tank is safe for 2 seconds.
    advance(scene, 2.1)
    kill.(1)
    assert Director.status(scene.director).x.tanks == [1, 2]

    # A new tank at its place after some seconds.
    assert until(scene, 3.0, fn -> tank(scene, 1).group == :players end)
    assert :boids_grid.cell(state(scene).grid, tank(scene, 1).pos) == @places[1]

    # The last tank of player 1: player 2 plays on.
    advance(scene, 2.1)
    kill.(1)
    assert Director.status(scene.director).x.phase == :play

    kill.(2)
    assert until(scene, 3.0, fn -> tank(scene, 2).group == :players end)
    advance(scene, 2.1)
    kill.(2)

    status = Director.status(scene.director)
    assert status.x.phase == :lost and status.x.reason == :tanks and status.x.tanks == [0, 0]
  end
end
