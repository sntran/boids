# Swarm Table, a fork. A pinball table with three swarms of wasps. Launch
# the ball, keep it up with the flippers, and nudge the table. A ball that
# crosses a swarm scores. Hit a built nest 3 times to open it, and open
# the three nests to win. Change a weight, then press Run.
#
# Touch or click a half of the field for a flipper, pull down and let go
# to launch, and shake the phone to nudge. Keys: the arrows (or Z and M)
# for the flippers; hold A (or the down arrow) and let go to launch; B or
# N to nudge. A hard shake, or three nudges in 4 seconds, is a tilt: the
# flippers stop until the ball drains.

# U goes across the table (0 to 90), V up it (0 to 160). Up the table is
# +x of the world: on a phone in portrait, the table is upright.
at = fn u, v -> {v * 1.0, 90.0 - u} end
rad = fn d -> d * :math.pi() / 180 end
rest = at.(85, 5)
nests = [at.(16, 78), at.(68, 78), at.(42, 96)]
bumpers = [at.(30, 106), at.(54, 106), at.(42, 118)]
# The flippers, 13 long: {side, pivot, angle at rest, angle up}.
flippers = [{:left, at.(26, 20), rad.(-118), rad.(-60)}, {:right, at.(58, 20), rad.(118), rad.(60)}]
# The walls: {bounce, kick, tag, points}. The gate lets the ball out of
# the lane of the plunger, and not back.
arch = for k <- 0..8, do: at.(45 + 43 * :math.cos(:math.pi() * k / 8), 115 + 43 * :math.sin(:math.pi() * k / 8))

lines =
  [
    {0.45, 0.0, :wall, [at.(88, 0) | arch] ++ [at.(2, 56)]},
    {0.5, 24.0, :sling, [at.(2, 56), at.(17, 30)]},
    {0.45, 0.0, :wall, [at.(17, 30), at.(26, 20), at.(26, 0)]},
    {0.45, 0.0, :wall, [at.(58, 0), at.(58, 20), at.(67, 30)]},
    {0.5, 24.0, :sling, [at.(67, 30), at.(82, 56)]},
    {0.45, 0.0, :wall, [at.(82, 0), at.(82, 108)]},
    {0.2, 0.0, :wall, [at.(82, 2.9), at.(88, 2.9)]},
    {0.3, 0.0, :gate, [at.(82, 108), at.(88, 114)]}
  ] ++ for(u <- [24, 36, 48, 60], do: {0.5, 0.0, :wall, [at.(u, 128), at.(u, 138)]})

# What the ball touches: a line from a along ab (k = 1 / |ab|²), with a
# box, a normal, a reach (to a wall 2.1, to a bumper 5.0), a bounce, a
# kick and a tag.
thing = fn {xa, ya} = a, {xb, yb} = b, r, e, k, tg ->
  ab = :boids_vec.sub(b, a)
  box = {min(xa, xb) - r, min(ya, yb) - r, max(xa, xb) + r, max(ya, yb) + r}
  {box, a, ab, 1 / max(:boids_vec.dist2(a, b), 1.0e-9), :boids_vec.normalize(:boids_vec.orthogonal(ab)), r, e, k, tg}
end

things =
  for({e, k, tg, ps} <- lines, {a, b} <- Enum.zip(Enum.drop(ps, -1), tl(ps)), do: thing.(a, b, 2.1, e, k, tg)) ++
    for(c <- bumpers, do: put_elem(thing.(c, c, 5.0, 0.6, 26.0, :bumper), 4, {0.0, 0.0}))

# The things near each square of 8 by 8.
grid =
  Enum.group_by(
    for(
      {{lx, ly, hx, hy}, _, _, _, _, _, _, _, _} = t <- things,
      i <- floor(lx / 8 - 1)..floor(hx / 8 + 1),
      j <- floor(ly / 8 - 1)..floor(hy / 8 + 1),
      do: {{i, j}, t}
    ),
    &elem(&1, 0),
    &elem(&1, 1)
  )

# The point of a line nearest to p, and the distance to a line.
closest = fn p, a, ab, k ->
  :boids_vec.add(a, :boids_vec.scale(ab, max(0.0, min(1.0, :boids_vec.dot(:boids_vec.sub(p, a), ab) * k))))
