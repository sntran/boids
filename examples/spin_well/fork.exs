# Spin Well, a fork. Your lantern rides the rim of a well, and shoots
# sparks down its lane. Flocks of beetles climb behind their leaders,
# and bats fly up the dark lanes. Phone: circle a finger around the
# well, or turn the phone flat; touch and hold to shoot. Computer: the
# wheel or the arrow keys turn, Space shoots. Change a weight, then Run.

# The wells: the groups in the order in which they come (one each
# `every` seconds), the speeds, and the seconds between two jumps.
levels = [
  %{
    name: "the ring",
    shape: :ring,
    groups: [flock: 5, flock: 5, swarm: 6, flock: 5, flock: 5],
    every: 4.0,
    climb: 5.0,
    bats: 7.0,
    rim: 11.0,
    jump: 3.0
  },
  %{
    name: "the star",
    shape: :star,
    groups: [flock: 6, swarm: 7, flock: 6, flock: 6, swarm: 7, flock: 6],
    every: 3.5,
    climb: 6.0,
    bats: 8.0,
    rim: 13.0,
    jump: 2.5
  },
  %{
    name: "the square",
    shape: :square,
    groups: [flock: 6, swarm: 8, flock: 6, swarm: 8, flock: 6, flock: 6, swarm: 8, flock: 6],
    every: 3.0,
    climb: 7.0,
    bats: 9.0,
    rim: 15.0,
    jump: 2.0
  }
]

points = %{beetles: 50, leaders: 150, bats: 80}
creatures = [:beetles, :bats, :rim]

# The well: 16 lanes around {80, 45}. The lane k is between the corners
# k and k + 1 of the rim. The deep water is at the part 0.15.
step = 2 * :math.pi() / 16

radius = fn
  :ring, _ -> 40.0
  :star, k when rem(k, 2) == 0 -> 42.0
  :star, _ -> 27.0
  :square, k -> 34.0 / max(abs(:math.cos(k * step)), abs(:math.sin(k * step)))
end

rim = fn shape, k ->
  r = radius.(shape, Integer.mod(k, 16))
  {80.0 + r * :math.cos(k * step), 45.0 + r * :math.sin(k * step)}
end

deepen = fn {x, y}, p -> {80.0 + (x - 80.0) * p, 45.0 + (y - 45.0) * p} end
top = fn shape, k -> :boids_vec.lerp(rim.(shape, k), rim.(shape, k + 1), 0.5) end
bottom = fn shape, k -> deepen.(top.(shape, k), 0.15) end
lane_of = fn {x, y} -> Integer.mod(floor(:math.atan2(y - 45.0, x - 80.0) / step), 16) end

# How far up the lane k a point is: 0 in the deep water, 1 at the rim.
depth = fn shape, k, p ->
  a = bottom.(shape, k)
  ab = :boids_vec.sub(top.(shape, k), a)
  :boids_vec.dot(:boids_vec.sub(p, a), ab) / :boids_vec.dot(ab, ab)
end

# The way from a lane to a lane (1, -1 or 0), and the lanes between.
way = fn from, to, prefer ->
  case Integer.mod(to - from, 16) do
    0 -> 0
    d when d < 8 -> 1
    d when d > 8 -> -1
    _ -> prefer
  end
end

apart = fn a, b -> min(Integer.mod(a - b, 16), Integer.mod(b - a, 16)) end

# The path along the rim: two lane middles, and the corners between.
rim_path = fn shape, from, to, turn ->
  corners =
    for i <- 1..Integer.mod((to - from) * turn, 16)//1, do: rim.(shape, if(turn == 1, do: from + i, else: from - i + 1))

  [top.(shape, from) | corners] ++ if(to != from, do: [top.(shape, to)], else: [])
end

