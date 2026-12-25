# Changelog

## 0.1.0

The first version. It needs Erlang/OTP 29.

**Changes that break old saves:** the record of a field changed with
the option `limit` of `boids_field:new/3`. A save (`boids:export/1`) of
an older commit that has a field does not load: `boids:import/2` gives
`{error, {fact, {field, Name}}}`, and the world does not change. To
load such a save, remove the facts `{field, Name}` from its `facts`,
and import it. Then make each field again with `boids_field:new/3`, and
give it to the world with `boids:set_field/3`. The record of a grid
changed with the heights of a terrain, and a save of an older commit
that has a grid gives `{error, {fact, {grid, Name}}}`: remove the facts
`{grid, Name}`, import the save, then make each grid again and give it
to the world with `boids:set_grid/3`. A save with no field and no grid
loads as before.

- A world, where boids are: a supervisor, a process that owns its
  tables, and one process for each boid (`boids:start_world/1`,
  `boids:child_spec/1`, `boids:add/2`, `boids:populate/3`).
- The behavior `gen_boid`: a boid is a process that senses, decides and
  acts on its own clock. A module of yours adds to each of these with a
  callback (`handle_sense/2`, `handle_decide/2`, `handle_act/1`), and
  answers messages (`handle_call/3`, `handle_cast/2`, `handle_info/2`).
  The boid is the state of the callbacks, with a key for your module.
- A boid can be a child of a supervisor of yours, which starts it again
  with its id (`gen_boid:start_link/3`, `gen_boid:child_spec/1`).
- The tables of a world in ETS, with a grid of cells as the index
  (`boids_space`). A box, sides that continue at the opposite sides
  (`wrap`), obstacles, and a scale of the time.
- The rules of a boid: `separation`, `alignment`, `cohesion`, `seek`,
  `flee`, `arrive`, `pursue`, `evade`, `wander`, `avoid`, `contain`,
  `follow`, `cruise`, `leader`, `dodge`, `flow`, `walls`, and a function
  of yours (`boids_boid`, `boids_steer`).
- The walls of a world: a grid with a name is a fact of the world
  (`boids:set_grid/3`, `boids:remove_grid/2`, `boids:grid/2`), and a
  boid with the option `grid => Name` can be only in the
  open cells of that grid. The limit is in the movement of each step: a
  boid that goes into a blocked cell slides along the edge, and stops
  only in a corner. A door is a new grid for the same name, and a boid
  in a cell that became blocked goes to the nearest walkable place at
  its next step. A wall also stops the sight: a boid with a grid does
  not see a boid behind a wall of that grid, and its rules do not act
  through a wall (`boids_boid:perceive/3`).
  `boids:plan/3` and `boids:advance/3` obey the limit, and
  `boids:populate/3` puts boids only in walkable places. The rule
  `walls` moves a boid away from a wall before it touches it. In a
  world on several nodes, a grid is on all the nodes, as the other
  facts of the world.
- The terrains of a grid: each cell has a terrain, a map with the keys
  `blocked`, `opacity`, `speed`, `traction`, `cost` and `data` (the
  option `terrains` of `boids_grid:new/1` and `boids_grid:from_rows/2`,
  `boids_grid:set_terrain/3`, `boids_grid:terrain/2`). Water stops the
  walk and not the sight. Deep water and dark glass remove a part of
  the sight for each cell of the line (`boids_grid:clarity/4`): a boid
  sees a neighbor to the distance `perception * clarity`, and such a
  neighbor has the key `clarity`. A bush hides, and does not stop. Mud
  changes the limits of the speed of a boid in it, and ice the force of
  its rules (`boids_grid:ground/2`). The cost of a terrain for a way is
  `1 / speed` when you give no cost. `boids:set_terrain/4` gives a
  terrain to cells of a grid of a world (a door, ice that melts). It
  sends only the cells and the terrain to each node, and each node
  changes its own grid: about 200 bytes for a door, in a grid of each
  size.
