# Swoop Wing, a fork. Move your ship along the ground with the arrows,
# and shoot with A. Wings of swifts fly in along curved paths and take
# their places in a formation. Then a wing dives at your ship behind its
# leader. Shoot a leader, and its wing scatters until a new leader takes
# it. Change a rule or a weight, then press Run.

width = 160.0
ground = 6.0

# The path of a wing that flies in: two cubic curves, each as 7 points.
bezier = fn {x0, y0}, {x1, y1}, {x2, y2}, {x3, y3} ->
  for k <- 0..6 do
    t = k / 6
    {a, b, c, d} = {(1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t ** 2, t ** 3}
    {a * x0 + b * x1 + c * x2 + d * x3, a * y0 + b * y1 + c * y2 + d * y3}
  end
end

curves = fn [p0, p1, p2, p3], [q1, q2, q3] -> bezier.(p0, p1, p2, p3) ++ tl(bezier.(p3, q1, q2, q3)) end
mirror = fn points -> for {x, y} <- points, do: {width - x, y} end
side = curves.([{2.0, 80.0}, {44.0, 82.0}, {36.0, 30.0}, {80.0, 28.0}], [{118.0, 26.0}, {120.0, 52.0}, {100.0, 56.0}])
high = curves.([{40.0, 88.0}, {40.0, 50.0}, {14.0, 34.0}, {44.0, 24.0}], [{74.0, 14.0}, {96.0, 36.0}, {78.0, 50.0}])
paths = [side, mirror.(side), high, mirror.(high)]

# The formation: 2 rows of 12 places, 8 apart. Each half of a row has
# one wing. The formation moves slowly from side to side.
slots = fn k, size ->
  cols = if rem(k, 2) == 0, do: Enum.to_list((6 - size)..5), else: Enum.to_list(6..(5 + size))
  middle = Enum.at(cols, div(size, 2))
  for col <- [middle | cols -- [middle]], do: {(col - 5.5) * 8.0, elem({80.0, 72.0}, div(k, 2))}
end

place = fn {dx, y}, leader, t ->
  {width / 2 + 10.0 * :math.sin(2 * :math.pi() * t / 8.0) + dx, y + if(leader, do: 2.0, else: 0.0)}
end

# The rules of a swift in each mode.
birds = %{radius: 2.5, groups: [:birds]}

rules = fn
  :enter, path, _ ->
    {[{:follow, 3.0, %{path: path, ahead: 6.0, predict: 0.3}}, {:separation, 1.5, birds}], 24.0}

  :form, place, _ ->
    {[{:arrive, 3.0, %{target: place, slow_radius: 5.0}}, {:separation, 1.0, birds}], 24.0}

  :dive, _, speed ->
    {[{:pursue, 3.0, %{target: {:boid, :ship}, max_time: 1.5}}, {:separation, 1.0, birds}], speed}

  :escort, _, speed ->
    {[{:leader, 3.0, %{target: {:related, :follows}, distance: 3.0, slow_radius: 4.0}}, {:separation, 1.5, birds}],
     speed * 1.5}

  :scatter, point, _ ->
    {[
       {:flee, 3.0, %{target: point, radius: 20.0}},
       {:separation, 3.0, %{radius: 9.0, groups: [:birds]}},
       {:contain, 2.0, %{margin: 8.0}}
     ], 20.0}
end

switch = fn %{data: data} = boid, mode, arg ->
  {r, speed} = rules.(mode, arg, 22.0)
  size = Map.get(%{dive: 1, escort: 1, scatter: 2}, mode, 0)
  force = if mode == :escort, do: 100.0, else: 60.0
  :boids_boid.update(boid, %{rules: r, max_speed: speed, max_force: force, data: %{data | mode: mode, size: size}})
end

# Decide: the mode of a swift. The game tells it when its wing dives
# (dives), and when its leader fell (scatters).
swift = fn %{game: %{time: t, dives: dives, scatters: scatters}, related: related, lookup: lookup},
           %{id: id, pos: {_, y} = pos, data: %{wing: k, leader: leader, mode: mode, slot: slot}, state: state} = boid ->
  home = place.(slot, leader, t + 0.2)
  formed = fn -> :boids_boid.update(boid, %{rules: elem(rules.(:form, home, 0), 0)}) end

  case {mode, Map.get(scatters, k), Map.get(dives, k)} do
    {:scatter, {_, until}, _} when t < until ->
      boid

    {:scatter, _, _} ->
      switch.(boid, :form, home)

    {_, {point, until}, _} when t < until ->
      switch.(boid, :scatter, point)

    {:enter, _, _} ->
      if :boids_vec.dist(pos, List.last(state.path)) < 6.0, do: switch.(boid, :form, home), else: boid

    {:form, _, {until, escorts}} when until != state.dove and t < until ->
      cond do
        leader -> %{switch.(boid, :dive, nil) | state: %{state | dove: until}}
        id in escorts -> %{switch.(boid, :escort, nil) | state: %{state | dove: until}}
        true -> formed.()
      end

    {:dive, _, _} when y < 12.0 ->
      switch.(boid, :form, home)

    {:dive, _, {until, _}} when t < until ->
      boid

    {:dive, _, _} ->
      switch.(boid, :form, home)

    {:escort, _, _} ->
      diving =
        case related.(id, :follows) do
          [l | _] -> match?({:ok, %{data: %{mode: :dive}}}, lookup.(l))
          [] -> false
        end

      if diving and y >= 12.0, do: boid, else: switch.(boid, :form, home)

    {:form, _, _} ->
      formed.()
  end
end

bird = fn id, k, slot, path, leader ->
  {r, speed} = rules.(:enter, path, 0)

  %{
    id: id,
    group: :birds,
    pos: hd(path),
    vel: :boids_vec.scale(:boids_vec.normalize(:boids_vec.sub(Enum.at(path, 1), hd(path))), 16.0),
    perception: 9.5,
    max_speed: speed,
    max_force: 60.0,
    rules: r,
    data: %{kind: if(leader, do: :leaders, else: :swifts), wing: k, leader: leader, mode: :enter, slot: slot, size: 0},
    state: %{path: path, dove: nil},
    decide: swift
  }
end

# The ship: its force is a rule of its own, a fun that reads the keys.
drive = fn %{vel: {vx, _}}, _near, %{keys: keys} ->
  want = if(:right in keys, do: 34.0, else: 0.0) - if(:left in keys, do: 34.0, else: 0.0)
  {(want - vx) * 6.0, 0.0}
end

ship = %{
  kind: :ship,
  id: :ship,
  group: :ship,
  pos: {80.0, ground},
  perception: 6.0,
  max_speed: 40.0,
  max_force: 400.0,
  rules: [{drive, 1.0}],
  decide: fn %{game: %{time: t, safe: safe}}, %{data: data} = boid ->
    %{boid | data: %{data | size: if(t < safe, do: 2, else: 1)}}
  end,
  act: fn %{pos: {x, _}, vel: {vx, _}} = boid ->
    along = min(max(x, 4.0), 156.0)
    %{boid | pos: {along, ground}, vel: {if(along == x, do: vx, else: 0.0), 0.0}}
  end,
  data: %{kind: :ship, angle: :math.pi() / 2, size: 2}
}

shot = fn kind, pos, vel ->
  speed = :boids_vec.norm(vel)
  %{kind: kind, group: kind, pos: pos, vel: vel, min_speed: speed, max_speed: speed, perception: 1.0, rules: []}
end

# The steps of the game, at each tick.
# Look: the time, and the boids for the other steps.
look = fn %{world: world, time: t}, game -> Map.merge(game, %{time: t, boids: :boids.snapshot(world)}) end

# Shoot: a spark each 0.28 seconds while A is down, 2 in the sky at most.
shoot = fn %{world: world, keys: keys, time: t}, %{boids: boids, reload: reload} = game ->
  sparks = Enum.count(boids, &(&1.group == :sparks))

  case {:a in keys and t >= reload and sparks < 2, for(%{id: :ship, pos: p} <- boids, do: p)} do
    {true, [{x, y}]} ->
      {:ok, _} = :boids.add(world, shot.(:sparks, {x, y + 2.5}, {0.0, 64.0}))
      %{game | reload: t + 0.28}

    _ ->
      game
  end
end

# Hits: a spark hits a swift, a quill or a swift hits the ship, and a
# shot that leaves the sky goes. A fallen leader scatters its wing.
points = fn %{mode: mode, leader: leader} ->
  50 * if(mode in [:dive, :escort], do: 2, else: 1) * if(leader, do: 3, else: 1)
end

hits = fn %{world: world, time: t}, %{boids: boids, safe: safe} = game ->
  swifts = Enum.filter(boids, &(&1.group == :birds))
  [%{pos: ship_pos}] = Enum.filter(boids, &(&1.id == :ship))

  hit =
    for %{group: :sparks, id: s, pos: p} <- boids, %{pos: q} = b <- swifts, :boids_vec.dist(p, q) < 3.0, do: {s, b}

  down = hit |> Enum.map(&elem(&1, 1)) |> Enum.uniq()
  for id <- Enum.uniq(Enum.map(hit, &elem(&1, 0))) ++ Enum.map(down, & &1.id), do: :boids.remove(world, id)

  for %{id: id, group: group, pos: {x, y}} <- boids,
      group in [:sparks, :quills],
      y > 92 or y < -2 or x < -2 or x > 162,
      do: :boids.remove(world, id)

  scatter = for %{pos: p, data: %{leader: true, wing: k}} <- down, into: %{}, do: {k, {p, t + 1.4}}

  touch =
    t >= safe and Enum.any?(boids, &(&1.group in [:birds, :quills] and :boids_vec.dist(&1.pos, ship_pos) < 3.0))

  %{
    game
    | score: game.score + Enum.sum(for b <- down, do: points.(b.data)),
      ships: game.ships - if(touch, do: 1, else: 0),
      safe: if(touch, do: t + 2.0, else: safe),
      scatters: Map.merge(game.scatters, scatter)
  }
end

# Quills: a leader that dives throws a quill at the ship below it.
quills = fn %{world: world, time: t}, %{boids: boids, throw: throw} = game ->
  [%{pos: {sx, sy} = ship_pos}] = Enum.filter(boids, &(&1.id == :ship))
  aims = for %{pos: {x, y} = p, data: %{mode: :dive}} <- boids, y - sy > 16, y - sy < 50, abs(x - sx) < 14, do: p

  case aims do
    [p | _] when t >= throw ->
      aim = :boids_vec.normalize(:boids_vec.sub(ship_pos, p))
      quill = shot.(:quills, :boids_vec.add(p, :boids_vec.scale(aim, 2.0)), :boids_vec.scale(aim, 30.0))
      {:ok, _} = :boids.add(world, quill)
      %{game | throw: t + 0.6}

    _ ->
      game
  end
end

# Waves: a wave starts when the wave before it is gone. Its wings fly in
# one after the other, the leader first. Each other swift of a wing gets
# the relation follows to the leader.
waves = fn %{world: world, time: t}, %{boids: boids, queue: queue, wave: wave} = game ->
  game =
    case {Enum.any?(boids, &(&1.group == :birds)), queue, game.waves} do
      {false, [], [sizes | more]} ->
        new =
          for {size, k} <- Enum.with_index(sizes), {slot, i} <- Enum.with_index(slots.(k, size)) do
            {t + 1.0 + k * 1.8 + i * 0.3, {:swift, wave + 1, k, i}, k, slot, Enum.at(paths, k), i == 0}
          end

        %{game | queue: new, wave: wave + 1, waves: more}

      _ ->
        game
    end

  {due, later} = Enum.split_with(game.queue, &(elem(&1, 0) <= t))

  for {_, id, k, slot, path, leader} <- due do
    {:ok, _} = :boids.add(world, bird.(id, k, slot, path, leader))

    unless leader do
      for %{id: l, data: %{wing: ^k, leader: true}} <- boids, do: :boids.relate(world, id, :follows, l)
    end
  end

  %{game | queue: later}
end

# Dive: each 4.5 seconds, a wing in the formation dives: its leader, and
# 2 of its swifts.
dive = fn
  %{time: t}, %{boids: boids, next: next} = game when t >= next ->
    case for %{data: %{leader: true, mode: :form, wing: k}} <- boids, do: k do
      [] ->
        %{game | next: t + 0.5}

      ready ->
        k = Enum.random(ready)
        escorts = Enum.take(for(%{id: id, data: %{wing: ^k, leader: false}} <- boids, do: id), 2)
        %{game | next: t + 4.5, dives: Map.put(game.dives, k, {t + 5.0, escorts})}
    end

  _tick, game ->
    game
end

# Lead: after a scatter, the swift of the wing nearest to the place of
# the old leader is the new leader. The other swifts follow it.
lead = fn %{world: world, time: t}, %{boids: boids, scatters: scatters} = game ->
  over = for {k, {_, until}} <- scatters, until <= t, do: k

  for k <- over do
    wing = for %{data: %{wing: ^k, slot: {dx, y}}} = b <- boids, do: {abs(dx) + y, b}

    case Enum.sort_by(wing, &elem(&1, 0)) do
      [] ->
        :ok

      [{_, %{id: new, data: data}} | others] ->
        :boids.update(world, new, %{data: %{data | leader: true, kind: :leaders}})

        for {_, %{id: id}} <- others do
          for old <- :boids.related(world, id, :follows), do: :boids.unrelate(world, id, :follows, old)
          :boids.relate(world, id, :follows, new)
        end
    end
  end

  %{game | scatters: Map.drop(scatters, over)}
end

# The end: all the waves are gone, or all the ships. The readings, and
# the places of the formation for the page.
finish = fn %{world: world, time: t}, %{boids: boids, score: score, ships: ships, wave: wave} = game ->
  swifts = Enum.filter(boids, &(&1.group == :birds))

  phase =
    cond do
      ships <= 0 -> :lost
      game.waves == [] and game.queue == [] and swifts == [] and wave > 0 -> :won
      true -> :play
    end

  if phase != :play, do: :boids.set_time_scale(world, 0.0)

  message =
    case phase do
      :won -> "All the waves are gone. You win!"
      :lost -> "All your ships are gone."
      :play -> "Shoot a leader with a gold crest, and its wing scatters."
    end

  game
  |> Map.delete(:boids)
  |> Map.merge(%{
    message: message,
    readings: [{"Score", score}, {"Ships", max(ships, 0)}, {"Wave", wave}],
    marks: for(%{data: %{slot: s, leader: l}} <- swifts, {x, y} <- [place.(s, l, t)], do: {x, y, :wool, 0.9})
  })
end

%{
  box: {width, 90},
  ground: :night,
  kinds: [
    %{name: :ship, shape: :skiff, color: :warm, size: 2.6},
    %{name: :swifts, shape: :swift, color: :wool, size: 2.0},
    %{name: :leaders, shape: :swift, color: :gold, size: 2.4},
    %{name: :sparks, shape: :spark, color: :warm, size: 0.55},
    %{name: :quills, shape: :quill, color: :plum, size: 1.1}
  ],
  boids: [ship],
  keys: %{a: "Shoot"},
  game: %{
    time: 0.0,
    score: 0,
    ships: 3,
    safe: 2.0,
    reload: 0.0,
    throw: 0.0,
    next: 6.0,
    wave: 0,
    waves: [[5, 5], [5, 5, 6]],
    queue: [],
    dives: %{},
    scatters: %{}
  },
  step: [look, shoot, hits, quills, waves, dive, lead, finish]
}