# The field of the bats: up to the rim, and away from the light.
dark = fn lane ->
  lit = (lane + 0.5) * step

  fn {x, y} ->
    a = :math.atan2(y - 45.0, x - 80.0)
    off = a - lit - 2 * :math.pi() * round((a - lit) / (2 * :math.pi()))
    push = 1.6 * max(0.0, 1.0 - abs(off) / (5 * step)) * if(off >= 0, do: 1.0, else: -1.0)
    :boids_vec.normalize({0.7 * :math.cos(a) - push * :math.sin(a), 0.7 * :math.sin(a) + push * :math.cos(a)})
  end
end

# The rules of each mode. A leader climbs its lane (follow). A beetle
# follows its leader (leader, with the relation follows). A bat flows in
# the dark field. At the rim, a creature walks to the lantern (follow).
rules = fn
  :climb, path ->
    [{:follow, 3.0, %{path: path, ahead: 4.0, predict: 0.3}}, {:separation, 1.0, %{radius: 2.0, groups: [:beetles]}}]

  :trail, _ ->
    [
      {:leader, 3.0, %{target: {:related, :follows}, distance: 2.5, slow_radius: 1.5}},
      {:separation, 1.5, %{radius: 2.2, groups: [:beetles]}}
    ]

  :swarm, field ->
    [{:flow, 2.5, %{field: field, predict: 0.3}}, {:separation, 2.0, %{radius: 2.6, groups: [:bats]}}]

  :rim, path ->
    [{:follow, 4.0, %{path: path, ahead: 3.0, predict: 0.2}}, {:separation, 1.0, %{radius: 2.0, groups: [:rim]}}]
end

# A beetle that follows is faster than its leader.
speed = fn
  :trail, lv -> 1.5 * lv.climb
  :swarm, lv -> lv.bats
  mode, lv -> lv[mode]
end

set = fn %{data: d} = b, mode, arg, lv ->
  :boids_boid.update(%{b | data: %{d | mode: mode, set: mode}}, %{rules: rules.(mode, arg), max_speed: speed.(mode, lv)})
end

# The path along the rim to the lantern, made again when the lantern
# changes its lane. For half a turn, the creature keeps its way.
walk = fn
  %{pos: pos, data: %{goal: goal, turn: was} = d} = b, shape, to when is_integer(to) and to != goal ->
    from = lane_of.(pos)
    turn = way.(from, to, was)
    b = %{b | data: %{d | goal: to, turn: if(turn == 0, do: was, else: turn)}}
    :boids_boid.update(b, %{rules: rules.(:rim, rim_path.(shape, from, to, turn))})

  b, _, _ ->
    b
end

# Decide of a creature. A leader under the light jumps to the next
# lane, then waits. A bat makes its field again when the light moves. A
# beetle that the game made the leader takes the rules of a leader.
think = fn %{game: %{shape: shape, time: t, level: n, light: light}}, %{pos: pos, data: %{lane: l} = d} = b ->
  lv = Enum.at(levels, n - 1)
  high = depth.(shape, lane_of.(pos), pos)

  case {d.mode, high >= 0.97, d} do
    {:rim, _, _} ->
      walk.(b, shape, light)

    {_, true, _} ->
      b =
        :boids_boid.update(%{b | data: %{d | mode: :rim, size: 1, goal: :none}}, %{
          group: :rim,
          max_speed: speed.(:rim, lv)
        })

      walk.(b, shape, light)

    {:climb, _, %{set: :trail}} ->
      set.(b, :climb, [bottom.(shape, l), top.(shape, l)], lv)

    {:climb, _, %{wait: wait}} when t >= wait and high < 0.85 and light == l ->
      next = Integer.mod(l + Enum.random([-1, 1]), 16)
      set.(%{b | data: %{d | lane: next, wait: t + lv.jump}}, :climb, [bottom.(shape, next), top.(shape, next)], lv)

    {:swarm, _, %{light: was}} when is_integer(light) and light != was ->
      :boids_boid.update(%{b | data: %{d | light: light}}, %{rules: rules.(:swarm, dark.(light))})

    _ ->
      b
  end
end