- An obstacle with a terrain (`boids:set_obstacle/5`, `boids_body`): a
  circle, or a sphere, with the keys of the terrain of a cell. A rock
  (`blocked => true`) stops a boid, which slides along its round edge,
  and hides the boids behind it. Smoke (an opacity) dims the sight: a
  line through its center keeps `1 - opacity`. A puddle (`speed`,
  `traction`) changes the movement of a boid in it. With the key
  `grid`, the obstacle acts only on the boids of that land. A boid with
  no grid obeys the other obstacles, so a world with no grid can have
  rocks and smoke. A door, or a thing that moves, is one small fact for
  each node, and not a new grid. `boids:populate/3` puts no boid in a
  blocked obstacle. `boids_grid:terrain/1` checks a terrain and gives
  it with all its keys.
- The body of a boid (the option `body`): a circle around the boid,
  with a `radius` and an `opacity`. The rules `separation` and `dodge`
  then use the distance between the edges of two bodies
  (`boids_body:gap/2`, `boids_steer:separation/3`,
  `boids_steer:dodge/6`), so a large boid gets more room with the same
  rules. A body with an opacity hides or dims the boids behind it, as
  an obstacle does. A neighbor with a body has the key `body`, and the
  body is in the row of the boid on all the nodes and in a save. With
  `blocked => true`, a body stops the other boids, as a blocked
  obstacle that moves (`boids_boid:blockers/2`): the bodies of a crowd
  do not overlap. The walls of the grid come first: a body or an
  obstacle pushes no boid into a blocked cell. If not `blocked`, a body
  does not stop another boid. A world
  with no body has one test for each step of a boid
  (`boids_boid:bodies/2`), and a boid makes no line of sight after the
  last neighbor that `max_neighbors` keeps.
- The heights: a terrain (of a cell or of an obstacle) starts at its
  key `bottom` and ends at its key `top`, and the body of a boid has
  the keys `bottom`, `top`, `legs` and `eye`. A thing stops, dims or
  pushes another thing only when the two have a height in common
  (`boids_grid:walkable/3`, `boids_grid:hit/5`, `boids_grid:nearest/4`,
  `boids_grid:walls/5`, `boids_body:span/1`). A person goes below a
  bridge, and a bird flies over a low wall. A boid with its bottom at
  the top of a cell or of an obstacle stands on it. A boid looks from
  the height of its eye to the top of a neighbor and, when a thing dims
  that line, to its bottom (`boids_grid:clarity/5`,
  `boids_body:clarity/4`): it sees over a low wall, below a door with a
  gap at the floor, and between the legs of a tall boid. The length of
  a line with heights is its real length: water with a bottom and a top
  has a depth, and a fish in deep water sees less of a person in a boat
  than a fish near the surface. With no heights, a terrain goes from
  the ground to the sky and a body is at the ground: a world acts as
  before. In a world with three dimensions, the heights have no effect.
- A grid keeps the list of its terrains, and the number of the terrain
  of each cell in 1 to 32 bits. It also keeps one byte for each cell:
  the number of steps to the nearest blocked cell, and to the nearest
  cell with an opacity (`boids_grid:clearance/3`). With it, the limit
  of the walk, the rule `walls` and the sight read one byte when
  nothing is near. A grid of 1,024 x 1,024 cells is 1,152 KB in place
  of 8,192 KB, and a door costs the same in a small grid and in a large
  grid.
- A grid of hexagons: the option `shape => {hex, Orientation, Offset}`
  of `boids_grid:new/1` and `boids_grid:from_rows/2`, with `pointy` or
  `flat` hexagons and the `odd` or the `even` rows (pointy) or columns
  (flat) in offset. These are the layouts "odd-r", "even-r", "odd-q"
  and "even-q" of Red Blob Games, and the staggered maps of Tiled. The
  cells stay `{I, J}` in offset coordinates, so `from_rows/2`, the
  costs and `set_cost/3` are the same as for squares. `cell_size` is
  the width of a hexagon (the distance between the centers of two
  neighbors), and `origin` the corner of the rectangle around all the
  hexagons (`bounds/1`). `boids_grid:shape/1` gives the form of the
  cells. All the functions that a boid reads take hexagons:
  `walkable/2`, `hit/4` (a boid slides along an edge at each angle, and
  stops in a corner of two blocked hexagons), `nearest/3`, `walls/4`
  and `steps/2` (6 steps of the length 1). So do the option `grid`,
  the rule `walls`, `boids:populate/3`, a world on several nodes, and
  the save and the load. With `wrap`, a grid of hexagons repeats only
  with an even number of rows (pointy) or columns (flat). A grid of
  hexagons is a record of its own: a grid of squares, its saves and its
  speed do not change. On the map of hexagons of issue 19, 4.3 to 5.0 %
  of the positions of 350 boids with the option `grid` are in a hexagon of
  water with squares of 0.25 of the width of a hexagon, and none with
  the grid of hexagons (`docs/fields.md`).
