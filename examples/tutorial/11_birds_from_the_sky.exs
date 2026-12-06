# Penguin Trek, chapter 11: Birds from the sky.
#
# Two skuas fly over the ice. A skua is a bird: its body is high in the
# air, from 6 to 6.5. It flies over the water, the rocks and the
# elephant seal, and it sees over them. A skua takes a chick that has
# no grown penguin near it. The rocks are 3 high now: they hide a
# penguin from a leopard seal in the water, but not from a skua.
#
# Make the skuas fly lower, then press Run.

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
  # A body: a circle with a radius of 1, and 1.2 high.
  body: %{radius: 1.0, top: 1.2},
  # The wind pushes the leader too, but less.
  rules: [{walk, 1.0}, {wind, 0.5}]
}

# Decide: a function of what the penguin sees and of the penguin, before
# its rules, at each step. The penguin sees the game: in the storm, it
# walks slowly.
slow_in_storm = fn %{game: %{storm: storm}}, boid ->
  :boids_boid.update(boid, %{max_speed: if(storm, do: 4.0, else: 7.0)})
end

# Now each penguin has an id: {:penguin, 1} to {:penguin, 20}.
penguin = fn n, pos ->
  %{
    id: {:penguin, n},
    group: :penguins,
    pos: pos,
    vel: :boids_vec.random_unit(2),
    max_speed: 7.0,
    perception: 15.0,
    grid: :land,
    body: %{radius: 0.8, top: 1.0},
    rules: [
      # Walk around the rocks.
      {:avoid, 3.0},
      # Stay away from the water and from the edges of the map.
      {:walls, 2.0, %{margin: 1.5}},
      # The space is now between the edges of the bodies.
      {:separation, 2.0, %{radius: 1.5}},
      # Move out of the way of a penguin that comes at this one.
      {:dodge, 1.0},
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

places = for _ <- 1..20, do: {10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70}
penguins = for {pos, n} <- Enum.with_index(places, 1), do: penguin.(n, pos)

# The rules of a chick: it walks behind the boid that it has the
# relation parent to. A rule can have a name with a tag, {Name, Tag}:
# here, two rules leader.
chick_rules = [
  {:avoid, 3.0},
  {:walls, 2.0, %{margin: 1.5}},
  {:separation, 1.5, %{radius: 0.8}},
  # Walk 2 behind the parent. With no parent, this rule gives no push.
  {{:leader, :parent}, 2.0, %{target: {:related, :parent}, distance: 2.0, slow_radius: 3.0}},
  # Follow the leader too, but less.
  {{:leader, :you}, 0.8, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
  {:evade, 1.0, %{target: {:group, :seals}, radius: 5.0}},
  {wind, 1.0},
  {:wander, 0.2}
]

# A chick alone also walks on the way to the nest: the field home of
# the world.
alone_rules = [{:flow, 0.6, %{field: {:named, :home}}} | chick_rules]

chick = fn n, {x, y} ->
  %{
    id: {:chick, n},
    group: :chicks,
    pos: {x - 2.0, y},
    max_speed: 7.0,
    perception: 12.0,
    grid: :land,
    body: %{radius: 0.5, top: 0.6},
    rules: chick_rules,
    decide: slow_in_storm
  }
end

# The chicks of the penguins 1 to 6, beside their parents.
chicks = for n <- 1..6, do: chick.(n, Enum.at(places, n - 1))

# The relations: {From, Label, To}.
parents = for n <- 1..6, do: {{:chick, n}, :parent, {:penguin, n}}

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

# The elephant seal: a big body that is blocked, 2 high, and hides all
# that is behind it (opacity 1). It moves a little, slowly, and stays
# in its part of the world.
elephant = %{
  id: :elephant,
  group: :elephants,
  pos: {118.0, 32.0},
  max_speed: 0.6,
  grid: :land,
  body: %{radius: 4.0, blocked: true, opacity: 1.0, top: 2.0},
  rules: [
    {:contain, 2.0, %{bounds: {{106, 14}, {134, 60}}, margin: 4.0}},
    {:wander, 0.3}
  ]
}

# A skua flies high, and hunts the chicks that it sees.
skua = fn pos ->
  %{
    group: :skuas,
    pos: pos,
    vel: {3.0, 0.0},
    max_speed: 9.0,
    perception: 30.0,
    # The body of a bird: from the height 6 to the height 6.5.
    body: %{radius: 0.8, bottom: 6.0, top: 6.5},
    rules: [
      {{:pursue, :chicks}, 1.5, %{target: {:group, :chicks}}},
      {{:pursue, :alone}, 1.5, %{target: {:group, :alone}}},
      {:contain, 2.0, %{margin: 8.0}},
      {:separation, 1.0, %{radius: 8.0}},
      {:wander, 0.8}
    ]
  }
end

skuas = [skua.({40.0, 85.0}), skua.({120.0, 5.0})]

# A rock: its center {X, Y}, its radius, and its terrain. A blocked
# terrain stops each boid that is not over it: a rock is 3 high.
rock = %{blocked: true, top: 3.0}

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

# A skua takes each chick nearer than 2 to it, when no grown penguin is
# nearer than 4 to the chick: the grown penguins keep the chicks safe.
snatch = fn %{world: world}, game ->
  boids = :boids.snapshot(world)
  guards = for %{group: group, pos: pos} <- boids, group in [:penguins, :leader], do: pos

  caught =
    for %{group: :skuas, pos: p} <- boids,
        %{group: group, id: id, pos: q} <- boids,
        group in [:chicks, :alone],
        :boids_vec.dist(p, q) < 2.0,
        not Enum.any?(guards, &(:boids_vec.dist(&1, q) < 4.0)),
        uniq: true,
        do: id

  for id <- caught, do: :boids.remove(world, id)
  %{game | lost: game.lost + length(caught)}
end

# The way home: a field of directions on the map. At each place, it
# points along the shortest way to the nest. Its goals are the cells of
# the nest: the columns 28 to 31 and the rows 6 to 11 of the grid.
goals = for i <- 28..31, j <- 6..11, do: {i, j}
way_home = :boids_field.new(land, goals)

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
        %{group: group, id: id, pos: q} <- boids,
        group in [:penguins, :chicks, :alone],
        :boids_vec.dist(p, q) < 2.0,
        uniq: true,
        do: id

  for id <- caught, do: :boids.remove(world, id)
  %{game | lost: game.lost + length(caught)}
end

# A chick that has lost its parent goes into the group alone, with the
# rules of a chick alone. A boid that goes out of the world loses its
# relations: the chick has no parent now.
find_alone = fn %{world: world}, game ->
  for %{group: :chicks, id: id} <- :boids.snapshot(world), :boids.related(world, id, :parent) == [] do
    :boids.update(world, id, %{group: :alone, rules: alone_rules})
  end

  game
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

# All the penguins and the chicks.
total = length(penguins) + length(chicks)

# A step of the game: a function of the tick and of the game. It gives
# the game back, with the changes.
home = fn %{world: world, time: time}, game ->
  # A penguin that comes into the nest goes into the group home, and a
  # chick into the group chicks_home.
  for %{group: group, id: id, pos: pos} <- :boids.snapshot(world),
      group in [:penguins, :chicks, :alone],
      in_nest.(pos) do
    :boids.update(world, id, %{group: if(group == :penguins, do: :home, else: :chicks_home), rules: rest})
  end

  boids = :boids.snapshot(world)
  safe = Enum.count(boids, &(&1.group == :home))
  safe_chicks = Enum.count(boids, &(&1.group == :chicks_home))
  # The penguins and the chicks that are not in the nest, and not lost.
  left = total - safe - safe_chicks - game.lost
  # The clock stops at the end of the game.
  clock = if left == 0, do: game.clock, else: round(time)

  message =
    cond do
      left > 0 and game.storm -> "A storm! Keep the penguins together."
      left > 0 and game.soon -> "A storm comes! Do not cross a bridge now."
      left > 0 -> "Lead the penguins to the nest. Keep them away from the seals."
      safe >= 12 -> "#{safe} penguins and #{safe_chicks} chicks are in the nest. You win!"
      true -> "Only #{safe} penguins are in the nest. Press Run to try again."
    end

  # The page shows the readings, the message and the zones of the game.
  %{game | clock: clock}
  |> Map.merge(%{
    readings: [{"Penguins", safe}, {"Chicks", safe_chicks}, {"Lost", game.lost}, {"Time", clock}],
    message: message
  })
end

%{
  box: {160, 90},
  ground: :snow,
  obstacles: rocks,
  grids: %{land: land, sea: sea},
  fields: %{home: way_home},
  # The page does not draw the map of the seals.
  draw: %{sea: :none},
  kinds: [
    %{name: :penguins, shape: :penguin, color: :ink, size: 2.0},
    %{name: :leader, shape: :penguin, color: :warm, size: 2.4},
    %{name: :home, shape: :penguin, color: :ink, size: 2.0},
    %{name: :seals, shape: :seal, color: :rock, size: 3.0},
    %{name: :chicks, shape: :chick, color: :rock, size: 1.5},
    # A chick alone is gold, so that you can find it.
    %{name: :alone, shape: :chick, color: :gold, size: 1.5},
    %{name: :chicks_home, shape: :chick, color: :rock, size: 1.5},
    %{name: :elephants, shape: :seal, color: :fur, size: 4.5},
    %{name: :skuas, shape: :bird, color: :fur, size: 2.4}
  ],
  boids: [leader, elephant | penguins ++ chicks ++ seals ++ skuas],
  relations: parents,
  # The game at the start.
  game: %{clock: 0, lost: 0, storm: false, soon: false, zones: [{x0, y0, x1, y1, :gold, "Nest"}]},
  # The steps of the game, in their order.
  step: [hunt, snatch, find_alone, weather, home]
}
