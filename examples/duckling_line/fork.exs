# Duckling Line, a fork. You are a mother duck on a pond. A lost
# duckling that sees you, or a duckling of your line, joins the end of
# the line. Lead the line to the nest. Swim with the arrows, and hold A
# to hurry: you are fast, but the ducklings cannot follow. Change a rule
# or a weight, then press Run.

# The ponds. A rock and a bed of reeds are {x, y, radius}: obstacles of
# the world. The nest is {x0, y0, x1, y1}. A try in par seconds or less
# gets a star.
ponds = [
  %{
    name: "Quiet corner",
    ducklings: 5,
    pikes: 0,
    mother: {12.0, 45.0},
    nest: {138, 32, 156, 58},
    rocks: [{62, 62, 5}, {96, 24, 6}],
    reeds: [{40, 20, 6}, {112, 70, 7}],
    par: 60
  },
  %{
    name: "Reed maze",
    ducklings: 7,
    pikes: 1,
    mother: {12.0, 20.0},
    nest: {138, 62, 156, 86},
    rocks: [{54, 40, 6}, {88, 66, 5}, {118, 30, 5}],
    reeds: [{36, 66, 7}, {72, 18, 7}, {100, 46, 6}, {130, 50, 5}],
    par: 80
  },
  %{
    name: "Pike water",
    ducklings: 9,
    pikes: 2,
    mother: {80.0, 8.0},
    nest: {70, 72, 90, 88},
    rocks: [{40, 30, 6}, {120, 30, 6}, {80, 46, 5}],
    reeds: [{24, 62, 7}, {136, 62, 7}, {60, 70, 5}, {100, 70, 5}],
    par: 100
  },
  %{
    name: "Long way home",
    ducklings: 11,
    pikes: 3,
    mother: {148.0, 45.0},
    nest: {4, 34, 22, 56},
    rocks: [{120, 20, 6}, {112, 68, 6}, {72, 45, 7}, {38, 22, 5}, {38, 70, 5}],
    reeds: [{92, 30, 6}, {92, 62, 6}, {56, 12, 6}, {56, 80, 6}],
    par: 120
  }
]

pond = {{2, 2}, {158, 88}}
inside = fn {x, y}, {x0, y0, x1, y1} -> x >= x0 and x <= x1 and y >= y0 and y <= y1 end

# The mother: her force is a rule of her own, a fun that reads the keys.
# With no key, she stops.
paddle = fn %{vel: vel}, _near, %{keys: keys} ->
  axis = fn plus, minus -> if(plus in keys, do: 1.0, else: 0.0) - if(minus in keys, do: 1.0, else: 0.0) end
  speed = if :a in keys, do: 12.0, else: 6.0
  want = :boids_vec.scale(:boids_vec.normalize({axis.(:right, :left), axis.(:up, :down)}), speed)
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end

mother = fn pos ->
  %{
    kind: :mother,
    id: :mother,
    group: :mother,
    pos: pos,
    perception: 8,
    max_speed: 12.0,
    max_force: 60,
    rules: [{:avoid, 2.0, %{lookahead: 0.6}}, {paddle, 1.0}],
    act: fn %{pos: {x, y}} = boid -> %{boid | pos: {min(max(x, 1.0), 159.0), min(max(y, 1.0), 89.0)}} end
  }
end

# The rules of a duckling for its look: lost, in a line, or safe in the
# nest. A pike near it scares it: it flees fast.
rules = fn
  {:safe, _scared}, {x0, y0, x1, y1} ->
    {[
       {:contain, 3.0, %{bounds: {{x0, y0}, {x1, y1}}, margin: 1.5}},
       {:separation, 1.2, %{radius: 2}},
       {:wander, 0.4}
     ], 1.5}

  {:lost, scared}, _nest ->
    {[
       {:avoid, 3.0, %{lookahead: 1.0}},
       {:contain, 2.0, %{bounds: pond, margin: 5}},
       {:flee, if(scared, do: 4.0, else: 0.0), %{target: {:group, :pikes}, radius: 12}},
       {:separation, 1.2, %{radius: 2}},
       {:wander, 0.6}
     ], if(scared, do: 9, else: 2.5)}

  {:line, scared}, _nest ->
    {[
       {:avoid, 3.0, %{lookahead: 0.8}},
       {:contain, 2.0, %{bounds: pond, margin: 4}},
       {:flee, if(scared, do: 4.0, else: 0.0), %{target: {:group, :pikes}, radius: 12}},
       {:leader, 2.0, %{target: {:related, :follows}, distance: 2.8, slow_radius: 5}},
       {:separation, 1.0, %{radius: 2.0}}
     ], if(scared, do: 10, else: 8)}
end

# A duckling is in the line of the mother when its chain of leaders
# comes to the mother, or to a duckling that is safe in the nest. It
# reads the world with the funs lookup and related of seen.
in_line = fn
  _id, _lookup, _related, 0, _up ->
    false

  nil, _lookup, _related, _n, _up ->
    false

  :mother, _lookup, _related, _n, _up ->
    true

  id, lookup, related, n, up ->
    case lookup.(id) do
      {:ok, %{data: %{safe: true}}} ->
        true

      {:ok, _row} ->
        case related.(id, :follows) do
          [next | _] -> up.(next, lookup, related, n - 1, up)
          [] -> false
        end

      :error ->
        false
    end
