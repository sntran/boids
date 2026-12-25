# A boid

A boid is a process that senses, decides and acts at each step. This
page tells how a module of yours with the behavior `gen_boid` makes a
boid, which rules a boid has and in which order they act, how a
function of yours is a rule, how a process with another behavior is a
boid, and what happens when a boid stops. The table of the rules is in
the [README](../README.md#the-rules).

## A boid with a behavior

`gen_boid` is the behavior of a boid. At each step, a boid does three
things: it senses (it finds its neighbors), it decides (it calculates
the force of its rules), and it acts (it moves). The library does these
three things. Your module can add to each of them with a callback, and
it answers messages.

```erlang
-module(hawk).
-behavior(gen_boid).
-export([init/1, handle_sense/2, handle_decide/2, handle_act/1, handle_call/3]).

%% The boid starts: its options. The key state is for this module.
init(Pos) ->
    {ok, #{pos => Pos, group => hawks, perception => 25, rules => [{wander, 1.0}], state => #{energy => 10.0}}}.

%% After the library found the neighbors: add what this boid perceives.
handle_sense(Seen = #{neighbors := Neighbors}, Boid) ->
    {ok, Seen#{prey => [N || N = #{group := birds} <- Neighbors]}, Boid}.

%% Before the forces: the rules for this step.
handle_decide(#{prey := [_ | _]}, Boid = #{state := #{energy := Energy}}) when Energy > 2 ->
    {ok, boids_boid:update(Boid, #{rules => [{pursue, 1.0, #{target => {group, birds}}}]})};
handle_decide(_Seen, Boid) ->
    {ok, boids_boid:update(Boid, #{rules => [{wander, 1.0}]})}.

%% After the movement: the effects.
handle_act(Boid = #{vel := Vel, state := State = #{energy := Energy}}) ->
    {ok, Boid#{state := State#{energy := Energy - 0.01 * boids_vec:norm(Vel)}}}.

handle_call(energy, _From, Boid = #{state := #{energy := Energy}}) ->
    {reply, Energy, Boid}.
```

```erlang
{ok, Hawk} = gen_boid:start(World, hawk, {50, 50}),
10.0 = gen_boid:call(Hawk, energy).
```

The same in Elixir:

```elixir
defmodule Hawk do
  @behaviour :gen_boid

  def init(pos) do
    {:ok, %{pos: pos, group: :hawks, perception: 25, rules: [wander: 1.0], state: %{energy: 10.0}}}
  end

  def handle_sense(%{neighbors: neighbors} = seen, boid) do
    {:ok, Map.put(seen, :prey, Enum.filter(neighbors, &(&1.group == :birds))), boid}
  end

  def handle_decide(%{prey: [_ | _]}, %{state: %{energy: energy}} = boid) when energy > 2 do
    {:ok, :boids_boid.update(boid, %{rules: [{:pursue, 1.0, %{target: {:group, :birds}}}]})}
  end

  def handle_decide(_seen, boid), do: {:ok, :boids_boid.update(boid, %{rules: [wander: 1.0]})}

  def handle_act(%{vel: vel, state: %{energy: energy} = state} = boid) do
    {:ok, %{boid | state: %{state | energy: energy - 0.01 * :boids_vec.norm(vel)}}}
  end

  def handle_call(:energy, _from, %{state: %{energy: energy}} = boid), do: {:reply, energy, boid}
end

{:ok, hawk} = :gen_boid.start(world, Hawk, {50, 50})
10.0 = :gen_boid.call(hawk, :energy)
```

| Callback | When it runs |
|---|---|
| `init(Args)` | The boid starts. It gives the options of the boid. Only this callback is necessary. |
| `handle_sense(Seen, Boid)` | At each step, after the library found what the boid perceives. It can add to `Seen`, or change it. |
| `handle_decide(Seen, Boid)` | At each step, before the forces of the rules. It can change the rules. |
| `handle_act(Boid)` | At each step, after the movement. |
| `handle_call(Request, From, Boid)` | `gen_boid:call/2` sent a request. |
| `handle_cast(Request, Boid)` | `gen_boid:cast/2` sent a request. |
| `handle_info(Info, Boid)` | Another message came. |
| `terminate(Reason, Boid)` | The process stops. |

- **The boid is the state.** Each callback gets the boid, and gives the
  boid. The boid is a map: `maps:get(pos, Boid)` is its position. The
  key `state` is for your module, and only the boid sees it. The key
  `data` is what the neighbors see.
- `Seen` is a map with what the boid perceives in this step:
  `neighbors` (the nearest first), `obstacles` (those that the boid can
  reach, see [The world](world.md#the-world)), `grids` (the grids that
  the boid uses, see [The walls of a world](walls.md)), `bounds`, `wrap`
  and `dt`. The rules get it
  too, so a rule of yours reads the keys that `handle_sense/2` added.
- Change the rules and the other options of the boid with the functions
  of `boids_boid` (`update/2`, `add_rule/2`, `delete_rule/2`), which
  check the new values.
- A module with only `init/1` is a boid that follows its rules. A boid
  of `boids:add/2` and `boids:populate/3` is a `gen_boid` with no module
  of yours.
- `gen_boid:start/3` starts a boid below the supervisor of its world.
  `gen_boid:start_link/3` and `gen_boid:child_spec/1` are for a
  supervisor of yours (see [A boid that stops](#a-boid-that-stops)).
- Two kinds of boid that share a part, for example a hawk and a wolf
  that get hungry, call the same module of yours from their callbacks.

## The rules of a boid

Each rule has a weight. A boid has two or three dimensions, a maximum
speed, a maximum force, a distance and an angle that it sees, and a
group. The walls of its grid hide the boids behind them, and the
terrains of its grid change its sight and its movement (see
[The sight](walls.md#the-sight) and
[The terrains](walls.md#the-terrains)). A target is a point, a boid, or the
nearest boid of a group. The module `boids_boid` has all the options.

The option `rules` is a list. Each rule is `{Name, Weight}` or `{Name,
Weight, Options}`:

```erlang
Birds = [
    {avoid, 4.0},
    {evade, 3.0, #{target => {group, hawks}, radius => 12}},
    {separation, 1.5, #{radius => 3}},
    {alignment, 1.0},
    {cohesion, 1.0}
],
{ok, _} = boids:populate(World, 70, #{group => birds, rules => Birds, combine => priority}),

Hawk = [{avoid, 4.0}, {pursue, 1.0, #{target => {group, birds}}}, {wander, 0.5}],
{ok, HawkId} = boids:add(World, #{pos => {50, 50}, group => hawks, rules => Hawk, perception => 25}),

ok = boids:set_obstacle(World, rock, {30, 30}, 5).
```

- `boids:update/3` changes the rules and the other options of a boid:
  `boids:update(World, HawkId, #{rules => [{arrive, 1.0, #{target =>
  {10, 10}}}]})`.
- `boids:add_rule/3` adds one rule to a boid, and `boids:delete_rule/3`
  removes one. `boids:which_rules/2` gives the names of its rules.
- A boid can have a rule two times, with a name for each one:
  `{{seek, home}, 1.0, #{target => {0, 0}}}` and `{{seek, food}, 2.0,
  #{target => {40, 10}}}`. `boids:delete_rule(World, Id, {seek, food})`
  removes the second one.
- `separation` sees all the groups. `alignment` and `cohesion` see only
  the group of the boid. The option `groups` of a rule changes this.
- With `oncoming => false`, these three rules do not see a neighbor
  that comes from the front (see
  [Two streams in a narrow way](streams.md#two-streams-in-a-narrow-way)).

### The order of the rules

The rules of a boid are a list, and the list has an order.

- With `combine => sum` (the default), the order has no effect on the
  force. The force is the sum of the forces of all the rules, each
  multiplied by its weight, with the length `max_force` at most.
- With `combine => priority`, the order is the priority. Each rule, in
  the order of the list, takes a part of `max_force`, and the last rules
  get what stays. Put `avoid` first there.
- The order is also the order of `boids:which_rules/2`, and
  `boids:delete_rule/3` removes the first rule with a name.

`boids_boid:forces/3` gives the force of each rule, before the forces
become one force. Use it to see what each rule does, and to adjust the
weights:

```erlang
{ok, Boid} = boids:boid(World, Id),
Neighbors = boids:sense(boids:space(World), Boid),
{Forces, _} = boids_boid:forces(Boid, Neighbors, #{dt => 0.05}),
[{separation, _}, {alignment, _}, {cohesion, _}] = Forces.
```

## The body of a boid

A boid is a point. The option `body` makes it a circle around its
position, or a sphere in three dimensions:

```erlang
{ok, World} = boids:start_world(#{defaults => #{tick => manual}}),
%% An ox has more room than a hare, with the same rules.
Rules = [{separation, 1.5, #{radius => 1.0}}, {cohesion, 1.0}],
{ok, ox} = boids:add(World, #{id => ox, pos => {4.0, 0.0}, rules => Rules, body => #{radius => 1.0, opacity => 1.0}}),
{ok, hare} = boids:add(World, #{id => hare, pos => {8.0, 0.0}, rules => Rules, body => #{radius => 0.2}}),
{ok, #{body := #{radius := 1.0, opacity := 1.0}}} = boids:lookup(World, ox).
```

The same in Elixir:

```elixir
{:ok, world} = :boids.start_world(defaults: %{tick: :manual})
rules = [{:separation, 1.5, %{radius: 1.0}}, {:cohesion, 1.0}]
{:ok, :ox} = :boids.add(world, id: :ox, pos: {4.0, 0.0}, rules: rules, body: %{radius: 1.0, opacity: 1.0})
{:ok, :hare} = :boids.add(world, id: :hare, pos: {8.0, 0.0}, rules: rules, body: %{radius: 0.2})
{:ok, %{body: %{radius: 1.0, opacity: 1.0}}} = :boids.lookup(world, :ox)
```

- **The radius.** The rules `separation` and `dodge` use the distance
  between the edges of two bodies, and not between their centers. The
  option `radius` of each of the two rules is for that distance.
- **The opacity.** A body with an opacity hides or dims the boids
  behind it, as an obstacle with an opacity does: 1.0 for an ox, and a
  number between 0 and 1 for a boid that only dims the sight.
- **A body is soft.** It does not stop another boid, and it does not
  make the boid wider for a wall: the rules keep two bodies apart.
- **A blocked body is hard.** With `blocked => true` in its body, a
  boid is a blocked obstacle that moves: each other boid stops with the
  edge of its body at the edge of this body, and slides along it. Give
  it to all the boids of a crowd, and no two of them overlap, but for
  some steps (see the measurements below). Do not use it in a way that
  is as narrow as one or two boids: the boids jam there.
- **The heights.** A body starts at its `bottom` and ends at its
  `top`, and the boid looks from the height `eye`: a person with
  `top => 1.8` sees over a low wall, and goes below a bridge. A bird
  with `bottom => 10.0` flies over a person, and the two do not push
  each other. A body does not hide below the top of its `legs`. See
  [The heights](walls.md#the-heights).
- **A rule of yours** gets the body of a neighbor in the key `body` of
  its map. `boids_body:gap/2` gives the distance between the edges of
  the boid and of a neighbor.

See "The body of a boid" in `boids_boid` for all the properties.

### The measurements of a body

A crowd at a door shows what the radius does. 200 boids go to a point
behind a wall that has a door of 2 units, with the rule `seek` and the
rule `separation` (the weight 1.5, the radius 1.0). The numbers are for
the boids before the door, while 80 % of the crowd goes through it:

| The boids | The nearest boid: 1 % of the boids | The median | Nearer than 0.5 | The time for 80 % of the crowd |
|---|---|---|---|---|
| Points | 0.01 | 0.38 | 61 % of the boids | 18.5 s |
| Points, `separation` with the weight 5.0 | 0.02 | 0.70 | 32 % | 33.1 s |
| Bodies with the radius 0.3 | 0.30 | 1.14 | 3 % | 32.9 s |
| Bodies, `separation` with the weight 5.0 | 0.57 | 1.35 | 1 % | more than 60 s |
| Blocked bodies with the radius 0.3 | 0.60 | 1.13 | 0.1 % | 33.1 s |
| Blocked bodies, `separation` with the weight 5.0 | 0.72 | 1.36 | 0 % | more than 60 s |
| Blocked bodies, no `separation` | 0.57 | 0.60 | 0 % | more than 60 s: a jam |

- With bodies, a boid has the space of its body: the crowd is less
  dense, and fewer boids go through the door in the same time, as in a
  real crowd.
- The rules give no hard limit. With the radius 0.3, two bodies overlap
  when their centers are nearer than 0.6: this was so for 4 % of the
  boids before the door (1 % with the weight 5.0), and the nearest
  centers were at 0.03.
- Blocked bodies give the limit. 1 % of the boids had an overlap for one
  step, and the nearest centers were at 0.46: two boids that move in the
  same step can each go to the same free place, and a boid moved 1.0
  unit in each step of this scene. With steps of 0.1 unit, the deepest
  overlap of two crowds that meet was 0.08 unit.
- Blocked bodies with no rule `separation` touch (the median 0.60), and
  the crowd jams at the door: 91 of the 200 boids went through it in
  60 s.

A narrow way is the worst place for blocked bodies. 40 boids go in two
streams through a corridor one cell wide, with the rules `flow`,
`separation`, `dodge` and `walls`. The radius of a body is 0.15 cell.
The numbers are for 3,000 steps of 0.1 s. An overlap is a pair of boids
whose centers are nearer than 90 % of the sum of the two radii:

| The boids | Trips, squares | Trips, hexagons | Overlaps in one step, squares | Overlaps in one step, hexagons |
|---|---|---|---|---|
| Points | 3,102 | 2,861 | 3.6 | 4.5 |
| Bodies | 2,316 | 1,921 | 2.2 | 3.0 |
| Blocked bodies | 1,122 | 678 | 2.1 | 4.5 |

- In a narrow way, blocked bodies make half of the trips or less, and
  they do not prevent the overlaps: a boid that a wall keeps in a body
  stays in it. Use bodies that are not blocked there.
- A boid that goes out of a body can go farther in that step than its
  `max_speed` permits. With the radius 0.3, the largest speed was 13.0,
  with the `max_speed` 12.0.
- No boid goes into a wall: the walls of the grid come before the
  bodies.

The cost of a body is in the step of each boid. For one boid with 14
neighbors, the sight and the rules took 2.1 microseconds with no body
in the world, 3.0 microseconds when each boid has a radius, and 9.0
microseconds when each boid has an opacity too. In a world of 1,000
boids among rooms, a step of all the boids (`boids:step/2`) took 13.6 ms
with no body, 13.3 ms with a radius and 14.3 ms with an opacity (the
median of 3 runs: the runs differ by about 1 ms, which is more than the
cost of a radius).

- A world with no body has one test for each step of a boid.
- A body with an opacity costs the most: each line of sight looks at
  each body that is nearer than its end. Give an opacity only to the
  boids that hide other boids.
- A blocked body costs one test of a circle for each boid near it, in
  the movement of that boid. For the boid with 14 neighbors, the same
  work took 5.9 microseconds when each boid has a radius and a blocked
  body, where a radius only gave 3.0 microseconds. In the world of
  1,000 boids, a step of all the boids took 14.3 ms with blocked
  bodies, where a radius only gave 13.2 ms (the median of 5 runs).
- A body with heights costs a second line of sight for each neighbor
  that a thing dims: 10.1 microseconds for the boid with 14 neighbors
  when each boid has an opacity, a top and an eye.
- With `max_neighbors`, a boid makes no line of sight after the last
  neighbor that it keeps.

## A rule of your own

A rule of your own is a function. It gets the boid, the neighbors that
the boid sees (the nearest first) and what the boid perceives of its
world, and it gives a force:

```erlang
%% A force down, and a force away from the nearest boid of the group cats.
Gravity = fun(_Boid, _Neighbors, _Seen) -> {0, -9.81} end,
Fear = fun(Boid, Neighbors, _Seen) ->
    case [Cat || Cat = #{group := cats} <- Neighbors] of
        [#{pos := Pos} | _] -> boids_steer:flee(Boid, Pos);
        [] -> {0, 0}
    end
end,
boids:add(World, #{pos => {0, 50}, rules => [{Gravity, 1.0}, {Fear, 3.0}, {wander, 0.5}]}).
```

```elixir
gravity = fn _boid, _neighbors, _seen -> {0, -9.81} end
:boids.add(world, pos: {0, 50}, rules: [{gravity, 1.0}, {:wander, 0.5}])
```

- The boid and each neighbor are maps: `maps:get(pos, Boid)`,
  `maps:get(dist, Neighbor)`. `Seen` is what the boid perceives in this
  step: `dt` (the seconds of the step), `obstacles` (those that the
  boid can reach), `grids`, `bounds`, `wrap`, and `bodies` (`true` when
  the boid or a boid near it has a body).
- The functions of `boids_steer` and `boids_vec` are the parts of a new
  rule: for example `boids_steer:seek/2` to a point that the rule
  calculates.
- Use `fun Module:Function/3` for a rule that stays when the code of
  its module changes.
- A function that has an error stops the process of its boid, and the
  world removes the boid.

## A process with another behavior as a boid

Use `gen_boid` for a new boid. A process that has another behavior, for
example a `gen_statem`, can be a boid of a world too. It calls
`join/2` one time, and `advance/3` at each step:

```erlang
init(World) ->
    {ok, Space, Boid} = boids:join(World, #{pos => {0, 0}, vel => {1, 0}}),
    erlang:send_after(50, self(), tick),
    {ok, #{space => Space, boid => Boid}}.

handle_info(tick, State = #{space := Space, boid := Boid0}) ->
    erlang:send_after(50, self(), tick),
    Boid = boids:advance(Space, Boid0, 0.05),
    {noreply, State#{boid := Boid}}.
```

The same in Elixir:

```elixir
def init(world) do
  {:ok, space, boid} = :boids.join(world, pos: {0, 0}, vel: {1, 0})
  Process.send_after(self(), :tick, 50)
  {:ok, %{space: space, boid: boid}}
end

def handle_info(:tick, %{space: space, boid: boid} = state) do
  Process.send_after(self(), :tick, 50)
  {:noreply, %{state | boid: :boids.advance(space, boid, 0.05)}}
end
```

The boid is a map: `maps:get(pos, Boid)` is its position.
`boids_boid:update/2` changes its rules, and `boids:commit/2` writes the
change to the world. The other boids see it as they see each
boid. The world removes it when the process stops.

The functions of the rules have no state and no process: `boids_boid`
(one step of one boid), `boids_steer` (each rule) and `boids_vec`
(vectors) work alone, with data of your own.

## A boid that stops

- The world is the supervisor of the boids of `boids:add/2`: they stop
  with it. It does not start a boid again after an error: the world
  removes the row of the boid, and its id is free. A boid with an error
  at each step would start again without end. `boids:whereis/2` gives
  the process of a boid, for a monitor.
- For a boid that starts again, put it below a supervisor of yours. Give
  an `id` in the options of `init/1`, so that the process that starts
  again is the same boid. The supervisor has the limit of the restarts
  that you give it:

  ```erlang
  {ok, {#{strategy => rest_for_one}, [
      boids:child_spec(#{name => my_world}),
      gen_boid:child_spec({my_world, hawk, {50, 50}})
  ]}}
  ```

- A process that starts again with the id of its last process gets its
  row again, also before the world saw the end of the old process.
  That is true for a `gen_boid` and for a process with `boids:join/2`.
- A boid that moves to another node stops on the first node with the
  reason `{shutdown, {moved, Node}}`. That is not an error.
- Each process of a world and of a boid has a label (`proc_lib`), so
  the observer and a crash report show which boid a process is.
- When the process of a world stops with an error, all the
  world stops. A world below a supervisor of yours starts
  again, with no boid.
- Each number of an option is 1.0e100 at most.
