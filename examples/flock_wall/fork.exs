# Flock Wall, a fork. Bounce a ball at a wall of birds. Each bird holds
# its place in the wall. A hit scatters the birds near it, and they come
# back to new places: the wall closes its gaps. A bird flies away at its
# second hit. Change a weight, then press Run.
#
# Tilt the phone (or move the mouse, or the arrows) to move the paddle.
# A tap or A launches the ball. A flick as the ball meets the paddle (or
# A and B) curves the ball.

# The paddle (height, half width), and the radius of the ball and a bird.
deck = 5.0
half = 10.0
rad = 1.2
body = 2.3
rot = fn {x, y}, a -> {x * :math.cos(a) - y * :math.sin(a), x * :math.sin(a) + y * :math.cos(a)} end

# A place of a wall is {ox, oy, dx, dy}: a point of a part (it orbits
# the middle) and the place from it (it turns with the wall). A wall
# with N birds has the first N places: the front and the outer ring.
disk = fn ox, rings ->
  for(
    k <- rings..1//-1,
    j <- 0..(6 * k - 1),
    do: {ox, 0.0, 6.2 * k * :math.cos(:math.pi() * j / (3 * k)), 6.2 * k * :math.sin(:math.pi() * j / (3 * k))}
  ) ++
    [{ox, 0.0, 0.0, 0.0}]
end

ridge =
  Enum.sort_by(for(l <- [-1, 1], c <- 0..11, do: {0.0, 0.0, (c - 5.5) * 6.6, l * 2.7}), fn {_, _, dx, dy} ->
    {dy, abs(dx), dx}
  end)

skein = [
  {0.0, 0.0, 0.0, -15.0}
  | for(
      {_, _, _, p} <-
        Enum.sort(
          for s <- [-1, 1],
              i <- 1..9,
              l <- [0, 1],
              l == 0 or i >= 2,
              do: {l, i, s, {0.0, 0.0, s * (i * 4.4 - l * 3.05), -15.0 + i * 3.4 + l * 3.95}}
        ),
      do: p
    )
]

twins = Enum.flat_map(Enum.zip(disk.(-15.0, 2), disk.(15.0, 2)), fn {a, b} -> [a, b] end)

# The levels: {name, places, height, sway, bob, turn, orbit, speed of
# the ball}. Sway and bob: a distance and the seconds of a cycle.
levels = [
  {"Ridge", List.to_tuple(ridge), 60.0, {6.0, 10.0}, {0.0, 1.0}, 0.0, 0.0, 60.0},
  {"Skein", List.to_tuple(skein), 58.0, {12.0, 9.0}, {3.0, 6.0}, 0.0, 0.0, 64.0},
  {"Wheel", List.to_tuple(disk.(0.0, 3)), 58.0, {14.0, 11.0}, {4.0, 7.0}, 0.3, 0.0, 68.0},
  {"Twins", List.to_tuple(twins), 56.0, {8.0, 10.0}, {2.0, 6.0}, -0.5, 0.4, 72.0}
]

# The point of a place, t seconds after the start of the level.
place = fn {_, _, y0, {sw, sp}, {bo, bp}, tu, orbit, _}, {ox, oy, dx, dy}, t ->
  mid = {80 + sw * :math.sin(2 * :math.pi() * t / sp), y0 + bo * :math.sin(2 * :math.pi() * t / bp)}
  :boids_vec.add(mid, :boids_vec.add(rot.({ox, oy}, orbit * t), rot.({dx, dy}, tu * t)))
end

# The ball. The first time, from 0 to dt, when the ball at the offset o
# from a circle, with the velocity v, touches the circle; or :none.
contact = fn {ox, oy}, {vx, vy}, dt, radius ->
  a = vx * vx + vy * vy
  b = 2 * (ox * vx + oy * vy)
  c = ox * ox + oy * oy - radius * radius
  root = b * b - 4 * a * c

  cond do
    c <= 0 and b < 0 -> 0.0
    a == 0 or root < 0 or b >= 0 -> :none
    (tc = (-b - :math.sqrt(root)) / (2 * a)) <= dt -> tc
    true -> :none
  end
