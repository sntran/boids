# Night Fold, a fork. You are a sheepdog: bring the sheep into the fold
# before the night. At night, wolves take the sheep that are outside.
# Move with the arrows, and hold A to run. Change a rule or a weight,
# then press Run.

# The fold is a pen with an opening in its wall at the left.
{fx0, fy0, fx1, fy1} = {128, 30, 152, 60}
opening = 16
inside = fn {x, y} -> x > fx0 + 1.5 and x < fx1 - 1.5 and y > fy0 + 1.5 and y < fy1 - 1.5 end
middle = (fy0 + fy1) / 2

# The fence posts are obstacles: the rule avoid moves a sheep around them.
posts =
  for(x <- fx0..fx1//2, y <- [fy0, fy1], do: {x * 1.0, y * 1.0, 1.1}) ++
    for(y <- (fy0 + 2)..(fy1 - 2)//2, do: {fx1 * 1.0, y * 1.0, 1.1}) ++
    for y <- (fy0 + 2)..(fy1 - 2)//2, abs(y - middle) >= opening / 2, do: {fx0 * 1.0, y * 1.0, 1.1}

# A sheep grazes, stays near the other sheep, and flees the dog and the wolves.
graze = [
  {:avoid, 4.0, %{lookahead: 1.2}},
  {:contain, 3.0, %{bounds: {{2, 2}, {158, 88}}, margin: 5}},
  {{:flee, :dog}, 4.0, %{target: {:group, :dog}, radius: 14}},
  {{:flee, :wolves}, 4.0, %{target: {:group, :wolves}, radius: 12}},
  {:separation, 1.5, %{radius: 2.5}},
  {:cohesion, 1.0},
  {:alignment, 0.6},
  {:wander, 0.5}
]

penned = [
  {:contain, 4.0, %{bounds: {{fx0 + 3, fy0 + 3}, {fx1 - 3, fy1 - 3}}, margin: 3}},
  {:separation, 1.5, %{radius: 2.5}},
  {:wander, 0.3}
]

# Decide: a sheep that sees the dog or a wolf near it runs fast.
afraid = fn
  %{group: :dog, dist: d} -> d <= 14
  %{group: :wolves, dist: d} -> d <= 12
  _ -> false
end

sheep_decide = fn
  %{neighbors: near}, %{group: :sheep} = boid ->
    :boids_boid.update(boid, %{max_speed: if(Enum.any?(near, afraid), do: 8.0, else: 2.2)})

  _seen, boid ->
    boid
end

# Act: the fence stops a sheep, but at the opening. A sheep that comes
# into the fold through the opening is penned: other group, other rules.
through = fn {x1, y1}, {x2, y2} ->
  line = fx0 + 1.5
  x1 <= line and x2 > line and abs(y1 + (y2 - y1) * (line - x1) / (x2 - x1) - middle) < opening / 2
end

sheep_act = fn
  %{group: :sheep, pos: pos, vel: vel, state: last} = boid ->
    case {inside.(pos), inside.(last) or through.(last, pos)} do
      {false, _} ->
        %{boid | state: pos}

      {true, true} ->
        :boids_boid.update(%{boid | state: pos}, %{
          group: :penned,
          rules: penned,
          max_speed: 2.0,
          data: %{kind: :penned}
        })

      {true, false} ->
        %{boid | pos: last, vel: :boids_vec.scale(vel, -0.3)}
    end

  boid ->
    boid
end

# The dog: its force is a rule of its own, a fun that reads the keys.
legs = fn %{vel: vel}, _near, %{keys: keys} ->
  axis = fn plus, minus -> if(plus in keys, do: 1.0, else: 0.0) - if(minus in keys, do: 1.0, else: 0.0) end
  speed = if :a in keys, do: 14.0, else: 7.0
  want = :boids_vec.scale(:boids_vec.normalize({axis.(:right, :left), axis.(:up, :down)}), speed)
  :boids_vec.scale(:boids_vec.sub(want, vel), 5.0)
end

dog_act = fn %{pos: {x, y}} = boid -> %{boid | pos: {min(max(x, 1.0), 159.0), min(max(y, 1.0), 89.0)}} end

# The wolves come at night. A wolf hunts the sheep outside the fold, and flees the dog.
wolf = fn pos ->
  %{
    kind: :wolves,
    group: :wolves,
    pos: pos,
    perception: 30,
    max_speed: 9.5,
    max_force: 40,
    rules: [
      {:avoid, 4.0, %{lookahead: 1.0}},
      {:contain, 3.0, %{bounds: {{1, 1}, {159, 89}}, margin: 3}},
      {:flee, 5.0, %{target: {:group, :dog}, radius: 10}},
      {:pursue, 1.5, %{target: {:group, :sheep}}},
      {:wander, 0.6}
    ]
  }
end

# The sheep start in two groups, away from the fold and the dog.
centers = for _ <- [1, 2], do: {35 + :rand.uniform() * 70, 15 + :rand.uniform() * 60}

sheep =
  for i <- 1..14 do
    {cx, cy} = Enum.at(centers, rem(i, 2))
    pos = {cx + :rand.uniform() * 12 - 6, cy + :rand.uniform() * 12 - 6}

    %{
      kind: :sheep,
      group: :sheep,
      pos: pos,
      vel: :boids_vec.random_unit(2),
      perception: 20,
      max_speed: 2.2,
      rules: graze,
      state: pos,
      decide: sheep_decide,
      act: sheep_act
    }
  end

dog = %{
  kind: :dog,
  id: :dog,
  group: :dog,
  pos: {10.0, 45.0},
  perception: 6,
  max_speed: 14,
  max_force: 80,
  rules: [{legs, 1.0}],
  act: dog_act
}

# The steps of the game, at each tick: the count, the night, the wolves, and the end.
{day, night} = {60, 25}

count = fn %{world: world}, game ->
  rows = :boids.snapshot(world)
  %{game | penned: Enum.count(rows, &(&1.group == :penned)), outside: Enum.count(rows, &(&1.group == :sheep))}
end

dark = fn
  %{world: world, time: time}, %{phase: :day} = game when time >= day ->
    for pos <- [{2.0, 20.0}, {80.0, 88.0}, {2.0, 70.0}], do: {:ok, _} = :boids.add(world, wolf.(pos))
    %{game | phase: :night}

  _tick, game ->
    game
end

hunt = fn %{world: world}, game ->
  rows = :boids.snapshot(world)

  taken =
    for %{group: :wolves, pos: p} <- rows,
        %{group: :sheep, id: id, pos: q} <- rows,
        :boids_vec.dist(p, q) <= 1.6,
        uniq: true,
        do: id

  for id <- taken, do: :boids.remove(world, id)
  %{game | lost: game.lost + length(taken)}
end

finish = fn %{time: time}, %{phase: phase, penned: inside, outside: out, lost: lost} = game ->
  phase = if phase != :done and (out == 0 or time >= day + night), do: :done, else: phase
  left = max(0, round(if phase == :day, do: day - time, else: day + night - time))

  message =
    cond do
      phase == :day -> "Bring the sheep into the fold before the night."
      phase == :night -> "Night: the wolves hunt the sheep outside the fold."
      inside * 2 >= inside + out + lost -> "Well done: half of the sheep or more are in the fold."
      true -> "The night is over, and fewer than half of the sheep are in the fold."
    end

  zones = [{fx0, fy0, fx1, fy1, :cool, "Fold"}] ++ if(phase == :night, do: [{0, 0, 160, 90, :rock}], else: [])

  Map.merge(%{game | phase: phase}, %{
    message: message,
    zones: zones,
    readings: [{"In the fold", inside}, {"Lost", lost}, {"Clock", left}]
  })
end

%{
  box: {160, 90},
  ground: :grass,
  obstacles: posts,
  kinds: [
    %{name: :sheep, shape: :sheep, color: :wool, size: 1.4},
    %{name: :penned, shape: :sheep, color: :gold, size: 1.4},
    %{name: :dog, shape: :dog, color: :fur, size: 2.2},
    %{name: :wolves, shape: :wolf, color: :rock, size: 2.5}
  ],
  boids: [dog | sheep],
  keys: %{a: "Run"},
  game: %{phase: :day, penned: 0, outside: 14, lost: 0},
  step: [count, dark, hunt, finish]
}
