-module(boids_grid).
-moduledoc """
A grid of cells: the places where a boid can walk, and what each place
costs. Each cell is blocked, or open with a cost: a number more than 0,
and 1 by default. The cells are squares, or hexagons (see "A grid of
hexagons"). A blocked cell is a wall, which hides what is behind it, or
a see-through cell (see "The cells that do not hide").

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
A place outside the grid is blocked.

The functions read the grid for the code of a boid:

- `walkable/2`, `cost/2` and `blocked/2` tell what is at a place.
- `hit/3` gives the first contact of a line with a blocked cell, and
  the direction of that edge: the limit of the movement of a boid.
- `clear/3` tells if a line touches no wall: the sight of a boid.
- `nearest/2` gives the walkable place nearest to a position: for a
  boid in a cell that became blocked.
- `walls/3` gives the walls near a position: for a force away from
  them.
- `steps/2` gives the steps from a cell to the cells around it, with
  their costs: for a search of the shortest way.

The cells are in a binary. A binary of more than 64 bytes is not copied
from process to process: all the processes with the same grid share one
copy of its cells. A change of a cell (`set_cost/3`) makes a new grid.

**A grid has two dimensions.**

## The cells that do not hide

In most games, a cell has two properties: a boid can walk on it or
not, and a boid can see through it or not. A wall stops the two. Water,
a pit, a low wall, a fence and a window stop the walk, but not the
sight. A grid has these two kinds of blocked cells:

```erlang
River = boids_grid:from_rows([
    "..#..",
    "..~..",
    "....."
], #{}),
%% The two cells stop the walk.
true = boids_grid:blocked(River, {2, 0}),
true = boids_grid:blocked(River, {2, 1}),
%% Only the wall stops the sight.
true = boids_grid:hides(River, {2, 0}),
false = boids_grid:hides(River, {2, 1}),
false = boids_grid:clear(River, {0.5, 0.5}, {4.5, 0.5}),
true = boids_grid:clear(River, {0.5, 1.5}, {4.5, 1.5}).
```

- **A wall** (`#` in `from_rows/2`, the option `blocked` of `new/1`, and
  `set_cost(Grid, Cells, blocked)`) stops the walk and the sight.
- **A see-through cell** (`~`, the option `see_through`, and
  `set_cost(Grid, Cells, see_through)`) stops the walk, but not the
  sight. For all the functions of the walk (`cost/2`, `blocked/2`,
  `walkable/2`, `hit/4`, `nearest/3`, `walls/4`, `steps/2`), and for a
  field of directions (`boids_field`), it is a blocked cell.
- **The sight:** `hides/2` is true for a wall and for a cell outside
  the grid. `clear/4` is true when a line touches no such cell. The
  walls of the grid of a boid hide the boids behind them (see the
  option `walkable` of `boids_boid`), and a see-through cell does not.
- **An open cell does not hide.** A cell that a boid can walk on, but
  that hides (a bush, smoke, a curtain), is for a later version: for
  now, use a second grid and the callback `handle_sense/2` of
  `gen_boid`.
- **A cell has no height:** a boid sees over a see-through cell, and
  not over a wall, from all the places. See "A wall has no height" in
  the guide "Walls".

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
-export([cell/2, center/2, cost/2, costs/1, blocked/2, walkable/2, hides/2, set_cost/3]).
-export([steps/2, hit/3, hit/4, clear/3, clear/4, nearest/2, nearest/3, walls/3, walls/4]).

-export_type([grid/0, cell/0, shape/0]).

-record(boids_grid, {
    cell_size :: float(),
    origin :: {float(), float()},
    cols :: pos_integer(),
    rows :: pos_integer(),
    %% The cost of each cell, row after row, as a float of 64 bits. A
    %% wall has the cost -1.0, and a see-through cell -2.0.
    cells :: binary(),
    %% The number of the open cells.
    open :: non_neg_integer()
}).

%% A grid of hexagons: a record of its own, so that a grid of squares
%% and its saves do not change. The fields are those of a grid of
%% squares, and the layout of the hexagons. cell_size is the width of a
%% hexagon, and origin the corner of the rectangle around the hexagons.
-record(boids_hex, {
    cell_size :: float(),
    origin :: {float(), float()},
    cols :: pos_integer(),
    rows :: pos_integer(),
    cells :: binary(),
    open :: non_neg_integer(),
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

-define(BLOCKED, -1.0).
%% A blocked cell that does not hide.
-define(SEE_THROUGH, -2.0).
-define(OPTIONS, [size, cell_size, origin, blocked, see_through, costs, shape]).

%% The part of a cell between a contact with a blocked cell and the
%% edge of that cell: the boid stays out of the blocked cell.
-define(GAP, 1.0e-6).

-doc """
Make a grid from its options (a map, or a list of `{Key, Value}`):