# Decide of a spark: the creature of its lane nearest to the rim on its
# way in this step (hit). At its first step, also a creature on the rim.
aim = fn %{neighbors: near, dt: dt, game: %{shape: shape}}, %{pos: pos, data: %{lane: l} = d} = b ->
  long = :boids_vec.dist(top.(shape, l), bottom.(shape, l))
  now = depth.(shape, l, pos)
  next = now - 80.0 * dt / long
  m = 3.0 / long

  found =
    for %{id: id, group: grp, pos: at} <- near,
        grp in creatures,
        lane_of.(at) == l,
        h = depth.(shape, l, at),
        h >= next - m and (d.first or h <= now + m),
        do: {h, id}

  hit = if found == [], do: :none, else: elem(Enum.max(found), 1)
  %{b | data: %{d | first: false, done: now <= 0.0, hit: hit}}
end

# The lantern. Decide: at most 2 lanes in a step to the lane of the
# person, and the creatures that touch it (hits). Its size: 1, 2 while it
# is safe, 3 in a dive, 0 at the end. Act: its place.
ride = fn %{game: %{lane: want, phase: phase, time: t} = g, neighbors: near}, %{data: %{lane: at} = d} = b ->
  next =
    case {phase, way.(at, Integer.mod(want, 16), 1)} do
      {:play, turn} when turn != 0 -> Integer.mod(at + turn * min(apart.(at, want), 2), 16)
      _ -> at
    end

  {x, y} = top.(g.shape, next)
  hits = for %{id: id, group: grp, dist: dist} <- near, phase == :play, grp in creatures, dist <= 3.0, do: id

  size =
    case phase do
      :play -> if t < g.safe, do: 2, else: 1
      :over -> 0
      _ -> 3
    end

  part = if phase in [:dive, :won], do: min(max((t - g.dive) / 2.0, 0.0), 1.0), else: 0.0
  data = %{d | lane: next, shape: g.shape, angle: :math.atan2(45.0 - y, 80.0 - x), hits: hits, size: size, part: part}
  %{b | data: data}
end

place = fn %{data: %{lane: l, shape: shape, part: p}} = b ->
  %{b | pos: :boids_vec.lerp(top.(shape, l), bottom.(shape, l), p), vel: {0.0, 0.0}}
end

# A creature. A beetle of a flock with no leader is the leader; each
# other beetle gets the relation follows to the leader.
born = fn w, %{bands: bands, shape: shape, light: light} = g, kind, band, l, lv ->
  leader = Map.get(bands, band, :none)

  mode =
    case {kind, leader} do
      {:swarm, _} -> :swarm
      {:flock, :none} -> :climb
      _ -> :trail
    end

  lit = if light == :none, do: Integer.mod(g.lane, 16), else: light

  {pos, arg} =
    if mode == :swarm,
      do: {:boids_vec.lerp(bottom.(shape, l + Enum.random(-1..1)), top.(shape, l), :rand.uniform() * 0.15), dark.(lit)},
      else: {bottom.(shape, l), [bottom.(shape, l), top.(shape, l)]}

  group = if kind == :swarm, do: :bats, else: :beetles
  up = :boids_vec.scale(:boids_vec.normalize(:boids_vec.sub(top.(shape, l), bottom.(shape, l))), 2.0)

  {:ok, id} =
    :boids.add(w, %{
      group: group,
      pos: pos,
      vel: up,
      perception: if(kind == :swarm, do: 7.0, else: 6.0),
      max_speed: speed.(mode, lv),
      max_force: 40.0,
      rules: rules.(mode, arg),
      decide: think,
      data: %{
        kind: if(mode == :climb, do: :leaders, else: group),
        flock: band,
        mode: mode,
        set: mode,
        lane: l,
        wait: 0.0,
        light: lit,
        goal: :none,
        turn: 1,
        size: 0
      }
    })

  case mode do
    :climb ->
      %{g | bands: Map.put(bands, band, id)}

    :trail ->
      :boids.relate(w, id, :follows, leader)
      g

    :swarm ->
      g
  end
