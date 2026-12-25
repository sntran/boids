defmodule BoidsReadmeTest do
  # The examples of the README and of the pages of docs/. The comment of
  # each test tells the page that has its code.
  use ExUnit.Case, async: true
  import Boids.Helpers

  defmodule Hawk do
    @behaviour :gen_boid

    @impl true
    def init(pos) do
      {:ok,
       %{pos: pos, group: :hawks, perception: 25, rules: [wander: 1.0], state: %{energy: 10.0}, tick: :manual}}
    end

    @impl true
    def handle_sense(%{neighbors: neighbors} = seen, boid) do
      {:ok, Map.put(seen, :prey, Enum.filter(neighbors, &(&1.group == :birds))), boid}
    end

    @impl true
    def handle_decide(%{prey: [_ | _]}, %{state: %{energy: energy}} = boid) when energy > 2 do
      {:ok, :boids_boid.update(boid, %{rules: [{:pursue, 1.0, %{target: {:group, :birds}}}]})}
    end

    def handle_decide(_seen, boid), do: {:ok, :boids_boid.update(boid, %{rules: [wander: 1.0]})}

    @impl true
    def handle_act(%{vel: vel, state: %{energy: energy} = state} = boid) do
      {:ok, %{boid | state: %{state | energy: energy - 0.01 * :boids_vec.norm(vel)}}}
    end

    @impl true
    def handle_call(:energy, _from, %{state: %{energy: energy}} = boid), do: {:reply, energy, boid}
  end

  defmodule Person do
    use GenServer

    def init(world) do
      {:ok, space, boid} = :boids.join(world, pos: {0, 0}, vel: {1, 0})
      Process.send_after(self(), :tick, 5)
      {:ok, %{space: space, boid: boid}}
    end

    def handle_info(:tick, %{space: space, boid: boid} = state) do
      Process.send_after(self(), :tick, 5)
      {:noreply, %{state | boid: :boids.advance(space, boid, 0.05)}}
    end
  end

  setup do
    {:ok, world} = :boids.start_world(bounds: {{0, 0}, {100, 100}}, wrap: true)
    on_exit(fn -> :boids.stop_world(world) end)
    %{world: world}
  end

  # The code of README.md, "A first flock".
  test "a first flock", %{world: world} do
    {:ok, ids} = :boids.populate(world, 200, max_speed: 12.0)
    assert length(ids) == 200

    assert [%{id: id, pos: {_, _}, vel: {_, _}, group: :default, data: :undefined, pid: pid} | _] =
             :boids.snapshot(world)

    assert is_reference(id) and :boids.whereis(world, id) == pid

    before = Map.new(:boids.snapshot(world), &{&1.id, &1.pos})
    assert eventually(fn -> Enum.all?(:boids.snapshot(world), &(&1.pos != before[&1.id])) end)
  end

  # The code of README.md and docs/boid.md, "A boid with a behavior".
  test "a boid with a behavior", %{world: world} do
    {:ok, hawk} = :gen_boid.start(world, Hawk, {50, 50})
    assert :gen_boid.call(hawk, :energy) == 10.0
    assert :gen_boid.which_rules(hawk) == [:wander]

    # The hawk sees a bird: it pursues the bird, and it uses energy.
    {:ok, _bird} = :boids.add(world, pos: {55, 50}, group: :birds, rules: [], tick: :manual)
    for _ <- 1..10, do: :boids.step(world, 0.05)
    assert :gen_boid.which_rules(hawk) == [:pursue]
    assert :gen_boid.call(hawk, :energy) < 10.0
  end

  # The code of docs/boid.md, "The rules of a boid".
  test "the rules of a boid", %{world: world} do
    birds = [
      {:avoid, 4.0},
      {:evade, 3.0, %{target: {:group, :hawks}, radius: 12}},
      {:separation, 1.5, %{radius: 3}},
      {:alignment, 1.0},
      {:cohesion, 1.0}
    ]

    assert {:ok, _} =
             :boids.populate(world, 70, %{
               group: :birds,
               rules: birds,
               combine: :priority,
               tick: :manual
             })

    hawk = [{:avoid, 4.0}, {:pursue, 1.0, %{target: {:group, :birds}}}, {:wander, 0.5}]

    assert {:ok, id} =
             :boids.add(world, %{
               pos: {50, 50},
               group: :hawks,
               rules: hawk,
               perception: 25,
               tick: :manual
             })

    assert :boids.set_obstacle(world, :rock, {30, 30}, 5) == :ok
    for _ <- 1..20, do: :boids.step(world, 0.05)
    assert :boids.update(world, id, %{rules: [{:arrive, 1.0, %{target: {10, 10}}}]}) == :ok
    for _ <- 1..400, do: :boids.step(world, 0.05)
    {:ok, %{pos: pos}} = :boids.lookup(world, id)
    assert_vec(pos, {10.0, 10.0}, 0.1)

    # One rule at a time, with a name for each of two rules of seek.
    assert :boids.add_rule(world, id, {{:seek, :home}, 1.0, %{target: {0, 0}}}) == :ok
    assert :boids.add_rule(world, id, {{:seek, :food}, 2.0, %{target: {40, 10}}}) == :ok
    assert :boids.which_rules(world, id) == {:ok, [:arrive, {:seek, :home}, {:seek, :food}]}
    assert :boids.delete_rule(world, id, {:seek, :food}) == :ok
    assert :boids.which_rules(world, id) == {:ok, [:arrive, {:seek, :home}]}
  end

  # The code of the docs of boids:set_obstacle/5, and of docs/walls.md,
  # "Obstacles with a terrain".
  test "the obstacles with a terrain", %{world: world} do
    assert :boids.set_obstacle(world, :rock, {40, 20}, 3.0, %{blocked: true, grid: :land}) == :ok
    assert :boids.set_obstacle(world, :smoke, {60, 20}, 8.0, %{opacity: 0.7}) == :ok
    assert :boids.set_obstacle(world, :mud, {20, 20}, 6.0, %{speed: 0.5, grid: :land}) == :ok
    assert :boids.set_obstacle(world, :door, {50, 40}, 1.0, %{blocked: true}) == :ok
    assert :boids.remove_obstacle(world, :door) == :ok
    obstacles = :boids.obstacles(world)
    assert Enum.sort(Enum.map(obstacles, & &1.id)) == [:mud, :rock, :smoke]
    seen = %{obstacles: obstacles}

    # The rock stops a boid of the land, and a bird flies over it.
    walker = :boids_boid.new(%{pos: {30, 20}, vel: {10, 0}, grid: :land, rules: []})
    assert_vec(:boids_boid.step(walker, [], seen, 1.0).pos, {37.0, 20.0}, 1.0e-4)
    bird = :boids_boid.new(%{pos: {30, 20}, vel: {10, 0}, rules: []})
    assert :boids_boid.step(bird, [], seen, 1.0).pos == {40.0, 20.0}
    # In the mud, a boid of the land has half of its speed.
    slow = :boids_boid.step(%{walker | pos: {20.0, 20.0}}, [], seen, 0.1)
    assert slow.vel == {5.0, 0.0}

    # The smoke: a boid sees a neighbor in it, and no neighbor behind it.
    eye = :boids_boid.new(%{pos: {50, 20}, perception: 40})
    near = for {id, pos} <- [in: {55, 20}, behind: {70, 20}], do: neighbor({50, 20}, pos, nil, %{id: id})
    assert Enum.map(:boids_boid.perceive(eye, near, seen), & &1.id) == [:in]
    assert Enum.map(:boids_boid.perceive(eye, near), & &1.id) == [:in, :behind]
  end

  # The code of "The body of a boid" in the docs of boids_boid and of
  # boids_body.
  test "the body of a boid" do
    {:ok, world} = :boids.start_world()
    on_exit(fn -> :boids.stop_world(world) end)
    {:ok, space, me} = :boids.join(world, %{id: :me, pos: {0.0, 0.0}})
    ox = %{radius: 1.0, opacity: 1.0}
    assert {:ok, :ox} = :boids.add(world, %{id: :ox, pos: {4.0, 0.0}, tick: :manual, body: ox})
    assert {:ok, :hare} = :boids.add(world, %{id: :hare, pos: {8.0, 0.0}, tick: :manual})
    # The ox hides the hare. The edge of the ox is at 3 units.
    assert [seen = %{id: :ox, dist: 4.0, body: %{radius: 1.0}}] = :boids.sense(space, me)
    assert :boids_body.gap(me, seen) == 3.0
    # An ox with no opacity hides nothing.
    assert :boids.update(world, :ox, %{body: %{radius: 1.0}}) == :ok
    assert [%{id: :ox}, %{id: :hare}] = :boids.sense(space, me)

    # The code of docs/boid.md, "The body of a boid".
    {:ok, herd} = :boids.start_world(defaults: %{tick: :manual})
    on_exit(fn -> :boids.stop_world(herd) end)
    rules = [{:separation, 1.5, %{radius: 1.0}}, {:cohesion, 1.0}]

    assert {:ok, :ox} =
             :boids.add(herd, id: :ox, pos: {4.0, 0.0}, rules: rules, body: %{radius: 1.0, opacity: 1.0})

    assert {:ok, :hare} = :boids.add(herd, id: :hare, pos: {8.0, 0.0}, rules: rules, body: %{radius: 0.2})
    assert {:ok, %{body: %{radius: 1.0, opacity: 1.0}}} = :boids.lookup(herd, :ox)

    # A blocked body.
    body = :boids_body.body(%{radius: 2.0, blocked: true})
    post = %{id: :post, offset: {5.0, 0.0}, dist: 5.0, body: body}
    walker = :boids_boid.new(%{pos: {0.0, 0.0}, vel: {10.0, 0.0}, rules: []})
    assert :boids_boid.blockers(walker, [post]) == [{{5.0, 0.0}, 2.0}]
    assert %{pos: {x, _}} = :boids_boid.step(walker, [post], %{}, 1.0)
    assert x < 3.0 and x > 2.99

    assert %{radius: 1.5, opacity: +0.0, blocked: false} = :boids_body.body(%{radius: 1.5})
    boid = :boids_boid.new(%{pos: {0.0, 0.0}, body: %{radius: 0.5}})
    neighbor = %{dist: 4.0, body: :boids_body.body(%{radius: 1.5})}
    assert :boids_body.radius(neighbor) == 1.5
    assert :boids_body.gap(boid, neighbor) == 2.0
  end

  # The code of "The heights" in the docs of boids_grid and of
  # boids_body.
  test "the heights of a terrain and of a circle" do
    yard =
      :boids_grid.from_rows(["....w.....b...."],
        terrains: %{
          ?w => %{blocked: true, top: 1.0},
          ?b => %{blocked: true, bottom: 3.0, top: 3.5}
        }
      )

    # The low wall stops a person, and the bridge does not.
    refute :boids_grid.walkable(yard, {4.5, 0.5}, {0.0, 1.8})
    assert :boids_grid.walkable(yard, {10.5, 0.5}, {0.0, 1.8})
    # A bird at the height 3.2 flies over the low wall, and not through the bridge.
    assert :boids_grid.walkable(yard, {4.5, 0.5}, {3.2, 3.2})
    refute :boids_grid.walkable(yard, {10.5, 0.5}, {3.2, 3.2})
    # A line of sight over the low wall, and below the bridge.
    assert :boids_grid.clarity(yard, {0.5, 0.5}, {14.5, 0.5}, :none, {1.7, 1.8}) == 1.0
    # The wall hides the ground behind it from a far place, and not from a near place.
    assert :boids_grid.clarity(yard, {0.5, 0.5}, {6.5, 0.5}, :none, {1.7, 0.0}) == 0.0
    assert :boids_grid.clarity(yard, {3.5, 0.5}, {8.5, 0.5}, :none, {1.7, 0.0}) == 1.0

    # A cloud from the height 2.0 to the height 5.0, and a low rock.
    cloud = {{5.0, 0.0}, 2.0, 1.0, 2.0, 5.0}
    rock = {{5.0, 0.0}, 2.0, 1.0, 0.0, 0.5}
    assert :boids_body.clarity({0.0, 0.0}, {10.0, 0.0}, [cloud, rock], {1.7, 1.7}) == 1.0
    assert :boids_body.clarity({0.0, 0.0}, {10.0, 0.0}, [cloud, rock]) == 0.0
    # A person and a bird have no height in common: the radii do not count.
    person = :boids_boid.new(%{pos: {0.0, 0.0}, body: %{radius: 0.3, top: 1.8}})
    bird = %{dist: 4.0, body: :boids_body.body(%{radius: 0.2, bottom: 10.0, top: 10.3})}
    assert :boids_body.span(person) == {0.0, 1.8}
    assert :boids_body.span(bird) == {10.0, 10.3}
    assert :boids_body.gap(person, bird) == 4.0
  end

  # The code of "The heights" in the docs of boids_boid, and of
  # docs/walls.md, "The heights": the sight.
  test "the heights: the sight of a boid" do
    yard =
      :boids_grid.from_rows(["....w....d....", "....w....d....", "....w....d...."],
        terrains: %{
          ?w => %{blocked: true, top: 1.0},
          ?d => %{blocked: true, bottom: 0.3}
        }
      )

    {:ok, world} = :boids.start_world(bounds: {{0, 0}, {14, 3}})
    on_exit(fn -> :boids.stop_world(world) end)
    assert :boids.set_grid(world, :yard, yard) == :ok
    person = %{radius: 0.3, top: 1.8, eye: 1.7}
    {:ok, space, ann} = :boids.join(world, %{id: :ann, pos: {2.5, 1.5}, grid: :yard, body: person})
    assert {:ok, :bob} = :boids.add(world, %{id: :bob, pos: {7.5, 1.5}, tick: :manual, body: person})
    assert {:ok, :eve} = :boids.add(world, %{id: :eve, pos: {11.5, 1.5}, tick: :manual, body: person})
    # Ann sees Bob over the low wall. The door hides Eve.
    assert [%{id: :bob}] = :boids.sense(space, ann)
    # A cat sees the feet of Eve below the door, and the wall hides Ann.
    cat = :boids_boid.new(%{id: :cat, pos: {6.5, 1.5}, grid: :yard, body: %{radius: 0.2, top: 0.25}})
    assert [%{id: :bob}, %{id: :eve}] = :boids.sense(space, cat)
    # The wall stops Ann. A bird flies over it.
    refute :boids_grid.walkable(yard, {4.5, 1.5}, :boids_body.span(ann))
    bird = :boids_boid.new(%{pos: {4.5, 1.5}, grid: :yard, body: %{radius: 0.2, bottom: 10.0, top: 10.3}})
    assert :boids_grid.walkable(yard, {4.5, 1.5}, :boids_body.span(bird))
  end

  # The code of docs/walls.md, "The heights": water with a depth.
  test "the heights: a fish in a lake and a person in a boat" do
    water = %{opacity: 0.3, bottom: 0.0, top: 3.0}
    lake = :boids_grid.from_rows(List.duplicate(~c"~~~~~~~~~~~~~~", 3), %{terrains: %{?~ => water}})
    {:ok, world} = :boids.start_world(%{bounds: {{0, 0}, {14, 3}}})
    on_exit(fn -> :boids.stop_world(world) end)
    assert :boids.set_grid(world, :lake, lake) == :ok
    sits = %{radius: 0.3, bottom: 3.0, top: 4.0, eye: 3.9}
    stands = %{radius: 0.3, bottom: 3.0, top: 4.8, eye: 4.7}
    assert {:ok, :ann} = :boids.add(world, %{id: :ann, pos: {1.5, 0.5}, tick: :manual, body: sits})
    assert {:ok, :bob} = :boids.add(world, %{id: :bob, pos: {1.5, 2.5}, tick: :manual, body: stands})

    fish = fn depth ->
      body = %{radius: 0.1, bottom: 2.9 - depth, top: 3.0 - depth}
      :boids_boid.new(%{pos: {11.5, 1.5}, grid: :lake, perception: 30.0, body: body})
    end

    space = :boids.space(world)
    assert [%{id: :bob}] = :boids.sense(space, fish.(0.5))
    assert :boids.sense(space, fish.(2.5)) == []
    near = :boids_grid.clarity(lake, {1.5, 2.5}, {11.5, 2.5}, :none, {4.7, 2.5})
    deep = :boids_grid.clarity(lake, {1.5, 2.5}, {11.5, 2.5}, :none, {4.7, 0.5})
    assert near > 0.4 and deep < 0.11
    down = :boids_grid.clarity(lake, {1.5, 2.5}, {1.5, 2.5}, :none, {4.7, 0.5})
    assert_in_delta down, :math.pow(0.7, 2.5), 1.0e-9
  end

  # The code of docs/walls.md, "The heights": the walk.
  test "the heights: the walk of a boid" do
    town =
      :boids_grid.from_rows(["....w....b....d....", "....w....b....d....", "....w....b....d...."],
        terrains: %{
          ?w => %{blocked: true, top: 1.0},
          ?b => %{blocked: true, bottom: 3.0, top: 3.5},
          ?d => %{blocked: true, bottom: 0.3}
        }
      )

    {:ok, world} =
      :boids.start_world(bounds: {{0, 0}, {19, 3}}, defaults: %{tick: :manual, grid: :town, rules: []})

    on_exit(fn -> :boids.stop_world(world) end)
    assert :boids.set_grid(world, :town, town) == :ok
    person = %{radius: 0.3, top: 1.8, eye: 1.7}
    giraffe = %{radius: 1.0, top: 5.5, legs: 2.0, eye: 5.3}
    bird = %{radius: 0.2, bottom: 10.0, top: 10.3}
    cat = %{radius: 0.2, top: 0.25}

    # Each boid goes to the right, 3 units in each second.
    for {id, pos, body} <- [
          {:ann, {2.5, 0.5}, person},
          {:bird, {2.5, 2.5}, bird},
          {:bob, {7.5, 0.5}, person},
          {:tall, {7.5, 1.5}, giraffe},
          {:cat, {12.5, 1.5}, cat},
          {:eve, {12.5, 2.5}, person}
        ] do
      assert {:ok, ^id} = :boids.add(world, %{id: id, pos: pos, vel: {3.0, 0.0}, body: body})
    end

    assert :boids.step(world, 1.0) == :ok
    at = fn id -> elem(:boids.lookup(world, id), 1).pos end
    # The low wall stops Ann, and the bird flies over it.
    assert_vec(at.(:ann), {4.0, 0.5}, 1.0e-4)
    assert at.(:bird) == {5.5, 2.5}
    # Bob goes below the bridge, which stops the giraffe.
    assert at.(:bob) == {10.5, 0.5}
    assert_vec(at.(:tall), {9.0, 1.5}, 1.0e-4)
    # The cat goes through the gap of the door, which stops Eve.
    assert at.(:cat) == {15.5, 1.5}
    assert_vec(at.(:eve), {14.0, 2.5}, 1.0e-4)
  end

  # The code of docs/boid.md, "A rule of your own".
  test "a rule of your own", %{world: world} do
    gravity = fn _boid, _neighbors, _seen -> {0, -9.81} end

    fear = fn boid, neighbors, _seen ->
      case Enum.filter(neighbors, &(&1.group == :cats)) do
        [%{pos: pos} | _] -> :boids_steer.flee(boid, pos)
        [] -> {0, 0}
      end
    end

    {:ok, id} =
      :boids.add(world,
        pos: {50, 50},
        rules: [{gravity, 1.0}, {fear, 3.0}],
        max_speed: 5,
        tick: :manual
      )

    {:ok, _cat} = :boids.add(world, pos: {53, 50}, group: :cats, rules: [], max_speed: 0, tick: :manual)
    for _ <- 1..10, do: :boids.step(world, 0.05)
    {:ok, %{vel: {vx, vy}}} = :boids.lookup(world, id)
    # The boid moves down, and away from the cat.
    assert vx < 0 and vy < 0
  end

  # The code of docs/world.md, "The relations between the boids".
  test "the relations between the boids", %{world: world} do
    {:ok, leader} =
      :boids.add(world, pos: {50, 50}, vel: {2, 0}, rules: [cruise: 1.0], max_speed: 2, tick: :manual)

    {:ok, bird} = :boids.add(world, pos: {20, 80}, rules: [], tick: :manual)

    assert :boids.relate(world, bird, :follows, leader) == :ok

    assert :boids.update(world, bird, %{rules: [{:leader, 1.0, %{target: {:related, :follows}}}]}) ==
             :ok

    assert :boids.related(world, bird, :follows) == [leader]
    assert :boids.related_to(world, leader, :follows) == [bird]

    relations = :boids.relations(world)
    assert :graph.in_neighbours(relations, leader) == [bird]
    assert :graph.get_path(relations, bird, leader) == [bird, leader]

    # The bird comes behind its leader.
    for _ <- 1..400, do: :boids.step(world, 0.05)
    {:ok, %{pos: at}} = :boids.lookup(world, bird)
    {:ok, %{pos: to}} = :boids.lookup(world, leader)
    assert :boids_vec.norm(:boids_space.offset(:boids.space(world), at, to)) < 10

    # The relations of a boid go with the boid.
    assert :boids.remove(world, leader) == :ok
    assert :boids.related(world, bird, :follows) == []
  end

  # The code of docs/world.md, "The relations between the boids".
  test "a hierarchy has no cycle" do
    {:ok, world} = :boids.start_world(relations: :acyclic)
    {:ok, a} = :boids.add(world, pos: {0, 0}, tick: :manual)
    {:ok, b} = :boids.add(world, pos: {1, 0}, tick: :manual)
    assert :boids.relate(world, a, :follows, b) == :ok
    assert :boids.relate(world, b, :follows, a) == {:error, :cycle}
    assert :graph.topsort(:boids.relations(world)) == [a, b]
    :boids.stop_world(world)
  end

  # The code of docs/world.md, "The flocks of a world".
  test "the flocks of a world", %{world: world} do
    still = [rules: [], tick: :manual]
    {:ok, a} = :boids.add(world, [pos: {10, 10}] ++ still)
    {:ok, b} = :boids.add(world, [pos: {15, 10}] ++ still)
    {:ok, c} = :boids.add(world, [pos: {60, 60}] ++ still)

    flocks = :boids.flocks(world, 10)
    assert Enum.sort(Enum.map(flocks, &Enum.sort/1)) == Enum.sort([Enum.sort([a, b]), [c]])
    assert Enum.max(Enum.map(flocks, &length/1)) == 2

    graph = :boids.graph(world, 10)
    assert for(id <- :graph.vertices(graph), :graph.out_degree(graph, id) == 0, do: id) == [c]
    assert :graph.has_path(graph, a, b)
    refute :graph.has_path(graph, a, c)
  end

  # The code of docs/boid.md, "A process with another behavior as a boid".
  test "a process of yours as a boid", %{world: world} do
    {:ok, pid} = GenServer.start_link(Person, world)
    assert {:ok, %{pos: {0, 0}}} = :boids.lookup(world, pid)
    assert eventually(fn -> elem(:boids.lookup(world, pid), 1).pos != {0, 0} end)
    GenServer.stop(pid)
    assert eventually(fn -> :boids.count(world) == 0 end)
  end

  # The code of docs/walls.md, "The walls of a world".
  test "the walls of a world" do
    land = :boids_grid.from_rows([~c"..........", ~c"....##....", ~c".........."], %{cell_size: 10.0})
    {:ok, world} = :boids.start_world(%{bounds: {{0, 0}, {100, 30}}, defaults: %{grid: :land}})
    on_exit(fn -> :boids.stop_world(world) end)
    :ok = :boids.set_grid(world, :land, land)
    {:ok, people} = :boids.populate(world, 20, %{rules: [{:wander, 1.0}, {:walls, 2.0}]})
    {:ok, bird} = :boids.add(world, %{pos: {50, 15}, grid: :none})
    assert {:ok, %{pos: {50, 15}}} = :boids.lookup(world, bird)

    in_open_cells = fn grid ->
      for id <- people do
        {:ok, %{pos: pos}} = :boids.lookup(world, id)
        assert :boids_grid.walkable(grid, pos), "#{inspect(pos)} is in the wall"
      end
    end

    for _ <- 1..10 do
      Process.sleep(20)
      in_open_cells.(land)
    end

    # A door opens in the wall.
    assert :boids.set_terrain(world, :land, [{4, 1}], %{}) == :ok
    {:ok, door} = :boids.grid(world, :land)
    assert door == :boids_grid.set_cost(land, [{4, 1}], 1)
    assert :boids_grid.walkable(door, {45.0, 15.0})
    refute :boids_grid.walkable(door, {55.0, 15.0})

    for _ <- 1..10 do
      Process.sleep(20)
      in_open_cells.(door)
    end
  end

  # The code of the docs of boids:set_terrain/4.
  test "a door: a change of cells of a grid of a world" do
    land = :boids_grid.from_rows(["....#....", "....#....", "....#...."], %{})
    {:ok, world} = :boids.start_world(%{bounds: {{0, 0}, {9, 3}}})
    on_exit(fn -> :boids.stop_world(world) end)
    assert :boids.set_grid(world, :land, land) == :ok
    # A door opens in the wall, and closes again.
    assert :boids.set_terrain(world, :land, [{4, 1}], %{}) == :ok
    {:ok, open} = :boids.grid(world, :land)
    assert :boids_grid.walkable(open, {4.5, 1.5})
    assert :boids.set_terrain(world, :land, [{4, 1}], %{blocked: true}) == :ok
    assert :boids.grid(world, :land) == {:ok, land}
  end

  # The code of docs/walls.md, "The sight".
  test "the sight" do
    rows = [~c".....#....", ~c".....#....", ~c"..........", ~c".....#....", ~c".....#...."]
    land = :boids_grid.from_rows(rows, %{cell_size: 10.0})
    {:ok, world} = :boids.start_world(%{bounds: {{0, 0}, {100, 50}}, defaults: %{tick: :manual}})
    on_exit(fn -> :boids.stop_world(world) end)
    :ok = :boids.set_grid(world, :land, land)
    {:ok, :thief} = :boids.add(world, %{id: :thief, pos: {75, 45}})
    {:ok, :cat} = :boids.add(world, %{id: :cat, pos: {75, 25}})
    options = %{id: :guard, pos: {25, 25}, perception: 60, grid: :land}
    {:ok, :guard} = :boids.add(world, options)

    # What the guard sees: the cat through the door, and not the thief.
    guard = :boids_boid.new(options)
    seen = :boids_boid.perceive(guard, :boids.near(world, {25, 25}, 60), %{grids: %{land: land}})
    assert Enum.map(seen, & &1.id) == [:cat]
    # With no grid, it sees the two.
    seen = :boids_boid.perceive(guard, :boids.near(world, {25, 25}, 60))
    assert Enum.map(seen, & &1.id) == [:cat, :thief]
  end

  # The code of docs/walls.md, "The terrains": water, a rock and glass.
  test "the terrains: water, a rock and glass" do
    terrains = %{?~ => %{blocked: true, opacity: 0.0}, ?g => %{blocked: true, opacity: 0.5}}

    land =
      :boids_grid.from_rows([~c"....~....", ~c"....#....", ~c"....g...."], %{
        cell_size: 10.0,
        terrains: terrains
      })

    {:ok, world} = :boids.start_world(%{bounds: {{0, 0}, {90, 30}}, defaults: %{tick: :manual}})
    on_exit(fn -> :boids.stop_world(world) end)
    :ok = :boids.set_grid(world, :land, land)
    {:ok, :deer} = :boids.add(world, %{id: :deer, pos: {75, 5}})
    {:ok, :fox} = :boids.add(world, %{id: :fox, pos: {75, 15}})
    options = %{id: :fisher, pos: {15, 5}, perception: 70, grid: :land}
    {:ok, :fisher} = :boids.add(world, options)

    # What the fisher sees: the deer across the water, and not the fox
    # behind the rock.
    fisher = :boids_boid.new(options)
    seen = :boids_boid.perceive(fisher, :boids.near(world, {15, 5}, 70), %{grids: %{land: land}})
    assert Enum.map(seen, & &1.id) == [:deer]
    # The fisher cannot walk on the water: a step into it stops at the
    # bank.
    refute :boids_grid.walkable(land, {45, 5})
    {at, normal} = :boids_grid.hit(land, {35, 5}, {45, 5})
    assert normal == {1.0, 0.0}
    assert_in_delta elem(at, 0), 40.0, 1.0e-3

    # One cell of the glass keeps half of the sight.
    clarity = :boids_grid.clarity(land, {35, 25}, {55, 25})
    assert abs(clarity - 0.5) < 1.0e-9
    # A boid sees through it to half of its perception: a cat at 20,
    # and not an owl at 40.
    {:ok, :cat} = :boids.add(world, %{id: :cat, pos: {55, 25}})
    {:ok, :owl} = :boids.add(world, %{id: :owl, pos: {75, 25}})
    guard = :boids_boid.new(%{id: :guard, pos: {35, 25}, perception: 70, fov: 1.0, grid: :land})

    seen =
      :boids_boid.perceive(%{guard | vel: {1.0, 0.0}}, :boids.near(world, {35, 25}, 70), %{
        grids: %{land: land}
      })

    assert [%{id: :cat, clarity: half}] = seen
    assert_in_delta half, 0.5, 1.0e-9
  end

  # The code of docs/walls.md, "The terrains": mud and ice.
  test "the terrains: mud and ice" do
    field =
      :boids_grid.from_rows([~c"..mmm..iii.."], %{terrains: %{?m => %{speed: 0.5}, ?i => %{traction: 0.1}}})

    assert :boids_grid.ground(field, {3.5, 0.5}) == {0.5, 1.0}
    assert :boids_grid.cost(field, {3, 0}) == 2.0
    assert :boids_grid.ground(field, {8.5, 0.5}) == {1.0, 0.1}

    # A boid with a force along the row: half of its speed in the mud,
    # and a tenth of the force on the ice.
    seen = %{grids: %{land: field}}

    boid = fn x ->
      :boids_boid.new(%{pos: {x, 0.5}, vel: {4.0, 0.0}, max_speed: 4.0, grid: :land})
    end

    assert_vec(:boids_boid.integrate(boid.(0.5), {0.0, 0.0}, seen, 0.1).vel, {4.0, 0.0})
    assert_vec(:boids_boid.integrate(boid.(3.5), {0.0, 0.0}, seen, 0.1).vel, {2.0, 0.0})
    slow = :boids_boid.update(boid.(8.5), %{vel: {1.0, 0.0}})
    assert_vec(:boids_boid.integrate(slow, {10.0, 0.0}, seen, 0.1).vel, {1.1, 0.0})
  end

  # The code of docs/walls.md, "A grid of hexagons".
  test "a grid of hexagons" do
    map =
      :boids_grid.from_rows([~c"..........", ~c"...###....", ~c"....##....", ~c".........."], %{
        shape: {:hex, :pointy, :odd},
        cell_size: 10.0
      })

    assert :boids_grid.shape(map) == {:hex, :pointy, :odd}

    {:ok, world} =
      :boids.start_world(%{bounds: :boids_grid.bounds(map), defaults: %{grid: :land}})

    on_exit(fn -> :boids.stop_world(world) end)
    :ok = :boids.set_grid(world, :land, map)
    {:ok, people} = :boids.populate(world, 20, %{rules: [{:wander, 1.0}, {:walls, 2.0}]})

    in_open_hexagons = fn grid ->
      for id <- people do
        {:ok, %{pos: pos}} = :boids.lookup(world, id)
        assert :boids_grid.walkable(grid, pos), "#{inspect(pos)} is in the water"
      end
    end

    for _ <- 1..10 do
      Process.sleep(20)
      in_open_hexagons.(map)
    end

    # A bridge across the water: a way from the row 0 to the row 3.
    bridge = :boids_grid.set_cost(map, [{4, 1}, {4, 2}], 1)
    :ok = :boids.set_grid(world, :land, bridge)
    assert {{4, 2}, 1.0} in :boids_grid.steps(bridge, {4, 1})
    assert {{4, 0}, 1.0} in :boids_grid.steps(bridge, {4, 1})
    assert {{4, 3}, 1.0} in :boids_grid.steps(bridge, {4, 2})

    for _ <- 1..10 do
      Process.sleep(20)
      in_open_hexagons.(bridge)
    end
  end

  # The code of docs/fields.md, "The ways of a world".
  test "the ways of a world" do
    land = :boids_grid.new(%{size: {40, 30}, blocked: for(j <- 0..29, j != 14, j != 15, do: {20, j})})

    # With the manual clock, a slow computer changes nothing.
    {:ok, world} =
      :boids.start_world(%{bounds: {{0, 0}, {40, 30}}, defaults: %{grid: :land, tick: :manual}})

    on_exit(fn -> :boids.stop_world(world) end)
    :ok = :boids.set_grid(world, :land, land)
    :ok = :boids.set_field(world, :exit, :boids_field.new(land, [{35, 5}], %{margin: [3, 2]}))
    rules = [{:flow, 1.0, %{field: {:named, :exit}}}, {:separation, 1.5, %{radius: 0.7}}]
    {:ok, people} = :boids.populate(world, 30, %{area: {{2, 2}, {15, 28}}, rules: rules})
    place = fn id -> elem(:boids.lookup(world, id), 1).pos end
    # The people start at the left of the wall (x = 20).
    assert Enum.all?(people, fn id -> elem(place.(id), 0) <= 15 end)
    # The people go around the wall, through the door.
    assert in_seconds?(world, 10, fn -> Enum.any?(people, fn id -> elem(place.(id), 0) > 21 end) end)
    assert Enum.all?(people, fn id -> :boids_grid.walkable(land, place.(id)) end)

    # The door closes, and another door opens: new walls, and new ways.
    closed = :boids_grid.set_cost(land, [{20, 14}, {20, 15}], :blocked)
    land2 = :boids_grid.set_cost(closed, [{20, 3}, {20, 4}], 1)
    :ok = :boids.set_grid(world, :land, land2)
    :ok = :boids.set_field(world, :exit, :boids_field.new(land2, [{35, 5}], %{margin: [3, 2]}))
    assert {:ok, field} = :boids.field(world, :exit)
    # At the left of the old door, the way now goes up, to the new door.
    assert {_dx, dy} = :boids_field.direction(field, {16.5, 14.5})
    assert dy < -0.9
    # A person in the door that closed goes out of it at its next step.
    # Then the people stay in the open cells of the new walls.
    for _ <- 1..100 do
      :ok = :boids.step(world, 0.05)
      assert Enum.all?(people, fn id -> :boids_grid.walkable(land2, place.(id)) end)
    end
  end

  # The code of docs/fields.md, "A goal that moves", with a manual clock.
  test "a goal that moves" do
    land = :boids_grid.from_rows([".........", "....#....", "....#....", "....#...."], %{})
    defaults = %{grid: :land, tick: :manual, seed: 1}
    {:ok, world} = :boids.start_world(%{bounds: {{0, 0}, {9, 4}}, defaults: defaults})
    on_exit(fn -> :boids.stop_world(world) end)
    :ok = :boids.set_grid(world, :land, land)
    {:ok, :cat} = :boids.add(world, %{id: :cat, pos: {7.5, 3.5}, rules: [{:wander, 1.0}]})
    rules = [{:flow, 1.0, %{field: {:named, :to_cat}}}, {:pursue, 0.5, %{target: {:boid, :cat}}}]
    {:ok, dog} = :boids.add(world, %{pos: {1.5, 3.5}, rules: rules})
    place = fn id -> elem(:boids.lookup(world, id), 1).pos end
    trail = :boids_trail.new(world, :to_cat, %{grid: :land, limit: 40})

    # At each tick of the game, the dog gets the ways to the cat.
    {_trail, distances} =
      Enum.reduce(1..200, {trail, []}, fn _, {trail, distances} ->
        trail = :boids_trail.lead(trail, [place.(:cat)])
        {:ok, field} = :boids.field(world, :to_cat)
        assert :boids_field.goals(field) == [:boids_grid.cell(land, place.(:cat))]
        :ok = :boids.step(world, 0.05)
        {trail, [:boids_vec.dist(place.(:cat), place.(dog)) | distances]}
      end)

    # The dog went around the wall, and came to the cat.
    assert Enum.min(distances) < 1.0
  end

  # The code of docs/fields.md, "Ways on hexagons".
  test "ways on hexagons" do
    map =
      :boids_grid.from_rows(
        [~c"............", ~c"............", ~c"#####.######", ~c"............", ~c"............"],
        %{shape: {:hex, :pointy, :odd}}
      )

    # With the manual clock, a slow computer changes nothing.
    {:ok, world} =
      :boids.start_world(%{bounds: :boids_grid.bounds(map), defaults: %{grid: :land, tick: :manual}})

    on_exit(fn -> :boids.stop_world(world) end)
    :ok = :boids.set_grid(world, :land, map)
    :ok = :boids.set_field(world, :exit, :boids_field.new(map, [{10, 4}]))

    {:ok, people} =
      :boids.populate(world, 10, %{
        area: {{0.0, 0.0}, {12.0, 1.5}},
        rules: [{:flow, 1.0, %{field: {:named, :exit}}}, {:separation, 1.5, %{radius: 0.7}}]
      })

    place = fn id -> elem(:boids.lookup(world, id), 1).pos end
    goal = :boids_grid.center(map, {10, 4})
    # The people go over the bridge to the goal, and never into the river.
    assert in_seconds?(world, 10, fn -> Enum.all?(people, &(:boids_vec.dist(place.(&1), goal) < 3.0)) end)
    assert Enum.all?(people, &:boids_grid.walkable(map, place.(&1)))
  end

  # The code of docs/streams.md, "Two streams in a narrow way".
  test "two streams in a narrow way" do
    way =
      :boids_grid.from_rows(
        [~c"####################", ~c"....................", ~c"####################"],
        %{cell_size: 2.0}
      )

    # 40 seconds in steps of 0.1 second. The result is for the last 20
    # seconds: the mean speed of the boids in their direction as a part
    # of the maximum speed, the distance between the two streams across
    # the way, and the number of times that a boid is nearer than 0.35
    # to a boid of the other stream.
    run = fn streams ->
      {:ok, world} =
        :boids.start_world(%{bounds: {{0, 0}, {40, 6}}, wrap: true, defaults: %{grid: :way}})

      :ok = :boids.set_grid(world, :way, way)
      :rand.seed(:exsss, {1, 2, 3})
      people = %{max_speed: 4, max_force: 24, perception: 2, tick: :manual}
      east = %{group: :east, seed: 100, rules: [{:flow, 1.0, %{field: {1, 0}}} | streams.(:west)]}
      west = %{group: :west, seed: 200, rules: [{:flow, 1.0, %{field: {-1, 0}}} | streams.(:east)]}
      {:ok, _} = :boids.populate(world, 15, Map.merge(people, east))
      {:ok, _} = :boids.populate(world, 15, Map.merge(people, west))

      sums =
        Enum.reduce(1..400, %{speed: 0.0, apart: 0.0, near: 0}, fn step, sums ->
          :ok = :boids.step(world, 0.1)
          rows = :boids.snapshot(world)
          for %{pos: pos} <- rows, do: assert(:boids_grid.walkable(way, pos))
          east = for %{group: :east, pos: pos, vel: {speed, _}} <- rows, do: {pos, speed}
          west = for %{group: :west, pos: pos, vel: {speed, _}} <- rows, do: {pos, -speed}
          side = fn stream -> Enum.sum(for {{_, y}, _} <- stream, do: y) / 15 end

          near =
            for {here, _} <- east, {there, _} <- west, reduce: 0 do
              near ->
                between = :boids_vec.shortest(:boids_vec.sub(there, here), {0.0, 0.0}, {40.0, 6.0})
                if :boids_vec.norm(between) < 0.35, do: near + 1, else: near
            end

          if step > 200 do
            %{
              speed: sums.speed + Enum.sum(for {_, speed} <- east ++ west, do: speed) / (30 * 4),
              # A boid that goes east has its right at -y.
              apart: sums.apart + side.(west) - side.(east),
              near: sums.near + near
            }
          else
            sums
          end
        end)

      :ok = :boids.stop_world(world)
      %{speed: sums.speed / 200, apart: sums.apart / 200, near: sums.near}
    end

    # The two rules: the two streams go at their full speed, each along
    # the wall at its right, and no boid touches a boid of the other
    # stream.
    separation = {:separation, 1.5, %{radius: 0.7, oncoming: false}}
    together = run.(fn other -> [separation, {:dodge, 4.0, %{groups: [other], brake: false}}] end)
    assert together.speed > 0.95
    assert together.apart > 1.5
    assert together.near == 0

    # With oncoming => false and no dodge, the two streams go through
    # each other.
    through = run.(fn _ -> [separation] end)
    assert through.speed > 0.95
    assert abs(through.apart) < 0.5
    assert through.near > 100
  end

  # The code of docs/world.md, "A world below a supervisor of yours".
  test "a world below a supervisor of yours" do
    children = [{:boids, name: :boids_readme_space, bounds: {{0, 0}, {100, 100}}}]
    {:ok, sup} = Supervisor.start_link(children, strategy: :one_for_one)
    assert :boids.count(:boids_readme_space) == 0
    Supervisor.stop(sup)
  end

  defmodule Saver do
    # The boid of "A module that changes, and a state that a save cannot
    # keep" (docs/world.md).
    @behaviour :gen_boid
    @vsn 2

    @impl true
    def init(pos) do
      state = %{energy: 10.0, seen: :ets.new(:seen, [])}
      {:ok, %{pos: pos, rules: [], tick: :manual, state: state}}
    end

    @impl true
    def handle_call(:state, _from, boid), do: {:reply, boid.state, boid}

    # A save of the version 1 had no energy.
    @impl true
    def handle_load(1, %{state: state} = boid),
      do: handle_load(2, %{boid | state: Map.put(state, :energy, 10.0)})

    # The table of the boid stopped with its first process.
    def handle_load(2, %{state: state} = boid),
      do: {:ok, %{boid | state: %{state | seen: :ets.new(:seen, [])}}}
  end

  @doc "A rule that is a function with a name."
  def east(_boid, _neighbors, _seen), do: {1.0, 0.0}

  # The code of docs/world.md, "Save a world, and load it".
  test "save a world, and load it", %{world: world} do
    rules = [separation: 1.5, alignment: 1.0, cohesion: 1.0, wander: 0.5]
    {:ok, ids} = :boids.populate(world, 30, rules: rules, tick: :manual, seed: 1)
    for _ <- 1..100, do: :boids.step(world, 0.05)

    # Save.
    file = Path.join(System.tmp_dir!(), "boids-readme-#{System.unique_integer([:positive])}.save")
    on_exit(fn -> File.rm(file) end)
    File.write!(file, :erlang.term_to_binary(:boids.export(world)))
    # The first world makes 100 steps more: 200 steps with no load.
    for _ <- 1..100, do: :boids.step(world, 0.05)
    straight = for %{id: id, pos: pos, vel: vel} <- :boids.snapshot(world), do: {id, pos, vel}
    :ok = :boids.stop_world(world)

    # Load, in a new world with the same options.
    {:ok, new} = :boids.start_world(bounds: {{0, 0}, {100, 100}}, wrap: true)
    on_exit(fn -> :boids.stop_world(new) end)
    save = :erlang.binary_to_term(File.read!(file))
    assert {:ok, %{started: ^ids, not_started: []}} = :boids.import(new, save)
    assert Enum.map(:boids.snapshot(new), & &1.id) == ids
    for _ <- 1..100, do: :boids.step(new, 0.05)
    assert for(%{id: id, pos: pos, vel: vel} <- :boids.snapshot(new), do: {id, pos, vel}) == straight
  end

  # The code of docs/world.md, "What a save cannot keep".
  test "what a save cannot keep", %{world: world} do
    still = [pos: {0, 0}, tick: :manual]
    {:ok, a} = :boids.add(world, still ++ [rules: [{fn _, _, _ -> {1.0, 0.0} end, 1.0}]])
    {:ok, b} = :boids.add(world, still ++ [rules: [{&__MODULE__.east/3, 1.0}]])
    {:ok, person} = GenServer.start_link(Person, world)
    {:ok, child} = :gen_boid.start_link(world, Hawk, {5, 5})
    {:ok, timer} = :boids.add(world, still ++ [data: make_ref()])

    %{not_saved: not_saved, can_fail: can_fail} = save = :boids.export(world)
    assert [{^person, :process}, {_id, :supervised}] = not_saved
    assert [{^a, {:function, rule}}, {^timer, {:live, _ref}}] = can_fail
    assert is_function(rule, 3)
    assert Enum.map(save.boids, & &1.boid.id) == [a, b, timer]
    GenServer.stop(person)
    :gen_boid.stop(child)

    # This node has the code that made the function: the two boids start.
    {:ok, new} = :boids.start_world()
    on_exit(fn -> :boids.stop_world(new) end)
    assert {:ok, %{started: [^a, ^b, ^timer], not_started: []}} = :boids.import(new, save)
  end

  # The code of docs/world.md, "A module that changes, and a state that a save cannot keep".
  test "a module that changes, and a state that a save cannot keep", %{world: world} do
    {:ok, saver} = :gen_boid.start(world, Saver, {5, 5})
    %{seen: table} = :gen_boid.call(saver, :state)
    %{boids: [%{vsn: 2, boid: %{id: id}} = saved], can_fail: []} = save = :boids.export(world)
    :ok = :boids.stop_world(world)
    # The table stopped with its process.
    assert :ets.info(table) == :undefined

    # A save of the version 1 of the module had no energy.
    older = %{saved | vsn: 1, boid: %{saved.boid | state: Map.delete(saved.boid.state, :energy)}}
    {:ok, new} = :boids.start_world()
    on_exit(fn -> :boids.stop_world(new) end)
    assert {:ok, %{started: [^id]}} = :boids.import(new, %{save | boids: [older]})
    assert %{energy: 10.0, seen: seen} = :gen_boid.call(:boids.whereis(new, id), :state)
    assert seen != table and :ets.info(seen, :size) == 0
  end

  # Steps of the world with the manual clock, until the condition is true:
  # true, or false after a number of seconds of the world.
  defp in_seconds?(world, seconds, condition) do
    Enum.any?(1..(20 * seconds), fn _ ->
      :ok = :boids.step(world, 0.05)
      condition.()
    end)
  end
end
