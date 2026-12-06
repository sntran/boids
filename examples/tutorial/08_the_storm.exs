# Penguin Trek, chapter 8: The storm.
#
# A storm comes each 30 seconds, for 8 seconds. In the storm, the wind
# pushes each penguin to the south. The penguins know the state of the
# game: the wind is a rule that reads it, and in the storm a penguin
# walks slowly.
#
# Change the direction of the wind, then press Run.

walk = fn %{vel: vel}, _near, %{keys: keys} ->
  x = if(:right in keys, do: 1.0, else: 0.0) - if(:left in keys, do: 1.0, else: 0.0)
  y = if(:up in keys, do: 1.0, else: 0.0) - if(:down in keys, do: 1.0, else: 0.0)
  want = :boids_vec.set_norm({x, y}, 6.0)
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end

# The wind: a rule of your own that reads the game. In the storm, it
# pushes to the south.
wind = fn _boid, _near, %{game: game} ->
  if game.storm, do: {0.0, -5.0}, else: {0.0, 0.0}
end

leader = %{
  id: :leader,
  group: :leader,
  pos: {20.0, 45.0},
  max_speed: 6.0,
  max_force: 40.0,
  # The leader walks on the map: the water and the edges stop it.
  grid: :land,
  # The wind pushes the leader too, but less.
  rules: [{walk, 1.0}, {wind, 0.5}]
}

# Decide: a function of what the penguin sees and of the penguin, before
# its rules, at each step. The penguin sees the game: in the storm, it
# walks slowly.
slow_in_storm = fn %{game: %{storm: storm}}, boid ->
  :boids_boid.update(boid, %{max_speed: if(storm, do: 4.0, else: 7.0)})
end

