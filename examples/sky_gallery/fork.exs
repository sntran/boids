# Sky Gallery, a fork. Shoot the balloon drones over the fair. Phone:
# point it (aim), tap to fire, tap with two fingers or turn it face down
# and up to load. Computer: the mouse or the arrows aim, a click or A
# fires, B or R loads. Drones dodge the sight. Change a weight, Run.

# The rounds: the goal, the flocks at one time, their size and speed,
# the alert (times dodge), the points of the sky of a leader, the
# seconds of the bonus flocks, and the decoys (most, seconds).
rounds = [
  %{
    name: "Gates open",
    goal: 1500,
    flocks: 2,
    size: 4,
    speed: 8.0,
    alert: 1.0,
    stations: 3,
    bonus: [26],
    decoys: 1,
    every: 8.0
  },
  %{
    name: "Lantern hour",
    goal: 2200,
    flocks: 3,
    size: 4,
    speed: 9.0,
    alert: 1.1,
    stations: 3,
    bonus: [18, 44],
    decoys: 2,
    every: 6.5
  },
  %{
    name: "Night parade",
    goal: 3000,
    flocks: 3,
    size: 5,
    speed: 10.0,
    alert: 1.2,
    stations: 4,
    bonus: [14, 32, 50],
    decoys: 3,
    every: 5.0
  },
  %{
    name: "Last ride",
    goal: 3800,
    flocks: 4,
    size: 5,
    speed: 11.0,
    alert: 1.3,
    stations: 4,
    bonus: [12, 28, 46],
    decoys: 4,
    every: 4.0
  }
]

# The seconds of a round, and the shots of the gun.
seconds = 60.0
shots = 6
# The points of a hit, and the largest gap from a shot to a boid hit.
points = %{drones: 100, leaders: 300, racers: 250, decoys: -300}
reach = %{drones: 3.0, leaders: 3.6, racers: 2.8, decoys: 3.2}

# A point out of a side (1 to 4), the point out of the nearest side,
# and points of the sky, each 30 or more from the last.
entry = fn
  1 -> {-4.0, 12 + :rand.uniform() * 66}
  2 -> {164.0, 12 + :rand.uniform() * 66}
  3 -> {16 + :rand.uniform() * 128, -4.0}
  _ -> {16 + :rand.uniform() * 128, 94.0}
end

exit = fn {x, y} ->
  elem(Enum.min([{x, {-14.0, y}}, {160 - x, {174.0, y}}, {y, {x, -14.0}}, {90 - y, {x, 104.0}}]), 1)
end

station = fn from ->
  far =
    for _ <- 1..20, p = {18 + :rand.uniform() * 124, 14 + :rand.uniform() * 62}, :boids_vec.dist(p, from) >= 30, do: p

  hd(far ++ [{80.0, 45.0}])
end

stations = fn n, from -> Enum.scan(1..n, from, fn _, last -> station.(last) end) end

# The gap from a shot to the way of a boid in the last 0.15 seconds
# (the page drew the boid a moment before).
gap = fn p, pos, v ->
  from = :boids_vec.sub(pos, :boids_vec.scale(v, 0.15))
  way = :boids_vec.sub(pos, from)
  l2 = :boids_vec.dot(way, way)
  k = if l2 > 0, do: min(max(:boids_vec.dot(:boids_vec.sub(p, from), way) / l2, 0.0), 1.0), else: 1.0
  :boids_vec.dist(p, :boids_vec.add(from, :boids_vec.scale(way, k)))
end

# The rules of a role in a mode. A leader flies to its points of the
# sky, holds its place while it calls its flock, and leaves. A drone
# follows its leader (the relation follows), flees a shot, goes back,
# drifts when its leader fell, and leaves. Racers cross the sky. All
# dodge the sight.
dodge = fn a, r -> {:dodge, 6.0 * a, %{groups: [:sight], radius: r, horizon: 1.0}} end
follow = fn w, slow, d -> {:leader, w, %{target: {:related, :follows}, distance: d, slow_radius: slow}} end
apart = fn w, r, groups -> {:separation, w, %{radius: r, groups: groups}} end
keep = fn m -> {:contain, 2.0, %{margin: m}} end