- A field of directions on a grid of hexagons: `boids_field:new/3` with
  a grid of hexagons has a solver of its own, a march on the triangles
  between the centers of three neighbors (the method of Kimmel and
  Sethian, with the unfolded triangles beside the walls), with the
  integers, the buckets, the exact start, the margin and the limit of
  the fields on squares. The values are the same in each order of the
  march: the value of a triangle is the floor of the value of its
  equation, with an exact integer square root. An unfolded triangle has
  the larger of the costs of the cell and of its open neighbor, so a way
  pays the cost of a gate in a wall of blocked hexagons: a gate of the
  cost 7 adds 5.3 to 6, as in a wall of the cost 100 (before the fix, a
  way went along the edge between the gate and a blocked hexagon, and
  the gate added 0 to 0.7). `exact` and `margin` are
  in rings of hexagons. `direction/2` is the mean of the 3 hexagons whose
  centers make the triangle around a position (barycentric), and near a
  wall it goes to the center of the next cell of the way: the steepest
  way down, to a neighbor or to the cell across a corner, so a way along
  a wall goes straight. `distance/2`, `path/2`, `has_way/2`,
  `size/1`, `cell_size/1`, `origin/1` and `goals/1` take the two shapes,
  and so do the rule `flow`, `boids:set_field/3`, a world on several
  nodes, and the save and the load. A field on hexagons is a record of
  its own: a field on squares, its saves and its time do not change. In
  open land, the cost is the straight distance to 0.8 %, and beside a
  wall at each angle to 0.93 %. On random walls, the cost of
  `distance/2` is 1.5 % more than the cost of the shortest way on
  average, and `path/2` is 2.1 % longer. A way loses up to about a width
  at a corner of a wall, as on squares, so "at most 5 %" is for each way
  5 % of its length and 1 width more. On 1,600 maps, each cost was in
  that bound, and 3 of 15,017 ways were not, by 1.23 widths at most. On
  the map of issue 19, a field takes 3.0 ms on hexagons, and 46 ms on
  the squares of 0.25 of the width of a hexagon. `examples/hexes.exs`
  has the scene of issue 19 with fields: 350 boids, and no position in a
  hexagon of water (`docs/fields.md`).
- The ways of a world: a field of directions with a name is a fact of
  the world (`boids:set_field/3`, `boids:remove_field/2`,
  `boids:field/2`), and the rule `flow` reads it: `{flow, Weight, #{field
  => {named, Name}}}`. One field leads all the boids that go to the
  same goals. A new field for the same name changes the ways from the
  next step of each boid. A boid with three dimensions cannot have a
  field of the world. In a world on several nodes, a field is on all
  the nodes, as the other facts of the world.
- A field of directions from a grid (`boids_field`): `new/2` makes it
  for one goal cell or more, with the costs of the cells of the grid.
  `direction/2` gives the direction of the shortest way at a position,
  `distance/2` the cost of that way, and `path/2` its points. The
  directions are at each angle, not only the 8 directions from cell to
  cell: the library solves the eikonal equation on the grid, in a time
  in proportion to the number of the cells (about 40 ms for 200 x 200
  cells). Near a wall, the direction goes to the center of the next
  cell of the way. In a blocked cell and outside the grid, the
  direction goes to the nearest open cell with a way (at 3 cells or
  less), and `has_way/2` tells if a position has a way.
  `docs/fields.md` has the algorithm, the measurements and the limits.
- The option `margin` of `boids_field:new/3`: the cost of the open
  cells near a wall is multiplied (`[3, 2]`: by 3 at 1 cell from a
  wall, by 2 at 2 cells), so a way keeps away from the walls where it
  has room.