end

# A new leader for a flock whose leader fell: its beetle nearest to the
# rim. The other beetles get the relation follows to it.
lead = fn w, boids, ids, shape, band, leader ->
  rows =
    if leader in ids,
      do:
        for(
          %{id: id, pos: p, data: %{flock: ^band, mode: :trail} = d} <- boids,
          id not in ids,
          do: {depth.(shape, lane_of.(p), p), id, p, d}
        ),
      else: nil

  case rows && Enum.sort(rows, :desc) do
    nil ->
      leader

    [] ->
      :none

    [{_, next, p, d} | others] ->
      :boids.update(w, next, %{data: %{d | mode: :climb, kind: :leaders, lane: lane_of.(p)}})
      for {_, id, _, _} <- others, do: :boids.relate(w, id, :follows, next)
      next
  end
end

# The marks of the well: the water, the lanes, the rim, and the light.
marks = fn shape, light ->
  [{80.0, 45.0, :cool, 4.6}] ++
    for(k <- 0..15, {x, y} = deepen.(rim.(shape, k), 0.15), do: {x, y, :cool, 1.0}) ++
    for(k <- 0..15, p <- [0.3, 0.5, 0.7, 0.9], {x, y} = deepen.(rim.(shape, k), p), do: {x, y, :edge, 0.3}) ++
    for(
      k <- 0..15,
      p <- [0.0, 0.33, 0.67],
      {x, y} = deepen.(:boids_vec.lerp(rim.(shape, k), rim.(shape, k + 1), p), 1.07),
      do: {x, y, :rock, 2.0}
    ) ++
    if(is_integer(light),
      do:
        for(
          i <- 0..7,
          {x, y} = :boids_vec.lerp(top.(shape, light), bottom.(shape, light), i / 8),
          do: {x, y, :gold, 1.5 - 0.15 * i}
        ),
      else: []
    )
end

# The steps of the game, at each tick.
# Look: the time, the boids, and the lane of the lantern on the rim.
look = fn %{world: w, time: t}, g ->
  boids = :boids.snapshot(w)
  lanes = for %{id: :lantern, data: %{lane: l}} <- boids, g.phase == :play, do: l
  %{g | time: t, light: if(lanes == [], do: :none, else: hd(lanes))} |> Map.put(:boids, boids)
end

# Turn: the angle that the person turns (spin, and heading with no
# finger down) gives a lane for each 1/16 of a turn. The first finger
# turns; a second finger, or a finger that stays, shoots. A key left or
# right gives a lane at once, then one each 0.13 s after 0.26 s.
turn = fn %{sense: %{heading: h, spin: s}, events: events, keys: keys, time: t}, g0 ->
  g =
    Enum.reduce(events, g0, fn
      %{kind: :press, down: true, id: id}, g ->
        %{g | fingers: Map.put(g.fingers, id, {map_size(g.fingers) == 0, 0.0}), shots: g.shots + 1}

      %{kind: :press, down: false, id: id}, g ->
        %{g | fingers: Map.delete(g.fingers, id)}

      %{kind: :spin, change: c}, g ->
        %{g | fingers: Map.new(g.fingers, fn {id, {first, a}} -> {id, {first, if(first, do: a + abs(c), else: a)}} end)}

      _, g ->
        g
    end)

  heading = if g.head != :none and map_size(g.fingers) == 0 and abs(h - g.head) < 1, do: h - g.head, else: 0.0
  dial = g.dial + heading + if(g.spun == :none, do: 0.0, else: s - g.spun)
  ln = round(dial / step)
  base = g.lane + ln - g.lanes
  dir = Enum.count(keys, &(&1 == :left)) - Enum.count(keys, &(&1 == :right))

  {lane, held} =
    cond do
      dir == 0 -> {base, :none}
      g.held == :none -> {base + dir, t + 0.26}
      t >= g.held -> {base + dir, t + 0.13}
      true -> {base, g.held}
    end

  on =
    :a in keys or :b in keys or map_size(g.fingers) >= 2 or
      Enum.any?(Map.values(g.fingers), fn {first, a} -> not first or a < 0.15 end)

  %{g | dial: dial, lanes: ln, lane: lane, held: held, head: h, spun: s, fire: on}
