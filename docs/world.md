# A world of boids

The boids of a world share its box, its obstacles and its time. This
page tells the options of a world, its time, the relations between its
boids and the flocks that they make, how to save a world and load it,
and how to start a world below a supervisor of yours. A world on
several nodes is on its [own page](nodes.md), and the walls of a world
are on [The walls of a world](walls.md).

## The world

- `bounds => {Min, Max}` is the box of the world. The rule `contain`
  keeps a boid in it.
- With `wrap => true`, each side of the box continues at the opposite
  side. A boid sees the boids across a side as its neighbors.
- An obstacle is a circle, or a sphere in three dimensions:
  `boids:set_obstacle/4`. Call it again to move the obstacle. The
  process of the world writes it, so the call is one message and its
  answer. `boids:obstacles/1` gives all the obstacles of the world.
- Such an obstacle stops no boid: the rule `avoid` steers around it.
  With a terrain (`boids:set_obstacle/5`), an obstacle is a body: a
  rock stops a boid and hides the boids behind it, smoke dims the
  sight, and a puddle makes a boid slow. See "Obstacles with a
  terrain" in [The walls of a world](walls.md).
- A boid gets only the obstacles that it can reach in this step: those
  to the distance `boids_boid:reach/1` from it, which is the largest of
  its `perception` and of `max_speed * lookahead + clearance` (the
  options of the rule `avoid`). The world keeps the obstacles in an
  index of cells, as it keeps the boids. Thus an obstacle far from the
  boids costs almost nothing, and a level can have hundreds of rocks,
  trees or posts. An obstacle that touches more than 1,024 cells is a
  large obstacle: each boid reads it at each step.
- All the boids of a world have two dimensions, or all have three.
- The library has no unit of length. A speed is in units for each
  second.

## The time

- A boid makes a step each `tick` milliseconds of its own clock (the
  default is 50). The time of a step is the time that passed on the
  clock.
- `boids:set_time_scale/2` makes the time of a world faster or
  slower. With 0, the boids stop.