- The option `limit` of `boids_field:new/3`: a place with a larger cost
  to the goals has no way, and the field has only a window of the grid
  around the goals. Its time and its size are for the cells of the
  window: on a map of 250 x 3,300 cells, a field with `limit => 40`
  takes some milliseconds, and a field with no limit about 1 second. In
  the limit, the directions, the costs and the ways are those of a
  field with no limit. The window is the box of the cells that the
  march reaches, and 5 cells more: the march starts on a small window
  around the goals, and when it comes near a side of the window, that
  side moves out and the march starts again. Thus walls that stop the
  march keep the window small, also with a large cost near the goals.
  The record of a field has the size of the grid, the window and the
  limit: a field of an older commit is not a field of this version
  (`boids:import/2` refuses it), and `size/1` gives the size of the
  grid.
- The march of a field takes each smaller value: the values do not
  change with the order of the cells, and on a map of 250 x 3,300
  cells an error of up to 0.02 of a cell goes.
- `boids_grid:set_cost/3` counts only the cells that change: a door of
  80 cells on a map of 250 x 3,300 cells takes about 1 ms, and not 63
  ms.
- `boids_grid:costs/1` gives the costs of all the cells of a grid.
- `examples/bridge.exs` gets its ways from `boids_field`, with a margin
  for its water.
- `Seen` has the key `fields`: the fields that the boid uses, by their
  names. A boid keeps the field that it read, as it keeps its grid.
- Two streams of boids that go in opposite directions pass each other
  in a narrow way: the option `oncoming => false` of `separation`,
  `alignment` and `cohesion`, with which a rule does not see a neighbor
  that comes from the front, together with the rule `dodge`. `dodge`
  moves each boid to its right when the two will be at the same point,
  so the streams make two lanes between walls. With `oncoming => false`
  and no `dodge`, the streams go through each other.
  `examples/bridge.exs` has the two rules as its mode `streams`. Its
  result has the near pairs of boids that go opposite ways, and it has
  an argument for the seed.
- In a crowd, `dodge` sees only the boids of the other stream:
  `docs/streams.md` and the mode `streams` of `examples/bridge.exs` give it
  `groups => [Other], brake => false`. With all the neighbors, the
  boids of the same stream are 75 % of its threats with 150 boids. With
  the two options, the two streams make 93 % of the trips of
  `separation` with `oncoming => false` alone on a bridge of 1 cell,
  with 8 % of its near pairs. `examples/bridge.exs` has the mode
  `pass`: the two streams with no `dodge`.
- The rule `dodge` has the option `brake`: `true` (the default) gives
  the force as before, which can brake the boid. With `false`, the force
  has no part against the velocity of the boid: it steers the boid to a
  side, and does not brake it (`boids_steer:dodge/5`). The behavior of
  `dodge` with no option does not change. In a narrow way, a boid that
  brakes for each boid that comes stops the boids behind it, and two
  streams make queues: with 150 boids on a bridge of 1 cell, the two
  rules make 93 % of the trips of no `dodge` with `brake => false`, and
  80 % with the brake; in a scene of a game with a neck of 1 wide, 48 %
  and 30 %. In open land, the brake keeps the boids apart: two streams
  of 80 boids that cross at a right angle have 0.6 contacts with the
  brake and 7.0 with no brake (`examples/crossing.exs`).
- `Seen` has the key `grids`: the grids that the boid uses, by their
  names. A boid keeps the grid that it read, and reads it again only
  after a change of a grid of its world (`specs/Kept.tla`).
- A grid of cells (`boids_grid`), in two dimensions: blocked cells and
  a cost for each cell, from a list, from rows of text, or from a
  function of the center of each cell. It gives the first contact of a
  line with a blocked cell, the walkable place nearest to a position,
  the walls near a position, and the steps from a cell for a search of
  ways. The cells are in a binary, so all the processes with one grid
  share one copy of them.
- A boid can have a rule two times, with a name for each one. Rules are
  added and removed one at a time (`boids:add_rule/3`,
  `boids:delete_rule/3`, `boids:which_rules/2`).
- Boids in two or three dimensions, with groups, an angle that a boid
  sees, and a maximum number of neighbors.
- A boid can search its neighbors at one step of N, and read only the
  neighbors that it knows in the other steps (the option `search`).
