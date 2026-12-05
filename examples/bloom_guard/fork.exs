# Bloom Guard, a fork. Swarms of locusts dive from the sky at the flower
# beds and the rain barrels of a garden. Move your rain cloud, and drop
# showers in the way of the swarms: a shower scatters a swarm, and the
# locusts that it covers leave for good. Change a weight, then press Run.
#
# On a phone: drag the field to roll the cloud, flick it to throw the
# cloud, tap for a shower, tap with two fingers for a large shower, and
# pinch to set the size of the next shower. On a computer: the cloud goes
# to the mouse, the arrows push it, a click or A makes a shower, and a
# right click or B a large shower.

# The garden: the middles of the 5 beds and of the 2 barrels on the
# ground. A bed is 16 wide and 6 high, a barrel 8 wide and 8 high.
beds = [12.0, 34.0, 80.0, 126.0, 148.0]
barrels = [57.0, 103.0]
# The waves: {Swarms, Locusts in a swarm, Seconds between two swarms,
# Speed of a dive}. Each wave is faster.
waves = [
  {4, 6, 5.0, 17.0},
  {5, 6, 4.2, 20.5},
  {6, 7, 3.6, 24.5},
  {7, 7, 3.1, 29.5},
  {8, 8, 2.7, 35.5},
  {9, 8, 2.4, 43.0}
]

# A target is {:bed, i} or {:barrel, i}. A swarm dives at its middle, on
# the ground. A locust in its box reaches it.
point = fn
  {:bed, i} -> {Enum.at(beds, i - 1), 2.0}
  {:barrel, i} -> {Enum.at(barrels, i - 1), 2.0}
end

reach = fn {x, y}, {kind, _} = target ->
  {mid, _} = point.(target)
  {half, high} = if kind == :bed, do: {8.0, 6.0}, else: {4.0, 8.0}
  abs(x - mid) <= half + 0.5 and y <= high + 0.5
end

standing = fn %{beds: bs, barrels: rs} ->
  for({true, i} <- Enum.with_index(bs, 1), do: {:bed, i}) ++ for({true, i} <- Enum.with_index(rs, 1), do: {:barrel, i})
end

inside = fn {x, y} -> {min(max(x, 3.0), 157.0), min(max(y, 3.0), 87.0)} end
count = fn list -> Enum.count(list, & &1) end

# The locusts. The group of a locust is its swarm ({:swarm, n}), so
# cohesion sees only its swarm. Its mode gives its rules. dive: to its
# target, with its swarm. flee: a shower scared it, and it flies away
# from the middle of the shower. gather: the swarm forms again, then it
# dives again. leave: its swarm ate, or the rain washed most of it.
rules = fn
  :dive, p ->
    [{:seek, 3.0, %{target: p}}, {:cohesion, 0.8, %{radius: 10.0}}, {:separation, 1.6, %{radius: 2.6}}]

  :flee, {p, r} ->
    [
      {:flee, 4.0, %{target: p, radius: r + 14.0}},
      {:separation, 1.5, %{radius: 2.6}},
      {:cohesion, 0.5, %{radius: 10.0}}
    ]

  :gather, p ->
    [
      {:cohesion, 1.2, %{radius: 20.0}},
      {:arrive, 0.6, %{target: p, slow_radius: 6.0}},
      {:separation, 2.5, %{radius: 2.6}}
    ]

  :leave, p ->
    [{:flee, 2.0, %{target: p}}, {:separation, 1.0, %{radius: 2.6}}]
end

# The speed in each mode, from the speed of the dive of the wave, the
# seconds in each mode, and the kind on the page.
speed = fn
  :dive, s -> s
  :flee, s -> 4.0 + 0.6 * s
  :gather, s -> max(8.0, 0.4 * s)
  :leave, s -> max(12.0, 0.8 * s)
end

time = %{dive: :never, flee: 1.0, gather: 1.5, leave: 15.0}
looks = %{dive: :locust, gather: :locust, flee: :scared, leave: :leaving}

# The changes of a locust for a mode, from its data: its rules, its speed,
# its force (less in a flight: a locust near the middle of a shower does
# not fly out of it in time), its group, its sight and its data.
mode = fn %{speed: s, swarm: n, target: tg, by: by} = d, m, t ->
  v = speed.(m, s)

  %{
    rules: rules.(m, if(m == :flee, do: d.scare, else: point.(tg))),
    max_speed: v,
    max_force: v * if(m == :flee, do: 1.8, else: 4.0),
    group: if(m == :leave, do: :away, else: {:swarm, n}),
    perception: if(m == :gather, do: 20.0, else: 10.0),
    data:
      Map.merge(d, %{
        mode: m,
        kind: looks[m],
        by: if(m in [:flee, :gather], do: by, else: []),
        until: if(m == :dive, do: :never, else: t + time[m])
      })
  }
