# Hive Guard, a fork. Waves of beetles walk along a path to your hive.
# Place guard bees with your nectar: point at the field, then press A
# for a scout or B for a soldier. Each bee guards its post, chases the
# beetles that it sees, and stings them. Change a rule or a weight, then
# press Run.

# The path of the beetles, from the left side to the hive.
path = [{0, 72}, {40, 72}, {40, 22}, {85, 22}, {85, 70}, {125, 70}, {125, 40}, {150, 40}]
{hx, hy} = hive = {152, 40}

# The kinds of guard bees: the cost in nectar, the distance that a bee
# sees, its speed, the health that a sting takes, the seconds of rest
# after a sting, and the distance from its post that it goes at most.
guards = %{
  scouts: %{cost: 25, range: 12, speed: 16, damage: 1, rest: 0.5, leash: 16},
  soldiers: %{cost: 50, range: 20, speed: 9, damage: 3, rest: 1.4, leash: 24}
}

# A beetle follows the path with its swarm. A large beetle has more
# health, and is slower. The bees see its kind and its health.
beetle = fn kind, health ->
  speed = if kind == :large, do: 5.0, else: 8.5

  %{
    kind: kind,
    group: :beetles,
    pos: {1 + :rand.uniform() * 2, 69 + :rand.uniform() * 6},
    vel: {speed, 0.0},
    perception: 6,
    max_speed: speed,
    min_speed: 1.0,
    max_force: 20,
    rules: [
      {:follow, 2.0, %{path: path, ahead: 4, predict: 0.5}},
      {:separation, 1.2, %{radius: 2, groups: [:beetles]}},
      {:alignment, 0.4, %{groups: [:beetles]}},
      {:cohesion, 0.2, %{groups: [:beetles]}}
    ],
    data: %{kind: kind, health: health}
  }
end

# The beetles of a wave, in the order that they come. The waves get
# larger, and from the wave 2 they have large beetles at the end.
wave = fn n ->
  List.duplicate({:beetles, 2 + div(n - 1, 3)}, min(4 + 2 * n, 24)) ++
    List.duplicate({:large, 8 + 2 * n}, if(n >= 2, do: min(div(n, 2), 8), else: 0))
end

# A guard bee at its post hovers around it. A bee that hunts pursues
# the beetles that it sees.
home = fn post ->
  [
    {:arrive, 2.0, %{target: post, slow_radius: 6}},
    {:wander, 0.6, %{jitter: 3.0}},
    {:separation, 1.0, %{radius: 3, groups: [:guards]}}
  ]
end

hunt = [
  {:pursue, 3.0, %{target: {:group, :beetles}, max_time: 0.5}},
  {:separation, 0.8, %{radius: 2.5, groups: [:guards]}}
]

# Decide: a bee that does not rest stings the beetle that it touches,
# then rests. The sting goes into the data of the bee, and the game
# gives it to the beetle (the step stings). Then the bee hunts, or it
# goes back to its post: when it rests, when it is far from its post, or
# when it sees no beetle.
touch = fn
  %{dist: d, data: %{kind: :large}} -> d <= 2.6
  %{dist: d} -> d <= 1.8
end

guard = fn %{neighbors: near, dt: dt}, %{pos: pos, data: data, state: state} = boid ->
  %{rest: pause, leash: leash} = guards[data.kind]
  beetles = for %{group: :beetles} = b <- near, do: b
  rest = max(state.rest - dt, 0.0)

  {rest, data} =
    case beetles do
      [%{id: id} = b | _] when rest == 0.0 ->
        if touch.(b), do: {pause, %{data | stings: data.stings + 1, target: id}}, else: {rest, data}

      _ ->
        {rest, data}
    end

  mode = if rest > 0 or :boids_vec.dist(pos, state.post) > leash or beetles == [], do: :home, else: :hunt
  boid = %{boid | data: data, state: %{state | rest: rest, mode: mode}}

  cond do
    mode == state.mode -> boid
    mode == :home -> :boids_boid.update(boid, %{rules: home.(state.post)})
    true -> :boids_boid.update(boid, %{rules: hunt})
  end
end

bee = fn kind, post ->
  %{range: range, speed: speed} = guards[kind]

  %{
    kind: kind,
    group: :guards,
    pos: post,
    perception: range,
    max_speed: speed,
    max_force: 40,
    rules: home.(post),
    data: %{kind: kind, stings: 0, target: :none},
    state: %{post: post, rest: 0.0, mode: :home},
    decide: guard
  }
end

# The zones of the field for the page: the path, the hive, and a small
# mark at the post of each bee.
zones = fn posts ->
  for(
    {{x1, y1}, {x2, y2}} <- Enum.zip(Enum.drop(path, -1), tl(path)),
    do: {min(x1, x2) - 3, min(y1, y2) - 3, max(x1, x2) + 3, max(y1, y2) + 3, :fur}
  ) ++
    [{hx - 6, hy - 8, min(hx + 6, 160), hy + 8, :gold, "Hive"}] ++
    for {kind, {x, y}} <- posts, do: {x - 1.5, y - 1.5, x + 1.5, y + 1.5, if(kind == :scouts, do: :cool, else: :warm)}
end

# The hive sends a free scout to the first bend of the path: it flies
# from the hive to its post.
first = [{:scouts, {44.0, 66.0}}]

# The steps of the game, at each tick.
# Look: the boids, for the other steps.
look = fn %{world: world}, game -> Map.put(game, :boids, :boids.snapshot(world)) end