- Relations between the boids, as a graph with labels (`boids:relate/4`,
  `boids:relations/1`, `boids:related/3`, `boids:related_to/3`), and
  rules that use them (the target `{related, Label}`).
- The flocks of a world: the groups of boids that see each other
  (`boids:flocks/2`). The world as a graph of these boids
  (`boids:graph/2`), for the functions of the module `graph`.
- A world on several nodes: a world with a name is one world on the
  connected nodes that start it. Each node has a part of the tiles of
  the world. A boid shows itself to another node near a border, and its
  process moves to that node across the border, with its state and its
  random numbers (`boids:nodes/1`, the option `tile`). The functions of
  `boids` are about the boids of all the nodes, or of one node with the
  argument `local`. After a split of the network, a boid that has a
  process on two nodes gets one process again. A call to a boid of
  another node that gets no answer in the time limit gives `{error,
  timeout}` (`boids:timeout/0`).
- The id of a boid is a reference, and `boids:whereis/2` gives its
  process, on each node.
- `boids:snapshot/1` gives the boids in the order in which they came to
  the world: two runs that add the same boids give them in the same
  order, also when the ids are references. A boid keeps its place in the
  order when it moves to another node. This is a change: the order was
  not specified before. The world gives a number to each boid that
  comes, with no work at a step, and `snapshot/1` sorts the rows by that
  number (less than 1 microsecond for each boid).
- A world can be saved and loaded. `boids:export/1` gives all that a
  world has as one term, which `term_to_binary/1` writes to a file: the
  boids of all the nodes with all their state, their relations, and the
  facts of the world with their versions. `boids:import/2` starts each
  boid again with its module, its id and its state (`init/1` does not
  run), and gives the facts to all the nodes of the world. With `tick
  => manual` and seeds, 100 steps, a save, a load into a new world and
  100 steps give the same positions as 200 steps. A world on one node
  loads a save of a world on several nodes, and the opposite.
- Two runs with `tick => manual` and a seed for each boid give the same
  result. Before, the neighbors at the same distance from a boid came in
  the order of their ids. The ids that the library makes are
  references, and their order is not the same in each run, so a sum of
  floats over the neighbors could change in its last bit, and a chaotic
  scene then went another way. Now such neighbors come in the order of
  their offset, then of their velocity, group and data, and last of
  their id (`boids_space:near/3`).
- An export tells what it does not have (`not_saved`: a process of
  yours, a boid below a supervisor of yours) and what can fail after a
  load (`can_fail`). A boid with an anonymous function loads only on a
  node with the same code of the module of that function: use `fun
  Module:Function/Arity` for a rule of a boid that you save. A boid
  with a pid, a port or a reference in its state needs `handle_load/2`.
  `boids:import/2` tells which boids started, and which did not, with
  the reason. An export of another format gives `{error, {format,
  Number}}`, and an export with a grid or a field that this version
  cannot read gives `{error, {fact, Key}}`.
- The ways to a goal that moves (`boids_trail`): a field of the world
  that follows a player. It is calculated again only when the goal is in
  another cell, or when the grid of the world changed.
- `boids_boid:options/2` checks the options of a boid that does not
  exist, for example from a file: each option alone, and the options
  together.
- A message that changes only the key `state` of a boid between the two
  parts of `boids:step/2` does not stop the movement of the boid.
- The optional callback `handle_load/2` of `gen_boid`. It runs when a
  boid starts again from a save: it changes the state of a save of an
  older version of the module (the attribute `vsn`), and it makes again
  what a save cannot keep, for example a table of ETS.
- `boids_world:merge/2` gives facts with their versions to a world, on
  all its nodes: a world takes the facts of a save as the facts of a
  node that comes to it.
- A process with another behavior as a boid (`boids:join/2`,
  `boids:advance/3`).
- Steps of all the boids from one state of the world (`boids:step/2`),
  for tests, for games with one clock and for simulations that do not
  follow the clock. A step of 350 boids takes 2.5 ms on 4 processors,
  and 7.8 ms on 1 processor.
- A boid that stops with an error does not start again, so a boid with
  an error at each step cannot stop its world.