end

# A bounce on a surface with the normal n. steep: the part up or down is
# 0.3 of the speed or more.
bounce = fn v, n ->
  case :boids_vec.dot(v, n) do
    into when into < 0 -> :boids_vec.sub(v, :boids_vec.scale(n, 2 * into))
    _ -> v
  end
end

sign = fn num -> if num < 0, do: -1.0, else: 1.0 end

steep = fn {vx, vy} = v ->
  sp = :boids_vec.norm(v)
  if sp > 0 and abs(vy) < 0.3 * sp, do: {sign.(vx) * sp * 0.954, sign.(vy) * sp * 0.3}, else: v
end

# The way of the ball after the paddle, from the point of the touch
# (from -1 to 1): up at the middle, 60 degrees at an end.
from_paddle = fn part, sp ->
  an = max(min(part, 1.0), -1.0) * :math.pi() / 3
  {sp * :math.sin(an), sp * :math.cos(an)}
end

# The rule of the ball, a fun: spin turns its velocity.
curve = fn %{vel: {vx, vy}, state: %{spin: s}}, _, _ -> {-s * vy, s * vx} end

# The ball touches a thing at the time tm of the step. Its data has the
# time of its last bounce on the paddle, and its last hits.
touch = fn %{pos: p, vel: v, data: d, state: s} = b, {tm, what, normal}, t ->
  at = :boids_vec.add(p, :boids_vec.scale(v, tm))

  {new, b} =
    case what do
      :side ->
        {steep.(bounce.(v, normal)), b}

      {:paddle, part} ->
        {from_paddle.(part + (:rand.uniform() - 0.5) * 0.08, :boids_vec.norm(v)), %{b | data: %{d | bounce: t}}}

      {:bird, id, o} ->
        hits = Enum.take([{s.seq + 1, id, at, abs(s.spin) >= 0.25} | d.hits], 4)
        new = steep.(bounce.(v, :boids_vec.normalize(:boids_vec.sub(at, :boids_vec.add(p, o)))))
        {new, %{b | data: %{d | hits: hits}, state: %{s | seq: s.seq + 1, last: id, wait: 3}}}
    end

  %{b | vel: new, pos: :boids_vec.sub(at, :boids_vec.scale(new, tm))}
end

# Decide: the spin (from the game, less with the time), and the first
# thing on the way in this step: a side, the paddle or a bird. Its size
# is its spin, and its kind is curl for a negative spin.
ball = fn
  %{dt: dt}, b when dt <= 0 ->
    b

  %{neighbors: ns, lookup: look, dt: dt, game: %{time: t, spin: {sn, sv}}},
  %{pos: {x, y}, vel: {vx, vy} = v, state: s} = b ->
    sp = if(s.n == sn, do: s.spin, else: sv) * :math.exp(-dt / 1.2)
    sp = if abs(sp) < 0.05, do: 0.0, else: sp

    sides =
      for {tm, _, _} = e <- [
            vx < 0 and {(x - rad) / -vx, :side, {1.0, 0.0}},
            vx > 0 and {(160 - rad - x) / vx, :side, {-1.0, 0.0}},
            vy > 0 and {(90 - rad - y) / vy, :side, {0.0, -1.0}}
          ],
          tm >= 0 and tm <= dt,
          do: e

    pad =
      with true <- vy < 0, {:ok, %{pos: {px, py}}} <- look.(:paddle) do
        top = py + 1.0 + rad
        tp = max((y - top) / -vy, 0.0)
        part = (x + vx * tp - px) / (half + rad)
        if y >= top - 0.6 and tp <= dt and abs(part) <= 1.0, do: [{tp, {:paddle, part}, :none}], else: []
      else
        _ -> []
      end

    birds =
      for %{id: id, group: :birds, offset: o} <- ns,
          id != s.last or s.wait <= 0,
          tb <- [contact.(:boids_vec.scale(o, -1), v, dt, body + rad)],
          tb != :none,
          do: {tb, {:bird, id, o}, :none}

    b = %{
      b
      | state: %{s | n: sn, spin: sp, wait: max(s.wait - 1, 0)},
        data: %{b.data | size: round(abs(sp) + 0.3), kind: if(sp < 0, do: :curl, else: :ball)}
    }

    case Enum.sort(sides ++ pad ++ birds) do
      [] -> b
      [first | _] -> touch.(b, first, t)
    end
