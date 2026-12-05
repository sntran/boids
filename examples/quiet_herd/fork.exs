# Quiet Herd, a fork. You are a fox: cross a field of grazing deer to
# the far side. A deer that sees you too near becomes alert, then
# afraid, and fear goes from deer to deer as a wave. When many deer are
# afraid at one time, the alarm calls the guards. Move with the arrows,
# and hold A to run: it is fast, but the deer see you from far away. At
# the end, press B for the next field. Change a rule or a weight, then
# press Run.

# The fields. Each next field has more deer, less grass and more guards.
# The limit is the number of afraid deer at one time that rings the alarm.
fields = {
  %{
    deer: 22,
    limit: 6,
    guards: [{146, 45}, {80, 86}],
    grass: [{18, 30, 44, 62}, {52, 6, 80, 28}, {84, 58, 112, 84}, {112, 22, 138, 48}]
  },
  %{
    deer: 32,
    limit: 5,
    guards: [{146, 30}, {146, 60}, {80, 4}],
    grass: [{22, 34, 42, 58}, {70, 60, 92, 80}, {110, 16, 130, 36}]
  },
  %{
    deer: 38,
    limit: 5,
    guards: [{146, 33}, {146, 57}, {70, 4}, {100, 86}],
    grass: [{28, 46, 50, 68}, {94, 20, 116, 42}]
  }
}

goal = 152

# The neighbors (or the rows) of a kind. The deer and the game use it
# often: a small fun with few variables runs fast in a fork.
of_kind = fn rows, kind -> for r <- rows, Map.get(Map.get(r, :data), :kind) == kind, do: r end

in_grass = fn {x, y}, grass ->
  Enum.any?(grass, fn {x0, y0, x1, y1} -> x >= x0 and x <= x1 and y >= y0 and y <= y1 end)
end

# The fox: its force is a rule of its own, a fun that reads the keys.
legs = fn %{vel: vel}, _near, %{keys: keys} ->
  axis = fn plus, minus -> if(plus in keys, do: 1.0, else: 0.0) - if(minus in keys, do: 1.0, else: 0.0) end
  speed = if :a in keys, do: 14.0, else: 5.0
  want = :boids_vec.scale(:boids_vec.normalize({axis.(:right, :left), axis.(:up, :down)}), speed)
  :boids_vec.scale(:boids_vec.sub(want, vel), 5.0)
end

# Act: the fox stays in the field. Its data shows its speed, and if it
# is in the grass (its state has the grass of the field).
fox_act = fn %{pos: {x, y}, vel: vel, state: grass} = boid ->
  pos = {min(max(x, 1.0), 159.0), min(max(y, 1.0), 89.0)}
  speed = :boids_vec.norm(vel)
  %{boid | pos: pos, data: %{kind: :fox, speed: speed, hidden: in_grass.(pos, grass), running: speed > 9.0}}
end

fox = fn grass ->
  %{
    kind: :fox,
    id: :fox,
    group: :fox,
    pos: {6.0, 45.0},
    vel: {0.0, 0.0},
    perception: 6,
    max_speed: 14.0,
    max_force: 70,
    rules: [{legs, 1.0}],
    state: grass,
    act: fox_act,
    data: %{kind: :fox, speed: 0.0, hidden: in_grass.({6.0, 45.0}, grass), running: false}
  }
end

# The deer. Its fear is calm, alert or afraid, and each fear has its own
# rules and speed. Its state is {fear, from, hop, timer, watch, rest}:
# the place that the fear comes from, the number of deer between it and
# the fox, and three clocks in seconds. Its data shows the fear to its
# neighbors.
meadow = {{28, 4}, {132, 86}}