- With `search => 4`, a boid searches the world for its neighbors at
  one step of 4. In the other steps, it reads only the neighbors that it
  knows, where they are now. The search is the largest part of a step,
  so such boids make more steps in a second (see
  [The speed](speed.md#the-speed)). A boid
  does not see a boid that came near after its last search.
- With `tick => manual`, the boids move only with `boids:step/2`. First
  each boid calculates its step from the same state of the world, then
  they all move. With a `seed` for each boid, such a run gives the same
  result each time, to the last bit of each number: on one node, with
  the same version of the library and of Erlang/OTP, on the same kind of
  computer. The ids of the boids and the number of schedulers do not
  change it: the neighbors at the same distance from a boid come in the
  order of their positions, not of their ids. Your callbacks and the
  functions of your rules must not read the time or the random numbers
  of another process. Use it for a test, or for a simulation that is
  faster than the clock.

## The relations between the boids

A boid can have a relation to another boid: it follows a leader, it
fears an enemy, it has a mate. A relation has a direction and a label,
which is a term of yours.

```erlang
ok = boids:relate(World, Bird, follows, Leader),
ok = boids:update(World, Bird, #{rules => [{leader, 1.0, #{target => {related, follows}}}]}),

[Leader] = boids:related(World, Bird, follows),
[Bird] = boids:related_to(World, Leader, follows).
```

- A rule with the target `{related, Label}` uses the relation at each
  step. The boid reads it from a table, with no message.
- The relations of a boid go when the boid goes from its world.
- The world keeps the relations as a graph, with the module `graph` of
  Erlang/OTP. `boids:relations/1` gives it, and the functions of `graph`
  answer questions about it:

  ```erlang
  Relations = boids:relations(World),
  Chain = graph:get_path(Relations, Bird, TopLeader),
  true = graph:is_acyclic(Relations).
  ```

- With `boids:start_world(#{relations => acyclic})`, a relation that
  makes a cycle gives `{error, cycle}`. Use it for a hierarchy: the
  order of a formation is then `graph:topsort/1`.

## The flocks of a world

A flock is a group of boids that see each other. No process makes a
flock: it comes from the rules of the boids. `boids:flocks/2` gives the
flocks of a world, as lists of ids:

```erlang
Flocks = boids:flocks(World, 10),
Largest = lists:max([length(Flock) || Flock <- Flocks]).
```

Two boids are in one flock when a chain of boids goes from one to the
other, each at the distance 10 or less from the next.

`boids:graph/2` gives all the world as a graph for the module `graph`:
each boid is a vertex with its row as the label, and an edge goes from a
boid to each boid at a distance or less.

```erlang
Graph = boids:graph(World, 10),
Alone = [Id || Id <- graph:vertices(Graph), graph:out_degree(Graph, Id) =:= 0],
true = graph:has_path(Graph, BoidA, BoidB).
```

Use it to find the boids that are alone, or if a signal can go from one
boid to another from neighbor to neighbor. The two functions read all
the world, and take 50 µs to 200 µs for each boid: they are for a
view, and not for each step of a boid.

## Save a world, and load it

`boids:export/1` gives all that a world has as one term, and
`boids:import/2` gives that term to a world. Write the term to a file
with `term_to_binary/1`:

```erlang
%% Save.
ok = file:write_file("world.save", term_to_binary(boids:export(World))),
ok = boids:stop_world(World).

%% Load, in a new world with the same options.
{ok, New} = boids:start_world(#{bounds => {{0, 0}, {100, 100}}, wrap => true}),
{ok, Binary} = file:read_file("world.save"),
{ok, #{started := Ids, not_started := []}} = boids:import(New, binary_to_term(Binary)).
```

The same in Elixir:

```elixir
File.write!("world.save", :erlang.term_to_binary(:boids.export(world)))
:ok = :boids.stop_world(world)

{:ok, new} = :boids.start_world(bounds: {{0, 0}, {100, 100}}, wrap: true)
save = :erlang.binary_to_term(File.read!("world.save"))
{:ok, %{started: ids, not_started: []}} = :boids.import(new, save)
```

- The export has the boids of all the nodes of the world. For each boid,
  it has the module, the id, all the state, the rules, the relations,
  the options of the process and the random numbers: what a boid takes
  to another node. It also has the facts of the world with their
  versions: the obstacles, the walls, the ways and the scale of the
  time. It does not have the options of the world: start the new world
  with them.
- Each boid starts again as a new process with its id. `init/1` of its
  module does not run. `boids:snapshot/1` gives the boids in the same
  order.
- With `tick => manual` and a `seed` for each boid, a save and a load in
  the middle of a run change nothing: 100 steps, a save, a load into a
  new world and 100 steps give the same positions as 200 steps.
- A world with a clock does not stop for an export. Each boid is in the
  export as it is between two of its steps, and the boids are not all
  of one moment. For a save of one moment, use `tick => manual`, or set
  the scale of the time to 0 before the export: then no boid moves.
- A world that loads a save can have boids and facts. The boids of the
  save come after its boids. A boid of the save with an id that is in
  the world does not start, and a fact that the world changed after the
  save stays as the world has it.
- A save of a world on several nodes loads into a world on one node,
  and a save of a world on one node loads into a world on several
  nodes. The boids start on the node of the import, all the nodes get
  the facts, and each boid moves to the node of its place at its first
  step.
- Read only a file that you made. `binary_to_term/1` of the binary of
  another person can make atoms without limit, and a function in it is
  code that a boid calls.

### What a save cannot keep

A save has only terms. The export tells which boids it does not have,
and which boids can fail after a load, each with the reason:

```erlang
#{not_saved := NotSaved, can_fail := CanFail} = boids:export(World).
```

| In the list | Reason | The boid |
|---|---|---|
| `not_saved` | `process` | A process of yours with `boids:join/2`. Start it again: it joins the new world. |
| `not_saved` | `supervised` | A boid below a supervisor of yours (`gen_boid:start_link/3`). Your supervisor starts it, with `init/1`. |
| `can_fail` | `{function, Fun}` | The boid has an anonymous function, for example as a rule. |
| `can_fail` | `{live, Term}` | The boid has a pid, a port or a reference that is not the id of a boid, and its module has no `handle_load/2`. |

An anonymous function (`fun(Boid, Neighbors, Seen) -> ... end`) is a
part of the code of its module. After a load, Erlang can call it only
when the node has the code that made it: the same version of that
module. With another version of the module, the term is a function, and
a call fails with `badfun`. Thus `boids:import/2` starts such a boid
only on a node with the same code of the module. On another node, the
boid is in `not_started`, with the reason `{function, Fun}`. A function
with a name always loads, when the node has the module:

```erlang
%% This rule loads only with the same version of the module.
{ok, A} = boids:add(World, #{pos => {0, 0}, rules => [{fun(_, _, _) -> {1.0, 0.0} end, 1.0}]}),
%% This rule loads with each version of the module that has the function.
{ok, B} = boids:add(World, #{pos => {0, 0}, rules => [{fun my_rules:east/3, 1.0}]}).
```

### A module that changes, and a state that a save cannot keep

A table of ETS, a process, a timer, a port and a monitor stop with the
process or the node that has them: after a load, the state of a boid
has only their old names. The state of a save can also have the form of
an older version of your module. `handle_load/2` is an optional callback
of `gen_boid` for these two things. It runs in the new process of a boid
of a save, before the boid is in the world. It gets the version of the
module that saved the boid (the attribute `vsn`, as `code_change/3` of
OTP gets it), and the boid:

```erlang
-vsn(2).

%% A save of the version 1 had no energy.
handle_load(1, Boid = #{state := State}) ->
    handle_load(2, Boid#{state := State#{energy => 10.0}});
%% The table of the boid stopped with its first process.
handle_load(2, Boid = #{state := State}) ->
    {ok, Boid#{state := State#{seen := ets:new(seen, [])}}}.
```

With `{stop, Reason}`, the boid does not start, and `boids:import/2`
gives the reason in `not_started`.

## A world below a supervisor of yours

`boids:start_world/1` starts a world below the supervisor
of the application `boids`. For a world in your supervision tree,
use the child specification, with a name:

```erlang
init([]) ->
    {ok, {#{}, [boids:child_spec(#{name => my_world, bounds => {{0, 0}, {100, 100}}})]}}.
```

```elixir
children = [{:boids, name: :my_world, bounds: {{0, 0}, {100, 100}}}]
```