end

# Act: the ball stays in the box, but for the ground.
keep = fn %{pos: {x, y}, vel: {vx, vy}} = b ->
  {x, vx} =
    cond do: (
           x < rad -> {rad, abs(vx)}
           x > 160 - rad -> {160 - rad, -abs(vx)}
           true -> {x, vx}
         )

  {y, vy} = if y > 90 - rad, do: {90 - rad, -abs(vy)}, else: {y, vy}
  %{b | pos: {x, y}, vel: {vx, vy}}
end

# The paddle. Its rule is a fun: the velocity to its target in one step.
# Decide: the target from your input. Its size is 1 while it holds the
# ball.
clamp = fn px -> min(max(px, half), 160 - half) end

drive = fn
  %{pos: {x, _}, vel: v, state: %{to: to}}, _, %{dt: dt} when dt > 0 ->
    :boids_vec.scale(:boids_vec.sub({max(-130.0, min(130.0, (to - x) / dt)), 0.0}, v), 1 / dt)

  _, _, _ ->
    {0.0, 0.0}
end

paddle = fn %{dt: dt, game: %{paddle: input, ball: ball?, phase: phase}}, %{state: %{to: to0}} = b ->
  to =
    case input do
      {:place, px} -> clamp.(px)
      {:move, mv} -> clamp.(to0 + mv * 100 * dt)
    end

  %{b | state: %{to: to}, data: %{size: if(not ball? and phase == :play, do: 1, else: 0)}}
end

ground = fn %{pos: {x, _}, vel: {vx, _}} = b ->
  x1 = clamp.(x)
  %{b | pos: {x1, deck}, vel: {if(x1 == x, do: vx, else: 0.0), 0.0}}
end

# The birds. hold and back: to the place in the wall. scatter: away from
# a hit near it. away: its second hit.
rules = fn
  :scatter, pt ->
    [
      {:flee, 3.0, %{target: pt, radius: 14.0}},
      {:separation, 2.5, %{radius: 6.0, groups: [:birds]}},
      {:alignment, 1.0, %{radius: 9.0}},
      {:cohesion, 0.4, %{radius: 9.0}},
      {:contain, 2.0, %{margin: 6.0}}
    ]

  :away, pt ->
    [{:flee, 3.0, %{target: pt}}, {:separation, 1.0, %{radius: 3.0, groups: [:away]}}]

  _, pt ->
    [{:arrive, 3.0, %{target: pt, slow_radius: 6.0}}, {:separation, 1.0, %{radius: 2.6, groups: [:birds]}}]
end

# The changes of a bird for a mode. Its size is its mode (0 hold, 1
# back, 2 scatter, 3 away), and its kind is hurt after a hit.
mode = fn m, pt, t, d ->
  %{
    rules: rules.(m, pt),
    max_speed: if(m == :back, do: 30.0, else: 34.0),
    group: if(m == :away, do: :away, else: :birds),
    data: %{
      d
      | mode: m,
        size: %{back: 1, scatter: 2, away: 3}[m],
        kind:
          cond(
            do: (
              m == :away -> :away
              d.hits >= 1 -> :hurt
              true -> :birds
            )
          ),
        until: %{scatter: t + 0.9, away: t + 5.0, back: :never}[m]
    }
  }
end

# Decide: the target is the place of the bird (its number is in the key
# birds of the game), 0.2 seconds later.
bird = fn %{game: %{time: t, t0: t0, level: n, birds: bd}},
          %{id: id, pos: p, data: %{mode: m, until: u} = d, rules: [{_, wt, o} | rest]} = b ->
  lv = Enum.at(levels, n - 1)

  cond do
    m == :away or (m == :scatter and t < u) ->
      b

    true ->
      pl = place.(lv, elem(elem(lv, 1), Map.get(bd, id, 0)), t - t0 + 0.2)

      cond do
        m == :scatter ->
          :boids_boid.update(b, mode.(:back, pl, t, d))

        true ->
          b =
            if :boids_vec.dist(pl, o.target) >= 0.25,
              do: :boids_boid.update(b, %{rules: [{:arrive, wt, %{o | target: pl}} | rest]}),
              else: b

          if m == :back and :boids_vec.dist(p, pl) < 1.5, do: %{b | data: %{d | mode: :hold, size: 0}}, else: b
      end
  end