# Place: A puts a scout at the pointer, and B a soldier, for their
# nectar. A post is in the field and not on the hive, 12 bees at most.
place = fn %{world: world, keys: keys, pointer: pointer}, game ->
  pressed = for key <- [:a, :b], key in keys and key not in game.last, do: %{a: :scouts, b: :soldiers}[key]

  game =
    case {pressed, pointer} do
      {[kind | _], {x, y}} when game.phase != :over and x >= 0 and x <= 160 and y >= 0 and y <= 90 ->
        cost = guards[kind].cost

        if game.nectar >= cost and length(game.posts) < 12 and not (abs(x - hx) < 7 and abs(y - hy) < 9) do
          {:ok, _} = :boids.add(world, bee.(kind, {x, y}))
          posts = game.posts ++ [{kind, {x, y}}]
          %{game | nectar: game.nectar - cost, posts: posts, zones: zones.(posts)}
        else
          game
        end

      _ ->
        game
    end

  %{game | last: keys}
end

# Stings: the game gives each new sting of a bee to its beetle. The
# beetle loses health, and goes at 0. A killed beetle gives nectar.
stings = fn %{world: world}, game ->
  new =
    for %{id: id, group: :guards, data: %{kind: kind, stings: n, target: target}} <- game.boids,
        n > Map.get(game.stung, id, 0),
        do: {id, n, target, kind}

  Enum.reduce(new, game, fn {id, n, target, kind}, game ->
    damage = guards[kind].damage
    game = %{game | stung: Map.put(game.stung, id, n)}

    case :boids.lookup(world, target) do
      {:ok, %{data: %{health: health} = data}} when health > damage ->
        :boids.update(world, target, %{data: %{data | health: health - damage}})
        game

      {:ok, %{data: %{kind: beetle}}} ->
        :boids.remove(world, target)
        %{game | nectar: game.nectar + %{beetles: 4, large: 12}[beetle], kills: game.kills + 1}

      :error ->
        game
    end
  end)
end

# The hive: a beetle at the hive takes one life of the hive, and goes.
# With no life, the game is over, and the beetles of the field go.
at_hive = fn
  %{world: world}, %{phase: phase} = game when phase != :over ->
    inside = for %{id: id, group: :beetles} <- :boids.near(world, hive, 5), do: id
    for id <- inside, do: :boids.remove(world, id)

    case game.lives - length(inside) do
      left when left <= 0 ->
        for %{id: id, group: :beetles} <- game.boids, do: :boids.remove(world, id)
        %{game | lives: 0, phase: :over, queue: []}

      left ->
        %{game | lives: left}
    end

  _tick, game ->
    game
end

# Waves: the next wave comes after a countdown of 8 seconds. Its
# beetles come one at a time, each 0.7 seconds. When no beetle of the
# wave is left, the hive stopped it: that gives nectar.
waves = fn
  %{dt: dt}, %{phase: :building, countdown: count, wave: n} = game ->
    if count - dt <= 0,
      do: %{game | phase: :wave, wave: n + 1, queue: wave.(n + 1), since: 0.7},
      else: %{game | countdown: count - dt}

  %{world: world, dt: dt}, %{phase: :wave, since: since, wave: n} = game ->
    case {game.queue, since + dt >= 0.7, for(%{group: :beetles} = b <- game.boids, do: b)} do
      {[{kind, health} | rest], true, _} ->
        {:ok, _} = :boids.add(world, beetle.(kind, health))
        %{game | queue: rest, since: since + dt - 0.7}

      {[], _, []} ->
        %{game | phase: :building, countdown: 8.0, done: n, nectar: game.nectar + 15 + 5 * n}

      _ ->
        %{game | since: since + dt}
    end

  _tick, game ->
    game
end

# The end: the readings, the message, and the pointer for the page.
finish = fn %{pointer: pointer}, %{wave: n, done: done} = game ->
  message =
    case game.phase do
      :building ->
        "The next wave comes in #{ceil(game.countdown)} seconds. Point at the field, then A for a scout (25) or B for a soldier (50)."

      :wave ->
        "Wave #{n}: the beetles come."

      :over ->
        "The hive fell. It stopped #{done} waves."
    end

  game
  |> Map.delete(:boids)
  |> Map.merge(%{
    message: message,
    marks: for({x, y} <- [pointer], do: {x, y, :gold, 0.8}),
    readings: [
      {"Wave", n},
      {"Hive", game.lives},
      {"Nectar", game.nectar},
      {"Beetles", Enum.count(game.boids, &(&1.group == :beetles)) + length(game.queue)},
      {"Waves survived", done}
    ]
  })
end

%{
  box: {160, 90},
  ground: :grass,
  paths: [path],
  kinds: [
    %{name: :beetles, shape: :beetle, color: :ink, size: 1.3},
    %{name: :large, shape: :beetle, color: :plum, size: 2.1},
    %{name: :scouts, shape: :bee, color: :gold, size: 1.4},
    %{name: :soldiers, shape: :bee, color: :warm, size: 1.9}
  ],
  boids: for({kind, post} <- first, do: %{bee.(kind, post) | pos: {146.0, 40.0}}),
  keys: %{a: "Scout", b: "Soldier"},
  game: %{
    phase: :building,
    countdown: 8.0,
    wave: 0,
    done: 0,
    lives: 10,
    nectar: 80,
    queue: [],
    since: 0.0,
    kills: 0,
    stung: %{},
    last: [],
    posts: first,
    zones: zones.(first)
  },
  step: [look, place, stings, at_hive, waves, finish]
}
