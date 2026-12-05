# Tag Yard, a fork. A game of tag in a school yard. One child is "it",
# and the other children run from it. When "it" touches a child, that
# child is it. You are one of the children: run with the arrows, and
# hold A to sprint while you have stamina. In Classic, the child that is
# it at the bell loses. In Freeze, three children are it: a child that
# they touch is frozen, and a free child frees it with a touch. B starts
# a round in the other mode. Change a rule or a weight, then press Run.

mode = :classic
rounds = %{classic: 90, freeze: 60}
yard = {{4, 4}, {156, 86}}
trees = [{38, 62, 5}, {80, 22, 6}, {118, 64, 5}, {58, 32, 4}, {132, 26, 4}]
names = ~w(Ana Ben Cleo Dev Eli Fay Gus Hana Ivo Juno Kit Lea Milo Nia)
touch = 2.6

# The rules that are funs. The neighbors come the nearest first. A
# runner flees the nearest "it" inside its distance of fear: a tired
# "it" is slow, so the runners come nearer to it (7, else 16). "It"
# chases the nearest runner that it can tag. In Freeze, a runner goes to
# a frozen friend when no "it" is near. (In a fork, Map.get costs less
# than map.key or a map pattern: the funs that run for each neighbor use
# it.)
role_of = fn n -> Map.get(Map.get(n, :data), :role) end
fear = fn d -> if Map.get(d, :tired), do: 7.0, else: 16.0 end

danger = fn n ->
  d = Map.get(n, :data)
  Map.get(d, :role) == :it and Map.get(n, :dist) <= fear.(d)
end

target = fn n ->
  d = Map.get(n, :data)
  Map.get(d, :role) == :runner and not Map.get(d, :immune)
end

chase = fn b, near, _seen ->
  case Enum.find(near, target) do
    nil -> {0.0, 0.0}
    n -> :boids_steer.pursue(b, Map.get(n, :pos), Map.get(n, :vel), 1.0)
  end
end

escape = fn b, near, _seen ->
  case Enum.find(near, fn n -> Map.get(n, :dist) > 16 or danger.(n) end) do
    nil ->
      {0.0, 0.0}

    n ->
      if Map.get(n, :dist) <= 16, do: :boids_steer.evade(b, Map.get(n, :pos), Map.get(n, :vel), 1.0), else: {0.0, 0.0}
  end
end

help = fn b, near, _seen ->
  roles = for n <- near, Map.get(n, :dist) <= 16, do: role_of.(n)

  case :it in roles or Enum.find(near, fn n -> role_of.(n) == :frozen end) do
    %{pos: pos} -> :boids_steer.seek(b, pos)
    _ -> {0.0, 0.0}
  end
end

# You: your force is a rule of your own, a fun that reads the keys.
legs = fn %{vel: vel, max_speed: speed}, _near, %{keys: keys} ->
  axis = fn plus, minus -> if(plus in keys, do: 1.0, else: 0.0) - if(minus in keys, do: 1.0, else: 0.0) end
  want = :boids_vec.scale(:boids_vec.normalize({axis.(:right, :left), axis.(:up, :down)}), speed)
  :boids_vec.scale(:boids_vec.sub(want, vel), 6.0)
end

# The rules and the speed of a child for its role. In Classic, "it"
# gets slower while it stays it: from 11 to 8 in 20 seconds.
look = fn
  :frozen, _s ->
    {[], 0.0}

  _role, %{person: true, running: run} ->
    {[{legs, 1.0}, {:avoid, 2.0, %{lookahead: 0.6}}], if(run, do: 12.5, else: 8.5)}

  :it, %{mode: m, it_time: t} ->
    tired = if m == :classic, do: min(floor(t) / 20, 1.0), else: 0.0

    {[
       {:contain, 2.0, %{bounds: yard, margin: 5}},
       {:avoid, 3.0, %{lookahead: 1.0}},
       {chase, 2.5},
       {:wander, 0.4}
     ], 11.0 - 3.0 * tired}

  :runner, %{mode: m} ->
    {[
       {:contain, 3.0, %{bounds: yard, margin: 6}},
       {:avoid, 3.0, %{lookahead: 1.0}},
       {escape, 2.0},
       {:separation, 1.2, %{radius: 3}}
     ] ++
       if(m == :freeze, do: [{help, 0.8}], else: []) ++
       [{:wander, 0.6}, {:cruise, 0.2, %{speed: 3.0}}], 9.0}
end