rules = fn
  :leader, :cruise, p, a ->
    [
      {:arrive, 2.0, %{target: p, slow_radius: 10.0}},
      {:wander, 0.6},
      dodge.(a, 9.0),
      apart.(1.0, 10.0, [:leaders]),
      keep.(8.0)
    ]

  :leader, :call, p, a ->
    [{:arrive, 3.0, %{target: p, slow_radius: 6.0}}, dodge.(a, 9.0), keep.(8.0)]

  :leader, :leave, p, a ->
    [{:arrive, 2.0, %{target: p, slow_radius: 1.0}}, {:wander, 0.3}, dodge.(a, 9.0)]

  :drone, :flock, _, a ->
    [follow.(2.5, 3.0, 3.0), apart.(1.5, 3.0, [:drones, :leaders]), dodge.(a, 8.0), {:wander, 0.4}, keep.(6.0)]

  :drone, :scatter, p, _ ->
    [{:flee, 3.0, %{target: p, radius: 20.0}}, apart.(2.0, 5.0, [:drones]), keep.(6.0)]

  :drone, :rejoin, _, a ->
    [follow.(4.0, 5.0, 4.0), apart.(1.5, 3.0, [:drones, :leaders]), dodge.(a, 8.0), keep.(6.0)]

  :drone, :lost, _, a ->
    [{:wander, 1.5, %{jitter: 3.0}}, apart.(1.2, 4.0, [:drones]), dodge.(a / 2, 8.0), keep.(6.0)]

  :drone, :leave, p, _ ->
    [follow.(2.0, 6.0, 4.0), {:arrive, 1.0, %{target: p, slow_radius: 1.0}}, apart.(1.0, 3.0, [:drones])]

  :racer_lead, _, p, a ->
    [{:arrive, 2.0, %{target: p, slow_radius: 1.0}}, dodge.(a / 2, 6.0)]

  :racer, _, p, a ->
    [
      follow.(3.0, 4.0, 3.0),
      {:arrive, 0.5, %{target: p, slow_radius: 1.0}},
      apart.(1.5, 2.5, [:racers]),
      dodge.(a / 2, 6.0)
    ]
end

# The speed of a mode, as a part of the speed of the flock.
paces = %{{:leader, :leave} => 1.3, {:drone, :flock} => 1.25, {:drone, :scatter} => 1.7, {:drone, :rejoin} => 1.5}
paces = Map.merge(paces, %{{:drone, :lost} => 0.6, {:drone, :leave} => 1.4, {:racer, :race} => 1.15})
pace = fn role, mode -> Map.get(paces, {role, mode}, 1.0) end

# The size on the page: the mode of a drone, 1 for a leader that calls.
size = fn
  :drone, m -> %{flock: 0, scatter: 1, rejoin: 2, lost: 3, leave: 4}[m]
  :leader, :call -> 1
  :racer_lead, _ -> 1
  _, _ -> 0
end

# A new mode or target (set is not the mode): new rules and speed.
switch = fn
  %{data: %{role: r, mode: m, set: s, target: p, speed: v, alert: a} = d} = b when m != s ->
    :boids_boid.update(%{b | data: %{d | set: m, size: size.(r, m)}}, %{
      rules: rules.(r, m, p, a),
      max_speed: v * pace.(r, m)
    })

  b ->
    b
end

# Decide of a drone. After a scatter it goes back to its leader, or it
# is lost when its leader fell (and leaves 5 seconds later). It leaves
# with its leader.
think = fn %{game: %{time: t}, related: related, lookup: lookup}, %{id: id, pos: pos, data: %{mode: m} = d} = b ->
  go = fn mode, p -> %{d | mode: mode, target: p, since: t} end

  leader =
    case m not in [:lost, :leave] and related.(id, :follows) do
      [l | _] -> lookup.(l)
      _ -> :none
    end

  d =
    case {m, leader} do
      {:scatter, _} when t - d.since < 0.8 -> d
      {:scatter, {:ok, _}} -> go.(:rejoin, :none)
      {:lost, _} when t - d.since >= 5.0 -> go.(:leave, exit.(pos))
      {:lost, _} -> d
      {:leave, _} -> d
      {_, {:ok, %{data: %{mode: :leave, target: x}}}} -> go.(:leave, x)
      {:rejoin, {:ok, %{pos: at}}} -> if :boids_vec.dist(pos, at) <= 8.0, do: go.(:flock, :none), else: d
      {_, {:ok, _}} -> d
      _ -> go.(:lost, :none)
    end

  switch.(%{b | data: d})