end

gap = fn p, a, b ->
  ab = :boids_vec.sub(b, a)
  :boids_vec.dist(p, closest.(p, a, ab, 1 / max(:boids_vec.dot(ab, ab), 1.0e-9)))
end

# The wasps. The group of a wasp is its swarm. The mode gives the rules:
# home (near its nest), scatter (away from the ball), build (back home).
rules = fn
  :home, c, _ ->
    [{:wander, 1.2}, {:arrive, 0.8, %{target: c, slow_radius: 7}}, {:cohesion, 0.5}, {:separation, 1.2, %{radius: 1.8}}] ++
      [{:flee, 5.0, %{target: {:group, :ball}, radius: 9}}]

  :scatter, _, p ->
    [{:flee, 3.0, %{target: p}}, {:separation, 1.0, %{radius: 2.5}}, {:wander, 0.6}] ++
      [{:contain, 2.0, %{margin: 4, bounds: {{24.0, 10.0}, {150.0, 86.0}}}}]

  :build, c, _ ->
    [
      {:arrive, 2.5, %{target: c, slow_radius: 6}},
      {:cohesion, 1.0},
      {:flee, 5.0, %{target: {:group, :ball}, radius: 9}}
    ]
end

# The changes for a mode. The size on the page shows the mode.
swarm = fn m, i, p, t ->
  %{
    rules: rules.(m, Enum.at(nests, i - 1), p),
    max_speed: %{home: 6.0, scatter: 16.0, build: 10.0}[m],
    data: %{kind: :wasp, mode: m, size: %{home: 0, scatter: 1, build: 2}[m], nest: i, until: t + 1.5 + :rand.uniform()}
  }
end

# Decide: the end of a scatter, and a change between build and home.
wasp = fn %{game: %{time: t}}, %{pos: p, data: %{mode: m, nest: i, until: u}} = b ->
  f = :boids_vec.dist(p, Enum.at(nests, i - 1))

  cond do
    m == :scatter and t >= u -> :boids_boid.update(b, swarm.(:build, i, p, t))
    m == :build and f <= 3.5 -> :boids_boid.update(b, swarm.(:home, i, p, t))
    m == :home and f >= 9.0 -> :boids_boid.update(b, swarm.(:build, i, p, t))
    true -> b
  end
end

# A flipper turns up at 15 radians in a second, and down at 9.
move = fn a, held, {_, _, lo, up}, dt ->
  {to, w} = if held, do: {up, 15.0}, else: {lo, 9.0}
  if a < to, do: min(a + w * dt, to), else: max(a - w * dt, to)
end

flip = fn %{game: %{flips: fl}}, %{id: {:flipper, s}} = b -> %{b | data: %{angle: elem(fl[s], 0)}} end

spring = fn %{game: %{pull: pu}}, b ->
  Map.merge(b, %{pos: :boids_vec.sub(rest, {1.6 + 3.0 * pu, 0.0}), data: %{size: round(pu * 10)}})
end

# The ball: ready (on the plunger), play, or gone (not shown). In play,
# its one rule is the slope of the table, a rule of its own.
slope = fn _, _, _ -> {-40.0, 0.0} end

# A contact in a step from p0 to p1: the ball goes back out, and bounces.
contact = fn p0, {_, a, ab, k, nm, r, e, kk, tg}, {p1, v, hs} ->
  s0 = :boids_vec.dot(:boids_vec.sub(p0, a), nm)
  s1 = :boids_vec.dot(:boids_vec.sub(p1, a), nm)

  touch =
    if s0 * s1 < 0 do
      x = :boids_vec.lerp(p0, p1, s0 / (s0 - s1))
      cx = closest.(x, a, ab, k)
      if :boids_vec.dist(x, cx) < r, do: {cx, :boids_vec.scale(nm, s0 / abs(s0))}
    else
      c = closest.(p1, a, ab, k)
      d = :boids_vec.dist(p1, c)
      if d < r and d > 1.0e-6, do: {c, :boids_vec.scale(:boids_vec.sub(p1, c), 1 / d)}
    end

  case touch do
    nil ->
      {p1, v, hs}

    {c, n} ->
      vn = :boids_vec.dot(v, n)
      v1 = if vn < 0, do: :boids_vec.sub(v, :boids_vec.scale(n, (1 + e) * vn)), else: v
      out = :boids_vec.add(c, :boids_vec.scale(n, r))
      if kk > 0 and vn < -4.0, do: {out, :boids_vec.add(v1, :boids_vec.scale(n, kk)), [tg | hs]}, else: {out, v1, hs}
  end
