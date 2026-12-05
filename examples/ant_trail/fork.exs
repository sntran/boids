# Ant Trail, a fork. Ants leave their nest and search for food. An ant
# that finds food takes a piece and goes home. On its way home, it
# leaves a scent on the ground. The other ants follow the scent, and a
# trail grows from the nest to the food. No ant knows the trail: it
# comes from the scent of many ants. Put the pointer on the ground: A
# puts food there, B puts a rock there, and an arrow sends rain that
# washes the scent away. Change a rule or a weight, then press Run.

# The land at the start: :piles (food near the nest and food far from
# it), :bridge (food behind a wall of rocks) or :empty.
layout = :piles
nest = {20.0, 45.0}
nest_radius = 5.0
most_ants = 40
most_piles = 8
most_rocks = 10
pieces = 40
rock_radius = 4.0

# The scent: a map of the cells of the ground (2 by 2 units) to
# {scent, time}. The scent of a cell falls to half in 8 seconds. An ant
# with food marks its cell with 10 at the food: the scent of its mark
# falls with the way that the ant walked from the food (to the half in
# 28 units). So the scent is stronger near the food. A cell keeps the
# stronger scent. A cell of less than 0.5 goes. (In a fork, Map.get
# costs less than map.key or a map pattern: the funs that run for each
# ant use it.)
cell = 2.0
half_life = 8.0
most_scent = 10.0
reach = 40.0
gone = 0.5
most_cells = 1000

cell_of = fn
  {x, y} when x >= 0 and y >= 0 and x < 160 and y < 90 -> trunc(x / cell) + 80 * trunc(y / cell)
  _ -> nil
end

scent_at = fn scent, pos, now ->
  case Map.get(scent, cell_of.(pos)) do
    nil -> 0.0
    {value, at} -> value * :math.pow(0.5, (now - at) / half_life)
  end
end

# A mark: the cell gets the scent, and each of the 4 cells next to it
# gets the half of the scent (a row of the ground has 80 cells).
put = fn scent, index, value, now ->
  case Map.get(scent, index) do
    nil ->
      if map_size(scent) < most_cells, do: Map.put(scent, index, {value, now}), else: scent

    {old, at} ->
      if value > old * :math.pow(0.5, (now - at) / half_life), do: Map.put(scent, index, {value, now}), else: scent
  end
end

mark = fn scent, index, value, now ->
  half = value / 2

  Enum.reduce([index + 1, index - 1, index + 80, index - 80], put.(scent, index, value, now), fn i, s ->
    put.(s, i, half, now)
  end)
end

# The field of the scent: the direction to the stronger scent, from the
# scent at 8 points on a circle of 3 units round a place. An ant does
# not follow a faint scent (less than 1 at each point), or a scent that
# is the same at all sides.
ring = for k <- 0..7, do: {:math.cos(k * :math.pi() / 4), :math.sin(k * :math.pi() / 4)}

field = fn scent, now, {x, y} ->
  {gx, gy, total} =
    Enum.reduce(ring, {0.0, 0.0, 0.0}, fn {ux, uy}, {ax, ay, t} ->
      s = scent_at.(scent, {x + 3 * ux, y + 3 * uy}, now)
      {ax + s * ux, ay + s * uy, t + s}
    end)

  if total < 8.0 or :math.sqrt(gx * gx + gy * gy) < 0.1 * total, do: {0.0, 0.0}, else: {gx, gy}
end

# The rules that are funs. Smell is the rule flow of the library, with
# the field of the scent 0.3 second ahead of the ant. To food goes to
# the food that the ant sees (decide finds it).
smell = fn b, _near, seen ->
  g = Map.get(seen, :game)
  scent = Map.get(g, :scent)

  if map_size(scent) == 0 do
    {0.0, 0.0}
  else
    ahead = :boids_vec.add(Map.get(b, :pos), :boids_vec.scale(Map.get(b, :vel), 0.3))
    :boids_steer.flow(b, field.(scent, Map.get(g, :now), ahead))
  end