end

# Decide: the look of a duckling, and what it asks the game (ask). With
# no leader, it asks to join when it sees the mother, or a duckling of
# her line, near it. A duckling too far from its leader for 2 seconds
# asks to leave it. A duckling that comes into the nest in a line is
# safe, and leaves its leader: the ducklings behind it follow it in.
duckling = fn
  _seen, %{state: %{look: {:safe, _}}} = boid ->
    boid

  %{neighbors: near, lookup: lookup, related: related, dt: dt, game: %{nest: nest}},
  %{id: id, pos: pos, state: %{look: look, far: far, scared: scared} = state} = boid ->
    leader = List.first(related.(id, :follows))
    pike = Enum.any?(near, &(&1.group == :pikes and &1.dist <= 9.0))
    scared = if pike, do: 1.5, else: max(0.0, scared - dt)
    line = in_line.(leader, lookup, related, 30, in_line)

    far =
      case leader && lookup.(leader) do
        {:ok, %{pos: at}} -> if :boids_vec.dist(pos, at) > 12.0, do: far + dt, else: 0.0
        _ -> 0.0
      end

    sees =
      Enum.any?(near, fn
        %{group: :mother, dist: d} -> d <= 4.5
        %{dist: d, data: %{line: true, safe: false}} -> d <= 4.5
        _ -> false
      end)

    {new_look, data} =
      case {leader, inside.(pos, nest)} do
        {nil, _} ->
          {{:lost, scared > 0}, %{kind: :lost, line: false, safe: false, ask: if(sees, do: :join, else: :none)}}

        {_, true} ->
          {{:safe, false}, %{kind: :safe, line: false, safe: true, ask: :leave}}

        {_, false} ->
          {{:line, scared > 0},
           %{
             kind: if(line, do: :line, else: :lost),
             line: line,
             safe: false,
             ask: if(far >= 2.0, do: :leave, else: :none)
           }}
      end

    boid =
      if new_look == look do
        boid
      else
        {r, speed} = rules.(new_look, nest)
        :boids_boid.update(boid, %{rules: r, max_speed: speed})
      end

    %{boid | data: data, state: %{state | look: new_look, far: far, scared: scared}}
end

ducklings = fn places, nest ->
  {r, speed} = rules.({:lost, false}, nest)

  for {p, n} <- Enum.with_index(places) do
    %{
      kind: :lost,
      id: {:duckling, n},
      group: :ducklings,
      pos: p,
      vel: :boids_vec.random_unit(2),
      perception: 12,
      max_speed: speed,
      rules: r,
      data: %{kind: :lost, line: false, safe: false, ask: :none},
      state: %{look: {:lost, false}, far: 0.0, scared: 0.0},
      decide: duckling
    }
  end
end

# A pike swims slowly under the water. It does not eat a duckling, but
# it scares it.
pike = fn n, pos ->
  %{
    kind: :pikes,
    id: {:pike, n},
    group: :pikes,
    pos: pos,
    vel: :boids_vec.scale(:boids_vec.random_unit(2), 2.0),
    perception: 10,
    max_speed: 3.0,
    min_speed: 1.0,
    rules: [
      {:avoid, 3.0, %{lookahead: 1.5}},
      {:contain, 2.0, %{bounds: {{24, 8}, {136, 82}}, margin: 8}},
      {:separation, 1.0, %{radius: 12}},
      {:wander, 1.0}
    ]
  }
end

# A pond: random places on the water for the ducklings and the pikes,
# not in an obstacle, not near the nest, and not near the mother.
free = fn
  _p, 0, _away, acc, _free ->
    acc

  %{mother: m, nest: {x0, y0, x1, y1}, rocks: rocks, reeds: reeds} = p, count, away, acc, free ->
    pos = {28 + :rand.uniform() * 104, 8 + :rand.uniform() * 74}

    good =
      :boids_vec.dist(pos, m) > away and not inside.(pos, {x0 - 6, y0 - 6, x1 + 6, y1 + 6}) and
        Enum.all?(rocks ++ reeds, fn {x, y, r} -> :boids_vec.dist(pos, {x, y}) > r + 3 end)

    if good, do: free.(p, count - 1, away, [pos | acc], free), else: free.(p, count, away, acc, free)
end

boids = fn %{mother: m, nest: nest, ducklings: d, pikes: k} = p ->
  [mother.(m) | ducklings.(free.(p, d, 14, [], free), nest)] ++
    for {pos, n} <- Enum.with_index(free.(p, k, 30, [], free)), do: pike.(n, pos)
end