end

face = fn
  %{vel: {vx, vy}, data: d} = b when vx * vx + vy * vy > 1.0 -> %{b | data: %{d | angle: :math.atan2(vy, vx)}}
  b -> b
end

# A new bird, from the sky to its place.
new_bird = fn id, i, lv, t ->
  {bx, _} = pl = place.(lv, elem(elem(lv, 1), i), 0.0)

  Map.merge(mode.(:back, pl, t, %{hits: 0, mode: :back, size: 1, kind: :birds, until: :never, angle: 0.0}), %{
    id: id,
    pos: {bx + (:rand.uniform() - 0.5) * 30, 94 + 4 * :rand.uniform()},
    perception: 9.5,
    search: 2,
    max_force: 80.0,
    decide: bird,
    act: face
  })
end

# The steps of the game. A flick (from -1 to 1) spins the ball in the
# 0.45 seconds before it leaves the paddle, or the 0.3 seconds after.
spin = fn s, %{spin: {n, _}} = g -> %{g | spin: {n + 1, -1.5 * s}, swipe: :none} end

served = fn
  %{swipe: {s, at}, time: t} = g when t - at <= 0.45 -> spin.(s, g)
  %{time: t} = g -> %{g | swipe: :none, bounced: t}
end

swipe = fn
  s, %{phase: :play, ball: true, time: t, bounced: bt} = g when t - bt <= 0.3 -> spin.(s, %{g | bounced: -9.0})
  s, %{phase: :play, time: t} = g -> %{g | swipe: {s, t}}
  _, g -> g
end

# The paddle launches the ball, a little to a side at random.
launch = fn
  _, %{phase: phase, ball: ball?} = g when phase != :play or ball? ->
    g

  w, %{level: n, boids: bs, time: t, spin: {sn, _}} = g ->
    sp = elem(Enum.at(levels, n - 1), 7)
    [px] = for %{id: :paddle, pos: {x, _}} <- bs, do: x

    :boids.add(w, %{
      id: :ball,
      group: :ball,
      pos: {px, deck + 1.0 + rad + 0.2},
      vel: from_paddle.((:rand.uniform() - 0.5) * 0.5, sp),
      min_speed: sp,
      max_speed: sp,
      max_force: 1000.0,
      perception: 16.0,
      search: 2,
      rules: [{curve, 1.0}],
      decide: ball,
      act: keep,
      data: %{kind: :ball, size: 0, hits: [], bounce: t},
      state: %{n: sn, spin: 0.0, seq: 0, last: :none, wait: 0}
    })

    served.(%{g | ball: true, launch: :never, lastb: t})
end

# input: a tap, a flick, A or B, and the place of the paddle (the tilt,
# the mouse, the arrows, or a finger on a phone with no motion).
input = fn %{world: w, time: now, sense: %{tilt: %{x: tx, from: from}, device: dev, motion: motion}} = tick, g0 ->
  g0 = Map.merge(g0, %{time: now, boids: :boids.snapshot(w)})

  event = fn
    %{kind: :tap}, g -> launch.(w, g)
    %{kind: :flick, velocity: {fx, _}}, g when abs(fx) >= 45 -> swipe.(min(max(fx / 300, -1.0), 1.0), g)
    %{kind: :key, key: :a}, %{ball: false} = g -> launch.(w, g)
    %{kind: :key, key: :a}, g -> swipe.(-0.7, g)
    %{kind: :key, key: :b}, g -> swipe.(0.7, g)
    _, g -> g
  end

  keys = tick.keys
  g1 = Enum.reduce(tick.events ++ for(k <- keys -- g0.pressed, do: %{kind: :key, key: k}), g0, event)
  move = Enum.count(keys, &(&1 == :right)) - Enum.count(keys, &(&1 == :left))

  input =
    cond do
      move != 0 -> {:move, move}
      dev == :phone and motion in [:denied, :none] and is_tuple(tick.pointer) -> {:place, elem(tick.pointer, 0)}
      from in [:keys, :stick] -> {:move, tx}
      from == :motion -> {:place, 80 + 92 * tx}
      true -> {:place, 80 + 80 * tx}
    end

  %{g1 | paddle: input, pressed: keys}