end

# Strike: a spark that found a creature stops, and the creature falls
# (points). A creature that touches the lantern burns, and puts out a
# flame; then the lantern is safe for 2 seconds.
strike = fn %{world: w, time: t}, %{boids: boids} = g ->
  sparks = for %{group: :sparks, id: id, data: %{hit: h, done: done}} <- boids, h != :none or done, do: {id, h}
  for {id, _} <- sparks, do: :boids.remove(w, id)
  shot = for {_, h} <- sparks, h != :none, do: h
  burnt = for %{id: :lantern, data: %{hits: h}} <- boids, id <- h, do: id
  gone = for %{id: id} = b <- boids, id in shot or id in burnt, do: b
  ids = for %{id: id} <- gone, do: id
  for id <- ids, do: :boids.remove(w, id)
  gain = Enum.sum(for %{id: id, data: %{kind: k}} <- gone, id in shot, do: points[k])
  g = if ids -- shot != [] and t >= g.safe, do: %{g | flames: g.flames - 1, safe: t + 2.0}, else: g

  %{
    g
    | score: g.score + gain,
      bands: Map.new(g.bands, fn {band, leader} -> {band, lead.(w, boids, ids, g.shape, band, leader)} end)
  }
end

# Fire: a spark each 0.2 seconds while the fire is on (or one for a new
# finger), with 3 sparks at most: a spark that misses costs time.
fire = fn
  %{world: w, time: t}, %{phase: :play, light: l, shape: shape} = g when is_integer(l) ->
    if (g.shots > 0 or g.fire) and t >= g.reload and Enum.count(g.boids, &(&1.group == :sparks)) < 3 do
      from = top.(shape, l)
      down = :boids_vec.scale(:boids_vec.normalize(:boids_vec.sub(bottom.(shape, l), from)), 80.0)
      data = %{lane: l, first: true, hit: :none, done: false}

      :boids.add(w, %{
        group: :sparks,
        pos: from,
        vel: down,
        min_speed: 80.0,
        max_speed: 80.0,
        perception: 14.0,
        rules: [],
        decide: aim,
        data: data
      })

      %{g | shots: 0, reload: t + 0.2}
    else
      %{g | shots: 0}
    end

  _, g ->
    %{g | shots: 0}
end

# Come: the next group at its time, when the well has room (52 at
# most). A flock comes up a lane 2 lanes or more from the lantern, one
# beetle each 0.35 s; a swarm of bats 5 lanes or more from it.
come = fn
  %{world: w, time: t}, %{phase: :play, level: n, boids: boids} = g0 ->
    lv = Enum.at(levels, n - 1)
    alive = Enum.count(boids, &(&1.group in creatures))

    g1 =
      case g0 do
        %{groups: [{kind, size} | rest], next: at, queue: q, count: band}
        when t >= at and alive + length(q) + size <= 52 ->
          far = if kind == :swarm, do: 5, else: 2
          l = Enum.random(for k <- 0..15, apart.(k, g0.lane) >= far, do: k)
          gap = if kind == :swarm, do: 0.06, else: 0.35
          queue = q ++ for i <- 0..(size - 1), do: {t + i * gap, kind, band, l}
          %{g0 | groups: rest, next: t + lv.every, count: band + 1, queue: queue}

        _ ->
          g0
      end

    {due, later} = Enum.split_with(g1.queue, fn {at, _, _, _} -> at <= t end)
    Enum.reduce(due, %{g1 | queue: later}, fn {_, kind, band, l}, g -> born.(w, g, kind, band, l, lv) end)

  _, g ->
    g