rules = fn
  :calm, _from ->
    {[
       {:contain, 3.0, %{bounds: meadow, margin: 6}},
       {:separation, 1.4, %{radius: 3}},
       {:cohesion, 0.5},
       {:alignment, 0.3},
       {:wander, 0.8}
     ], 1.6}

  :alert, _from ->
    {[{:contain, 3.0, %{bounds: meadow, margin: 6}}, {:separation, 1.4, %{radius: 3}}], 0.6}

  :afraid, from ->
    {[
       {:contain, 3.0, %{bounds: {{2, 2}, {158, 88}}, margin: 4}},
       {:flee, 3.0, %{target: from}},
       {:separation, 1.6, %{radius: 3}},
       {:alignment, 1.0}
     ], 15.0}
end

# The new state of a deer. A change of the fear, or of its place,
# changes the rules.
fear = fn boid, {f, from, hop, _, _, _} = new ->
  data = %{kind: f, from: from, hop: hop}

  case Map.get(boid, :state) do
    {^f, ^from, _, _, _, _} ->
      %{boid | state: new, data: data}

    _ ->
      {r, speed} = rules.(f, from)
      :boids_boid.update(boid, %{rules: r, max_speed: speed, state: new, data: data})
  end
end

# The distance at which a deer notices the fox: small when the fox is in
# the grass, and larger when the fox goes fast.
alarm = fn fox_data ->
  if Map.get(fox_data, :hidden), do: 4.0, else: 5.0 + 1.1 * Map.get(fox_data, :speed)
end

# Decide: the fear of a deer, from the fox and from its afraid neighbors.
# An alert deer becomes afraid when the fox comes nearer, runs, or stays
# near for 2 seconds. Fear goes 3 deer far from the fox at most. After
# the fear, for 4 seconds only the fox can make a deer afraid again.
# Each deer decides 20 times in a second: in a fork, Map.get/2 costs
# less than a pattern of a map (or map.key).
deer = fn seen, boid ->
  afraid = of_kind.(Map.get(seen, :neighbors), :afraid)
  {f, from, hop, timer, watch, rest} = Map.get(boid, :state)
  dt = Map.get(seen, :dt)
  {:ok, fox_row} = Map.get(seen, :lookup).(:fox)
  fox_data = Map.get(fox_row, :data)
  dist = :boids_vec.dist(Map.get(boid, :pos), Map.get(fox_row, :pos))
  a = alarm.(fox_data)
  sees = dist <= a
  scary = Map.get(fox_data, :running) or dist <= 0.6 * a
  watch = if sees, do: watch + dt, else: 0.0
  {timer, rest} = {max(0.0, timer - dt), max(0.0, rest - dt)}
  # The afraid neighbors: {hop, from, distance}.
  waves = for n <- afraid, do: {Map.get(Map.get(n, :data), :hop), Map.get(Map.get(n, :data), :from), Map.get(n, :dist)}
  close = for {h, p, d} <- waves, h < 3, d <= 10, do: {h, p}
  closest = for {h, _, d} <- waves, h < 3, d <= 4, do: d

  cond do
    sees and (scary or watch >= 2.0 or f == :afraid) ->
      fear.(boid, {:afraid, Map.get(fox_row, :pos), 0, 3.5, watch, rest})

    sees ->
      fear.(boid, {if(f == :afraid, do: :afraid, else: :alert), from, hop, 2.0, watch, rest})

    rest == 0 and f != :afraid and (length(close) >= 2 or closest != []) ->
      {hops, source} = Enum.min(close)
      fear.(boid, {:afraid, source, hops + 1, 3.0, 0.0, rest})

    afraid != [] and f == :calm and rest == 0 ->
      fear.(boid, {:alert, from, hop, 1.5, 0.0, rest})

    f != :calm and timer == 0 ->
      fear.(boid, {:calm, :none, 0, 0.0, 0.0, if(f == :afraid, do: 4.0, else: 0.0)})

    true ->
      %{boid | state: {f, from, hop, timer, watch, rest}}
  end
end

{calm_rules, calm_speed} = rules.(:calm, :none)