- The obstacles are in an index of cells, as the boids. A boid gets only
  the obstacles that it can reach (`boids_boid:reach/1`), so an obstacle
  far from the boids costs almost nothing: with 1,000 boids and 400
  obstacles, a step takes about 14 ms, and it took 128 ms before. This
  is a change: the key `obstacles` of `Seen` has only these obstacles,
  not all the obstacles of the world. `boids:obstacles/1` and
  `boids_space:env/1` continue to give all of them. A read finds an
  obstacle that moves one time (`boids_space:obstacles/3`).
- Only the process of a world writes the obstacles and the scale of the
  time (`boids_world:set/3`): `boids:set_obstacle/4`,
  `boids:remove_obstacle/2` and `boids:set_time_scale/2` send it one
  message, and the boids read with no message. This is a change: with
  the space of a world as the argument, these three functions wrote to
  the tables with no message before. A bad scale of the time now gives
  the error `badarg`.
- In a world on several nodes, the obstacles and the scale of the time
  are on all the nodes. A change is on each node that has a connection
  when its call returns, a node that comes later gets all of them, and
  after a split of the network all the nodes come to one value for each
  of them: the last change wins. The version of a change has a counter
  that is the time of the system, and never less than a counter that
  the node knows: all the nodes get the same value for each clock of
  each computer, and the last change in time when the clocks agree. An
  obstacle that was removed keeps a mark for some time
  (`boids:mark_time/0`, which can be `infinity`), so that an older
  change does not bring it back. The three functions that change them
  can give
  `{error, timeout}` when a node gives no answer.
  `boids_world:facts/1` gives the facts of a node with their versions.
  The specification is `specs/Facts.tla`.
- Specifications of the flows in TLA+ (`specs/`, `docs/specs.md`): the
  members of a world, a write against a read of its space (of the boids
  and of the obstacles), the step in two parts, and the move of a boid
  to another node, on two nodes and on three nodes. The tests check the models and the fault
  models with the native checker of Accord, and replay the process of a
  real world against `specs/Members.tla`.
- The processes of a world and of a boid have a label.
- The documentation: a short README, and pages of `docs/` by topic (a
  boid, a world, the walls, the fields of directions, two streams, a
  world on several nodes, the speed and the limits, how it works and the
  specifications, the development). A tutorial (`docs/tutorial.md`)
  builds a game, Penguin Trek, in 12 chapters: 11 scripts in the
  playground, each with one more part of the library, and then a Mix
  project with `gen_boid` modules, a game process and tests
  (`examples/tutorial/`). HexDocs has the README, the pages,
  the CHANGELOG and the LICENSE. The Hex package has the library and
  `docs/`, and not the examples or the files of their site.
