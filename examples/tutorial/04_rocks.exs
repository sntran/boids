# Penguin Trek, chapter 4: Rocks.
#
# The world has rocks now, and it does not wrap. No penguin can walk
# into a rock: a penguin that touches a rock slides around it. The rule
# avoid makes the penguins walk around a rock before they touch it, and
# the rule contain keeps them away from the edges of the world.
#
# Add a rock to the list, then press Run.

walk = fn %{vel: vel}, _near, %{keys: keys} ->
  x = if(:right in keys, do: 1.0, else: 0.0) - if(:left in keys, do: 1.0, else: 0.0)
  y = if(:up in keys, do: 1.0, else: 0.0) - if(:down in keys, do: 1.0, else: 0.0)
  want = :boids_vec.set_norm({x, y}, 6.0)
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end

# After each step, the leader stays in the world.
stay_in = fn %{pos: {x, y}} = boid ->
  %{boid | pos: {min(max(x, 1.0), 159.0), min(max(y, 1.0), 89.0)}}
end

leader = %{
  id: :leader,
  group: :leader,
  pos: {20.0, 45.0},
  max_speed: 6.0,
  max_force: 40.0,
  rules: [{walk, 1.0}],
  act: stay_in
}

penguin = fn pos ->
  %{
    group: :penguins,
    pos: pos,
    vel: :boids_vec.random_unit(2),
    max_speed: 7.0,
    perception: 15.0,
    rules: [
      # Walk around the rocks.
      {:avoid, 3.0},
      # Stay 5 or more from the edges of the world.
      {:contain, 2.0, %{margin: 5.0}},
      {:separation, 2.0, %{radius: 3.0}},
      {:alignment, 0.5},
      {:cohesion, 0.5},
      {:leader, 1.5, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
      {:wander, 0.3}
    ]
  }
end

penguins = for _ <- 1..20, do: penguin.({10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70})

# A rock: its center {X, Y}, its radius, and its terrain. A blocked
# terrain stops each boid.
rock = %{blocked: true}

rocks = [
  {45, 20, 4, rock},
  {50, 66, 5, rock},
  {70, 42, 6, rock},
  {112, 16, 4, rock},
  {124, 46, 4, rock},
  {132, 24, 3, rock},
  {136, 76, 4, rock}
]

%{
  box: {160, 90},
  ground: :snow,
  obstacles: rocks,
  kinds: [
    %{name: :penguins, shape: :penguin, color: :ink, size: 2.0},
    %{name: :leader, shape: :penguin, color: :warm, size: 2.4}
  ],
  boids: [leader | penguins]
}