| Option | Default | Description |
|---|---|---|
| `size` | (necessary) | `{Columns, Rows}`: the number of cells. |
| `cell_size` | `1.0` | The side of a cell. For hexagons, the width of a hexagon: the distance between the centers of two neighbors. |
| `origin` | `{0.0, 0.0}` | The corner of the cell `{0, 0}`. For hexagons, the corner of the rectangle around all the hexagons (`bounds/1`). |
| `blocked` | `[]` | The cells that are blocked: a list of cells, or a function `fun(Center) -> boolean()`. The library calls the function one time for each cell, with the center of the cell. These cells are walls: they hide what is behind them. |
| `see_through` | `[]` | The cells that are blocked, but do not hide (water, a window: see "The cells that do not hide"). The same forms as `blocked`. |
| `costs` | `[]` | `[{Cell, Cost}]` or a map: the costs of the open cells. |
| `shape` | `square` | The form of the cells: `square`, or `{hex, Orientation, Offset}` for hexagons, with `pointy` or `flat` and `odd` or `even` (see "A grid of hexagons"). |

A cell in `blocked` and in `see_through` is see-through, and a cell
with a cost in `costs` is open. A bad option gives the error
`{bad_option, {Key, Value}}`.
""".
-spec new(map() | [{atom(), term()}]) -> grid().
new(Opts0) ->
    Opts = boids_boid:to_map(Opts0),
    [error({bad_option, {Key, Value}}) || Key := Value <- Opts, not lists:member(Key, ?OPTIONS)],
    {Cols, Rows} = size_option(maps:get(size, Opts, undefined)),
    Grid = make(Opts, Cols, Rows, binary:copy(<<1.0:64/float>>, Cols * Rows)),
    Blocked = cells_option(Grid, Cols, Rows, blocked, maps:get(blocked, Opts, [])),
    Clear = cells_option(Grid, Cols, Rows, see_through, maps:get(see_through, Opts, [])),
    Costs = cost_list(maps:get(costs, Opts, [])),
    [
        error({bad_option, {costs, Cost}})
     || Cost = {Cell, Value} <- Costs, not (inside(Grid, Cell) andalso is_cost(Value))
    ],
    write(
        Grid,
        [{Cell, ?BLOCKED} || Cell <- Blocked] ++
            [{Cell, ?SEE_THROUGH} || Cell <- Clear] ++
            [{Cell, float(Value)} || {Cell, Value} <- Costs]
    ).

size_option({Cols, Rows}) when is_integer(Cols), Cols > 0, is_integer(Rows), Rows > 0 -> {Cols, Rows};
size_option(Size) -> error({bad_option, {size, Size}}).

%% The cells of the option Key (blocked or see_through): a list, or the
%% cells whose center a function tells is blocked. Thus a shape that is
%% not made of cells (a circle, a picture) becomes a grid one time, and
%% not at each step of a boid.
cells_option(Grid, _Cols, _Rows, Key, Cells) when is_list(Cells) ->
    [error({bad_option, {Key, Cell}}) || Cell <- Cells, not inside(Grid, Cell)],
    Cells;
cells_option(Grid, Cols, Rows, _Key, Blocked) when is_function(Blocked, 1) ->
    [
        {I, J}
     || J <- lists:seq(0, Rows - 1), I <- lists:seq(0, Cols - 1), Blocked(center(Grid, {I, J})) =:= true
    ];
cells_option(_Grid, _Cols, _Rows, Key, Cells) ->
    error({bad_option, {Key, Cells}}).

cost_list(Costs) when is_map(Costs) -> maps:to_list(Costs);
cost_list(Costs) when is_list(Costs) ->
    [error({bad_option, {costs, Cost}}) || Cost <- Costs, not is_tuple(Cost) orelse tuple_size(Cost) =/= 2],
    Costs;
cost_list(Costs) ->
    error({bad_option, {costs, Costs}}).

-doc """
Make a grid from rows of text: a string or a binary for each row, all
of the same length. The first row is the row `J = 0`.

