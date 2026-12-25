# The fields of directions

A field of directions (`boids_field`) tells each boid the direction of
the shortest way to a goal, around the walls of a grid. The first
parts, "The ways of a world" and "Ways on hexagons", tell how to use a
field. The other parts tell how the library makes a field, why it makes
it in this way, what the measurements are, and what a field cannot do.
The last part, "A grid of hexagons", tells how the walls of a grid of
hexagons work, and how a field on hexagons is made.

## The ways of a world

The rule `seek` goes straight to a target, through the walls. A field
of directions (`boids_field`) has, for each place of a grid, the
direction of the shortest way to a goal, around the walls. One field
leads all the boids that go to the same goal, so its cost does not
change with the number of the boids.

```erlang
%% A land of 40 x 30 with a wall, and a door of two cells in the wall.
Land = boids_grid:new(#{
    size => {40, 30},
    blocked => [{20, J} || J <- lists:seq(0, 29), J =/= 14, J =/= 15]
}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {40, 30}}, defaults => #{grid => land}}),
ok = boids:set_grid(World, land, Land),
%% The ways to the cell {35, 5}, at the other side of the wall. With the
%% margin, a way keeps away from the wall where it has room.
ok = boids:set_field(World, exit, boids_field:new(Land, [{35, 5}], #{margin => [3, 2]})),
{ok, _People} = boids:populate(World, 30, #{
    area => {{2, 2}, {15, 28}},
    rules => [{flow, 1.0, #{field => {named, exit}}}, {separation, 1.5, #{radius => 0.7}}]
}),
%% The door closes, and another door opens: new walls, and new ways.
Closed = boids_grid:set_cost(Land, [{20, 14}, {20, 15}], blocked),
Land2 = boids_grid:set_cost(Closed, [{20, 3}, {20, 4}], 1),
ok = boids:set_grid(World, land, Land2),
ok = boids:set_field(World, exit, boids_field:new(Land2, [{35, 5}], #{margin => [3, 2]})).
```

- **A field comes from a grid and its goals:** `boids_field:new(Grid,
  Goals)`, with one goal cell or more. With more than one goal, each
  place has the way to the goal that costs the least: all the exits of
  a house, or all the cells of a region.
- **The world keeps fields by name,** as it keeps grids:
  `boids:set_field/3`, `boids:remove_field/2`, `boids:field/2`. The rule
  `{flow, Weight, #{field => {named, Name}}}` reads the field. There is
  one copy of a field for all the boids of a node. A boid keeps the
  field that it read, and reads it again only after a change.
- **On several nodes, each node has all the fields.** A field is a fact
  of the world, as a grid: a change is for all the nodes, a node that
  comes later gets the fields, and after a split of the network the
  last change of a field wins on all the nodes (see
  [A world on several nodes](nodes.md)). A boid that moves to another node goes on to its goal there.
- **A new field for the same name changes the ways** for all the boids,
  from their next step: after a door opens, for example. The
  calculation is not in the process of the world: `boids_field:new/2`
  runs in the process that calls it, so a large field does not stop the
  world.