end

# Clear: a well with no creatures and no group to come is clear. The
# lantern dives for 2.5 seconds, then the next well starts, or you win.
clear = fn
  %{time: t}, %{phase: :play, groups: [], queue: [], boids: boids} = g ->
    if Enum.any?(boids, &(&1.group in creatures)), do: g, else: %{g | phase: :dive, dive: t}

  %{time: t}, %{phase: :dive, dive: at, level: n} = g when t >= at + 2.5 ->
    case Enum.at(levels, n) do
      nil -> %{g | phase: :won}
      lv -> %{g | phase: :play, level: n + 1, shape: lv.shape, groups: lv.groups, next: t + 1.0, bands: %{}}
    end

  _, g ->
    g
end

# The end: with no flame the world stops. The readings, the message,
# and the marks (made again only when the well or the light changes).
finish = fn %{world: w}, %{level: n, score: s, shape: shape, light: light} = g ->
  phase = if g.flames <= 0, do: :over, else: g.phase
  if phase in [:won, :over], do: :boids.set_time_scale(w, 0.0)
  of = "#{n} of #{length(levels)}"
  left = Enum.count(g.boids, &(&1.group in creatures)) + length(g.queue) + Enum.sum(for {_, z} <- g.groups, do: z)

  message =
    case phase do
      :play ->
        "Well #{of}: #{Enum.at(levels, n - 1).name}. Shoot the creatures down the lanes before they reach the rim. A beetle with a gold shell leads its flock."

      :dive when n < length(levels) ->
        "The well is clear. Your lantern dives to the next well: #{Enum.at(levels, n).name}."

      :dive ->
        "The last well is clear. Your lantern dives to the deep water."

      :won ->
        "All #{n} wells are clear, with #{s} points. You win!"

      :over ->
        "The last flame of your lantern is out. Your score is #{s}."
    end

  g = if g.drawn == {shape, light}, do: g, else: Map.merge(g, %{drawn: {shape, light}, marks: marks.(shape, light)})
  readings = [{"Score", s}, {"Flames", max(g.flames, 0)}, {"Well", of}, {"Creatures", left}]
  %{g | phase: phase} |> Map.merge(%{message: message, readings: readings}) |> Map.delete(:boids)
end

%{
  box: {160, 90},
  ground: :night,
  kinds: [
    %{name: :lantern, shape: :lantern, color: :gold, size: 2.4},
    %{name: :beetles, shape: :crawler, color: :leaf, size: 1.5},
    %{name: :leaders, shape: :crawler, color: :gold, size: 1.8},
    %{name: :bats, shape: :bat, color: :plum, size: 1.8},
    %{name: :sparks, shape: :spark, color: :gold, size: 0.6}
  ],
  sense: %{
    use: %{
      spin: "turn the lantern around the rim",
      heading: "turn the lantern around the rim",
      hold: "shoot down the lane",
      press: false
    },
    codes: %{press: %{left: [], right: []}}
  },
  keys: %{a: "Shoot", b: "Shoot"},
  boids: [
    %{
      id: :lantern,
      group: :lantern,
      pos: top.(:ring, 4),
      perception: 5.0,
      rules: [],
      decide: ride,
      act: place,
      data: %{lane: 4, shape: :ring, angle: 0.0, hits: [], size: 1, part: 0.0}
    }
  ],
  game: %{
    time: 0.0,
    phase: :play,
    level: 1,
    shape: :ring,
    groups: hd(levels).groups,
    next: 1.0,
    queue: [],
    bands: %{},
    count: 0,
    lane: 4,
    dial: 0.0,
    lanes: 0,
    head: :none,
    spun: :none,
    held: :none,
    fingers: %{},
    shots: 0,
    fire: false,
    reload: 0.0,
    flames: 3,
    safe: 0.0,
    score: 0,
    dive: 0.0,
    light: :none,
    drawn: :none
  },
  step: [look, turn, strike, fire, come, clear, finish]
}
