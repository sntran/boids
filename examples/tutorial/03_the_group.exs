# Penguin Trek, chapter 3: The group.
#
# Now there are 20 penguins. Each penguin keeps a small space around
# it, walks in the direction of the penguins near it, stays near them,
# and follows the leader when it sees the leader. Walk near a penguin
# to get it into your group.
#
# Change a weight, then press Run. For example, make cohesion 0.

walk = fn %{vel: vel}, _near, %{keys: keys} ->
  x = if(:right in keys, do: 1.0, else: 0.0) - if(:left in keys, do: 1.0, else: 0.0)
  y = if(:up in keys, do: 1.0, else: 0.0) - if(:down in keys, do: 1.0, else: 0.0)
  want = :boids_vec.set_norm({x, y}, 6.0)
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end

leader = %{
  id: :leader,
  group: :leader,
  pos: {20.0, 45.0},
  max_speed: 6.0,
  max_force: 40.0,
  rules: [{walk, 1.0}]
}

# A penguin of the group. A rule has a name, a weight (how strong it
# is), and its options.
penguin = fn pos ->
  %{
    group: :penguins,
    pos: pos,
    vel: :boids_vec.random_unit(2),
    max_speed: 7.0,
    # A penguin sees 15 around it.
    perception: 15.0,
    rules: [
      # Keep a space of 3 from the other penguins.
      {:separation, 2.0, %{radius: 3.0}},
      # Walk in the direction of the penguins near it.
      {:alignment, 0.5},
      # Stay near the penguins that it sees.
      {:cohesion, 0.5},
      # Walk behind the leader, when it sees the leader.
      {:leader, 1.5, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
      {:wander, 0.3}
    ]
  }
end

# 20 penguins, at random places in the left half of the world.
penguins = for _ <- 1..20, do: penguin.({10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70})

%{
  box: {160, 90},
  wrap: true,
  ground: :snow,
  kinds: [
    %{name: :penguins, shape: :penguin, color: :ink, size: 2.0},
    %{name: :leader, shape: :penguin, color: :warm, size: 2.4}
  ],
  boids: [leader | penguins]
}
