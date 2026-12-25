defmodule BoidsBoidTest do
  use ExUnit.Case, async: true
  use ExUnitProperties
  import Boids.Helpers

  @tau 2 * :math.pi()

  defp boid(opts \\ %{}), do: :boids_boid.new(Map.merge(%{pos: {0, 0}, rules: []}, Map.new(opts)))

  # The force of one rule with the weight 1 and a large maximum.
  defp force(rule, opts, neighbors \\ [], seen \\ %{}) do
    boid = boid(Map.merge(%{rules: [rule], max_force: 1.0e9}, Map.new(opts)))
    {force, _} = :boids_boid.force(boid, neighbors, seen)
    force
  end

  describe "new/1" do
    test "gives the defaults" do
      boid = :boids_boid.new(%{pos: {1, 2}})

      assert %{
               pos: {1, 2},
               vel: {+0.0, +0.0},
               group: :default,
               data: :undefined,
               max_speed: 10.0,
               min_speed: min_speed,
               max_force: 20.0,
               mass: 1.0,
               perception: 10.0,
               fov: @tau,
               max_neighbors: :infinity,
               rules: [{:separation, 1.5, %{}}, {:alignment, 1.0, %{}}, {:cohesion, 1.0, %{}}],
               combine: :sum,
               grid: :none,
               body: :none,
               memory: %{},
               state: :undefined
             } = boid

      assert min_speed == 0
      assert is_reference(boid.id)
      assert :boids_boid.new(%{pos: {1, 2, 3}}).vel == {0.0, 0.0, 0.0}
    end

    test "accepts a list of options" do
      assert %{id: :a, pos: {1, 2}, max_speed: 3} = :boids_boid.new(id: :a, pos: {1, 2}, max_speed: 3)
    end

    test "keeps each option" do
      opts = %{
        id: {:bird, 1},
        pos: {1, 2, 3},
        vel: {0, 1, 0},
        group: :birds,
        data: %{color: :red},
        max_speed: 5,
        min_speed: 1,
        max_force: 2,
        mass: 3,
        perception: 20,
        fov: 3.0,
        max_neighbors: 7,
        combine: :priority,
        grid: :none,
        body: :boids_body.body(%{radius: 1.5, opacity: 0.5, blocked: true}),
        rules: []
      }

      assert Map.drop(:boids_boid.new(opts), [:memory, :state]) == opts
    end

    test "the key state is for a term of yours, which the other boids do not see" do
      boid = boid(state: %{energy: 3})
      assert boid.state == %{energy: 3}
      refute Map.has_key?(:boids_boid.entry(boid), :state)
      assert :boids_boid.options(%{state: :any}) == %{state: :any}
    end

    test "refuses a bad option" do
      for {key, value} <- [
            pos: :here,
            pos: {1},
            pos: {1, :a},
            pos: {1, 2, :a},
            vel: {1, 2, 3},
            vel: 5,
            max_speed: -1,
            max_speed: :fast,
            min_speed: -1,
            min_speed: 11,
            max_force: -1,
            mass: 0,
            perception: -1,
            fov: -1,
            pos: {1.0e200, 0},
            vel: {0, -1.0e200},
            max_speed: 1.0e200,
            max_force: 1.0e200,
            perception: 1.0e200,
            mass: 1.0e200,
            max_neighbors: 0,
            max_neighbors: 1.5,
            combine: :mean,
            rules: :none,
            memory: [],
            seed: 5,
            rand: :none,
            search: 2,
            tick: 5,
            priority: :low,
            speed: 5
          ] do
        assert catch_error(:boids_boid.new(%{:pos => {0, 0}, key => value})) == {:bad_option, {key, value}}
      end
    end

    test "needs a position" do
      assert catch_error(:boids_boid.new(%{})) == {:bad_option, {:pos, :undefined}}
    end

    test "refuses options that are not a map or a list of pairs" do
      assert catch_error(:boids_boid.new(:fast)) == {:bad_option, :fast}
      assert catch_error(:boids_boid.new([:fast])) == {:bad_option, [:fast]}
    end
  end

  describe "the check of the rules" do
    test "a rule gets its options as a map" do
      rules = [{:seek, 2, target: {1, 2}}, {:wander, 0.5}, {:flee, 1, %{target: {:boid, :a}, radius: 5}}]

      assert boid(rules: rules).rules == [
               {:seek, 2, %{target: {1, 2}}},
               {:wander, 0.5, %{}},
               {:flee, 1, %{target: {:boid, :a}, radius: 5}}
             ]
    end

    test "accepts each rule with each of its options" do
      rules = [
        {:separation, 1, radius: 3, groups: :all},
        {:alignment, 1, radius: :infinity, groups: :same},
        {:cohesion, 1, radius: 3, groups: [:a, :b]},
        {:seek, 1, target: {1, 2}},
        {:flee, 1, target: {:group, :cats}, radius: :infinity},
        {:arrive, 1, target: {1, 2}, slow_radius: 4},
        {:pursue, 1, target: {:boid, 1}, max_time: 2},
        {:evade, 1, target: {:boid, 1}, max_time: :infinity, radius: 9},
        {:wander, 1, distance: 3, radius: 2, jitter: 1},
        {:avoid, 1, lookahead: 2, clearance: 1},
        {:contain, 1, bounds: {{0, 0}, {10, 10}}, margin: 2},
        {:follow, 1, path: [{0, 0}, {1, 1}], ahead: 2, predict: 0.1, loop: true},
        {fn _, _, _ -> {0, 0} end, 1},
        {:cruise, 1, speed: 3},
        {:leader, 1, target: {:boid, 1}, distance: 2, slow_radius: 3},
        {:dodge, 1, radius: 1, horizon: 3, groups: :all},
        {:dodge, 1, brake: false},
        {:dodge, 1, brake: true, groups: [:a]},
        {:flow, 1, field: {1, 0}},
        {:flow, 1, field: fn pos -> pos end, predict: 1},
        {:walls, 1},
        {:walls, 1, margin: 2.5},
        {:separation, 1, oncoming: false},
        {:alignment, 1, oncoming: true, radius: 3},
        {:cohesion, 1, oncoming: false, groups: :all},
        {{:seek, :home}, 1, target: {1, 2}},
        {{:wander, 2}, 1},
        {{:cohesion, {:of, "friends"}}, 1, groups: [:a]}
      ]

      assert length(boid(rules: rules).rules) == length(rules)
    end

    test "refuses a bad rule" do
      for rule <- [
            :separation,
            {:separation},
            {:separation, :strong},
            {:fly, 1},
            {:separation, 1, :near},
            {:separation, 1, [:near]},
            {:separation, 1, radius: -1},
            {:separation, 1, radius: :far},
            {:separation, 1, groups: :none},
            {:separation, 1, target: {1, 2}},
            {:seek, 1},
            {:seek, 1, target: :home},
            {:seek, 1, target: {1, :a}},
            {:seek, 1, target: {1, 2}, radius: 2},
            {:arrive, 1, target: {1, 2}, slow_radius: :infinity},
            {:pursue, 1, target: {:boid, 1}, max_time: -1},
            {:wander, 1, radius: :infinity},
            {:wander, 1, jitter: -1},
            {:avoid, 1, lookahead: :far},
            {:contain, 1, bounds: {{0, 0}, {1, 1, 1}}},
            {:contain, 1, bounds: :box},
            {:contain, 1, bounds: {{0, 0}, {:a, 1}}},
            {:follow, 1},
            {:follow, 1, path: []},
            {:follow, 1, path: [{0, 0}, :end]},
            {:follow, 1, path: {0, 0}},
            {:follow, 1, path: [{0, 0}], loop: :yes},
            {:follow, 1, path: [{0, 0}, {1, 1, 1}]},
            {:follow, 1, path: [{0, 0, 0}]},
            {:seek, 1, target: {1, 2, 3}},
            {:seek, 1, target: {1.0e200, 0}},
            {:contain, 1, bounds: {{0, 0, 0}, {1, 1, 1}}},
            {:contain, 1, bounds: {{0, 0}, {0, 1}}},
            {:arrive, 1, target: {1, 2}, slow_radius: 1.0e200},
            {fn _, _ -> {0, 0} end, 1},
            {fn _, _, _ -> {0, 0} end, 1, radius: 1},
            {{:boids_vec, :zero, []}, 1},
            {:lists, 1},
            {:no_such_module_of_rules, 1},
            {{:fly, :home}, 1},
            {{:seek, :home}, 1},
            {{:seek, :home}, 1, target: {1, 2, 3}},
            {{:seek, :home, :again}, 1, target: {1, 2}},
            {{fn _, _, _ -> {0, 0} end, :mine}, 1},
            {:cruise, 1, speed: -1},
            {:leader, 1},
            {:leader, 1, target: {:boid, 1}, distance: :far},
            {:dodge, 1, radius: :infinity},
            {:dodge, 1, horizon: -1},
            {:flow, 1},
            {:flow, 1, field: fn a, b -> {a, b} end},
            {:flow, 1, field: {1, 0, 0}},
            {:flow, 1, field: :wind},
            {:walls, 1, margin: -1},
            {:walls, 1, distance: 2},
            {:separation, 1, oncoming: 0.3},
            {:separation, 1, oncoming: 0},
            {:cohesion, 1, oncoming: :no},
            {:dodge, 1, oncoming: false},
            {:dodge, 1, brake: :no},
            {:dodge, 1, brake: 0},
            {:separation, 1, brake: false},
            {:seek, 1, target: {1, 2}, oncoming: false},
            {{:boids_vec, "zero", []}, 1},
            {"separation", 1}
          ] do
        assert {:bad_option, {:rules, _}} = catch_error(boid(rules: [rule])), "#{inspect(rule)} is accepted"
      end
    end
  end

  describe "options/1" do
    test "checks each option alone" do
      assert :boids_boid.options(vel: {0, 0, 1}, min_speed: 12, rules: [wander: 1]) ==
               %{vel: {0, 0, 1}, min_speed: 12, rules: [{:wander, 1, %{}}]}

      assert :boids_boid.options(%{}) == %{}
      assert catch_error(:boids_boid.options(%{max_speed: -1})) == {:bad_option, {:max_speed, -1}}
      assert catch_error(:boids_boid.options(%{wings: 2})) == {:bad_option, {:wings, 2}}
      assert catch_error(:boids_boid.options(:fast)) == {:bad_option, :fast}
    end
  end

  describe "options/2" do
    test "checks the options together, with no boid" do
      # The code of its docs.
      rules = [{:seek, 1.0, %{target: {8, 5}}}, {:separation, 1.5}]

      assert :boids_boid.options(%{max_speed: 4, rules: rules}, 2) ==
               %{max_speed: 4, rules: [{:seek, 1.0, %{target: {8, 5}}}, {:separation, 1.5, %{}}]}

      bad = {:seek, 1.0, %{target: {8, 5, 0}}}
      assert catch_error(:boids_boid.options(%{rules: [bad]}, 2)) == {:bad_option, {:rules, bad}}
      assert %{rules: [^bad]} = :boids_boid.options(%{rules: [bad]}, 3)
    end

    test "does not check a key that the options do not have" do
      assert :boids_boid.options([], 2) == %{}
      # new/1 has the default max_speed of 10.0, and refuses this one.
      assert :boids_boid.options(%{min_speed: 12}, 3) == %{min_speed: 12}
      assert catch_error(:boids_boid.new(%{pos: {0, 0}, min_speed: 12})) == {:bad_option, {:min_speed, 12}}
    end

    test "refuses what new/1 refuses" do
      for {opts, dim, reason} <- [
            {%{pos: {1, 2, 3}}, 2, {:pos, {1, 2, 3}}},
            {%{vel: {1, 2}}, 3, {:vel, {1, 2}}},
            {%{min_speed: 5, max_speed: 4}, 2, {:min_speed, 5}},
            {%{grid: :land}, 3, {:grid, :land}},
            {%{rules: [{:seek, 1.0}]}, 2, {:rules, {:seek, 1.0, %{}}}},
            {%{wings: 2}, 2, {:wings, 2}}
          ] do
        assert catch_error(:boids_boid.options(opts, dim)) == {:bad_option, reason}
        pos = if dim == 2, do: {0, 0}, else: {0, 0, 0}
        boid = Map.put_new(opts, :pos, pos)
        # The velocity of a boid has the size of its position.
        if not is_map_key(opts, :pos), do: assert(catch_error(:boids_boid.new(boid)) == {:bad_option, reason})
      end
    end
  end

  describe "update/2" do
    test "changes options, and keeps the others" do
      boid = boid(id: :a, max_speed: 5)
      changed = :boids_boid.update(boid, %{pos: {5, 5}, group: :b, rules: [wander: 1]})
      assert %{id: :a, pos: {5, 5}, group: :b, max_speed: 5, rules: [{:wander, 1, %{}}]} = changed
      assert :boids_boid.update(boid, max_speed: 6).max_speed == 6
    end

    test "keeps the memory of the rules" do
      boid = boid(rules: [wander: 1])
      {_, moved} = :boids_boid.force(boid, [], %{dt: 0.1})
      assert %{wander: point} = moved.memory
      assert :boids_boid.update(moved, %{max_speed: 2}).memory == %{wander: point}
    end

    test "a rule keeps its memory while the boid has a rule with its name" do
      rules = [{:wander, 1}, {{:wander, :slow}, 1, jitter: 0.5}]
      {_, moved} = :boids_boid.force(boid(rules: rules), [], %{dt: 0.1})
      assert %{:wander => point, {:wander, :slow} => slow} = moved.memory
      # A change of the weight or of the options keeps the memory.
      assert :boids_boid.update(moved, %{rules: [wander: 3]}).memory == %{wander: point}

      assert :boids_boid.update(moved, %{rules: [{{:wander, :slow}, 1}]}).memory == %{
               {:wander, :slow} => slow
             }

      assert :boids_boid.update(moved, %{rules: [cruise: 1]}).memory == %{}
    end

    test "keeps the state, and changes it" do
      boid = boid(state: %{energy: 3})
      assert :boids_boid.update(boid, %{max_speed: 2}).state == %{energy: 3}
      assert :boids_boid.update(boid, %{state: :tired}).state == :tired
      assert :boids_boid.add_rule(boid, {:wander, 1}).state == %{energy: 3}
    end

    test "refuses a rule with a vector of another size" do
      boid = boid(pos: {0, 0, 0})
      rules = [{:seek, 1, target: {1, 2}}]

      assert catch_error(:boids_boid.update(boid, %{rules: rules})) ==
               {:bad_option, {:rules, {:seek, 1, %{target: {1, 2}}}}}

      assert %{rules: [_]} = :boids_boid.update(boid, %{rules: [{:seek, 1, target: {1, 2, 3}}]})
    end

    test "refuses a bad option, the id and the memory" do
      boid = boid()
      assert catch_error(:boids_boid.update(boid, %{max_speed: -1})) == {:bad_option, {:max_speed, -1}}
      assert catch_error(:boids_boid.update(boid, %{vel: {1, 2, 3}})) == {:bad_option, {:vel, {1, 2, 3}}}
      assert catch_error(:boids_boid.update(boid, %{id: :b})) == {:bad_option, {:id, :b}}
      assert catch_error(:boids_boid.update(boid, %{memory: %{}})) == {:bad_option, {:memory, %{}}}
      assert catch_error(:boids_boid.update(boid, %{seed: 1})) == {:bad_option, {:seed, 1}}
      assert catch_error(:boids_boid.update(boid, :faster)) == {:bad_option, :faster}
    end
  end

  describe "add_rule/2, delete_rule/2 and which_rules/1" do
    test "the names of the rules, in their order" do
      rule = fn _, _, _ -> {0, 0} end
      boid = boid(rules: [{:avoid, 2}, {{:seek, :home}, 1, target: {1, 2}}, {rule, 1}])
      assert :boids_boid.which_rules(boid) == [:avoid, {:seek, :home}, rule]
      assert :boids_boid.which_rules(boid()) == []
    end

    test "add_rule/2 adds a rule at the end" do
      boid = boid(rules: [avoid: 2])
      added = :boids_boid.add_rule(boid, {{:seek, :home}, 1, target: {1, 2}})
      assert added.rules == [{:avoid, 2, %{}}, {{:seek, :home}, 1, %{target: {1, 2}}}]
      assert :boids_boid.add_rule(added, {:wander, 0.5}).rules |> length() == 3

      assert catch_error(:boids_boid.add_rule(boid, {:seek, 1})) == {:bad_option, {:rules, {:seek, 1, %{}}}}
      assert catch_error(:boids_boid.add_rule(boid, :seek)) == {:bad_option, {:rules, :seek}}
    end

    test "delete_rule/2 removes the first rule with the name, and its memory" do
      rules = [{:wander, 1}, {{:seek, :home}, 1, target: {1, 2}}, {:wander, 2}]
      {_, boid} = :boids_boid.force(boid(rules: rules), [], %{dt: 0.1})
      less = :boids_boid.delete_rule(boid, {:seek, :home})
      assert :boids_boid.which_rules(less) == [:wander, :wander]
      assert less.memory == boid.memory
      assert :boids_boid.which_rules(:boids_boid.delete_rule(less, :wander)) == [:wander]
      none = :boids_boid.delete_rule(:boids_boid.delete_rule(less, :wander), :wander)
      assert none.rules == []
      assert none.memory == %{}
      # A boid with no such rule does not change.
      assert :boids_boid.delete_rule(boid, :seek) == boid
    end
  end

  test "entry/1 is the part that the other boids see" do
    boid = boid(id: :a, pos: {1, 2}, vel: {3, 4}, group: :g, data: 5)
    assert :boids_boid.entry(boid) == %{id: :a, pos: {1, 2}, vel: {3, 4}, group: :g, data: 5}
  end

  describe "reach/1" do
    test "is the distance that the rule avoid can touch, or the perception" do
      # The defaults: max_speed 10, lookahead 1 second, clearance a tenth of perception.
      assert :boids_boid.reach(boid()) == 11.0
      assert :boids_boid.reach(boid(perception: 50, max_speed: 1)) == 50.0
      assert :boids_boid.reach(boid(max_speed: 4, rules: [{:avoid, 1, lookahead: 3, clearance: 2}])) == 14.0
      # A rule avoid with a short lookahead: the perception.
      assert :boids_boid.reach(boid(max_speed: 4, rules: [{:avoid, 1, lookahead: 0.5, clearance: 0}])) == 10.0
      # Two rules avoid: the largest.
      rules = [{:avoid, 1}, {{:avoid, :walls}, 1, lookahead: 5}, {:seek, 1, target: {0, 0}}]
      assert :boids_boid.reach(boid(max_speed: 4, rules: rules)) == 21.0
      # A boid faster than its max_speed.
      assert :boids_boid.reach(boid(max_speed: 4, vel: {20, 0})) == 21.0
    end
  end

  describe "perceive/2" do
    setup do
      pos = {0, 0}

      near = [
        neighbor(pos, {0, 0}, nil, %{id: :me}),
        neighbor(pos, {1, 0}, nil, %{id: :ahead}),
        neighbor(pos, {0, 2}, nil, %{id: :left}),
        neighbor(pos, {-3, 0}, nil, %{id: :behind}),
        neighbor(pos, {4, 4}, nil, %{id: :far})
      ]

      %{near: near}
    end

    test "a boid does not see itself", %{near: near} do
      seen = :boids_boid.perceive(boid(id: :me, vel: {1, 0}), near)
      assert Enum.map(seen, & &1.id) == [:ahead, :left, :behind, :far]
    end

    test "a boid sees only in its angle", %{near: near} do
      seen = :boids_boid.perceive(boid(id: :me, vel: {1, 0}, fov: 3.2), near)
      assert Enum.map(seen, & &1.id) == [:ahead, :left, :far]
      seen = :boids_boid.perceive(boid(id: :me, vel: {1, 0}, fov: 3.1), near)
      assert Enum.map(seen, & &1.id) == [:ahead, :far]
      seen = :boids_boid.perceive(boid(id: :me, vel: {1, 0}, fov: 0.1), near)
      assert Enum.map(seen, & &1.id) == [:ahead]
      seen = :boids_boid.perceive(boid(id: :me, vel: {-1, 0}, fov: 1), near)
      assert Enum.map(seen, & &1.id) == [:behind]
    end

    test "a boid at the same point is in each angle", %{near: near} do
      seen = :boids_boid.perceive(boid(id: :other, vel: {0, -1}, fov: 0.1), near)
      assert Enum.map(seen, & &1.id) == [:me]
    end

    test "a boid that does not move sees all around", %{near: near} do
      seen = :boids_boid.perceive(boid(id: :me, fov: 0.1), near)
      assert Enum.map(seen, & &1.id) == [:ahead, :left, :behind, :far]
    end

    test "a boid sees only its maximum number of neighbors", %{near: near} do
      seen = :boids_boid.perceive(boid(id: :me, vel: {1, 0}, max_neighbors: 2), near)
      assert Enum.map(seen, & &1.id) == [:ahead, :left]
    end
  end

  describe "the rules of a flock" do
    setup do
      pos = {0, 0}

      neighbors = [
        neighbor(pos, {2, 0}, {0, 3}, %{group: :default}),
        neighbor(pos, {0, 4}, {3, 0}, %{group: :other}),
        neighbor(pos, {-8, 0}, {0, -3}, %{group: :default})
      ]

      %{neighbors: neighbors, body: body(pos, {0.0, 0.0})}
    end

    test "separation uses all the groups, in half of the perception", %{neighbors: ns, body: body} do
      assert_vec(force({:separation, 1}, %{}, ns), :boids_steer.separation(body, Enum.take(ns, 2)))
    end

    test "separation with a radius and groups", %{neighbors: ns, body: body} do
      assert_vec(force({:separation, 1, radius: 3}, %{}, ns), :boids_steer.separation(body, Enum.take(ns, 1)))
      assert_vec(force({:separation, 1, radius: :infinity}, %{}, ns), :boids_steer.separation(body, ns))
      same = [Enum.at(ns, 0), Enum.at(ns, 2)]

      assert_vec(
        force({:separation, 1, radius: 9, groups: :same}, %{}, ns),
        :boids_steer.separation(body, same)
      )
    end

    test "separation from a neighbor at the position of the boid has a random direction" do
      for pos <- [{0, 0}, {0, 0, 0}] do
        :rand.seed(:exsss, 4)
        away = :boids_vec.scale(:boids_vec.random_unit(tuple_size(pos)), 10.0)
        :rand.seed(:exsss, 4)
        assert_vec(force({:separation, 1}, %{pos: pos}, [neighbor(pos, pos)]), away)
      end
    end

    test "alignment and cohesion use the group of the boid", %{neighbors: ns, body: body} do
      same = [Enum.at(ns, 0), Enum.at(ns, 2)]
      assert_vec(force({:alignment, 1}, %{}, ns), :boids_steer.alignment(body, same))
      assert_vec(force({:cohesion, 1}, %{}, ns), :boids_steer.cohesion(body, same))
    end

    test "alignment and cohesion with a radius and groups", %{neighbors: ns, body: body} do
      other = [Enum.at(ns, 1)]
      assert_vec(force({:alignment, 1, groups: [:other]}, %{}, ns), :boids_steer.alignment(body, other))

      assert_vec(
        force({:cohesion, 1, groups: :all, radius: 5}, %{}, ns),
        :boids_steer.cohesion(body, Enum.take(ns, 2))
      )

      assert force({:cohesion, 1, groups: []}, %{}, ns) == {0.0, 0.0}
    end

    test "the group of the boid changes its neighbors", %{neighbors: ns, body: body} do
      assert_vec(force({:alignment, 1}, %{group: :other}, ns), :boids_steer.alignment(body, [Enum.at(ns, 1)]))
    end
  end

  describe "the option oncoming" do
    # A boid at {0, 0} that goes to +x.
    @going %{vel: {2.0, 0.0}}

    test "by default, a rule sees a neighbor that comes from the front" do
      front = neighbor({0, 0}, {1, 0}, {-2, 0})
      body = body({0, 0}, {2.0, 0.0})
      assert_vec(force({:separation, 1}, @going, [front]), :boids_steer.separation(body, [front]))

      assert_vec(
        force({:separation, 1, oncoming: true}, @going, [front]),
        :boids_steer.separation(body, [front])
      )

      assert_vec(
        force({:alignment, 1, oncoming: true}, @going, [front]),
        :boids_steer.alignment(body, [front])
      )
    end

    test "with false, a rule does not see a neighbor whose velocity is against the velocity of the boid" do
      body = body({0, 0}, {2.0, 0.0})
      front = neighbor({0, 0}, {1, 0}, {-2, 0})
      # At an angle of more than 90 degrees: from the front too.
      angle = neighbor({0, 0}, {1, 1}, {-0.1, 3})
      # A neighbor behind the boid that goes away is not seen: its
      # velocity is against the velocity of the boid.
      behind = neighbor({0, 0}, {-1, 0}, {-2, 0})
      same = neighbor({0, 0}, {0, 1}, {1, 0})

      for rule <- [:separation, :alignment, :cohesion] do
        zero = if rule == :separation, do: {0.0, 0.0}, else: apply(:boids_steer, rule, [body, []])
        assert_vec(force({rule, 1, oncoming: false}, @going, [front]), zero)
        assert_vec(force({rule, 1, oncoming: false}, @going, [front, angle, behind]), zero)

        assert_vec(
          force({rule, 1, oncoming: false}, @going, [front, same, angle, behind]),
          apply(:boids_steer, rule, [body, [same]])
        )
      end
    end

    test "a neighbor that goes across, and a neighbor or a boid that stands, is seen" do
      body = body({0, 0}, {2.0, 0.0})
      across = neighbor({0, 0}, {1, 0}, {0, -3})
      stands = neighbor({0, 0}, {1, 0}, {0, 0})
      rule = {:separation, 1, oncoming: false}
      assert_vec(force(rule, @going, [across]), :boids_steer.separation(body, [across]))
      assert_vec(force(rule, @going, [stands]), :boids_steer.separation(body, [stands]))
      # A boid that stands sees each neighbor: it keeps its space.
      front = neighbor({0, 0}, {1, 0}, {-2, 0})
      assert_vec(force(rule, %{vel: {0, 0}}, [front]), :boids_steer.separation(body({0, 0}, {0, 0}), [front]))
      assert_vec(force(rule, %{vel: {0.0, -0.0}}, [front]), {-10.0, 0.0})
    end

    test "the radius and the groups of the rule stay" do
      body = body({0, 0}, {2.0, 0.0})
      near = neighbor({0, 0}, {0, 1}, {1, 0}, %{group: :a})
      far = neighbor({0, 0}, {0, 4}, {1, 0}, %{group: :a})
      other = neighbor({0, 0}, {0, -1}, {1, 0}, %{group: :b})
      front = neighbor({0, 0}, {1, 0}, {-2, 0}, %{group: :a})
      rule = {:separation, 1, radius: 2, groups: [:a], oncoming: false}
      assert_vec(force(rule, @going, [near, far, other, front]), :boids_steer.separation(body, [near]))
    end

    test "in three dimensions" do
      going = %{pos: {0, 0, 0}, vel: {0.0, 0.0, 2.0}}
      body = body({0, 0, 0}, {0.0, 0.0, 2.0})
      front = neighbor({0, 0, 0}, {0, 0, 1}, {0, 1, -2})
      same = neighbor({0, 0, 0}, {0, 1, 0}, {3, 0, 0.5})
      assert_vec(force({:separation, 1, oncoming: false}, going, [front]), {0.0, 0.0, 0.0})

      assert_vec(
        force({:separation, 1, oncoming: false}, going, [front, same]),
        :boids_steer.separation(body, [same])
      )

      assert_vec(force({:separation, 1}, going, [front, same]), :boids_steer.separation(body, [front, same]))
    end

    test "dodge sees a neighbor from the front: it has no such option" do
      front = neighbor({0, 0}, {1, 0.2}, {-2, 0})
      assert :boids_vec.norm(force({:dodge, 1}, @going, [front])) > 0
    end
  end

  describe "the rules with a target" do
    test "a point" do
      body = body({0, 0}, {0.0, 0.0})
      assert force({:seek, 1, target: {5, 0}}, %{}) == :boids_steer.seek(body, {5, 0})
      assert force({:flee, 1, target: {5, 0}}, %{}) == :boids_steer.flee(body, {5, 0})
      assert force({:arrive, 1, target: {5, 0}}, %{}) == :boids_steer.arrive(body, {5, 0}, 10.0)

      assert force({:arrive, 1, target: {5, 0}, slow_radius: 20}, %{}) ==
               :boids_steer.arrive(body, {5, 0}, 20)

      assert force({:pursue, 1, target: {5, 0}}, %{}) == :boids_steer.seek(body, {5, 0})
      assert force({:evade, 1, target: {5, 0, 0}}, %{pos: {0, 0, 0}}) == {-10.0, 0.0, 0.0}
    end

    test "a target out of the radius of flee and evade gives no force" do
      assert force({:flee, 1, target: {5, 0}, radius: 4}, %{}) == {0.0, 0.0}
      assert force({:flee, 1, target: {5, 0}, radius: 5}, %{}) == {-10.0, 0.0}
      assert force({:evade, 1, target: {5, 0}, radius: 4}, %{}) == {0.0, 0.0}
      assert force({:evade, 1, target: {5, 0}, radius: 6}, %{}) == {-10.0, 0.0}
    end

    test "a boid that is a neighbor" do
      body = body({0, 0}, {0.0, 0.0})
      ns = [neighbor({0, 0}, {10, 0}, {0, 5}, %{id: :prey})]
      assert force({:seek, 1, target: {:boid, :prey}}, %{}, ns) == :boids_steer.seek(body, {10, 0})
      assert force({:pursue, 1, target: {:boid, :prey}}, %{}, ns) == :boids_steer.seek(body, {10.0, 5.0})

      assert force({:pursue, 1, target: {:boid, :prey}, max_time: 0.2}, %{}, ns) ==
               :boids_steer.seek(body, {10.0, 1.0})

      assert force({:evade, 1, target: {:boid, :prey}, max_time: 0.2}, %{}, ns) ==
               :boids_steer.flee(body, {10.0, 1.0})
    end

    test "a boid that is not a neighbor comes from the function lookup" do
      body = body({0, 0}, {0.0, 0.0})

      lookup = fn
        :prey -> {:ok, %{pos: {100, 0}, vel: {0, 5}}}
        _ -> :error
      end

      assert force({:pursue, 1, target: {:boid, :prey}, max_time: 1}, %{}, [], %{lookup: lookup}) ==
               :boids_steer.seek(body, {100.0, 5.0})

      assert force({:seek, 1, target: {:boid, :ghost}}, %{}, [], %{lookup: lookup}) == {0.0, 0.0}
      assert force({:seek, 1, target: {:boid, :prey}}, %{}, [], %{}) == {0.0, 0.0}
    end

    test "a boid is not its own target" do
      ns = [neighbor({0, 0}, {10, 0}, nil, %{id: :me})]
      lookup = fn _ -> {:ok, %{pos: {100, 0}, vel: {0, 5}}} end
      assert force({:seek, 1, target: {:boid, :me}}, %{id: :me}, ns, %{lookup: lookup}) == {0.0, 0.0}
    end

    test "the nearest neighbor of a group" do
      body = body({0, 0}, {0.0, 0.0})

      ns = [
        neighbor({0, 0}, {1, 0}, nil, %{group: :fish}),
        neighbor({0, 0}, {0, 3}, {1, 0}, %{group: :cats}),
        neighbor({0, 0}, {5, 0}, nil, %{group: :cats})
      ]

      assert force({:flee, 1, target: {:group, :cats}}, %{}, ns) == :boids_steer.flee(body, {0, 3})
      assert force({:pursue, 1, target: {:group, :fish}}, %{}, ns) == :boids_steer.seek(body, {1.0, 0.0})
      assert force({:flee, 1, target: {:group, :dogs}}, %{}, ns) == {0.0, 0.0}
    end

    test "with wrap, the target is at its nearest position" do
      seen = %{wrap: true, bounds: {{0, 0}, {100, 100}}}
      opts = %{pos: {5, 50}}
      assert_vec(force({:seek, 1, target: {95, 50}}, opts, [], seen), {-10.0, 0.0})
      assert_vec(force({:seek, 1, target: {95, 50}}, opts, [], %{}), {10.0, 0.0})
      lookup = fn :far -> {:ok, %{pos: {50, 98}, vel: {0, 0}}} end

      assert_vec(
        force({:seek, 1, target: {:boid, :far}}, %{pos: {50, 2}}, [], Map.put(seen, :lookup, lookup)),
        {0.0, -10.0}
      )
    end
  end

  describe "wander" do
    test "keeps its point in the memory of the boid" do
      :rand.seed(:exsss, 7)
      boid = boid(rules: [wander: 1], vel: {1, 0})
      {force, moved} = :boids_boid.force(boid, [], %{dt: 0.1})
      assert %{wander: point} = moved.memory
      assert_in_delta :boids_vec.norm(point), 1.0, 1.0e-9
      assert_vec(force, :boids_vec.limit(:boids_steer.wander(boid, point, 2.0, 1.0), 20.0))
      {_, again} = :boids_boid.force(moved, [], %{dt: 0.1})
      assert again.memory.wander != point
      assert :boids_vec.dist(again.memory.wander, point) < 1.0
    end

    test "without time, the point stays" do
      boid = boid(rules: [wander: 1], pos: {0, 0, 0})
      {_, first} = :boids_boid.force(boid, [], %{})
      {_, second} = :boids_boid.force(first, [], %{dt: 0})
      assert tuple_size(first.memory.wander) == 3
      assert second.memory.wander == first.memory.wander
    end

    test "uses its options" do
      :rand.seed(:exsss, 7)
      boid = boid(rules: [{:wander, 1, distance: 5, radius: 0, jitter: 0}], vel: {0, 2}, max_force: 100)
      {force, _} = :boids_boid.force(boid, [], %{dt: 0.1})
      assert_vec(force, {0.0, 8.0})
    end

    test "a point that the step moves to zero stays" do
      boid = boid(rules: [{:wander, 1, jitter: 1}])
      :rand.seed(:exsss, 3)
      opposite = :boids_vec.neg(:boids_vec.random_unit(2))
      :rand.seed(:exsss, 3)
      {_, moved} = :boids_boid.force(%{boid | memory: %{wander: opposite}}, [], %{dt: 1})
      assert moved.memory.wander == opposite
    end
  end

  describe "avoid, contain and follow" do
    test "avoid uses the obstacles of the world" do
      obstacles = [%{id: :rock, pos: {10, 0}, radius: 2}]
      opts = %{pos: {0, 1}, vel: {5, 0}}
      body = body({0, 1}, {5, 0})

      assert force({:avoid, 1}, opts, [], %{obstacles: obstacles}) ==
               :boids_steer.avoid(body, obstacles, 5.0, 1.0)

      assert force({:avoid, 1, lookahead: 4, clearance: 0}, opts, [], %{obstacles: obstacles}) ==
               :boids_steer.avoid(body, obstacles, 20, 0)

      assert force({:avoid, 1}, opts, [], %{}) == {0.0, 0.0}
    end

    test "avoid does not see an obstacle with a center of another size" do
      obstacles = [%{id: :rock, pos: {10, 0, 0}, radius: 2}]
      assert force({:avoid, 1}, %{pos: {0, 1}, vel: {5, 0}}, [], %{obstacles: obstacles}) == {0.0, 0.0}
    end

    test "with wrap, avoid sees an obstacle across a side" do
      seen = %{obstacles: [%{id: :rock, pos: {98, 50}, radius: 2}], wrap: true, bounds: {{0, 0}, {100, 100}}}
      {_, y} = force({:avoid, 1, lookahead: 4}, %{pos: {5, 51}, vel: {-5, 0}}, [], seen)
      assert y > 0

      assert force({:avoid, 1, lookahead: 4}, %{pos: {5, 51}, vel: {-5, 0}}, [], %{seen | wrap: false}) ==
               {0.0, 0.0}
    end

    test "contain uses the box of the world, or its own box" do
      opts = %{pos: {1, 50}, vel: {-1, 0}}
      seen = %{bounds: {{0, 0}, {100, 100}}}
      assert force({:contain, 1}, opts, [], seen) == {11.0, 0.0}
      assert force({:contain, 1, margin: 0.5}, opts, [], seen) == {0.0, 0.0}
      assert force({:contain, 1, bounds: {{2, 0}, {100, 100}}, margin: 0}, opts, [], seen) == {11.0, 0.0}
      assert force({:contain, 1}, opts, [], %{}) == {0.0, 0.0}
      assert force({:contain, 1}, opts, [], %{bounds: :undefined}) == {0.0, 0.0}
    end

    test "follow uses its path" do
      path = [{0, 0}, {100, 0}]
      opts = %{pos: {2, 1}, vel: {2, 0}}
      body = body({2, 1}, {2, 0})
      assert force({:follow, 1, path: path}, opts) == :boids_steer.follow(body, path, 10.0, 0.5, false)

      assert force({:follow, 1, path: path, ahead: 3, predict: 0, loop: true}, opts) ==
               :boids_steer.follow(body, path, 3, 0, true)
    end
  end

  describe "cruise, leader, dodge and flow" do
    test "cruise keeps the maximum speed, or its speed" do
      opts = %{vel: {3, 4}}
      assert_vec(force({:cruise, 1}, opts), :boids_steer.cruise(body({0, 0}, {3, 4}), 10.0))
      assert_vec(force({:cruise, 1}, opts), {3.0, 4.0})
      assert_vec(force({:cruise, 1, speed: 2}, opts), {-1.8, -2.4})
    end

    test "leader uses the position and the velocity of its target" do
      body = body({0, 0}, {0.0, 0.0})
      ns = [neighbor({0, 0}, {10, 0}, {2, 0}, %{id: :first})]

      assert force({:leader, 1, target: {:boid, :first}}, %{}, ns) ==
               :boids_steer.leader(body, {10, 0}, {2, 0}, 5.0, 10.0)

      assert force({:leader, 1, target: {:boid, :first}, distance: 3, slow_radius: 4}, %{}, ns) ==
               :boids_steer.leader(body, {10, 0}, {2, 0}, 3, 4)

      assert force({:leader, 1, target: {:boid, :nobody}}, %{}, ns) == {0.0, 0.0}
    end

    test "dodge uses its groups, and all the neighbors that the boid sees" do
      body = body({0, 0}, {1, 0})
      near = neighbor({0, 0}, {8, 0.5}, {-1, 0}, %{group: :cars})
      far = neighbor({0, 0}, {9, -0.5}, {-1, 0}, %{group: :default})
      opts = %{vel: {1, 0}}
      assert force({:dodge, 1}, opts, [near, far]) == :boids_steer.dodge(body, [near, far], 2.5, 2.0)

      assert force({:dodge, 1, radius: 1, horizon: 9}, opts, [near, far]) ==
               :boids_steer.dodge(body, [near, far], 1, 9)

      assert force({:dodge, 1, horizon: 9, groups: :same}, opts, [near, far]) ==
               :boids_steer.dodge(body, [far], 2.5, 9)

      assert force({:dodge, 1, horizon: 9, groups: [:cars]}, opts, [near, far]) ==
               :boids_steer.dodge(body, [near], 2.5, 9)
    end

    test "dodge brakes by default, and does not brake with brake => false" do
      body = body({0, 0}, {1, 0})
      # A neighbor that crosses in front of the boid.
      crossing = neighbor({0, 0}, {1, 0.5}, {0, -1})
      opts = %{vel: {1, 0}}
      braking = force({:dodge, 1}, opts, [crossing])
      assert braking == :boids_steer.dodge(body, [crossing], 2.5, 2.0, true)
      assert force({:dodge, 1, brake: true}, opts, [crossing]) == braking
      assert {back, _} = braking
      assert back < 0
      steering = force({:dodge, 1, brake: false}, opts, [crossing])
      assert steering == :boids_steer.dodge(body, [crossing], 2.5, 2.0, false)
      assert_vec(steering, {0.0, elem(braking, 1)})
    end

    test "flow uses a vector, or a function of the position after the time of the prediction" do
      assert_vec(force({:flow, 1, field: {0, 2}}, %{vel: {1, 0}}), {-1.0, 10.0})
      turn = fn {x, y} -> {-y, x} end
      assert_vec(force({:flow, 1, field: turn}, %{pos: {1, 0}}), {0.0, 10.0})
      assert_vec(force({:flow, 1, field: turn}, %{pos: {0, 0}, vel: {2, 0}}), {-2.0, 10.0})
      assert_vec(force({:flow, 1, field: turn, predict: 0}, %{pos: {0, 3}, vel: {2, 0}}), {-12.0, 0.0})
    end
  end

  describe "a rule of your own" do
    test "a function gets the boid, the neighbors and the world" do
      me = self()

      rule = fn boid, neighbors, seen ->
        send(me, {boid.id, neighbors, seen})
        {1, 2}
      end

      assert force({rule, 1}, %{id: :a}, [:n], %{dt: 0.5, more: 1}) == {1, 2}
      assert_received {:a, [:n], seen}
      assert seen == %{dt: 0.5, more: 1}
    end

    test "each function is a rule of the boid, with its weight" do
      up = fn _boid, _neighbors, _seen -> {0, 1} end
      right = fn _boid, _neighbors, _seen -> {1, 0} end
      boid = boid(rules: [{up, 2}, {right, 3}, {up, 0.5}], max_force: 100)
      {force, same} = :boids_boid.force(boid, [], %{})
      assert_vec(force, {3.0, 2.5})
      assert same == boid
      assert :boids_boid.which_rules(:boids_boid.delete_rule(boid, up)) == [right, up]
    end

    test "a function of a module is a rule" do
      boid = boid(pos: {0, 0, 0}, rules: [{&__MODULE__.push/3, 2}])
      assert elem(:boids_boid.force(boid, [], %{}), 0) == {0, 0, 2}
    end
  end

  @doc false
  def push(_boid, _neighbors, _seen), do: {0, 0, 1}

  describe "forces/3" do
    test "gives the force of each rule with its weight, in the order of the rules" do
      up = fn _boid, _neighbors, _seen -> {0, 1} end
      rules = [{:seek, 2, target: {10, 0}}, {up, 3}, {{:seek, :home}, 1, target: {0, 10}}]
      boid = boid(rules: rules, max_speed: 5, max_force: 1)
      assert {forces, ^boid} = :boids_boid.forces(boid, [], %{dt: 0.1})
      assert forces == [{:seek, {10.0, 0.0}}, {up, {0, 3}}, {{:seek, :home}, {0.0, 5.0}}]
    end

    test "force/3 makes one force of these forces" do
      rules = [{:seek, 2, target: {10, 0}}, {{:seek, :home}, 1, target: {0, 10}}]
      sum = boid(rules: rules, max_speed: 5, max_force: 100)
      assert :boids_boid.force(sum, [], %{}) == {{10.0, 5.0}, sum}
      # The order has an effect only with the priority.
      first = boid(rules: rules, max_speed: 5, max_force: 4, combine: :priority)
      last = boid(rules: Enum.reverse(rules), max_speed: 5, max_force: 4, combine: :priority)
      assert :boids_boid.force(first, [], %{}) == {{4.0, 0.0}, first}
      assert :boids_boid.force(last, [], %{}) == {{0.0, 4.0}, last}
      reversed = boid(rules: Enum.reverse(rules), max_speed: 5, max_force: 100)
      assert elem(:boids_boid.force(reversed, [], %{}), 0) == {10.0, 5.0}
    end

    test "gives the boid with the memory of its rules" do
      boid = boid(rules: [wander: 1])
      assert {[{:wander, force}], moved} = :boids_boid.forces(boid, [], %{dt: 0.1})
      assert tuple_size(force) == 2
      assert %{wander: {_, _}} = moved.memory
      # A boid with no rule has no force.
      none = boid()
      assert :boids_boid.forces(none, [], %{}) == {[], none}
    end
  end

  describe "the sum of the forces" do
    test "each force is multiplied by its weight" do
      rules = [{:seek, 0.5, target: {10, 0}}, {:seek, 2, target: {0, 10}}]
      assert_vec(force(rules |> hd(), %{}), {5.0, 0.0})
      {force, _} = :boids_boid.force(boid(rules: rules, max_force: 100), [], %{})
      assert_vec(force, {5.0, 20.0})
    end

    test "the sum has the length of the maximum force at most" do
      rules = [{:seek, 1, target: {10, 0}}, {:seek, 1, target: {0, 10}}]
      {force, _} = :boids_boid.force(boid(rules: rules, max_force: 5), [], %{})
      assert_vec(force, :boids_vec.set_norm({1, 1}, 5))
    end

    test "no rule gives no force" do
      boid = boid(id: :a)
      assert :boids_boid.force(boid, [], %{}) == {{0.0, 0.0}, boid}
      {force, _} = :boids_boid.force(boid(pos: {0, 0, 0}), [], %{})
      assert force == {0.0, 0.0, 0.0}
    end

    test "with priority, the first rules use the force first" do
      rules = [{:seek, 1, target: {10, 0}}, {:seek, 1, target: {0, 10}}]
      {force, _} = :boids_boid.force(boid(rules: rules, max_force: 15, combine: :priority), [], %{})
      assert_vec(force, {10.0, 5.0})
      {force, _} = :boids_boid.force(boid(rules: rules, max_force: 10, combine: :priority), [], %{})
      assert_vec(force, {10.0, 0.0})
      {force, _} = :boids_boid.force(boid(rules: rules, max_force: 4, combine: :priority), [], %{})
      assert_vec(force, {4.0, 0.0})
      {force, _} = :boids_boid.force(boid(rules: rules, max_force: 100, combine: :priority), [], %{})
      assert_vec(force, {10.0, 10.0})
    end

    property "the force has the length of the maximum force at most" do
      check all(
              combine <- member_of([:sum, :priority]),
              max_force <- float(min: 0.0, max: 50.0),
              pos <- vec(2, 50.0),
              vel <- vec(2, 5.0),
              targets <- list_of(vec(2, 50.0), max_length: 5),
              others <- list_of(tuple({vec(2, 50.0), vec(2, 5.0)}), max_length: 8)
            ) do
        rules =
          [{:separation, 1.5}, {:alignment, 1.0}, {:cohesion, 1.0}, {:avoid, 2.0}, {:contain, 1.0}] ++
            for(target <- targets, do: {:seek, 1.0, target: target})

        boid = boid(pos: pos, vel: vel, max_speed: 7.07, rules: rules, max_force: max_force, combine: combine)
        neighbors = for {other, velocity} <- others, do: neighbor(pos, other, velocity)
        seen = %{obstacles: [%{id: 1, pos: {0, 0}, radius: 5}], bounds: {{-40, -40}, {40, 40}}}
        {force, _} = :boids_boid.force(boid, neighbors, seen)
        assert :boids_vec.norm(force) <= max_force + 1.0e-9
      end
    end
  end

  describe "integrate/4" do
    test "the force changes the velocity, and the velocity changes the position" do
      boid = boid(pos: {1, 1}, vel: {2, 0})
      moved = :boids_boid.integrate(boid, {0, 4}, %{}, 0.5)
      assert_vec(moved.vel, {2.0, 2.0})
      assert_vec(moved.pos, {2.0, 2.0})
    end

    test "the mass divides the force" do
      moved = :boids_boid.integrate(boid(mass: 4, pos: {0, 0, 0}), {8, 0, 0}, %{}, 1)
      assert_vec(moved.vel, {2.0, 0.0, 0.0})
    end

    test "the speed stays in its limits" do
      fast = :boids_boid.integrate(boid(vel: {9, 0}), {100, 0}, %{}, 1)
      assert_vec(fast.vel, {10.0, 0.0})
      assert_vec(fast.pos, {10.0, 0.0})
      slow = :boids_boid.integrate(boid(vel: {3, 0}, min_speed: 2), {-2, 0}, %{}, 1)
      assert_vec(slow.vel, {2.0, 0.0})
      stopped = :boids_boid.integrate(boid(vel: {3, 0}, min_speed: 2), {-3, 0}, %{}, 1)
      assert_vec(stopped.vel, {0.0, 0.0})
    end

    test "no time changes nothing" do
      boid = boid(vel: {3, 0})
      assert :boids_boid.integrate(boid, {5, 5}, %{}, 0) == boid
      assert :boids_boid.integrate(boid, {5, 5}, %{}, -1) == boid
    end

    test "with wrap, the position stays in the box" do
      seen = %{wrap: true, bounds: {{0, 0}, {10, 10}}}
      moved = :boids_boid.integrate(boid(pos: {9, 1}, vel: {4, -4}), {0, 0}, seen, 0.5)
      assert_vec(moved.pos, {1.0, 9.0})

      free =
        :boids_boid.integrate(
          boid(pos: {9, 1}, vel: {4, -4}),
          {0, 0},
          %{wrap: false, bounds: {{0, 0}, {10, 10}}},
          0.5
        )

      assert_vec(free.pos, {11.0, -1.0})
    end

    property "the speed is the maximum speed at most" do
      check all(
              d <- dim(),
              pos <- vec(d),
              vel <- vec(d, 20.0),
              force <- vec(d),
              max_speed <- float(min: 0.0, max: 30.0),
              dt <- float(min: 0.001, max: 2.0)
            ) do
        moved = :boids_boid.integrate(boid(pos: pos, vel: vel, max_speed: max_speed), force, %{}, dt)
        assert :boids_vec.norm(moved.vel) <= max_speed + 1.0e-6
        assert_vec(moved.pos, :boids_vec.add(pos, :boids_vec.scale(moved.vel, dt)), 1.0e-6)
      end
    end
  end

  describe "step/4" do
    test "is the force of the rules, then the movement" do
      boid = boid(rules: [{:seek, 1, target: {100, 0}}], max_force: 4)
      moved = :boids_boid.step(boid, [], %{}, 0.5)
      assert_vec(moved.vel, {2.0, 0.0})
      assert_vec(moved.pos, {1.0, 0.0})
    end

    test "gives the time of the step to the rules" do
      me = self()

      rule = fn _, _, seen ->
        send(me, seen)
        {0, 0}
      end

      :boids_boid.step(boid(rules: [{rule, 1}]), [], %{wrap: false}, 0.25)
      assert_received %{dt: 0.25, wrap: false}
    end

    test "the rules use the random numbers of the process" do
      run = fn seed ->
        :rand.seed(:exsss, seed)
        boid = boid(id: :a, rules: [wander: 1], vel: {1, 0})
        Enum.reduce(1..5, boid, fn _, b -> :boids_boid.step(b, [], %{}, 0.1) end)
      end

      assert run.(1) == run.(1)
      assert run.(2).pos != run.(1).pos
    end

    test "no time changes nothing" do
      boid = boid(rules: [wander: 1], vel: {1, 1})
      assert :boids_boid.step(boid, [], %{}, 0) == boid
      assert :boids_boid.step(boid, [], %{}, -0.5) == boid
    end

    test "a boid arrives at its target, and stops there" do
      boid = boid(rules: [{:arrive, 1, target: {30, 40}}], max_force: 50)
      arrived = Enum.reduce(1..400, boid, fn _, b -> :boids_boid.step(b, [], %{}, 0.05) end)
      assert_vec(arrived.pos, {30.0, 40.0}, 0.01)
      assert :boids_vec.norm(arrived.vel) < 0.01
    end

    test "with cruise, a boid gets its speed and keeps it" do
      boid = boid(vel: {0.1, 0}, rules: [{:cruise, 1, speed: 6}])
      moved = Enum.reduce(1..200, boid, fn _, b -> :boids_boid.step(b, [], %{}, 0.05) end)
      assert_vec(moved.vel, {6.0, 0.0}, 0.01)
    end

    test "with leader, a boid stays behind its leader" do
      rules = [{:leader, 1, target: {:boid, :first}, distance: 4, slow_radius: 5}]
      follower = boid(pos: {0, 5}, rules: rules, max_force: 40)

      {follower, at} =
        Enum.reduce(1..400, {follower, {10, 0}}, fn _, {b, at} ->
          first = neighbor(b.pos, at, {3, 0}, %{id: :first})
          {:boids_boid.step(b, [first], %{}, 0.05), :boids_vec.add(at, {0.15, 0})}
        end)

      # A boid that arrives at a point that moves stays a little behind it.
      assert_vec(follower.pos, :boids_vec.sub(at, {4, 0}), 2.0)
      assert_vec(follower.vel, {3.0, 0.0}, 0.5)
    end

    test "with dodge, two boids that come at each other do not hit" do
      nearest = fn rules ->
        a = boid(id: :a, pos: {0, 0.2}, vel: {5, 0}, rules: rules, max_force: 30)
        b = boid(id: :b, pos: {40, -0.2}, vel: {-5, 0}, rules: rules, max_force: 30)

        {_, _, nearest} =
          Enum.reduce(1..120, {a, b, 1.0e9}, fn _, {a, b, nearest} ->
            see = fn me, other -> [neighbor(me.pos, other.pos, other.vel, %{id: other.id})] end
            a1 = :boids_boid.step(a, see.(a, b), %{}, 0.05)
            b1 = :boids_boid.step(b, see.(b, a), %{}, 0.05)
            {a1, b1, min(nearest, :boids_vec.dist(a1.pos, b1.pos))}
          end)

        nearest
      end

      assert nearest.([{:cruise, 1, speed: 5}]) < 0.5
      assert nearest.([{:dodge, 3, radius: 3, horizon: 3}, {:cruise, 1, speed: 5}]) > 2.0
    end

    test "with flow, a boid goes around the circle of a field" do
      # The field turns around the center, and goes to the circle of the radius 10.
      field = fn {x, y} ->
        radius = :math.sqrt(x * x + y * y)
        to_circle = 3 * (10 - radius) / radius
        {-y + to_circle * x, x + to_circle * y}
      end

      boid = boid(pos: {14, 0}, rules: [{:flow, 1, field: field, predict: 0.1}], max_speed: 5, max_force: 50)

      {places, _} =
        Enum.map_reduce(1..700, boid, fn _, b ->
          next = :boids_boid.step(b, [], %{}, 0.02)
          {next.pos, next}
        end)

      # 70 units of way: more than one time around the circle.
      for pos <- Enum.drop(places, 100), do: assert_in_delta(:boids_vec.norm(pos), 10.0, 2.0)
      assert Enum.any?(places, fn {x, _} -> x < -9 end)
      assert Enum.any?(places, fn {_, y} -> y < -9 end)
    end

    test "a boid follows a path to its end" do
      path = [{0, 0}, {30, 0}, {30, 30}]
      boid = boid(rules: [{:follow, 1, path: path, ahead: 5}], max_force: 40)

      {arrived, far} =
        Enum.reduce(1..400, {boid, 0.0}, fn _, {b, far} ->
          next = :boids_boid.step(b, [], %{}, 0.05)
          {x, y} = next.pos
          # The distance from the path.
          {next, max(far, min(abs(y) + max(x - 30, 0), abs(x - 30) + max(-y, 0)))}
        end)

      assert_vec(arrived.pos, {30.0, 30.0}, 0.05)
      # The boid cuts the corner, because it goes to a point 5 units ahead.
      assert far < 4.0
    end
  end
end