end

# Decide of a leader. Near its point (or after 9 seconds) it goes to
# the next one; after the last one it leaves. It calls 1.2 seconds, and
# more until the drones that it sees are back (4 seconds at most).
lead = fn %{game: %{time: t}, neighbors: near}, %{pos: pos, data: %{flock: k, mode: m, since: since} = d} = b ->
  back = not Enum.any?(near, &match?(%{group: :drones, data: %{flock: ^k, mode: dm}} when dm != :flock, &1))
  next = :boids_vec.dist(pos, d.target) < 5.0 or t - since > 9.0

  d =
    case {m, next, d.stations} do
      {:cruise, true, [p | rest]} ->
        %{d | target: p, stations: rest, since: t, set: :none}

      {:cruise, true, []} ->
        %{d | mode: :leave, target: exit.(pos), since: t}

      {:call, _, [p | rest]} when t - since >= 4.0 or (t - since >= 1.2 and back) ->
        %{d | mode: :cruise, target: p, stations: rest, since: t}

      _ ->
        d
    end

  switch.(%{b | data: d})
end

# Decide of a decoy: its size on the page is its life, from 10 to 0.
fade = fn %{game: %{time: t}}, %{data: d} = b -> %{b | data: %{d | size: max(0, round(2 * (d.until - t)))}} end

# The sight. Decide: its velocity is its move to the aim of the game
# (45 at most), so drones see where it goes; its size is the shots
# left (7 out of a round). Act: it is at the aim.
aim = fn
  %{game: %{aim: a, ammo: n, phase: ph}, dt: dt}, %{pos: p, data: d} = b when dt > 0 ->
    v = :boids_vec.scale(:boids_vec.sub(a, p), 1 / dt)
    v = if :boids_vec.norm(v) > 45.0, do: :boids_vec.set_norm(v, 45.0), else: v
    %{b | vel: v, data: %{d | aim: a, size: if(ph == :play, do: n, else: 7)}}

  _, b ->
    b
end

hold = fn %{data: %{aim: a}} = b -> %{b | pos: a} end

# A flock: a leader, and drones that follow it. A bonus has racers.
flock = fn w, %{count: c, time: t} = g, racers, pos, [to | rest], n, speed, alert ->
  k = c + 1
  head = :boids_vec.normalize(:boids_vec.sub(to, pos))

  one = fn role, mode, at, data ->
    v = speed * pace.(role, mode)
    own = %{leader: %{decide: lead}, drone: %{decide: think}}[role] || %{}

    Map.merge(own, %{
      group: %{leader: :leaders, drone: :drones, racer_lead: :racers, racer: :racers}[role],
      pos: at,
      vel: :boids_vec.scale(head, 0.8 * v),
      max_speed: v,
      rules: rules.(role, mode, to, alert),
      perception: if(role == :leader, do: 14.0, else: 12.0),
      max_force: if(racers, do: 60.0, else: 40.0),
      data:
        Map.merge(data, %{
          flock: k,
          role: role,
          mode: mode,
          set: mode,
          target: to,
          since: t,
          speed: speed,
          alert: alert,
          size: size.(role, mode)
        })
    })
  end

  {lr, dr, lm, dm} = if racers, do: {:racer_lead, :racer, :race, :race}, else: {:leader, :drone, :cruise, :flock}
  {:ok, l} = :boids.add(w, one.(lr, lm, pos, %{stations: rest}))

  for i <- 1..n do
    off = {:rand.uniform() * 3 - 1.5, :rand.uniform() * 3 - 1.5}

    {:ok, id} =
      :boids.add(w, one.(dr, dm, :boids_vec.add(:boids_vec.sub(pos, :boids_vec.scale(head, 2.5 * i)), off), %{}))

    :boids.relate(w, id, :follows, l)
  end

  %{g | count: k, flocks: Map.put(g.flocks, k, {n + 1, 0})}