kind = fn
  true, :runner, _ -> :you
  true, :it, _ -> :you_it
  true, :frozen, _ -> :you_frozen
  _, :it, true -> :tired
  _, :it, _ -> :it
  _, :frozen, _ -> :frozen
  _, :runner, _ -> :runners
end

# Decide: a tag goes from child to child in the data that the neighbors
# see. "It" that touches a runner puts the id of the runner in its data
# (tag) for 0.5 second, and in Classic it is then a runner that cannot
# be tagged back for 3 seconds. The runner reads it and is it (or
# frozen, in Freeze). In Freeze, a free runner that touches a frozen
# child puts its id in free, and the frozen child is free again. (Small
# funs cost less than a large fun in a fork: each call in a fun costs
# more when the fun has more variables.)
says = fn key, close, id -> Enum.any?(close, fn n -> Map.get(Map.get(n, :data), key) == id end) end
touched = fn test, close -> Enum.find(close, fn n -> Map.get(n, :dist) <= touch and test.(n) end) end

turn = fn
  [], s, _id ->
    s

  close, s, id ->
    case {Map.get(s, :role), Map.get(s, :mode)} do
      {:runner, m} ->
        cond do
          Map.get(s, :immune) <= 0 and says.(:tag, close, id) ->
            if m == :classic, do: %{s | role: :it, immune: 0.0}, else: %{s | role: :frozen}

          m == :freeze ->
            case touched.(fn n -> role_of.(n) == :frozen end, close) do
              nil -> s
              f -> %{s | free: {Map.get(f, :id), 0.5}}
            end

          true ->
            s
        end

      {:frozen, _} ->
        if says.(:free, close, id), do: %{s | role: :runner, immune: 2.0}, else: s

      {:it, m} ->
        case elem(Map.get(s, :tag), 1) <= 0 and touched.(target, close) do
          %{id: r} when m == :classic -> %{s | role: :runner, immune: 3.0, tag: {r, 0.5}}
          %{id: r} -> %{s | tag: {r, 0.5}}
          _ -> s
        end
    end
end

# You sprint when you hold A and an arrow. The times go down, and the
# stamina goes down in a sprint and comes back after it.
sprints = fn s, keys ->
  Map.get(s, :person) and Map.get(s, :role) != :frozen and :a in keys and
    Enum.any?([:left, :right, :up, :down], &(&1 in keys))
end

clock = fn s, dt, sprint ->
  stamina =
    if sprint,
      do: max(Map.get(s, :stamina) - 30 * dt, 0.0),
      else: min(Map.get(s, :stamina) + 12 * dt, 100.0)

  less = fn {to, left} -> {to, left - dt} end

  %{
    s
    | immune: Map.get(s, :immune) - dt,
      tag: less.(Map.get(s, :tag)),
      free: less.(Map.get(s, :free)),
      stamina: stamina,
      running: sprint and stamina > 0,
      it_time: if(Map.get(s, :role) == :it, do: Map.get(s, :it_time) + dt, else: 0.0)
  }
end

# A change of the role, of the speed of "it" (each second) or of a
# sprint changes the rules.
rules = fn b, s ->
  new_look = {Map.get(s, :role), floor(Map.get(s, :it_time)), Map.get(s, :running)}

  if Map.get(s, :look) == new_look do
    %{b | state: s}
  else
    {r, speed} = look.(Map.get(s, :role), s)
    :boids_boid.update(%{b | state: %{s | look: new_look}}, %{rules: r, max_speed: speed})
  end
end

# The data that the page and the other children see.
shown = fn
  {to, left} when left > 0 -> to
  _ -> :none
end

data = fn d, s ->
  role = Map.get(s, :role)
  person = Map.get(s, :person)
  tired = not person and role == :it and Map.get(s, :mode) == :classic and Map.get(s, :it_time) > 10

  %{
    d
    | kind: kind.(person, role, tired),
      role: role,
      immune: Map.get(s, :immune) > 0,
      tired: tired,
      tag: shown.(Map.get(s, :tag)),
      free: shown.(Map.get(s, :free)),
      stamina: round(Map.get(s, :stamina))
  }
end

# The role is in the data: a step of the game can change it.
child = fn seen, b ->
  s0 = Map.put(Map.get(b, :state), :role, role_of.(b))
  close = Enum.take_while(Map.get(seen, :neighbors), fn n -> Map.get(n, :dist) <= 5.0 end)
  s1 = turn.(close, s0, Map.get(b, :id))
  b1 = rules.(b, clock.(s1, Map.get(seen, :dt), sprints.(s1, Map.get(seen, :keys))))
  %{b1 | data: data.(Map.get(b, :data), Map.get(b1, :state))}