end

# A flipper that turns from a0 to a1 pushes the ball out of its face,
# with the speed of the face.
paddle = fn p0, dt, {pv, a0, a1}, {p1, v, hs} = acc ->
  s0 = :boids_vec.dot(:boids_vec.sub(p0, pv), {-:math.sin(a0), :math.cos(a0)})
  nm = {-:math.sin(a1), :math.cos(a1)}
  s1 = :boids_vec.dot(:boids_vec.sub(p1, pv), nm)
  l = :boids_vec.dot(:boids_vec.sub(p1, pv), {:math.cos(a1), :math.sin(a1)})

  if (s0 * s1 < 0 or abs(s1) < 2.9) and l > -2.9 and l < 15.9 do
    n = :boids_vec.scale(nm, if(s0 < 0, do: -1.0, else: 1.0))
    vn = :boids_vec.dot(:boids_vec.sub(v, :boids_vec.scale(nm, (a1 - a0) / dt * min(max(l, 0.0), 13.0))), n)
    out = :boids_vec.add(p1, :boids_vec.scale(n, 2.9 - :boids_vec.dot(:boids_vec.sub(p1, pv), n)))
    {out, if(vn < 0, do: :boids_vec.sub(v, :boids_vec.scale(n, 1.3 * vn)), else: v), hs}
  else
    acc
  end
end

# Decide: a launch, a nudge, or the place on the plunger. In play, keep
# the start of the step and the flippers.
ball = fn %{dt: dt, game: %{phase: ph, shot: {n, what}, pull: pu, flips: fl}},
          %{pos: p, vel: v, data: %{mode: m0} = d, state: %{shot: n0} = s} = b ->
  {m, p1, v1} =
    case {m0, ph, n != n0, what} do
      {_, e, _, _} when e in [:over, :won] -> {:gone, rest, {0.0, 0.0}}
      {:ready, _, true, {:launch, sp}} -> {:play, rest, {sp, 0.0}}
      {:play, _, true, {:nudge, push}} -> {:play, p, :boids_vec.limit(:boids_vec.add(v, push), 120.0)}
      {:play, _, _, _} -> {:play, p, v}
      {_, :ready, _, _} -> {:ready, :boids_vec.sub(rest, {3.0 * pu, 0.0}), {0.0, 0.0}}
      {mo, _, _, _} -> {mo, p, v}
    end

  b1 = if m == m0, do: b, else: :boids_boid.update(b, %{rules: if(m == :play, do: [{slope, 1.0}], else: [])})
  fls = for {sd, pv, _, _} = f <- flippers, m == :play, {a, h} <- [fl[sd]], do: {pv, a, move.(a, h, f, dt)}

  %{
    b1
    | pos: p1,
      vel: v1,
      data: %{d | mode: m, size: if(m == :gone, do: 0, else: 1)},
      state: %{s | shot: n, from: p1, dt: dt, fl: fls}
  }
end

# Act: the true way of the ball in its step, with the things near it and
# the flippers. It counts its kicks, and drains under the flippers.
roll = fn
  %{vel: v0, data: %{mode: :play, hits: {bu, sl}} = d, state: %{from: {x0, y0} = p0, dt: dt0, fl: fl}} = b
  when dt0 > 0 ->
    dt = min(dt0, 0.06)
    cell = Map.get(grid, {floor(x0 / 8), floor(y0 / 8)}, [])
    near = for {_, _, _, _, _, _, _, _, tg} = t <- cell, tg != :gate or x0 + y0 >= 116.0, do: t
    acc = Enum.reduce(near, {:boids_vec.add(p0, :boids_vec.scale(v0, dt)), v0, []}, &contact.(p0, &1, &2))
    flips = for {pv, _, _} = f <- fl, :boids_vec.dist(p0, pv) < 22.0, do: f
    {{x, y} = p1, v1, hs} = Enum.reduce(flips, acc, &paddle.(p0, dt, &1, &2))

    {m, p, v} =
      cond do
        x < 1.0 and y > 8.0 -> {:gone, rest, {0.0, 0.0}}
        x < 9.0 and y <= 8.0 and :boids_vec.norm(v1) < 6.0 -> {:ready, rest, {0.0, 0.0}}
        true -> {:play, p1, :boids_vec.limit(v1, 120.0)}
      end

    nb = Enum.count(hs, &(&1 == :bumper))
    b1 = if m == :play, do: b, else: :boids_boid.update(b, %{rules: []})
    size = if m == :gone, do: 0, else: 1
    %{b1 | pos: p, vel: v, data: %{d | mode: m, size: size, hits: {bu + nb, sl + length(hs) - nb}}}

  b ->
    b