end

add = fn g, n -> %{g | score: g.score + n, points: g.points + n} end

# A shot scatters the drones 16 or nearer, and their leaders call them.
startle = fn w, p, t, boids ->
  ks =
    for %{id: id, group: :drones, pos: pos, data: %{flock: k, mode: m} = d} <- boids,
        m != :leave,
        :boids_vec.dist(pos, p) <= 16.0,
        uniq: true do
      :boids.update(w, id, %{data: %{d | mode: :scatter, target: p, since: t, set: :none}})
      k
    end

  for %{id: id, group: :leaders, pos: pos, data: %{flock: k, mode: :cruise} = d} <- boids, k in ks do
    :boids.update(w, id, %{data: %{d | mode: :call, target: pos, stations: [d.target | d.stations], since: t}})
  end
end

# A shot costs one shot, and hits the boid nearest to it on its way. A
# flock with no leader is lost. All of a flock gives 500 more.
shoot = fn
  w, p, %{phase: :play, ammo: n, time: t, boids: boids} = g when n > 0 ->
    g = %{g | ammo: n - 1, fired: g.fired + 1}

    near =
      for %{group: grp, pos: pos, vel: v} = b <- boids,
          is_map_key(points, grp),
          gp = gap.(p, pos, v),
          gp <= reach[grp],
          do: {gp, b}

    case Enum.sort_by(near, &elem(&1, 0)) do
      [] ->
        startle.(w, p, t, boids)
        g

      [{_, %{id: id, group: grp, data: d} = hit} | _] ->
        :boids.remove(w, id)
        startle.(w, p, t, boids -- [hit])
        g = add.(%{g | hits: g.hits + 1, boids: boids -- [hit]}, points[grp])
        kf = d[:flock]

        case g.flocks do
          %{^kf => {all, got}} ->
            add.(%{g | flocks: %{g.flocks | kf => {all, got + 1}}}, if(got + 1 == all, do: 500, else: 0))

          _ ->
            g
        end
    end

  _, _, g ->
    g
end

# The fair under the sky: tents and a carousel.
fair =
  for {x, y, c, r} <- [
        {34, 68, :warm, 11},
        {128, 70, :gold, 8},
        {128, 20, :cool, 7},
        {36, 21, :plum, 7},
        {80, 45, :cool, 9}
      ],
      mark <- [{x, y, c, r}, {x, y, :wool, r * 0.75}, {x, y, :gold, r * 0.15}],
      do: mark

# The steps of the game, at each tick.
# Look: the time, the boids, and the flocks that are in the sky.
look = fn %{world: w, time: t}, g ->
  boids = :boids.snapshot(w)
  g = Map.put(%{g | time: t}, :boids, boids)
  %{g | flocks: Map.take(g.flocks, for(%{data: %{flock: k}} <- boids, do: k))}
end

