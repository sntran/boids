-module(boids_grid).
-moduledoc """
A grid of cells: the places where a boid can walk, what each place
costs, and how much a boid sees through it. Each cell has a terrain:
the properties of its ground (see "The terrains"). The cells are
squares, or hexagons (see "A grid of hexagons").

```erlang
Grid = boids_grid:from_rows([
    "..........",
    "....##....",
    "....##....",
    ".........."
], #{cell_size => 2.0}),
false = boids_grid:walkable(Grid, {9.0, 3.0}),
none = boids_grid:hit(Grid, {1.0, 1.0}, {19.0, 1.0}),
{_At, {1.0, 0.0}} = boids_grid:hit(Grid, {1.0, 3.0}, {19.0, 3.0}).
```

The cell `{I, J}` is the square from `Origin + {I, J} * CellSize`, with
the side `CellSize`. The first row of `from_rows/2` is the row `J = 0`.
A place outside the grid is a wall: it is blocked, and it hides.

The functions read the grid for the code of a boid:

- `walkable/2`, `blocked/2`, `cost/2` and `terrain/2` tell what is at a
  place.
- `hit/3` gives the first contact of a line with a blocked cell, and
  the direction of that edge: the limit of the movement of a boid.
- `clarity/3` gives the part of the sight that stays along a line: the
  sight of a boid.
- `ground/2` gives the speed and the traction of the ground at a
  position.
- `clearance/3` gives a distance around a position in which nothing
  stops the walk, or the sight: one read, before a slower function.
- `nearest/2` gives the walkable place nearest to a position: for a
  boid in a cell that became blocked.
- `walls/3` gives the walls near a position: for a force away from
  them.
- `steps/2` gives the steps from a cell to the cells around it, with
  their costs: for a search of the shortest way.

**A grid has two dimensions.**

## The terrains

A cell is not only open or blocked. Water stops the walk, but a boid
sees across it, and less far across deep water. Dark glass removes a
part of the sight. Mud makes a boid slow, and a boid does not turn
easily on ice. A terrain has these properties: a map (or a list of
`{Key, Value}`), and each key has a default.

| Key | Default | Description |
|---|---|---|
| `blocked` | `false` | `true`: a boid cannot be in the cell. |
| `opacity` | `1.0` for a blocked terrain, `0.0` for an open one | The part of the sight that one cell of the terrain removes: from 0 (clear) to 1 (a wall). See "The sight through the cells". |
| `speed` | `1.0` | In the cell, the limits of the speed of a boid (`max_speed` and `min_speed`) are multiplied by this number, which is more than 0. Mud: 0.5. A road: 1.5. |
| `traction` | `1.0` | In the cell, the force of the rules of a boid is multiplied by this number, which is 0 or more. Ice: 0.1. The boid turns, starts and stops slowly. |
| `cost` | `1 / speed` | The cost of the cell for a way (`steps/2`, `boids_field`): a number more than 0. With the default, the cost of a way is its time. |
| `data` | `undefined` | A term of yours: a name, a color. The library does not read it. |
| `bottom` | `0.0` | The height at which the terrain starts: 0.3 for a door with a gap at the floor. See "The heights". |
| `top` | `infinity` | The height at which the terrain ends: 1.0 for a low wall. See "The heights". |

`blocked => true` with no other key is a wall, and the empty map is an
open cell with the cost 1. For a blocked terrain, `speed`, `traction`
and `cost` have no effect: its cost is `infinity`.

```erlang
Land = boids_grid:from_rows([
    "....#.....",
    "....#..mm.",
    "~~~~~~~mm.",
    "....g....."
], #{terrains => #{
    $~ => #{blocked => true, opacity => 0.0, data => water},
    $g => #{blocked => true, opacity => 0.4, data => glass},
    $m => #{speed => 0.5, data => mud}
}}),
%% Water stops the walk, but not the sight.
true = boids_grid:blocked(Land, {2, 2}),
1.0 = boids_grid:clarity(Land, {1.5, 0.5}, {1.5, 3.5}),
%% A wall stops the two.
0.0 = boids_grid:clarity(Land, {3.5, 0.5}, {5.5, 0.5}),
%% Mud: half the speed, and thus two times the cost.
{0.5, 1.0} = boids_grid:ground(Land, {7.5, 1.5}),
2.0 = boids_grid:cost(Land, {7, 1}),
#{data := mud, speed := 0.5} = boids_grid:terrain(Land, {7, 1}).
```

- **In `from_rows/2`,** the option `terrains` gives the terrain of a
  character. `#` is a wall, `.` and a space are open cells, and a digit
  is an open cell with that cost, when the option does not give them.
- **In `new/1`,** the option `terrains` is a list of `{Terrain, Cells}`.
  The options `blocked` and `costs` are for the two most usual
  terrains: a wall, and an open cell with a cost.
- **A change:** `set_terrain/3` gives a terrain to cells, and
  `set_cost/3` gives them a cost, or makes them walls. The result is a
  new grid.
- **A boid** with the option `grid` obeys the terrains of its grid:
  it does not go into a blocked cell, it sees less through a cell with
  an opacity, and the speed and the traction of its cell change its
  movement (see `boids_boid`).

## The sight through the cells

`clarity/3` gives the part of the sight that stays along a line: 1.0
when nothing dims the line, and 0.0 when a wall is on it. A line of the
length `L` (in cells) in a terrain with the opacity `O` keeps `(1 - O)
^ L` of the sight. The parts of all the cells of the line are
multiplied.

```erlang
Lake = boids_grid:from_rows(["..~~~~.."], #{terrains => #{$~ => #{blocked => true, opacity => 0.2}}}),
%% 4 cells of water, each of which removes 20 % of the sight.
true = abs(boids_grid:clarity(Lake, {1.5, 0.5}, {6.5, 0.5}) - math:pow(0.8, 4)) < 1.0e-9.
```

- **Water has a depth:** across 1 cell of this water, 80 % of the sight
  stays, across 4 cells 41 %, and across 10 cells 11 %. A boid sees a
  neighbor only to the distance `perception * clarity` (see "The sight"
  in `boids_boid`): the more water is on the line, the nearer the
  neighbor must be.
- **Glass:** a window of one cell with the opacity 0.4 keeps 60 % of
  the sight on a line straight through it, and less on a line at an
  angle, because that line is longer in the glass.
- **A bush** (an open terrain with an opacity) hides a boid that is far
  in it, and does not hide a boid at its side. Two boids in the same
  bush see each other when they are near.
- **A wall** has the opacity 1: a line that touches a wall has the
  clarity 0.0, also when it starts or ends in the wall. The line does
  not go between two walls that touch at a corner.
- **A terrain has heights:** with the keys `bottom` and `top`, a
  terrain stops or dims only the lines at its heights. See "The
  heights".

## The heights

A terrain that stops or dims has two heights: it starts at the key
`bottom`, and it ends at the key `top`. With the defaults, it goes from
the ground to the sky. With other numbers, it is a low wall, a bridge,
a door with a gap at the floor or a layer of fog.

```erlang
Yard = boids_grid:from_rows(["....w.....b...."], #{terrains => #{
    $w => #{blocked => true, top => 1.0},
    $b => #{blocked => true, bottom => 3.0, top => 3.5}
}}),
%% A person has the heights from 0.0 to 1.8. The low wall stops the
%% person, and the bridge does not.
false = boids_grid:walkable(Yard, {4.5, 0.5}, {0.0, 1.8}),
true = boids_grid:walkable(Yard, {10.5, 0.5}, {0.0, 1.8}),
%% A bird at the height 3.2 flies over the low wall, and not through
%% the bridge.
true = boids_grid:walkable(Yard, {4.5, 0.5}, {3.2, 3.2}),
false = boids_grid:walkable(Yard, {10.5, 0.5}, {3.2, 3.2}),
%% A line of sight from the height 1.7 to the height 1.8 goes over the
%% low wall, and below the bridge.
1.0 = boids_grid:clarity(Yard, {0.5, 0.5}, {14.5, 0.5}, none, {1.7, 1.8}),
%% The wall hides the ground behind it from a far place, and not from
%% a near place.
+0.0 = boids_grid:clarity(Yard, {0.5, 0.5}, {6.5, 0.5}, none, {1.7, 0.0}),
1.0 = boids_grid:clarity(Yard, {3.5, 0.5}, {8.5, 0.5}, none, {1.7, 0.0}).
```

- **A span** is the two heights of a thing: `{Bottom, Top}`. The top
  can be `infinity`. Two spans have a height in common when each of
  them starts at or below the end of the other: a touch counts.
- **The walk.** `walkable/3`, `hit/5`, `nearest/4` and `walls/5` have a
  span for the thing that moves. A blocked cell stops it only when the
  terrain of the cell and the thing have a height in common. A thing
  with its bottom at the top of the terrain, or over it, stands on the
  cell: the cell does not stop it.
- **The sight.** `clarity/5` has a height for each end of the line. A
  cell dims the line only on the part of it that is at the heights of
  the terrain of the cell. A line goes over a low wall, below a bridge
  and through the gap of a door.
- **The length of a line with heights** is its real length: a line
  that goes down is longer than its length on the ground. Thus water
  with a bottom and a top has a depth: the line from a boat to a deep
  fish has more water on it than the line to a fish near the surface.
  The heights have the unit of the positions.
- **The functions with no height** do not read the heights: for
  `walkable/2`, `hit/4`, `nearest/3`, `walls/4` and `clarity/4`, each
  terrain goes from the ground to the sky. A field of directions
  (`boids_field`) and `steps/2` do not read them either: a bridge is a
  wall for a way. Make the field from a grid in which the cells below
  the bridge are open.
- **The ground has no height.** `ground/2` gives the speed and the
  traction of a cell. A boid uses them only when its body starts at the
  ground (see "The heights" in `boids_boid`).
- **A terrain that does not stop and does not dim** (not blocked, with
  the opacity 0) has no heights: the grid keeps the defaults for it.
- **A boid** has heights with the option `body`: the keys `bottom`,
  `top`, `legs` and `eye` (see "The heights" in `boids_boid`).
- **The cost.** A grid in which no terrain has heights keeps nothing
  more, and its lines cost the same as with no heights.

## How a grid keeps its cells

A grid keeps a list of its terrains, and for each cell only the number
of its terrain: 1 bit for 2 terrains, 2 bits for 4, 4 bits for 16, 8
bits for 256, 16 bits for 65,536, and 32 bits for more. A grid with one
terrain keeps no number. This is the palette of the maps of many games.

The grid also keeps one byte for each cell, the clearances: the number
of steps from the cell to the nearest blocked cell, and to the nearest
cell with an opacity, to a limit of 15 steps. With these, most reads
are one byte:

- `walkable/2` and `blocked/2` read one byte.
- `hit/4` and `walls/4` read one byte when no blocked cell is in their
  distance: they do not look at the cells around.
- `clarity/4` goes many cells in one step where no cell dims the sight,
  and a boid does not call it for a neighbor nearer than
  `clearance(Grid, Pos, sight)`.

The cells and the clearances are in binaries. A binary of more than 64
bytes is not copied from process to process: all the processes with the
same grid share one copy. A grid of 1,024 x 1,024 cells with walls and
open cells is 1,152 KB (9 bits for each cell), and a grid of 200 x 200
cells 45 KB. With one float for each cell, they were 8,192 KB and
313 KB.

The clearances are a distance field with a limit, from a distance
transform in two passes. A line that goes many cells in one step along
such a field is "sphere tracing".

- **Two grids with the same cells are equal terms:** the terrains are
  in the order of the terms, and a terrain with no cell is not in the
  list. A grid from `from_rows/2`, from `new/1`, or after changes
  compares equal (`==`) to another with the same cells.
- **A new grid** costs the work for its cells that are not open land,
  and for the clearances near them. A grid of 1,024 x 1,024 cells with
  200,000 cells of water in bands takes about 0.1 s, and an open grid
  of that size less than 1 ms.
- **A change** (`set_terrain/3`, `set_cost/3`) makes a new binary of
  the numbers, and calculates the clearances only in the 14 cells
  around the cells that changed: one rectangle for each group of cells
  that are far from the others. One cell takes about 0.1 ms in a grid
  of 200 x 200 cells and 0.2 ms in a grid of 1 million cells, and a
  door of 80 cells 0.15 ms to 0.4 ms. In a larger grid, only the copy
  of the two binaries takes more time.
- **A change that brings a terrain that the grid did not have,** or
  that removes the last cell of a terrain, gives new numbers to all the
  cells: about 2 ms for 1 million cells. A door between a wall and an
  open cell that are each in other places of the grid does not do that.
- **Keep the number of terrains small.** A cost that is different for
  each cell (a height, a noise) makes a terrain for each cell: the list
  of the terrains is then larger than the cells, and each process has
  a copy of it. Round such costs to some values.

## A grid of hexagons

With the option `shape => {hex, Orientation, Offset}` of `new/1` and
`from_rows/2`, the cells are regular hexagons. A hexagon has 6
neighbors, and two hexagons never touch only at a corner.

```erlang
Hexes = boids_grid:from_rows([
    "......",
    "..##..",
    "......"
], #{shape => {hex, pointy, odd}}),
{hex, pointy, odd} = boids_grid:shape(Hexes),
{3, 1} = boids_grid:cell(Hexes, boids_grid:center(Hexes, {3, 1})),
false = boids_grid:walkable(Hexes, boids_grid:center(Hexes, {3, 1})),
%% The cell {4, 1} has 6 neighbors, and one of them is blocked.
5 = length(boids_grid:steps(Hexes, {4, 1})).
```

- **The four layouts.** `Orientation` is `pointy` (a corner at the top:
  the hexagons make rows) or `flat` (a side at the top: the hexagons
  make columns). `Offset` tells which rows (pointy) or columns (flat)
  are half a hexagon farther: the `odd` or the `even` ones. A pointy
  row in offset is half a hexagon farther along x, and a flat column in
  offset half a hexagon farther along y. These are the layouts "odd-r",
  "even-r", "odd-q" and "even-q" of Red Blob Games
  (<https://www.redblobgames.com/grids/hexagons/>). They are also the
  "stagger index" `odd` or `even` of a staggered map of the editor
  Tiled, with the "stagger axis" `y` for `pointy` and `x` for `flat`:
  a map from Tiled has the same cells.
- **The cells are in offset coordinates:** `{I, J}`, the column and the
  row, as for squares. The binary of the costs, `costs/1`, `cost/2`,
  `set_cost/3`, `blocked/2` and `from_rows/2` (the character `I` of the
  row `J` is the cell `{I, J}`) are the same for the two shapes. The
  calculations change the cells to cube coordinates and back: you do
  not see them. A flat grid is a pointy grid with x and y changed.
- **`cell_size` is the width of a hexagon:** the distance between the
  centers of two neighbors, which is the width across two opposite
  sides. A step to a neighbor is 1 cell, as on squares. A side of a
  hexagon is `cell_size / math:sqrt(3)`. Only regular hexagons: for
  the hexagons of a map of Tiled with another `hexsidelength`, scale
  the world.
- **`origin` is the corner of the rectangle around all the hexagons,**
  and `bounds/1` gives that rectangle. With pointy hexagons of the
  width `W`, `C` columns and `R` rows, it is `(C + 0.5) * W` wide and
  `(1.5 * R + 0.5) * W / math:sqrt(3)` high (flat: x and y changed).
  With one row (pointy) or one column (flat), the rectangle is that of
  two: half a hexagon more along the row or the column. A place of the
  rectangle outside all the hexagons of the grid is blocked.
- **The option `blocked => fun(Center)`** gets the center of each
  hexagon.
- **The functions that a boid reads** (`walkable/2`, `hit/4`,
  `nearest/3` and `walls/4`) use the 6 edges of the hexagons: a boid
  slides along an edge at each angle, and the rule `walls` pushes it
  away from the edges. `steps/2` gives the 6 neighbors.
- **With a box (`wrap`), a grid of hexagons repeats only with an even
  number of rows (pointy) or columns (flat),** and only in a box of the
  size `{C * W, R * W * math:sqrt(3) / 2}` (pointy) or
  `{C * W * math:sqrt(3) / 2, R * W}` (flat): the period of the grid.
  Give that box to the world as its `bounds`, with `wrap => true`. In
  it, a cell outside the grid is the cell `{I mod C, J mod R}`. In a box
  of another size, a cell outside the grid is blocked. The box of the
  period is smaller than `bounds/1`: the halves of the hexagons at a
  side of the box continue at the opposite side. `walkable/2` has no
  box: a place in such a half is not walkable for it, but `hit/4`,
  `nearest/3` and `walls/4` with the box read it at its place in the
  grid.
- **A field of directions on hexagons** (`boids_field`) has a march of
  its own, on the triangles between the centers of three neighbors (see
  "A field on hexagons" in `boids_field`).
""".