end

# Decide: the end of a flight, and of a gathering.
locust = fn
  %{game: %{time: t}}, %{data: %{mode: m, until: u} = d} = b when m != :leave and t >= u ->
    :boids_boid.update(b, mode.(d, if(m == :flee, do: :gather, else: :dive), t))

  _, b ->
    b
end

# Act: a locust does not go into the ground.
floor = fn
  %{pos: {x, y}, vel: {vx, vy}} = b when y < 0.5 -> %{b | pos: {x, 0.5}, vel: {vx, abs(vy) * 0.3}}
  b -> b
end

# A shower: a boid with no rule, at its place. It grows to its radius (a
# larger shower grows slower), stays 1.4 seconds more, and goes. Its size
# on the page is its radius now. A large shower is a storm.
grow = fn %{game: %{time: t}}, %{data: %{r: r, grow: gr, born: t0, storm: st} = d} = b ->
  k = max(0.0, min((t - t0) / gr, 1.0))
  kind = Enum.at(if(st, do: [:storm, :flood], else: [:shower, :downpour]), if(k >= 1.0, do: 1, else: 0))
  %{b | data: %{d | size: round(r * k), kind: kind}}
end

# The rain cloud: a trackball. Its force is a rule of its own: to the
# velocity that it wants, in one step. Decide gives that velocity from
# your input (the key cloud of the game): grip (a finger rolls the ball,
# and the cloud goes to a point), place (a mass on a spring to the
# mouse), push (the arrows push it), or glide (it slows down). A flick
# gives it a new velocity.
steer = fn
  %{vel: v, state: %{want: want}}, _near, %{dt: dt} when dt > 0 -> :boids_vec.scale(:boids_vec.sub(want, v), 1 / dt)
  _, _, _ -> {0.0, 0.0}
end

trackball = fn
  %{dt: dt, game: %{cloud: input, fling: {n, fl}, water: water}}, %{pos: p, vel: v0, state: s} = b when dt > 0 ->
    v = if s[:fling] == n, do: v0, else: fl
    glide = :boids_vec.scale(v, :math.exp(-1.1 * dt))

    want =
      case input do
        {:grip, to} ->
          :boids_vec.limit(:boids_vec.scale(:boids_vec.sub(to, p), 1 / dt), 100.0)

        {:place, to} ->
          pull = :boids_vec.sub(:boids_vec.scale(:boids_vec.sub(to, p), 20.0), :boids_vec.scale(v, 7.0))
          :boids_vec.limit(:boids_vec.add(v, :boids_vec.scale(pull, dt)), 100.0)

        {:push, push} ->
          :boids_vec.limit(:boids_vec.add(glide, :boids_vec.scale(push, 110.0 * dt)), max(45.0, :boids_vec.norm(glide)))

        {:glide} ->
          glide
      end

    %{b | vel: v, state: %{fling: n, want: want}, data: %{size: round(water / 10)}}

  _, b ->
    b
end

# Act: the cloud bounces on the sides of the field.
side = fn
  p, v, lo, _ when p < lo -> {lo, abs(v) * 0.6}
  p, v, _, hi when p > hi -> {hi, -abs(v) * 0.6}
  p, v, _, _ -> {p, v}
end

bounce = fn %{pos: {x, y}, vel: {vx, vy}} = b ->
  {x1, vx1} = side.(x, vx, 3.0, 157.0)
  {y1, vy1} = side.(y, vy, 3.0, 87.0)
  %{b | pos: {x1, y1}, vel: {vx1, vy1}}
end

# The steps of the game, at each tick.
# snap: the time, and the boids for the other steps.
snap = fn %{world: w, time: t}, g -> Map.merge(g, %{time: t, boids: :boids.snapshot(w)}) end
cloud_at = fn bs -> hd(for(%{id: :cloud, pos: p} <- bs, do: p) ++ [{80.0, 45.0}]) end