start = fn number, time ->
  %{nest: nest, rocks: rocks, reeds: reeds} = p = Enum.at(ponds, number - 1)

  %{
    number: number,
    pond: p,
    nest: nest,
    total: p.ducklings,
    safe: 0,
    line: 0,
    breaks: 0,
    start: time,
    time: 0,
    phase: :swimming,
    marks: for({x, y, r} <- reeds, do: {x, y, :leaf, r}),
    obstacles: rocks ++ reeds
  }
end

# The steps of the game, at each tick.
# Look: the boids, for the other steps.
look = fn %{world: world}, game -> Map.put(game, :boids, :boids.snapshot(world)) end

# Relate: the game does what the ducklings ask, one at a time, so two
# ducklings never get the same place. A duckling joins the end of the
# line of the mother: the last boid of the chain of followers.
tail = fn
  _world, id, 0, _tail ->
    id

  world, id, n, tail ->
    case :boids.related_to(world, id, :follows) do
      [next | _] -> tail.(world, next, n - 1, tail)
      [] -> id
    end
end

relate = fn %{world: world}, %{boids: boids, breaks: breaks} = game ->
  asks = for %{id: id, data: %{ask: ask, line: line}} <- boids, ask != :none, do: {id, ask, line}

  breaks =
    Enum.reduce(asks, breaks, fn
      {id, :join, _line}, n ->
        if :boids.related(world, id, :follows) == [],
          do: :boids.relate(world, id, :follows, tail.(world, :mother, 30, tail))

        n

      {id, :leave, line}, n ->
        case :boids.related(world, id, :follows) do
          [] ->
            n

          leaders ->
            for l <- leaders, do: :boids.unrelate(world, id, :follows, l)
            n + if(line, do: 1, else: 0)
        end
    end)

  %{game | breaks: breaks}
end

# Count: the ducklings in the line, the safe ducklings, and the end of
# the pond when all the ducklings are safe.
count = fn %{time: time}, %{boids: boids, phase: phase} = game ->
  safe = Enum.count(boids, &match?(%{data: %{safe: true}}, &1))
  line = Enum.count(boids, &match?(%{data: %{line: true}}, &1))
  done = phase == :swimming and safe >= game.total

  %{
    game
    | safe: safe,
      line: line,
      phase: if(done, do: :done, else: phase),
      time: if(phase == :swimming, do: floor(time - game.start), else: game.time)
  }
end

# The end of a pond: one star, a star for a try in par seconds, and a
# star for a line that did not break. The readings for the page.
finish = fn _tick, %{number: n, pond: %{name: name, par: par}, nest: {x0, y0, x1, y1}} = game ->
  %{phase: phase, safe: safe, line: line, total: total, breaks: breaks, time: time} = game
  lost = max(total - safe - line, 0)
  stars = 1 + if(time <= par, do: 1, else: 0) + if(breaks == 0, do: 1, else: 0)

  message =
    cond do
      phase == :done -> "All the ducklings are safe in #{time} seconds: #{stars} of 3 stars. Press B for the next pond."
      lost == 0 -> "Pond #{n} of #{length(ponds)}, #{name}. All the ducklings are with you. Lead the line to the nest."
      true -> "Pond #{n} of #{length(ponds)}, #{name}. #{lost} lost: swim near them."
    end

  game
  |> Map.delete(:boids)
  |> Map.merge(%{
    message: message,
    zones: [{x0, y0, x1, y1, :gold, "Nest"}],
    readings: [
      {"Pond", n},
      {"In the line", line},
      {"Safe", "#{safe} of #{total}"},
      {"Lost", lost},
      {"Breaks", breaks},
      {"Time", time}
    ]
  })
end

# Next: B after the nest starts the next pond. The boids and the
# obstacles go, and the boids and the obstacles of the pond come.
next = fn
  %{world: world, keys: keys, time: time}, %{phase: :done, number: n} = game ->
    if :b in keys do
      for %{id: id} <- :boids.snapshot(world), do: :boids.remove(world, id)
      for %{id: id} <- :boids.obstacles(world), do: :boids.remove_obstacle(world, id)
      %{pond: p, obstacles: obstacles} = new = start.(rem(n, length(ponds)) + 1, time)
      for {{x, y, r}, k} <- Enum.with_index(obstacles), do: :boids.set_obstacle(world, {:rock, k}, {x, y}, r)
      for b <- boids.(p), do: {:ok, _} = :boids.add(world, b)
      Map.merge(game, new)
    else
      game
    end

  _tick, game ->
    game
end

%{obstacles: obstacles, pond: first_pond} = first = start.(1, 0.0)

%{
  box: {160, 90},
  ground: :water,
  obstacles: obstacles,
  kinds: [
    %{name: :mother, shape: :duck, color: :fur, size: 2.6},
    %{name: :lost, shape: :duckling, color: :wool, size: 1.5},
    %{name: :line, shape: :duckling, color: :gold, size: 1.5},
    %{name: :safe, shape: :duckling, color: :gold, size: 1.5},
    %{name: :pikes, shape: :shark, color: :rock, size: 2.6}
  ],
  boids: boids.(first_pond),
  keys: %{a: "Hurry", b: "Next pond"},
  game: first,
  step: [look, relate, count, finish, next]
}