end

# A hit: 10 points times the level, or 25 for a bird that flies away, two
# times more with a curve. The birds near it scatter.
hit = fn w, {q, id, at, curve?}, %{birds: bd, boids: bs, level: n, time: t} = g ->
  case for(%{id: ^id, group: :birds} = one <- bs, Map.has_key?(bd, id), do: one) do
    [%{pos: p, data: d}] ->
      away = d.hits >= 1
      :boids.update(w, id, mode.(if(away, do: :away, else: :scatter), at, t, %{d | hits: d.hits + 1}))
      near = for %{id: i, group: :birds, pos: p2, data: dn} <- bs, i != id, :boids_vec.dist(p, p2) <= 9.0, do: {i, dn}
      for {i, dn} <- near, do: :boids.update(w, i, mode.(:scatter, at, t, dn))

      %{
        g
        | seen: q,
          score: g.score + if(away, do: 25, else: 10) * n * if(curve?, do: 2, else: 1),
          birds: if(away, do: Map.delete(bd, id), else: bd),
          loose: (g.loose -- [id]) ++ for({i, _} <- near, do: i) ++ if(away, do: [], else: [id]),
          regroup: min(g.regroup, t + 1.0)
      }

    _ ->
      %{g | seen: q}
  end
end

# hits: the new bounce and the new hits of the ball.
hits = fn %{world: w}, %{boids: bs} = g0 ->
  case for %{id: :ball, data: d} <- bs, do: d do
    [%{hits: hs, bounce: bt}] ->
      g1 = if bt > g0.lastb, do: served.(%{g0 | lastb: bt}), else: g0
      Enum.reduce(Enum.reverse(for {q, _, _, _} = h <- hs, q > g1.seen, do: h), g1, &hit.(w, &1, &2))

    _ ->
      g0
  end
end

# regroup: the wall has the first N places for its N birds. The loose
# birds take the free places, the nearest first.
regroup = fn
  _, %{regroup: rg, time: t} = g when t < rg ->
    g

  _, %{birds: bd, boids: bs, level: n, t0: t0, time: t} = g ->
    count = map_size(bd)
    {loose, fixed} = Enum.split_with(bd, fn {id, i} -> i >= count or id in g.loose end)
    lv = Enum.at(levels, n - 1)
    taken = for {_, i} <- fixed, do: i
    free = for i <- 0..(count - 1)//1, i not in taken, do: {i, place.(lv, elem(elem(lv, 1), i), t - t0)}

    pairs =
      Enum.sort(
        for %{id: id, pos: p} <- bs, List.keymember?(loose, id, 0), {i, pl} <- free, do: {:boids_vec.dist(p, pl), id, i}
      )

    {chosen, _, _} =
      Enum.reduce(pairs, {%{}, [], []}, fn {_, id, i}, {c, ids, used} ->
        if id in ids or i in used, do: {c, ids, used}, else: {Map.put(c, id, i), [id | ids], [i | used]}
      end)

    %{g | birds: Map.merge(bd, chosen), loose: [], regroup: :never}
end

# A new level: a new wall, and the paddle holds the ball.
level = fn w, n, %{boids: bs, time: t, count: c} = g ->
  for %{id: id} <- bs, id != :paddle, do: :boids.remove(w, id)
  lv = Enum.at(levels, n - 1)
  ids = for i <- 0..(tuple_size(elem(lv, 1)) - 1), do: {{:bird, c + i}, i}
  for {id, i} <- ids, do: :boids.add(w, new_bird.(id, i, lv, t))

  %{
    g
    | phase: :play,
      level: n,
      t0: t,
      count: c + length(ids),
      birds: Map.new(ids),
      loose: [],
      regroup: :never,
      ball: false,
      launch: t + 5.0,
      swipe: :none
  }