doe = fn ->
  %{
    kind: :calm,
    group: :deer,
    pos: {32 + :rand.uniform() * 96, 8 + :rand.uniform() * 74},
    vel: :boids_vec.scale(:boids_vec.random_unit(2), 0.5),
    perception: 22,
    max_speed: calm_speed,
    rules: calm_rules,
    data: %{kind: :calm, from: :none, hop: 0},
    state: {:calm, :none, 0, 0.0, 0.0, 0.0},
    decide: deer
  }
end

# The guards. A guard rests at its post, and sees only near it. When the
# alarm rings, it goes to the place of the fear. It hunts the fox that
# it sees, faster than the fox runs. After 8 seconds with no fox, it
# goes back to its post. Its state is {mode, post, timer, heard}: heard
# is the time of the last alarm that it heard.
duty = fn
  :rests, post -> {[{:arrive, 1.0, %{target: post}}], 6.0}
  :hunts, _ -> {[{:pursue, 1.0, %{target: {:group, :fox}}}], 20.0}
  {:searches, point}, _ -> {[{:seek, 1.0, %{target: point}}], 12.0}
end

become = fn boid, {mode, post, _, _} = new ->
  case Map.get(boid, :state) do
    {^mode, _, _, _} ->
      %{boid | state: new}

    _ ->
      {r, speed} = duty.(mode, post)
      :boids_boid.update(boid, %{rules: r, max_speed: speed, state: new})
  end
end

# Decide: the mode of a guard. The grass hides the fox. The game tells
# the place and the time of the last alarm.
lookout = fn seen, boid ->
  {mode, post, timer, heard} = Map.get(boid, :state)
  {point, rang} = Map.get(Map.get(seen, :game), :alarm)
  {:ok, fox_row} = Map.get(seen, :lookup).(:fox)

  sight =
    cond do
      Map.get(Map.get(fox_row, :data), :hidden) -> 5
      mode == :rests -> 6
      true -> 24
    end

  sees = :boids_vec.dist(Map.get(boid, :pos), Map.get(fox_row, :pos)) <= sight
  timer = max(0.0, timer - Map.get(seen, :dt))

  cond do
    sees -> become.(boid, {:hunts, post, 8.0, rang})
    rang > heard and mode != :hunts -> become.(boid, {{:searches, point}, post, 8.0, rang})
    mode != :rests and timer == 0 -> become.(boid, {:rests, post, 0.0, heard})
    true -> %{boid | state: {mode, post, timer, heard}}
  end
end

guard = fn post, t ->
  {r, speed} = duty.(:rests, post)

  %{
    kind: :guards,
    group: :guards,
    pos: post,
    perception: 24,
    max_force: 90,
    max_speed: speed,
    rules: r,
    state: {:rests, post, 0.0, t},
    decide: lookout
  }
end

# The deer and the guards of field n at the time t: the deer at random
# places in the middle, and the guards at their posts.
herd = fn n, t ->
  %{deer: count, guards: posts} = elem(fields, n - 1)
  for(_ <- 1..count, do: doe.()) ++ for(post <- posts, do: guard.(post, t))
end

# The state of the game for a new try of field n at the time t, with the
# zones of the field for the page.
new_try = fn n, t ->
  %{limit: limit, grass: grass} = elem(fields, n - 1)

  %{
    field: n,
    state: :sneaking,
    start: t,
    time: 0.0,
    limit: limit,
    afraid: 0,
    most: 0,
    alarm: {:none, t},
    ringing: false,
    alarms: 0,
    shown: :none,
    zones: [
      {goal, 0, 160, 90, :warm, "Far side"} | for({x0, y0, x1, y1} <- grass, do: {x0, y0, x1, y1, :leaf, "Tall grass"})
    ]
  }
end

