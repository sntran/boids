# The walls of a world

A grid tells where a boid can walk. This page tells how a world keeps
its grids, how a grid limits a boid with no force, how a wall hides
boids, how a door opens, and how the cells of a grid are hexagons. The
ways around the walls are on [The fields of directions](fields.md).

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
- **A wall hides the boids behind it** from a boid with that grid (see
  [The sight](#the-sight)).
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

## The sight

A wall that stops a boid also stops its sight. A boid with `walkable =>
{named, Name}` does not see a boid behind a wall of that grid: the line
between the two boids goes through no wall, or the boid does not see
the other. A door that is open for the boid is open for its sight too.
Water and a window stop a boid, but not its sight (see [Water and
windows](#water-and-windows)).

```erlang
%% Two rooms: the wall of the column 5, with a door in the cell {5, 2}.
Land = boids_grid:from_rows([
    ".....#....",
    ".....#....",
    "..........",
    ".....#....",
    ".....#...."
], #{cell_size => 10.0}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {100, 50}}}),
ok = boids:set_grid(World, land, Land),
%% The guard does not see the thief through the wall. Through the door,
%% it sees the cat.
{ok, _Thief} = boids:add(World, #{id => thief, pos => {75, 45}}),
{ok, _Cat} = boids:add(World, #{id => cat, pos => {75, 25}}),
{ok, _Guard} = boids:add(World, #{id => guard, pos => {25, 25}, perception => 60, walkable => {named, land}}).
```

- **What the boid does not see, its rules do not see.** The rules,
  `handle_sense/2` and `handle_decide/2` get only the neighbors that the
  boid sees. `separation`, `cohesion` and `alignment` do not act through
  a wall, and `flee`, `seek` and `pursue` with the target `{group,
  Group}` do not find a boid behind a wall. A target `{boid, Id}` comes
  from the world, not from the sight: a boid finds its leader behind a
  wall.
- **Only the walls of the grid of the boid.** A boid with `walkable =>
  all` sees through all the walls: a bird over the town sees the people
  in the houses. A wall of the grid of another kind does not hide a boid
  either.
- **Obstacles do not hide boids.** An obstacle does not stop a boid:
  only the rule `avoid` steers around it.
- A boid in a blocked cell (a door closed on it) looks from the nearest
  walkable place, where it goes at the start of its movement. With
  `wrap`, the line goes to the nearest position of the other boid, also
  across a side of the box. `max_neighbors` counts only the boids that
  the boid sees. The edges of hexagons hide boids as the walls of
  squares.
- `gen_boid`, `boids:step/2` and `boids:sense/2` (a process of
  `boids:join/2`) obey the walls. `boids_boid:perceive/3` takes the
  grid in its argument `Seen`, and `boids_boid:perceive/2` has no grid.
- **The cost** is one line through the grid (`boids_grid:clear/4`) for
  each neighbor in the angle of the boid: about 0.2 µs for a neighbor in
  the cell of the boid, 0.5 µs for a neighbor up to 3 cells away, and
  0.7 µs up to 10 cells (the mean of 1,000 lines in a grid of rooms).
  In a world of 1,000 boids among rooms, each with the rules of a flock
  and about 14 neighbors, a step of all the boids (`boids:step/2`) took
  15.4 ms in place of 13.4 ms with no sight (the median of 5 runs): about
  15 % more. A boid of Hedge Run and a tank of Hill Fort do 15 % to 25 %
  more work in a second.

### Water and windows

In most games, a cell has two properties: a boid can walk on it or
not, and a boid can see through it or not. A wall stops the two. Water,
a pit, a low wall, a fence and a window stop the walk, but not the
sight. In a grid, these are see-through cells: `~` in
`boids_grid:from_rows/2`, the option `see_through` of
`boids_grid:new/1`, and `boids_grid:set_cost(Grid, Cells,
see_through)`.

```erlang
%% A river (~) with a rock (#) in it.
River = boids_grid:from_rows([
    "....~....",
    "....#...."
], #{cell_size => 10.0}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {90, 20}}}),
ok = boids:set_grid(World, land, River),
%% The fisher sees the deer across the water, but not the fox behind
%% the rock. The fisher cannot walk on the water.
{ok, _Deer} = boids:add(World, #{id => deer, pos => {75, 5}}),
{ok, _Fox} = boids:add(World, #{id => fox, pos => {75, 15}}),
{ok, _Fisher} = boids:add(World, #{id => fisher, pos => {15, 5}, perception => 70, walkable => {named, land}}).
```

- **For the walk, a see-through cell is a wall:** `walkable`, the rule
  `walls`, the fields of directions (`boids_field`) and the ways go
  around it.
- **For the sight, it is open:** `boids_grid:hides/2` is false for it,
  and `boids_grid:clear/4` is true for a line across it.
- **A cell that a boid can walk on, but that hides** (a bush, smoke, a
  curtain) is for a later version. For now, give a boid another sight
  with `handle_sense/2` and a second grid.

Libraries of games keep the two properties apart too: a map of libtcod
has the flags `transparent` and `walkable` for each cell, and a tile of
Godot has a layer for the physics, a layer for the ways and a layer for
the light. Some games give a third property: a cell can stop the light
and not a boid, or the bullets and not the sight.

### A wall has no height

A wall stops all the sight, from the ground up, and a see-through cell
stops none of it. A bird that flies over a wall is in a wall of the grid
of the boid that looks, so it is behind the wall. Real walls are not all
the same:

- **A low wall.** A see-through cell is a low wall that all the boids
  see over, from all the places. In a real place, a taller boid sees
  over more walls, a boid sees over a low wall from near it but not
  from far, and a boid that hides behind a low wall is out of the sight
  of a short boid.
- **A gap at the floor.** A wall or a door with a gap under it stops the
  sight of a boid, but light and shadow go through the gap: a boid in a
  dark room sees the light of a lamp in the next room under the door.

The library has none of these now. A later version can give a height to
each wall (a value of the cell for the sight, as the cost of the cell
for the ways), a height to the eye of a boid, and a gap at the floor for
light. Until then, a game can give a boid another sight with
`handle_sense/2`: it can add a boid behind a low wall to the neighbors,
for example with a second grid of the tall walls and
`boids_grid:clear/3`.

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
