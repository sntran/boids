defmodule BoidsExamples.Games.HedgeRunTest do
  # Hedge Run: the mazes, the controls of the mouse, the seeds, a win and a
  # loss, and a test for each rule of the library that the cats show, with
  # a measurement. The tests use the option manual: the animals move only
  # with Director.advance/2, in steps of 0.1 second.
  use ExUnit.Case, async: false
  alias BoidsExamples.Games.HedgeRun
  alias BoidsExamples.Games.HedgeRun.{Cat, Director}

  # Start a scene in a process of its own. The scene stops with that process.
  defp start(options) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, BoidsExamples.Scene.start(HedgeRun, Map.merge(%{manual: true, seed: 11}, options))})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 10_000
    scene
  end

  defp rows(scene), do: :boids.snapshot(scene.space, :local)
  defp mouse(scene), do: Enum.find(rows(scene), &(&1.group == :mouse))
  defp cat(scene, kind), do: Enum.find(rows(scene), &match?(%{group: :cats, data: %{kind: ^kind}}, &1))
  defp advance(scene, seconds), do: Director.advance(scene.director, seconds)
  defp state(scene), do: GenServer.call(scene.director, :state)
  defp input(scene, message), do: HedgeRun.input(scene, message)

  # The maze of the first garden with changes: a list of {column, row from
  # the top, character}. With `bare: true`, the paths have no seeds.
  defp maze(changes, options \\ []) do
    rows = HedgeRun.garden(1).rows
    rows = if options[:bare], do: Enum.map(rows, &String.replace(&1, ".", " ")), else: rows

    Enum.reduce(changes, rows, fn {column, row, char}, rows ->
      List.update_at(rows, row, fn text ->
        String.slice(text, 0, column) <> char <> String.slice(text, (column + 1)..-1//1)
      end)
    end)
  end

  # A cell of the world from a column and a row of the text of a maze.
  defp at(column, row), do: {column, HedgeRun.size() |> elem(1) |> Kernel.-(1 + row)}

  # Steps of a scene until the function gives true, for some seconds at most.
  defp until(scene, seconds, fun) do
    Enum.reduce_while(1..round(seconds * 10), false, fn _n, _found ->
      advance(scene, 0.1)
      if fun.(), do: {:halt, true}, else: {:cont, false}
    end)
  end

  test "a garden has the mouse in its nest, four cats in their dens, the seeds and the berries" do
    scene = start(%{})
    plan = state(scene).plan
    assert HedgeRun.cell(mouse(scene).pos) == plan.nest

    for kind <- Cat.kinds() do
      assert %{pos: pos, data: %{mode: _}} = cat(scene, kind)
      assert HedgeRun.cell(pos) == plan.dens[kind]
    end

    status = Director.status(scene.director)
    assert Enum.map(status.r, &hd/1) == ["Garden", "Seeds", "Lives", "Berry", "Fields"]
    assert status.x.phase == :play and status.x.left == 182 and length(status.x.berries) == 4
    assert status.x.lives == 3 and status.x.garden == 1 and status.x.gardens == 3
    # The two fields that move: one to the mouse, one in front of it.
    assert status.x.made == 2
    # A map of 27 x 15 cells: 102 hexadecimal digits.
    assert byte_size(status.x.seeds) == 102 and byte_size(status.x.scent) == 102
    assert IO.iodata_to_binary(:json.encode(status))

    header = BoidsExamples.Scene.header(scene)
    assert header.ground == "grass" and header.cell == HedgeRun.cell_size()
    assert length(header.gardens) == 3 and length(header.kinds) == 7
    assert hd(header.gardens).nest == Tuple.to_list(plan.nest)
    assert IO.iodata_to_binary(:json.encode(header))
  end

  test "each maze is a closed garden with no dead end, and the loop of the warden is on its paths" do
    {cols, rows} = HedgeRun.size()

    for garden <- HedgeRun.gardens() do
      assert length(garden.rows) == rows and Enum.all?(garden.rows, &(String.length(&1) == cols))
      grid = HedgeRun.grid(garden.rows)
      open = for i <- 0..(cols - 1), j <- 0..(rows - 1), HedgeRun.open?(grid, {i, j}), do: {i, j}
      # Hedges all around.
      assert Enum.all?(open, fn {i, j} -> i > 0 and j > 0 and i < cols - 1 and j < rows - 1 end)

      for char <- ["M", "T", "A", "P", "W"], do: assert(length(HedgeRun.cells(garden.rows, [char])) == 1)

      # Each open cell has 2 open neighbors or more, and all are one maze.
      ways = fn cell -> Enum.filter(HedgeRun.dirs(), &HedgeRun.open?(grid, HedgeRun.step(cell, &1))) end
      assert Enum.all?(open, &(length(ways.(&1)) >= 2)), garden.name

      reached =
        Stream.iterate({[hd(open)], MapSet.new([hd(open)])}, fn {edge, seen} ->
          next = for cell <- edge, dir <- ways.(cell), (n = HedgeRun.step(cell, dir)) not in seen, uniq: true, do: n
          {next, Enum.into(next, seen)}
        end)
        |> Enum.find(fn {edge, _seen} -> edge == [] end)
        |> elem(1)

      assert MapSet.size(reached) == length(open), garden.name

      # The loop of the warden: straight parts on open cells, and its den on it.
      corners = for corner <- garden.path, do: HedgeRun.from_top(corner, garden.rows)
      for {{i0, j0}, {i1, j1}} <- Enum.zip(corners, tl(corners) ++ [hd(corners)]), do: assert(i0 == i1 or j0 == j1)
      assert Enum.all?(HedgeRun.path_cells(corners), &HedgeRun.open?(grid, &1))
      assert hd(HedgeRun.cells(garden.rows, ["W"])) in HedgeRun.path_cells(corners)
    end
  end

  test "an arrow moves the mouse along the path, and a key before a crossing turns it at the crossing" do
    scene = start(%{cats: []})
    {x0, y0} = mouse(scene).pos

    # Down from the nest: the mouse runs on to the hedge, in the middle of the path.
    input(scene, %{"keys" => ["down"]})
    advance(scene, 0.5)
    {x1, y1} = mouse(scene).pos
    assert y1 < y0 - 4 and abs(x1 - x0) < 0.01
    assert mouse(scene).data.dir == :down

    # The keys go up: the mouse runs on. Left is a hedge here: the mouse
    # turns at the next crossing (the row 9 of the text).
    input(scene, %{"keys" => []})
    input(scene, %{"keys" => ["down", "left"]})
    advance(scene, 0.5)
    assert mouse(scene).data.dir == :left
    {_x, y} = mouse(scene).pos
    {_cx, cy} = HedgeRun.center(at(13, 9))
    assert abs(y - cy) < 0.6

    # Back at once, with a swipe.
    input(scene, %{"go" => "right"})
    advance(scene, 0.2)
    assert mouse(scene).data.dir == :right and elem(mouse(scene).vel, 0) > 0

    # The mouse stops at a hedge, at the center of its cell.
    advance(scene, 3)
    assert :boids_vec.norm(mouse(scene).vel) < 0.1
    assert :boids_vec.dist(mouse(scene).pos, HedgeRun.center(HedgeRun.cell(mouse(scene).pos))) < 0.2

    # Bad input does nothing.
    for message <- [%{"keys" => ["jump"]}, %{"go" => "far"}, %{"next" => true}, %{"keys" => "down"}, %{}],
        do: input(scene, message)

    assert Director.status(scene.director).x.phase == :play
  end

  test "the mouse eats the seed of each cell that it goes into" do
    scene = start(%{cats: []})
    left = Director.status(scene.director).x.left
    input(scene, %{"keys" => ["down"]})
    advance(scene, 2)
    # Down from the nest to the hedge: 4 cells with a seed.
    status = Director.status(scene.director)
    assert status.x.left == left - 4
    assert Enum.at(status.r, 1) == ["Seeds", left - 4]
  end

  test "a win: all the seeds of a garden opens the next garden, and all the gardens end the game" do
    # Two seeds above the nest.
    rows = maze([{13, 6, "."}, {13, 5, "."}], bare: true)
    path = HedgeRun.garden(1).path
    scene = start(%{cats: [], rows: rows, path: path})
    input(scene, %{"keys" => ["up"]})
    assert until(scene, 3, fn -> state(scene).phase == :cleared end)
    # The world stops, and the button opens the next garden.
    pos = mouse(scene).pos
    advance(scene, 0.5)
    assert mouse(scene).pos == pos
    input(scene, %{"next" => true})
    assert %{phase: :play, number: 2} = state(scene)

    scene = start(%{cats: [], rows: rows, path: path, garden: 3})
    input(scene, %{"keys" => ["up"]})
    assert until(scene, 3, fn -> state(scene).phase == :won end)
    assert Director.status(scene.director).x.phase == :won
    input(scene, %{"next" => true})
    assert %{phase: :play, number: 1, lives: 3} = state(scene)
  end

  test "a loss: a cat catches the mouse 3 times" do
    # The den of the tracker is 2 cells above the nest.
    rows = maze([{1, 1, "."}, {13, 5, "T"}])
    scene = start(%{cats: [:tracker], rows: rows})
    assert until(scene, 3, fn -> state(scene).phase == :caught end)
    assert state(scene).lives == 2
    # After the pause, the mouse is in its nest and the cat in its den.
    assert until(scene, 2, fn -> state(scene).phase == :play end)
    advance(scene, 0.1)
    assert HedgeRun.cell(mouse(scene).pos) == state(scene).plan.nest
    assert :boids_vec.dist(cat(scene, :tracker).pos, HedgeRun.center(at(13, 5))) < 2.5

    assert until(scene, 10, fn -> state(scene).phase == :lost end)
    assert %{lives: 0, caught: 3} = state(scene)
    # The keys do nothing after the end, and the button starts the garden again.
    input(scene, %{"keys" => ["down"]})
    input(scene, %{"next" => true})
    assert %{phase: :play, number: 1, lives: 3} = state(scene)
  end

  # --- The rules of the library -------------------------------------------------

  test "flow: the tracker follows the field of the scent, made again only when the cell of the mouse changes" do
    scene = start(%{cats: [:tracker], noses: {60, 14}})
    {:ok, field} = :boids.field(scene.space, :scent)
    den = cat(scene, :tracker).pos
    way = :boids_field.distance(field, den) * HedgeRun.cell_size()

    # The tracker comes the shortest way around the hedges: the time of the
    # catch is near the time of that way at its speed.
    assert until(scene, 20, fn -> state(scene).phase == :caught end)
    time = state(scene).clock
    fastest = way / (11.0 * 0.8)
    assert time < fastest * 1.25, "#{time} s for a way of #{way} units"

    # A mouse that does not move makes no new field.
    scene = start(%{cats: []})
    made = state(scene).made
    advance(scene, 2)
    assert state(scene).made == made

    # A mouse that runs 4 cells: 4 new fields to the mouse, and fewer than 4
    # in front of it. 20 steps make 8 fields or fewer, not 40.
    input(scene, %{"keys" => ["down"]})
    advance(scene, 2)
    assert (state(scene).made - made) in 4..8
    assert state(scene).mouse_cell == at(13, 11)
  end

  test "flow: the limit of a field is the nose of the tracker, with a window of the maze" do
    scene = start(%{})
    %{grid: grid, plan: plan} = state(scene)
    {nose, _} = plan.noses
    {:ok, field} = :boids.field(scene.space, :scent)
    {cols, rows} = HedgeRun.size()
    open = for i <- 0..(cols - 1), j <- 0..(rows - 1), HedgeRun.open?(grid, {i, j}), do: {i, j}
    smell = Enum.filter(open, &:boids_field.has_way(field, HedgeRun.center(&1)))
    # The cells in the nose: fewer than the open cells, each with a cost of
    # the nose or less.
    assert length(smell) < length(open)
    assert Enum.all?(smell, &(:boids_field.distance(field, HedgeRun.center(&1)) <= nose))
    # The tracker in its den is out of the nose: it smells nothing, and wanders.
    advance(scene, 0.3)
    assert cat(scene, :tracker).data.mode == :roam

    # The limit makes a field smaller and faster than the field of all the
    # maze. The maze is small, so the window of a field is all the maze for
    # a goal in its middle, but not for a goal near a side. The
    # measurement: the mean for a goal in each open cell.
    work = fn fun ->
      {:reductions, r0} = Process.info(self(), :reductions)
      result = fun.()
      {:reductions, r1} = Process.info(self(), :reductions)
      {result, r1 - r0}
    end

    sizes =
      for goal <- open do
        {small, r_small} = work.(fn -> :boids_field.new(grid, [goal], %{limit: nose}) end)
        {all, r_all} = work.(fn -> :boids_field.new(grid, [goal]) end)
        {:erlang.external_size(small), :erlang.external_size(all), r_small, r_all}
      end

    mean = fn n -> Enum.sum(for size <- sizes, do: elem(size, n)) / length(sizes) end
    assert mean.(0) < mean.(1) * 0.97, "#{mean.(0)} bytes with the limit, #{mean.(1)} with no limit"
    assert mean.(2) < mean.(3) * 0.9, "#{mean.(2)} reductions with the limit, #{mean.(3)} with no limit"
    assert :boids_field.size(hd(for(goal <- [plan.nest], do: :boids_field.new(grid, [goal])))) == {cols, rows}
  end

  test "flow: the ambusher follows a field to the cell in front of the mouse" do
    grid = HedgeRun.grid(HedgeRun.garden(1).rows)
    # Down from the nest: 4 cells, straight on at the crossing.
    assert HedgeRun.ahead(grid, at(13, 7), :down, 4) == at(13, 11)
    # Along a corridor with one way on, the way turns with the corridor.
    assert HedgeRun.ahead(grid, at(13, 11), :left, 4) == at(11, 13)
    # No direction: the cell of the mouse.
    assert HedgeRun.ahead(grid, at(13, 7), nil, 4) == at(13, 7)

    scene = start(%{cats: [:ambusher], noses: {22, 60}})
    input(scene, %{"keys" => ["down"]})
    advance(scene, 0.2)
    {:ok, field} = :boids.field(scene.space, :ahead)
    assert :boids_field.goals(field) == [at(13, 11)]
    # The ambusher comes to that cell, the shortest way: 2.5 cells or more
    # in 2 seconds.
    d0 = :boids_field.distance(field, cat(scene, :ambusher).pos)
    advance(scene, 2)
    {:ok, field} = :boids.field(scene.space, :ahead)
    d1 = :boids_field.distance(field, cat(scene, :ambusher).pos)
    assert cat(scene, :ambusher).data.mode == :scent
    assert d0 - d1 > 2.5, "#{d0 - d1} cells in 2 seconds"
  end

  test "wander and pursue: the prowler wanders, and chases the mouse when it sees it near" do
    scene = start(%{cats: [:prowler]})

    cells =
      for _ <- 1..30 do
        advance(scene, 0.5)
        HedgeRun.cell(cat(scene, :prowler).pos)
      end

    # It wanders: it goes to many cells, and it does not chase a mouse that is far.
    assert length(Enum.uniq(cells)) >= 10

    for _ <- 1..5 do
      advance(scene, 0.1)
      assert cat(scene, :prowler).data.mode == :wander
    end

    # Its den 3 cells below the nest, on the same path: it sees the mouse and chases it.
    rows = maze([{25, 13, "."}, {13, 10, "P"}])
    scene = start(%{cats: [:prowler], rows: rows})
    advance(scene, 0.2)
    assert cat(scene, :prowler).data.mode == :chase
    assert until(scene, 3, fn -> state(scene).phase == :caught end)
    assert state(scene).clock < 2.5
  end

  test "follow: the warden patrols its loop, and leaves it to chase the mouse that it sees" do
    scene = start(%{cats: [:warden]})
    path = for corner <- state(scene).plan.corners, do: HedgeRun.center(corner)

    samples =
      for _ <- 1..100 do
        advance(scene, 0.2)
        %{pos: pos, data: %{mode: mode}} = cat(scene, :warden)
        {Cat.off_path(pos, path), mode, HedgeRun.cell(pos)}
      end

    # On its loop all the time, and around the corners of the loop.
    assert Enum.all?(samples, fn {_off, mode, _cell} -> mode == :patrol end)
    offs = for {off, _, _} <- samples, do: off
    assert Enum.sum(offs) / length(offs) < 0.6 and Enum.max(offs) < 2.5
    visited = MapSet.new(for {_, _, cell} <- samples, do: cell)
    assert Enum.count(state(scene).plan.corners, &(&1 in visited)) >= 2

    # The nest on its loop, in front of it: it chases the mouse.
    rows = maze([{13, 7, "."}, {1, 7, "M"}])
    scene = start(%{cats: [:warden], rows: rows})
    assert until(scene, 2, fn -> cat(scene, :warden).data.mode == :chase end)
    # The mouse is gone from its sight: back to its loop, then it patrols.
    with {:ok, %{pid: pid}} <- :boids.lookup(scene.space, :mouse),
         do: :gen_boid.cast(pid, {:reset, HedgeRun.center(at(13, 5))})

    assert until(scene, 1, fn -> cat(scene, :warden).data.mode != :chase end)
    assert until(scene, 5, fn -> cat(scene, :warden).data.mode == :patrol end)
  end

  test "evade: after a berry, the cats run from the mouse, and a cat that the mouse catches goes to its den" do
    # A berry above the nest, and the den of the tracker 4 cells below it.
    rows = maze([{13, 6, "o"}, {1, 1, "."}, {13, 11, "T"}])
    scene = start(%{cats: [:tracker], rows: rows, berry: 3.0, noses: {60, 14}})
    advance(scene, 0.5)
    input(scene, %{"keys" => ["up"]})
    assert until(scene, 1, fn -> state(scene).fright > 0 end)
    assert Director.status(scene.director).r |> Enum.at(3) |> List.last() =~ " s"
    assert cat(scene, :tracker).data.mode == :flee
    # The cat runs from the mouse: in 0.5 second, its distance to the mouse
    # grows by 2 units or more.
    d0 = :boids_vec.dist(cat(scene, :tracker).pos, mouse(scene).pos)
    advance(scene, 0.5)
    d1 = :boids_vec.dist(cat(scene, :tracker).pos, mouse(scene).pos)
    assert d1 > d0 + 2, "#{d0} -> #{d1}"

    # The mouse runs at the cat and catches it: the cat goes to its den.
    input(scene, %{"keys" => ["down"]})
    assert until(scene, 3, fn -> state(scene).sent == 1 end)
    assert until(scene, 0.5, fn -> cat(scene, :tracker).data.mode == :home end)
    assert until(scene, 4, fn -> cat(scene, :tracker).data.mode == :rest end)
    assert :boids_vec.dist(cat(scene, :tracker).pos, HedgeRun.center(at(13, 11))) < 2.5
    # A cat that goes home, or rests, does not catch the mouse.
    assert state(scene).lives == 3
    # After its rest, it hunts again.
    assert until(scene, Cat.rest() + 1, fn -> cat(scene, :tracker).data.mode in [:scent, :roam] end)
  end

  test "evade: the cats far from the mouse run from it too, and hunt again at the end of the berry" do
    rows = maze([{13, 8, "o"}])
    scene = start(%{rows: rows, berry: 2.0, noses: {60, 60}})
    advance(scene, 2)
    input(scene, %{"keys" => ["down"]})
    assert until(scene, 1, fn -> state(scene).fright > 0 end)
    distances = fn -> for kind <- Cat.kinds(), do: :boids_vec.dist(cat(scene, kind).pos, mouse(scene).pos) end
    d0 = distances.()
    advance(scene, 0.2)
    assert Enum.all?(Cat.kinds(), &(cat(scene, &1).data.mode == :flee))
    # In 1.5 seconds, the cats are farther from the mouse: 10 units or more
    # in all.
    advance(scene, 1.3)
    d1 = distances.()
    assert Enum.sum(d1) > Enum.sum(d0) + 10, "#{inspect(d0)} -> #{inspect(d1)}"
    assert until(scene, 2, fn -> Enum.all?(Cat.kinds(), &(cat(scene, &1).data.mode != :flee)) end)
    assert state(scene).fright == 0.0
  end

  test "the grid: no animal is in a hedge, in a game of 60 seconds" do
    scene = start(%{lives: 99})
    grid = state(scene).grid
    keys = Stream.cycle(["down", "left", "up", "right", "left", "down", "right", "up"])

    {inside, count} =
      keys
      |> Enum.take(60)
      |> Enum.reduce({0, 0}, fn key, {inside, count} ->
        input(scene, %{"keys" => [key]})

        positions =
          Enum.flat_map(1..10, fn _ ->
            advance(scene, 0.1)
            for row <- rows(scene), do: row.pos
          end)

        {inside + Enum.count(positions, &(not :boids_grid.walkable(grid, &1))), count + length(positions)}
      end)

    assert count >= 2500
    assert inside == 0, "#{inside} of #{count} positions in a hedge"
  end
end