end

# play: a lost ball, the end of a level, a launch after 5 seconds, and
# the next level 3 seconds after a clear.
play = fn %{world: w}, %{phase: phase, time: t, boids: bs, balls: balls, level: n} = g ->
  for %{id: id, group: :away, pos: {x, y}, data: %{until: u}} <- bs, abs(x - 80) > 84 or abs(y - 45) > 49 or t >= u do
    :boids.remove(w, id)
  end

  lost = for %{id: :ball, pos: {_, y}} <- bs, y < -2, do: y

  cond do
    lost != [] and balls <= 1 ->
      :boids.remove(w, :ball)
      %{g | phase: :over, balls: 0, ball: false}

    lost != [] ->
      :boids.remove(w, :ball)
      %{g | balls: balls - 1, ball: false, launch: t + 5.0}

    phase == :play and map_size(g.birds) == 0 ->
      :boids.remove(w, :ball)
      %{g | phase: if(n < length(levels), do: :clear, else: :won), ball: false, next: t + 3.0}

    phase == :play and t >= g.launch ->
      launch.(w, g)

    phase == :clear and t >= g.next ->
      level.(w, n + 1, g)

    true ->
      g
  end
end

# show: the readings and the message.
show = fn _, %{phase: phase, level: n, score: score} = g ->
  message =
    case phase do
      :play ->
        "Level #{n} of #{length(levels)}, #{elem(Enum.at(levels, n - 1), 0)}. Hit each bird two times. Flick as the ball meets the paddle: it curves."

      :clear ->
        "The wall of level #{n} is gone, with #{score} points. The next wall comes."

      :won ->
        "All the walls are gone, with #{score} points. You win!"

      :over ->
        "All your balls are lost. Your score is #{score}."
    end

  readings = [
    {"Score", score},
    {"Balls", g.balls},
    {"Level", "#{n} of #{length(levels)}"},
    {"Birds", map_size(g.birds)}
  ]

  Map.merge(Map.delete(g, :boids), %{message: message, readings: readings})
end

# The numbers of the birds of the first wall.
first = :lists.seq(0, tuple_size(elem(hd(levels), 1)) - 1)

%{
  box: {160, 90},
  ground: :none,
  kinds: [
    %{name: :paddle, shape: :bough, color: :fur, size: 1.0},
    %{name: :ball, shape: :seed, color: :gold, size: 1.2},
    %{name: :curl, shape: :seed, color: :gold, size: 1.2},
    %{name: :birds, shape: :starling, color: :cool, size: 2.7},
    %{name: :hurt, shape: :starling, color: :warm, size: 2.7},
    %{name: :away, shape: :starling, color: :rock, size: 2.7}
  ],
  sense: %{use: %{tilt: "move the paddle", flick: "curve the ball as it meets the paddle", tap: "launch the ball"}},
  keys: %{a: "Launch, curve ↶", b: "Curve ↷"},
  boids: [
    %{
      id: :paddle,
      group: :paddle,
      pos: {80.0, deck},
      perception: 4.0,
      max_speed: 130.0,
      max_force: 1.0e6,
      rules: [{drive, 1.0}],
      decide: paddle,
      act: ground,
      data: %{size: 1},
      state: %{to: 80.0}
    }
    | for(i <- first, do: new_bird.({:bird, i}, i, hd(levels), 0.0))
  ],
  game: %{
    time: 0.0,
    phase: :play,
    level: 1,
    t0: 0.0,
    count: length(first),
    birds: Map.new(for i <- first, do: {{:bird, i}, i}),
    loose: [],
    regroup: :never,
    ball: false,
    launch: 5.0,
    next: 0.0,
    balls: 3,
    score: 0,
    spin: {0, 0.0},
    swipe: :none,
    bounced: -9.0,
    lastb: 0.0,
    seen: 0,
    paddle: {:place, 80.0},
    pressed: []
  },
  step: [input, hits, regroup, play, show]
}
