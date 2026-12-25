# The speed and the limits

This page tells how many boids a computer moves, what a step of a boid
costs, and what the library cannot do.

## The speed

These numbers are from a computer with 4 virtual processors (x86_64,
Erlang/OTP 29 with the JIT). Each boid has the three rules of a flock,
a tick of 50 ms, and sees about 15 neighbors. `examples/speed.exs`
measures the same on your computer:

```sh
mix run examples/speed.exs 6000
```

| Boids | Steps of each boid in a second | The same, with `search => 4` |
|---|---|---|
| 4,000 | 19.3 | 19.6 |
| 4,000, with 400 obstacles and the rule `avoid` | 15.3 | 16.2 |
| 6,000 | 15.6 | 17.8 |
| 12,000 | 7.5 | 8.7 |

The row with obstacles is `mix run examples/speed.exs 4000 15 400`:
obstacles of radius 1 at random places, and each boid also has the rule
`avoid`. A boid reads only the obstacles near it, so an obstacle far
from the boids costs almost nothing. With 1,000 boids and 400 obstacles
away from them, a step of all the boids takes the same time as with no
obstacle.

- The boids make about 90,000 steps in a second, and about 105,000
  with `search => 4`. That is about 4,500 boids, or 5,000 boids, at 20
  steps in a second.
- One step of one boid takes about 20 µs of calculation. A real step
  also has the cost of a timer and of a process that starts to run.
- A boid with a grid (the option `grid`) also looks for a wall
  between it and each neighbor in its angle: about 0.2 µs for a neighbor
  in its cell, and 0.5 µs for a neighbor 3 cells away (see
  [The sight](walls.md#the-sight)).
- A boid process holds about 3 KB between two steps, and its row in the
  tables is about 1 KB.
- With too many boids for the processors, the boids make fewer steps in
  a second, and each step is longer. The node continues to answer:
  `boids:populate/3` of the 12,000 boids took 1.0 second, and
  `boids:snapshot/1` 22 ms.
- Make `cell_size` near the `perception` of the boids. Keep the `data`
  of a boid small, because each neighbor gets a copy of it.
- The numbers change with the computer and with the density of the
  boids. On a computer that other programs use, they change from run to
  run by about 10 %.

### The manual clock

With `tick => manual`, the boids make no steps on their own, and
`boids:step/2` makes one step of all of them (see
[The time](world.md#the-time)). These numbers are from the same
computer, for boids with the three rules of a flock and about 16
neighbors:

| Boids | A step on 1 processor | On 4 processors |
|---|---|---|
| 350 | 7.8 ms | 2.5 ms |
| 2,000 | 63 ms | 20 ms |

- The numbers for 1 processor are from a node with one scheduler
  (`+S 1:1`), as on a small server. A game with 350 boids and 10 steps
  in a second then uses about 8 % of that processor for its boids.
- For 350 boids on 1 processor, the calculation is about 60 % of the
  step. The rest is the two messages to each process, and their answers.
- Other messages of the process that calls `boids:step/2` cost nothing:
  with 20,000 of them, a step takes the same time.
- A process that ends with an error during a step, or that something
  kills, gives no answer. The other boids make their step, and that step
  takes about 6 ms more. A callback that stops its boid (`{stop, Reason,
  Boid}`) has no such cost.

## The limits

- The tables of a world are local to a node. A world on several nodes
  has a part on each node (see [A world on several nodes](nodes.md)).
- An obstacle is a circle or a sphere. With no terrain, a force keeps
  the boids away from it (the rule `avoid`): it is not a hard limit.
  With the terrain `blocked => true` (`boids:set_obstacle/5`), it is a
  hard limit, as a wall: a blocked cell of a grid (a square or a
  hexagon, see [The walls of a world](walls.md)). There are no polygons: a shape that is
  not made of cells becomes cells when the grid is made
  (`boids_grid:new/1` with a function). The hexagons of a grid are
  regular.
- A grid has two dimensions: a world of three dimensions has no walls,
  and no fields of directions.
- A terrain and a body each have one bottom and one top (see
  [The heights](walls.md#the-heights)): a wall with a window is not one
  cell. The ground is flat, with no slopes and no stairs. A field of
  directions does not read the heights, and light does not go through
  a gap below a door.
- A terrain is the same for all the boids of a grid: a kind of boid
  that moves on another ground (a boat, a bird) has another grid. The
  speed and the traction of a terrain do not change with the direction
  of a boid: there are no slopes.
- A way of a field loses up to about a cell at a corner of a wall, on
  squares and on hexagons: a short way can be up to 22 % longer than the
  shortest way on hexagons, and up to 30 % on squares.
- A field of directions with no limit (see
  [The ways of a world](fields.md#the-ways-of-a-world)) is
  for a grid of some hundred cells on each side: a field of 1,000 x
  1,000 cells, or of 250 x 3,300 cells, takes more than one second.
  There are no tiles for very large maps, and no repair of a field after
  a small change of the grid: a new field is a new calculation. A field
  with `limit` costs the cells in its limit. A field to a far goal after
  a change of the map needs a new field with no limit: make it in a
  process of yours, not in a step of the boids.
- A field does not know where the boids are. The boids of two
  directions go on the same shortest way, and they are in the way of
  each other in a narrow place.
- The costs of a field are for regions, not for single cells: the
  calculation uses the 4 cells beside a cell. Where the cost changes
  much from each cell to the next (a checkerboard), the values of the
  field are 2 to 4 times the cost of the best way, and the directions
  are not the directions of that way (see
  [The limits of a field](fields.md#the-limits)).
- The world does not move a boid when a grid changes. A boid in a cell
  that became blocked goes to the nearest walkable place at its next
  step: with `tick => manual`, at the next `boids:step/2`.
- The rule `follow` does not use `wrap`.
- The steps of the boids are not at the same moment, except with
  `boids:step/2`.
- The size of the vectors of the first boid (two numbers, or three)
  stays for the life of the world.
- A save has the boids that the world supervises, and the facts of the
  world. It does not have the options of the world, a process of yours
  with `boids:join/2`, a boid below a supervisor of yours, and the name
  of the process of a boid. An anonymous function in a boid loads only
  with the same code of its module (see
  [Save a world, and load it](world.md#save-a-world-and-load-it)).
- A world does not stop for an export. In a world with a clock, the
  boids of an export are not all of one moment.
