# A world on several nodes

A world can be on several nodes, so that a large world uses the
processors of several computers. This page tells how the nodes share a
world, what changes for your code, why the move of a boid and the facts
of a world are safe when the network has faults, and the limits.

Give the world a name (an atom), and start it on each node with the
same options:

```erlang
%% On each node of the cluster.
{ok, _} = boids:start_world(#{name => sky, bounds => {{0, 0}, {4000, 4000}}, wrap => true}).
```

The worlds with that name on the connected nodes are one world.
`boids:nodes(sky)` gives its nodes. With one node, nothing changes: a
world on one node has no border and sends no message.

- **Each node has a part of the world.** The world is cut into tiles
  (the option `tile`, 16 cells by default: 160 units). The names of the
  nodes give the node of each tile, with no configuration. A new node
  takes its part of the tiles, and the tiles of a node that stops go to
  the other nodes.
- **A boid is a process on the node of its tile.** It reads the tables
  of its node, as on one node. No process tells a boid what is near it.
- **Near a border, a boid shows itself.** A boid that sees a tile of
  another node sends its row to that node at each step. The boids of
  that node then see it as a neighbor. A row that gets no update for
  half a second goes.
- **Across a border, a boid moves.** Its process starts on the other
  node, and the first process stops with the reason `{shutdown, {moved,
  Node}}`. The boid keeps its id, its state (the key `state`), its
  rules, its relations, the options of its process and its random
  numbers: a boid with a `seed` continues its sequence. `terminate/2`
  of its module runs on the first node, and `init/1` does not run on
  the new node.
- **The functions of `boids` are about all the world.** `snapshot/1`,
  `count/1`, `flocks/2`, `graph/2` and `step/2` give the result for
  the boids of all the nodes, from each node. With a last argument
  `local`, they are about the boids of this node only.
- **The obstacles, the scale of the time, the grids and the fields are
  on all the nodes.** `set_obstacle/4`, `set_obstacle/5`,
  `remove_obstacle/2`,
  `set_time_scale/2`, `set_grid/3`, `remove_grid/2`, `set_field/3` and
  `remove_field/2` change the world on each node: a rock is a rock for
  each boid, a wall is a wall on each node, a way is the same way on
  each node, and the scale 0 stops all the world. A node that comes
  later gets them.

```erlang
%% From each node, for a boid on each node.
Pid = boids:whereis(sky, Id),
ok = boids:update(sky, Id, #{max_speed => 5}),
{ok, Boid} = boids:boid(sky, Id).
```

## What changes for your code

- The functions with an id find a boid on each node: `whereis/2`,
  `boid/2`, `update/3`, `remove/2`, `add_rule/3`, `relate/4`.
- A call to a boid of another node has a time limit: 5 seconds, or the
  value `timeout` of the application `boids`, in milliseconds. With no
  answer in that time, the result is `{error, timeout}`, and
  `whereis/2` gives `undefined`. The other node can do the work of the
  call later. With no connection to the node, the boid is not found.
- `step/2` does not wait for a node that has no connection: it makes
  the step on the other nodes.
- `set_obstacle/4`, `set_obstacle/5`, `remove_obstacle/2`,
  `set_time_scale/2`,
  `set_grid/3`, `remove_grid/2`, `set_field/3` and `remove_field/2`
  change the world on all its nodes.
  When the result is `ok`, each node that has a connection to this node
  has the change. With no answer of a node in the time limit, the
  result is `{error, timeout}`: this node has the change, and that node
  gets it later. These functions have no form for one node only: all
  the nodes must have the same obstacles, the same scale of the time,
  the same grids and the same fields.
- `obstacles/1`, `grid/2` and `field/2` read the tables of this node,
  with no message. Each node has all the obstacles, all the grids and
  all the fields, so there is no `obstacles(World, local)`.
- A boid with the option `grid` that moves to another node finds
  the same walls there: the option goes with the boid, and the grid is
  on each node. `set_grid/3` sends the grid to each node (45 KB for
  200 x 200 cells of walls and open cells, 0.9 MB for 250 x 3,300
  cells), and a node that comes later gets all the grids.
  `set_terrain/4` changes cells of a grid, and sends only the cells and
  the terrain: 202 bytes for a door of two cells. Each node then
  changes its own grid. A node that does not have the grid before the
  change (two nodes changed the grid at the same time) asks for the
  full grid.
- A boid with the rule `flow` and a field of the world that moves to
  another node goes on to its goal there: the rule goes with the boid,
  and the field is on each node. `set_field/3` sends the field to each
  node (234 KB for 200 x 200 cells, 4.95 MB for 250 x 3,300 cells, 32.6
  KB with `limit => 40`), and a node that comes later gets all the
  fields. Make a field one time for all the nodes, on one node:
  `boids_field:new/2` is not a part of the world.
- The id of a boid is not its process. In a callback, the function
  `lookup` of `Seen` gives the row of a neighbor, with its process:
  `{ok, #{pid := Pid}} = (maps:get(lookup, Seen))(Id)`.
- `near/3` and `lookup/2` are of this node, as the read of a boid that
  looks for its neighbors: they give the boids of this node, and the
  boids of other nodes that show themselves near a border.