# A shower under the cloud, with the water of the cloud (about its area),
# or a large shower (3 in a game). At its start, it scares the locusts
# near it.
shower = fn w, r, storm, %{water: water, storms: st, showers: n, time: t, boids: bs} = g ->
  cost = 4.0 + r * r / 8
  at = cloud_at.(bs)

  if (storm and st > 0) or (not storm and water >= cost) do
    id = {:shower, n}

    :boids.add(w, %{
      id: id,
      group: :rain,
      pos: at,
      max_speed: 0.0,
      perception: 1.0,
      rules: [],
      decide: grow,
      data: %{kind: :shower, size: 0, r: r, born: t, storm: storm, grow: if(storm, do: 0.6, else: 0.08 * r)}
    })

    for %{id: l, group: {:swarm, _}, pos: p, data: %{by: by} = d} <- bs, :boids_vec.dist(p, at) <= r + 6.0 do
      :boids.update(w, l, mode.(%{d | by: [id | by]} |> Map.put(:scare, {at, r}), :flee, t))
    end

    if storm, do: %{g | showers: n + 1, storms: st - 1}, else: %{g | showers: n + 1, water: water - cost}
  else
    g
  end
end

# controls: your taps, pinches, flicks and drags, a press of A or B, the
# arrows, and the mouse (it moves the tilt of a computer).
controls = fn %{world: w, sense: %{tilt: %{from: from}, device: dev}, events: evs, keys: keys, pointer: ptr},
              %{held: held, boids: bs} = g0 ->
  at = cloud_at.(bs)

  event = fn
    %{kind: :tap, count: 1}, g ->
      shower.(w, g.size, false, g)

    %{kind: :tap}, g ->
      shower.(w, 20.0, true, g)

    %{kind: :key, key: :a}, g ->
      shower.(w, g.size, false, g)

    %{kind: :key, key: :b}, g ->
      shower.(w, 20.0, true, g)

    %{kind: :pinch, change: c}, g ->
      %{g | size: min(max(g.size * c, 5.0), 14.0)}

    %{kind: :flick, velocity: vel}, %{fling: {n, _}} = g ->
      fling = :boids_vec.limit(:boids_vec.scale(vel, 0.35), 100.0)
      %{g | fling: {n + 1, fling}, cloud: {:glide}, thrown: ptr}

    %{kind: :drag, phase: :start}, g when dev == :phone ->
      %{g | drag: {at, {0.0, 0.0}}}

    %{kind: :drag, change: c}, %{drag: {start, sum}} = g when dev == :phone ->
      way = :boids_vec.add(sum, c)
      %{g | drag: {start, way}, cloud: {:grip, inside.(:boids_vec.add(start, :boids_vec.scale(way, 1.5)))}}

    _, g ->
      g
  end

  g1 = Enum.reduce(evs ++ for(k <- keys -- held, do: %{kind: :key, key: k}), g0, event)
  has = fn k -> if k in keys, do: 1.0, else: 0.0 end
  push = {has.(:right) - has.(:left), has.(:up) - has.(:down)}

  input =
    case g1.cloud do
      _ when push != {0.0, 0.0} -> {:push, push}
      {:push, _} -> {:glide}
      _ when from == :mouse and dev == :computer and is_tuple(ptr) and ptr != g1.thrown -> {:place, ptr}
      old -> old
    end

  %{g1 | cloud: input, held: keys, thrown: if(match?({:place, _}, input), do: :none, else: g1.thrown)}
end

# rain: the water comes back from the barrels that stand (6 in a second
# from each one). A shower at its full size washes each locust that it
# covers fully: 10 points, or 20 for a chain (another shower scared that
# locust before). That locust leaves the garden for good.
rain = fn %{world: w, dt: dt}, %{time: t, boids: bs, barrels: rs, water: water, swarms: ss0, score: score} = g ->
  full = for %{id: id, group: :rain, pos: p, data: %{r: r, grow: gr, born: t0}} <- bs, t - t0 >= gr, do: {id, p, r}
  for %{id: id, group: :rain, data: %{grow: gr, born: t0}} <- bs, t - t0 >= gr + 1.4, do: :boids.remove(w, id)

  wash = fn
    %{id: id, group: {:swarm, sw}, pos: p, data: %{mode: m, by: by}} ->
      case for {s, c, r} <- full, :boids_vec.dist(p, c) + 0.9 <= r, do: s do
        [] ->
          []

        [s | _] ->
          :boids.remove(w, id)
          [{sw, if(m in [:flee, :gather] and by -- [s] != [], do: 20, else: 10)}]
      end

    _ ->
      []
  end

  hits = Enum.flat_map(bs, wash)

  ss =
    Enum.reduce(hits, ss0, fn {sw, _}, acc ->
      if Map.has_key?(acc, sw), do: Map.update!(acc, sw, &%{&1 | alive: &1.alive - 1}), else: acc
    end)

  %{
    g
    | water: min(100.0, water + 6.0 * count.(rs) * dt),
      swarms: ss,
      score: score + Enum.sum(for {_, pt} <- hits, do: pt)
  }