- Games made with the library, in `examples/`: each game is a folder
  with its module, its page and its tests, and a site shows them in
  `/examples`, with a playground (`/examples/playground`). The home page
  of the site is the README, and `/docs/NAME` is the page
  `docs/NAME.md`: the app makes them HTML when it compiles (Earmark,
  only at the compile time). All the text of the home page, but its
  tables and its blocks of code, is boids: a hawk and a touch scatter
  the words, and the text forms again. The hawk follows the cursor, and
  flies around the blocks of code and the table of the rules. Each row
  of the table of the rules acts out its rule with that rule of the
  library: the rows on the screen take turns, a tap plays a row, and
  the pointer is the target of the rows with a target. The old
  addresses (`/showcases`, `/playground`) go to the new ones. The site
  runs on a computer and on Cloudflare Workers, and both deploys build
  from the root of the repository. The tests of the examples start each
  game with the library of the same commit.
  - Rock Patrol: a ship in a field of rocks, and drones that hunt it and shoot at it.
    Each hit damages the ship, and the last hit blows it up into pieces that are boids.
  - Long Flight: the rules of a flock are the cards of the person.
  - Last Seen: a thief in a market crowd, and police who know only what the witnesses saw.
  - Flock Lab: puzzles that teach programming to kids with rule blocks, and show
    the same program as Erlang and Elixir code.
  - Quiet Herd: a stealth game, where fear goes from deer to deer.
  - Living Land: species whose rule weights are genes.
  - Night Fold: a sheepdog brings the sheep into the fold before the wolves come.
  - Exit Plan: pillars and signs bring a crowd out of a hall with no crush.
  - Hive Guard: guard bees that each guard a post against waves of beetles.
  - Deep Reef: a predator against a school of fish that confuses it.
  - Duckling Line: a line of ducklings, each one follows the one before it.
  - Ant Trail: ants make a trail to food with a scent.
  - Tag Yard: children play tag, and the child that is "it" changes.
  - Firefly Field: fireflies that see each other come to flash together.
  - Swoop Wing: a formation shooter. Wings of swifts dive behind their leaders, and a
    wing that loses its leader scatters, then gets a new leader.
  - Hedge Run: a mouse eats the seeds of a hedge maze, and four cats hunt it, each in its own
    way: fields of directions that follow the mouse, `wander` and `pursue`, `follow`, and
    `evade` after a berry.
  - Caterpillar Drop: a chain shooter, where a hit splits a chain of segments, and
    the segment behind the hit becomes a head.
  - Crab Crossing: a race of crabs across lanes of fish, in one world that
    all the visitors of the page share.
  - Hill Fort: a tank battle for one or two players on one device, in a maze of hexagons.
    Squads of tanks with a leader (`leader`, a relation and `separation`) come to a fort;
    in their fields a wall is a cost, so a squad goes around a wall or breaks through it. A
    broken wall is a new grid, and only the fields that it changes are made again.
  - Ark Arena: an arena shooter with two sticks and a shake of the phone (`sense.js`). Packs
    of grunts (`pursue`, `separation`, `cohesion`), runners that `evade` the sight of the
    rover, splitters that start a smaller splitter with a relation to it (`leader`), and
    herds of goats that `flee` the hordes.
  - Spin Well: a tube shooter with a spinner. A lantern rides the rim of a well of 16
    lanes: a finger that circles the well, or the phone flat on a table as a dial, turns
    it. Flocks of beetles climb the lanes behind their leaders (`follow`, `leader` and a
    relation), a leader jumps out of the light and its flock follows it, bats flow to
    the dark lanes (`flow` with a field that is a function), and a creature at the rim
    walks along the rim to the lantern.
  - Sky Gallery: a light gun at a fair. Point the phone to move the sight, tap to fire, and
    turn the phone face down and up again to load the gun. Balloon drones dodge the sight
    (`dodge`), a shot scatters them (`flee`), and their leader holds its place (`arrive`)
    while they come back to it (`leader`). A flock with no leader wanders, and decoys come
    to the sight.
  - Bloom Guard: an arcade game with a trackball, in a garden. A flick spins the ball and
    the rain cloud glides on, a tap drops a shower, and a pinch sets its size. Swarms of
    locusts dive from the sky at the flower beds and the rain barrels on the ground
    (`seek`, `cohesion` in their swarm, `separation`), faster in each wave. A shower
    scatters a swarm (`flee`), the swarm forms again (`cohesion`, `arrive`) and dives
    again, and a shower washes the locusts that it covers. A bed that a swarm reaches is
    lost, and the barrels that stand fill the cloud.
  - Flock Wall: a brick breaker for the tilt of a phone. The wall is a flock of birds that
    hold their places (`arrive`). A hit scatters the birds near it (`flee` and `separation`,
    with `alignment` and `cohesion`), and the wall closes its gaps. A swipe as the ball meets
    the paddle curves the ball, with a rule of its own.
  - Swarm Table: a pinball for the controls of a phone (a pull on the plunger, a touch on
    each half of the field for the flippers, a shake to nudge the table). The ball has a
    physics of its own and checks its way along each step; swarms of wasps flee it, and
    build their nests again with `arrive` and `cohesion`.
- A controller (the Gamepad API) plays each game with keys: the site maps it to the keys of
  the game (`examples/priv/assets/gamepad.js`), with a second controller for player 2.
- A game of the site can use the gestures and the motion of the person
  (`examples/priv/assets/sense.js`): the tilt, the heading, the aim and a shake of the
  phone, face down, and gestures with many fingers (a tap, a drag, a flick, a pinch, a
  twist, a spin, a pull, two sticks), in the directions of the world. Each input has a
  way with the mouse and the keys, and the sticks come from a controller too (the left
  stick also moves the aim). A game can take no motion of the phone (`motion: false`): its
  tilt then comes from the keys, the mouse and a controller. Shift and a click is a tap of
  two fingers, and in a game with no heading the wheel alone is a pinch. The tilt tells
  the input that moved it last (`tilt.from`), and in a game with no sticks the left stick
  of a controller gives the tilt. The spin follows its finger also while other fingers
  touch the field, and an input of `use` with `false` gives its events with no part in the
  line of the controls. A check in Chromium with fake sensors runs in CI
  (`examples/sense_check.js`).
