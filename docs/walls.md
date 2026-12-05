# The walls of a world

A grid tells where a boid can walk. This page tells how a world keeps
its grids, how a grid limits a boid with no force, how a wall hides
boids, how the terrain of a cell changes the sight and the movement of
a boid, how a door opens, and how the cells of a grid are hexagons. The
ways around the walls are on [The fields of directions](fields.md).

The rules give forces, and the forces add: no rule can stop a boid at a
wall. A grid tells where a boid can walk, and the option `grid` of a
boid is a hard limit that no force can pass.

```erlang
%% A land of 100 x 30 with a wall in the middle: # is a blocked cell.
Land = boids_grid:from_rows([
    "..........",
    "....##....",
    ".........."
], #{cell_size => 10.0}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {100, 30}}, defaults => #{grid => land}}),
ok = boids:set_grid(World, land, Land),
{ok, _People} = boids:populate(World, 20, #{rules => [{wander, 1.0}, {walls, 2.0}]}),
{ok, _Bird} = boids:add(World, #{pos => {50, 15}, grid => none}),
%% A door opens in the wall.
ok = boids:set_grid(World, land, boids_grid:set_cost(Land, [{4, 1}], 1)).
```

- **The world owns the walls.** A grid (`boids_grid`) is a fact of the
  world with a name, as an obstacle: `boids:set_grid/3`,
  `boids:remove_grid/2`, `boids:grid/2`. A grid comes from a list of
  blocked cells, from rows of text, or from a function that tells for
  the center of each cell if it is blocked. A cell also has a terrain:
  its cost for a search of ways, its opacity for the sight, and the
  speed and the traction of its ground (see
  [The terrains](#the-terrains)).
- **A boid has the name of its grid:** `grid => Name`, or `none` (the
  default). That grid is the land where the boid lives: its cells stop
  the walk of the boid, stop or dim its sight, and change its speed.
  The option `defaults` of the world gives the name to all the boids,
  and a boid of another kind can have another value: walls for people,
  and not for birds. A name with no grid is as `none`.
- **A boid reads only the cells near it.** At each step, it reads one
  byte for its own cell: the number of steps to the nearest wall. Only
  when a wall is near, it reads the cells of its step, the cells in the
  margin of the rule `walls`, and the cells on the line to a neighbor.
  It does not look at the full grid, and it makes no plan with it. It
  knows a far place only from a field of directions, which the world
  calculates (see "The grid of a boid" in `boids_boid`).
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
  have the option `grid`.
- A grid of 200 x 200 cells with walls and open cells is 45 KB, in
  binaries that all the boids share (see "How a grid keeps its cells"
  in `boids_grid`). A boid keeps the grid that it read, and reads it again only
  after a change. With 1,000 boids, the limit makes a step 2 % longer.

`examples/bridge.exs` measures boids that carry things across a river on
a narrow bridge: `mix run examples/bridge.exs grid 1`. With
`separation` and no limit, 21 % of the steps of the boids end in the
water (the mean of 10 runs). With the option `grid`, none does.

## The sight

A wall that stops a boid also stops its sight. A boid with `grid =>
Name` does not see a boid behind a wall of that grid: the line between
the two boids goes through no wall, or the boid does not see the
other. A door that is open for the boid is open for its sight too.
Water stops a boid, but not its sight, and dark glass removes a part of
the sight (see [The terrains](#the-terrains)).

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
{ok, _Guard} = boids:add(World, #{id => guard, pos => {25, 25}, perception => 60, grid => land}).
```

- **What the boid does not see, its rules do not see.** The rules,
  `handle_sense/2` and `handle_decide/2` get only the neighbors that the
  boid sees. `separation`, `cohesion` and `alignment` do not act through
  a wall, and `flee`, `seek` and `pursue` with the target `{group,
  Group}` do not find a boid behind a wall. A target `{boid, Id}` comes
  from the world, not from the sight: a boid finds its leader behind a
  wall.
- **Only the walls of the grid of the boid.** A boid with `grid =>
  none` sees through all the walls: a bird over the town sees the
  people in the houses. A wall of the grid of another kind does not hide a boid
  either.
- **An obstacle with a terrain hides too.** A rock hides the boids
  behind it, and smoke dims the sight: see "Obstacles with a terrain".
  An obstacle with no terrain (`boids:set_obstacle/4`) hides nothing,
  and stops no boid: only the rule `avoid` steers around it.
- A boid in a blocked cell (a door closed on it) looks from the nearest
  walkable place, where it goes at the start of its movement. With
  `wrap`, the line goes to the nearest position of the other boid, also
  across a side of the box. `max_neighbors` counts only the boids that
  the boid sees. The edges of hexagons hide boids as the walls of
  squares.
- `gen_boid`, `boids:step/2` and `boids:sense/2` (a process of
  `boids:join/2`) obey the walls. `boids_boid:perceive/3` takes the
  grid in its argument `Seen`, and `boids_boid:perceive/2` has no grid.
- **The cost** is one read of a byte for the boid, and one line through
  the grid (`boids_grid:clarity/4`) for each neighbor in the angle of
  the boid that is not near. The grid keeps for each cell the number of
  steps to the nearest cell that dims the sight
  (`boids_grid:clearance/3`): a neighbor nearer than that needs no
  line, and a line goes many cells in one step where the land is open.
  A line costs about 0.2 µs for a neighbor in the cell of the boid,
  0.35 µs for a neighbor up to 3 cells away, and 0.6 µs up to 10 cells
  (the mean of 1,000 lines in a grid of rooms). In open land, a line of
  up to 10 cells costs 0.3 µs. In a world of 1,000 boids among rooms,
  each with the rules of a flock and about 14 neighbors, a step of all
  the boids (`boids:step/2`) took 13.5 ms in place of 12.9 ms with no
  sight (the median of 5 runs): about 5 % more.

## The terrains

A cell is not only open or blocked. Water stops the walk, but a boid
sees across it, and less far across deep water. Dark glass removes a
part of the sight. A bush hides a boid, but does not stop it. Mud makes
a boid slow, and a boid does not turn easily on ice. Each cell of a
grid has a terrain with these properties:

| Key | Open land | A wall | What it does |
|---|---|---|---|
| `blocked` | `false` | `true` | A boid cannot be in the cell. |
| `opacity` | 0.0 | 1.0 | The part of the sight that one cell removes. |
| `speed` | 1.0 | | It multiplies the limits of the speed of a boid in the cell. |
| `traction` | 1.0 | | It multiplies the force of the rules of a boid in the cell. |
| `cost` | `1 / speed` | | The cost of the cell for a way. |
| `data` | | | A term of yours: a name, a color. |

```erlang
%% A river (~) with a rock (#) in it, and a pane of dark glass (g).
Land = boids_grid:from_rows([
    "....~....",
    "....#....",
    "....g...."
], #{cell_size => 10.0, terrains => #{
    $~ => #{blocked => true, opacity => 0.0},
    $g => #{blocked => true, opacity => 0.5}
}}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {90, 30}}}),
ok = boids:set_grid(World, land, Land),
%% The fisher sees the deer across the water, but not the fox behind
%% the rock. The fisher cannot walk on the water.
{ok, _Deer} = boids:add(World, #{id => deer, pos => {75, 5}}),
{ok, _Fox} = boids:add(World, #{id => fox, pos => {75, 15}}),
{ok, _Fisher} = boids:add(World, #{id => fisher, pos => {15, 5}, perception => 70, grid => land}),
%% One cell of the glass keeps half of the sight: a boid sees through
%% it to half of its perception.
Clarity = boids_grid:clarity(Land, {35, 25}, {55, 25}),
true = abs(Clarity - 0.5) < 1.0e-9.
```

- **Water** (blocked, with the opacity 0) stops the walk, and not the
  sight. With an opacity, the water has a depth: across 1 cell of water
  with the opacity 0.2, 80 % of the sight stays, and across 4 cells
  41 %.
- **Glass** (blocked, with an opacity) has a tint. A line at an angle
  is longer in the glass, and keeps less of the sight.
- **A bush, smoke, a curtain** (open, with an opacity): a boid walks
  into it. It hides a boid that is far in it, and two boids in the
  same bush see each other when they are near.
- **The sight has a distance.** The parts of all the cells of the line
  are multiplied: this is the clarity of the line
  (`boids_grid:clarity/3`), from 1.0 to 0.0. A boid sees a neighbor
  when its distance is not more than `perception * clarity`. Such a
  neighbor has the key `clarity` in its map, for your rules and
  callbacks.
- **For the walk, a blocked terrain is a wall** with each opacity:
  the option `grid`, the rule `walls`, the fields of directions
  (`boids_field`) and the ways go around it.

```erlang
%% Mud (m) and ice (i).
Field = boids_grid:from_rows(["..mmm..iii.."], #{terrains => #{
    $m => #{speed => 0.5},
    $i => #{traction => 0.1}
}}),
%% In the mud, a boid has half of its speed, and a way through the mud
%% costs two times more.
{0.5, 1.0} = boids_grid:ground(Field, {3.5, 0.5}),
2.0 = boids_grid:cost(Field, {3, 0}),
%% On the ice, the rules have a tenth of their force.
{1.0, 0.1} = boids_grid:ground(Field, {8.5, 0.5}).
```

- **Mud, sand, a road** (`speed`): the limits of the speed of a boid
  (`max_speed` and `min_speed`) are multiplied while it is in the cell.
  The cost of the terrain is `1 / speed` when you give no cost: a field
  of directions goes around the mud when the way around takes less
  time.
- **Ice** (`traction`): the force of the rules is multiplied. The boid
  keeps its velocity, and it turns, starts and stops slowly.
- **A change:** `boids_grid:set_terrain/3` gives a terrain to cells:
  ice that melts, a bush that burns, a window that breaks. Give the new
  grid to the world with `boids:set_grid/3`, as for a door.
- **A terrain is for all the boids of the grid.** A boat and a bird
  have another grid, or `grid => none`.
- **A grid keeps a list of its terrains,** and for each cell only the
  number of its terrain: 1 bit for a grid of walls and open cells. It
  also keeps one byte for each cell: the number of steps to the nearest
  blocked cell and to the nearest cell with an opacity. With it, the
  limit of the walk, the rule `walls` and the sight read one byte when
  nothing is near. A grid of 1,024 x 1,024 cells is 1,152 KB, and
  8,192 KB with one float for each cell. See "How a grid keeps its
  cells" in `boids_grid`.

These are the usual ways of games. A map of libtcod has the flags
`transparent` and `walkable` for each cell, and a tile of Godot has a
layer for the physics, a layer for the ways and a layer for the light.
The terrains of Cataclysm: Dark Days Ahead and of The Battle for
Wesnoth have a cost of movement. The list of terrains with a small
number for each cell is the palette of the chunks of Minecraft, where
the number of bits for each block also grows with the number of the
kinds of blocks in the chunk. The opacity for each length is the law of
Beer and Lambert for light in water and in smoke. The number of steps
to the nearest wall is a distance field, and a line that goes along it
in large steps is the "sphere tracing" of the programs that draw
pictures.

### Obstacles with a terrain

A cell is a good wall for a thing that is large and does not move. A
door that opens, a cart that moves, a cloud of smoke that grows and a
puddle are small things that change. Each of them is an obstacle of the
world with a terrain (`boids:set_obstacle/5`): a circle with the keys
of the terrain of a cell, and no new grid.

```erlang
%% A rock: it stops the boids of the land, and it hides the boids behind it.
ok = boids:set_obstacle(World, rock, {40, 20}, 3.0, #{blocked => true, grid => land}),
%% Smoke: it stops no boid. A line through its center loses 70 % of the sight.
ok = boids:set_obstacle(World, smoke, {60, 20}, 8.0, #{opacity => 0.7}),
%% A puddle of mud: a boid in it has half of its speed.
ok = boids:set_obstacle(World, mud, {20, 20}, 6.0, #{speed => 0.5, grid => land}),
%% A door: your code removes the obstacle to open it.
ok = boids:set_obstacle(World, door, {50, 40}, 1.0, #{blocked => true}),
ok = boids:remove_obstacle(World, door).
```

- **The walk.** A boid does not go into a blocked obstacle. It slides
  along the round edge, in the same step as along the edges of the
  cells: the first contact of the line of its movement stops it. A
  boid in the circle (a door that closes on it) goes to the nearest
  place of the edge at the start of its next step.
- **The sight.** A line through the center of an obstacle with the
  opacity `O` keeps `1 - O` of the sight, and a shorter line through
  the circle keeps more: `(1 - O) ^ (L / D)` for the length `L` in a
  circle of the diameter `D`. This is the law of the cells, with the
  diameter as the side of one cell. The parts of the cells and of the
  obstacles of a line are multiplied.
- **The ground.** The `speed` and the `traction` of each obstacle that
  has the boid in its circle multiply those of the cell of the boid.
- **The key `grid`.** With `grid => Name` in its terrain, the obstacle
  is on that land: it acts only on the boids with the option `grid` of
  that name. A bird with `grid => none` flies over the rock, and sees
  over it. With no such key, the obstacle acts on all the boids, also
  on those with no grid. A world with no grid can thus have rocks and
  smoke.
- **The rule `avoid`** steers a boid around each obstacle that acts on
  it. A boid with no such rule touches a rock, and slides around it.
- **A change** is `boids:set_obstacle/5` again: a new center, a new
  radius or a new terrain. The world sends one small fact to each node,
  and not a grid.
- **The cost.** A boid gets only the obstacles near it (see "The
  world" in [A world of boids](world.md)). With no obstacle with a
  terrain near a boid, its step costs the same as before. An obstacle
  with an opacity near a boid costs one line for each neighbor that is
  farther than the edge of the obstacle: about 0.15 µs for each line
  and each obstacle. One rock or one cloud of smoke near a boid with 14
  neighbors added 1.6 to 2.0 µs to a step of 5.0 µs. In a world of
  1,000 boids among rooms, a step of all the boids (`boids:step/2`)
  took 13.6 ms with no obstacle, 14.7 ms with 100 obstacles with no
  terrain, 15.3 ms with 100 rocks and 15.5 ms with 100 clouds of smoke
  (the radius 1.5, the median of 7 runs, and the runs differ by about
  0.7 ms).
- **The bytes for a node.** The fact of an obstacle with a terrain is
  about 200 bytes. A door as a cell is a new grid for each node: 4 KB
  for a grid of 60 x 60 cells, and 1,180 KB for a grid of 1,024 x 1,024
  cells.
- **The limits.** A field of directions (`boids_field`) does not see an
  obstacle: a boid that follows a field slides around a small rock, but
  it can stop behind a large one. The rule `walls` does not see an
  obstacle either: use the rule `avoid`. Use cells for the large things
  that do not move, and obstacles for the few things that move or
  change.

### A wall has no height

A terrain stops or dims the sight from the ground up, for all the
boids and from all the places. A bird that flies over a wall is in a
wall of the grid of the boid that looks, so it is behind the wall. Real
walls are not all the same:

- **A low wall.** A blocked terrain with the opacity 0 is a low wall
  that all the boids see over, from all the places. In a real place, a
  taller boid sees over more walls, a boid sees over a low wall from
  near it but not from far, and a boid that hides behind a low wall is
  out of the sight of a short boid.
- **A gap at the floor.** A wall or a door with a gap under it stops the
  sight of a boid, but light and shadow go through the gap: a boid in a
  dark room sees the light of a lamp in the next room under the door.

The library has none of these now. A later version can give a height to
a terrain (one more key, as the opacity), a height to the eye of a
boid, and a gap at the floor for light. Until then, a game can give a
boid another sight with `handle_sense/2`: it can add a boid behind a
low wall to the neighbors, for example with a second grid of the tall
walls and `boids_grid:clarity/3`.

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
{ok, World} = boids:start_world(#{bounds => boids_grid:bounds(Map), defaults => #{grid => land}}),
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
hexagons, with water and bridges), 350 boids walk for 60 s with `grid`. With squares of
0.25 of the width of a hexagon and `blocked => fun(Center)`, 4.3 to 5.0 %
of the positions are in a hexagon of water: the part of a square at the
edge of a hexagon that is outside the hexagon. With the grid of
hexagons, none is. A step of 1,000 boids with the option `grid` takes 4 % more
time on hexagons than on squares of the same size.
