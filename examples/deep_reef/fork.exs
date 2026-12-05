# Deep Reef, a fork. You are the predator of a reef: catch small fish
# for 90 seconds. A fish in a school is hard to catch, because the fish
# near it confuse you. Split a school, and catch the fish that stay
# alone. Swim with the arrows, and hold A for a burst. Change a rule or
# a weight, then press Run.

# The rocks of the reef: {X, Y, Radius}. The rule avoid moves a fish
# around them.
rocks = [{48.0, 66.0, 7.0}, {82.0, 42.0, 6.0}, {118.0, 64.0, 8.0}, {104.0, 18.0, 6.0}, {34.0, 24.0, 5.0}]
seconds = 90

# A fish stays with its school, moves around the rocks, stays in the
# reef, and evades the predator that it sees. No fish knows that the
# school protects it.
swim = [
  {:avoid, 4.0, %{lookahead: 1.2}},
  {:contain, 3.0, %{margin: 6}},
  {:evade, 3.2, %{target: {:group, :predator}, radius: 12}},
  {:separation, 1.6, %{radius: 2.6}},
  {:alignment, 1.0},
  {:cohesion, 1.5},
  {:wander, 0.25}
]

fish = fn pos, vel ->
  %{
    kind: :fish,
    group: :fish,
    pos: pos,
    vel: vel,
    perception: 10,
    min_speed: 3,
    max_speed: 10.5,
    max_force: 30,
    rules: swim
  }
end

# A school: fish in a small circle around a point, in one direction.
school = fn {x, y}, count ->
  vel = :boids_vec.scale(:boids_vec.random_unit(2), 5.0)

  for i <- 1..count do
    fish.({x + 0.8 * :math.sqrt(i) * :math.cos(i * 2.4), y + 0.8 * :math.sqrt(i) * :math.sin(i * 2.4)}, vel)
  end
end

# The predator: its force is a rule of its own, a fun that reads the
# keys. With A, it swims fast while it has stamina. After the hunt, it
# stops.
fins = fn %{vel: vel, data: %{stamina: stamina}}, _near, %{keys: keys, game: %{phase: phase}} ->
  axis = fn plus, minus -> if(plus in keys, do: 1.0, else: 0.0) - if(minus in keys, do: 1.0, else: 0.0) end
  way = if phase == :hunt, do: :boids_vec.normalize({axis.(:right, :left), axis.(:up, :down)}), else: {0.0, 0.0}
  speed = if :a in keys and stamina > 0, do: 14.0, else: 7.5
  :boids_vec.scale(:boids_vec.sub(:boids_vec.scale(way, speed), vel), 4.0)
end

# Decide: a burst uses stamina, and with no burst the stamina comes back.
breathe = fn %{keys: keys, dt: dt}, %{vel: vel, data: %{stamina: s} = data} = boid ->
  burst = :a in keys and s > 0 and :boids_vec.norm(vel) > 1.0
  %{boid | data: %{data | stamina: if(burst, do: max(s - 45 * dt, 0.0), else: min(s + 15 * dt, 100.0))}}
end

# Act: the predator stays in the reef and out of the rocks, and looks
# where it swims.
out_of_rock = fn {cx, cy, r}, at ->
  offset = :boids_vec.sub(at, {cx, cy})

  case :boids_vec.norm(offset) do
    d when d >= r + 1.0 -> at
    d when d == 0 -> {cx + r + 1.0, cy}
    d -> :boids_vec.add({cx, cy}, :boids_vec.scale(offset, (r + 1.0) / d))
  end
end

bound = fn %{pos: {x, y}, vel: {vx, vy} = vel, data: %{angle: angle} = data} = boid ->
  pos = Enum.reduce(rocks, {min(max(x, 1.0), 159.0), min(max(y, 1.0), 89.0)}, out_of_rock)
  %{boid | pos: pos, data: %{data | angle: if(:boids_vec.norm(vel) > 0.5, do: :math.atan2(vy, vx), else: angle)}}
end

predator = %{
  kind: :predator,
  id: :predator,
  group: :predator,
  pos: {150.0, 82.0},
  perception: 8,
  max_speed: 14.0,
  max_force: 80,
  rules: [{fins, 1.0}],
  decide: breathe,
  act: bound,
  data: %{kind: :predator, angle: 0.0, stamina: 100.0}
}

# The steps of the game, at each tick.
# Catch: the predator catches the fish that it touches, with a chance
# from the number of the other fish near that fish: sure with 0 or 1,
# and 1 in 10 with 8 or more. After a try, it waits 0.6 second.
chance = fn
  near when near <= 1 -> 1.0
  near when near >= 8 -> 0.1
  near -> 1.0 - 0.9 * (near - 1) / 7