penguin = fn pos ->
  %{
    group: :penguins,
    pos: pos,
    vel: :boids_vec.random_unit(2),
    max_speed: 7.0,
    perception: 15.0,
    grid: :land,
    rules: [
      # Walk around the rocks.
      {:avoid, 3.0},
      # Stay away from the water and from the edges of the map.
      {:walls, 2.0, %{margin: 1.5}},
      {:separation, 2.0, %{radius: 3.0}},
      {:alignment, 0.5},
      {:cohesion, 0.5},
      {:leader, 1.5, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
      # Run away from a seal nearer than 5.
      {:evade, 1.0, %{target: {:group, :seals}, radius: 5.0}},
      # The wind pushes the penguin.
      {wind, 1.0},
      {:wander, 0.3}
    ],
    decide: slow_in_storm
  }
end

penguins = for _ <- 1..20, do: penguin.({10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70})

# The map: one letter for each cell. The first row is the top of the
# world. A dot is snow, ~ is water, s is deep snow, and i is ice.
map = [
  ".................~~~............",
  "................~~~.............",
  "................~~~....sss......",
  ".................~~~..sssss.....",
  ".................iii..sssss.....",
  ".................~~~...sss......",
  "..................~~~...........",
  "..................~~~...........",
  ".................~~~............",
  "................~~~.............",
  "................~~~.............",
  ".................~~~............",
  ".................~~~............",
  "................................",
  "................................",
  ".................~~~............",
  ".................~~~............",
  "................~~~............."
]

# The terrain of each letter. The data of a terrain is its color on the
# page. ?~ is the letter ~.
water = %{blocked: true, opacity: 0.0, data: :cool}
deep_snow = %{speed: 0.5, data: :rock}
ice = %{traction: 0.15, data: :cool}

# The grid of the map, with cells of 5. The grid has its first row at
# the bottom, so the map goes in from its last row.
land =
  :boids_grid.from_rows(Enum.reverse(map), %{
    cell_size: 5.0,
    terrains: %{?~ => water, ?s => deep_snow, ?i => ice}
  })

# The map of the seals: the same letters, with other terrains. For a
# seal, the land and the bridges are blocked, but a seal sees across
# them. The water is open.
shore = %{blocked: true, opacity: 0.0}

sea =
  :boids_grid.from_rows(Enum.reverse(map), %{
    cell_size: 5.0,
    terrains: %{?. => shore, ?s => shore, ?i => shore, ?~ => %{}}
  })

# A leopard seal swims on the map of the sea, and hunts the penguins.
seal = fn pos ->
  %{
    group: :seals,
    pos: pos,
    vel: {0.0, 1.0},
    max_speed: 5.0,
    perception: 20.0,
    grid: :sea,
    rules: [
      {:pursue, 2.0, %{target: {:group, :penguins}}},
      {:walls, 1.0},
      {:wander, 0.5}
    ]
  }
end

# One seal in each part of the river.
seals = [seal.({87.5, 80.0}), seal.({92.5, 45.0}), seal.({87.5, 10.0})]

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

# A seal catches each penguin nearer than 2: the penguin goes out of
# the world.
hunt = fn %{world: world}, game ->
  boids = :boids.snapshot(world)

  caught =
    for %{group: :seals, pos: p} <- boids,
        %{group: :penguins, id: id, pos: q} <- boids,
        :boids_vec.dist(p, q) < 2.0,
        uniq: true,
        do: id

  for id <- caught, do: :boids.remove(world, id)
  %{game | lost: game.lost + length(caught)}
end

# The weather: a storm in the last 8 seconds of each 30, and a warning
# 3 seconds before it.
weather = fn %{time: time}, game ->
  storm = rem(trunc(time), 30) >= 22
  soon = rem(trunc(time), 30) >= 19 and not storm
  # In the storm, the snow makes the world grey.
  sky = if storm, do: [{0, 0, 160, 90, :rock}], else: []
  %{game | storm: storm, soon: soon, zones: [{x0, y0, x1, y1, :gold, "Nest"} | sky]}
end

# A step of the game: a function of the tick and of the game. It gives
# the game back, with the changes.
home = fn %{world: world, time: time}, game ->
  # A penguin that comes into the nest goes into the group home.
  for %{group: :penguins, id: id, pos: pos} <- :boids.snapshot(world), in_nest.(pos) do
    :boids.update(world, id, %{group: :home, rules: rest})
  end

  safe = Enum.count(:boids.snapshot(world), &(&1.group == :home))
  # The penguins that are not in the nest, and not lost.
  left = 20 - safe - game.lost
  # The clock stops at the end of the game.
  clock = if left == 0, do: game.clock, else: round(time)

  message =
    cond do
      left > 0 and game.storm -> "A storm! Keep the penguins together."
      left > 0 and game.soon -> "A storm comes! Do not cross a bridge now."
      left > 0 -> "Lead the penguins to the nest. Keep them away from the seals."
      safe >= 12 -> "#{safe} penguins are in the nest. You win!"
      true -> "Only #{safe} penguins are in the nest. Press Run to try again."
    end

  # The page shows the readings, the message and the zones of the game.
  %{game | clock: clock}
  |> Map.merge(%{readings: [{"In the nest", safe}, {"Lost", game.lost}, {"Time", clock}], message: message})
end

%{
  box: {160, 90},
  ground: :snow,
  obstacles: rocks,
  grids: %{land: land, sea: sea},
  # The page does not draw the map of the seals.
  draw: %{sea: :none},
  kinds: [
    %{name: :penguins, shape: :penguin, color: :ink, size: 2.0},
    %{name: :leader, shape: :penguin, color: :warm, size: 2.4},
    %{name: :home, shape: :penguin, color: :ink, size: 2.0},
    %{name: :seals, shape: :seal, color: :rock, size: 3.0}
  ],
  boids: [leader | penguins ++ seals],
  # The game at the start.
  game: %{clock: 0, lost: 0, storm: false, soon: false, zones: [{x0, y0, x1, y1, :gold, "Nest"}]},
  # The steps of the game, in their order.
  step: [hunt, weather, home]
}
