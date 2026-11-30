# The walls of a world

A grid tells where a boid can walk. This page tells how a world keeps
its grids, how a grid limits a boid with no force, how a door opens,
and how the cells of a grid are hexagons. The ways around the walls are
on [The fields of directions](fields.md).

The rules give forces, and the forces add: no rule can stop a boid at a
wall. A grid tells where a boid can walk, and the option `walkable` of a
boid is a hard limit that no force can pass.

```erlang
%% A land of 100 x 30 with a wall in the middle: # is a blocked cell.
Land = boids_grid:from_rows([
    "..........",
    "....##....",
    ".........."
], #{cell_size => 10.0}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {100, 30}}, defaults => #{walkable => {named, land}}}),
ok = boids:set_grid(World, land, Land),
{ok, _People} = boids:populate(World, 20, #{rules => [{wander, 1.0}, {walls, 2.0}]}),
{ok, _Bird} = boids:add(World, #{pos => {50, 15}, walkable => all}),
%% A door opens in the wall.
ok = boids:set_grid(World, land, boids_grid:set_cost(Land, [{4, 1}], 1)).
```

- **The world owns the walls.** A grid (`boids_grid`) is a fact of the
  world with a name, as an obstacle: `boids:set_grid/3`,
  `boids:remove_grid/2`, `boids:grid/2`. A grid comes from a list of
  blocked cells, from rows of text, or from a function that tells for
  the center of each cell if it is blocked. A cell also has a cost, for
  a search of ways.
- **A boid tells which walls limit it:** `walkable => {named, Name}`, or
  `all` (the default). The option `defaults` of the world gives it to
  all the boids, and a boid of another kind can have another value:
  walls for people, and not for birds. A name with no grid is no limit.
- **A boid slides along a wall.** When the movement of a step goes into
  a blocked cell, the library removes the part of the movement into the
  edge, and the same part of the velocity. A boid that goes into a wall
  at 45 degrees slides along it at 0.71 of its speed. A boid stops only
  in a corner. The contact is exact: a fast boid does not go through a
  thin wall.
- **A door is a new grid for the same name.** `boids:set_grid/3` again
  changes the walls for all the boids, from their next step. A boid
  that is then in a blocked cell goes to the nearest walkable place at
  its next step.
- **On several nodes, each node has all the grids.** A grid is a fact
  of the world, as an obstacle: a change is for all the nodes, a node
  that comes later gets the grids, and after a split of the network the
  last change of a grid wins on all the nodes (see
  [A world on several nodes](nodes.md)).
- **The rule `walls`** moves a boid away from a wall before it touches
  it. With it, the movement is smooth, and the limit acts only a
  little. The force does not change with the thickness of a wall.
- The steps of `boids:step/2`, and of a process of yours with
  `boids:join/2` and `boids:advance/3`, obey the limit.
  `boids:populate/3` puts boids only in walkable places.
- **A grid has two dimensions.** A boid with three dimensions cannot
  have the option `walkable`.
- A grid of 200 x 200 cells is 320 KB, in one binary that all the boids
  share. A boid keeps the grid that it read, and reads it again only
  after a change. With 1,000 boids, the limit makes a step 2 % longer.

`examples/bridge.exs` measures boids that carry things across a river on
a narrow bridge: `mix run examples/bridge.exs walkable 1`. With
`separation` and no limit, 21 % of the steps of the boids end in the
water (the mean of 10 runs). With the option `walkable`, none does.

## A grid of hexagons

Many maps of games have hexagons. With the option `shape`, the cells of
a grid are regular hexagons, and the walls are their edges:

```erlang
%% Pointy hexagons of the width 10, and the odd rows half a hexagon
%% farther. # is a hexagon of water.
Map = boids_grid:from_rows([
    "..........",
    "...###....",
    "....##....",
    ".........."
], #{shape => {hex, pointy, odd}, cell_size => 10.0}),
{hex, pointy, odd} = boids_grid:shape(Map),
{ok, World} = boids:start_world(#{bounds => boids_grid:bounds(Map), defaults => #{walkable => {named, land}}}),
ok = boids:set_grid(World, land, Map),
{ok, _People} = boids:populate(World, 20, #{rules => [{wander, 1.0}, {walls, 2.0}]}),
%% A bridge across the water.
ok = boids:set_grid(World, land, boids_grid:set_cost(Map, [{4, 1}, {4, 2}], 1)).
```

- **Four layouts:** `{hex, pointy, odd}`, `{hex, pointy, even}`,
  `{hex, flat, odd}` and `{hex, flat, even}`. A pointy hexagon has a
  corner at the top, and a flat hexagon a side. The odd or the even rows
  (pointy) or columns (flat) are half a hexagon farther. These are the
  layouts "odd-r", "even-r", "odd-q" and "even-q" of
  [Red Blob Games](https://www.redblobgames.com/grids/hexagons/), and
  the "stagger index" of a staggered map of the editor Tiled: a map
  from Tiled has the same cells.
- **The cells stay `{I, J}`,** the column and the row, as for squares.
  `from_rows/2`, the costs and `set_cost/3` are the same for the two
  shapes.
- **`cell_size` is the width of a hexagon:** the distance between the
  centers of two neighbors. A step to a neighbor is 1 cell
  (`boids_grid:steps/2` gives 6 steps). `origin` is the corner of the
  rectangle around all the hexagons, and `boids_grid:bounds/1` gives
  that rectangle: give it to the world as its `bounds`.
- **A boid slides along an edge at each angle,** as along a wall of
  squares: into an edge at 45 degrees, at 0.71 of its speed. In a
  corner of two blocked hexagons, it stops. The rule `walls` pushes a
  boid away from the edges.
- **The rest is the same:** `boids:populate/3`, a door
  (`boids:set_grid/3` again), `boids:plan/3` and `boids:advance/3`, a
  world on several nodes, and the save and the load of a world. A grid
  of squares, its saves and its speed do not change.
- **With `wrap`, a grid of hexagons repeats only with an even number of
  rows (pointy) or columns (flat),** in a box of the size
  `{C * W, R * W * math:sqrt(3) / 2}` (pointy, `C` columns and `R` rows
  of the width `W`) or `{C * W * math:sqrt(3) / 2, R * W}` (flat). Give
  that box to the world as its `bounds`. In a box of another size, the
  sides of the grid are walls.
- **A field of directions on hexagons** leads the boids around the water
  (see [Ways on hexagons](fields.md#ways-on-hexagons)).

On the map of hexagons of
[`docs/fields.md`](fields.md#the-measurements-on-hexagons) (61 x 59
hexagons, with water and bridges), 350 boids walk for 60 s with `walkable`. With squares of
0.25 of the width of a hexagon and `blocked => fun(Center)`, 4.3 to 5.0 %
of the positions are in a hexagon of water: the part of a square at the
edge of a hexagon that is outside the hexagon. With the grid of
hexagons, none is. A step of 1,000 boids with `walkable` takes 4 % more
time on hexagons than on squares of the same size.