- **For a goal that moves, use a trail** (`boids_trail`): the ways to a
  player, or to the last sheep. Give it the places of the goals at each
  tick of your game. It makes a new field of the world only when a goal
  is in another cell, or when the grid changed: see
  [A goal that moves](#a-goal-that-moves).
- **The directions are at each angle.** A search from cell to cell gives
  only 8 directions, and all the boids then go on the same 8 lines. The
  library solves the eikonal equation on the grid. In the measurements,
  the ways of a field are 1 to 2 % longer than the shortest ways, and
  the ways of a search of 8 directions are 5 to 6 % longer (see
  [The quality of the ways](#the-quality-of-the-ways)).
- **Near a wall, the direction goes to the center of the next cell.**
  A boid keeps half a cell from a wall where it can, it goes around a
  corner and not across it, and it stays in the middle of a narrow way.
- **A cell has a cost** (`boids_grid`): a way goes around a swamp when
  that costs less.
- **The option `margin` keeps the ways away from the walls.** The
  shortest way goes along the walls and around the corners with no
  distance from them, and the boids of all the directions come to the
  same corners. With `#{margin => [3, 2]}`, the cost of an open cell at
  1 cell from a wall is multiplied by 3, and at 2 cells by 2 (the
  distance is in 8 directions, and the sides of the grid are walls). A
  way then keeps away from the walls where it has room, and goes
  through a door of one cell as before. In a measurement, the ways are
  4.5 % longer on average. `examples/bridge.exs` has this margin for
  its water.
- **`boids_field:distance/2`** gives the cost of the way from a place to
  its goal, or `infinity` for a place with no way. A way across one
  cell with the cost 1 costs 1. It is not exactly the cost of the
  shortest way: in the measurements it is 0 to 8 % more. With a
  margin, the cost has the margin in it.
- **`boids_field:path/2`** gives the points of the way from a place to
  its goal: for one boid with the rule `follow`, for a picture, or for
  the length of a way.
- **A field does not limit a boid.** Another force can push a boid
  into a wall, or out of the grid. There, `boids_field:direction/2`
  goes to the nearest open cell with a way (at 3 cells or less), so the
  boid comes back. For a hard limit, use the option `grid` with the
  same grid, as in the example.
- **The option `limit` makes a field for the goals that are near.**
  With `#{limit => 40}`, a place with a cost of more than 40 to the
  goals has no way, and the field has only a window of the grid around
  the goals. The limit is a cost, in the unit of `distance/2` (a cell
  with the cost 1 costs 1), and not a distance in the world. In the
  limit, the directions, the costs and the ways are those of a field
  with no limit. The window is the box of the cells that the march
  reaches: the march starts on a small window, and a side of the window
  moves out when the march comes near it. Goals far apart give a large
  window: make a field for each group of goals that are near each
  other. A large cost near the goals makes the march go farther, but
  walls stop it: on a map of 250 x 3,300 cells, banks of the cost 96
  near the goal make a field of 5 ms take 58 ms (see
  [A large map and a door](#a-large-map-and-a-door)).
- A grid of 200 x 200 cells gives a field in about 40 milliseconds, and
  a field is 6 bytes for each cell. A read of a direction takes 0.3
  microsecond. On a map of 250 x 3,300 cells, a field with no limit
  takes about 1 second of one processor, and a field with
  `limit => 40` some milliseconds. A door (`boids_grid:set_cost/3`)
  takes about 1 millisecond there.

### A goal that moves

A field has cells as its goals, so a goal that moves needs a new field
in each new cell. A trail (`boids_trail`) makes these fields:

```erlang
Land = boids_grid:from_rows([
    ".........",
    "....#....",
    "....#....",
    "....#...."
], #{}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {9, 4}}, defaults => #{grid => land}}),
ok = boids:set_grid(World, land, Land),
{ok, cat} = boids:add(World, #{id => cat, pos => {7.5, 3.5}, rules => [{wander, 1.0}]}),
{ok, _Dog} = boids:add(World, #{pos => {1.5, 3.5}, rules => [
    {flow, 1.0, #{field => {named, to_cat}}},
    {pursue, 0.5, #{target => {boid, cat}}}
]}),
Trail0 = boids_trail:new(World, to_cat, #{grid => land, limit => 40}),
%% At each tick of your game, with the trail of the last tick:
{ok, #{pos := Pos}} = boids:lookup(World, cat),
Trail1 = boids_trail:lead(Trail0, [Pos]).
```

- **A call with no change costs 2 microseconds,** on each grid: the
  trail compares the cells of the goals and the grid with those of its
  last field.
- **Use the option `limit`.** With `limit => 40`, a new field takes 4
  to 5 ms on a grid of 100 x 100, 200 x 200 or 250 x 3,300 cells (10 %
  of them blocked). With no limit, it takes 7, 36 and 770 ms.
- **In the cell of the goal, the field gives no direction.** The rule
  `pursue` of the example leads the dog there.
- **A goal in a wall** counts as the nearest walkable place. With an
  empty list of goals, the world has no such field, and the rule `flow`
  gives no force.
- **In a world on several nodes,** the process that has the trail makes
  the field, and each node gets it. Use one trail for one name.

### Ways on hexagons

`boids_field:new/2` makes a field on a grid of hexagons too, with a
march of its own: on the triangles between the centers of three
neighbors. The functions and the rule `flow` are the same:

```erlang
%% Pointy hexagons with a river of one row, and a bridge of one hexagon.
Map = boids_grid:from_rows([
    "............",
    "............",
    "#####.######",
    "............",
    "............"
], #{shape => {hex, pointy, odd}}),
{ok, World} = boids:start_world(#{bounds => boids_grid:bounds(Map), defaults => #{grid => land}}),
ok = boids:set_grid(World, land, Map),
ok = boids:set_field(World, exit, boids_field:new(Map, [{10, 4}])),
{ok, _People} = boids:populate(World, 10, #{
    area => {{0.0, 0.0}, {12.0, 1.5}},
    rules => [{flow, 1.0, #{field => {named, exit}}}, {separation, 1.5, #{radius => 0.7}}]
}).
```

- **The unit is the width of a hexagon:** a way across one hexagon with
  the cost 1 costs 1.
- **The options `exact` and `margin` are in rings of hexagons:** with
  `#{margin => [3, 2]}`, the cost of a neighbor of a blocked hexagon is
  multiplied by 3, and of a hexagon at 2 rings by 2. `limit` is a cost,
  as on squares.
- **The directions are at each angle:** in open land, the direction is
  the straight line to the goal to 0.3 degrees on average, and the cost
  is the straight distance to 0.8 %.
- **Near a wall, the direction goes to the center of the next cell:**
  the steepest way down, to a neighbor or to the cell across a corner
  between two cells with a way. A way along a wall goes straight.
- **The ways are near the shortest ways:** on maps with random walls,
  `distance/2` is 1.5 % more than the cost of the shortest way on
  average, and `path/2` is 2.1 % longer. Around a corner of a wall, a way
  loses up to about a width, as on squares. So "at most 5 %" is for each
  way 5 % of its length and 1 width more. 3 of 15,017 ways of `path/2`
  were not in that bound, by 1.23 widths at most (on squares, 15 of
  3,799 ways, by 2.3 cells) (see
  [The measurements of the field on hexagons](#the-measurements-of-the-field-on-hexagons)).
- **A field on hexagons is small:** on the map of 61 x 59 hexagons of
  `examples/hexes.exs`, a field takes about 3 milliseconds. On the
  squares of 0.25 of the width of a hexagon of the workaround (246 x 206
  squares), it takes 46 milliseconds. A field of 200 x 200 hexagons
  takes about 1.3 times the time of a field of 200 x 200 squares.

`examples/hexes.exs` has the scene of issue 19 with a field for each of
12 goals: `mix run examples/hexes.exs`. 350 boids with the option `grid` walk
for 60 s, and 83 % of them come to a goal. On the grid of hexagons, no
position is in a hexagon of water. On the squares of the workaround,
with fields on the squares, 0.19 % of the positions are.

## What a field is for

Many boids with the same goal need the same answer: at each place, the
direction to the goal. A search of a way for each boid costs more with
each boid. A field costs the same for one boid and for 10,000 boids: it
has the answer for each cell of the grid, and all the boids read it.
Games use this for large crowds ("flow field pathfinding").

The parts are the same in all the sources (see "The sources"):

1. **The costs.** Each cell of a grid is blocked, or open with a cost
   (`boids_grid`).
2. **The values.** From the goals, the cost of the way to the nearest
   goal goes out to each cell.
3. **The directions.** Each cell gets the direction down the values.
4. **The read.** A boid mixes the directions of the cells around its
   position (`boids_field:direction/2`), and the rule `flow` makes a
   force of it.

## The values: the eikonal equation

The simple way to get the values is a search from cell to cell
(Dijkstra), with steps to the 8 cells around a cell. Its values are the
lengths of ways that have only 8 directions. In open land, such a way
is to 8 % longer than the straight line, and the directions down these
values are one of 8: all the boids go on the same 8 lines.

The library solves the eikonal equation instead: `|grad T| = cost`. `T`
is the cost of the way to the nearest goal, and the equation tells that
`T` grows by the cost of the cell for each unit of distance, in each
direction. On the grid, the value of a cell comes from the smaller
neighbor of each axis, `A` and `B`:

    (T - A)^2 + (T - B)^2 = Cost^2

When one of the two is too large for this (or is a wall), the value
comes from the other alone: `T = A + Cost`. This is the method of fast
marching (first order). The values are near the straight distances, so
the directions down the values are at each angle.

A value never comes from a larger value. Fast marching uses this: it
takes the cells in the order of their values, with a heap. A heap is
slow in Erlang, and the library does not use one:

- **Buckets.** A bucket has the cells with a value in one half of the
  least cost of the grid. The buckets go in their order. A cell that
  gets a smaller value goes in the bucket of that value again, so the
  values come to the solution of the equation: the result is the same
  as with a heap.
- **Each smaller value is a change.** The equations have one solution,
  and the march comes to it in each order of the cells. A first version
  did not take a change of less than 1/4,096 of the least cost. Then
  the result changed with the order of the cells, and the error grew
  along a long way: on a map of 250 x 3,300 cells, to 0.02 of a cell,
  in 646,065 cells. To take each change costs no time.
- **An array that a function can change.** The values are integers in an
  `atomics` (a cost of 1 is 65,536). The costs are in a tuple. The two
  have one more cell on each side of the grid, so the code has no test
  of the sides.
- **A neighbor with a smaller value is not calculated again.**

### The start

The equation has its largest error at a goal, where the values go out
in all the directions from one point: the first cell across a corner
gets 1.71, and the straight distance is 1.41. But near a goal, most
values are known with no equation. Where the straight line from a cell
to the goal is in open cells of one cost, the value is the distance
multiplied by that cost. The cells at 8 cells or less from a goal (the
option `exact`), with such a line, start with that value, and with the
direction straight to the goal. A cell has such a line when all the
cells of the rectangle between it and the goal are open with the cost
of the goal.

With many goals, the start is smaller: its cells are 16,384 at most for
all the goals.

## The directions

- A cell that kept its value of the start goes straight to its goal.
- Each other cell goes down the values: on each axis, the slope to the
  smaller neighbor (when it is smaller than the cell). These are the
  neighbors that gave the cell its value.
- A blocked cell has no value. Thus a direction does not go into a
  wall.
- A direction between two axes goes across a corner of the cell. When
  the cell across that corner is blocked, the direction goes along one
  axis. The equation uses only the 4 cells beside a cell, so a way
  between two blocked cells that touch at a corner does not exist.

## The read

`boids_field:direction/2` gives the direction at a position:

- **In open land** (the 4 cells around the position are open), the mean
  of their directions, each with a weight for its distance. The
  direction is smooth from cell to cell.
- **Near a wall** (one of the 4 cells is blocked, or is across the
  corner of a blocked cell), the direction from the position to the
  center of the next cell of the way.

The second rule is necessary for boids, which have a velocity. The
shortest way goes around a corner with no distance from it. A boid that
follows it touches the corner, and a boid that comes fast goes into the
wall. The center of the next cell is half a cell from the walls, and a
boid that is not in the middle of a narrow way goes back to the middle.
In the example of the bridge (below), the boids of the mode `through`
went into the water in 1,667 steps without this rule, and in 0 steps
with it.

A position is not always in an open cell with a way:

- **In a blocked cell, and outside the grid,** the direction goes to the
  center of the nearest open cell that has a way to a goal. The
  function examines the cells at 3 cells or less on each axis (49
  cells). When none of them has a way, the direction is zero. A field
  does not stop a boid at a wall (see "The limits"), so a boid can be
  in a blocked cell: this direction brings it back to the way.
- **In an open cell with no way to a goal** (a room with no door), and
  out of the limit (see "The limit"), the direction is zero.
- **In the cell of a goal,** the direction is zero.

`boids_field:has_way/2` tells if a position is in an open cell with a
way.

`boids_field:distance/2` gives the value at a position: the mean of the
values of the cells around it that have a way. It is `infinity` in a
blocked cell, in an open cell with no way, out of the limit, and
outside the grid.

`boids_field:path/2` goes down the field in steps of half a cell, and
gives the points where the way turns.

The rule `flow` reads the direction at the place where the boid will be
after the time `predict` (half a second). When that place has no way (a
wall, a place out of the grid) or is the goal, it reads the direction
at the position of the boid.

## The margin

The shortest way goes along the walls and around the corners with no
distance from them. That is bad for a crowd: the boids touch the walls,
and the boids of all the directions come to the same corners. The
option `margin` of `new/3` makes the cells near a wall cost more:

    boids_field:new(Grid, Goals, #{margin => [3, 2]})

The cost of an open cell at 1 cell from a wall is multiplied by 3, and
at 2 cells by 2. A way then keeps away from the walls where it has
room. Where it has no room (a door of one cell), it goes through as
before: each way through the door pays the same.

The decisions:

- **The distance to a wall is in 8 directions:** a cell that touches a
  blocked cell at a side or at a corner is at 1 cell. With 4
  directions, the cell across the corner of a wall is at 2 cells, and
  the ways go around a corner too near to it. The corners are the
  places where the streams meet, so they need the margin most.
- **The sides of the grid are walls.** A place outside the grid is
  blocked (`boids_grid:walkable/2`), and a boid with the option
  `grid` cannot go there. Thus a way keeps the same distance from a
  side as from a wall.
- **The number multiplies the cost of the grid.** A cell of a swamp near
  a wall costs more than a cell of a road near a wall.
- **A goal cell near a wall keeps its margin.** The value of a goal is 0
  with each cost. Only the cells around the goal cost more, so a way
  comes to a goal at a wall from the open land, and not along the wall.
- **`distance/2` gives the cost with the margin.** It is then more than
  the length of the way. For the length of a way, use `path/2`.

The margin makes the ways longer. In the land of 100 x 100 cells of
the table of the time (10 % of the cells blocked, 361 starts), the ways
with `[3, 2]` are 4.5 % longer on average than with no margin (95 % of
them less than 11.5 % longer, the largest 27 %).

## The limit

A field with no limit has a value for each cell of the grid, and its
time is in proportion to the cells of the grid. Many goals are near the
boids that go to them: the end of a queue, the door of a room, a target
that moves. The option `limit` of `new/3` stops the march at a cost:

    boids_field:new(Grid, Goals, #{limit => 40})

- **The limit is a cost, in the unit of `distance/2`:** a way across one
  cell with the cost 1 costs 1. It is not a distance in the world. With
  cells of 0.25 and the cost 1, `limit => 40` is 40 cells, 10 units of
  the world; with the cost 2, it is 20 cells. A cell with a cost not
  more than the limit has a way; a cell with a larger cost has no way,
  as a room with no door.
- **The field has only a window of the grid:** the box of the cells
  that the march reaches, and 5 cells more on each side (for the
  direction out of a blocked cell). The march goes to
  `Stop = Limit + 2 * Most`, where `Most` is the largest cost of the
  window of the march, with the margin (rule 2 below).
- **The march starts on a small window, and the window grows where the
  march goes:** the first window has the cells at
  `(Limit + 2 * F * C) / C + 5` cells or less from a goal on each axis,
  where `C` is the least cost of the goals and `F` the largest factor of
  the margin. A cell out of the window of the march is a wall for the
  march. When a cell with a value of not more than `Stop` has less than
  5 cells between it and a side of the window (a side that is not a
  side of the grid), that side moves out, and the march starts again.
  When no such cell is near a side, each cell with a value of not more
  than `Stop` on all the grid is in the window, with the same value
  (the reason is in the comment of `grow/7` in `src/boids_field.erl`).
- **A side moves out by an estimate:** from the least value `V` near the
  side, the march can go `(Stop - V) / Least` cells more, where `Least`
  is the least cost of the window. The side moves out by that and 5
  cells more, and its distance from the goals becomes at least 2 times
  larger, so the marches are few. A value grows by `Least` or more from
  cell to cell, so a side at `Stop / Least + 5` cells from the goals is
  always far enough, and a side does not move out past that. Before the
  first march, a side goes to that distance when it is not more than 2
  times as far. If the march on the smaller window passes, it saves
  only the costs of some cells (the march has the same cells). If it
  fails, as in open land, all its work is lost.
- **The margin of a cell needs the walls near it,** so the margin is
  calculated on a rectangle with `length(Margin)` cells more on each
  side of the window of the march.
- **Goals far apart give a large window:** the window is one rectangle,
  up to all the grid. Make a field for each group of goals that are near
  each other.
- **A large cost near the goals makes the march go farther:** `Most`
  counts 2 times, and the margin multiplies it. Walls that stop the
  march keep the window small. On the map of issue 18, a field with
  `limit => 40` and `margin => [3, 2]` takes 4.6 ms. When the banks of
  the water have the cost 96, the march goes to 616, and a straight line
  of the cost 1 goes 616 cells: a window of 250 x 631 cells and 122 ms
  with the rule before. But the bank of the next band of water stops
  the march: 2 marches (103 x 61 cells, then 250 x 231 cells), a field
  of 250 x 124 cells, and 58 ms (see "A large map and a door"). In open
  land, nothing stops the march: give the cells near the goals a small
  cost for a fast field.

In the limit, a field is the field with no limit: a position in a cell
in the limit has the same `direction/2`, `distance/2` and `path/2`.
Four rules make this exact:

1. **The march takes each smaller value.** The equations have one
   solution, and the march comes to it in each order of the cells. The
   cells of a window have other numbers, and another order, than the
   cells of all the grid.
2. **The march goes past the limit,** to the limit and 2 times the
   largest cost of the window of the march. A cell beside a cell in the
   limit (on a side, or across a corner) is in that window, so its cost
   is not more than that largest cost. It has a value of not more than
   `Stop`, so it has its exact value and direction. `direction/2` and
   `distance/2` then have the same mean of 4 cells at the edge of the
   limit. Such a cell has no way of its own.
3. **`path/2` can step across a cell beside the limit:** its steps of
   half a cell can go out of the cells of the limit for a moment, as
   with no limit.
4. **The window has the least cost of the grid.** The values are
   integers on the scale of the least cost of the window of the last
   march (a cost of 1 is 65,536). When the grid has a cheaper cell out
   of that window, the scale is another, and the values are the same to
   about 1/100,000: in a test with a region of the cost 0.5 out of the
   window, the costs differed by 4.9e-6 of their value, and the
   directions by one step of 1/127.

Out of the limit, a place has no way: the direction is zero, and
`distance/2` gives `infinity`. In a blocked cell, the direction goes to
the nearest cell in the limit, at 3 cells or less. A boid at the edge
of the limit does the same steps as with no limit: the tests compare
the two, step after step.

## The measurements

The computer: 4 virtual processors (Intel Xeon, 2.1 GHz), Erlang/OTP 29
with the JIT. The computer had other work during the measurements (a load of
2.6 to 3.7), so the times on a computer with no other work are smaller.

### The quality of the ways

Land of 64 x 64 cells, one goal, 300 starts. An agent follows the
direction of the field in steps of 0.2 of a cell. The table has how
much longer its way is than the shortest way: the mean, and the value
that 95 % of the ways are below. The shortest way is from a search in a
graph of the corners of the blocks that see each other.

| Field | Open land | 14 blocks | Rooms with doors |
|---|---|---|---|
| A search of 8 directions, the mean of 4 cells | +4.6 % (+7.7 %) | +5.1 % (+8.2 %) | +5.9 % (+7.7 %) |
| `boids_field:direction/2` | +0.01 % (+0.02 %) | +1.0 % (+3.2 %) | +1.7 % (+3.3 %) |
| `boids_field:path/2` | 0.0 % (+0.01 %) | +1.1 % (+3.5 %) | +1.9 % (+4.0 %) |

In open land, the angle between the direction and the straight line to
the goal (2,000 places at more than 2 cells from the goal): 0.4 degrees
(mean), 1.1 degrees (95 %), 2.5 degrees (largest). With a search of 8
directions: 21 degrees (mean), 44 degrees (largest).

No agent went into a wall, and each agent came to the goal.

### The distance

`distance/2` against the cost of the shortest way, at the 300 starts:

| Land | Mean | From | To |
|---|---|---|---|
| Open land | +0.7 % | 0.0 % | +1.3 % |
| 14 blocks | +2.5 % | -1.4 % | +7.8 % |
| Rooms with doors | +3.6 % | -1.1 % | +7.3 % |

The value is the solution of the equation on the grid, and not the
cost of the shortest way. Around a corner, it is some percent more. The
mean of 4 cells can make it 1 % less. A search of 8 directions gives 5
to 8 % more.

### The time

`boids_field:new/2`, one goal, 7 to 10 % of the cells blocked:

| Grid | Time | Size of the field |
|---|---|---|
| 200 x 200 cells | 38 to 48 ms | 234 KB |
| 500 x 500 cells | 0.30 to 0.35 s | 1.5 MB |
| 1,000 x 1,000 cells | 1.5 to 2.0 s | 5.9 MB |

For 200 x 200 cells, the calculation is 2.5 million reductions. The
same equation with a heap (`gb_sets`) took 160 ms in a first version,
and a search of 8 directions with a heap and a map took 90 ms.

The option `margin` adds work: with `[3, 2]`, the calculation is 2.9
million reductions for 200 x 200 cells (54 to 57 ms), and 0.38 to 0.43
s for 500 x 500 cells.

The time is in proportion to the number of the cells, and it does not
change much with the number of the goals. A test of the library counts
the reductions, which do not change with the other work of the
computer.

### A large map and a door

The map of issue 18: 250 x 3,300 cells (825,000 cells) of 0.25, with a
band of water of 20 rows each 100 rows, and a bridge of 4 cells in each
band. A door is a second bridge of 4 cells: 80 cells change. The
computer had a load of 13 to 27 (other work on 4 processors), so each
time is the least of 5 to 9 runs, with the reductions. The rows of
`limit` were measured again with a load of less than 1.5: each time is
the least of 3 times 9 runs. The windows are those of the marches (in
their order), and of the field when it is smaller.

| Work | Time | Reductions |
|---|---|---|
| `boids_field:new/2`, one goal | 1.1 to 1.3 s | 46 million |
| `boids_field:new/3`, `margin => [3, 2]` | 1.6 s | 55 million |
| `boids_grid:set_cost/3`, the door | 0.8 ms | 30,000 |
| `boids_field:new/3`, `limit => 40` (1 march, 95 x 57 cells) | 2.7 ms | 220,000 |
| the same, with `margin => [3, 2]` (1 march, 103 x 61 cells; a field of 103 x 42 cells) | 4.6 ms | 340,000 |
| `limit => 100` (1 march, 215 x 117 cells) | 16 ms | 1.1 million |
| `limit => 40`, 10 goals in a row (1 march, 248 x 57 cells) | 9.6 ms | 580,000 |
| `limit => 40`, banks of the cost 96 (2 marches, 95 x 57 and 250 x 57 cells) | 9.8 ms | 710,000 |
| the same, with `margin => [3, 2]` (2 marches, 103 x 61 and 250 x 231 cells; a field of 250 x 124 cells) | 58 ms | 3.2 million |

The banks are the open row on each side of each band of water: 16,500
cells with the cost 96. With the margin, a bank beside the water costs
3 times 96. With the rule before (a window from a straight line of the
least cost), the same rows took 3.0 ms, 4.7 ms, 16 ms, 10 ms, 26 ms
(250 x 247 cells) and 122 ms (250 x 631 cells). With banks of the cost
16: 5.6 ms (1 march, 155 x 87 cells) and 23 ms (2 marches, 103 x 61
and 250 x 112 cells), and before, 6.3 ms and 27 ms. The time follows
the cells of the windows of the marches.

The worst scene for this rule is a cell of a larger cost beside the
goal in open land, when the straight line of the least cost goes a
little more than 2 times as far as the first window: the first march
comes near all its sides, and it is lost. With a cell of the cost 25
beside the goal on this map, the field with `limit => 40` takes 14 ms
(2 marches, 95 x 57 and 191 x 105 cells), and 12 ms with the rule
before. In open land of 400 x 400 cells: 36 ms, and 34 ms before. With
the cost 24, the first window goes to the straight line before the
march: 1 march, and 29 ms in the open land (31 ms before).

Of the 1.1 s of a field with no limit, the march is 344 ms of processor
time, the two binaries of the field 177 ms, and the costs of the grid
as a tuple 101 ms; the margin adds 123 ms. On grids of 250 x 200, 800,
3,300 and 13,200 cells, a field with `limit => 40` has the same
reductions: its time does not change with the size of the grid.

Before, `set_cost/3` counted the open cells of all the grid again: 63
ms and 1.67 million reductions for the door. Now it counts only the
cells that change. A grid in tiles (a binary for each tile of 32 x 32
cells) changes in 0.16 ms, but each boid that reads the grid again
after a change then copies a reference for each tile: 34 microseconds
and 7,495 words for 832 tiles, against 0.6 microsecond and 25 words for
one binary. So a grid stays one binary.

### The read

- One read of `direction/2` takes 0.3 microsecond.
- A field is two binaries: a float of 32 bits for the value of each
  cell, and two bytes for its direction. A binary is not copied from
  process to process.
- A boid keeps the field that it read, and reads it from the table of
  its world again only after a change (`boids_space:named/3`,
  `specs/Kept.tla`). With 1,000 boids and a field of 200 x 200 cells, a
  step has the same number of garbage collections with the field and
  with a vector as the option `field`, and the time of a step is the
  same in the limits of the measurement.
- In a world on several nodes, a field is a fact of the world, as a
  grid: `boids:set_field/3` sends it to each node, and a node that comes
  later gets it (`specs/Facts.tla`). A boid that moves to another node
  finds the field there. A change of a field sends all the value to
  each node: on the map of 250 x 3,300 cells, `set_field/3` sends
  4.95 MB to each other node (at least 40 ms on a network of 1 Gbit/s).
  A field with `limit => 40` is 32.6 KB. The grid of that map is
  0.9 MB with walls and open cells (`set_grid/3`), and a change of some
  of its cells is about 200 bytes (`boids:set_terrain/4`).

### The example of the bridge

`examples/bridge.exs` has 30 boids that go across a river on a bridge,
there and back, for 120 seconds. Before this module, the script had a
search of 8 directions of its own. The script now makes its two fields
with `margin => [3, 2]`.

The scene is chaotic: a change of 0.000000001 in the start of the boids
gives other numbers. So the table has the trips as the mean of 10 runs
with different random numbers. In brackets is the spread of one run
(the standard deviation). A difference between two means that is
smaller than the spread of one run tells nothing.

| Mode | Bridge | Search of the script | `boids_field`, no margin | `boids_field`, `margin => [3, 2]` |
|---|---|---|---|---|
| `through` | 1 cell | 210 | 210 | 210 |
| `through` | 2 cells | 210 | 210 | 210 |
| `spacing` | 1 cell | 62 (5) | 70 (5) | 76 (9) |
| `spacing` | 2 cells | 148 (4) | 140 (4) | 142 (1) |
| `blocked` | 1 cell | 22 (4) | 29 (7) | 27 (6) |
| `blocked` | 2 cells | 134 (6) | 112 (7) | 130 (6) |
| `ways` | 1 cell | 179 (3) | 178 (3) | 185 (1) |
| `ways` | 2 cells | 187 (2) | 189 (2) | 188 (1) |
| `grid` | 1 cell | 79 (12) | 89 (6) | 103 (10) |
| `grid` | 2 cells | 146 (2) | 131 (6) | 143 (3) |
| `walls` | 1 cell | 70 (10) | 87 (8) | 92 (8) |
| `walls` | 2 cells | 136 (6) | 124 (3) | 137 (3) |

(The mode `through` has 3 runs. Its boids go through each other, so
each run has the same trips.)

The shortest way between the two ends of the trip is one line, around
one corner at each end of the bridge. With a field and no margin, the
boids of the two directions go on that same line, and they are in the
way of each other: on the bridge of 2 cells, the modes `blocked`,
`grid` and `walls` have 9 to 16 % fewer trips than with the search
of the script. A search of 8 directions has many ways with the same
cost, so its boids use all the width of the bridge.

The margin moves the ways away from the corners of the water. On the
bridge of 2 cells, the trips are then the same as with the search of
the script. On the bridge of 1 cell, the modes with a hard limit that
lets a boid slide (`grid`, `walls`) have 30 % more trips than with
the search of the script. See "The limits".

The mode `spacing` has no limit: `separation` pushes boids into the
water. The steps that a boid ended in the water, of 36,000 (the mean of
10 runs):

| Bridge | Search of the script | `boids_field`, no margin | `boids_field`, `margin => [3, 2]` |
|---|---|---|---|
| 1 cell | 9,253 | 8,412 | 7,611 |
| 2 cells | 182 | 930 | 401 |

In the water, the direction of the field leads a boid back to the
nearest land. A first version of the module had no direction in a
blocked cell. Its boids then kept their velocity in the water: on the
bridge of 2 cells, 1,757 steps ended in the water (3 runs), and on the
bridge of 1 cell some boids went across the river with no bridge.

The search of the script led a boid in the water to the open cell
beside it that was nearest to the goal, and its boids were in the water
for fewer steps (182 against 401). The field does not do that: such a
rule pulls a boid through a thin wall to the side of the goal. The
nearest open cell is the cell that the boid came from in most cases.

## The limits

- **Two dimensions.** A field is for a grid, and a grid has two
  dimensions. A boid with three dimensions cannot have a field of the
  world.
- **A way loses up to about a cell at a corner of a wall,** on squares
  and on hexagons: near a wall, a way goes from the center of a cell to
  the center of the next cell, at half a cell from the wall. So "at most
  5 %" is for each way 5 % of its length and 1 cell more. On random
  walls, 3 of 15,017 ways of `path/2` on hexagons are more than that, by
  1.23 widths at most, and a short way can be 22 % longer; on squares,
  15 of 3,799 ways, by 2.30 cells at most, and 30 % (see "The field on
  hexagons").
- **A step into a cell costs the cost of that cell.** A step of
  `boids_grid:steps/2` costs the mean of the costs of its two cells.
  The cost of a way across a region of high cost is the same with the
  two. In the first cell of such a region, the value of the field is
  more: by half of the difference of the two costs.
- **No way across a corner between two cells of high cost.** The
  equation uses the 4 cells beside a cell. A way across the point where
  4 cells meet goes through one of the 2 cells beside it, and pays its
  cost. A search of 8 directions goes across that point for the cost of
  its two ends.
- **Costs that change much from cell to cell.** This is the result of
  the limit before. The equation is for costs that change slowly, as
  the costs of regions do: a swamp, a road, the margin. With two
  regions of the costs 1 and 9, the values of the field are 0.92 to
  1.27 times the costs of a search of 8 directions (1.0 on average).
  On a checkerboard, where each cell of high cost has cells of low cost
  at its 4 corners, a search of 8 directions goes from corner to corner
  and never pays the high cost. The field cannot do that, and its
  values are much more:

  | Costs of the checkerboard | Value of the field / cost of a search of 8 directions |
  |---|---|
  | 1 and 2 | 1.3 (mean), 1.7 (largest) |
  | 1 and 3 | 1.7 (mean), 2.3 (largest) |
  | 1 and 5 | 2.4 (mean), 3.4 (largest) |
  | 1 and 9 | 3.8 (mean), 5.7 (largest) |

  The directions go down these values, so the ways are not the ways of
  the least cost there. Give costs to regions of some cells, not to
  single cells.
- **The boids of two directions go on the same line** (see the example
  of the bridge). A field does not know where the boids are: it has no
  cost for a place with many boids. The option `margin` moves the line
  away from the walls, but it is one line for the two directions. Use
  the rules for neighbors: `separation` with `oncoming => false`, and
  `dodge` for the boids of the other stream (see
  [Two streams in a narrow way](streams.md#two-streams-in-a-narrow-way)). The mode `streams` of the example has
  them: with 30 boids on the bridge of 1 cell, 154 (3) trips against
  103 (10) for `grid`, and on the bridge of 2 cells, 179 (2)
  against 143 (3).
- **The margin changes which way costs the least.** With `[3, 2]`, a
  cell of a way that is 1 or 2 cells wide costs 3 times the cost of a
  cell in open land. A way around it in open land that is less than 3
  times as long then costs less, and the field takes that way. Use
  smaller numbers when the map has long narrow ways.
- **A field does not limit a boid.** The direction is a force as the
  other forces are. A boid that another force pushes into a wall is in
  the wall. From there, the direction leads it out, but only when an
  open cell with a way is at 3 cells or less. Use the option `grid`
  with the same grid: it is the hard limit.
- **A change of the grid needs a new field.** The library does not
  repair a field after a small change: `new/3` calculates all of its
  window. With a limit, that is some milliseconds. A far goal needs a
  field with no limit: on the map of 250 x 3,300 cells, about 1 second
  of one processor after each change, also when a door changes only
  3,800 cells of 825,000. Make such a field in a process of yours, not
  in a step of the boids, and give it to the world when it is ready:
  the boids use the old field until then.
- **A change sends all the grid or all the field to each node.** A
  door of 80 cells on the map of 250 x 3,300 cells sends 6.6 MB for the
  grid, and 4.95 MB for a field with no limit, to each other node of
  the world. A grid in tiles that are facts of their own would send
  less, but the rule "the last change wins" for each tile would then
  make, after a split of the network, a grid that no node made.
- **Very large maps.** A field of 1,000 x 1,000 cells takes more than
  one second, and each goal needs its field. Games with such maps cut
  the map into tiles, search a graph of the doors between the tiles,
  and make a field only for the tiles of a way (see the first source).
  The library does not have this: its ways would then go through the
  doors of the tiles, and not on the shortest way.
- **One process.** `new/2` runs in the process that calls it, on one
  processor.

## A grid of hexagons

Many maps of games have hexagons. `boids_grid` has grids of hexagons:
the option `shape => {hex, Orientation, Offset}` (see the documentation
of `boids_grid`), and `boids_field` makes fields of directions on them.
Issue 19 has two parts: the grid, with the option `grid` and the rule
`walls` on it (from "The problem" to "The measurements on hexagons"),
and the field of directions on hexagons (from "The field on
hexagons").

### The problem

Before, a map of hexagons was a grid of small squares with
`blocked => fun(Center)`: a square was blocked when its center was in a
blocked hexagon. The limit then followed the squares, and not the six
edges of the hexagons. At the edge of a hexagon of water, the part of a
square that is outside the hexagon is open: a boid can walk there, in
the water. Smaller squares make that part smaller, but the grid, its
fields and their time are 4 times larger for each half of the side.

### How the grid works

- **A record of its own.** A grid of hexagons is the record `boids_hex`
  of `boids_grid`, and not a new field of the record of a grid of
  squares. Thus a grid of squares keeps its form, a save of a world
  with a grid of squares loads as before, and the code of the squares
  does not change. Each function of `boids_grid` has a clause for
  squares, and after it a clause for hexagons. The calculations of the
  hexagons are in the internal module `boids_hex`.
- **The cells are in offset coordinates:** `{I, J}`, the column and the
  row. The calculations change them to axial coordinates (the cube
  coordinates of Red Blob Games, with no third number) and back. The
  cell of a position is the rounding of its cube coordinates. A flat
  grid is a pointy grid with x and y changed: one set of calculations
  does the four layouts.
- **The line of a step (`hit/4`).** A hexagon is in 3 slabs: the
  points between two opposite edges. In each hexagon, the line goes out
  at the first slab that it leaves, across the edge on its side. The
  next hexagon is the neighbor across that edge, and the line stops at
  the first blocked hexagon. A line in one hexagon (most steps) costs
  one `cell/2` and a test of its end against the 3 slabs.
- **The errors of the floats.** The line goes out of a hexagon at
  10^-10 of a width before its edge. So a line that ends in an open
  hexagon ends at that distance from the edges or more, and `cell/2`
  gives the same hexagon as the line. Two exits nearer than 10^-9 of a
  width along the line are a corner: with two blocked hexagons there,
  the normal is between their edges and a boid stops; with one, it is
  the normal of the edge of that one; with none, the line goes on. The
  contact goes to the center of the open hexagon by 2 * 10^-6 of its
  distance: it is 10^-6 of a width from the edges, or more. Then
  `hit/4` reads the cell of the contact. Far from the origin, 10^-6 of
  a width can be less than the precision of the floats: when the
  contact is then in a blocked cell, the contact is the start of the
  line, which is open (a test has this case at the origin
  `{1.0e10, 1.0e10}`).
- **A line along an edge.** A line exactly on the edge between two open
  hexagons touches the corner of the third hexagon at the end of that
  edge. When that hexagon is blocked, the normal is that of its edge
  with one of the two open hexagons, and not between its two edges.
- **`nearest/3`** searches ring after ring of hexagons. The nearest
  point of a hexagon is on the edge whose normal is the nearest to the
  direction of the position. Two centers at N cells are
  `N * W * sqrt(3) / 2` or more apart, and a corner is at
  `W / sqrt(3)` from its center: the search stops when the best place is
  nearer than all the hexagons of the next ring. With no box, the
  search starts at the point of the rectangle of the grid that is the
  nearest to the position.
- **`walls/4`.** A blocked hexagon gives its nearest point only when no
  blocked neighbor is nearer to the position, and when the line to that
  point touches no other blocked hexagon first. Only a neighbor across
  an edge that faces the position can be nearer, so the function reads
  3 neighbors. A row of hexagons gives one point. The face of a row is
  not straight: it has corners of 120 degrees between two hexagons of
  the row. These two hexagons are neighbors, so only the nearer one
  gives its point.
- **`wrap`.** A grid of pointy hexagons repeats in a box of
  `{C * W, R * W * sqrt(3) / 2}` when `R` is even (flat: the same with x
  and y changed, and `C` even). With an odd `R`, the first and the last
  rows are both in offset, or both not, so the grid cannot continue at
  the opposite side. In the box of the period, a cell outside the grid
  is the cell `{I mod C, J mod R}`, and in a box of another size it is
  blocked. The box of the period is smaller than `bounds/1`: the halves
  of the hexagons at a side of the box continue at the opposite side.
  `walkable/2` has no box, so for it a position in such a half is not
  walkable. `hit/4`, `nearest/3` and `walls/4` with the box read the
  cell at its place in the grid. `boids:populate/3` uses `walkable/2`:
  it does not put a boid in such a half.
- **The move of a boid does not change.** `boids_boid:slide/6` and the
  rule `walls` read only `hit/4`, `nearest/3` and `walls/4`: the slide
  removes the part of the movement into the normal of the contact, at
  each angle. The TLA+ specifications (`specs/`) do not have the
  geometry of the walls, so they do not change.

### The measurements on hexagons

The map of issue 19: pointy hexagons of the width 1 with the odd rows
in offset, 61 hexagons wide and 59 rows high (3,599 hexagons). The
water is 491 hexagons: a river of 5 rows across the map with three
bridges of 1 to 3 hexagons, a river of 3 columns in the upper part and
a river of 2 columns in the lower part, each with a bridge of 2 rows,
and a lake (the hexagons at 5 cells or less from a center). 350 boids
with the option `grid` walk for 60 s, with 10 steps each second. Each boid has
the rules `wander`, `seek` to one of 12 points of the land (another
point when it comes near, or after 15 s), `separation` and `walls`. The
table has the part of the positions of all the boids, after each step,
that are in a hexagon of water (5 runs, 210,000 positions each):

| Grid | In a hexagon of water |
|---|---|
| Squares of 0.25 of the width (246 x 206), `blocked => fun(Center)` | 4.75 % (4.25, 4.54, 5.03, 4.95 and 4.96 %) |
| Hexagons (`shape => {hex, pointy, odd}`) | 0 (none of 1,050,000) |

The time: a computer with 4 virtual processors (Intel Xeon, 2.3 GHz),
Erlang/OTP 29 with the JIT, and a load of 2.0 to 3.7 (other work). The
step is `boids:step/2` of 1,000 boids with the option `grid` on the map above,
with the rules `separation`, `alignment`, `cohesion` and `wander`, and
then also with `walls`. The squares have the side 1, the width of a
hexagon: a square is blocked when its center is in a hexagon of water.
Each time is the least of 8 measurements, each of 15 runs of 20 steps.
"Before" is the commit before the hexagons, and a measurement of it and
a measurement of this version were one after the other.

| Step of 1,000 boids | Squares, before | Squares |
|---|---|---|
| `grid` | 9.94 ms | 9.28 ms |
| `grid` and `walls` | 9.57 ms | 9.91 ms |

The two shapes, with a world of each in the same node, and their runs
one after the other:

| Step of 1,000 boids | Squares | Hexagons |
|---|---|---|
| `grid` | 9.21 ms | 9.57 ms (+4 %) |
| `grid` and `walls` | 9.60 ms | 10.13 ms (+6 %) |

`boids_grid:hit/4` in open cells (the least of 8 measurements, each of
100,000 calls):

| `hit/4` | Squares, before | Squares | Hexagons |
|---|---|---|---|
| A step in one cell | 113 ns | 116 ns | 210 ns |
| A step across 3 cells | 380 ns | 378 ns | 998 ns |

For squares, the code does not change, and the differences are in the
spread of the measurements. A hexagon costs more than a square: its
cell is the rounding of 3 cube coordinates and not two `floor/1`, and a
line goes out of a hexagon at the first of 3 slabs, and not of 2 axes.
But a step of a boid has much more work than its grid (its neighbors and
its rules), so the step of 1,000 boids takes 4 to 6 % more time on
hexagons.

## The field on hexagons

A field on a grid of hexagons has a solver of its own, in the internal
module `boids_hex_field`. `boids_field` has the public functions, and in
each of them the clause of squares comes first. A field on squares, its
record, its saves and its march did not change.

### The march on triangles

The centers of the hexagons make a net of triangles with three equal
sides: a cell and two of its neighbors that are neighbors too. A cell
has 6 such triangles. The library solves the eikonal equation on these
triangles (the method of Kimmel and Sethian). For a cell with the cost
`F`, the width `h` (the distance between two centers), and two corners
of one of its triangles with the values `A =< B`:

- when `B - A =< h * F / 2`, the value is that of a plane front through
  the two corners: `T = (A + B) / 2 + (sqrt(3) / 2) * sqrt(h^2 * F^2 - (B - A)^2)`;
- else the front comes from out of the triangle, along its edge:
  `T = A + h * F`.

The two formulas are equal at `B - A = h * F / 2`. A cell takes the
smallest value of its 6 triangles. The value is exact for a straight
front at each angle.

**A triangle with a blocked corner unfolds.** Beside a wall, a corner
of a triangle can be blocked (or out of the grid). Then the front cannot
come through that triangle. As in the method of Kimmel and Sethian, the
triangle unfolds to the next center: the cell `D` across the blocked
corner from the cell `X`, beside the open corner `N`. The triangle `X`,
`N`, `D` has the sides 1, 1 and `sqrt(3)` widths, and an angle of 30
degrees at `X`. Its edge from `X` to `D` is the edge between `N` and the
blocked cell. With the value `A` of `N`, the value `B` of `D`, and
`G = B - A`:

- when `G >= -h * F / 2`, the front comes from `N` alone: `T = A + h * F`;
- when `G =< -(sqrt(3) / 2) * h * F`, it comes from `D` alone, along the
  edge of the blocked cell: `T = B + sqrt(3) * h * F`;
- else it is a plane front through `N` and `D`:
  `T = A + (sqrt(3 * (h^2 * F^2 - G^2)) - G) / 2`.

The formulas are equal at the two limits. `F` of an unfolded triangle
is the larger of the costs of `X` and of `N`: the triangle is in the
hexagons of `X`, `N` and `D`, so a way from `X` to a point between `N`
and `D` crosses the hexagon of `N`, or goes along its edge. The way
straight to `N` keeps the cost of `X`: `T` is not more than
`A + h * F` with the cost of `X`, as in a triangle with one open corner.
With the cost of `X` alone, a way went along the edge between a
blocked cell and a cell of a high cost, and paid almost nothing for
it: a gate of the cost 7 in a wall of blocked hexagons added 0 to 0.7
to a way, and now adds 5.3 to 6, as in a wall of the cost 100.

With no unfolding, such a
triangle gives only the value along its open edge, at 30 degrees from a
wall along a column of pointy hexagons (a row of flat ones): the side
of that wall is a zigzag, and the front beside it goes 15 % slower.

- **The same rules as on squares:** the values are integers (a cost of 1
  is 65,536), in buckets of half the least cost, and each smaller value
  is a change.
- **When the march takes a cell, each of its 6 neighbors gets the value
  of its 2 triangles that have the cell,** or of their unfolded
  triangles. When the cell has a blocked neighbor, each cell across a
  corner beside that blocked neighbor and an open one also gets the
  value of its unfolded triangle, which has the cell as its corner `D`.
  The other triangles of these cells do not change: each one gets its
  value when the march takes one of its corners.
- **The values do not change with the order of the cells.** The value
  of each triangle (and of each unfolded triangle) is `A + H(B - A)`,
  where `H(G)` is the least value, for the points `Q` of the far edge,
  of `L * G + F * |XQ|` (`L`, from 0 to 1, is the part of the edge from
  the corner with `A` to `Q`). `H` is a minimum of lines in `G` with
  slopes from 0 to 1, so it grows by 0 to 1 when `G` grows by 1. As
  integers, the value is `A + floor(H(G))`, with an exact integer square
  root: the float of a square root can be 1 more or less than it. So the
  value does not become smaller when `B` becomes larger, or when `A`
  becomes larger (`A + 1` and `G - 1`). Each triangle gets its value
  after the last change of each of its corners, and the value of a cell
  is the least value of its triangles with the last values of their
  corners. So the march comes to the same values in each order of the
  cells, as the limit needs (rule 1 of "The limit"). The proof is in
  the comment of the march in `src/boids_hex_field.erl`. A property test
  puts the same land at another place of a larger grid, and upside down:
  then the march takes the cells in another order, and each value is the
  same. A march that keeps the first value in a bucket, and not the
  smallest one, fails this test.
- **The cells are in offset coordinates,** with one more cell on each
  side, as on squares. A flat grid is a pointy grid with x and y changed
  (a frame of rows). The 6 neighbors of a cell, and the 6 cells across a
  corner, are fixed numbers for the rows in offset, and other fixed
  numbers for the other rows.
- **The start (`exact`)** is in rings of hexagons. Between two
  directions to neighbors, the cell at `I` steps in one direction and
  `J` in the other is at `sqrt(I^2 + J^2 + I * J)` widths from the goal.
  The straight line between the two centers is in the parallelogram of
  the cells at `I' =< I` and `J' =< J` steps: the triangles of these
  cells cover it, and each point of a triangle is in the hexagon of one
  of its corners. So a cell starts with the exact cost when all the cells
  of its parallelogram are open with the cost of the goal.
- **The margin** is by rings of hexagons: a neighbor of a blocked cell or
  of a side of the grid is at 1 ring.
- **The limit:** the window is a rectangle of the cells of the grid, with
  the same check as on squares. A cell gets its value from cells at 2
  columns and 2 rows or less (a neighbor, or a cell across a corner), so
  the check with 5 cells to each side is exact. The argument is in the
  comment of `grow/7` in `src/boids_hex_field.erl`. A side that fails
  the check moves out by 2 times or more, up to the side of the grid. The
  size of the first window is an estimate. With the unfolded triangles, a
  value does not always grow by `sqrt(3) / 2` of the least cost from a
  cell to the next, so a largest reach from that bound is not correct.
- **The direction of a cell** is down the plane through its triangle of
  the least value, or through its unfolded triangle. When its value
  comes from one corner, it goes to that corner. A cell of the start goes
  straight to its goal.

### The read on hexagons

- **The cell of a position** is the corner of the triangle around the
  position with the largest barycentric weight: the nearest center. It
  is the hexagon of `boids_grid:cell/2` (to the precision of the floats,
  on an edge between two hexagons).
- **In open land, `direction/2`** is the mean of the directions of the 3
  hexagons whose centers make the triangle around the position, with
  their barycentric weights. A mean of a length less than 1.0e-6 of the
  length 127 of a direction is zero (two goals with opposite
  directions): then the direction is that of the cell.
- **Near a wall** (one of the 6 neighbors of the cell has no way), the
  direction goes to the center of the next cell of the way, as on
  squares. The cells for the next step have a smaller value: the
  neighbors, and the cells across a corner (at `sqrt(3)` widths) when
  the two neighbors beside them have a way. When there is no such cell,
  they are the cells across a corner beside a blocked neighbor (the way
  of an unfolded triangle). Of these cells at 45 degrees or less from the
  direction of the cell, the next cell is the one with the steepest way
  down: the largest drop of the cost for each width. When no cell is at
  45 degrees or less, the next cell is the one whose direction is the
  nearest. A line from a place of the cell to the center of a neighbor,
  or of a cell across a corner with two open neighbors beside it, stays
  in these cells. The rule is for the 6 neighbors, and not only for the
  3 corners of the triangle: a blocked hexagon that is not a corner can
  be at 0.29 widths from the position, and in a test the mean then led
  a way into it after 0.4 widths. A blocked hexagon that is not a
  neighbor is at 0.58 widths or more.
- **Beside a wall along a column of pointy hexagons (a row of flat
  ones),** the cells at half a width from the wall are on a straight
  line, and the cell across a corner in the same column is the next one
  on that line. With the unfolded triangles, the values come straight
  along the wall, and the drop of the cost for each width is 1 to that
  cell, and `sqrt(3) / 2` to a neighbor at 30 degrees from the line. So
  the way goes straight along the wall, and not in a zigzag of 30
  degrees. With the cell whose direction is the nearest (of the same
  cells), `path/2` on the random blocks below was +2.3 % (95 %: +7.0 %),
  and 6 ways were more than 5 % and 1 width longer, by 1.75 widths at
  most.
- **In a blocked hexagon and outside the grid,** the direction goes to
  the center of the nearest cell with a way at 3 rings or less (37
  cells).
- **`distance/2`** is the mean of the values of the corners of the
  triangle that have a way, with their weights. At the center of a cell,
  it is the value of the cell to the precision of the floats (the two
  other weights are about 1.0e-16).
- **`path/2`** goes down the field in steps of half a width, and then
  from cell to cell, to the next cell with the steepest way down (of the
  cells for the next step above). The cells across a corner are at
  `sqrt(3)` widths, so their cost is less also when the way goes to a
  neighbor: the least cost, as on squares, made the last cells of a way
  zigzag.

### The measurements of the field on hexagons

The computer: 4 virtual processors (Intel Xeon), Erlang/OTP 29 with the
JIT, and a load of less than 2.6. "No unfolding" is the same march
with no unfolded triangles, on the same maps.

**A straight front.** One goal in open land of 90 x 90 hexagons, on the
four layouts: the value of each cell at more than 2 widths from the goal
is the distance between the centers, in widths, to 0.76 % or better,
and never less. In open land of 90 x 90 hexagons (5,000 places at more
than 2 widths from the goal and 3 widths from the sides, on 3 layouts),
the angle between the direction and the straight line to the goal is
0.31 degrees on average, 0.59 degrees for 95 % of the places, and 2.4
degrees at most (on squares: 0.4, 1.1 and 2.5 degrees).

With no exact start (`exact => 0`), the error of the values at 36 widths
from one goal is 0.46 widths on hexagons, and 1.11 cells on squares.
With the start of 8 rings, it is 0.24 widths.

**What "at most 5 %" means.** A way loses up to about a cell at a
corner of a wall, on squares and on hexagons, so a short way can be
much more than 5 % longer than the shortest way. The target for each
way is thus 5 % of the length of the shortest way and 1 width (the
size of a cell) more: `L =< 1.05 * S + 1`. The tables have how much
longer than the shortest way the cost of `distance/2` and the length of
`path/2` are, at the center of a start with a shortest way of 3 widths
(or cells) or more: the mean, the value that 95 % of the ways are
below, the largest, the number of the ways that are more than 5 %
longer, the number that are more than 5 % and 1 cell longer, and the
largest excess over 5 %, in cells (`L - 1.05 * S`).

**The shortest way** is the exact way in the plane around the blocked
cells (and the cells outside the grid): a search in the graph of the
start, the goal, and the corners of the walls that see each other. On
hexagons, these are the corners of one blocked hexagon of their three,
and a segment that goes along the edge of two blocked hexagons does not
see. On squares, they are the corners of the rectangles of blocked
squares, as in "The quality of the ways".

**The random blocks** are those of the property test of
`test/boids_hex_field_test.exs`: up to 6 rectangles of offset cells, 2
cells or more from each other and from the sides, on a grid of 17 to 26
cells on each side, one goal, and 10 starts at random (the seeds 101 to
500). The squares have the same rectangles of cells on a grid of
squares of the same size, the same goals and the same starts: 400
maps, 3,799 ways. The hexagons have the four layouts: 1,600 maps, 15,017
ways.

| `distance/2` | Mean | 95 % | Largest | More than 5 % | More than 5 % and 1 cell | Largest excess over 5 % |
|---|---|---|---|---|---|---|
| Squares | +5.5 % | +13.9 % | +32 % | 1,961 (52 %) | 204 (5.4 %) | 2.52 cells |
| Hexagons, no unfolding | +3.2 % | +8.9 % | +28 % | 3,464 (23 %) | 20 (0.13 %) | 1.48 widths |
| Hexagons | +1.5 % | +4.1 % | +13 % | 359 (2.4 %) | 0 | 0.56 widths |

| `path/2` | Mean | 95 % | Largest | More than 5 % | More than 5 % and 1 cell | Largest excess over 5 % |
|---|---|---|---|---|---|---|
| Squares | +2.8 % | +8.4 % | +30 % | 724 (19 %) | 15 (0.39 %) | 2.30 cells |
| Hexagons, no unfolding | +2.1 % | +6.1 % | +21 % | 1,345 (9.0 %) | 4 (0.03 %) | 1.44 widths |
| Hexagons | +2.1 % | +6.3 % | +22 % | 1,393 (9.3 %) | 3 (0.02 %) | 1.23 widths |

On 1,600 other maps of hexagons (the seeds 501 to 900), the largest
excess over 5 % is 0.48 widths for `distance/2`, and 1.15 widths for
`path/2`. No way of `path/2` is shorter than the shortest way (to
1.0e-5). The cost of `distance/2` can be 0.74 % less than the cost of
the shortest way: where the fronts of two ways around a wall meet, the
plane through a triangle is under the smaller of the two costs.

**The three lands** of "The quality of the ways" (64 x 64 cells, one
goal, the same 300 starts at random on squares and on pointy hexagons
with the odd rows in offset). The rooms with doors are the same rooms
on hexagons:

| Land | Field | `distance/2` | `path/2` |
|---|---|---|---|
| Open land | Squares | +0.67 % (+1.20 %), largest +1.25 % | 0.00 % (+0.01 %), largest +0.05 % |
| | Hexagons, no unfolding | +0.42 % (+0.71 %), largest +0.76 % | 0.00 % (+0.01 %), largest +0.21 % |
| | Hexagons | +0.41 % (+0.71 %), largest +0.76 % | 0.00 % (+0.01 %), largest +0.21 % |
| 14 blocks | Squares | +2.46 % (+6.02 %), largest +8.05 % | +1.06 % (+3.53 %), largest +7.10 % |
| | Hexagons, no unfolding | +1.47 % (+4.01 %), largest +7.11 % | +0.75 % (+2.48 %), largest +4.82 % |
| | Hexagons | +0.85 % (+2.03 %), largest +3.25 % | +0.75 % (+2.44 %), largest +4.82 % |
| Rooms with doors | Squares | +3.45 % (+6.14 %), largest +6.95 % | +1.72 % (+3.49 %), largest +4.67 % |
| | Hexagons, no unfolding | +1.91 % (+3.50 %), largest +5.20 % | +1.06 % (+2.47 %), largest +2.99 % |
| | Hexagons | +1.04 % (+1.76 %), largest +2.31 % | +1.10 % (+2.47 %), largest +3.02 % |

On the three lands, no way is more than 5 % and 1 cell longer. On
hexagons, no cost and no way is more than 5 % longer. On squares, 29
and 102 costs (14 blocks and rooms) and 5 ways (14 blocks) are, by 0.83
cells or less.

**The targets.** On the lands, the mean and the 95 % of `path/2` and
of `distance/2` are at 5 % or less, and each way at 5 % and 1 width or
less, on squares and on hexagons. On the random blocks:

- `distance/2` on hexagons meets each target: +1.5 % (95 %: +4.1 %),
  and each cost at 5 % and 0.56 widths or less.
- `path/2` on hexagons does not meet two targets: the 95 % is +6.3 %
  (squares: +8.4 %), and 3 of 15,017 ways are more than 5 % and 1 width
  longer, by 1.23 widths at most (squares: 15 of 3,799 ways, by 2.30
  cells at most).
- On each number of the tables, hexagons are better than squares, but
  for the largest way of `path/2` in open land: +0.21 % against
  +0.05 %.

The property test of the ways asserts what is true, with a margin: each
cost is at most 5 % and 1 width more than the cost of the shortest way,
and not less than 99 % of it; each way is at most 5 % and 1.5 widths
longer, and not shorter.

**Why `path/2` did not become shorter with the unfolded triangles.**
Near a wall, a way goes from the center of a cell to the center of the
next cell: it keeps half a width from the wall, as on squares, and it
does not go down the values. So the better values do not make it shorter
there. Beside a long wall on a column, the way is near straight also
with no unfolding: on a wall of 20 hexagons, `path/2` is at most 0.96 %
longer than the straight line beside the wall (12 ways on 3 layouts),
with and without the unfolding. With the unfolding, more of the ways are
one straight line. What makes a way longer is the corners: around each
corner of a wall, the way goes at half a width from the corner, and in a
narrow way between two walls, each cell is near a wall. The largest ways
of `path/2` on the random blocks go around two or three corners in
narrow ways, and the shortest way touches each corner. On a short way,
that is more than 5 %.

**The walls at each angle.** A straight wall of 22 x 1.2 widths at an
angle in open land of 40 x 40 cells, on squares and on pointy hexagons
(the angle 0 is along a row). "Beside": a way of 18 widths, parallel to
the wall at 2 to 2.5 widths from its middle line (6 ways for each
angle). "Behind the end": a way from a cell beside the wall around its
end, and along the other side of the wall to a cell beside it (about
23 widths, 6 ways for each angle). The mean of the 6 ways (the largest):

| Angle | Squares, beside: `distance/2` | Hexagons, beside: `distance/2` | Squares, behind the end: `distance/2`, `path/2` | Hexagons, behind the end: `distance/2`, `path/2` |
|---|---|---|---|---|
| 0 | 0.0 % | 0.0 % | +7.8 % (+8.1 %), +5.9 % (+6.4 %) | +2.8 % (+2.9 %), +4.6 % (+4.9 %) |
| 15 | +1.5 % (+2.3 %) | +0.7 % (+0.7 %) | +10.1 % (+11.3 %), +6.1 % (+7.6 %) | +3.6 % (+4.0 %), +5.3 % (+6.2 %) |
| 30 | +3.9 % (+4.3 %) | +0.9 % (+0.9 %) | +13.7 % (+16.4 %), +7.8 % (+10.2 %) | +3.1 % (+3.6 %), +3.8 % (+4.5 %) |
| 45 | +4.1 % (+4.6 %) | +0.5 % (+0.5 %) | +13.9 % (+15.2 %), +7.5 % (+8.7 %) | +4.0 % (+4.5 %), +5.0 % (+6.3 %) |
| 60 | +3.9 % (+4.3 %) | 0.0 % | +13.7 % (+16.4 %), +7.8 % (+10.2 %) | +3.1 % (+3.3 %), +4.6 % (+5.1 %) |
| 75 | +1.5 % (+2.3 %) | +0.5 % (+0.5 %) | +10.1 % (+11.3 %), +6.1 % (+7.6 %) | +4.0 % (+4.5 %), +5.0 % (+6.3 %) |
| 90 | 0.0 % | +0.8 % (+0.9 %) | +7.8 % (+8.1 %), +5.9 % (+6.4 %) | +3.1 % (+3.6 %), +3.8 % (+4.5 %) |

Beside the wall, `path/2` is at most 0.6 % longer on the two shapes.
So the bad walls are:

- **on squares, a wall at 30 to 60 degrees** (a staircase of squares):
  beside it, the cost is up to 4.6 % more, and behind its end up to
  16 % more (the way up to 10 % longer).
- **on hexagons with no unfolding, a wall along a column of pointy
  hexagons (a row of flat ones):** the front beside it goes 15 % slower.
  With the unfolded triangles, the cost beside a wall is at most 0.93 %
  more at each angle, and behind its end at most 4.5 % more (the way
  6.3 % longer, at 45 and 75 degrees).

**A corner of a wall.** Behind a corner, the values go out from the
corner as from a new goal, with no exact start. One blocked cell gives
0.15 widths more right behind it on hexagons (with no unfolding: 0.38
widths), and 0.84 cells on squares. A wall of 5 cells gives 0.36 widths
(with no unfolding: 0.88 widths), and 1.2 cells on squares. Squares have
the same error, and it is larger. A start of exact values behind each
corner needs the corners of the walls in the march, with a value of
their own; the library does not have this, as on squares.

**The time.** `boids_field:new/3`, the least of 54 runs (6 times 9),
with no unfolding and with the unfolding one after the other (a load
of 1.4 to 2.6). The map of issue 19 is the map of "The measurements on
hexagons", with the goal `{5, 5}`. On the squares of the workaround,
`limit => 40` is 40 squares (10 widths), and `limit => 160` is 40
widths, the same distance in the world as `limit => 40` on hexagons.

| Field | Hexagons, no unfolding | Hexagons | Squares |
|---|---|---|---|
| The map of issue 19 (3,599 hexagons, and 246 x 206 squares of 0.25) | 2.7 ms (324,000 reductions) | 3.0 ms (362,000) | 46 ms (2.9 million) |
| the same, `limit => 40` | 1.6 ms (196,000) | 1.9 ms (221,000) | 3.5 ms (287,000); `limit => 160`: 23 ms (1.6 million) |
| the same, `margin => [3, 2]` | 3.3 ms (371,000) | 3.7 ms (409,000) | 57 ms (3.4 million) |
| 200 x 200 cells, 7 to 10 % blocked | 44 ms (4.0 million) | 52 ms (4.5 million) | 40 ms (2.5 million) |
| the same, `margin => [3, 2]` | 54 ms (4.5 million) | 64 ms (5.1 million) | 52 ms (3.0 million) |

The unfolded triangles take 10 to 21 % more time, and 10 to 13 % more
reductions: a cell with a blocked neighbor has more triangles, and the
march updates the cells across its corners. A cell with no blocked
neighbor has the same work with no unfolding. On the map of issue 19,
a field on hexagons is 14 times smaller (3,599 cells against 50,676) and
15 times faster. With the same number of cells, a field on hexagons
takes 1.3 times the time of a field on squares: a cell has 6 neighbors
and 2 triangles for each, and the direction of a cell needs its 6
triangles. A field on squares has the same code and the same
reductions as before the field on hexagons: 200 x 200 squares took 40
ms (2.5 million reductions), and the map of issue 18 with
`limit => 40` took 2.5 ms (199,525 reductions). The rows of "A large
map and a door" with and without the field on hexagons, one after the
other (the least of 27 runs, and of 36 for some rows), were 0.89 to
0.92 s with no limit, 1.17 to 1.24 s with the margin, 2.4 to 2.7 ms
for `limit => 40`, 4.1 ms with the margin, 14 ms for `limit => 100`,
8.5 to 8.9 ms for the 10 goals, 9.5 to 9.9 ms for the banks and 58 to
62 ms for the banks with the margin. The differences go in the two
directions, in the spread of the measurements.

### The example of hexagons

`examples/hexes.exs` has the scene of issue 19 with fields: 350 boids
with the option `grid` walk for 60 s (10 steps each second) on the map
above.
Each boid goes to one of 12 goals on all the parts of the land, with a
field for each goal, and to another goal when it comes to its goal (1.5
or nearer). Its rules are `wander`, `flow`, `separation` and `walls`.
Two modes: the grid of hexagons with the fields on it, and the squares of
the workaround with the fields on them. 5 runs, with the seeds 1 to 5:

| Grid | In a hexagon of water | The boids that came to a goal | Trips |
|---|---|---|---|
| Squares of 0.25 of the width (246 x 206) | 0.19 % (0.14 to 0.24 %) | 84 % (79 to 88 %) | 502 (475 to 527) |
| Hexagons, no unfolding | 0 (none of 1,050,000) | 84 % (82 to 86 %) | 491 (468 to 529) |
| Hexagons | 0 (none of 1,050,000) | 83 % (79 to 86 %) | 483 (463 to 514) |

The scene is chaotic: a very small change of a way gives other numbers
after some seconds, so the two rows of hexagons are in the spread of the
runs. The boids that did not come to a goal were on their way: in the
run of the seed 1 on hexagons with no unfolding, they started 26 to 69
widths from their goal, and they were 2 to 39 widths from it after 60 s.
With the fields, the boids stay on the ways, away from the edges of the
water, so the workaround has fewer positions in the water than with
`seek` (4.75 %, above): but not none. The script also prints the time of
a field to one goal.

## The sources

- Elijah Emerson, "Crowd Pathfinding and Steering Using Flow Field
  Tiles", Game AI Pro, chapter 23: the three fields (cost,
  integration, flow) of Supreme Commander 2, the line of sight near the
  goal, the tiles, and a cost gradient near the walls.
  <https://www.gameaipro.com/GameAIPro/GameAIPro_Chapter23_Crowd_Pathfinding_and_Steering_Using_Flow_Field_Tiles.pdf>
- Adrien Treuille, Seth Cooper and Zoran Popović, "Continuum Crowds",
  ACM Transactions on Graphics 25(3), 2006: the eikonal equation for a
  crowd, with a cost for the places where the crowd is.
  <https://grail.cs.washington.edu/projects/crowd-flows/78-treuille.pdf>
- J. A. Sethian, "A fast marching level set method for monotonically
  advancing fronts", Proceedings of the National Academy of Sciences
  93(4), 1996: fast marching.
- Javier V. Gómez, David Álvarez, Santiago Garrido and Luis Moreno,
  "Fast Methods for Eikonal Equations: an Experimental Survey", 2015:
  the methods with no heap. <https://arxiv.org/abs/1506.03771>
- Amit Patel, "Flow Field Pathfinding for Tower Defense", Red Blob
  Games. <https://www.redblobgames.com/pathfinding/tower-defense/>
- Amit Patel, "Hexagonal Grids", Red Blob Games: the offset, axial and
  cube coordinates of hexagons, the rounding of cube coordinates, and
  the rings. <https://www.redblobgames.com/grids/hexagons/>
- R. Kimmel and J. A. Sethian, "Computing geodesic paths on manifolds",
  Proceedings of the National Academy of Sciences 95(15), 1998: fast
  marching on triangles, for the field on hexagons.