- Only a boid that the world supervises moves to another node: a boid
  of `add/2`, `populate/3` and `gen_boid:start/3`. A boid below a
  supervisor of yours (`gen_boid:start_link/3`) and a process of yours
  with `boids:join/2` stay on their node. They show themselves to the
  node of the tile where they are.
- Make a tile much larger than the distance that a boid sees. Then few
  boids are near a border.
- Make the world many tiles large. With few tiles, one node can get
  most of them: in a test with 9 tiles and two nodes, one node had two
  thirds of the boids.
- Several nodes help when they have their own processors. On one
  computer, a world of 6,000 boids on two nodes made 15 % to 25 % fewer
  steps than on one node: that is the cost of the borders and of the
  moves.
- A read of all the nodes (`boids:snapshot/1`, `boids:count/1`) is not
  of one moment: a boid that moves at that moment can be absent, or
  counted two times by `count/1`.
- `boids:snapshot/1` gives the boids of all the nodes in one order: the
  number that a node gave to the boid when it came to the world, then
  the name of that node. A boid keeps its place in the order when it
  moves to another node.
- The ids of a world are for one boid each, on all the nodes. The world
  cannot tell two boids with one id from two processes of one boid: it
  stops one of them. A boid below a supervisor of yours always stays,
  and a boid with its id that comes from another node stops.

## The move of a boid, when the network has faults

The move is safe when the network has faults:

- A move waits for its answer with no time limit. The connection
  between two nodes loses no message, so a slow node does not make two
  processes of one boid.
- When the connection ends during a move, the boid can have a process
  on each of the two nodes. While the nodes have no connection, each
  node continues alone with all the tiles.
- When the nodes have a connection again, each world tells the other
  its boids. For a boid with two processes, one world decides which
  process stays: the one that made more moves, then the one of the node
  with the larger name. The other process stops with the reason
  `{shutdown, replaced}`.
- A node that starts a process for a boid that comes tells all the
  other nodes. Thus two processes of one boid are found also on two
  nodes that always had their connection: for example after a move to
  a third node.
- The specifications `specs/Move.tla` (two nodes) and
  `specs/MoveMany.tla` (three nodes) have this flow. Their models check
  that no move, no split and no decision loses a boid, and that a boid
  has one process when all the nodes have a connection again.

## The facts of a world, when the network has faults

The obstacles, the scale of the time, the grids and the fields (the
facts of a world) are safe when the network has faults too:

- **The last change wins: by the clocks of the computers when they
  agree, and in each case all the nodes get the same value.** Each
  change has a version: a counter and the node. The counter is the time
  of the system in microseconds, or the largest counter that the node
  knows plus 1 when that is more. A node takes a change only when its
  version is larger than the version that it has: the counter first,
  then the name of the node. That compare gives one value on all the
  nodes for each clock of each computer. The time makes that value the
  last change.
- **During a split, each side can change the facts.** When the nodes
  have a connection again, each world gives all its facts to the other
  worlds. Then all the nodes have one value for each fact. An obstacle
  that only one side made is on all the nodes. For an obstacle that the
  two sides changed, the change that was made later in time wins, also
  when the other side made more changes: one change takes more than a
  microsecond, so the changes of a node do not put its counter ahead of
  its clock. With the same counter, the change of the node with the
  larger name wins.
- **A world that starts again makes changes that count.** It starts
  with no fact, and it gets the facts of the other nodes a short time
  later. A change that it makes before that has the time of the system
  as its counter, so it is after the older facts of the other nodes.
- **A fact that was removed stays removed.** A node keeps a mark for an
  obstacle that was removed, so that an older change of another node
  does not bring it back. A node drops a mark after 10 minutes
  (`boids:mark_time/0`, the value `mark_time` of the application
  `boids`). The value `infinity` keeps each mark.
- The process of the world of a node tells the other nodes, and it does
  not wait for them: a caller that stops in the middle changes nothing.
  No world waits for another world.
- The specification `specs/Facts.tla` has this flow. Its models check
  that all the nodes come to the same facts, and that an older change
  never brings back a fact that was removed.

## The limits

The limits of a world on several nodes:

- The time of a mark (`boids:mark_time/0`) has two limits. A node that
  has no connection for longer than that time can bring back an
  obstacle that the other nodes removed in that time: use a time longer
  than the longest split of your network. And each node keeps one mark
  for each obstacle that was removed in that time: a longer time needs
  more memory. With `infinity`, a removed obstacle stays removed after
  a split of each length, and the marks have no limit.
- "The last change" needs clocks that agree. When the clock of a
  computer is ahead, its change can win against a later change of
  another computer, when the two nodes did not see each other (during a
  split, or for a world that starts again). All the nodes get the same
  value in each case.
- The boids of a node that stops are gone. The world keeps no copy of
  a boid on another node.
- During a split of the network, a boid of the border can be two times
  in the world, until the nodes have a connection again.
- The option `relations => acyclic` checks the relations of the node
  of the boid that has the relation.
- A relation is on the node of the boid that has it, and it moves with
  that boid. A rule with the target `{related, Label}` gives a force
  only while the boid perceives the other boid: on its node, or near
  the border.
- Each node needs the code of the modules of the boids, and the same
  options of the world. Worlds with one name and other options are not
  one world: each of the two nodes writes an error to its log.