end

kid = fn name, pos, role, person, m ->
  s = %{
    mode: m,
    person: person,
    immune: 0.0,
    it_time: 0.0,
    tag: {:none, 0.0},
    free: {:none, 0.0},
    stamina: 100.0,
    running: false,
    look: {role, 0, false}
  }

  {r, speed} = look.(role, s)

  boid = %{
    group: :children,
    pos: pos,
    vel: :boids_vec.scale(:boids_vec.random_unit(2), 2.0),
    perception: 22,
    max_force: if(person, do: 70, else: 30),
    max_speed: speed,
    rules: r,
    data: %{
      kind: kind.(person, role, false),
      role: role,
      immune: false,
      tired: false,
      name: name,
      tag: :none,
      free: :none,
      stamina: 100
    },
    state: s,
    decide: child
  }

  # You stay in the yard.
  if person,
    do:
      Map.put(boid, :act, fn %{pos: {x, y}} = me -> %{me | pos: {min(max(x, 1.0), 159.0), min(max(y, 1.0), 89.0)}} end),
    else: boid
end

# A round: the children at random places in the yard, away from the
# trees and from you, and "it" (three of them in Freeze).
place = fn place ->
  pos = {12 + :rand.uniform() * 136, 10 + :rand.uniform() * 70}

  if :boids_vec.dist(pos, {80.0, 45.0}) < 14 or
       Enum.any?(trees, fn {x, y, r} -> :boids_vec.dist(pos, {x, y}) < r + 4 end),
     do: place.(place),
     else: pos
end

kids = fn m ->
  its = names |> Enum.shuffle() |> Enum.take(if(m == :classic, do: 1, else: 3))

  [
    kid.("You", {80.0, 45.0}, :runner, true, m)
    | for(n <- names, do: kid.(n, place.(place), if(n in its, do: :it, else: :runner), false, m))
  ]
end

round = fn m, t ->
  %{
    mode: m,
    phase: :playing,
    start: t,
    duration: rounds[m],
    left: rounds[m],
    tags: 0,
    rescues: 0,
    free: 0.0,
    last: "",
    roles: %{},
    no_it: 0.0,
    text: "",
    pressed: false
  }
end

crowns = for {x, y, r} <- trees, do: {x, y, :leaf, r}

# The steps of the game, at each tick.
# See: the children, and the role of each child by its name.
name_role = fn k ->
  d = Map.get(k, :data)
  {Map.get(d, :name), Map.get(d, :role)}
end

see = fn %{world: w}, game ->
  kids_now = :boids.snapshot(w)
  Map.merge(game, %{kids: kids_now, now: Map.new(kids_now, name_role)})
end

# Tags: a child that is it (or frozen) now, and a runner before, was
# tagged; a frozen child that is a runner now was freed. The game reads
# who did it in the data of the children, and counts your tags and your
# rescues.
tags = fn
  _tick, %{now: now, roles: now} = game ->
    game

  _tick, %{kids: kids_now, now: now, roles: roles, mode: m} = game ->
    who = fn key, name ->
      %{id: id} = Enum.find(kids_now, &(&1.data.name == name))
      Enum.find_value(kids_now, :none, fn %{data: d} -> if d[key] == id, do: d.name end)
    end

    events =
      for {n, new} <- now, old <- [Map.get(roles, n, new)], old != new, old != :it do
        if old == :runner, do: {:tag, who.(:tag, n), n}, else: {:free, who.(:free, n), n}
      end

    done = for {_, by, _} = e <- events, by != :none, do: e

    last =
      case done do
        [] -> game.last
        [{:tag, by, to} | _] when m == :classic -> "#{by} tagged #{to}."
        [{:tag, by, to} | _] -> "#{by} froze #{to}."
        [{:free, by, to} | _] -> "#{by} freed #{to}."
      end

    %{
      game
      | roles: now,
        tags: game.tags + Enum.count(done, &match?({:tag, "You", _}, &1)),
        rescues: game.rescues + Enum.count(done, &match?({:free, "You", _}, &1)),
        last: last
    }
end