end

# The steps of the game. A pull of the plunger, a launch and a nudge.
pull = fn
  k, %{phase: :ready} = g -> %{g | pull: min(max(k, 0.0), 1.0)}
  _, g -> g
end

launch = fn
  k, %{phase: :ready, shot: {n, _}} = g when k > 0.05 ->
    %{g | phase: :play, pull: 0.0, shot: {n + 1, {:launch, 45.0 + 75.0 * min(k, 1.0)}}}

  _, g ->
    %{g | pull: 0.0}
end

nudge = fn
  k, %{phase: :play, tilt: false, nudges: ns, time: t, shot: {n, _}} = g ->
    recent = [t | for(x <- ns, t - x < 4.0, do: x)]

    if k >= 0.9 or length(recent) >= 3,
      do: %{g | tilt: true, nudges: []},
      else: %{g | nudges: recent, shot: {n + 1, {:nudge, {12.0 + 16.0 * k, (:rand.uniform() - 0.5) * 10.0}}}}

  _, g ->
    g
end

# The events of the page: a press holds a flipper (the half of the field
# with the point, or the side of the key), a pull launches, and a shake
# nudges.
event = fn
  %{kind: :press, down: down, side: sd, point: pt, id: id}, %{fingers: fg} = g ->
    key = if id == :key, do: {:key, sd}, else: id

    side =
      case pt do
        {_, y} when y > 45 -> :left
        {_, _} -> :right
        _ -> sd
      end

    %{g | fingers: if(down, do: Map.put(fg, key, side), else: Map.delete(fg, key))}

  %{kind: :pull, phase: ph, strength: k, vector: {vx, vy}, point: pt}, g ->
    k1 = if pt == :undefined, do: k, else: k * max(0.0, -vx) / max(:math.sqrt(vx * vx + vy * vy), 1.0e-9)
    if ph == :end, do: launch.(k1, g), else: pull.(k1, g)

  %{kind: :shake, strength: k}, g ->
    nudge.(k, g)

  _, g ->
    g
end

# Input: the events and the keys. A is a pull that grows for a second.
input = fn %{world: w, time: t, keys: keys, events: evs}, %{pressed: was, hold: hold} = g0 ->
  g = Enum.reduce(evs, Map.put(%{g0 | time: t}, :boids, :boids.snapshot(w)), event)

  g1 =
    case {:a in keys, hold} do
      {true, :none} -> %{g | hold: t}
      {true, _} -> pull.(min(t - hold, 1.0), g)
      {false, :none} -> g
      {false, _} -> launch.(g.pull, %{g | hold: :none})
    end

  g2 = if :b in keys and :b not in was, do: nudge.(0.4, g1), else: g1
  %{g2 | pressed: keys}
end

# Flips: the angle of each flipper. After a tilt, they stay down.
flips = fn %{dt: dt, keys: keys}, %{fingers: fg, flips: fl, tilt: tl} = g ->
  held = fn s -> not tl and (s in keys or s in Map.values(fg)) end
  %{g | flips: Map.new(for {s, _, _, _} = f <- flippers, do: {s, {move.(elem(fl[s], 0), held.(s), f, dt), held.(s)}})}
end

# The points: 50 for a bumper, 10 for a sling, and 10 times the
# multiplier for each wasp that the ball struck. A built nest: 250 times
# the multiplier for a hit, and 2,000 when it opens. Open the three to
# win, with 1,000 for each ball left. No points after a tilt.
score = fn k, g -> %{g | score: g.score + k} end