end

to_food = fn b, _near, _seen ->
  case Map.get(Map.get(b, :state), :food) do
    nil -> {0.0, 0.0}
    at -> :boids_steer.seek(b, at)
  end
end

# The rules of an ant that searches, and of an ant with food.
search = [
  {:avoid, 4.0, %{lookahead: 0.8}},
  {to_food, 3.0},
  {smell, 2.2},
  {:wander, 1.0, %{jitter: 3.0}},
  {:separation, 0.5, %{radius: 1.5}},
  {:contain, 3.0, %{margin: 5}}
]

carry = [
  {:avoid, 4.0, %{lookahead: 0.8}},
  {:seek, 2.0, %{target: nest}},
  {:wander, 0.3},
  {:separation, 0.5, %{radius: 1.5}},
  {:contain, 3.0, %{margin: 5}}
]

# Decide. An ant that searches sees the nearest food at 8 or nearer. At
# 1.6 or nearer, it asks the game for a piece (ask): the game gives each
# piece to one ant only, and one piece for each trip. An ant with food
# counts the way that it walks. At the nest, it gives the food, turns
# back and searches again.
nearest = fn piles, pos ->
  Enum.reduce(piles, {nil, nil, 8.0}, fn {id, {x, y, _}}, best ->
    d = :boids_vec.dist(pos, {x, y})
    if d < elem(best, 2), do: {id, {x, y}, d}, else: best
  end)
end

searching = fn seen, b, d ->
  {id, at, dist} = nearest.(Map.get(Map.get(seen, :game), :piles), Map.get(b, :pos))
  %{b | state: %{Map.get(b, :state) | food: at}, data: %{d | ask: if(dist <= 1.6, do: id, else: nil)}}
end

home = fn b, d ->
  b1 =
    :boids_boid.update(%{b | state: %{rules: :search, food: nil}}, %{
      rules: search,
      vel: :boids_vec.neg(Map.get(b, :vel))
    })

  trips = Map.get(d, :trips) + 1
  %{b1 | data: %{d | kind: :ants, mode: :search, trips: trips, trip: Map.get(d, :walked), walked: 0.0}}
end

carrying = fn seen, b, d ->
  if :boids_vec.dist(Map.get(b, :pos), nest) <= nest_radius do
    home.(b, d)
  else
    b1 =
      if Map.get(Map.get(b, :state), :rules) == :carry,
        do: b,
        else: :boids_boid.update(%{b | state: %{rules: :carry, food: nil}}, %{rules: carry})

    walked = Map.get(d, :walked) + :boids_vec.norm(Map.get(b, :vel)) * Map.get(seen, :dt)
    %{b1 | data: %{d | walked: walked}}
  end
end

ant = fn seen, b ->
  d = Map.get(b, :data)
  if Map.get(d, :mode) == :search, do: searching.(seen, b, d), else: carrying.(seen, b, d)
end

new_ant = fn ->
  %{
    group: :ants,
    pos: :boids_vec.add(nest, :boids_vec.scale(:boids_vec.random_unit(2), :rand.uniform() * 4)),
    vel: :boids_vec.scale(:boids_vec.random_unit(2), 5.0),
    max_speed: 9.0,
    min_speed: 3.0,
    perception: 8,
    max_force: 30,
    rules: search,
    data: %{kind: :ants, mode: :search, ask: nil, walked: 0.0, trips: 0, trip: 0.0},
    state: %{rules: :search, food: nil},
    decide: ant
  }
end

# The land of the layout: the piles of food are %{id => {x, y, pieces}}.
piles = fn
  :piles -> %{0 => {55.0, 62.0, pieces}, 1 => {135.0, 25.0, pieces}}
  :bridge -> %{0 => {130.0, 25.0, 2 * pieces}}
  :empty -> %{}