-export([new/1, from_rows/2, is_grid/1, shape/1]).
-export([size/1, cell_size/1, origin/1, bounds/1]).
-export([cell/2, center/2, cost/2, costs/1, blocked/2, walkable/2, walkable/3]).
-export([terrain/1, terrain/2, terrains/1, set_terrain/3, set_cost/3, ground/2]).
-export([steps/2, hit/3, hit/4, hit/5, clarity/3, clarity/4, clarity/5, clearance/3]).
-export([nearest/2, nearest/3, nearest/4, walls/3, walls/4, walls/5]).
-export([ways/3, overlap/2, bars/2, shared/6, level/1]).

%% These are in the loop of the cells of a line of sight.
-compile({inline, [sum/6, stops/3, haze/1]}).

-export_type([grid/0, cell/0, shape/0, terrain/0, span/0, slope/0]).

%% The cells of a grid: the terrains, and the terrain of each cell.
-record(land, {
    %% The number of the bits of a cell in cells: 0, 1, 2, 4, 8, 16 or
    %% 32, the smallest of these that can keep the number of each
    %% terrain.
    width :: 0 | 1 | 2 | 4 | 8 | 16 | 32,
    %% The number of the terrain of each cell, row after row, with
    %% zeros to the end of the last byte.
    cells :: binary(),
    %% One byte for each cell, row after row: the clearance of the walk
    %% in the 4 high bits, and the clearance of the sight in the 4 low
    %% bits (clearances/4).
    near :: binary(),
    %% The terrains, in the order of the terms. The terrain with the
    %% number N is the element N + 1: {Blocked, Cost, Speed, Traction,
    %% Opacity, Data, Bottom, Top}. Each terrain has a cell.
    terrains :: tuple(),
    %% The number of the cells of each terrain.
    counts :: tuple(),
    %% The number of the open cells.
    open :: non_neg_integer(),
    %% For each terrain, what one cell removes from the sight: stop for
    %% the opacity 1, or the number -ln(1 - Opacity).
    depths :: tuple(),
    %% For each terrain, {Speed, Traction}, or none when each of them
    %% is {1.0, 1.0}.
    grounds :: tuple() | none,
    %% For each terrain, its heights {Bottom, Top}, or none when each
    %% blocked terrain goes from the ground to the sky.
    spans :: tuple() | none,
    %% For each terrain, what one cell removes from a line of sight
    %% that has heights: the term of depths, or {Depth, Bottom, Top}
    %% for a terrain with heights. none when each terrain with an
    %% opacity goes from the ground to the sky.
    veils :: tuple() | none
}).

-record(boids_grid, {
    cell_size :: float(),
    origin :: {float(), float()},
    cols :: pos_integer(),
    rows :: pos_integer(),
    land :: #land{} | undefined,
    %% The heights of the thing that asks (hit/5), or none. A grid that
    %% a function gives has none.
    span = none :: none | span()
}).

%% A grid of hexagons: the fields of a grid of squares, and the layout
%% of the hexagons. cell_size is the width of a hexagon, and origin the
%% corner of the rectangle around the hexagons.
-record(boids_hex, {
    cell_size :: float(),
    origin :: {float(), float()},
    cols :: pos_integer(),
    rows :: pos_integer(),
    land :: #land{} | undefined,
    span = none :: none | span(),
    shape :: {hex, pointy | flat, odd | even},
    %% The calculations of the hexagons (boids_hex).
    layout :: boids_hex:layout(),
    %% The size of the box in which the grid repeats, or none.
    period :: {float(), float()} | none
}).

-opaque grid() :: #boids_grid{} | #boids_hex{}.
-type cell() :: {integer(), integer()}.
-type vec() :: {number(), number()}.
-type shape() :: square | {hex, pointy | flat, odd | even}.
-type terrain() :: #{
    blocked => boolean(),
    opacity => number(),
    speed => number(),
    traction => number(),
    cost => number() | infinity,
    data => term(),
    bottom => number(),
    top => number() | infinity
}.
%% The heights of a thing: from its bottom to its top.
-type span() :: {Bottom :: number(), Top :: number() | infinity}.
%% The heights of a line of sight, at its start and at its end.
-type slope() :: {number(), number()}.

