defmodule BoidsExamples.Games.HillFortTest do
  # Hill Fort: the maze, the controls of one and of two players, a wall
  # that breaks, the costs of the walls in the fields (a squad that breaks
  # through, a squad that goes around, a tank that shoots the wall in
  # front of it, no squad that stays stuck), the squads (a leader and a
  # relation, a squad that forms again, a squad that hunts), a win and a
  # loss, with measurements. The tests use the option manual: the boids
  # move only with Director.advance/2, in steps of 0.1 second.
  use ExUnit.Case, async: false
  alias BoidsExamples.Games.HillFort
  alias BoidsExamples.Games.HillFort.Director

  @keep {1, 8}
  @places %{1 => {3, 10}, 2 => {3, 6}}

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

  # A cell with walls on two opposite sides is a way of one hexagon: the
  # open cells next to it make two groups or more around it.
  defp narrow?(grid, cell) do
    ring = for near <- HillFort.neighbors(cell), do: not :boids_grid.blocked(grid, near)
    Enum.count(Enum.zip(ring, tl(ring) ++ [hd(ring)]), fn {a, b} -> not a and b end) >= 2
  end

  test "the maze has ways of two hexagons or more, the keep behind timber, a river with three fords, and the places" do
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

    # A dense maze: about a third of the hexagons are rock, walls or water.
    count = fn chars -> length(HillFort.cells(rows, chars)) end
    assert count.(["#"]) == 67 and count.(["t"]) == 25 and count.(["s"]) == 16 and count.(["~"]) == 20
    assert count.(["#", "t", "s", "~", "K"]) / (cols * height) > 0.28

    # No way of one hexagon: a tank that steers freely sticks in it.
    grid = HillFort.grid(rows)
    open = for i <- 0..(cols - 1), j <- 0..(height - 1), not :boids_grid.blocked(grid, {i, j}), do: {i, j}
    assert Enum.filter(open, &narrow?(grid, &1)) == []

    # The keep: rock behind it, and a palisade of timber in front of it.
    palisade = HillFort.neighbors(@keep) |> Enum.filter(&(&1 in HillFort.cells(rows, ["t"])))
    assert length(palisade) == 3
    assert HillFort.goals(rows, @keep) |> Enum.sort() == Enum.sort(palisade)

    # Each open cell is in one maze when the walls break; rock and water
    # never break.
    hard = :boids_grid.set_cost(HillFort.cost_grid(rows), HillFort.cells(rows, ["#", "~", "K"]), :blocked)
    assert MapSet.subset?(MapSet.new(open), reach(hard, {24, 8}))

    # The river: only three fords join its two banks.
    river = HillFort.cells(rows, ["~"]) |> Enum.filter(fn {i, _j} -> i == 12 end)
    assert for(j <- 0..(height - 1), {12, j} not in river, do: j) == [0, 1, 7, 8, 9, 15, 16]

    # The grid of the shots has the walls and the rock, and not the water.
    shots = HillFort.shot_grid(rows)
    refute :boids_grid.blocked(shots, {12, 5})

    assert :boids_grid.blocked(shots, {8, 7}) and :boids_grid.blocked(shots, {6, 2}) and
             :boids_grid.blocked(grid, {12, 5})

    # The water does not hide a tank from a tank, and the rock does.
    assert :boids_grid.terrain(grid, {12, 5}).opacity == 0.0
    assert :boids_grid.terrain(grid, {8, 7}).opacity == 1.0
    open? = fn cell -> :boids_grid.walkable(grid, :boids_grid.center(grid, cell)) end
    j = Enum.find(0..(height - 1), fn j -> {12, j} in river and open?.({11, j}) and open?.({14, j}) end)
    assert :boids_grid.clarity(grid, :boids_grid.center(grid, {11, j}), :boids_grid.center(grid, {14, j})) == 1.0

    # The centers of the page are the centers of the library.
    for cell <- [{0, 0}, {3, 1}, {25, 16}, {12, 7}] do
      {x, y} = HillFort.center(cell)
      {lx, ly} = :boids_grid.center(grid, cell)
      assert_in_delta x, lx, 1.0e-9
      assert_in_delta y, ly, 1.0e-9
    end
  end

  # In the fields of the enemy a wall is a cost: the time to break it.
  # Rock, water and the keep are blocked, and are never on a way.
  test "in the fields of the enemy, a wall of timber costs 4, a wall of stone 7, and rock is blocked" do
    rows = HillFort.map()
    costs = HillFort.cost_grid(rows)
    assert :boids_grid.cost(costs, {8, 7}) == 4.0 and :boids_grid.cost(costs, {9, 5}) == 7.0
    assert :boids_grid.blocked(costs, {6, 2}) and :boids_grid.blocked(costs, {12, 5})
    assert :boids_grid.cost(costs, {10, 7}) == 1.0
    # The blocked cells of the grid of a field: the rock, the water and the keep.
    {cols, height} = HillFort.size()
    blocked = for i <- 0..(cols - 1), j <- 0..(height - 1), :boids_grid.blocked(costs, {i, j}), do: {i, j}
    assert Enum.sort(blocked) == Enum.sort(HillFort.cells(rows, ["#", "~", "K"]))

    # The gate of stone of the bailey, between rock: the way from out of
    # the bailey (3, 3) pays its cost, and costs 6.66 more than the way
    # from the cell behind the gate (3, 5), as with rock of the cost 100.
    # Before the fix of the fields on hexagons, a way went along the edge
    # between the rock and the stone, and paid only the ground (2.7).
    field = :boids_field.new(costs, HillFort.goals(rows, @keep))
    out = :boids_field.distance(field, HillFort.center({3, 3}))
    inside = :boids_field.distance(field, HillFort.center({3, 5}))
    assert out - inside > 6.0

    hard = :boids_grid.set_cost(costs, HillFort.cells(rows, ["#", "~", "K"]), 100)
    high = :boids_field.new(hard, HillFort.goals(rows, @keep))

    high_cost =
      :boids_field.distance(high, HillFort.center({3, 3})) - :boids_field.distance(high, HillFort.center({3, 5}))

    assert_in_delta out - inside, high_cost, 0.01

    # Rock has no way: a tank never takes it for the wall in front of it.
    assert :boids_field.distance(field, HillFort.center({6, 2})) == :infinity
  end

  test "the keys of player 1 turn the tank, move it forward and back, and shoot shells" do
    scene = start(%{})
    # The middle ford: room on each side.
    put(scene, 1, {10, 8}, 0.0)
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

    # Player 2 goes forward in the middle of the maze, and player 1 stays.
    put(scene, 1, {10, 8}, 0.0)
    put(scene, 2, {9, 7}, 0.0)
    keys(scene, ["forward2"])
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

    # A shell of a player hits only the enemy: the other player is in its way.
    put(scene, 1, {10, 8}, 0.0)
    put(scene, 2, {13, 8}, 0.0)
    keys(scene, ["fire"])
    advance(scene, 0.5)
    keys(scene, [])
    assert tank(scene, 2).data.armor == 3

    # A battle again with two players has two tanks.
    scene2 = start(%{players: 2})
    assert tank(scene2, 1) != nil and tank(scene2, 2) != nil
  end

  test "a tank does not go into the water, and a shell flies over it" do
    scene = start(%{})
    grid = state(scene).grid
    # The bank of the river, the tank in the direction of the water.
    put(scene, 1, {10, 6}, 0.0)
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
    {x, _y} = tank(scene, 1).pos
    assert x < elem(HillFort.center({12, 6}), 0)
  end

  test "a shell of a player breaks a wall of timber: a new grid of the same name, and a way that opens" do
    scene = start(%{})
    wall = {8, 7}
    assert {:ok, land} = :boids.grid(scene.space, :land)
    assert :boids_grid.blocked(land, wall)
    fort = state(scene).fields.fort
    behind = HillFort.center({9, 7})
    before = :boids_field.distance(fort, behind)

    # The tank at the wall, and one shell.
    put(scene, 1, {10, 7}, :math.pi())
    keys(scene, ["fire"])
    advance(scene, 0.1)
    keys(scene, [])
    assert until(scene, 2.0, fn -> not Map.has_key?(state(scene).walls, wall) end)

    # The two grids of the world have the new open cell, and the grid of
    # the fields its cost of the ground.
    {:ok, land} = :boids.grid(scene.space, :land)
    {:ok, shots} = :boids.grid(scene.space, :shots)
    refute :boids_grid.blocked(land, wall) or :boids_grid.blocked(shots, wall)
    assert :boids_grid.cost(state(scene).costs, wall) == 1.0
    status = Director.status(scene.director)
    assert String.at(status.x.walls, Enum.find_index(state(scene).order, &(&1 == wall))) == "0"
    assert status.x.broken == 1 and state(scene).breached == 0

    # A cheaper way to the fort, through the cell of the wall.
    later = :boids_field.distance(state(scene).fields.fort, behind)
    assert later < before - 2.0

    # The tank drives through the cell of the wall.
    keys(scene, ["forward"])
    advance(scene, 1.5)
    assert elem(tank(scene, 1).pos, 0) < elem(HillFort.center(wall), 0)
  end

  test "a wall of stone cracks at the first hit, and breaks at the second; rock does not break" do
    scene = start(%{})
    wall = {17, 7}
    index = Enum.find_index(state(scene).order, &(&1 == wall))
    put(scene, 1, {15, 7}, 0.0)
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

    # Rock: the shells stop at it, and it stays.
    put(scene, 1, {10, 13}, 0.0)
    keys(scene, ["fire"])
    advance(scene, 2.0)
    keys(scene, [])
    {:ok, land} = :boids.grid(scene.space, :land)
    assert :boids_grid.blocked(land, {11, 13}) and state(scene).broken == 1
  end

  # A field is made again only when the new open cell gives a cheaper way
  # through it; at once, then at most once in 2 seconds.
  test "after a wall breaks, the director makes again only the fields that the new open cell changes" do
    scene = start(%{})
    assert Enum.sort(Map.keys(state(scene).fields)) == [:flank, :fort]
    %{work: work} = state(scene)

    # The same shell as a shell of a player that hits the wall; then the
    # second of the director.
    break = fn cell ->
      before = state(scene)
      GenServer.cast(scene.director, {:shell, cell, {:player, 1}})
      refute Map.has_key?(state(scene).walls, cell)
      advance(scene, 2.0)
      later = state(scene)
      for {name, field} <- later.fields, field != before.fields[name], do: name
    end

    # A fence far from the ways to the fort, and a cover of the camp.
    assert break.({8, 0}) == [:flank]
    assert break.({23, 6}) == [:flank]
    # The gate of the camp: on the ways to the fort only.
    assert break.({20, 9}) == [:fort]
    # The wall of the bailey in front of the rock: on the ways to the fort
    # only. Behind it, the rock is blocked: the cell gives no way to the
    # squads that go around (with rock of the cost 100, a way through the
    # rock changed their field too).
    assert break.({5, 8}) == [:fort]
    later = state(scene)
    assert later.broken == 4 and later.changes == 4 and later.remade == 4 and later.skipped == 4

    # Two walls at one time: one field again for the two.
    GenServer.cast(scene.director, {:shell, {8, 7}, {:player, 1}})
    GenServer.cast(scene.director, {:shell, {8, 6}, {:player, 1}})
    advance(scene, 2.0)
    final = state(scene)
    assert final.broken == 6 and final.changes - later.changes > final.remade - later.remade

    # The work of a field again: about 50,000 reductions on this map.
    per_field = div(final.work - work, final.remade)
    assert per_field > 10_000 and per_field < 150_000, "#{per_field} reductions for each field"
  end

  # The fields from the camp: the way to the fort goes around the gate of
  # the camp (the way around costs less than the timber), and through the
  # gate of the bailey and the palisade (the ways around cost more).
  test "a squad goes around a wall when the way around costs less, and breaks through it when not" do
    rows = HillFort.map()
    costs = HillFort.cost_grid(rows)
    goals = HillFort.goals(rows, @keep)
    field = :boids_field.new(costs, goals)
    grid = HillFort.grid(rows)

    crossed = fn field, from ->
      field
      |> :boids_field.path(HillFort.center(from))
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.flat_map(fn [a, b] ->
        n = max(round(:boids_vec.dist(a, b) / 0.5), 1)
        for k <- 0..n, do: :boids_grid.cell(grid, :boids_vec.add(a, :boids_vec.scale(:boids_vec.sub(b, a), k / n)))
      end)
      |> Enum.dedup()
      |> Enum.filter(&(&1 in HillFort.cells(rows, ["t", "s"])))
      |> Enum.uniq()
    end

    gate = for j <- 6..10, do: {20, j}
    walls = crossed.(field, {24, 8})
    assert Enum.all?(gate, &(&1 not in walls))
    assert {5, 10} in walls and Enum.any?(goals, &(&1 in walls))

    # With no cost, the way goes through the gate of the camp, and it is
    # shorter: the timber (4) costs more than the way around.
    open = :boids_field.new(:boids_grid.set_cost(costs, gate, 1), goals)
    assert Enum.any?(gate, &(&1 in crossed.(open, {24, 8})))
    around = :boids_field.distance(field, HillFort.center({24, 8}))
    through = :boids_field.distance(open, HillFort.center({24, 8}))
    assert through < around and around < through + HillFort.costs().timber

    # A squad from the middle of the camp: it does not shoot the gate of
    # the camp, and it breaks the gate of the bailey and the palisade.
    scene = start(%{waves: [[:ram]], first: 0.1, fort: 1000})
    put(scene, 1, {0, 0}, 0.0)

    assert until(scene, 60.0, fn ->
             Enum.any?(enemies(scene), &(:boids_vec.dist(&1.pos, HillFort.center(@keep)) < 7.5))
           end)

    assert Enum.all?(gate, &Map.has_key?(state(scene).walls, &1))
    refute Enum.all?([{5, 9}, {5, 10}], &Map.has_key?(state(scene).walls, &1))
    assert state(scene).breached >= 2
  end

  test "a tank whose way goes into a wall stops, shoots the wall in front of it, and goes on when it breaks" do
    # A squad that goes around the middle: its way goes through the gate
    # of stone of the bailey (two hits).
    scene = start(%{waves: [[:flank]], first: 0.1, fort: 1000})
    put(scene, 1, {12, 8}, 0.0)
    stone = HillFort.cells(HillFort.map(), ["s"])
    at_stone = fn -> Enum.find(enemies(scene), &(&1.data.mode == :breach and &1.data.wall in stone)) end

    # The first tank that stops at a wall of stone.
    assert until(scene, 40.0, fn -> at_stone.() != nil end)
    %{id: id, data: %{wall: wall}, pos: pos} = at_stone.()
    assert :boids_vec.dist(pos, HillFort.center(wall)) <= 4.5

    # While the wall stands, the tank stays at it, and its turret turns to
    # it. The shells of the enemy break the wall.
    tank = fn -> Enum.find(enemies(scene), &(&1.id == id)) end

    aims =
      Enum.reduce_while(1..100, [], fn _step, aims ->
        if Map.has_key?(state(scene).walls, wall) do
          %{pos: still, data: data} = tank.()
          assert :boids_vec.dist(pos, still) < 2.0
          {wx, wy} = :boids_vec.sub(HillFort.center(wall), still)
          advance(scene, 0.1)
          {:cont, [abs(HillFort.wrap_angle(:math.atan2(wy, wx) - data.aim)) | aims]}
        else
          {:halt, aims}
        end
      end)

    refute Map.has_key?(state(scene).walls, wall)
    assert state(scene).breached >= 1
    assert aims != [] and hd(aims) < 0.3

    # The tank goes on.
    %{pos: still} = tank.()
    advance(scene, 2.0)
    %{pos: later, data: data} = tank.()
    assert data.wall != wall
    assert :boids_vec.dist(later, still) > 3.0
  end

  # Each kind of squad from each place of the camp comes into the bailey
  # of the fort. A tank that does not move for 8 seconds, out of the
  # bailey, while no tank of its squad shoots a wall in front of it, is
  # stuck.
  test "no squad stays stuck in the maze: each one comes into the bailey of the fort in 60 seconds" do
    scene = start(%{waves: [[:ram, :flank, :hunt, :flank, :hunt, :hunt]], first: 0.1, gap: 0.5, fort: 1000})
    # The bailey: in its walls.
    bailey? = fn pos -> match?({i, j} when i <= 4 and j in 5..11, :boids_grid.cell(state(scene).grid, pos)) end

    {arrived, stuck, _seen} =
      Enum.reduce(1..600, {MapSet.new(), [], %{}}, fn step, {arrived, stuck, seen} ->
        advance(scene, 0.1)
        tanks = enemies(scene)

        arrived =
          Enum.reduce(tanks, arrived, fn t, acc -> if bailey?.(t.pos), do: MapSet.put(acc, t.data.squad), else: acc end)

        if rem(step, 10) == 0 do
          seen = Map.new(tanks, &{&1.id, [&1.pos | Map.get(seen, &1.id, [])]})

          stuck =
            stuck ++
              for t <- tanks,
                  [now | old] = seen[t.id],
                  length(old) >= 8,
                  :boids_vec.dist(now, Enum.at(old, 7)) < 1.0,
                  not Enum.any?(tanks, &(&1.data.squad == t.data.squad and &1.data.mode == :breach)),
                  not bailey?.(now),
                  do: {t.id, :boids_grid.cell(state(scene).grid, now)}

          {arrived, stuck, seen}
        else
          {arrived, stuck, seen}
        end
      end)

    assert stuck == []
    assert MapSet.to_list(arrived) |> Enum.sort() == [1, 2, 3, 4, 5, 6]
  end

  test "a battle starts with the tank of player 1 at its place, the fort, the waves, and the fields to the fort" do
    scene = start(%{})
    %{pos: pos, data: data} = tank(scene, 1)
    assert :boids_grid.cell(state(scene).grid, pos) == @places[1]
    assert data.armor == 3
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
    assert header.ground == "grass" and header.size == [26, 17] and header.keep == [1, 8]
    assert length(header.walls) == byte_size(status.x.walls) and length(header.kinds) == 9
    assert List.last(hd(header.walls)) in ["t", "s"]
    assert IO.iodata_to_binary(:json.encode(header))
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

  test "a squad that hunts follows the field to the nearest player, and chases a player that it sees" do
    scene = start(%{waves: [[:hunt]], first: 0.1})
    # Player 1 waits in the middle of the maze, at the middle ford.
    put(scene, 1, {12, 8}, :math.pi())
    leader = {:enemy, 1, 0}
    advance(scene, 0.3)
    assert state(scene).cells[1] == {12, 8}

    # Far from the player (a cost of more than the nose), the squad goes
    # to the fort; near it, it follows the field to the player.
    cost = :boids_field.distance(state(scene).fields[{:hunt, 1}], elem(:boids.lookup(scene.space, leader), 1).pos)
    assert state(scene).squads[1].field == if(cost <= HillFort.nose(), do: {:hunt, 1}, else: :fort)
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
    assert until(scene, 150.0, fn -> Director.status(scene.director).x.phase == :lost end)
    status = Director.status(scene.director)
    assert status.x.reason == :fort and status.x.fort == 0
    # The shells broke a wall of the palisade first.
    # The fort with 3 hits falls after about 30 seconds.
    assert Enum.any?(HillFort.around(@keep, 1) -- [@keep], &(not Map.has_key?(state(scene).walls, &1)))
  end

  test "a loss: the players have no tanks left" do
    scene = start(%{tanks: 2, players: 2})
    hit = fn n -> :gen_boid.cast(pid(scene, {:player, n}), {:hit, :enemy}) end

    # A hit takes a part of the armor (3 parts); the tank is then safe for
    # 2 seconds: a hit in that time does nothing. The last hit makes a wreck.
    kill = fn n ->
      hit.(n)
      advance(scene, 0.1)
      assert tank(scene, n).data.armor == 2 and tank(scene, n).data.safe
      hit.(n)
      advance(scene, 2.1)
      assert tank(scene, n).data.armor == 2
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