end

rocks = fn
  :bridge -> for y <- [36.0, 44.0, 52.0, 60.0, 68.0], do: {75.0, y, rock_radius}
  _ -> []
end

# The steps of the game, at each tick.
# See: the ants, and the time.
see = fn %{world: w, time: t}, g -> Map.merge(g, %{ants: :boids.snapshot(w), now: t}) end

# Take: the game gives a piece of food to each ant that asks for it, one
# at a time. The last piece removes the pile.
give = fn w, %{id: id, data: d}, g ->
  pile = Map.get(d, :ask)

  case {g.piles[pile], Map.get(g.given, id, -1) < d.trips} do
    {{x, y, n}, true} ->
      :boids.update(w, id, %{data: %{d | kind: :carry, mode: :carry, ask: nil, walked: 0.0}})
      left = if n == 1, do: Map.delete(g.piles, pile), else: %{g.piles | pile => {x, y, n - 1}}
      %{g | piles: left, given: Map.put(g.given, id, d.trips)}

    _ ->
      g
  end
end

take = fn %{world: w}, g ->
  asks = for a <- Map.get(g, :ants), Map.get(Map.get(a, :data), :ask) != nil, do: a
  Enum.reduce(asks, g, fn a, g1 -> give.(w, a, g1) end)
end

# Scent: an ant with food marks the ground when it comes into a new
# cell (in the same cell, its new mark is not stronger).
mark_by = fn a, {s, marked}, now ->
  id = Map.get(a, :id)

  case cell_of.(Map.get(a, :pos)) do
    nil ->
      {s, marked}

    index ->
      if Map.get(marked, id) == index do
        {s, marked}
      else
        value = most_scent * :math.exp(-Map.get(Map.get(a, :data), :walked) / reach)
        {mark.(s, index, value, now), Map.put(marked, id, index)}
      end
  end
end

scent = fn _tick, g ->
  carriers = for a <- Map.get(g, :ants), Map.get(Map.get(a, :data), :mode) == :carry, do: a
  now = Map.get(g, :now)
  {s, marked} = Enum.reduce(carriers, {Map.get(g, :scent), Map.get(g, :marked)}, fn a, acc -> mark_by.(a, acc, now) end)
  %{g | scent: s, marked: marked}
end

# Fade: each second, the faint cells go. Draw: each second, between
# two fades, the page gets the marks of the scent.
fade = fn
  %{time: t}, %{fade: next} = g when t >= next ->
    s = Map.filter(g.scent, fn {_, {v, at}} -> v * :math.pow(0.5, (t - at) / half_life) >= gone end)
    %{g | scent: s, fade: t + 1.0}

  _tick, g ->
    g
end

draw = fn
  %{time: t}, %{draw: next} = g when t >= next ->
    marks =
      for {i, {v, at}} <- g.scent do
        {(rem(i, 80) + 0.5) * cell, (div(i, 80) + 0.5) * cell, :plum,
         0.3 + 0.06 * v * :math.pow(0.5, (t - at) / half_life)}
      end

    %{g | scent_marks: Enum.take(marks, 590), draw: t + 1.0}

  _tick, g ->
    g
end

# Out: an ant comes out of the nest each 0.2 second, up to 40 ants.
out = fn
  %{world: w, time: t}, %{out: next} = g when t >= next ->
    if length(g.ants) < most_ants, do: {:ok, _} = :boids.add(w, new_ant.())
    %{g | out: t + 0.2}

  _tick, g ->
    g
end

# Change: a key that you press now (and not at the last tick). A puts
# a pile of food at the pointer, B puts a rock there, and an arrow sends
# rain: the scent goes.
free = fn g, {x, y} = p, margin ->
  x >= 4 and x <= 156 and y >= 4 and y <= 86 and :boids_vec.dist(p, nest) > nest_radius + 5 and
    not Enum.any?(g.rocks, fn {rx, ry, r} -> :boids_vec.dist(p, {rx, ry}) < r + margin end)