hit = fn
  _, _, %{tilt: true} = g ->
    g

  _, {:kicks, bu, sl}, g ->
    score.(50 * bu + 10 * sl, g)

  w, {:wasps, ws, v}, %{mult: m, time: t} = g ->
    u = :boids_vec.normalize(v)

    for {{:wasp, i, _} = id, q} <- ws do
      away = :boids_vec.add(:boids_vec.scale(u, 12.0), :boids_vec.scale(:boids_vec.random_unit(2), 5.0))
      :boids.update(w, id, Map.put(swarm.(:scatter, i, :boids_vec.sub(q, :boids_vec.scale(u, 2.0)), t), :vel, away))
    end

    score.(10 * length(ws) * m, g)

  w, {:nest, i, p}, %{nests: ns, mult: m, time: t, boids: bs, balls: bl} = g ->
    case Enum.at(ns, i - 1) do
      {bt, h, o} when bt * 2 >= 12 ->
        for %{id: {:wasp, ^i, _} = id} <- bs, do: :boids.update(w, id, swarm.(:scatter, i, p, t))

        g1 =
          if h < 2,
            do: score.(250 * m, %{g | nests: List.replace_at(ns, i - 1, {0, h + 1, o})}),
            else: score.(250 * m + 2000, %{g | nests: List.replace_at(ns, i - 1, {0, 0, true}), mult: min(m + 1, 6)})

        if Enum.all?(g1.nests, &elem(&1, 2)), do: %{score.(1000 * bl, g1) | phase: :won}, else: g1

      _ ->
        g
    end
end

# Play: a drain, a ball back on the plunger, or the hits on the way of the
# ball since the last tick: wasps 2.5 or less from it, nests 6.
play = fn %{world: w}, %{boids: bs, phase: ph, kicks: {bu0, sl0}, last: l, inside: ins, balls: bl, time: t} = g ->
  case {for(%{id: :ball} = x <- bs, do: x), ph, l} do
    {[%{data: %{mode: :gone}}], :play, {_, _}} ->
      %{g | balls: bl - 1, phase: :drain, until: t + 1.5, last: :none}

    {[%{data: %{mode: :ready}}], :play, {_, _}} ->
      %{g | phase: :ready, last: :none}

    {[%{pos: p, vel: v, data: %{mode: :play, hits: {bu, sl}}}], :play, _} ->
      near = fn q, r -> l != :none and gap.(q, l, p) <= r end

      struck =
        for %{id: {:wasp, _, _} = id, pos: q, data: %{mode: wm}} <- bs, wm != :scatter, near.(q, 2.5), do: {id, q}

      inside = for {c, i} <- Enum.with_index(nests, 1), near.(c, 6.0), do: i
      hits = [{:kicks, bu - bu0, sl - sl0}] ++ for(s <- [struck], s != [], do: {:wasps, s, v})
      hits = hits ++ for(i <- inside, i not in ins, do: {:nest, i, p})
      Enum.reduce(hits, %{g | kicks: {bu, sl}, last: p, inside: inside}, &hit.(w, &1, &2))

    _ ->
      %{g | last: :none}
  end
end

# Count: the wasps at home near each nest. After a drain: the next ball,
# or the end.
count = fn _, %{boids: bs, nests: ns, phase: ph, until: u, time: t, balls: bl, number: nb} = g ->
  home = for %{group: {:wasps, j}, pos: p, data: %{mode: :home}} <- bs, do: {j, p}

  built =
    for {{c, {_, h, o}}, i} <- Enum.with_index(Enum.zip(nests, ns), 1) do
      {Enum.count(home, fn {j, p} -> j == i and :boids_vec.dist(p, c) <= 5.5 end), h, o}
    end

  g1 = %{g | nests: built}

  cond do
    ph == :drain and t >= u and bl <= 0 -> %{g1 | phase: :over}
    ph == :drain and t >= u -> %{g1 | phase: :ready, number: nb + 1, tilt: false, mult: 1}
    true -> g1
  end
end

# Show: the readings, the message and the marks. A nest has a gold dot
# for each hit, and a gold ring when it is open.
slings =
  for {_, _, :sling, [a, b]} <- lines, k <- [0.0, 0.25, 0.5, 0.75, 1.0], {x, y} <- [:boids_vec.lerp(a, b, k)] do
    {x, y, :warm, 0.8}
  end