- `#` is a blocked cell: a wall.
- `~` is a blocked cell that does not hide: water, a window (see "The
  cells that do not hide").
- `.` and a space are an open cell with the cost 1.
- A digit from `1` to `9` is an open cell with that cost.

The options are `cell_size`, `origin` and `shape` (see `new/1`). For
hexagons too, the character `I` of the row `J` is the cell `{I, J}`.
""".
-spec from_rows([string() | binary()], map() | [{atom(), term()}]) -> grid().
from_rows(Rows0, Opts0) ->
    Opts = boids_boid:to_map(Opts0),
    [error({bad_option, {Key, Value}}) || Key := Value <- Opts, not lists:member(Key, [cell_size, origin, shape])],
    is_list(Rows0) andalso Rows0 =/= [] orelse error({bad_option, {rows, Rows0}}),
    Rows = [row(Row) || Row <- Rows0],
    Cols = length(hd(Rows)),
    [error({bad_option, {rows, Row}}) || Row <- Rows, length(Row) =/= Cols orelse Cols =:= 0],
    count(make(Opts, Cols, length(Rows), <<<<(char(Char)):64/float>> || Row <- Rows, Char <- Row>>)).

row(Row) when is_binary(Row) -> unicode:characters_to_list(Row);
row(Row) when is_list(Row) -> Row;
row(Row) -> error({bad_option, {rows, Row}}).

char($#) -> ?BLOCKED;
char($~) -> ?SEE_THROUGH;
char($.) -> 1.0;
char($\s) -> 1.0;
char(Digit) when Digit >= $1, Digit =< $9 -> float(Digit - $0);
char(Char) -> error({bad_option, {rows, [Char]}}).

make(Opts, Cols, Rows, Cells) ->
    Side = maps:get(cell_size, Opts, 1.0),
    boids_vec:is_size(Side) andalso Side > 0 orelse error({bad_option, {cell_size, Side}}),
    {Ox, Oy} = origin_option(maps:get(origin, Opts, {0.0, 0.0})),
    Origin = {float(Ox), float(Oy)},
    case maps:get(shape, Opts, square) of
        square ->
            #boids_grid{
                cell_size = float(Side),
                origin = Origin,
                cols = Cols,
                rows = Rows,
                cells = Cells,
                open = Cols * Rows
            };
        Shape = {hex, Orientation, Offset} when
            (Orientation =:= pointy orelse Orientation =:= flat), (Offset =:= odd orelse Offset =:= even)
        ->
            Layout = boids_hex:layout(Orientation, Offset, float(Side), Origin),
            #boids_hex{
                cell_size = float(Side),
                origin = Origin,
                cols = Cols,
                rows = Rows,
                cells = Cells,
                open = Cols * Rows,
                shape = Shape,
                layout = Layout,
                period = boids_hex:period(Layout, Cols, Rows)
            };
        Shape ->
            error({bad_option, {shape, Shape}})
    end.

%% Count the open cells.
count(Grid = #boids_grid{cells = Cells}) ->
    Grid#boids_grid{open = open(Cells)};
count(Grid = #boids_hex{cells = Cells}) ->
    Grid#boids_hex{open = open(Cells)}.

open(Cells) -> length([open || <<Cost:64/float>> <= Cells, Cost > 0]).

origin_option({Ox, Oy}) when is_number(Ox), is_number(Oy) -> {Ox, Oy};
origin_option(Origin) -> error({bad_option, {origin, Origin}}).

-doc "True for a grid of this module: of squares or of hexagons.".
-spec is_grid(term()) -> boolean().
is_grid(Term) -> is_record(Term, boids_grid) orelse is_record(Term, boids_hex).

-doc """
The form of the cells: `square`, or `{hex, Orientation, Offset}` for
hexagons (see "A grid of hexagons").
""".
-spec shape(grid()) -> shape().
shape(#boids_grid{}) -> square;
shape(#boids_hex{shape = Shape}) -> Shape.

-doc "The number of cells: `{Columns, Rows}`.".
-spec size(grid()) -> {pos_integer(), pos_integer()}.
size(#boids_grid{cols = Cols, rows = Rows}) -> {Cols, Rows};
size(#boids_hex{cols = Cols, rows = Rows}) -> {Cols, Rows}.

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

-doc "The cost of a cell: a number, or `infinity` for a blocked cell and a cell outside the grid.".
-spec cost(grid(), cell()) -> float() | infinity.
cost(Grid, Cell) ->
    case inside(Grid, Cell) andalso value(Grid, Cell) of
        false -> infinity;
        Cost when Cost < 0 -> infinity;
        Cost -> Cost
    end.

-doc """
The costs of all the cells, row after row: a binary with a float of 64
bits for each cell. A blocked cell has a value less than 0: -1.0 for a
wall, and -2.0 for a see-through cell. A function that reads all the
grid (`boids_field:new/2`) uses it.
""".
-spec costs(grid()) -> binary().
costs(#boids_grid{cells = Cells}) -> Cells;
costs(#boids_hex{cells = Cells}) -> Cells.

-doc "True for a blocked cell, and for a cell outside the grid.".
-spec blocked(grid(), cell()) -> boolean().
blocked(Grid, Cell) -> cost(Grid, Cell) =:= infinity.

-doc "True when a boid with this grid can be at the position `Pos`.".
-spec walkable(grid(), vec()) -> boolean().
walkable(Grid, Pos) -> not blocked(Grid, cell(Grid, Pos)).

-doc """
True for a cell that hides what is behind it: a wall, and a cell
outside the grid. False for an open cell and for a see-through cell
(see "The cells that do not hide").
""".
-spec hides(grid(), cell()) -> boolean().
hides(Grid, Cell) ->
    case inside(Grid, Cell) of
        true -> value(Grid, Cell) =:= ?BLOCKED;
        false -> true
    end.

%% The value of a cell of the grid in the binary of the cells.
value(#boids_grid{cols = Cols, cells = Cells}, {I, J}) ->
    Offset = (J * Cols + I) * 8,
    <<_:Offset/binary, Value:64/float, _/binary>> = Cells,
    Value;
value(#boids_hex{cols = Cols, cells = Cells}, {I, J}) ->
    Offset = (J * Cols + I) * 8,
    <<_:Offset/binary, Value:64/float, _/binary>> = Cells,
    Value.

-doc """
Change cells: each one gets the cost `Cost` (a number more than 0), is
a wall (`blocked`), or is a blocked cell that does not hide
(`see_through`). The result is a new grid. A cell outside the grid, or
a bad cost, gives the error `badarg`.

The time is that of a copy of the binary of the cells (8 bytes for
each cell) and of the cells that change: a door of 80 cells in a grid
of 250 x 3,300 cells takes about 1 millisecond.
""".
-spec set_cost(grid(), [cell()], number() | blocked | see_through) -> grid().
set_cost(Grid, Cells, Cost) ->
    Good = (Cost =:= blocked orelse Cost =:= see_through orelse is_cost(Cost)) andalso is_list(Cells),
    case Good andalso lists:all(fun(Cell) -> inside(Grid, Cell) end, Cells) of
        true when Cost =:= blocked -> write(Grid, [{Cell, ?BLOCKED} || Cell <- Cells]);
        true when Cost =:= see_through -> write(Grid, [{Cell, ?SEE_THROUGH} || Cell <- Cells]);
        true -> write(Grid, [{Cell, float(Cost)} || Cell <- Cells]);
        false -> error(badarg)
    end.

is_cost(Cost) -> boids_vec:is_size(Cost) andalso Cost > 0.

inside(#boids_grid{cols = Cols, rows = Rows}, {I, J}) when is_integer(I), is_integer(J) ->
    I >= 0 andalso I < Cols andalso J >= 0 andalso J < Rows;
inside(#boids_hex{cols = Cols, rows = Rows}, {I, J}) when is_integer(I), is_integer(J) ->
    I >= 0 andalso I < Cols andalso J >= 0 andalso J < Rows;
inside(_Grid, _Cell) ->
    false.

%% Write the values of cells: one new binary, from the parts of the old
%% binary between the cells. The last value of a cell stays. The number
%% of the open cells changes only for the cells that change, so the time
%% is that of a copy of the binary, and not of a read of each cell.
write(Grid, []) ->
    Grid;
write(Grid = #boids_grid{cols = Cols, cells = Cells0, open = Open0}, Changes) ->
    {Cells, Open} = write(Cols, Cells0, Open0, Changes),
    Grid#boids_grid{cells = Cells, open = Open};
write(Grid = #boids_hex{cols = Cols, cells = Cells0, open = Open0}, Changes) ->
    {Cells, Open} = write(Cols, Cells0, Open0, Changes),
    Grid#boids_hex{cells = Cells, open = Open}.

write(Cols, Cells, Open0, Changes) ->
    Values = maps:from_list([{(J * Cols + I) * 8, Value} || {{I, J}, Value} <- Changes]),
    {Parts, From, Open} =
        lists:foldl(
            fun(Offset, {Acc, Start, Count}) ->
                <<Old:64/float>> = binary_part(Cells, Offset, 8),
                New = maps:get(Offset, Values),
                {
                    [<<New:64/float>>, binary_part(Cells, Start, Offset - Start) | Acc],
                    Offset + 8,
                    Count + is_open(New) - is_open(Old)
                }
            end,
            {[], 0, Open0},
            lists:sort(maps:keys(Values))
        ),
    Rest = binary_part(Cells, From, byte_size(Cells) - From),
    {iolist_to_binary(lists:reverse([Rest | Parts])), Open}.

is_open(Cost) when Cost > 0 -> 1;
is_open(_Blocked) -> 0.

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
                Length <- [span(Di, Dj)]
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

span(Di, Dj) when Di =:= 0; Dj =:= 0 -> 1.0;
span(_Di, _Dj) -> math:sqrt(2).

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
floats put `At` in a blocked cell, `At` is `From`, which is open. A line
in one hexagon (most steps of a boid) costs one `cell/2` and a few
operations.
""".
-spec hit(grid(), vec(), vec(), none | {vec(), vec()}) -> none | inside | {vec(), vec()}.
hit(Grid, From, To, Box) ->
    case trace(Grid, From, To, Box) of
        {At, Normal, _Blocked} -> {At, Normal};
        Other -> Other
    end.

-doc #{equiv => clear(Grid, From, To, none)}.
-spec clear(grid(), vec(), vec()) -> boolean().
clear(Grid, From, To) ->
    clear(Grid, From, To, none).

-doc """
True when the line from `From` to `To` touches no cell that hides
(`hides/2`): no wall, and no cell outside the grid. A see-through cell
does not stop the line (see "The cells that do not hide"). A line that
starts or ends in a wall is not clear, and the line does not go between
two walls that touch at a corner. With `Box`, the sides of the box
continue at the opposite sides, as with `wrap`.

This is the sight of a boid with the option `walkable`: the time is
that of `hit/4`.
""".
-spec clear(grid(), vec(), vec(), none | {vec(), vec()}) -> boolean().
clear(Grid, From, To, Box) ->
    trace(Grid, From, To, {sight, Box}) =:= none.

%% As hit/4, with the blocked cells of the contact: none, inside, or
%% {At, Normal, Blocked}. With {sight, Box}, only the walls stop the
%% line (clear/4).
trace(Grid = #boids_grid{cell_size = Side, origin = {Ox, Oy}}, From = {X0, Y0}, To = {X1, Y1}, Box) ->
    Gx = (X0 - Ox) / Side,
    Gy = (Y0 - Oy) / Side,
    Cell = {floor(Gx), floor(Gy)},
    case look(Grid, Cell, Box) of
        true ->
            inside;
        false ->
            case cell(Grid, To) of
                %% The line stays in its cell: most steps of a boid.
                Cell ->
                    none;
                _ ->
                    {Sx, Tx, Ex} = axis(Gx, (X1 - X0) / Side),
                    {Sy, Ty, Ey} = axis(Gy, (Y1 - Y0) / Side),
                    walk(Grid, Box, Cell, {Sx, Sy}, {Tx, Ty}, {Ex, Ey}, {From, To})
            end
    end;
trace(Grid = #boids_hex{layout = Layout}, From, To, Box) ->
    Cell = boids_hex:cell(Layout, From),
    case look(Grid, Cell, Box) of
        true ->
            inside;
        false ->
            case boids_hex:inside(Layout, Cell, To) of
                %% The line stays in its hexagon: most steps of a boid.
                true -> none;
                false -> cross(Grid, Box, boids_hex:line(Layout, From, To), boids_hex:axial(Layout, Cell))
            end
    end.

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

%% True for a blocked cell. With {sight, Box}, true only for a cell
%% that hides (hides/2).
look(Grid, Cell, {sight, Box}) ->
    hides(Grid, place(Grid, Cell, Box));
look(Grid, Cell, Box) ->
    blocked(Grid, place(Grid, Cell, Box)).

%% The cell of the grid at the place of a cell. With a box, a cell
%% outside the grid is the cell at its place in the box. A grid of
%% hexagons repeats only in a box of its period: there, a cell outside
%% the grid is the cell at its place in the grid, and in another box it
%% stays outside the grid, where all is blocked.
place(_Grid, Cell, none) ->
    Cell;
place(Grid = #boids_grid{}, Cell, {Min, Max}) ->
    case inside(Grid, Cell) of
        true -> Cell;
        false -> cell(Grid, boids_vec:wrap(center(Grid, Cell), Min, Max))
    end;
place(Grid = #boids_hex{cols = Cols, rows = Rows, period = Period}, Cell = {I, J}, Box) ->
    case inside(Grid, Cell) orelse Period =:= none orelse not repeats(Period, Box) of
        true -> Cell;
        false -> {mod(I, Cols), mod(J, Rows)}
    end.

%% True when a box has the size of the period, to the precision of
%% the floats.
repeats({Width, Height}, {{X0, Y0}, {X1, Y1}}) ->
    abs(X1 - X0 - Width) =< 1.0e-9 * Width andalso abs(Y1 - Y0 - Height) =< 1.0e-9 * Height.

mod(N, Size) -> ((N rem Size) + Size) rem Size.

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
nearest(#boids_grid{open = 0}, _Pos, _Box) ->
    none;
nearest(Grid = #boids_grid{cols = Cols, rows = Rows}, Pos, Box) ->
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
nearest(#boids_hex{open = 0}, _Pos, _Box) ->
    none;
nearest(Grid = #boids_hex{cols = Cols, rows = Rows}, Pos = {X, Y}, Box) ->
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
""".
-spec walls(grid(), vec(), number(), none | {vec(), vec()}) -> [vec()].
walls(Grid = #boids_grid{}, Pos = {X, Y}, Distance, Box) ->
    Own = {Bi, Bj} = cell(Grid, Pos),
    {I0, J0} = cell(Grid, {X - Distance, Y - Distance}),
    {I1, J1} = cell(Grid, {X + Distance, Y + Distance}),
    lists:usort([
        Point
     || not look(Grid, Own, Box),
        I <- lists:seq(I0, I1),
        J <- lists:seq(J0, J1),
        look(Grid, {I, J}, Box),
        {Dist, Point} <- [side(Grid, Pos, {I, J})],
        Dist =< Distance,
        %% The cells beside it, on its sides to the position.
        not nearer(Grid, Box, Pos, {I + sign(Bi - I), J}, Dist),
        not nearer(Grid, Box, Pos, {I, J + sign(Bj - J)}, Dist),
        sees(Grid, Box, Pos, {I, J})
    ]);
walls(Grid = #boids_hex{layout = Layout}, Pos = {X, Y}, Distance, Box) ->
    {I0, I1, J0, J1} = boids_hex:span(Layout, {X - Distance, Y - Distance}, {X + Distance, Y + Distance}),
    lists:usort([
        Point
     || not look(Grid, cell(Grid, Pos), Box),
        I <- lists:seq(I0, I1),
        J <- lists:seq(J0, J1),
        look(Grid, {I, J}, Box),
        {Dist, Point} <- [side(Grid, Pos, {I, J})],
        Dist =< Distance,
        not lists:any(fun(Beside) -> nearer(Grid, Box, Pos, Beside, Dist) end, boids_hex:facing(Layout, {I, J}, Pos)),
        sees(Grid, Box, Pos, {I, J})
    ]).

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