# Gun: the sight goes to the aim (on a phone, after the calibration) or
# to a tap, and the arrows move it; face down, it stays. A tap or A
# fires. Two fingers, B, or face down and up again loads.
gun = fn %{world: w, sense: %{aim: now, face: face} = s, events: events, keys: keys, dt: dt}, g0 ->
  aimed = s.device == :computer or (s.motion == :on and g0.calibrated)

  {sight, fire, loads, g} =
    Enum.reduce(events, {g0.aim, [], 0, g0}, fn
      %{kind: :tap, count: c}, {at, fi, l, g} when c >= 2 -> {at, fi, l + 1, g}
      %{kind: :tap, point: p}, {at, fi, l, g} when aimed or p == :undefined -> {at, [:sight | fi], l, g}
      %{kind: :tap, point: p}, {_, fi, l, g} -> {p, [p | fi], l, g}
      %{kind: :face, down: true}, {at, fi, l, g} -> {at, fi, l, %{g | flipped: true}}
      %{kind: :face, down: false}, {at, fi, l, %{flipped: true} = g} -> {at, fi, l + 1, %{g | flipped: false}}
      %{kind: :calibrate}, {at, fi, l, g} -> {at, fi, l, %{g | calibrated: true}}
      _, acc -> acc
    end)

  on = fn k -> Enum.count(keys, &(&1 == k)) end
  dir = {on.(:right) - on.(:left), on.(:up) - on.(:down)}

  {x, y} =
    if face == :down,
      do: g0.aim,
      else: :boids_vec.add(if(aimed and now != g0.seen, do: now, else: sight), :boids_vec.scale(dir, 60 * dt))

  sight = {min(max(x, 0.0), 160.0), min(max(y, 0.0), 90.0)}
  new = fn k -> k in keys and k not in g0.keys end
  load = (loads > 0 or new.(:b)) and g.phase == :play
  g = %{g | aim: sight, seen: now, keys: keys, ammo: if(load, do: shots, else: g.ammo)}
  fire = Enum.reverse(fire) ++ if(new.(:a), do: [:sight], else: [])
  Enum.reduce(fire, g, fn p, g -> shoot.(w, if(p == :sight, do: sight, else: p), g) end)
end

# Sky: the flocks (a new one 1.5 seconds after the last), the bonus
# flocks, and a decoy from a leader that the sight watches 0.6 seconds.
# A boid that leaves stops out of the box; a decoy after 5 seconds.
sky = fn %{world: w, time: t, dt: dt}, %{phase: ph, boids: boids, aim: sight} = g ->
  rd = Enum.at(rounds, g.round - 1)

  for %{id: id, pos: {x, y} = pos, vel: v, data: %{mode: m}} <- boids,
      m in [:leave, :race],
      x < -6 or x > 166 or y < -6 or y > 96,
      :boids_vec.dot(v, :boids_vec.sub(pos, {80.0, 45.0})) > 0,
      do: :boids.remove(w, id)

  for %{id: id, data: %{until: u}} <- boids, t >= u, do: :boids.remove(w, id)

  watched =
    Enum.sort(for %{group: :leaders, pos: pos} <- boids, d = :boids_vec.dist(pos, sight), d <= 14.0, do: {d, pos})

  g =
    case watched do
      [{_, from} | _] when ph == :play and g.watch + dt >= 0.6 and t >= g.decoy ->
        if Enum.count(boids, &(&1.group == :decoys)) < rd.decoys do
          :boids.add(w, %{
            group: :decoys,
            pos: from,
            perception: 6.0,
            max_speed: 7.0,
            max_force: 20.0,
            decide: fade,
            data: %{until: t + 5.0, size: 10},
            rules: [
              {:arrive, 2.0, %{target: {:boid, :sight}, slow_radius: 8.0}},
              {:wander, 0.5},
              apart.(1.0, 3.0, [:decoys])
            ]
          })
        end

        %{g | watch: 0.0, decoy: t + rd.every}

      [_ | _] ->
        %{g | watch: g.watch + dt}

      [] ->
        %{g | watch: 0.0}
    end

  active = Enum.count(boids, &match?(%{group: :leaders, data: %{mode: m}} when m != :leave, &1))

  g =
    if ph == :play and t >= g.next and active < rd.flocks and length(boids) + rd.size + 1 <= 56 do
      at = entry.(:rand.uniform(4))
      flock.(w, %{g | next: t + 1.5}, false, at, stations.(rd.stations, at), rd.size, rd.speed, rd.alert)
    else
      g
    end

  case g.bonus do
    [sec | rest] when ph == :play and t - g.t0 >= sec ->
      side = :rand.uniform(2)
      {x, y} = entry.(side)
      to = {if(side == 1, do: 174.0, else: -14.0), min(max(y + :rand.uniform() * 40 - 20, 10.0), 80.0)}
      flock.(w, %{g | bonus: rest}, true, {x, y}, [to], 3, 26.0, rd.alert)

    _ ->
      g
  end
