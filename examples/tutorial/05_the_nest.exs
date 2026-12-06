# Penguin Trek, chapter 5: The nest.
#
# Now the game has a goal: lead the penguins to the nest at the right
# side of the world. A step of the game runs at each tick. It finds the
# penguins in the nest, keeps them there, counts them, and tells you
# when you win.
#
# Change the place of the nest, then press Run.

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

# The nest: a part of the world, from {X0, Y0} to {X1, Y1}.
{x0, y0, x1, y1} = {140, 30, 158, 60}
in_nest = fn {x, y} -> x > x0 and x < x1 and y > y0 and y < y1 end

# The rules of a penguin in the nest: it stays in the nest, and rests.
rest = [
  {:contain, 4.0, %{bounds: {{x0 + 2, y0 + 2}, {x1 - 2, y1 - 2}}, margin: 3.0}},
  {:separation, 2.0, %{radius: 2.5}},
  {:wander, 0.2}
]

# A step of the game: a function of the tick and of the game. It gives
# the game back, with the changes.
home = fn %{world: world, time: time}, game ->
  # A penguin that comes into the nest goes into the group home.
  for %{group: :penguins, id: id, pos: pos} <- :boids.snapshot(world), in_nest.(pos) do
    :boids.update(world, id, %{group: :home, rules: rest})
  end

  safe = Enum.count(:boids.snapshot(world), &(&1.group == :home))
  # The clock stops when you win.
  clock = if safe == 20, do: game.clock, else: round(time)

  message =
    if safe == 20,
      do: "All the penguins are in the nest. You win!",
      else: "Lead the penguins to the nest."

  # The page shows the readings, the message and the zones of the game.
  %{game | clock: clock}
  |> Map.merge(%{readings: [{"In the nest", safe}, {"Time", clock}], message: message})
end

%{
  box: {160, 90},
  ground: :snow,
  obstacles: rocks,
  kinds: [
    %{name: :penguins, shape: :penguin, color: :ink, size: 2.0},
    %{name: :leader, shape: :penguin, color: :warm, size: 2.4},
    %{name: :home, shape: :penguin, color: :ink, size: 2.0}
  ],
  boids: [leader | penguins],
  # The game at the start.
  game: %{clock: 0, zones: [{x0, y0, x1, y1, :gold, "Nest"}]},
  step: home
}