end

# leave: all the locusts of a swarm leave, and the swarm has no target.
leave = fn w, sw, %{boids: bs, swarms: ss, time: t} = g ->
  for %{id: id, group: {:swarm, ^sw}, data: d} <- bs, do: :boids.update(w, id, mode.(d, :leave, t))
  %{g | swarms: Map.delete(ss, sw)}
end

# lose: a swarm reached a bed or a barrel that stands. A bed is lost for
# the game, a barrel is empty until the next wave, and the swarms to it
# go to the nearest bed or barrel that stands. With no bed, you lose.
lose = fn w, {kind, i} = tg, g0 ->
  if tg in standing.(g0) do
    key = if kind == :bed, do: :beds, else: :barrels
    g = Map.update!(g0, key, &List.replace_at(&1, i - 1, false))
    %{swarms: ss, boids: bs, time: t} = g

    if count.(g.beds) == 0 do
      Enum.reduce(Map.keys(ss), %{g | phase: :lost}, fn sw, acc -> leave.(w, sw, acc) end)
    else
      {_, new} = Enum.min(for s <- standing.(g), do: {:boids_vec.dist(point.(tg), point.(s)), s})

      for %{id: id, group: {:swarm, sw}, data: %{mode: m} = d} <- bs, match?(%{^sw => %{target: ^tg}}, ss) do
        :boids.update(w, id, if(m == :flee, do: %{data: %{d | target: new}}, else: mode.(%{d | target: new}, m, t)))
      end

      %{g | swarms: Map.new(ss, fn {k, sm} -> {k, if(sm.target == tg, do: %{sm | target: new}, else: sm)} end)}
    end
  else
    g0
  end
end

# swarms: a locust that reaches the target of its swarm (the swarm eats
# there, and leaves), a swarm that the rain washed to a third of its
# locusts or less (it gives up), and the locusts that left the garden.
swarms = fn %{world: w}, %{time: t, boids: bs} = g0 ->
  for %{id: id, group: :away, pos: {x, y}, data: %{until: u}} <- bs, x < -3 or x > 163 or y > 93 or t >= u do
    :boids.remove(w, id)
  end

  eat = fn
    %{group: {:swarm, sw}, pos: p}, g ->
      case g.swarms do
        %{^sw => %{target: tg}} -> if reach.(p, tg), do: lose.(w, tg, leave.(w, sw, g)), else: g
        _ -> g
      end

    _, g ->
      g
  end

  g1 = Enum.reduce(bs, g0, eat)

  Enum.reduce(g1.swarms, g1, fn
    {sw, %{alive: a, size: s}}, g when a * 3 <= s -> leave.(w, sw, g)
    _, g -> g
  end)
end

# A swarm comes from the sky, to a bed or a barrel that stands.
swarm = fn w, %{made: m, count: c, time: t, swarms: ss} = g, size, s ->
  tg = Enum.random(standing.(g))
  {x, _} = p = point.(tg)
  e = {min(max(x + (2 * :rand.uniform() - 1) * 50, 8.0), 152.0), 93.0}
  v = :boids_vec.scale(:boids_vec.normalize(:boids_vec.sub(p, e)), s)
  d = %{kind: :locust, mode: :dive, swarm: m, target: tg, speed: s, by: []}

  for k <- 1..size do
    at = :boids_vec.add(e, :boids_vec.scale(:boids_vec.random_unit(2), 3 * :math.sqrt(:rand.uniform())))

    :boids.add(
      w,
      Map.merge(mode.(d, :dive, t), %{id: {:locust, c + k}, vel: v, search: 2, decide: locust, act: floor, pos: at})
    )
  end

  %{g | made: m + 1, count: c + size, swarms: Map.put(ss, m, %{target: tg, size: size, alive: size})}
end