end

# Clock: at the end of a round the flocks leave. With the goal, the next
# round starts 4 seconds later (or you win); with less, you lose.
clock = fn
  %{world: w, time: t}, %{phase: :play, t0: t0, round: n} = g when t - t0 >= seconds ->
    for %{id: id, pos: pos, data: %{role: r, mode: m} = d} <- g.boids, r not in [:racer_lead, :racer], m != :leave do
      :boids.update(w, id, %{data: %{d | mode: :leave, target: exit.(pos), since: t, set: :none}})
    end

    phase =
      cond do
        g.points < Enum.at(rounds, n - 1).goal -> :over
        n >= length(rounds) -> :won
        true -> :clear
      end

    %{g | t0: t, phase: phase}

  %{time: t}, %{phase: :clear, t0: t0, round: n} = g when t - t0 >= 4.0 ->
    rd = Enum.at(rounds, n)

    %{
      g
      | phase: :play,
        round: n + 1,
        t0: t,
        points: 0,
        ammo: shots,
        next: t + 1.0,
        bonus: rd.bonus,
        watch: 0.0,
        decoy: t + rd.every
    }

  _, g ->
    g
end

# The end: the message and the readings.
finish = fn _, %{phase: ph, round: n, points: pt, score: s} = g ->
  %{name: name, goal: goal} = Enum.at(rounds, n - 1)
  of = length(rounds)

  message =
    case ph do
      :play ->
        "Round #{n} of #{of}, #{name}: make #{goal} points in #{round(seconds)} seconds. A drone sees your sight and moves out of its way, so aim and fire fast."

      :clear ->
        "Round #{n} is clear, with #{pt} points. The next round has more flocks, and they are faster."

      :won ->
        "All #{of} rounds are clear. Your score is #{s}, with #{g.hits} hits in #{g.fired} shots. You win!"

      :over ->
        "The round ended with #{pt} of #{goal} points, and the game is over. Your score is #{s}."
    end

  left = if ph == :play, do: max(0, ceil(seconds - (g.time - g.t0))), else: 0

  readings = [
    {"Round", "#{n} of #{of}"},
    {"Score", s},
    {"Goal", "#{pt} of #{goal}"},
    {"Time", "#{left} s"},
    {"Shots", "#{g.ammo} of #{shots}"}
  ]

  g |> Map.merge(%{message: message, readings: readings}) |> Map.delete(:boids)
end

%{
  box: {160, 90},
  ground: :grass,
  kinds: [
    %{name: :sight, shape: :gunsight, color: :warm, size: 3.0},
    %{name: :drones, shape: :drone, color: :cool, size: 2.2},
    %{name: :leaders, shape: :lead_drone, color: :gold, size: 2.8},
    %{name: :racers, shape: :racer, color: :leaf, size: 1.9},
    %{name: :decoys, shape: :decoy, color: :plum, size: 2.4}
  ],
  sense: %{
    use: %{aim: "move the sight", tap: ["fire", "load the gun"], face: "load the gun"},
    codes: %{face: ["KeyR"]}
  },
  keys: %{a: "Fire", b: "Load"},
  boids: [
    %{
      id: :sight,
      group: :sight,
      pos: {80.0, 45.0},
      perception: 1.0,
      max_speed: 1000.0,
      rules: [],
      decide: aim,
      act: hold,
      data: %{aim: {80.0, 45.0}, size: shots}
    }
  ],
  game: %{
    time: 0.0,
    phase: :play,
    round: 1,
    t0: 0.0,
    next: 1.0,
    bonus: hd(rounds).bonus,
    count: 0,
    flocks: %{},
    score: 0,
    points: 0,
    ammo: shots,
    fired: 0,
    hits: 0,
    aim: {80.0, 45.0},
    seen: {80.0, 45.0},
    keys: [],
    flipped: false,
    calibrated: false,
    watch: 0.0,
    decoy: hd(rounds).every,
    marks: fair
  },
  step: [look, gun, sky, clock, finish]
}