show = fn _, %{phase: ph, score: s, balls: bl, number: nb, mult: m, nests: ns, tilt: tl} = g ->
  message =
    case ph do
      :ready -> "Ball #{nb} of #{nb + bl - 1} is on the plunger. Pull back the plunger, and let go."
      :play when tl -> "Tilt! The flippers stop until the ball drains."
      :play -> "Hit a built nest 3 times to open it. Open the three nests to win."
      :drain -> "The ball drained. Balls left: #{bl}."
      :won -> "The three nests are open. You win, with #{s} points!"
      :over -> "All your balls drained. Your score is #{s}."
    end

  marks =
    for({x, y} <- bumpers, do: {x, y, :cool, 3.4}) ++
      for({x, y} <- bumpers, do: {x, y, :wool, 1.3}) ++
      slings ++
      Enum.flat_map(Enum.zip(nests, ns), fn {{x, y}, {bt, h, o}} ->
        for(_ <- [o], o, do: {x, y, :gold, 5.4}) ++
          [{x, y, :fur, 1.2 + 0.3 * bt} | for(k <- 1..h//1, do: {x + 6.3, y + 2.2 * (k - 2), :gold, 0.55})]
      end)

  readings = [{"Score", s}, {"Balls", bl}, {"Multiplier", m}, {"Nests open", "#{Enum.count(ns, &elem(&1, 2))} of 3"}]
  Map.merge(Map.delete(g, :boids), %{message: message, marks: marks, readings: readings})
end

%{
  box: {160, 90},
  ground: :night,
  kinds: [
    %{name: :ball, shape: :ball, color: :wool, size: 1.6},
    %{name: :flipper, shape: :flipper, color: :warm, size: 1.3},
    %{name: :plunger, shape: :plunger, color: :rock, size: 1.0},
    %{name: :wasp, shape: :wasp, color: :gold, size: 1.1}
  ],
  paths: for({_, _, _, ps} <- lines, do: ps),
  sense: %{
    use: %{press: "the flippers", pull: "launch the ball", shake: "nudge the table"},
    codes: %{press: %{left: ["KeyZ", "ShiftLeft"], right: ["KeyM", "ShiftRight"]}, pull: ["ArrowDown"]}
  },
  keys: %{a: "Launch", b: "Nudge"},
  boids:
    [
      %{
        id: :ball,
        group: :ball,
        pos: rest,
        perception: 0.0,
        max_speed: 120.0,
        max_force: 100.0,
        rules: [],
        decide: ball,
        act: roll,
        data: %{kind: :ball, mode: :ready, size: 1, hits: {0, 0}},
        state: %{shot: 0, from: rest, dt: 0.0, fl: []}
      },
      %{
        id: :plunger,
        group: :plunger,
        pos: :boids_vec.sub(rest, {1.6, 0.0}),
        perception: 0.0,
        rules: [],
        decide: spring
      }
    ] ++
      for {s, pv, lo, _} <- flippers do
        %{id: {:flipper, s}, group: :flipper, pos: pv, perception: 0.0, rules: [], decide: flip, data: %{angle: lo}}
      end ++
      for {c, i} <- Enum.with_index(nests, 1), k <- 1..12 do
        Map.merge(swarm.(:home, i, c, 0.0), %{
          id: {:wasp, i, k},
          group: {:wasps, i},
          perception: 10.0,
          max_force: 30.0,
          decide: wasp,
          vel: :boids_vec.scale(:boids_vec.random_unit(2), 2.0),
          pos: :boids_vec.add(c, :boids_vec.scale(:boids_vec.random_unit(2), 4 * :rand.uniform()))
        })
      end,
  game: %{
    time: 0.0,
    phase: :ready,
    balls: 3,
    number: 1,
    score: 0,
    mult: 1,
    tilt: false,
    nudges: [],
    until: 0.0,
    shot: {0, :none},
    pull: 0.0,
    hold: :none,
    pressed: [],
    fingers: %{},
    kicks: {0, 0},
    last: :none,
    inside: [],
    flips: Map.new(for {s, _, lo, _} <- flippers, do: {s, {lo, false}}),
    nests: for(_ <- nests, do: {12, 0, false})
  },
  step: [input, flips, play, count, show]
}
