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
ok = boids:set_terrain(World, land, [{4, 1}], #{}).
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
- **A door is a change of cells.** `boids:set_terrain/4` gives a
  terrain to cells of a grid of the world: an open terrain for a door
  that opens, and a blocked terrain for a door that closes.
  `boids:set_grid/3` again gives a new grid to the name. The two change
  the walls for all the boids, from their next step. A boid that is
  then in a blocked cell goes to the nearest walkable place at its next
  step.
- **On several nodes, each node has all the grids.** A grid is a fact
  of the world, as an obstacle: a change is for all the nodes, a node
  that comes later gets the grids, and after a split of the network the
  last change of a grid wins on all the nodes (see
  [A world on several nodes](nodes.md)). `boids:set_grid/3` sends the
  grid to each node. `boids:set_terrain/4` sends only the cells and the
  terrain, and each node changes its own grid: 202 bytes for a door of
  two cells, where a grid of 200 x 200 cells is 45 KB and a grid of
  1,024 x 1,024 cells is 1,180 KB.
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
| `bottom` | 0.0 | 0.0 | The height at which the terrain starts (see [The heights](#the-heights)). |
| `top` | | the sky | The height at which the terrain ends. |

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
- **A blocked terrain with no key `opacity` stops the sight.** Give
  `opacity => 0.0` to each blocked cell that a boid sees across: water,
  a hole, a low fence. It is also faster, because the boid then
  examines no line to its neighbors: for 350 boids on a land with 14 %
  of its cells blocked, a step took 12.7 ms with walls, and 9.1 ms with
  water (1 processor).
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
- **A change:** `boids:set_terrain/4` gives a terrain to cells of a
  grid of the world: ice that melts, a bush that burns, a window that
  breaks. `boids_grid:set_terrain/3` does the same for a grid that is
  not in a world.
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
  about 200 bytes. A door as cells is about 200 bytes too, with
  `boids:set_terrain/4`. With `boids:set_grid/3`, it is a new grid for
  each node: 4 KB for a grid of 60 x 60 cells, and 1,180 KB for a grid
  of 1,024 x 1,024 cells.
- **The limits.** A field of directions (`boids_field`) does not see an
  obstacle: a boid that follows a field slides around a small rock, but
  it can stop behind a large one. The rule `walls` does not see an
  obstacle either: use the rule `avoid`. Use cells for the large things
  that do not move, and obstacles for the few things that move or
  change.

### The heights

A world with two dimensions is flat, but real walls are not all the
same. A person sees over a low wall, a bridge stops only a tall
animal, and a door with a gap at the floor shows the feet of the person
behind it. A terrain thus has two heights: it starts at the key
`bottom`, and it ends at the key `top`. The body of a boid has heights
too (the option `body`): `bottom`, `top`, the height of its `legs` and
the height of its `eye`.

```erlang
%% A low wall (w), a bridge (b), and a door with a gap at the floor (d).
Town = boids_grid:from_rows([
    "....w....b....d....",
    "....w....b....d....",
    "....w....b....d...."
], #{terrains => #{
    $w => #{blocked => true, top => 1.0},
    $b => #{blocked => true, bottom => 3.0, top => 3.5},
    $d => #{blocked => true, bottom => 0.3}
}}),
{ok, World} = boids:start_world(#{
    bounds => {{0, 0}, {19, 3}},
    defaults => #{tick => manual, grid => town, rules => []}
}),
ok = boids:set_grid(World, town, Town),
Person = #{radius => 0.3, top => 1.8, eye => 1.7},
Giraffe = #{radius => 1.0, top => 5.5, legs => 2.0, eye => 5.3},
Bird = #{radius => 0.2, bottom => 10.0, top => 10.3},
Cat = #{radius => 0.2, top => 0.25},
%% Each boid goes to the right, 3 units in each second.
[{ok, _} = boids:add(World, #{id => Id, pos => Pos, vel => {3.0, 0.0}, body => Body})
 || {Id, Pos, Body} <- [
        {ann, {2.5, 0.5}, Person}, {bird, {2.5, 2.5}, Bird},
        {bob, {7.5, 0.5}, Person}, {tall, {7.5, 1.5}, Giraffe},
        {cat, {12.5, 1.5}, Cat}, {eve, {12.5, 2.5}, Person}
    ]],
ok = boids:step(World, 1.0),
At = fun(Id) -> {ok, #{pos := Pos}} = boids:lookup(World, Id), Pos end,
%% The low wall stops Ann at its edge, and the bird flies over it.
{Ax, 0.5} = At(ann),
true = Ax < 4.0 andalso Ax > 3.99,
{5.5, 2.5} = At(bird),
%% Bob goes below the bridge, which stops the giraffe.
{10.5, 0.5} = At(bob),
{Tx, 1.5} = At(tall),
true = Tx < 9.0 andalso Tx > 8.99,
%% The cat goes through the gap of the door, which stops Eve.
{15.5, 1.5} = At(cat),
{Ex, 2.5} = At(eve),
true = Ex < 14.0 andalso Ex > 13.99.
```

The sight has the same heights. A boid looks from the height of its
eye to the top of a neighbor and, when a thing dims that line, to its
bottom:

```erlang
Yard = boids_grid:from_rows([
    "....w....d....",
    "....w....d....",
    "....w....d...."
], #{terrains => #{
    $w => #{blocked => true, top => 1.0},
    $d => #{blocked => true, bottom => 0.3}
}}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {14, 3}}}),
ok = boids:set_grid(World, yard, Yard),
Person = #{radius => 0.3, top => 1.8, eye => 1.7},
{ok, Space, Ann} = boids:join(World, #{id => ann, pos => {2.5, 1.5}, grid => yard, body => Person}),
{ok, bob} = boids:add(World, #{id => bob, pos => {7.5, 1.5}, tick => manual, body => Person}),
{ok, eve} = boids:add(World, #{id => eve, pos => {11.5, 1.5}, tick => manual, body => Person}),
%% Ann sees Bob over the low wall. The door hides Eve.
[#{id := bob}] = boids:sense(Space, Ann),
%% A cat between the wall and the door looks from the height 0.25. It
%% sees the feet of Eve below the door, and the wall hides Ann.
Cat = boids_boid:new(#{id => cat, pos => {6.5, 1.5}, grid => yard, body => #{radius => 0.2, top => 0.25}}),
[#{id := bob}, #{id := eve}] = boids:sense(Space, Cat).
```

Water has a depth with the same two keys. A fish near the surface sees
a person who stands in a boat, and not a person who sits. A fish near
the bed sees no one, and the person sees less of it:

```erlang
%% A lake: its bed is at the height 0, and its surface at the height 3.
%% One cell of this water removes 30 % of the sight.
Lake = boids_grid:from_rows([
    "~~~~~~~~~~~~~~",
    "~~~~~~~~~~~~~~",
    "~~~~~~~~~~~~~~"
], #{terrains => #{$~ => #{opacity => 0.3, bottom => 0.0, top => 3.0}}}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {14, 3}}}),
ok = boids:set_grid(World, lake, Lake),
%% Two persons in boats, on the surface: Ann sits, and Bob stands.
{ok, ann} = boids:add(World, #{
    id => ann, pos => {1.5, 0.5}, tick => manual, body => #{radius => 0.3, bottom => 3.0, top => 4.0, eye => 3.9}
}),
{ok, bob} = boids:add(World, #{
    id => bob, pos => {1.5, 2.5}, tick => manual, body => #{radius => 0.3, bottom => 3.0, top => 4.8, eye => 4.7}
}),
%% A fish at 10 units from the boats, at a depth below the surface.
Fish = fun(Depth) ->
    boids_boid:new(#{
        pos => {11.5, 1.5}, grid => lake, perception => 30.0,
        body => #{radius => 0.1, bottom => 2.9 - Depth, top => 3.0 - Depth}
    })
end,
Space = boids:space(World),
[#{id := bob}] = boids:sense(Space, Fish(0.5)),
[] = boids:sense(Space, Fish(2.5)),
%% The part of the sight that stays from the eye of Bob to a point at
%% 10 units: near the surface, and near the bed.
Near = boids_grid:clarity(Lake, {1.5, 2.5}, {11.5, 2.5}, none, {4.7, 2.5}),
Deep = boids_grid:clarity(Lake, {1.5, 2.5}, {11.5, 2.5}, none, {4.7, 0.5}),
true = Near > 0.4 andalso Deep < 0.11,
%% Straight down from the boat to the same depth: 2.5 units of water.
Down = boids_grid:clarity(Lake, {1.5, 2.5}, {1.5, 2.5}, none, {4.7, 0.5}),
true = abs(Down - math:pow(0.7, 2.5)) < 1.0e-9.
```

- **The rule.** A thing stops, dims or pushes another thing only when
  the two have a height in common. A terrain goes from its `bottom` to
  its `top`, and a body does too. A touch counts: a cat with the top
  0.3 does not go below a door with the bottom 0.3.
- **A boid stands on a thing** when its bottom is at the top of that
  thing, or over it: a cell or an obstacle does not stop a boid that
  stands on it. A boid with `bottom => 3.5` walks on a bridge with
  `top => 3.5`.
- **The defaults change nothing.** A terrain with no heights goes from
  the ground to the sky, and a body with no heights is at the ground.
  Each wall then stops each boid, and hides the boids behind it.
- **The walk.** A blocked cell, a blocked obstacle and a blocked body
  stop only a boid whose body has a height in common with them. The
  legs are a part of the body for the walk.
- **The ground.** Mud and ice change the movement of a boid only when
  its body starts at the ground: a bird is not slow over the mud.
- **The sight.** A line of sight starts at the height of the eye, and
  ends at the top or at the bottom of the neighbor. A cell, an obstacle
  or a body dims the line only on the part of the line that is at its
  heights. The same low wall hides a cat from a far person, and not
  from a person who is at the wall.
- **The length of a line** is its real length, with its heights: a
  line that goes down is longer than its length on the map. Thus deep
  water dims the line from a boat to a fish more than shallow water
  does, also when the fish is below the boat. The heights have the unit
  of the positions, and a height is 0 or more: put the height 0 at the
  bed of the deepest water. The distance that a boid sees
  (`perception`) stays a distance on the map.
- **The legs.** A body hides only from the top of its legs to its top:
  a cat sees between the legs of a giraffe. Use them for an animal
  with long legs, a table, a cart.
- **An obstacle** has the same two keys in its terrain
  (`boids:set_obstacle/5`): a cloud with `bottom => 2.0`, a low rock
  with `top => 0.5`.
- **A boid with no body** is a point on the ground, and it looks from
  the ground. It goes below a door with a gap: give a body with a `top`
  to each boid that the door must stop.
- **The rules.** The rule `walls` gets only the walls with a height in
  common with the body, and the rule `avoid` only such obstacles. For
  the rules `separation` and `dodge`, two bodies with no height in
  common are two points.
- **Three dimensions.** A world with three dimensions has no grid, and
  the position of a boid has its height: the heights of the bodies and
  of the obstacles have no effect there.
- **The cost.** A grid in which no terrain has heights keeps nothing
  more, and a step in which nothing that dims has heights makes one
  line for each neighbor, as before. With heights, a boid makes a
  second line for each neighbor that a thing dims. For one boid with 14
  neighbors that each have a radius and the opacity 0.3, the sight and
  the rules took 9.0 µs, and 10.1 µs when each boid also has a top and
  an eye. In a world of 1,000 boids among rooms, a step of all the
  boids (`boids:step/2`) took 13.6 ms with no body and 13.8 ms with the
  body of a person (the radius 0.3, the top 1.8, the eye 1.7). With
  walls that have the top 2.5, it took 13.5 ms. With walls that have
  the top 1.0, over which each person sees more neighbors, it took
  14.0 ms. When each person also has the opacity 0.3, it took 15.3 ms
  and 14.9 ms (the median of 3 runs, and the runs differ by about
  1 ms).
- **The limits.**
  - A terrain has one bottom and one top: a wall with a window is two
    kinds of cells, and not one cell with a hole.
  - The ground is flat. A boid on a bridge is a boid with its bottom
    at the top of the bridge, and your code changes its body at the
    start of the bridge. There are no slopes and no stairs.
  - A boid makes two lines to a neighbor: to its top, and to its
    bottom. It does not see a neighbor of which only the middle shows.
  - A line straight up or down touches no circle: an obstacle or a
    body does not dim the line to a neighbor at the same place on the
    map. A cell does.
  - A field of directions (`boids_field`) does not read the heights: a
    bridge and a low wall are walls for a way. Make the field from a
    grid in which the cells below the bridge are open.
  - Light does not go through a gap. A lamp behind a door is a thing
    of your game.

These are the usual ways of games. The maps of Doom give a floor and a
ceiling to each sector, and a thing goes through an opening only when
its height fits. The tiles of Dwarf Fortress and the voxels of
Minecraft have one more dimension for the same question. Two heights
for each terrain and each body are less: a world that stays flat, with
low walls, bridges, doors with a gap and birds.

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