# Score: your time as a free child. In Classic, when no child is it for
# one second (a tag that found no runner), a child becomes it.
score = fn
  %{world: w, dt: dt}, %{phase: :playing, now: now, mode: m} = game ->
    no_it = if m == :classic and :it not in Map.values(now), do: game.no_it + dt, else: 0.0

    if no_it >= 1.0 do
      %{id: id, data: d} = game.kids |> Enum.reject(&(&1.data.name == "You")) |> Enum.random()
      :boids.update(w, id, %{data: %{d | role: :it}})
    end

    %{
      game
      | free: game.free + if(now["You"] == :runner, do: dt, else: 0.0),
        no_it: if(no_it >= 1.0, do: 0.0, else: no_it)
    }

  _tick, game ->
    game
end

# The bell, and the end: in Classic, you win when you are not it at the
# bell. In Freeze, "it" wins when all the children are frozen, and the
# runners win at the bell.
bell = fn
  %{world: w, time: t}, %{phase: :playing, now: now, mode: m} = game ->
    roles = Map.values(now)
    frozen = Enum.count(roles, &(&1 == :frozen))
    its = Enum.count(roles, &(&1 == :it))
    left = max(0, game.duration - floor(t - game.start))

    text =
      cond do
        m == :freeze and frozen > 0 and frozen + its == length(roles) -> "It froze all the children."
        left > 0 -> nil
        m == :freeze -> "The bell rang before it froze all the children. The runners win."
        now["You"] == :it -> "The bell rang, and you are it. You lose."
        true -> "The bell rang, and you are not it. You win!"
      end

    if text do
      :boids.set_time_scale(w, 0.0)
      %{game | left: left, phase: :over, text: text}
    else
      %{game | left: left}
    end

  _tick, game ->
    game
end

# The readings, and the marks for the page: the crowns of the trees, and
# a ring under you and under "it".
ring = fn k ->
  {x, y} = Map.get(k, :pos)

  case name_role.(k) do
    {"You", _} -> [{x, y, :gold, 3.0}]
    {_, :it} -> [{x, y, :warm, 3.0}]
    _ -> []
  end
end

message = fn
  :over, _you, game -> game.text <> " Press B for a round of the other mode."
  _, :it, game -> "You are it! Touch another child. " <> game.last
  _, :frozen, game -> "You are frozen: a free child can free you. " <> game.last
  _, :runner, game -> "Run from it. " <> game.last
end

readings = fn game, now ->
  its = for {n, :it} <- now, do: n

  [
    {"Mode", if(game.mode == :classic, do: "Classic", else: "Freeze")},
    {"It now", if(its == [], do: "nobody", else: :erlang.iolist_to_binary(Enum.intersperse(its, " and ")))},
    {"Bell in", "#{game.left} s"},
    {"Your time free", "#{floor(game.free)} s"},
    {"Your score", if(game.mode == :classic, do: "#{game.tags} tags", else: "#{game.rescues} rescues")},
    {"Frozen", Enum.count(Map.values(now), &(&1 == :frozen))}
  ]
end

show = fn _tick, %{now: now} = game ->
  game
  |> Map.drop([:kids, :now])
  |> Map.merge(%{
    message: message.(game.phase, now["You"], game),
    marks: crowns ++ Enum.flat_map(game.kids, ring),
    readings: readings.(game, now)
  })
end

# B: a new round in the other mode.
again = fn %{world: w, keys: keys, time: t}, %{mode: m, pressed: pressed} = game ->
  down = :b in keys

  if down and not pressed do
    m1 = if m == :classic, do: :freeze, else: :classic
    for %{id: id} <- :boids.snapshot(w), do: :boids.remove(w, id)
    for k <- kids.(m1), do: {:ok, _} = :boids.add(w, k)
    :boids.set_time_scale(w, 1.0)
    %{round.(m1, t) | pressed: true}
  else
    %{game | pressed: down}
  end
end

%{
  box: {160, 90},
  ground: :sand,
  obstacles: trees,
  kinds: [
    %{name: :runners, shape: :child, color: :cool, size: 2.4},
    %{name: :it, shape: :child, color: :warm, size: 2.6},
    %{name: :tired, shape: :child, color: :plum, size: 2.6},
    %{name: :frozen, shape: :child, color: :rock, size: 2.4},
    %{name: :you, shape: :child, color: :gold, size: 2.8},
    %{name: :you_it, shape: :child, color: :warm, size: 2.8},
    %{name: :you_frozen, shape: :child, color: :rock, size: 2.8}
  ],
  boids: kids.(mode),
  keys: %{a: "Sprint", b: "Other mode"},
  game: round.(mode, 0.0),
  step: [see, tags, score, bell, show, again]
}