- Code forks: the button Fork of a game opens the core of the game as a script in Erlang or in
  Elixir in the playground. Each game of the site has a fork. The visitor changes the code
  and runs it, through a restricted evaluation with an allowlist (`erl_eval`, and Elixir
  expanded to the same Erlang forms), with budgets of time, reductions and memory. A fork runs
  only where the VM is the visitor's own (GitHub Pages, or `BOIDS_FORKS=code`); on Workers, the
  button goes to GitHub Pages. A link of Share has the code, and does not run it before Run.
- A fork can use the gestures and the motion of `sense.js` (the key `sense`): `Tick` has the
  values and the events of the inputs, and `Seen` has the values. The server checks each
  message of the page: only the inputs of the fork, numbers in their ranges, points in the
  box, and 16 events at most. On a phone, the field of such a fork shows no keys, as the page
  of its game (`scene.showKeys(true, false)`). The playground draws grids of squares and of
  hexagons, with a shade for the costs of the cells, and the new grids after a step changes
  them. The shapes of the games are in `examples/priv/assets/shapes.js`, for their pages and
  their forks.
- On a phone in portrait, the site turns the world of a game by 90
  degrees, so that all of it shows on the tall screen. The keys, the
  readings and the message of the game are on the field. A check of
  each page on a phone runs in CI (`examples/phone.js`).
- A scene of the site keeps its place in the limit of the scenes only
  while its visitor sees the page. The page stops its scene when the
  visitor leaves the page or hides it, and starts a new scene when the
  visitor comes back. The scene of a page that is gone stops in 30
  seconds at most. A visitor above the limit waits in a line, and gets
  a scene when a scene stops.
- A scene can be one world that all the visitors of its page share
  (`BoidsExamples.World`): it takes one place of the line, and stops
  after its last visitor. Its page checks each message, and a bad
  message closes the socket. On GitHub Pages, the page of Crab Crossing
  connects to the shared world of the site on Workers (the option
  `server` of `Boids.scene`).
- The site is also a static site on GitHub Pages
  (`https://sntran.github.io/boids/`), where the app runs in the browser
  of each visitor (`beam.com --target wasm32`): each visitor has a VM of
  their own, so the scenes of the visitors share no limit. The pages put
  the base path of the VM before their addresses (`BoidsExamples.Page`).
- The examples draw animals (birds, sheep, dogs, wolves, fish, deer,
  foxes, bees, beetles, ants, ducks, fireflies and people) on a ground
  of grass, water, sand, a floor or night.
- Notebooks on the site (`examples/notebooks/`, `/notebooks/NAME`): a
  page of text with cells of Elixir or Erlang code, and one live world
  beside the text. A cell keeps its variables for the cells below it,
  `:boids.start_world/1` starts the world of the page, and the first
  cell, `Mix.install([{:boids, "~> 0.1"}])`, makes the notebook a
  complete script for a computer too. The first notebooks are the
  chapters 1, 2 and 3 of the tutorial. The code of the site uses the font FIFO Code, which
  colors Elixir, Erlang and shell by itself, also while the reader
  types.
- The reader of a notebook can change each cell and add cells. The
  changes stay in the browser, with a button that puts back the code of
  the file. A cell that uses a variable that changed above it says so,
  and the text that a cell writes (`IO.puts/1`) shows above its value.
  In the VM of the browser (GitHub Pages), a cell has no allowlist: it
  can use all of Erlang and Elixir, with the same budget. On a
  computer, the cells keep the allowlist.
- All the 12 chapters of the tutorial are notebooks. A cell starts the
  game of its world with `Notebook.game(World, Game, Steps)`: the steps
  of a fork, with the readings, the message, the marks and the zones
  on the page. The header of a notebook can have `draw`, as a fork, and
  the page draws the grids of the world. The notebook of chapter 12
  makes the modules of the boids and the process of the game, in the
  VM of the browser.