%% The two records of a grid start with the same fields: these read
%% them from the two.
-define(COLS(Grid), element(#boids_grid.cols, Grid)).
-define(ROWS(Grid), element(#boids_grid.rows, Grid)).
-define(LAND(Grid), element(#boids_grid.land, Grid)).
-define(SPAN(Grid), element(#boids_grid.span, Grid)).

%% The terrain of an open cell with the cost 1, and of a wall.
-define(OPEN, {false, 1.0, 1.0, 1.0, 0.0, undefined, 0.0, infinity}).
-define(WALL, {true, infinity, 1.0, 1.0, 1.0, undefined, 0.0, infinity}).
-define(KEYS, [blocked, opacity, speed, traction, cost, data, bottom, top]).

-define(OPTIONS, [size, cell_size, origin, blocked, costs, terrains, shape]).

%% The part of a cell between a contact with a blocked cell and the
%% edge of that cell: the boid stays out of the blocked cell.
-define(GAP, 1.0e-6).

%% The largest clearance: a cell with no blocked cell (or no cell with
%% an opacity) in 14 steps has this number.
-define(FAR, 15).

%% The least clearance of the sight from which a line goes many cells
%% in one step (depth/5).
-define(LEAP, 3).

-define(HALF_SQRT3, 0.8660254037844386).

-doc """
Make a grid from its options (a map, or a list of `{Key, Value}`):

| Option | Default | Description |
|---|---|---|
| `size` | (necessary) | `{Columns, Rows}`: the number of cells. |
| `cell_size` | `1.0` | The side of a cell. For hexagons, the width of a hexagon: the distance between the centers of two neighbors. |
| `origin` | `{0.0, 0.0}` | The corner of the cell `{0, 0}`. For hexagons, the corner of the rectangle around all the hexagons (`bounds/1`). |
| `blocked` | `[]` | The cells that are walls: a list of cells, or a function `fun(Center) -> boolean()`. The library calls the function one time for each cell, with the center of the cell. |
| `costs` | `[]` | `[{Cell, Cost}]` or a map: open cells with a cost. |
| `terrains` | `[]` | `[{Terrain, Cells}]`: the cells of each terrain (see "The terrains"). `Cells` is a list of cells, or a function as for `blocked`. |
| `shape` | `square` | The form of the cells: `square`, or `{hex, Orientation, Offset}` for hexagons, with `pointy` or `flat` and `odd` or `even` (see "A grid of hexagons"). |

A cell in more than one option gets its terrain from the last of
`blocked`, `costs` and `terrains`, and from the last terrain of
`terrains` that has it. The other cells are open, with the cost 1. A
bad option gives the error `{bad_option, {Key, Value}}`.
""".
-spec new(map() | [{atom(), term()}]) -> grid().
new(Opts0) ->
    Opts = boids_boid:to_map(Opts0),
    [error({bad_option, {Key, Value}}) || Key := Value <- Opts, not lists:member(Key, ?OPTIONS)],
    {Cols, Rows} = size_option(maps:get(size, Opts, undefined)),
    Grid = make(Opts, Cols, Rows),
    Blocked = cells_option(Grid, blocked, maps:get(blocked, Opts, [])),
    Costs = cost_list(maps:get(costs, Opts, [])),
    [
        error({bad_option, {costs, Cost}})
     || Cost = {Cell, Value} <- Costs, not (inside(Grid, Cell) andalso is_cost(Value))
    ],
    Groups =
        [{?WALL, Blocked}] ++
            [{kind(#{cost => Cost}), [Cell]} || {Cell, Cost} <- Costs] ++
            terrains_option(Grid, maps:get(terrains, Opts, [])),
    %% The last group that has a cell gives its terrain. A list of
    %% cells is often in the order of the rows, and such a list costs
    %% little to sort.
    Changes = lists:sort([
        {J * Cols + I, Id}
     || {Id, {_Kind, Cells}} <- lists:enumerate(Groups), {I, J} <- Cells
    ]),
    Kinds = list_to_tuple([?OPEN | [Kind || {Kind, _Cells} <- Groups]]),
    assemble(Grid, Kinds, last(Changes)).

%% The last of the entries of each place.
last([{Ix, _}, Next = {Ix, _} | Rest]) -> last([Next | Rest]);
last([Change | Rest]) -> [Change | last(Rest)];
last([]) -> [].

size_option({Cols, Rows}) when is_integer(Cols), Cols > 0, is_integer(Rows), Rows > 0 -> {Cols, Rows};
size_option(Size) -> error({bad_option, {size, Size}}).

%% The cells of an option: a list, or the cells whose center a function
%% tells is in. Thus a shape that is not made of cells (a circle, a
%% picture) becomes a grid one time, and not at each step of a boid.
cells_option(Grid, Key, Cells) when is_list(Cells) ->
    [error({bad_option, {Key, Cell}}) || Cell <- Cells, not inside(Grid, Cell)],
    Cells;
cells_option(Grid, _Key, In) when is_function(In, 1) ->
    [
        {I, J}
     || J <- lists:seq(0, ?ROWS(Grid) - 1), I <- lists:seq(0, ?COLS(Grid) - 1), In(center(Grid, {I, J})) =:= true
    ];
cells_option(_Grid, Key, Cells) ->
    error({bad_option, {Key, Cells}}).

cost_list(Costs) when is_map(Costs) -> maps:to_list(Costs);
cost_list(Costs) when is_list(Costs) ->
    [error({bad_option, {costs, Cost}}) || Cost <- Costs, not is_tuple(Cost) orelse tuple_size(Cost) =/= 2],
    Costs;
cost_list(Costs) ->
    error({bad_option, {costs, Costs}}).

%% The option terrains of new/1: the kind and the cells of each entry.
terrains_option(Grid, Terrains) when is_list(Terrains) ->
    [
        case Entry of
            {Terrain, Cells} -> {option_kind(Terrain, Entry), cells_option(Grid, terrains, Cells)};
            _ -> error({bad_option, {terrains, Entry}})
        end
     || Entry <- Terrains
    ];
terrains_option(_Grid, Terrains) ->
    error({bad_option, {terrains, Terrains}}).

option_kind(Terrain, Entry) ->
    try
        kind(Terrain)
    catch
        error:_ -> error({bad_option, {terrains, Entry}})
    end.

-doc """
Make a grid from rows of text: a string or a binary for each row, all
of the same length. The first row is the row `J = 0`.

- A character of the option `terrains` is a cell of that terrain.
- `#` is a wall: a blocked cell that hides.
- `.` and a space are an open cell with the cost 1.
- A digit from `1` to `9` is an open cell with that cost.

The options are `cell_size`, `origin` and `shape` (see `new/1`), and
`terrains`: a map from a character to its terrain (see "The terrains").
For hexagons too, the character `I` of the row `J` is the cell `{I,
J}`.
""".
-spec from_rows([string() | binary()], map() | [{atom(), term()}]) -> grid().
from_rows(Rows0, Opts0) ->
    Opts = boids_boid:to_map(Opts0),
    [
        error({bad_option, {Key, Value}})
     || Key := Value <- Opts, not lists:member(Key, [cell_size, origin, shape, terrains])
    ],
    is_list(Rows0) andalso Rows0 =/= [] orelse error({bad_option, {rows, Rows0}}),
    Rows = [row(Row) || Row <- Rows0],
    Cols = length(hd(Rows)),
    [error({bad_option, {rows, Row}}) || Row <- Rows, length(Row) =/= Cols orelse Cols =:= 0],
    Legend = legend(maps:get(terrains, Opts, #{})),
    {Kinds, Changes} = number(lists:append(Rows), fun(Char) -> char(Char, Legend) end),
    assemble(make(Opts, Cols, length(Rows)), Kinds, Changes).

row(Row) when is_binary(Row) -> unicode:characters_to_list(Row);
row(Row) when is_list(Row) -> Row;
row(Row) -> error({bad_option, {rows, Row}}).

%% The option terrains of from_rows/2: the kind of each character.
legend(Terrains) when is_map(Terrains); is_list(Terrains) ->
    try
        #{Char => kind(Terrain) || Char := Terrain <- boids_boid:to_map(Terrains), is_integer(Char) orelse error(badarg)}
    catch
        error:_ -> error({bad_option, {terrains, Terrains}})
    end;
legend(Terrains) ->
    error({bad_option, {terrains, Terrains}}).

char(Char, Legend) when is_map_key(Char, Legend) -> map_get(Char, Legend);
char($#, _Legend) -> ?WALL;
char($., _Legend) -> ?OPEN;
char($\s, _Legend) -> ?OPEN;
char(Digit, _Legend) when Digit >= $1, Digit =< $9 -> kind(#{cost => Digit - $0});
char(Char, _Legend) -> error({bad_option, {rows, [Char]}}).

%% The kinds of a list of keys, one key for each cell, for assemble/3:
%% {Kinds, Changes}. Equal keys get one number (from 1), and Kind gives
%% the kind of a key. The first kind is open land, with the number 0:
%% its cells are not in Changes.
number(Keys, Kind) ->
    Land = ?OPEN,
    {_, Kinds, _, Ids} = lists:foldl(
        fun(Key, {Known, Kinds, Next, Ids}) ->
            case Known of
                #{Key := Id} ->
                    {Known, Kinds, Next, [Id | Ids]};
                _ ->
                    case Kind(Key) of
                        Open when Open =:= Land -> {Known#{Key => 0}, Kinds, Next, [0 | Ids]};
                        Other -> {Known#{Key => Next}, [Other | Kinds], Next + 1, [Next | Ids]}
                    end
            end
        end,
        {#{}, [Land], 1, []},
        Keys
    ),
    {list_to_tuple(lists:reverse(Kinds)), [Change || Change = {_Ix, Id} <- lists:enumerate(0, lists:reverse(Ids)), Id =/= 0]}.

%% A grid with no cells yet.
make(Opts, Cols, Rows) ->
    Side = maps:get(cell_size, Opts, 1.0),
    boids_vec:is_size(Side) andalso Side > 0 orelse error({bad_option, {cell_size, Side}}),
    {Ox, Oy} = origin_option(maps:get(origin, Opts, {0.0, 0.0})),
    Origin = {float(Ox), float(Oy)},
    case maps:get(shape, Opts, square) of
        square ->
            #boids_grid{cell_size = float(Side), origin = Origin, cols = Cols, rows = Rows};
        Shape = {hex, Orientation, Offset} when
            (Orientation =:= pointy orelse Orientation =:= flat), (Offset =:= odd orelse Offset =:= even)
        ->
            Layout = boids_hex:layout(Orientation, Offset, float(Side), Origin),
            #boids_hex{
                cell_size = float(Side),
                origin = Origin,
                cols = Cols,
                rows = Rows,
                shape = Shape,
                layout = Layout,
                period = boids_hex:period(Layout, Cols, Rows)
            };
        Shape ->
            error({bad_option, {shape, Shape}})
    end.

origin_option({Ox, Oy}) when is_number(Ox), is_number(Oy) -> {Ox, Oy};
origin_option(Origin) -> error({bad_option, {origin, Origin}}).

-doc "True for a grid of this module: of squares or of hexagons.".
-spec is_grid(term()) -> boolean().
is_grid(#boids_grid{land = #land{}}) -> true;
is_grid(#boids_hex{land = #land{}}) -> true;
is_grid(_Term) -> false.

-doc """
The form of the cells: `square`, or `{hex, Orientation, Offset}` for
hexagons (see "A grid of hexagons").
""".
-spec shape(grid()) -> shape().
shape(#boids_grid{}) -> square;
shape(#boids_hex{shape = Shape}) -> Shape.

-doc "The number of cells: `{Columns, Rows}`.".
-spec size(grid()) -> {pos_integer(), pos_integer()}.
size(Grid) -> {?COLS(Grid), ?ROWS(Grid)}.

-doc "The side of a cell. For hexagons, the width of a hexagon.".
-spec cell_size(grid()) -> float().
cell_size(#boids_grid{cell_size = Side}) -> Side;
cell_size(#boids_hex{cell_size = Width}) -> Width.

-doc "The corner of the cell `{0, 0}`. For hexagons, the corner of `bounds/1`.".
-spec origin(grid()) -> {float(), float()}.
origin(#boids_grid{origin = Origin}) -> Origin;
origin(#boids_hex{origin = Origin}) -> Origin.

-doc "The box of the grid: `{Min, Max}`. For hexagons, the rectangle around all the hexagons.".
-spec bounds(grid()) -> {vec(), vec()}.
bounds(#boids_grid{cell_size = Side, origin = {Ox, Oy}, cols = Cols, rows = Rows}) ->
    {{Ox, Oy}, {Ox + Cols * Side, Oy + Rows * Side}};
bounds(#boids_hex{layout = Layout, cols = Cols, rows = Rows}) ->
    boids_hex:bounds(Layout, Cols, Rows).

-doc """
The cell of a position. The cell can be outside the grid. For
hexagons, the hexagon that has the position.
""".
-spec cell(grid(), vec()) -> cell().
cell(#boids_grid{cell_size = Side, origin = {Ox, Oy}}, {X, Y}) ->
    {floor((X - Ox) / Side), floor((Y - Oy) / Side)};
cell(#boids_hex{layout = Layout}, Pos) ->
    boids_hex:cell(Layout, Pos).

-doc "The center of a cell.".
-spec center(grid(), cell()) -> vec().
center(#boids_grid{cell_size = Side, origin = {Ox, Oy}}, {I, J}) ->
    {Ox + (I + 0.5) * Side, Oy + (J + 0.5) * Side};
center(#boids_hex{layout = Layout}, Cell) ->
    boids_hex:center(Layout, Cell).

-doc """
The cost of a cell for a way: a number, or `infinity` for a blocked
cell and a cell outside the grid. See the key `cost` of a terrain.
""".
-spec cost(grid(), cell()) -> float() | infinity.
cost(Grid, Cell) ->
    case at(Grid, Cell) of
        outside -> infinity;
        Ix -> element(2, kind_at(?LAND(Grid), Ix))
    end.

-doc """
The costs of all the cells, row after row: a binary with a float of 64
bits for each cell. A blocked cell has the value -1.0. The function
makes the binary at each call: the grid does not keep it.
""".
-spec costs(grid()) -> binary().
costs(Grid) ->
    Land = ?LAND(Grid),
    Costs = list_to_tuple([
        case Kind of
            {true, _, _, _, _, _, _, _} -> -1.0;
            {false, Cost, _, _, _, _, _, _} -> Cost
        end
     || Kind <- tuple_to_list(Land#land.terrains)
    ]),
    <<<<(element(Index + 1, Costs)):64/float>> || Index <- indexes(Land, 0, ?COLS(Grid) * ?ROWS(Grid))>>.

-doc "True for a blocked cell, and for a cell outside the grid.".
-spec blocked(grid(), cell()) -> boolean().
blocked(Grid, Cell) -> room(Grid, Cell, none) =:= 0.

-doc "True when a boid with this grid can be at the position `Pos`.".
-spec walkable(grid(), vec()) -> boolean().
walkable(Grid, Pos) -> room(Grid, cell(Grid, Pos), none) =/= 0.

-doc """
As `walkable/2`, for a thing with the heights `Span` (`{Bottom, Top}`):
a blocked cell stops the thing only when the heights of its terrain and
the heights of the thing overlap (see "The heights"). A place outside
the grid stops each thing.
""".
-spec walkable(grid(), vec(), span()) -> boolean().
walkable(Grid, Pos, Span) -> walkable(aim(Grid, Span), Pos).

-doc """
The terrain of a cell: a map with all the keys of a terrain (see "The
terrains"). A cell outside the grid is a wall.
""".
-spec terrain(grid(), cell()) -> terrain().
terrain(Grid, Cell) ->
    case at(Grid, Cell) of
        outside -> described(?WALL);
        Ix -> described(kind_at(?LAND(Grid), Ix))
    end.

-doc """
Check a terrain, and give it with all its keys: a key that the terrain
does not have gets its default (see "The terrains"). A bad terrain
gives the error `badarg`.

```erlang
#{blocked := true, opacity := 1.0, cost := infinity} = boids_grid:terrain(#{blocked => true}),
#{blocked := false, speed := 0.5, cost := 2.0} = boids_grid:terrain(#{speed => 0.5}).
```
""".
-spec terrain(terrain() | [{atom(), term()}]) -> terrain().
terrain(Terrain) ->
    try kind(Terrain) of
        Kind -> described(Kind)
    catch
        error:_ -> error(badarg)
    end.

-doc """
The terrains of a grid, each with the number of its cells: `[{Terrain,
Count}]`, in the order of the grid. Each terrain has a cell.
""".
-spec terrains(grid()) -> [{terrain(), pos_integer()}].
terrains(Grid) ->
    #land{terrains = Terrains, counts = Counts} = ?LAND(Grid),
    lists:zip([described(Kind) || Kind <- tuple_to_list(Terrains)], tuple_to_list(Counts)).

%% The terrain of a kind, as a map.
described({Blocked, Cost, Speed, Traction, Opacity, Data, Bottom, Top}) ->
    #{
        blocked => Blocked,
        opacity => Opacity,
        speed => Speed,
        traction => Traction,
        cost => Cost,
        data => Data,
        bottom => Bottom,
        top => Top
    }.

-doc """
The speed and the traction of the ground at a position: `{Speed,
Traction}`, the keys `speed` and `traction` of the terrain of its cell.
A blocked cell and a place outside the grid give `{1.0, 1.0}`.

A grid in which no terrain has a speed or a traction other than 1
answers with no read of a cell.
""".
-spec ground(grid(), vec()) -> {float(), float()}.
ground(Grid, Pos) ->
    case ?LAND(Grid) of
        #land{grounds = none} ->
            {1.0, 1.0};
        Land = #land{grounds = Grounds} ->
            case at(Grid, cell(Grid, Pos)) of
                outside -> {1.0, 1.0};
                Ix -> element(index(Land, Ix) + 1, Grounds)
            end
    end.

-doc """
Give a terrain to cells (see "The terrains"). The result is a new
grid. The cells get all the properties of the terrain: nothing stays
of the terrain that they had. A cell outside the grid, or a bad
terrain, gives the error `badarg`.

The time is that of a copy of the numbers of the cells, and of the
clearances in the 14 cells around the cells that change: see "How a
grid keeps its cells". Cells that have the terrain already cost only
their read, and a call that changes no cell gives the same grid.
""".
-spec set_terrain(grid(), [cell()], terrain() | [{atom(), term()}]) -> grid().
set_terrain(Grid, Cells, Terrain) ->
    Kind =
        try
            kind(Terrain)
        catch
            error:_ -> error(badarg)
        end,
    is_list(Cells) andalso lists:all(fun(Cell) -> inside(Grid, Cell) end, Cells) orelse error(badarg),
    Cols = ?COLS(Grid),
    write(Grid, Kind, lists:usort([J * Cols + I || {I, J} <- Cells])).

-doc """
Change cells: each one becomes an open cell with the cost `Cost` (a
number more than 0), or a wall (`blocked`). The result is a new grid.
A cell outside the grid, or a bad cost, gives the error `badarg`.

This is `set_terrain/3` with the terrain `#{cost => Cost}`, or
`#{blocked => true}`: a door that closes, and opens. For a door of
another terrain (glass, mud), use `set_terrain/3`.
""".
-spec set_cost(grid(), [cell()], number() | blocked) -> grid().
set_cost(Grid, Cells, blocked) -> set_terrain(Grid, Cells, #{blocked => true});
set_cost(Grid, Cells, Cost) -> set_terrain(Grid, Cells, #{cost => Cost}).

is_cost(Cost) -> boids_vec:is_size(Cost) andalso Cost > 0.

inside(Grid, Cell) -> at(Grid, Cell) =/= outside.

%% The place of a cell in the binaries of a grid, or outside.
at(Grid, {I, J}) when is_integer(I), is_integer(J), I >= 0, J >= 0 ->
    Cols = ?COLS(Grid),
    case I < Cols andalso J < ?ROWS(Grid) of
        true -> J * Cols + I;
        false -> outside
    end;
at(_Grid, _Cell) ->
    outside.

%% --- The terrains ----------------------------------------------------

%% The kind of a terrain: {Blocked, Cost, Speed, Traction, Opacity,
%% Data, Bottom, Top}, with floats. Two terrains with the same effect
%% have the same kind: a blocked terrain has no cost, no speed and no
%% traction, and a terrain that stops nothing and dims nothing has no
%% heights. A bad terrain is an error.
kind(Terrain0) ->
    Terrain = boids_boid:to_map(Terrain0),
    [] = maps:keys(Terrain) -- ?KEYS,
    Blocked = maps:get(blocked, Terrain, false),
    true = is_boolean(Blocked),
    Speed = maps:get(speed, Terrain, 1.0),
    Cost = maps:get(cost, Terrain, 1 / Speed),
    Traction = maps:get(traction, Terrain, 1.0),
    Opacity = maps:get(opacity, Terrain, opacity(Blocked)),
    %% The terrain of a blocked cell has the cost infinity (terrain/2):
    %% it is a good terrain to give.
    true = is_cost(Cost) orelse {Blocked, Cost} =:= {true, infinity},
    true = is_cost(Speed) andalso boids_vec:is_size(Traction),
    true = is_number(Opacity) andalso Opacity >= 0 andalso Opacity =< 1,
    Data = maps:get(data, Terrain, undefined),
    Bottom = maps:get(bottom, Terrain, 0.0),
    Top = maps:get(top, Terrain, infinity),
    true = boids_vec:is_size(Bottom),
    true = Top =:= infinity orelse boids_vec:is_size(Top) andalso Top >= Bottom,
    case {Blocked, Opacity > 0} of
        %% The sum with 0.0 makes 0.0 of the float -0.0.
        {true, _} -> {true, infinity, 1.0, 1.0, Opacity + 0.0, Data, Bottom + 0.0, height(Top)};
        {false, true} -> {false, float(Cost), float(Speed), Traction + 0.0, Opacity + 0.0, Data, Bottom + 0.0, height(Top)};
        {false, false} -> {false, float(Cost), float(Speed), Traction + 0.0, 0.0, Data, 0.0, infinity}
    end.

height(infinity) -> infinity;
height(Top) -> Top + 0.0.

opacity(true) -> 1.0;
opacity(false) -> 0.0.

%% The values of a land that come from its terrains.
derive(Land = #land{terrains = Terrains}) ->
    Kinds = tuple_to_list(Terrains),
    Grounds = [{Speed, Traction} || {_, _, Speed, Traction, _, _, _, _} <- Kinds],
    Depths = [depth(Opacity) || {_, _, _, _, Opacity, _, _, _} <- Kinds],
    Spans = [{Bottom, Top} || {_, _, _, _, _, _, Bottom, Top} <- Kinds],
    Land#land{
        depths = list_to_tuple(Depths),
        grounds =
            case lists:all(fun(Ground) -> Ground =:= {1.0, 1.0} end, Grounds) of
                true -> none;
                false -> list_to_tuple(Grounds)
            end,
        spans =
            case [Span || {{true, _, _, _, _, _, _, _}, Span} <- lists:zip(Kinds, Spans), Span =/= {+0.0, infinity}] of
                [] -> none;
                _ -> list_to_tuple(Spans)
            end,
        %% A terrain with no opacity has no heights (kind/1).
        veils =
            case lists:all(fun(Span) -> Span =:= {+0.0, infinity} end, Spans) of
                true -> none;
                false -> list_to_tuple([veil(Depth, Span) || {Depth, Span} <- lists:zip(Depths, Spans)])
            end
    }.

veil(Depth, {+0.0, infinity}) -> Depth;
veil(Depth, {Bottom, Top}) -> {Depth, Bottom, Top}.

%% What one cell with an opacity removes from the sight: a line of the
%% length L in the cell keeps exp(-Depth * L) = (1 - Opacity) ^ L.
depth(1.0) -> stop;
depth(+0.0) -> 0.0;
depth(Opacity) -> -math:log(1 - Opacity).

%% The number of the bits for the number of a terrain.
width(1) -> 0;
width(2) -> 1;
width(Count) when Count =< 4 -> 2;
width(Count) when Count =< 16 -> 4;
width(Count) when Count =< 256 -> 8;
width(Count) when Count =< 65536 -> 16;
width(_Count) -> 32.

%% The number of the terrain of the cell at the place Ix.
index(#land{width = 0}, _Ix) ->
    0;
index(#land{width = 1, cells = Cells}, Ix) ->
    (binary:at(Cells, Ix bsr 3) bsr (7 - (Ix band 7))) band 1;
index(#land{width = 2, cells = Cells}, Ix) ->
    (binary:at(Cells, Ix bsr 2) bsr (6 - ((Ix band 3) bsl 1))) band 3;
index(#land{width = 4, cells = Cells}, Ix) ->
    (binary:at(Cells, Ix bsr 1) bsr (4 - ((Ix band 1) bsl 2))) band 15;
index(#land{width = 8, cells = Cells}, Ix) ->
    binary:at(Cells, Ix);
index(#land{width = Width, cells = Cells}, Ix) ->
    Skip = Ix * Width,
    <<_:Skip/bits, Index:Width, _/bits>> = Cells,
    Index.

%% The numbers of the terrains of Count cells from the place Start.
indexes(#land{width = 0}, _Start, Count) ->
    lists:duplicate(Count, 0);
indexes(#land{width = 8, cells = Cells}, Start, Count) ->
    binary_to_list(Cells, Start + 1, Start + Count);
indexes(#land{width = Width, cells = Cells}, Start, Count) ->
    Skip = Start * Width,
    Size = Count * Width,
    <<_:Skip/bits, Part:Size/bits, _/bits>> = Cells,
    [Index || <<Index:Width>> <= Part].

kind_at(Land = #land{terrains = Terrains}, Ix) ->
    element(index(Land, Ix) + 1, Terrains).

%% The numbers of cells as a binary, with zeros to the end of the last
%% byte: binary:at/2 reads only a binary of bytes.
pack(Ids, Width) ->
    padded(<<<<Id:Width>> || Id <- Ids>>).

padded(Bits) ->
    Pad = (8 - bit_size(Bits) rem 8) rem 8,
    <<Bits/bits, 0:Pad>>.

%% Make the cells of a grid. Kinds is a tuple of kinds: the first kind
%% is open land, for all the cells that are not in Changes. Changes has
%% {Ix, Id} for the other cells, in the order of the places Ix: Id is
%% the place in Kinds of the kind of the cell (from 0). Kinds that are
%% equal become one terrain, and a kind with no cell is not a terrain.
%% The terrains are in the order of the terms: thus two grids with the
%% same cells are equal. The work is for the cells of Changes, not for
%% all the cells: a large grid with few walls costs little.
assemble(Grid, Kinds, Changes) ->
    Cols = ?COLS(Grid),
    Count = Cols * ?ROWS(Grid),
    Counter = counters:new(tuple_size(Kinds), []),
    lists:foreach(fun({_Ix, Id}) -> counters:add(Counter, Id + 1, 1) end, Changes),
    counters:add(Counter, 1, Count - length(Changes)),
    Totals = lists:foldl(
        fun(Place, Acc) ->
            case counters:get(Counter, Place) of
                0 -> Acc;
                Cells -> maps:update_with(element(Place, Kinds), fun(Sum) -> Sum + Cells end, Cells, Acc)
            end
        end,
        #{},
        lists:seq(1, tuple_size(Kinds))
    ),
    {Land, Places} = land(Totals),
    Numbers = list_to_tuple([maps:get(Kind, Places, 0) || Kind <- tuple_to_list(Kinds)]),
    Full = Land#land{cells = fill(Changes, Numbers, Land#land.width, Count)},
    Flags = list_to_tuple([seeds(Kind) =/= {false, false} || Kind <- tuple_to_list(Kinds)]),
    Runs = runs([Ix || {Ix, Id} <- Changes, element(Id + 1, Flags)], Cols),
    setelement(#boids_grid.land, Grid, Full#land{near = clearances(Grid, Full, clear(Grid), Runs)}).

%% The binary of the cells: the number of the first kind for all the
%% cells, and the number of its kind for each cell of Changes. The
%% cells that follow each other with the same kind make one part of
%% the binary.
fill(_Changes, _Numbers, 0, _Count) ->
    <<>>;
fill(Changes, Numbers, Width, Count) ->
    Ground = element(1, Numbers),
    {Parts, End} = lists:foldl(
        fun({Ix, Length, Id}, {Acc, From}) ->
            {[same(element(Id + 1, Numbers), Length, Width), same(Ground, Ix - From, Width) | Acc], Ix + Length}
        end,
        {[], 0},
        spans(Changes)
    ),
    padded(list_to_bitstring(lists:reverse([same(Ground, Count - End, Width) | Parts]))).

%% The cells of Changes that follow each other with the same kind:
%% {Ix, Length, Id}.
spans([]) -> [];
spans([{Ix, Id} | Changes]) -> spans(Changes, Ix, 1, Id).

spans([{Ix, Id} | Changes], First, Length, Id) when Ix =:= First + Length ->
    spans(Changes, First, Length + 1, Id);
spans(Changes, First, Length, Id) ->
    [{First, Length, Id} | spans(Changes)].

%% The bits of Length cells with the same number: the number again and
%% again, as one integer.
same(0, Length, Width) ->
    <<0:(Length * Width)>>;
same(Number, Length, Width) ->
    Size = Length * Width,
    <<(Number * (((1 bsl Size) - 1) div ((1 bsl Width) - 1))):Size>>.

%% The cells at the places Ixs (in their order) as the runs of such
%% cells in each row: {J, I0, I1}.
runs([], _Cols) -> [];
runs([Ix | Ixs], Cols) -> runs(Ixs, Cols, Ix, Ix).

runs([Next | Ixs], Cols, First, Last) when Next =:= Last + 1, Next rem Cols =/= 0 ->
    runs(Ixs, Cols, First, Next);
runs(Ixs, Cols, First, Last) ->
    [{First div Cols, First rem Cols, Last rem Cols} | runs(Ixs, Cols)].

%% A land with no cells yet from the number of the cells of each kind,
%% and the number of each kind in it.
land(Totals) ->
    Terrains = lists:sort(maps:keys(Totals)),
    Land = derive(#land{
        width = width(length(Terrains)),
        cells = <<>>,
        near = <<>>,
        terrains = list_to_tuple(Terrains),
        counts = list_to_tuple([map_get(Kind, Totals) || Kind <- Terrains]),
        open = open(Totals),
        depths = {},
        grounds = none,
        spans = none,
        veils = none
    }),
    {Land, maps:from_list(lists:zip(Terrains, lists:seq(0, length(Terrains) - 1)))}.

%% Give the kind Kind to the cells at the places Ixs (in their order,
%% each one time).
write(Grid, Kind, Ixs) ->
    Land = #land{terrains = Terrains, counts = Counts, near = Near} = ?LAND(Grid),
    Own = number_of(Kind, Terrains, 1),
    case [{Ix, Index} || Ix <- Ixs, Index <- [index(Land, Ix)], Index =/= Own] of
        [] ->
            Grid;
        Moved ->
            %% The number of the cells that go out of each terrain.
            Out = lists:foldl(fun({_Ix, Index}, Acc) -> Acc#{Index => maps:get(Index, Acc, 0) + 1} end, #{}, Moved),
            Totals0 = #{
                Old => Count - maps:get(Index, Out, 0)
             || {Index, Old, Count} <- lists:zip3(
                    lists:seq(0, tuple_size(Terrains) - 1), tuple_to_list(Terrains), tuple_to_list(Counts)
                ),
                Count > maps:get(Index, Out, 0)
            },
            Totals = Totals0#{Kind => maps:get(Kind, Totals0, 0) + length(Moved)},
            Changed =
                case maps:size(Totals) =:= tuple_size(Terrains) andalso Own =/= none of
                    %% The grid keeps its terrains: only the cells that
                    %% change get a new number.
                    true ->
                        Land#land{
                            cells = splice(Land, [Ix || {Ix, _Index} <- Moved], Own),
                            counts = list_to_tuple([map_get(Old, Totals) || Old <- tuple_to_list(Terrains)]),
                            open = open(Totals)
                        };
                    %% A terrain comes or goes: all the cells get new
                    %% numbers.
                    false ->
                        {New, Places} = land(Totals),
                        Numbers = list_to_tuple([maps:get(Old, Places, 0) || Old <- tuple_to_list(Terrains)]),
                        Count = ?COLS(Grid) * ?ROWS(Grid),
                        Others = New#land{cells = renumber(Land, Numbers, New#land.width, Count)},
                        Others#land{cells = splice(Others, [Ix || {Ix, _Index} <- Moved], map_get(Kind, Places))}
                end,
            %% The clearances change only around the cells that stop or
            %% dim in another way than before.
            Dirty = [Ix || {Ix, Index} <- Moved, seeds(element(Index + 1, Terrains)) =/= seeds(Kind)],
            Runs = runs(Dirty, ?COLS(Grid)),
            setelement(#boids_grid.land, Grid, Changed#land{near = clearances(Grid, Changed, Near, Runs)})
    end.

%% The number of the open cells.
open(Totals) ->
    lists:sum([Count || {false, _, _, _, _, _, _, _} := Count <- Totals]).

%% The number of a kind in the terrains of a grid, or none.
number_of(_Kind, Terrains, Place) when Place > tuple_size(Terrains) -> none;
number_of(Kind, Terrains, Place) when element(Place, Terrains) =:= Kind -> Place - 1;
number_of(Kind, Terrains, Place) -> number_of(Kind, Terrains, Place + 1).

%% The binary of the cells with the number Id at the places Ixs: one
%% new binary, from the parts of the old binary between these cells.
splice(#land{width = Width, cells = Cells}, Ixs, Id) ->
    New = <<Id:Width>>,
    {Parts, End} = lists:foldl(
        fun(Ix, {Acc, From}) ->
            Start = Ix * Width,
            Size = Start - From,
            <<_:From/bits, Part:Size/bits, _/bits>> = Cells,
            {[New, Part | Acc], Start + Width}
        end,
        {[], 0},
        Ixs
    ),
    <<_:End/bits, Rest/bits>> = Cells,
    list_to_bitstring(lists:reverse([Rest | Parts])).

%% The cells with the new numbers Numbers of the terrains, in the width
%% New. For the widths of a byte or less, a table gives the new bits of
%% each byte of the old cells: a byte has 8 cells of 1 bit.
renumber(#land{width = Width, cells = Cells}, Numbers, New, Count) when Width >= 1, Width =< 8, New >= 1, New =< 8 ->
    Bits = (8 div Width) * New,
    Table = list_to_tuple([
        begin
            <<Value:Bits>> = <<<<(renumbered(Index, Numbers)):New>> || <<Index:Width>> <= <<Byte>>>>,
            Value
        end
     || Byte <- lists:seq(0, 255)
    ]),
    Size = Count * New,
    <<Used:Size/bits, _/bits>> = <<<<(element(Byte + 1, Table)):Bits>> || <<Byte>> <= Cells>>,
    padded(Used);
renumber(Land, Numbers, New, Count) ->
    pack([element(Index + 1, Numbers) || Index <- indexes(Land, 0, Count)], New).

%% The bits of a byte that are the number of no terrain are after the
%% last cell.
renumbered(Index, Numbers) when Index < tuple_size(Numbers) -> element(Index + 1, Numbers);
renumbered(_Index, _Numbers) -> 0.

%% --- The clearances --------------------------------------------------

%% The clearance of a cell is the number of steps from it to the
%% nearest seed, to the limit ?FAR. For the walk, a seed is a blocked
%% cell. For the sight, a seed is a cell with an opacity. A cell outside
%% the grid is a seed for the two. A seed has the clearance 0. A step
%% goes to one of the 8 cells around a square, or of the 6 cells around
%% a hexagon. Thus, from a cell with the clearance N, each cell in N - 1
%% steps is in the grid and is not a seed.

%% True when the cells of a terrain stop the walk, and when they dim
%% the sight.
seeds({Blocked, _Cost, _Speed, _Traction, Opacity, _Data, _Bottom, _Top}) -> {Blocked, Opacity > 0}.

seed(true) -> 0;
seed(false) -> ?FAR.

%% The clearances of a grid with no seed: the binary near. Only the
%% cells outside the grid are seeds. A step changes the column by 1 or
%% less, and the row by 1 or less, and some steps go directly to each
%% side: the clearance is the number of columns or rows to the nearest
%% side, for squares and for hexagons.
clear(Grid) ->
    Cols = ?COLS(Grid),
    Rows = ?ROWS(Grid),
    Sides = [min(?FAR, min(I + 1, Cols - I)) || I <- lists:seq(0, Cols - 1)],
    Lines = #{Edge => <<<<(min(Edge, Side) * 17)>> || Side <- Sides>> || Edge <- lists:seq(1, ?FAR)},
    iolist_to_binary([map_get(min(?FAR, min(J + 1, Rows - J)), Lines) || J <- lists:seq(0, Rows - 1)]).

%% The clearances of a grid after a change of the seeds in the runs
%% Runs ({J, I0, I1}: the cells from I0 to I1 of the row J): the binary
%% near. Old is the binary before the change.
%%
%% The clearance of a cell can change only when a run is in ?FAR - 1
%% steps from it. The runs are in groups that are 2 * ?FAR lines or more
%% from each other: then the cells around the rectangle of a group are
%% at ?FAR steps or more from all the runs, and keep their clearances.
%% Thus the calculation is in a rectangle around each group, from the
%% clearances of the cells around it, and a door costs the same in a
%% small grid and in a large grid.
clearances(_Grid, _Land, Old, []) ->
    Old;
clearances(Grid, Land, Old, Runs) ->
    Kinds = [seeds(Kind) || Kind <- tuple_to_list(Land#land.terrains)],
    Tables = {list_to_tuple([seed(Blocked) || {Blocked, _Dim} <- Kinds]), list_to_tuple([seed(Dim) || {_Blocked, Dim} <- Kinds])},
    Windows = [
        window(Grid, Group)
     || Band <- apart(lists:keysort(1, Runs), 1, 1), Group <- apart(lists:keysort(2, Band), 2, 3)
    ],
    join(Old, ?COLS(Grid), lists:sort(lists:append([patches(Grid, Land, Old, Tables, Window) || Window <- Windows]))).

%% The runs in groups along the rows or along the columns. The runs are
%% in the order of their first line (the element Low of a run), and
%% High is the element of their last line.
apart([Run | Runs], Low, High) ->
    apart(Runs, Low, High, element(High, Run), [Run], []).

apart([], _Low, _High, _End, Group, Groups) ->
    [Group | Groups];
apart([Run | Runs], Low, High, End, Group, Groups) ->
    case element(Low, Run) - End < 2 * ?FAR of
        true -> apart(Runs, Low, High, max(End, element(High, Run)), [Run | Group], Groups);
        false -> apart(Runs, Low, High, element(High, Run), [Run], [Group | Groups])
    end.

%% The rectangle of the cells whose clearance can change with the cells
%% of some runs: the cells in ?FAR - 1 steps from them.
window(Grid, Runs) ->
    {Js, Firsts, Lasts} = lists:unzip3(Runs),
    {
        max(0, lists:min(Firsts) - ?FAR + 1),
        max(0, lists:min(Js) - ?FAR + 1),
        min(?COLS(Grid) - 1, lists:max(Lasts) + ?FAR - 1),
        min(?ROWS(Grid) - 1, lists:max(Js) + ?FAR - 1)
    }.

%% The new bytes of the rows of a rectangle: {J, I0, Bytes} for each
%% row. The cells of the rectangle start from 0 (a seed) or ?FAR, and
%% the cells around it have their clearance.
patches(Grid, Land, Old, {Walks, Sights}, Window = {I0, J0, I1, J1}) ->
    Cols = ?COLS(Grid),
    Rows = ?ROWS(Grid),
    Count = I1 - I0 + 1,
    Top = around(Old, Cols, Rows, J0 - 1, I0 - 1, Count + 2),
    Bottom = around(Old, Cols, Rows, J1 + 1, I0 - 1, Count + 2),
    Lines = [
        {around(Old, Cols, Rows, J, I0 - 1, 1), indexes(Land, J * Cols + I0, Count), around(Old, Cols, Rows, J, I1 + 1, 1)}
     || J <- lists:seq(J0, J1)
    ],
    Walk =
        [[Byte bsr 4 || Byte <- Top]] ++
            [[Left bsr 4 | [element(Index + 1, Walks) || Index <- Line]] ++ [Right bsr 4] || {[Left], Line, [Right]} <- Lines] ++
            [[Byte bsr 4 || Byte <- Bottom]],
    Walked = middle(chamfer(Grid, Walk, Window)),
    Bytes =
        case Walks =:= Sights of
            %% In a grid of walls and open cells, the two clearances
            %% are the same.
            true ->
                [binary_part(<<<<(Value * 17)>> || Value <- Line>>, 0, Count) || [_Left | Line] <- Walked];
            false ->
                Sight =
                    [[Byte band 15 || Byte <- Top]] ++
                        [
                            [Left band 15 | [element(Index + 1, Sights) || Index <- Line]] ++ [Right band 15]
                         || {[Left], Line, [Right]} <- Lines
                        ] ++
                        [[Byte band 15 || Byte <- Bottom]],
                Seen = middle(chamfer(Grid, Sight, Window)),
                [binary_part(list_to_binary(pairs(As, Bs)), 0, Count) || {[_ | As], [_ | Bs]} <- lists:zip(Walked, Seen)]
        end,
    [{J, I0, Row} || {J, Row} <- lists:zip(lists:seq(J0, J1), Bytes)].

%% The rows with no row around the rectangle.
middle(Lines) -> lists:droplast(tl(Lines)).

%% The bytes of two rows of clearances: the walk and the sight.
pairs([A | As], [B | Bs]) -> [(A bsl 4) bor B | pairs(As, Bs)];
pairs([], []) -> [].

%% The bytes of Count cells of the row J from the column I, and 0 for a
%% cell outside the grid: the first cell and the last cell can be
%% outside.
around(_Old, _Cols, Rows, J, _I, Count) when J < 0; J >= Rows ->
    lists:duplicate(Count, 0);
around(Old, Cols, _Rows, J, I, Count) ->
    From = max(I, 0),
    To = min(I + Count, Cols),
    lists:duplicate(From - I, 0) ++
        binary_to_list(binary_part(Old, J * Cols + From, To - From)) ++
        lists:duplicate(I + Count - To, 0).

%% The binary near with new bytes at some places: Patches has {J, I,
%% Bytes}, in their order.
join(Old, Cols, Patches) ->
    {Parts, End} = lists:foldl(
        fun({J, I, Bytes}, {Acc, From}) ->
            Start = J * Cols + I,
            {[Bytes, binary_part(Old, From, Start - From) | Acc], Start + byte_size(Bytes)}
        end,
        {[], 0},
        Patches
    ),
    iolist_to_binary(lists:reverse([binary_part(Old, End, byte_size(Old) - End) | Parts])).

%% The clearances of the rows of a rectangle. Lines has the rows of the
%% rectangle with one more cell on each side: a cell of the rectangle
%% has 0 (a seed) or ?FAR, and a cell around it has its clearance, which
%% does not change. This is a distance transform in two passes (a
%% chamfer): the first pass goes along the rows from the first row, and
%% gives each cell the least of its value and of 1 more than the cells
%% before it (the cell on its left, and the cells of the row before).
%% The second pass goes back from the last row, each row from its end.
%% A shortest way from a seed to a cell has steps in only two
%% directions, in each order: the steps of the first pass, then the
%% steps of the second pass. Thus two passes give the exact numbers.
%%
%% In a grid of hexagons, the same direction must be a step of the same
%% pass in all the rows. This is true for pointy hexagons along the
%% rows, and for flat hexagons along the columns: the calculation of a
%% flat grid is on its columns.
chamfer(Grid, Lines, {I0, J0, _I1, _J1}) ->
    case shape(Grid) of
        square -> passes(Lines, square, 0);
        {hex, pointy, Offset} -> passes(Lines, hex, shifted(J0 - 1, Offset));
        {hex, flat, Offset} -> transpose(passes(transpose(Lines), hex, shifted(I0 - 1, Offset)))
    end.

%% 1 for a row of hexagons in offset: half a hexagon farther along the
%% row.
shifted(Row, odd) -> Row band 1;
shifted(Row, even) -> (Row + 1) band 1.

%% The two passes. Shift is for the first row, which is around the
%% rectangle as the last row is.
passes(Lines, Shape, Shift) ->
    [Bottom | There] = lists:reverse(sweep(Lines, Shape, Shift)),
    back(Bottom, There, Shape, (Shift + length(Lines)) band 1, [Bottom]).

transpose([[] | _]) -> [];
transpose(Lines) -> [[Head || [Head | _] <- Lines] | transpose([Tail || [_ | Tail] <- Lines])].

%% The first pass.
sweep([Top | Lines], Shape, Shift) ->
    [Top | sweep(Top, Lines, Shape, 1 - Shift)].

sweep(_Before, [Bottom], _Shape, _Shift) ->
    [Bottom];
sweep(Before, [[Left | Line] | Lines], Shape, Shift) ->
    New = [Left | line(Before, Left, Line, side(Shape, Shift))],
    [New | sweep(New, Lines, Shape, 1 - Shift)].

%% The second pass: the rows from the last row, After is the row after
%% a row, and Acc has the rows that are complete.
back(_After, [Top], _Shape, _Shift, Acc) ->
    [Top | Acc];
back(After, [[Left | Line] | Lines], Shape, Shift, Acc) ->
    New = [Left | behind(After, Line, side(Shape, Shift))],
    back(New, Lines, Shape, 1 - Shift, [New | Acc]).

%% The cells of another row that are beside a cell: all the 3 for a
%% square. A hexagon has 2: the one before it and the one at its place
%% (low), or the one at its place and the one after it (high) for a row
%% in offset.
side(square, _Shift) -> all;
side(hex, 0) -> low;
side(hex, 1) -> high.

%% One row of the first pass. Left is the new value of the cell before,
%% and A, B and C are the cells of the row before: before the cell, at
%% its place, and after it. The last cell is around the rectangle.
line(_Before, _Left, Line = [_Right], _Side) ->
    Line;
line([A | Before = [B, C | _]], Left, [Value | Line], Side) ->
    New = least(Value, Left, A, B, C, Side),
    [New | line(Before, New, Line, Side)].

%% One row of the second pass, from its end: the new value of a cell
%% is from the new value of the cell after it, and from the cells A, B
%% and C of the row after.
behind(_After, Line = [_Right], _Side) ->
    Line;
behind([A | After = [B, C | _]], [Value | Line], Side) ->
    Rest = [Next | _] = behind(After, Line, Side),
    [least(Value, Next, A, B, C, Side) | Rest].

least(0, _Beside, _A, _B, _C, _Side) -> 0;
least(Value, Beside, A, B, C, all) -> min(Value, 1 + min(min(Beside, A), min(B, C)));
least(Value, Beside, A, B, _C, low) -> min(Value, 1 + min(Beside, min(A, B)));
least(Value, Beside, _A, B, C, high) -> min(Value, 1 + min(Beside, min(B, C))).

%% The clearance of the walk of a cell: 0 for a blocked cell, and for a
%% cell outside the grid. With a box, a cell outside the grid is the
%% cell at its place in the box: it has 1 when it is open, because the
%% cells around it in the box are not the cells around it in the grid.
%%
%% For a thing with heights (the span of the grid), a blocked cell has
%% 1 when the thing goes below its terrain, over it, or on it (bars/2).
room(Grid, Cell, Box) ->
    case at(Grid, Cell) of
        outside when Box =:= none ->
            0;
        outside ->
            min(1, room(Grid, place(Grid, Cell, Box), none));
        Ix ->
            Land = ?LAND(Grid),
            case binary:at(Land#land.near, Ix) bsr 4 of
                0 when ?SPAN(Grid) =/= none ->
                    case bars(element(index(Land, Ix) + 1, Land#land.spans), ?SPAN(Grid)) of
                        true -> 0;
                        false -> 1
                    end;
                Room ->
                    Room
            end
    end.

%% The grid for a thing with the heights Span. A grid in which each
%% blocked terrain goes from the ground to the sky does not change.
aim(Grid, Span = {Bottom, Top}) when
    is_number(Bottom), Bottom >= 0, Top =:= infinity orelse is_number(Top) andalso Top >= Bottom
->
    case (?LAND(Grid))#land.spans of
        none -> Grid;
        _ -> setelement(#boids_grid.span, Grid, Span)
    end.

-doc false.
%% True when no terrain of a grid has heights for the sight: a line
%% with heights (clarity/5) then has the clarity of a line with none.
-spec level(grid()) -> boolean().
level(Grid) -> (?LAND(Grid))#land.veils =:= none.

-doc false.
%% True when two things have a height in common: {Bottom, Top} for
%% each. A number is less than the atom infinity.
-spec overlap(span(), span()) -> boolean().
overlap({Bottom, Top}, {Low, High}) -> Bottom =< High andalso Low =< Top.

-doc false.
%% True when a thing with the heights {Low, High} stops a thing that
%% moves with the heights {Bottom, Top}: the two have a height in
%% common, and the thing that moves does not stand on the other. It
%% stands on the other when its bottom is at the top of the other, or
%% over it: a boid on a bridge, a boid on a low wall.
-spec bars(span(), span()) -> boolean().
bars({Low, High}, {Bottom, Top}) -> Bottom < High andalso Low =< Top.

-doc false.
%% The part of a line between its parts T0 and T1 that is in the
%% heights from Bottom to Top: the length of that part (as a part of
%% the line), or none. The line has the height H0 at its start (the
%% part 0), and the height H1 at its end (the part 1).
%%
%% The floats can put T1 a little before T0, for a line that only
%% touches a cell: the part is then the point T0.
-spec shared(number(), number(), number(), number() | infinity, number(), number()) -> number() | none.
shared(T0, T1, Bottom, Top, H0, H1) when T1 < T0 ->
    shared(T0, T0, Bottom, Top, H0, H1);
shared(T0, T1, Bottom, Top, H0, H1) when H0 == H1 ->
    case H0 >= Bottom andalso H0 =< Top of
        true -> T1 - T0;
        false -> none
    end;
shared(T0, T1, Bottom, Top, H0, H1) ->
    Rise = H1 - H0,
    Low = (Bottom - H0) / Rise,
    {In, Out} =
        case {Rise > 0, Top} of
            {true, infinity} -> {max(T0, Low), T1};
            {true, _} -> {max(T0, Low), min(T1, (Top - H0) / Rise)};
            {false, infinity} -> {T0, min(T1, Low)};
            {false, _} -> {max(T0, (Top - H0) / Rise), min(T1, Low)}
        end,
    case Out >= In of
        true -> Out - In;
        false -> none
    end.

%% What the sight meets in a cell: stop for a wall and for a cell
%% outside the grid, the depth of one cell (a float) for another cell
%% with an opacity, and the clearance of the sight (an integer, 1 or
%% more) for a clear cell. With a box, a clear cell outside the grid
%% has 1, as for room/3.
%%
%% View is flat for a line with no heights. For a line with heights
%% (its slope), a cell of a terrain with heights gives {Depth, Bottom,
%% Top}, where Depth is stop or a float: the line can go below the
%% terrain, or over it (sum/6).
glance(Grid, Cell, Box, View) ->
    case at(Grid, Cell) of
        outside when Box =:= none ->
            stop;
        outside ->
            case glance(Grid, place(Grid, Cell, Box), none, View) of
                Clear when is_integer(Clear) -> 1;
                Other -> Other
            end;
        Ix ->
            Land = ?LAND(Grid),
            case binary:at(Land#land.near, Ix) band 15 of
                0 when View =:= flat -> element(index(Land, Ix) + 1, Land#land.depths);
                0 -> element(index(Land, Ix) + 1, Land#land.veils);
                Clear -> Clear
            end
    end.

%% The distance from each point of a cell with the clearance Room in
%% which each cell is in Room - 1 steps from that cell. A number that
%% is not more than 0 is no distance.
%%
%% A square: a point at less than Room - 1 sides from a point of the
%% cell is in such a cell. The distance is a little less, for the
%% errors of the floats.
%%
%% A hexagon of the width W: a point of a hexagon is at W / sqrt(3) or
%% less from its center, and the centers of two hexagons at N steps are
%% at N * W * sqrt(3) / 2 or more. Thus a point at less than
%% W * (Room * sqrt(3) / 2 - 2 / sqrt(3)) from a point of the cell is
%% in a hexagon at less than Room steps. 2 / sqrt(3) is 1.1547.
free(#boids_grid{cell_size = Side}, Room) -> (Room - 1 - ?GAP) * Side;
free(#boids_hex{cell_size = Width}, Room) -> (Room * ?HALF_SQRT3 - 1.155) * Width.

-doc """
A distance around the position `Pos` in which nothing stops the walk
(`walk`), or nothing dims the sight (`sight`): each place nearer than
this distance is in an open cell, or in a cell with the opacity 0. The
function reads one byte. The distance is not the largest one: it is 0.0
beside a wall, and its limit is about 14 cells.

Use it before a slower function. When `Pos` is in a walkable cell: a
line from `Pos` that is shorter than the distance for `walk` has no
contact (`hit/3`), and no wall is that near (`walls/3`). A line from
`Pos` that is shorter than the distance for `sight` has the clarity 1.0
(`clarity/3`). These functions do this check: call `clearance/3` when
one result is for many lines, as a boid does for its neighbors.

A position in a blocked cell, or outside the grid, gives 0.0, and so
does a position in a cell with an opacity for `sight`.
""".
-spec clearance(grid(), vec(), walk | sight) -> float().
clearance(Grid, Pos, walk) ->
    max(0.0, free(Grid, room(Grid, cell(Grid, Pos), none)));
clearance(Grid, Pos, sight) ->
    case glance(Grid, cell(Grid, Pos), none, flat) of
        Clear when is_integer(Clear) -> max(0.0, free(Grid, Clear));
        _Dim -> 0.0
    end.

-doc """
The steps from a cell to the open cells around it, in 8 directions:
`[{Cell, Cost}]`. A step across a corner needs the two cells beside it
open, so a way does not cut the corner of a blocked cell. The cost of
a step is its length in cells (1, or the square root of 2) multiplied
by the mean of the costs of the two cells: the cost from A to B is the
cost from B to A. A blocked cell has no step.

For hexagons, the steps go to the 6 cells around, each with the length
1: the cost is the mean of the costs of the two cells. Two hexagons
never touch only at a corner, so there is no rule for corners.
""".
-spec steps(grid(), cell()) -> [{cell(), float()}].
steps(Grid = #boids_grid{}, Cell = {I, J}) ->
    case cost(Grid, Cell) of
        infinity ->
            [];
        Own ->
            [
                {To, Length * (Own + Cost) / 2}
             || {Di, Dj} <- [{1, 0}, {-1, 0}, {0, 1}, {0, -1}, {1, 1}, {1, -1}, {-1, 1}, {-1, -1}],
                To <- [{I + Di, J + Dj}],
                Cost <- [cost(Grid, To)],
                Cost =/= infinity,
                Di =:= 0 orelse Dj =:= 0 orelse
                    not (blocked(Grid, {I + Di, J}) orelse blocked(Grid, {I, J + Dj})),
                Length <- [stride(Di, Dj)]
            ]
    end;
steps(Grid = #boids_hex{layout = Layout}, Cell) ->
    case cost(Grid, Cell) of
        infinity ->
            [];
        Own ->
            [
                {To, (Own + Cost) / 2}
             || To <- boids_hex:neighbors(Layout, Cell), Cost <- [cost(Grid, To)], Cost =/= infinity
            ]
    end.

stride(Di, Dj) when Di =:= 0; Dj =:= 0 -> 1.0;
stride(_Di, _Dj) -> math:sqrt(2).

-doc false.
%% For a field of directions: the costs of the cells of the rectangle
%% {I0, J0, I1, J1} of the grid, as {Least, Rows}. Least is the least
%% cost of an open cell of the rectangle. Rows has a list for each row,
%% with an integer for each cell: 0 for a blocked cell, and the cost
%% divided by Least and multiplied by One for an open cell.
-spec ways(grid(), {integer(), integer(), integer(), integer()}, pos_integer()) ->
    {float() | infinity, [[non_neg_integer()]]}.
ways(Grid, {I0, J0, I1, J1}, One) ->
    Land = ?LAND(Grid),
    Cols = ?COLS(Grid),
    Costs = list_to_tuple([Cost || {_, Cost, _, _, _, _, _, _} <- tuple_to_list(Land#land.terrains)]),
    Lines = [indexes(Land, J * Cols + I0, I1 - I0 + 1) || J <- lists:seq(J0, J1)],
    %% A number is less than the atom infinity, the cost of a blocked
    %% cell.
    Least = lists:foldl(
        fun(Line, Acc) -> lists:foldl(fun(Index, Min) -> min(Min, element(Index + 1, Costs)) end, Acc, Line) end,
        infinity,
        Lines
    ),
    Fixed = list_to_tuple([fixed(Cost, Least, One) || Cost <- tuple_to_list(Costs)]),
    {Least, [[element(Index + 1, Fixed) || Index <- Line] || Line <- Lines]}.

%% Most grids have one cost: that cost needs no calculation.
fixed(infinity, _Least, _One) -> 0;
fixed(Least, Least, One) -> One;
fixed(Cost, Least, One) -> round(Cost / Least * One).

-doc #{equiv => hit(Grid, From, To, none)}.
-spec hit(grid(), vec(), vec()) -> none | inside | {vec(), vec()}.
hit(Grid, From, To) ->
    hit(Grid, From, To, none).

-doc """
The first contact of the line from `From` to `To` with a blocked cell:
`none`, or `{At, Normal}`. `At` is the last point of the line before the
blocked cell, a very short distance from its edge, and `Normal` is a
vector of length 1 into the edge. At a corner of two blocked cells,
`Normal` is between their edges. The line does not go between two
blocked cells that touch at a corner.

`From` in a blocked cell gives `inside`: see `nearest/2`. With `Box`
(`{Min, Max}`), the sides of the box continue at the opposite sides, as
with `wrap`.

For hexagons, the line goes across the hexagons: from each hexagon, it
goes out across an edge, until a blocked hexagon. `Normal` is the
normal of that edge: at 0, 60 or 120 degrees, or the opposite, for
pointy hexagons, and at 30, 90 or 150 degrees, or the opposite, for flat
hexagons. Where the line goes through a corner of two blocked hexagons,
`Normal` is between their two edges. When the
floats put `At` in a blocked cell, `At` is `From`, which is open.

A line in one cell (most steps of a boid), and a line that is shorter
than the clearance of its first cell (`clearance/3`), cost one read of
a byte and a few operations.
""".
-spec hit(grid(), vec(), vec(), none | {vec(), vec()}) -> none | inside | {vec(), vec()}.
hit(Grid, From, To, Box) ->
    case trace(Grid, From, To, Box) of
        {At, Normal, _Blocked} -> {At, Normal};
        Other -> Other
    end.

-doc """
As `hit/4`, for a thing with the heights `Span` (`{Bottom, Top}`): the
line stops only at a blocked cell whose terrain has a height in common
with the thing (see "The heights"). The thing goes below the other
blocked cells, or over them.
""".
-spec hit(grid(), vec(), vec(), none | {vec(), vec()}, span()) -> none | inside | {vec(), vec()}.
hit(Grid, From, To, Box, Span) ->
    hit(aim(Grid, Span), From, To, Box).

%% As hit/4, with the blocked cells of the contact: none, inside, or
%% {At, Normal, Blocked}.
trace(Grid = #boids_grid{cell_size = Side, origin = {Ox, Oy}}, From = {X0, Y0}, To = {X1, Y1}, Box) ->
    Gx = (X0 - Ox) / Side,
    Gy = (Y0 - Oy) / Side,
    Cell = {floor(Gx), floor(Gy)},
    case room(Grid, Cell, Box) of
        0 ->
            inside;
        Room ->
            %% The line stays in its cell (most steps of a boid), or in
            %% the open cells around it.
            case cell(Grid, To) =:= Cell orelse reaches(From, To, free(Grid, Room)) of
                true ->
                    none;
                false ->
                    {Sx, Tx, Ex} = axis(Gx, (X1 - X0) / Side),
                    {Sy, Ty, Ey} = axis(Gy, (Y1 - Y0) / Side),
                    walk(Grid, Box, Cell, {Sx, Sy}, {Tx, Ty}, {Ex, Ey}, {From, To})
            end
    end;
trace(Grid = #boids_hex{layout = Layout}, From, To, Box) ->
    Cell = boids_hex:cell(Layout, From),
    case room(Grid, Cell, Box) of
        0 ->
            inside;
        Room ->
            %% The line stays in its hexagon (most steps of a boid), or
            %% in the open hexagons around it.
            case reaches(From, To, free(Grid, Room)) orelse boids_hex:inside(Layout, Cell, To) of
                true -> none;
                false -> cross(Grid, Box, boids_hex:line(Layout, From, To), boids_hex:axial(Layout, Cell))
            end
    end.

%% True when a line is not longer than a distance. A distance that is
%% not more than 0 is no distance.
reaches({X0, Y0}, {X1, Y1}, Free) ->
    Free > 0 andalso (X1 - X0) * (X1 - X0) + (Y1 - Y0) * (Y1 - Y0) =< Free * Free.

%% For one axis: the direction of the steps from cell to cell (-1, 0 or
%% 1), the part of the line to the first edge, and the part of the line
%% between two edges.
axis(G, D) when D > 0 -> {1, (floor(G) + 1 - G) / D, 1 / D};
axis(G, D) when D < 0 -> {-1, (G - floor(G)) / -D, -1 / D};
axis(_G, _D) -> {0, infinity, infinity}.

%% The cells along the line, in their order (a search of Amanatides and
%% Woo). Tx and Ty are the parts of the line to the next edges.
walk(Grid, Box, Cell = {I, J}, S = {Sx, Sy}, {Tx, Ty}, E = {Ex, Ey}, Line) ->
    T = min(Tx, Ty),
    if
        T > 1 ->
            none;
        Tx < Ty ->
            next(Grid, Box, Cell, {I + Sx, J}, S, {Tx + Ex, Ty}, E, Line, T, {Sx, 0});
        Ty < Tx ->
            next(Grid, Box, Cell, {I, J + Sy}, S, {Tx, Ty + Ey}, E, Line, T, {0, Sy});
        true ->
            %% The line goes through a corner. It does not go between two
            %% cells that touch at that corner.
            {A, B} = {{I + Sx, J}, {I, J + Sy}},
            case {look(Grid, A, Box), look(Grid, B, Box)} of
                {true, true} -> contact(Grid, Cell, Line, T, {Sx, Sy}, [A, B]);
                {true, false} -> contact(Grid, Cell, Line, T, {Sx, 0}, [A]);
                {false, true} -> contact(Grid, Cell, Line, T, {0, Sy}, [B]);
                {false, false} -> next(Grid, Box, Cell, {I + Sx, J + Sy}, S, {Tx + Ex, Ty + Ey}, E, Line, T, {Sx, Sy})
            end
    end.

next(Grid, Box, Cell, Next, S, T, E, Line, At, Normal) ->
    case look(Grid, Next, Box) of
        true -> contact(Grid, Cell, Line, At, Normal, [Next]);
        false -> walk(Grid, Box, Next, S, T, E, Line)
    end.

%% The contact is on an edge of the open cell Cell, where the line was.
%% The point goes a very short distance into that cell from each of its
%% edges: near a corner, a point on the edge can be in a blocked cell.
contact(#boids_grid{cell_size = Side, origin = {Ox, Oy}}, {I, J}, {From, To}, T, Normal, Blocked) ->
    {X, Y} = boids_vec:add(From, boids_vec:scale(boids_vec:sub(To, From), T)),
    Gap = Side * ?GAP,
    At = {within(X, Ox + I * Side, Side, Gap), within(Y, Oy + J * Side, Side, Gap)},
    {At, boids_vec:normalize(Normal), Blocked}.

within(P, Low, Side, Gap) -> min(max(P, Low + Gap), Low + Side - Gap).

%% The hexagons along a line, in their order, from the axial cell Hex.
%% The line goes out of each hexagon across one edge, or across the
%% corner of two edges.
cross(Grid, Box, Line, Hex) ->
    case boids_hex:exits(Line, Hex) of
        none -> none;
        {T, Edge, none} -> across(Grid, Box, Line, Hex, T, [Edge]);
        {T, Edge, Other} -> across(Grid, Box, Line, Hex, T, [Edge, Other])
    end.

%% At a corner, the line touches the two hexagons across it. It goes on
%% into the first one when the two are open.
across(Grid = #boids_hex{layout = Layout}, Box, Line, Hex, T, Edges = [First | _]) ->
    Cells = [{Edge, boids_hex:offset(Layout, boids_hex:step(Hex, Edge))} || Edge <- Edges],
    case [Pair || Pair = {_Edge, Cell} <- Cells, look(Grid, Cell, Box)] of
        [] -> cross(Grid, Box, Line, boids_hex:step(Hex, First));
        Blocked -> touch(Grid, Box, Line, Hex, T, Blocked)
    end.

%% The contact is on an edge of the open hexagon Hex, where the line
%% was. The point goes a very short distance into that hexagon. If the
%% floats put it in a blocked cell, the point is the start of the line.
touch(Grid = #boids_hex{layout = Layout}, Box, Line, Hex, T, Blocked) ->
    At = boids_hex:into(Layout, boids_hex:offset(Layout, Hex), boids_hex:point(Line, T)),
    Open = not look(Grid, boids_hex:cell(Layout, At), Box),
    {
        if Open -> At; true -> boids_hex:start(Line) end,
        boids_hex:normal(Layout, [Edge || {Edge, _Cell} <- Blocked]),
        [Cell || {_Edge, Cell} <- Blocked]
    }.

%% True for a blocked cell.
look(Grid, Cell, Box) ->
    room(Grid, Cell, Box) =:= 0.

%% The cell of the grid at the place of a cell outside the grid, in a
%% box. A grid of hexagons repeats only in a box of its period: there,
%% a cell outside the grid is the cell at its place in the grid, and in
%% another box it stays outside the grid, where all is blocked.
place(Grid = #boids_grid{}, Cell, {Min, Max}) ->
    cell(Grid, boids_vec:wrap(center(Grid, Cell), Min, Max));
place(#boids_hex{cols = Cols, rows = Rows, period = Period}, Cell = {I, J}, Box) ->
    case Period =:= none orelse not repeats(Period, Box) of
        true -> Cell;
        false -> {mod(I, Cols), mod(J, Rows)}
    end.

%% True when a box has the size of the period, to the precision of
%% the floats.
repeats({Width, Height}, {{X0, Y0}, {X1, Y1}}) ->
    abs(X1 - X0 - Width) =< 1.0e-9 * Width andalso abs(Y1 - Y0 - Height) =< 1.0e-9 * Height.

mod(N, Size) -> ((N rem Size) + Size) rem Size.

-doc #{equiv => clarity(Grid, From, To, none)}.
-spec clarity(grid(), vec(), vec()) -> float().
clarity(Grid, From, To) ->
    clarity(Grid, From, To, none).

-doc """
The part of the sight that stays along the line from `From` to `To`:
from 1.0 (nothing dims the line) to 0.0 (a wall is on the line). See
"The sight through the cells".

- A cell with the opacity 0 changes nothing.
- A length `L` of the line (in cells) in a cell with the opacity `O`
  multiplies the result by `(1 - O) ^ L`.
- A cell with the opacity 1 (a wall), and a cell outside the grid, give
  0.0, also when the line starts or ends in it, and when the line only
  touches its corner. The line does not go between two walls that touch
  at a corner.

With `Box`, the sides of the box continue at the opposite sides, as
with `wrap`.

This is the sight of a boid with the option `grid`. Where no cell
near the line has an opacity, the line goes many cells in one step
(the clearances: see "How a grid keeps its cells"). A line that is
shorter than `clearance(Grid, From, sight)` costs one read of a byte.
""".
-spec clarity(grid(), vec(), vec(), none | {vec(), vec()}) -> float().
clarity(Grid, From, To, Box) ->
    cleared(depth(Grid, From, To, Box, flat, 0.0)).

-doc """
As `clarity/4`, for a line with heights: `Slope` is `{FromHeight,
ToHeight}`, the heights of the line at `From` and at `To`. A cell dims
the line only where the height of the line is in the heights of the
terrain of the cell, from its `bottom` to its `top` (see "The
heights"). Thus a line goes over a low wall, and below a bridge.

The length of the line is its real length, with its heights: a line
that goes down is longer than its length on the ground. Thus deep water
dims the line from a boat to a fish below it more than shallow water
does. The heights have the unit of the positions. A line with no length
on the ground goes straight up or down in one cell.

A cell outside the grid goes from the ground to the sky. For a line
with one height, in a grid in which no terrain has heights, the result
is that of `clarity/4`, with the same work.
""".
-spec clarity(grid(), vec(), vec(), none | {vec(), vec()}, slope()) -> float().
clarity(Grid, From, To, Box, Slope = {H0, H1}) when is_number(H0), is_number(H1) ->
    View =
        case (?LAND(Grid))#land.veils of
            none -> flat;
            _ -> Slope
        end,
    cleared(steep(depth(Grid, From, To, Box, View, 0.0), Grid, From, To, Box, View, H1 - H0)).

%% The depth of a line with the real length of the line: Depth is for
%% the length of the line on the ground, and the line goes up by Rise
%% from its start to its end. Each part of a straight line is longer by
%% the same number.
steep(Depth, Grid, From, To, Box, View, Rise) when is_float(Depth), Rise /= 0 ->
    Side = cell_size(Grid),
    Up = Rise / Side,
    case boids_vec:dist(From, To) / Side of
        Ground when Ground > 0 -> Depth * math:sqrt(Ground * Ground + Up * Up) / Ground;
        _ -> plumb(glance(Grid, cell(Grid, From), Box, View), View, abs(Up))
    end;
steep(Depth, _Grid, _From, _To, _Box, _View, _Rise) ->
    Depth.

%% The depth of a line that goes straight up or down in one cell, for
%% the length Up (in cells): Seen is the result of glance/4 for that
%% cell. A wall at the heights of the line stopped it before (depth/6).
plumb(Depth, _View, Up) when is_float(Depth) -> Depth * Up;
plumb({Depth, Bottom, Top}, {H0, H1}, Up) when is_float(Depth) ->
    case shared(0.0, 1.0, Bottom, Top, H0, H1) of
        none -> 0.0;
        Part -> Depth * Part * Up
    end;
plumb(_Seen, _View, _Up) ->
    0.0.

cleared(stop) -> 0.0;
cleared(Depth) when Depth > 0 -> math:exp(-Depth);
cleared(_Clear) -> 1.0.

%% What the cells of a line remove from the sight: stop, or the sum of
%% the depth of each cell multiplied by the length of the line in that
%% cell (in cells), added to Acc. From a clear cell with the clearance
%% N, the next N - 1 cells are clear in each direction: the line starts
%% again at the end of these cells. View is flat, or the slope of a
%% line with heights.
depth(Grid = #boids_grid{cell_size = Side, origin = {Ox, Oy}}, From = {X0, Y0}, To = {X1, Y1}, Box, View, Acc) ->
    Gx = (X0 - Ox) / Side,
    Gy = (Y0 - Oy) / Side,
    Cell = {floor(Gx), floor(Gy)},
    case glance(Grid, Cell, Box, View) of
        stop ->
            stop;
        Seen ->
            case cell(Grid, To) of
                %% The line stays in a clear cell: a neighbor in the
                %% cell of the boid.
                Cell when is_integer(Seen) ->
                    Acc;
                Last ->
                    Dx = (X1 - X0) / Side,
                    Dy = (Y1 - Y0) / Side,
                    Length = math:sqrt(Dx * Dx + Dy * Dy),
                    case leap(Grid, Seen, Length) of
                        done ->
                            Acc;
                        {to, Part} ->
                            depth(Grid, boids_vec:lerp(From, To, Part), To, Box, rise(View, Part), Acc);
                        no ->
                            {Sx, Tx, Ex} = axis(Gx, Dx),
                            {Sy, Ty, Ey} = axis(Gy, Dy),
                            Line = {From, To, Length, Last, View},
                            see(Grid, Box, Cell, haze(Seen), 0.0, {Sx, Sy}, {Tx, Ty}, {Ex, Ey}, Line, Acc)
                    end
            end
    end;
depth(Grid = #boids_hex{layout = Layout, cell_size = Width}, From, To, Box, View, Acc) ->
    Cell = boids_hex:cell(Layout, From),
    case glance(Grid, Cell, Box, View) of
        stop ->
            stop;
        Seen ->
            Length = boids_vec:dist(From, To) / Width,
            case leap(Grid, Seen, Length) of
                done ->
                    Acc;
                {to, Part} ->
                    depth(Grid, boids_vec:lerp(From, To, Part), To, Box, rise(View, Part), Acc);
                no ->
                    case boids_hex:inside(Layout, Cell, To) of
                        true ->
                            sum(Acc, haze(Seen), 0.0, 1, Length, View);
                        false ->
                            Line = boids_hex:line(Layout, From, To),
                            End = {To, Length, boids_hex:axial(Layout, boids_hex:cell(Layout, To)), View},
                            pass(Grid, Box, Line, End, boids_hex:axial(Layout, Cell), haze(Seen), 0.0, Acc)
                    end
            end
    end.

%% From a clear cell with the clearance Seen, a line of the length
%% Length (in cells) can go some distance with no look at a cell: done
%% when the line ends before that, {to, Part} with the part of the line
%% where it starts again, or no for a cell with a small clearance, or
%% with an opacity.
leap(Grid, Seen, Length) when is_integer(Seen), Seen >= ?LEAP ->
    Free = clear_cells(Grid, Seen),
    case Length =< Free of
        true -> done;
        false -> {to, Free / Length}
    end;
leap(_Grid, _Seen, _Length) ->
    no.

%% The length (in cells) from a point of a cell with the clearance Seen
%% in which each cell is clear: see free/2.
clear_cells(#boids_grid{}, Seen) -> Seen - 1;
clear_cells(#boids_hex{}, Seen) -> Seen * ?HALF_SQRT3 - 1.155.

%% The slope of a line from its part Part to its end.
rise(flat, _Part) -> flat;
rise({H0, H1}, Part) -> {H0 + Part * (H1 - H0), H1}.

%% The depth of one cell: a clear cell has none.
haze(Clear) when is_integer(Clear) -> 0.0;
haze(Depth) -> Depth.

%% The depth of a line after its part from T0 to T in a cell with the
%% depth Depth, or stop. A cell of a terrain with heights ({Depth,
%% Bottom, Top}, see glance/4) dims the line only where the height of
%% the line is in the heights of the terrain. Such a wall stops the
%% line only there.
sum(Acc, Depth, T0, T, Length, _View) when is_float(Depth) ->
    Acc + Depth * (T - T0) * Length;
sum(Acc, {Depth, Bottom, Top}, T0, T, Length, {H0, H1}) ->
    case shared(T0, T, Bottom, Top, H0, H1) of
        none -> Acc;
        _Part when Depth =:= stop -> stop;
        Part -> Acc + Depth * Part * Length
    end.

%% True when a cell stops a line that touches it at the part T of the
%% line: a wall, or a wall with heights when the line has one of these
%% heights there.
stops(stop, _T, _View) ->
    true;
stops({stop, Bottom, Top}, T, {H0, H1}) ->
    Height = H0 + T * (H1 - H0),
    Height >= Bottom andalso Height =< Top;
stops(_Seen, _T, _View) ->
    false.

%% The squares along a line, as walk/7. The line came into Cell at the
%% part T0 of the line, and Depth is the depth of that cell. The line
%% ends in the cell Last of its end: an end on an edge of a cell is in
%% one cell only, as with cell/2, and the line does not touch the other.
see(_Grid, _Box, Last, Depth, T0, _S, _Ts, _E, {_From, _To, Length, Last, View}, Acc) ->
    sum(Acc, Depth, T0, 1, Length, View);
see(Grid, Box, {I, J}, Depth, T0, S = {Sx, Sy}, {Tx, Ty}, E = {Ex, Ey}, Line = {_From, _To, Length, Last, View}, Acc) ->
    T = min(Tx, Ty),
    if
        T > 1 ->
            %% The floats put the end of the line before the edge of
            %% its cell.
            last(Grid, Box, Last, View, sum(Acc, Depth, T0, 1, Length, View));
        Tx < Ty ->
            enter(Grid, Box, {I + Sx, J}, T, S, {Tx + Ex, Ty}, E, Line, sum(Acc, Depth, T0, T, Length, View));
        Ty < Tx ->
            enter(Grid, Box, {I, J + Sy}, T, S, {Tx, Ty + Ey}, E, Line, sum(Acc, Depth, T0, T, Length, View));
        true ->
            %% The line goes through a corner: a wall beside the corner
            %% stops it.
            case
                stops(glance(Grid, {I + Sx, J}, Box, View), T, View) orelse
                    stops(glance(Grid, {I, J + Sy}, Box, View), T, View)
            of
                true ->
                    stop;
                false ->
                    Next = {I + Sx, J + Sy},
                    enter(Grid, Box, Next, T, S, {Tx + Ex, Ty + Ey}, E, Line, sum(Acc, Depth, T0, T, Length, View))
            end
    end.

%% The line has no length in the cell of its end: only a wall there
%% changes the result.
last(_Grid, _Box, _Last, _View, stop) ->
    stop;
last(Grid, Box, Last, View, Acc) ->
    case stops(glance(Grid, Last, Box, View), 1, View) of
        true -> stop;
        false -> Acc
    end.

%% The line comes into a cell at the part T of the line.
enter(_Grid, _Box, _Cell, _T, _S, _Ts, _E, _Line, stop) ->
    stop;
enter(Grid, Box, Cell, T, S, Ts, E, Line = {From, To, Length, _Last, View}, Acc) ->
    case glance(Grid, Cell, Box, View) of
        stop ->
            stop;
        Seen ->
            case leap(Grid, Seen, (1 - T) * Length) of
                done ->
                    Acc;
                {to, Part} ->
                    Start = T + Part * (1 - T),
                    depth(Grid, boids_vec:lerp(From, To, Start), To, Box, rise(View, Start), Acc);
                no ->
                    see(Grid, Box, Cell, haze(Seen), T, S, Ts, E, Line, Acc)
            end
    end.

%% The hexagons along a line, as cross/4. The line came into Hex at the
%% part T0 of the line, and Depth is the depth of that hexagon. The
%% line ends in the hexagon Last of its end, as with see/10.
pass(_Grid, _Box, _Line, {_To, Length, Last, View}, Last, Depth, T0, Acc) ->
    sum(Acc, Depth, T0, 1, Length, View);
pass(Grid = #boids_hex{layout = Layout}, Box, Line, End = {To, Length, Last, View}, Hex, Depth, T0, Acc) ->
    case boids_hex:exits(Line, Hex) of
        none ->
            last(Grid, Box, boids_hex:offset(Layout, Last), View, sum(Acc, Depth, T0, 1, Length, View));
        {T, Edge, Other} ->
            Next = boids_hex:step(Hex, Edge),
            %% At a corner, the line touches the two hexagons across
            %% it: a wall in one of them stops it.
            Beside =
                Other =/= none andalso
                    stops(glance(Grid, boids_hex:offset(Layout, boids_hex:step(Hex, Other)), Box, View), T, View),
            case Beside orelse glance(Grid, boids_hex:offset(Layout, Next), Box, View) of
                Stop when Stop =:= true; Stop =:= stop ->
                    stop;
                Seen ->
                    case sum(Acc, Depth, T0, T, Length, View) of
                        stop ->
                            stop;
                        Sum ->
                            case leap(Grid, Seen, (1 - T) * Length) of
                                done ->
                                    Sum;
                                {to, Part} ->
                                    Start = T + Part * (1 - T),
                                    depth(Grid, boids_hex:point(Line, Start), To, Box, rise(View, Start), Sum);
                                no ->
                                    pass(Grid, Box, Line, End, Next, haze(Seen), T, Sum)
                            end
                    end
            end
    end.

-doc #{equiv => nearest(Grid, Pos, none)}.
-spec nearest(grid(), vec()) -> vec() | none.
nearest(Grid, Pos) ->
    nearest(Grid, Pos, none).

-doc """
The walkable place nearest to `Pos`: `Pos` when it is walkable, or the
point of the nearest open cell that is the nearest to `Pos`, a very
short distance into that cell. A grid with no open cell gives `none`.
With `Box`, the sides of the box continue at the opposite sides.

A boid in a cell that became blocked (a door that closes) goes to this
place at its next step.

For hexagons, the search goes ring after ring of hexagons, and the
point of a hexagon is the point of its 6 edges nearest to `Pos`.
""".
-spec nearest(grid(), vec(), none | {vec(), vec()}) -> vec() | none.
nearest(Grid, Pos, Box) ->
    %% A thing with heights can be in a blocked cell.
    case (?LAND(Grid))#land.open =:= 0 andalso ?SPAN(Grid) =:= none of
        true -> none;
        false -> near(Grid, Pos, Box)
    end.

-doc """
As `nearest/3`, for a thing with the heights `Span` (`{Bottom, Top}`):
a blocked cell that the thing goes below, or over, is a walkable place
(see "The heights").
""".
-spec nearest(grid(), vec(), none | {vec(), vec()}, span()) -> vec() | none.
nearest(Grid, Pos, Box, Span) ->
    nearest(aim(Grid, Span), Pos, Box).

near(Grid = #boids_grid{cols = Cols, rows = Rows}, Pos, Box) ->
    Cell = {I, J} = cell(Grid, Pos),
    case look(Grid, Cell, Box) of
        false ->
            Pos;
        true ->
            %% With no box, the search starts at the cell of the grid that
            %% is the nearest to the position.
            Start =
                case Box of
                    none -> {min(max(I, 0), Cols - 1), min(max(J, 0), Rows - 1)};
                    _ -> Cell
                end,
            {Out, _} = spot(Grid, Pos, Start),
            rings(Grid, Box, Pos, Start, Out * Out, 0, max(Cols, Rows), {infinity, none})
    end;
near(Grid = #boids_hex{cols = Cols, rows = Rows}, Pos = {X, Y}, Box) ->
    case look(Grid, cell(Grid, Pos), Box) of
        false ->
            Pos;
        true ->
            %% With no box, the search starts at the point of the
            %% rectangle of the grid that is the nearest to the position,
            %% in the cell of the grid that is the nearest to that point.
            {Near, Start} =
                case Box of
                    none ->
                        {{X0, Y0}, {X1, Y1}} = bounds(Grid),
                        Point = {min(max(X, X0), X1), min(max(Y, Y0), Y1)},
                        {I, J} = cell(Grid, Point),
                        {Point, {min(max(I, 0), Cols - 1), min(max(J, 0), Rows - 1)}};
                    _ ->
                        {Pos, cell(Grid, Pos)}
                end,
            Out = boids_vec:dist(Pos, Near),
            Off = boids_vec:dist(Near, center(Grid, Start)),
            hexes(Grid, Box, Pos, Start, {Out * Out, Off}, 0, Cols + Rows + 1, {infinity, none})
    end.

%% The open cells at R cells from the start cell, ring after ring. Each
%% cell of the next ring is at R cells or more from the start cell, so
%% the search stops when the best place is nearer than that.
rings(Grid = #boids_grid{cell_size = Side}, Box, Pos, Start = {I, J}, Out2, R, Limit, Best0) ->
    Best = lists:min([Best0 | [spot(Grid, Pos, Cell) || Cell <- ring(I, J, R), not look(Grid, Cell, Box)]]),
    case Best of
        {Dist, Point} when Dist * Dist =< Out2 + (R * Side) * (R * Side); R >= Limit -> Point;
        _ -> rings(Grid, Box, Pos, Start, Out2, R + 1, Limit, Best)
    end.

%% The open hexagons at R cells from the start cell, ring after ring. A
%% hexagon of a later ring is at Far or more from Near, the point of the
%% rectangle of the grid nearest to Pos (or Pos), and the hexagons are in
%% the rectangle: so they are at sqrt(Out^2 + Far^2) or more from Pos.
hexes(Grid = #boids_hex{layout = Layout}, Box, Pos, Start, Gaps = {Out2, Off}, R, Limit, Best0) ->
    Ring = boids_hex:ring(Layout, Start, R),
    Best = lists:min([Best0 | [spot(Grid, Pos, Cell) || Cell <- Ring, not look(Grid, Cell, Box)]]),
    Far = max(0.0, boids_hex:far(Layout, R + 1) - Off),
    case Best of
        {Dist, Point} when Dist * Dist =< Out2 + Far * Far; R >= Limit -> Point;
        _ -> hexes(Grid, Box, Pos, Start, Gaps, R + 1, Limit, Best)
    end.

%% The cells at R cells from the cell {I, J}: the sides of a square.
ring(I, J, 0) ->
    [{I, J}];
ring(I, J, R) ->
    [{I + D, J + S} || D <- lists:seq(-R, R), S <- [-R, R]] ++
        [{I + S, J + D} || D <- lists:seq(1 - R, R - 1), S <- [-R, R]].

%% The point of a cell that is the nearest to a position, a very short
%% distance into the cell, after its distance: {Dist, Point}. In the
%% order of the terms, each of them is before {infinity, none}.
spot(#boids_grid{cell_size = Side, origin = {Ox, Oy}}, Pos = {X, Y}, {I, J}) ->
    Gap = Side * ?GAP,
    Point = {within(X, Ox + I * Side, Side, Gap), within(Y, Oy + J * Side, Side, Gap)},
    {boids_vec:dist(Pos, Point), Point};
spot(#boids_hex{layout = Layout}, Pos, Cell) ->
    Point = boids_hex:into(Layout, Cell, boids_hex:nearest(Layout, Cell, Pos)),
    {boids_vec:dist(Pos, Point), Point}.

-doc #{equiv => walls(Grid, Pos, Distance, none)}.
-spec walls(grid(), vec(), number()) -> [vec()].
walls(Grid, Pos, Distance) ->
    walls(Grid, Pos, Distance, none).

-doc """
The walls near a position: the points of the blocked cells that are the
nearest to `Pos`, at the distance `Distance` or nearer, with no point
two times. A cell outside the grid is blocked. With `Box`, the sides of
the box continue at the opposite sides.

A blocked cell gives its nearest point only when:

- no blocked cell beside it is nearer to `Pos`: a straight wall gives
  one point, the point of the wall nearest to `Pos`, and a cell in the
  middle of a thick wall gives none;
- the line from `Pos` to that point touches no other blocked cell
  first: a wall behind another wall gives none.

Thus a thick wall and a thin wall give the same points. A position in a
blocked cell gives no point.

For hexagons, the cells beside a blocked hexagon are its 6 neighbors:
only the neighbors across the edges that face `Pos` can be nearer, so
the function reads these. A row of hexagons gives one point: its point
nearest to `Pos`.

When `Distance` is not more than the clearance of the cell of `Pos`
(`clearance/3`), no wall is that near: the function reads one byte, and
looks at no other cell.
""".
-spec walls(grid(), vec(), number(), none | {vec(), vec()}) -> [vec()].
walls(Grid, Pos, Distance, Box) ->
    case room(Grid, cell(Grid, Pos), Box) of
        0 ->
            [];
        Room ->
            case Distance =< free(Grid, Room) of
                true -> [];
                false -> lists:usort(sides(Grid, Pos, Distance, Box))
            end
    end.

-doc """
As `walls/4`, for a thing with the heights `Span` (`{Bottom, Top}`):
only the blocked cells that stop the thing are walls (see "The
heights").
""".
-spec walls(grid(), vec(), number(), none | {vec(), vec()}, span()) -> [vec()].
walls(Grid, Pos, Distance, Box, Span) ->
    walls(aim(Grid, Span), Pos, Distance, Box).

sides(Grid = #boids_grid{}, Pos = {X, Y}, Distance, Box) ->
    {Bi, Bj} = cell(Grid, Pos),
    {I0, J0} = cell(Grid, {X - Distance, Y - Distance}),
    {I1, J1} = cell(Grid, {X + Distance, Y + Distance}),
    [
        Point
     || I <- lists:seq(I0, I1),
        J <- lists:seq(J0, J1),
        look(Grid, {I, J}, Box),
        {Dist, Point} <- [side(Grid, Pos, {I, J})],
        Dist =< Distance,
        %% The cells beside it, on its sides to the position.
        not nearer(Grid, Box, Pos, {I + sign(Bi - I), J}, Dist),
        not nearer(Grid, Box, Pos, {I, J + sign(Bj - J)}, Dist),
        sees(Grid, Box, Pos, {I, J})
    ];
sides(Grid = #boids_hex{layout = Layout}, Pos = {X, Y}, Distance, Box) ->
    {I0, I1, J0, J1} = boids_hex:span(Layout, {X - Distance, Y - Distance}, {X + Distance, Y + Distance}),
    [
        Point
     || I <- lists:seq(I0, I1),
        J <- lists:seq(J0, J1),
        look(Grid, {I, J}, Box),
        {Dist, Point} <- [side(Grid, Pos, {I, J})],
        Dist =< Distance,
        not lists:any(fun(Beside) -> nearer(Grid, Box, Pos, Beside, Dist) end, boids_hex:facing(Layout, {I, J}, Pos)),
        sees(Grid, Box, Pos, {I, J})
    ].

%% The point of a cell that is the nearest to a position, after its
%% distance.
side(#boids_grid{cell_size = Side, origin = {Ox, Oy}}, Pos = {X, Y}, {I, J}) ->
    Point = {clamp(X, Ox + I * Side, Side), clamp(Y, Oy + J * Side, Side)},
    {boids_vec:dist(Pos, Point), Point};
side(#boids_hex{layout = Layout}, Pos, Cell) ->
    Point = boids_hex:nearest(Layout, Cell, Pos),
    {boids_vec:dist(Pos, Point), Point}.

%% True for a blocked cell that is nearer to the position than Dist.
nearer(Grid, Box, Pos, Cell, Dist) ->
    look(Grid, Cell, Box) andalso element(1, side(Grid, Pos, Cell)) < Dist.

%% True when the line from a position to the nearest point of a blocked
%% cell touches that cell first.
sees(Grid, Box, Pos, Cell) ->
    {_, To} = spot(Grid, Pos, Cell),
    Contact = trace(Grid, Pos, To, Box),
    is_tuple(Contact) andalso lists:member(Cell, element(3, Contact)).

sign(N) when N > 0 -> 1;
sign(N) when N < 0 -> -1;
sign(_N) -> 0.

%% The point of [Low, Low + Side] nearest to P.
clamp(P, Low, Side) -> min(max(P, Low), Low + Side).