end

bite = fn
  %{world: world, time: time}, %{phase: :hunt, wait: wait} = game when time >= wait ->
    {:ok, %{pos: at}} = :boids.lookup(world, :predator)
    near_fish = for %{group: :fish} = f <- :boids.near(world, at, 8.0), do: f

    case for(%{dist: d} = f <- near_fish, d <= 2.0, do: f) do
      [] ->
        game

      [%{id: id, offset: o} | _] ->
        near = Enum.count(near_fish, fn %{id: other, offset: p} -> other != id and :boids_vec.dist(p, o) <= 6.0 end)

        if :rand.uniform() <= chance.(near) do
          :boids.remove(world, id)
          %{game | caught: game.caught + 1, wait: time + 0.6}
        else
          %{game | misses: game.misses + 1, wait: time + 0.6}
        end
    end

  _tick, game ->
    game
end

# Schools: each second, the schools are the flocks of the fish
# (boids:flocks/2). A school of 3 fish or fewer swims to the nearest
# larger school for 3 seconds. Each 8 seconds, a new school of 5 fish
# comes in at a side of the reef, while the reef has fewer than 40 fish.
center = fn points ->
  :boids_vec.scale(Enum.reduce(points, {0.0, 0.0}, fn p, s -> :boids_vec.add(p, s) end), 1 / length(points))
end

schools = fn
  %{world: world, time: time}, %{phase: :hunt, second: s} = game when time >= s ->
    at = for %{id: id, group: :fish, pos: p} <- :boids.snapshot(world), into: %{}, do: {id, p}
    flocks = for flock <- :boids.flocks(world, 10), f = Enum.filter(flock, &Map.has_key?(at, &1)), f != [], do: f
    {small, large} = Enum.split_with(flocks, &(length(&1) <= 3))
    centers = for f <- large, do: center.(Enum.map(f, &at[&1]))

    sent =
      for f <- small, centers != [] do
        here = center.(Enum.map(f, &at[&1]))
        to = Enum.min_by(centers, &:boids_vec.dist(&1, here))
        for id <- f, do: :boids.update(world, id, %{rules: [{:seek, 1.6, %{target: to}} | swim]})
        f
      end

    if rem(s, 8) == 0 and map_size(at) < 40 do
      for f <- school.({Enum.random([6.0, 154.0]), 15 + :rand.uniform() * 60}, 5), do: :boids.add(world, f)
    end

    %{
      game
      | second: s + 1,
        joins: [{time + 3.0, List.flatten(sent)} | game.joins],
        schools: length(large) + Enum.count(small, &(length(&1) >= 2)),
        alone: Enum.count(small, &(length(&1) == 1))
    }

  _tick, game ->
    game
end

# Back: after 3 seconds, a fish that went to another school has its own
# rules again.
back = fn %{world: world, time: time}, game ->
  {over, later} = Enum.split_with(game.joins, fn {until, _} -> until <= time end)
  for {_, ids} <- over, id <- ids, do: :boids.update(world, id, %{rules: swim})
  %{game | joins: later}
end

# The end: after 90 seconds, the hunt is over. The readings for the page.
finish = fn %{world: world, time: time}, %{caught: caught, misses: misses} = game ->
  phase = if time >= seconds, do: :over, else: game.phase
  {:ok, %{data: %{stamina: stamina}}} = :boids.lookup(world, :predator)

  message =
    cond do
      phase == :over -> "The time is over. You caught #{caught} fish, with #{misses} misses."
      caught == 0 -> "Swim to a fish and touch it. A fish with many fish near it is hard to catch."
      true -> "Look for a fish that is alone: it is easy to catch."
    end

  Map.merge(%{game | phase: phase}, %{
    message: message,
    readings: [
      {"Time", max(0, ceil(seconds - time))},
      {"Caught", caught},
      {"Misses", misses},
      {"Schools", game.schools},
      {"Alone", game.alone},
      {"Stamina", round(stamina)}
    ]
  })
end

%{
  box: {160, 90},
  ground: :water,
  obstacles: rocks,
  kinds: [
    %{name: :fish, shape: :fish, color: :gold, size: 1.0},
    %{name: :predator, shape: :shark, color: :rock, size: 2.8}
  ],
  boids: [predator | Enum.flat_map([{20, 45}, {64, 14}, {132, 34}, {80, 78}], &school.(&1, 10))],
  keys: %{a: "Burst"},
  game: %{phase: :hunt, caught: 0, misses: 0, wait: 0.0, second: 1, joins: [], schools: 4, alone: 0},
  step: [bite, schools, back, finish]
}