# wave: the swarms of a wave come one by one, when the garden has room
# (50 locusts at most). When all of them came and left, each bed in
# bloom gives 100 points, and the next wave comes, with the barrels full.
# After the last wave, you win.
wave = fn %{world: w}, %{phase: ph, time: t, next: next, plan: plan, wave: n, boids: bs} = g ->
  locusts = Enum.count(bs, &(&1.group not in [:rain, :cloud]))
  {_, size, every, s} = Enum.at(waves, n - 1)
  bloom = 100 * count.(g.beds)

  cond do
    ph == :play and plan > 0 and t >= next and locusts + size <= 50 ->
      %{swarm.(w, g, size, s) | plan: plan - 1, next: t + every}

    ph == :play and plan == 0 and t >= next and locusts == 0 and n == length(waves) ->
      %{g | phase: :won, score: g.score + bloom}

    ph == :play and plan == 0 and t >= next and locusts == 0 ->
      %{g | phase: :clear, next: t + 3.0, score: g.score + bloom}

    ph == :clear and t >= next ->
      %{
        g
        | phase: :play,
          wave: n + 1,
          plan: elem(Enum.at(waves, n), 0),
          next: t + 1.0,
          barrels: Enum.map(barrels, fn _ -> true end)
      }

    true ->
      g
  end
end

# show: the readings, the message, and the beds and the barrels as zones.
show = fn _, %{phase: ph, wave: n, beds: bd, barrels: rs} = g ->
  of = fn k, l -> "#{k} of #{length(l)}" end

  text =
    case ph do
      :play -> "Wave #{of.(n, waves)}. Move the cloud into the way of a swarm, and drop a shower."
      :clear -> "Wave #{of.(n, waves)} is over: each bed in bloom gives 100 points. The next wave comes."
      :won -> "Wave #{of.(n, waves)} is over, and the garden is safe. You win!"
      :lost -> "The locusts ate the last bed in wave #{of.(n, waves)}."
    end

  Map.merge(Map.delete(g, :boids), %{
    message: text,
    readings: [
      {"Score", g.score},
      {"Wave", of.(n, waves)},
      {"Beds", of.(count.(bd), bd)},
      {"Barrels", of.(count.(rs), rs)},
      {"Rain", round(g.water)},
      {"Large", g.storms}
    ],
    zones:
      for({x, b} <- Enum.zip(beds, bd), do: {x - 8, 0, x + 8, 6, if(b, do: :leaf, else: :rock), "Bed"}) ++
        for({x, b} <- Enum.zip(barrels, rs), do: {x - 4, 0, x + 4, 8, if(b, do: :cool, else: :rock)})
  })
end

%{
  box: {160, 90},
  ground: :none,
  kinds: [
    %{name: :cloud, shape: :raincloud, color: :wool, size: 6.0},
    %{name: :shower, shape: :shower, color: :cool, size: 1.0},
    %{name: :downpour, shape: :shower, color: :cool, size: 1.0},
    %{name: :storm, shape: :shower, color: :plum, size: 1.0},
    %{name: :flood, shape: :shower, color: :plum, size: 1.0},
    %{name: :locust, shape: :locust, color: :leaf, size: 1.5},
    %{name: :scared, shape: :locust, color: :warm, size: 1.5},
    %{name: :leaving, shape: :locust, color: :rock, size: 1.5}
  ],
  sense: %{
    use: %{
      tilt: "move the cloud",
      drag: false,
      flick: "spin the ball, and the cloud glides on",
      tap: ["a shower under the cloud", "a large shower"],
      pinch: "the size of the next shower"
    },
    motion: false
  },
  keys: %{a: "Shower", b: "Large shower"},
  boids: [
    %{
      id: :cloud,
      group: :cloud,
      pos: {80.0, 45.0},
      perception: 1.0,
      max_speed: 100.0,
      max_force: 1.0e6,
      rules: [{steer, 1.0}],
      decide: trackball,
      act: bounce,
      data: %{size: 10},
      state: %{fling: 0, want: {0.0, 0.0}}
    }
  ],
  game: %{
    time: 0.0,
    phase: :play,
    wave: 1,
    plan: elem(hd(waves), 0),
    next: 1.0,
    made: 0,
    count: 0,
    swarms: %{},
    beds: Enum.map(beds, fn _ -> true end),
    barrels: Enum.map(barrels, fn _ -> true end),
    water: 100.0,
    storms: 3,
    size: 8.0,
    showers: 0,
    score: 0,
    cloud: {:glide},
    fling: {0, {0.0, 0.0}},
    thrown: :none,
    drag: :none,
    held: []
  },
  step: [snap, controls, rain, swarms, wave, show]
}