# The steps of the game, at each tick.
# Count the afraid deer. At the limit, the alarm rings: each guard goes
# to the middle of the places of the fear. While the fear stays at the
# limit, the alarm rings again each second.
count = fn
  %{world: world, time: t}, %{state: :sneaking, limit: limit, alarm: {_, rang}, ringing: ringing} = game ->
    from = for r <- of_kind.(:boids.snapshot(world), :afraid), do: Map.get(Map.get(r, :data), :from)
    n = length(from)
    ring = n >= limit and (not ringing or t - rang >= 1.0)

    alarm =
      if ring,
        do: {{Enum.sum(for {x, _} <- from, do: x) / n, Enum.sum(for {_, y} <- from, do: y) / n}, t},
        else: game.alarm

    %{
      game
      | afraid: n,
        most: max(game.most, n),
        alarm: alarm,
        ringing: n >= limit,
        alarms: game.alarms + if(ring and not ringing, do: 1, else: 0)
    }

  _tick, game ->
    game
end

# The end: the fox at the far side, or a guard at the fox. Then the time
# of the world stops.
finish = fn
  %{world: world, time: t}, %{state: :sneaking} = game ->
    {:ok, %{pos: {x, _} = at}} = :boids.lookup(world, :fox)
    caught = Enum.any?(:boids.near(world, at, 3.0), &(Map.get(&1, :group) == :guards))

    state =
      cond do
        x >= goal -> :done
        caught -> :caught
        true -> :sneaking
      end

    if state != :sneaking, do: :boids.set_time_scale(world, 0.0)
    %{game | state: state, time: t - game.start}

  _tick, game ->
    game
end

# B after the end: the next field after the far side, or the same field
# again. The fox goes back to the start, with the grass of the field.
next = fn
  %{world: world, keys: keys, time: t}, %{state: state, field: n} = game when state != :sneaking ->
    if :b in keys do
      new = if state == :done, do: rem(n, tuple_size(fields)) + 1, else: n
      for b <- :boids.snapshot(world), Map.get(b, :id) != :fox, do: :boids.remove(world, Map.get(b, :id))
      for b <- herd.(new, t), do: {:ok, _} = :boids.add(world, b)
      :boids.update(world, :fox, Map.take(fox.(elem(fields, new - 1).grass), [:pos, :vel, :state, :data]))
      :boids.set_time_scale(world, 1.0)
      new_try.(new, t)
    else
      game
    end

  _tick, game ->
    game
end

# The message for the page.
message = fn
  :sneaking, true, _game ->
    "The alarm rings: the guards come to the place of the fear. Hide in the grass, or go fast."

  :sneaking, false, game ->
    "Field #{game.field} of 3. Reach the far side. #{game.limit} afraid deer at one time ring the alarm."

  :caught, _, _game ->
    "A guard caught the fox. Walk slowly near the deer. Press B to try again."

  :done, _, game ->
    rating =
      cond do
        game.most == 0 -> "Silent"
        game.alarms == 0 -> "Careful"
        true -> "Seen"
      end

    "The fox crossed field #{game.field} in #{Float.round(game.time, 1)} seconds: #{rating}. Press B for the next field."
end

# The readings for the page, and a new message only when the state changes.
view = fn _tick, %{state: state, ringing: ringing} = game ->
  game =
    if {state, ringing} == game.shown,
      do: game,
      else: Map.merge(game, %{shown: {state, ringing}, message: message.(state, ringing, game)})

  Map.put(game, :readings, [
    {"Field", game.field},
    {"Time", Float.round(game.time, 1)},
    {"Afraid", game.afraid},
    {"Most afraid", game.most}
  ])
end

%{
  box: {160, 90},
  ground: :grass,
  kinds: [
    %{name: :calm, shape: :deer, color: :fur, size: 1.6},
    %{name: :alert, shape: :deer, color: :gold, size: 1.7},
    %{name: :afraid, shape: :deer, color: :plum, size: 1.7},
    %{name: :fox, shape: :fox, color: :warm, size: 2.2},
    %{name: :guards, shape: :dog, color: :ink, size: 2.3}
  ],
  boids: [fox.(elem(fields, 0).grass) | herd.(1, 0.0)],
  keys: %{a: "Run", b: "Next"},
  game: new_try.(1, 0.0),
  step: [count, finish, next, view]
}