end

food = fn
  _w, :undefined, g ->
    g

  _w, {x, y} = p, g ->
    near = Enum.any?(Map.values(g.piles), fn {fx, fy, _} -> :boids_vec.dist(p, {fx, fy}) < 4 end)

    if map_size(g.piles) < most_piles and not near and free.(g, p, 3.0),
      do: %{g | piles: Map.put(g.piles, g.next, {x, y, pieces}), next: g.next + 1},
      else: g
end

rock = fn
  _w, :undefined, g ->
    g

  w, {x, y} = p, g ->
    if length(g.rocks) < most_rocks and free.(g, p, 0.0) do
      :ok = :boids.set_obstacle(w, {:rock, length(g.rocks)}, p, rock_radius)
      # The food under a rock goes.
      left = Map.filter(g.piles, fn {_, {fx, fy, _}} -> :boids_vec.dist(p, {fx, fy}) >= rock_radius + 1 end)
      %{g | rocks: g.rocks ++ [{x, y, rock_radius}], piles: left}
    else
      g
    end
end

change = fn %{world: w, keys: keys, pointer: p, time: t}, g ->
  new = keys -- g.pressed
  g = if :a in new, do: food.(w, p, g), else: g
  g = if :b in new, do: rock.(w, p, g), else: g

  if Enum.any?([:up, :down, :left, :right], &(&1 in new)),
    do: %{g | scent: %{}, scent_marks: [], rain: t + 3, pressed: keys},
    else: %{g | pressed: keys}
end

# Show: four times in a second, the readings, the message and the marks
# for the page.
readings = fn g ->
  data = for a <- g.ants, do: Map.get(a, :data)
  trips = for d <- data, Map.get(d, :trips) > 0, do: Map.get(d, :trip)

  [
    {"Ants", length(g.ants)},
    {"With food", Enum.count(data, &(Map.get(&1, :mode) == :carry))},
    {"Home", Enum.sum(for d <- data, do: Map.get(d, :trips))},
    {"Food left", Enum.sum(for {_, _, n} <- Map.values(g.piles), do: n)},
    {"Trip", if(trips == [], do: "-", else: "#{round(Enum.sum(trips) / length(trips))} units")}
  ]
end

show = fn
  %{time: t}, %{show: next} = g when t < next ->
    Map.delete(g, :ants)

  %{time: t}, g ->
    message =
      cond do
        t < g.rain -> "The rain washed the scent away."
        map_size(g.piles) == 0 -> "No food is left. Put the pointer on the ground, and press A for food."
        true -> "Put the pointer on the ground: A puts food, B puts a rock, an arrow sends rain."
      end

    g
    |> Map.merge(%{
      readings: readings.(g),
      message: message,
      show: t + 0.25,
      marks: g.scent_marks ++ for({x, y, n} <- Map.values(g.piles), do: {x, y, :leaf, 1.0 + n / 20})
    })
    |> Map.delete(:ants)
end

%{
  box: {160, 90},
  ground: :sand,
  obstacles: rocks.(layout),
  kinds: [
    %{name: :ants, shape: :ant, color: :ink, size: 1.1},
    %{name: :carry, shape: :ant, color: :leaf, size: 1.1}
  ],
  boids: for(_ <- 1..12, do: new_ant.()),
  keys: %{a: "Food", b: "Rock"},
  game: %{
    piles: piles.(layout),
    next: 10,
    rocks: rocks.(layout),
    scent: %{},
    scent_marks: [],
    given: %{},
    marked: %{},
    now: 0.0,
    fade: 1.0,
    draw: 0.5,
    out: 0.2,
    show: 0.0,
    rain: -1,
    pressed: [],
    zones: [{14, 39, 26, 51, :fur, "Nest"}]
  },
  step: [see, take, scent, fade, draw, out, change, show]
}
