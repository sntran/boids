-module(boids_field).
-moduledoc """
A field of directions: for each place of a grid, the direction of the
shortest way to a goal, and what that way costs. All the boids that go
to the same goals read one field, so the cost of a field does not
change with the number of the boids.

```erlang
Grid = boids_grid:from_rows([
    "..........",
    "....#.....",
    "....#.....",
    "....#....."
], #{}),
Field = boids_field:new(Grid, [{8, 3}]),
%% The way from the left goes up, around the wall.
{_, Dy} = boids_field:direction(Field, {2.5, 3.5}),
true = Dy < 0,
{+0.0, +0.0} = boids_field:direction(Field, {8.5, 3.5}),
Cost = boids_field:distance(Field, {2.5, 3.5}),
true = Cost > 6.0.
```

A world keeps fields by name (`boids:set_field/3`), and the rule `flow`
reads them: `{flow, 1.0, #{field => {named, Name}}}`.

## How a field is made

`new/2` solves the eikonal equation on the grid: the cost to the goals
grows from cell to cell by the cost of the cell, in each direction, not
only in the 8 directions from a cell to the cells around it. Thus the
directions are at each angle, and boids do not all go on the same 8
lines. `docs/fields.md` has the algorithm, its measurements and its
sources.

- The cost of a cell is the cost of the grid (`boids_grid`): a way goes
  around a region with a high cost when that costs less.
- A way does not go into a blocked cell, and it does not go between two
  blocked cells that touch at a corner.
- With more than one goal, each place has the way to the goal that
  costs the least.

`new/2` has no process and no state: call it in a process of your own
when the grid is large, and give the result to `boids:set_field/3`.

## The limit

Many goals are near the boids that go to them: the end of a queue, the
door of a room, a target that moves. With the option `limit`, the march
stops at that cost, and a place with a larger cost to all the goals
has no way: `has_way/2` is false there. The time and the size of the
field are then for the cells in the limit, and not for all the grid: on
a grid of 250 x 3,300 cells, a field with `limit => 40` takes some
milliseconds, and a field with no limit about 1 second.

- **The limit is a cost,** in the unit of `distance/2`: a way across
  one cell with the cost 1 costs 1. It is not a distance in the world:
  with cells of 0.25, `limit => 40` is 40 cells, 10 units of the world.
- **The field has only a window of the grid:** the box of the cells
  that the march reaches, and 5 cells more on each side. The march goes
  to the limit and 2 times the largest cost of its window (with the
  margin). It starts on a small window around the goals. When it comes
  near a side of that window, the side moves out, and the march starts
  again. A cell out of the window has no way.
- **Goals far apart give a large window**, up to all the grid: make a
  field for each group of goals that are near each other.
- **A large cost near the goals makes the march go farther,** because
  the largest cost counts 2 times. Walls that stop the march keep the
  window small. On the grid of 250 x 3,300 cells, banks of the cost 96
  near the goal make a field with `limit => 40` and `margin => [3, 2]`
  take 58 ms, and not 5 ms with no banks (`docs/fields.md`).
- **In the limit, a field is the field with no limit.** A position in a
  cell with a cost not more than the limit has the same `direction/2`,
  `distance/2` and `path/2` as with no limit. The march goes past the
  limit, to the limit and 2 times the largest cost: the cells beside
  the limit then have their exact cost and direction, and the mean of 4
  cells at the edge is the same. These cells have no way of their own.
  The values of a field are integers on the scale of the least cost of
  the window of the march (`docs/fields.md`): when the grid has a
  cheaper cell out of that window, the values are the same to about
  1/100,000.
- **Out of the limit, a field is a place with no way:** the direction
  is zero, and `distance/2` gives `infinity`. In a blocked cell near the
  limit, the direction goes to the nearest cell in the limit.

## The margin

The shortest way goes around a corner with no distance from it, and
along a wall. Boids that follow it touch the walls, and the boids of
all the directions come to the same corners. With the option `margin`,
the cells near a wall cost more, so a way keeps away from the walls
where it has room, and goes near a wall only where it must: through a
door of one cell, the way is the same.

- The distance to a wall is in cells, in 8 directions: a cell that
  touches a blocked cell at a side or at a corner is at 1 cell. So the
  cell across the corner of a wall costs more too, and a way goes
  around a corner at a distance. On hexagons, the distance is in rings
  of hexagons: a neighbor of a blocked cell is at 1 ring.
- The sides of the grid are walls for the margin, because a place
  outside the grid is blocked (`boids_grid`).
- The cost of the grid is multiplied: a cell with the cost 2 at 1 cell
  from a wall, with `[3, 2]`, has the cost 6.
- A goal cell near a wall has the margin too. The value of a goal is 0
  with each cost, so only the cells around it change.
- `distance/2` then gives the cost with the margin, which is more than
  the length of the way.

## What the functions give

- `direction/2`: a vector of length 1 down the costs, or zero at a goal
  and in a place with no way to a goal. In a blocked cell, it is the
  direction out of the wall.
- `distance/2`: the cost of the way to the nearest goal, or `infinity`.
  A way across one cell with the cost 1 costs 1: with costs of 1, the
  cost is the length of the way in cells, so multiply it by
  `boids_grid:cell_size/1` for a length. It is not exactly the cost of
  the shortest way: on a grid, it is some percent more
  (`docs/fields.md`).
- `path/2`: the points of the way from a position to a goal.
- `has_way/2`: true when a position is in an open cell with a way to a
  goal, in the limit.

The data of a field are two binaries, one with the costs and one with
the directions. A binary of more than 64 bytes is not copied from
process to process: all the processes with the same field share one
copy.

**A field has two dimensions**, as a grid has.

## A field on hexagons

On a grid of hexagons (`boids_grid:shape/1`), a field has a solver of
its own: a march on the triangles between the centers of three
neighbors (the method of Kimmel and Sethian, with the unfolded triangles
beside the walls), with the same rules as on squares: the integers, the
buckets, the start, the margin and the limit. The functions are the
same, and a field on squares does not change.

```erlang
Map = boids_grid:from_rows([
    "..........",
    "...####...",
    "......#...",
    ".........."
], #{shape => {hex, pointy, odd}}),
Ways = boids_field:new(Map, [{8, 2}]),
Start = boids_grid:center(Map, {1, 2}),
true = boids_field:distance(Ways, Start) > 7.0,
[Start | _] = boids_field:path(Ways, Start).
```

- **The unit is the width of a hexagon** (`boids_grid:cell_size/1`): a
  way across one hexagon with the cost 1 costs 1. `size/1`, `cell_size/1`
  and `origin/1` are those of the grid.
- **The value of a cell** comes from the triangle of the least value:
  the cell and two neighbors that are neighbors too. Beside a blocked
  cell, a triangle with the blocked cell as a corner unfolds: its
  corners are then the cell, the open neighbor, and the cell across the
  blocked corner, and its cost is the larger of the costs of the cell
  and of the open neighbor. In open land, the value is the straight distance to
  the goal, to 0.8 % at each angle, and beside a wall at each angle, to
  0.93 %.
- **The options are in rings of hexagons:** `exact` is the number of
  rings around a goal that start with the exact distance, and `margin`
  multiplies the cost of a cell by the number of its ring from a wall
  (a neighbor of a blocked cell or of a side of the grid is at 1 ring).
  `limit` is a cost, as on squares.
- **The direction at a position** is the mean of the directions of the
  3 hexagons whose centers make the triangle around the position, each
  with its weight (barycentric). Near a wall (a neighbor of the hexagon
  of the position has no way), it goes to the center of the next cell of
  the way: of the cells with a smaller value at 45 degrees or less from
  the direction of the cell, the one with the steepest way down (a
  neighbor, or the cell across a corner when the two neighbors beside
  that corner have a way). So a way along a wall goes straight. In a
  blocked hexagon, it goes to the nearest hexagon with a way at 3 rings
  or less.
- **The ways are near the shortest ways:** on maps with random walls,
  the cost of `distance/2` is 1.5 % more than the cost of the shortest
  way on average, and `path/2` is 2.1 % longer. Around a corner of a
  wall, a way loses up to about a width, as on squares. So "at most
  5 %" is for each way 5 % of its length and 1 width more. On 1,600
  maps, each cost was in that bound, and 3 of 15,017 ways of `path/2`
  were not, by 1.23 widths at most (`docs/fields.md`).
- **The time:** a field on the map of 61 x 59 hexagons of issue 19 takes
  about 3 milliseconds, against 46 milliseconds on squares of 0.25 of
  the width of a hexagon. A field of 200 x 200 hexagons takes about 1.3
  times the time of 200 x 200 squares.
""".

-export([new/2, new/3, is_field/1]).
-export([size/1, cell_size/1, origin/1, goals/1]).
-export([direction/2, distance/2, has_way/2, path/2]).
-export([straight/2]).

-export_type([field/0]).

-record(boids_field, {
    cell_size :: float(),
    origin :: {float(), float()},
    %% The size of the grid.
    grid :: {pos_integer(), pos_integer()},
    %% The window: the cells of the grid that the field has. First is
    %% the cell at its corner, and Cols and Rows its size. With no
    %% limit, the window is all the grid.
    first :: {non_neg_integer(), non_neg_integer()},
    cols :: pos_integer(),
    rows :: pos_integer(),
    %% A cell with a larger cost to a goal has no way.
    limit :: float() | infinity,
    goals :: [boids_grid:cell()],
    %% The scale of the values: the least cost of an open cell of the
    %% window of the march. That window has the window of the field, and
    %% can have more cells (window/5).
    least :: float(),
    %% The cost to the nearest goal for each cell of the window, row
    %% after row, as a float of 32 bits. A cell with no way has -1.0. A
    %% cell beside the limit has its cost, which is larger than the
    %% limit.
    costs :: binary(),
    %% The direction of each cell of the window: two signed bytes, a
    %% vector of the length 127. A goal has 0 and 0. A blocked cell has
    %% -128 and -128, and an open cell with no way has -128 and 0.
    dirs :: binary()
}).

-opaque field() :: #boids_field{} | boids_hex_field:field().
-type cell() :: boids_grid:cell().
-type vec() :: {number(), number()}.

%% The calculation has integers: a cost of 1 (the least cost of the
%% window of the march) is 2^16. The values are in an atomics, which is
%% the only array of Erlang that a function can change in constant time.
-define(ONE, 65536).
%% The value of a cell with no way (yet).
-define(FAR, (1 bsl 59)).
%% A bucket has the cells with a value in one half of the least cost.
-define(SHIFT, 15).
%% The largest number of the cells of the start, for all the goals.
-define(START, 16384).
%% The number of buckets that `next/3` examines one after the other.
-define(NEAR, 64).

%% The first byte of the direction of a cell with no way, in the
%% binary: a blocked cell has it two times.
-define(NONE, -128).
%% The largest distance, in cells on each axis, from a blocked cell to
%% the cell where `direction/2` leads a boid out.
-define(OUT, 3).
%% The length of a step of `path/2`, in cells.
-define(STEP, 0.5).

-doc #{equiv => new(Grid, Goals, #{})}.
-spec new(boids_grid:grid(), [cell()]) -> field().
new(Grid, Goals) ->
    new(Grid, Goals, #{}).

-doc """
Make the field of the ways to the goals: a list of one or more open
cells of the grid. The options (a map, or a list of `{Key, Value}`):

| Option | Default | Description |
|---|---|---|
| `exact` | `8` | The cells at this number of cells or less from a goal, on each axis, start with the exact distance to it, when the straight line to the goal is in open cells of one cost. With `0`, only the goal has its exact cost. With many goals, the number is smaller: the cells of the start are 16,384 at most. |
| `margin` | `[]` | A higher cost for the open cells near a wall: a list of numbers from 1. With `[3, 2]`, the cost of a cell at 1 cell from a blocked cell is multiplied by 3, and at 2 cells by 2. See "The margin". |
| `limit` | `infinity` | The largest cost of a way: a number more than 0, in the unit of `distance/2`. A place with a larger cost to the goals has no way, and the field has only a window of the grid around the goals. See "The limit". |

A goal that is not an open cell of the grid gives the error
`{bad_option, {goals, Goal}}`. A value that is not a grid gives the
error `badarg`. On a grid of hexagons, `exact` and `margin` are in rings
of hexagons (see "A field on hexagons").

The time is in proportion to the number of the cells of the window:
with no limit, all the cells of the grid. A grid of 200 x 200 cells
takes about 40 milliseconds, and a grid of 1,000 x 1,000 cells more
than 1 second (`docs/fields.md`). With `limit => 40`, a field takes
some milliseconds on each grid, when the cells near the goals have
small costs. A large cost near the goals makes the march go farther
(see "The limit").
""".
-spec new(boids_grid:grid(), [cell()], map() | [{atom(), term()}]) -> field().
new(Grid, Goals0, Opts0) ->
    boids_grid:is_grid(Grid) orelse error(badarg),
    Opts = boids_boid:to_map(Opts0),
    [error({bad_option, {Key, Value}}) || Key := Value <- Opts, not lists:member(Key, [exact, margin, limit])],
    Exact = maps:get(exact, Opts, 8),
    is_integer(Exact) andalso Exact >= 0 orelse error({bad_option, {exact, Exact}}),
    Margin = maps:get(margin, Opts, []),
    is_list(Margin) andalso lists:all(fun(Factor) -> boids_vec:is_size(Factor) andalso Factor >= 1 end, Margin) orelse
        error({bad_option, {margin, Margin}}),
    Limit = maps:get(limit, Opts, infinity),
    Limit =:= infinity orelse (boids_vec:is_size(Limit) andalso Limit > 0) orelse
        error({bad_option, {limit, Limit}}),
    is_list(Goals0) andalso Goals0 =/= [] orelse error({bad_option, {goals, Goals0}}),
    [error({bad_option, {goals, Goal}}) || Goal <- Goals0, not open(Grid, Goal)],
    Goals = lists:usort(Goals0),
    Reach = min(Exact, (trunc(math:sqrt(?START div length(Goals))) - 1) div 2),
    case boids_grid:shape(Grid) of
        square -> new(Grid, Goals, Limit, Margin, Reach);
        _Hex -> boids_hex_field:new(Grid, Goals, Limit, Margin, Reach)
    end.

new(Grid, Goals, Limit, Margin, Reach) ->
    {Corner, {Cols, Rows}, Ix, Field = {_, _, _, _, _, Least, _}} = window(Grid, Goals, Limit, Margin, Reach),
    {CostsOut, DirsOut} = cells(Ix, Cols, Rows, Cols, Field, <<>>, <<>>),
    #boids_field{
        cell_size = boids_grid:cell_size(Grid),
        origin = boids_grid:origin(Grid),
        grid = boids_grid:size(Grid),
        first = Corner,
        cols = Cols,
        rows = Rows,
        limit = limit(Limit),
        goals = Goals,
        least = Least,
        costs = CostsOut,
        dirs = DirsOut
    }.

open(Grid, Cell = {I, J}) when is_integer(I), is_integer(J) -> not boids_grid:blocked(Grid, Cell);
open(_Grid, _Cell) -> false.

limit(infinity) -> infinity;
limit(Limit) -> float(Limit).

%% The bucket of the value where the march stops.
key(infinity) -> infinity;
key(Stop) -> Stop bsr ?SHIFT.

%% The window of the field and the values of the march: {Corner, Size,
%% Ix, Field}. Corner is the cell at the corner of the window, and Size
%% its columns and rows. Field has the values of the march (field/7), and
%% Ix is the index of Corner in them, for cells/7.
%%
%% With no limit, the window is all the grid, and the march does not
%% stop.
window(Grid, Goals, infinity, Margin, Reach) ->
    {Cols, Rows} = boids_grid:size(Grid),
    {Costs, Least} = costs(Grid, Cols),
    Field = field(Goals, {0, 0}, {Cols, Rows}, margin(Costs, Margin, Cols + 2), Least, infinity, Reach),
    {{0, 0}, {Cols, Rows}, Cols + 4, Field};
window(Grid, Goals, Limit, Margin, Reach) ->
    %% The first window: the cells that a straight line from a goal can
    %% reach, in cells with the cost of the goal and the largest factor
    %% of the margin.
    Cost = lists:min([boids_grid:cost(Grid, Goal) || Goal <- Goals]),
    Far = ceil((Limit + 2 * lists:max([1 | Margin]) * Cost) / Cost) + ?OUT + 2,
    grow(Grid, Goals, Limit, Margin, Reach, [Far, Far, Far, Far], true).

%% March on a window of the grid. Reaches are the numbers of the cells
%% from the goals to the sides of the window: left, top, right and
%% bottom. First is true before the first march.
%%
%% The march stops at Stop: the limit and 2 times the largest cost of
%% the window. A cell out of the window is a wall for the march, so a
%% value in the window is not less than the value of the cell on all the
%% grid. The check: each cell with a value of not more than Stop has
%% ?OUT + 2 cells or more between it and each side of the window that is
%% not a side of the grid. When the check passes, each cell with a value
%% of not more than Stop on all the grid is in the inner part of the
%% window (with ?OUT + 2 cells or more to those sides), with the same
%% value.
%%
%% The reason: think that this is false, and take the cell with the
%% least value on all the grid for which it is false. Most cells get
%% their values from their neighbors with smaller values (solve/4).
%% These neighbors are in the inner part, with their values of all the
%% grid. Thus the cell is in the window, and it has its value of all the
%% grid. A cell of the start can have its value from a goal: the cost of
%% a straight line in cells with the cost of the goal. If that line goes
%% out of the window, the cell of the line at the side of the window has
%% a smaller value, and it is out of the inner part: this is not
%% possible. Thus the cell is in the window, with its value. In each
%% case, the cell has a value of not more than Stop in the window, and
%% it is out of the inner part: the check finds it.
%%
%% The cells beside a cell in the limit are then in the inner part, so
%% the largest cost of the window is not less than their costs, and they
%% have their values.
%%
%% A value grows by the least cost or more from cell to cell. Thus a
%% side at Far cells or more from the goals passes the check. Far
%% changes when a larger window has a larger cost or a smaller least
%% cost.
grow(Grid, Goals, Limit, Margin, Reach, Reaches, First) ->
    {GridCols, GridRows} = boids_grid:size(Grid),
    {Is, Js} = lists:unzip(Goals),
    [Left, Top, Right, Bottom] = Reaches,
    Window = {I0, J0, I1, J1} = {
        max(0, lists:min(Is) - Left),
        max(0, lists:min(Js) - Top),
        min(GridCols - 1, lists:max(Is) + Right),
        min(GridRows - 1, lists:max(Js) + Bottom)
    },
    Inner = [I0 > 0, J0 > 0, I1 < GridCols - 1, J1 < GridRows - 1],
    {Corner, Size, Costs, Least} = rectangle(Grid, Window, Margin),
    Most = lists:max(tuple_to_list(Costs)) / ?ONE * Least,
    Stop = round((Limit + 2 * Most) / Least * ?ONE),
    Far = ceil(Stop / ?ONE) + ?OUT + 2,
    %% Before the first march, a side at more than half of Far goes to
    %% Far. When the march passes the check, the window at Far costs
    %% only the costs of more cells, as the march has the same cells.
    %% When the march fails the check, all its work is lost: in open
    %% land, it fails.
    case [lift(First andalso In, R, Far) || {In, R} <- lists:zip(Inner, Reaches)] of
        Reaches ->
            Field = {_, _, Width, _, _, _, _} = field(Goals, Corner, Size, Costs, Least, Stop, Reach),
            case check(Field, Size, Inner, Reaches, Far) of
                {box, {A0, B0, A1, B1}} ->
                    {{I0 + A0 - 1, J0 + B0 - 1}, {A1 - A0 + 1, B1 - B0 + 1}, B0 * Width + A0 + 1, Field};
                More ->
                    grow(Grid, Goals, Limit, Margin, Reach, More, false)
            end;
        Wider ->
            grow(Grid, Goals, Limit, Margin, Reach, Wider, First)
    end.

lift(true, Reach, Far) when Reach < Far, 2 * Reach >= Far -> Far;
lift(_Inner, Reach, _Far) -> Reach.

%% The check of a march. When it passes: {box, Box}, the window of the
%% field as its first and last column and row in the window of the march
%% (the first column is 1). It is the box of the cells with a value of
%% not more than Stop, and ?OUT + 2 cells more on each side, in the grid.
%% The check tells that it is in the window of the march. When the check
%% fails: the reaches of the next window.
%%
%% A side that fails the check moves out. An estimate: from a cell with
%% the value Value, the march can go (Stop - Value) / Least cells more.
%% The side moves out by that from the least value near it, and ?OUT +
%% 2 cells more. The reach of the side becomes 2 times larger or more,
%% so the marches are few, and not more than Far.
check({Values, _, Width, _, _, _, Stop}, {Cols, Rows}, Inner, Reaches, Far) ->
    %% The box of the cells with a value of not more than Stop: its
    %% first and last column and row.
    Row = fun(N) -> {N * Width + 2, 1, Cols} end,
    Upper = first(Values, Row, 1, 1, Stop),
    Lower = first(Values, Row, Rows, -1, Stop),
    Column = fun(N) -> {Upper * Width + N + 1, Width, Lower - Upper + 1} end,
    West = first(Values, Column, 1, 1, Stop),
    East = first(Values, Column, Cols, -1, Stop),
    Band = ?OUT + 2,
    Rooms = [West - 1, Upper - 1, Cols - East, Rows - Lower],
    Bands = [
        [Column(N) || N <- lists:seq(1, min(Band, Cols))],
        [Row(N) || N <- lists:seq(1, min(Band, Rows))],
        [Column(N) || N <- lists:seq(max(1, Cols - Band + 1), Cols)],
        [Row(N) || N <- lists:seq(max(1, Rows - Band + 1), Rows)]
    ],
    Sides = lists:zip3(Inner, Rooms, lists:zip(Reaches, Bands)),
    case [side(In, Room, R, Lines, Values, Stop, Far) || {In, Room, {R, Lines}} <- Sides] of
        Reaches ->
            {box, {max(1, West - Band), max(1, Upper - Band), min(Cols, East + Band), min(Rows, Lower + Band)}};
        More ->
            More
    end.

%% The reach of a side of the window for the next march. Inner is false
%% at a side of the grid, and Room is the number of the cells between
%% the box and the side. Lines are the cells near the side.
side(true, Room, Reach, Lines, Values, Stop, Far) when Room < ?OUT + 2 ->
    Value = lists:min([least(Values, Ix, Step, Count, ?FAR) || {Ix, Step, Count} <- Lines]),
    min(Far, max(2 * Reach, Reach + ceil((Stop - Value) / ?ONE) + ?OUT + 2));
side(_Inner, _Room, Reach, _Lines, _Values, _Stop, _Far) ->
    Reach.

%% The first line of cells from the line N, in the direction Next, with
%% a value of not more than Stop. Line gives the first cell of a line,
%% the step from cell to cell, and the number of the cells. Each window
%% has such a line: the goals have the value 0.
first(Values, Line, N, Next, Stop) ->
    {Ix, Step, Count} = Line(N),
    case reached(Values, Ix, Step, Count, Stop) of
        true -> N;
        false -> first(Values, Line, N + Next, Next, Stop)
    end.

reached(_Values, _Ix, _Step, 0, _Stop) ->
    false;
reached(Values, Ix, Step, Count, Stop) ->
    atomics:get(Values, Ix) =< Stop orelse reached(Values, Ix + Step, Step, Count - 1, Stop).

%% The least value of a line of cells.
least(_Values, _Ix, _Step, 0, Least) ->
    Least;
least(Values, Ix, Step, Count, Least) ->
    least(Values, Ix + Step, Step, Count - 1, min(Least, atomics:get(Values, Ix))).

%% The costs of a rectangle of the grid, {I0, J0, I1, J1}: a tuple with
%% one more cell on each side, as costs/2 gives. The margin of a cell
%% needs the walls near it: the margin is calculated on a rectangle with
%% length(Margin) cells more on each side, and the cells of the window
%% are taken from it. A cell of the grid out of the window is a wall for
%% the march.
rectangle(Grid, Window = {I0, J0, I1, J1}, Margin) ->
    {GridCols, GridRows} = boids_grid:size(Grid),
    M = length(Margin),
    Large = {E0, F0, E1, F1} = {max(0, I0 - M), max(0, J0 - M), min(GridCols - 1, I1 + M), min(GridRows - 1, J1 + M)},
    Cells = boids_grid:costs(Grid),
    Width = E1 - E0 + 1,
    Parts = [binary_part(Cells, (J * GridCols + E0) * 8, Width * 8) || J <- lists:seq(F0, F1)],
    Least = lists:min([Cost || Part <- Parts, <<Cost:64/float>> <= Part, Cost > 0]),
    Border = lists:duplicate(Width + 2, 0),
    Rows = [[0 | [fixed(Cost, Least) || <<Cost:64/float>> <= Part]] ++ [0] || Part <- Parts],
    Costs = margin(list_to_tuple(lists:append([Border | Rows] ++ [Border])), Margin, Width + 2),
    {{I0, J0}, {I1 - I0 + 1, J1 - J0 + 1}, inner(Costs, Large, Window), Least}.

%% The costs of the window from the costs of the larger rectangle. With
%% no margin, the two are the same.
inner(Costs, Window, Window) ->
    Costs;
inner(Costs, {E0, F0, E1, _F1}, {I0, J0, I1, J1}) ->
    Width = E1 - E0 + 3,
    Edge = lists:duplicate(I1 - I0 + 3, 0),
    Rows = [
        [0 | [element((J - F0 + 1) * Width + I - E0 + 2, Costs) || I <- lists:seq(I0, I1)]] ++ [0]
     || J <- lists:seq(J0, J1)
    ],
    list_to_tuple(lists:append([Edge | Rows] ++ [Edge])).

%% The march on a window: the values of its cells from the goals, as
%% cells/7 needs them. Corner is the cell at the corner of the window.
field(Goals, {I0, J0}, {Cols, Rows}, Costs, Least, Stop, Reach) ->
    Width = Cols + 2,
    Values = atomics:new(Width * (Rows + 2), [{signed, true}]),
    fill(Values, Width * (Rows + 2)),
    Start = lists:foldl(
        fun nearest/2,
        #{},
        [Cell || {I, J} <- Goals, Cell <- sight((J - J0 + 1) * Width + I - I0 + 2, Reach, Costs, Width)]
    ),
    Buckets = maps:fold(fun(Ix, Cell, Acc) -> start(Ix, Cell, Acc, Values) end, #{}, Start),
    march(0, Buckets, Values, Costs, Width, key(Stop)),
    %% The largest value of the start: a cell with a larger value is
    %% not a cell of the start.
    Top = lists:max([Value || {Value, _To} <- maps:values(Start)]),
    {Values, Costs, Width, Start, Top, Least, Stop}.

%% The costs of the cells as a tuple of integers, with one more cell on
%% each side of the grid: a blocked cell and a cell of the border have
%% 0. A function reads a tuple in constant time, and the border removes
%% the test of the sides. The index of the cell {I, J} is
%% (J + 1) * (Cols + 2) + I + 2.
costs(Grid, Cols) ->
    Cells = boids_grid:costs(Grid),
    Least = lists:min([Cost || <<Cost:64/float>> <= Cells, Cost > 0]),
    Border = lists:duplicate(Cols + 2, 0),
    Size = Cols * 8,
    Rows = [[0 | [fixed(Cost, Least) || <<Cost:64/float>> <= Row]] ++ [0] || <<Row:Size/binary>> <= Cells],
    {list_to_tuple(lists:append([Border | Rows] ++ [Border])), Least}.

%% Most grids have one cost: that cost needs no calculation.
fixed(Least, Least) -> ?ONE;
fixed(Cost, Least) when Cost > 0 -> round(Cost / Least * ?ONE);
fixed(_Blocked, _Least) -> 0.

%% The costs with the option margin: the cost of an open cell near a
%% wall is multiplied by the number of its distance. The walls are the
%% cells with the cost 0: the blocked cells, and the border.
margin(Costs, [], _Width) ->
    Costs;
margin(Costs, Margin, Width) ->
    Walls = [Ix || Ix <- lists:seq(1, tuple_size(Costs)), element(Ix, Costs) =:= 0],
    Factors = layers(Walls, Margin, Costs, Width, #{}),
    list_to_tuple([
        round(Cost * maps:get(Ix, Factors, 1))
     || {Ix, Cost} <- lists:enumerate(tuple_to_list(Costs))
    ]).

%% The cells at one more cell from the walls: the open cells around the
%% cells of the last distance (in 8 directions) that have no number
%% yet. They get the next number of the margin. A step from a cell of
%% the border can come to another cell of the border, and to no open
%% cell that is not beside it.
layers(_From, [], _Costs, _Width, Factors) ->
    Factors;
layers(From, [Factor | Margin], Costs, Width, Factors) ->
    Next = lists:usort([
        To
     || Ix <- From,
        Step <- [-Width - 1, -Width, 1 - Width, -1, 1, Width - 1, Width, Width + 1],
        To <- [Ix + Step],
        To >= 1,
        To =< tuple_size(Costs),
        element(To, Costs) =/= 0,
        not is_map_key(To, Factors)
    ]),
    layers(Next, Margin, Costs, Width, maps:merge(Factors, maps:from_keys(Next, Factor))).

fill(_Values, 0) ->
    ok;
fill(Values, Ix) ->
    atomics:put(Values, Ix, ?FAR),
    fill(Values, Ix - 1).

%% The two binaries of a field, cell after cell and row after row: the
%% cost and the direction of each cell of a rectangle of the window of
%% the march, from the cell Ix. Cols is the number of the columns of the
%% rectangle, Left the number of the cells of the row that stay, and
%% Rows the number of the rows that stay.
cells(_Ix, 0, 1, _Cols, _Field, CostsOut, DirsOut) ->
    {CostsOut, DirsOut};
cells(Ix, 0, Rows, Cols, Field = {_, _, Width, _, _, _, _}, CostsOut, DirsOut) ->
    cells(Ix + Width - Cols, Cols, Rows - 1, Cols, Field, CostsOut, DirsOut);
cells(Ix, Left, Rows, Cols, Field = {Values, Costs, Width, Start, Top, Least, Stop}, CostsOut, DirsOut) ->
    %% A value after the stop of the march is not the solution: the cell
    %% has no way.
    Value =
        case atomics:get(Values, Ix) of
            Large when Large > Stop -> ?FAR;
            Small -> Small
        end,
    {Dx, Dy} = down(Ix, Value, Values, Costs, Width, Start, Top),
    cells(
        Ix + 1,
        Left - 1,
        Rows,
        Cols,
        Field,
        <<CostsOut/binary, (cost(Value, Least)):32/float>>,
        <<DirsOut/binary, Dx:8/signed, Dy:8/signed>>
    ).

%% The value of a cell as a cost of the grid.
cost(?FAR, _Least) -> -1.0;
cost(Value, Least) -> Value / ?ONE * Least.

%% --- The start: the cells near a goal ---------------------------------
%%
%% The equation has its largest error at a goal, where the costs go out
%% in all the directions from one point. Where the straight line from a
%% cell to a goal is in open cells of one cost, the cost of the cell is
%% known: the distance multiplied by that cost. The cells near a goal
%% with such a line start with it.

%% The cells of the start of one goal: [{Ix, {Value, To}}], with the
%% value of the cell, and the direction from the cell to the goal.
sight(Goal, Reach, Costs, Width) ->
    Cost = element(Goal, Costs),
    [
        {Goal + Dj * Width + Di, {round(Cost * math:sqrt(Di * Di + Dj * Dj)), {-Di, -Dj}}}
     || Sx <- [-1, 1], Sy <- [-1, 1], {Di, Dj} <- quarter(Goal, Cost, Sx, Sy, 0, Reach, Reach, Costs, Width)
    ].

%% One quarter of the square around a goal, row after row from the
%% goal: the cells {Di, Dj} where all the cells of the rectangle between
%% the cell and the goal have the cost of the goal. The straight line to
%% the goal is in that rectangle. A cell of the border has the cost 0,
%% so the rows and the cells stop at the sides of the grid.
quarter(_Row, _Cost, _Sx, _Sy, Dj, _Far, Reach, _Costs, _Width) when Dj > Reach ->
    [];
quarter(Row, Cost, Sx, Sy, Dj, Far, Reach, Costs, Width) ->
    case run(Row, Cost, Sx, 0, Far, Costs) of
        0 ->
            [];
        Count ->
            [{Sx * Di, Sy * Dj} || Di <- lists:seq(0, Count - 1)] ++
                quarter(Row + Sy * Width, Cost, Sx, Sy, Dj + 1, Count - 1, Reach, Costs, Width)
    end.

%% The number of the cells of a row with the cost of the goal, from the
%% column of the goal, to the cell Far.
run(Row, Cost, Sx, Di, Far, Costs) when Di =< Far, element(Row + Sx * Di, Costs) =:= Cost ->
    run(Row, Cost, Sx, Di + 1, Far, Costs);
run(_Row, _Cost, _Sx, Di, _Far, _Costs) ->
    Di.

%% Two goals can give a value to the same cell: the smaller value stays.
nearest({Ix, Cell}, Start) ->
    case Start of
        #{Ix := Other} when Other =< Cell -> Start;
        _ -> Start#{Ix => Cell}
    end.

start(Ix, {Value, _To}, Buckets, Values) ->
    atomics:put(Values, Ix, Value),
    push(Value bsr ?SHIFT, Ix, Buckets).

%% --- The march: the values go out from the goals -----------------------
%%
%% The equation is |grad T| = cost. The value of a cell comes from the
%% smaller neighbor of each axis (solve/4), so a value never comes from
%% a larger value, as in the algorithm of Dijkstra. A heap is slow in
%% Erlang. A bucket has the cells with a value in one half of the least
%% cost, and the buckets go in their order. A cell that gets a smaller
%% value goes in the bucket of that value again: the values come to the
%% solution of the equation, the same as fast marching gives.

%% The march stops after the bucket Stop: each value in that bucket and
%% before it is the solution. With no limit, Stop is infinity, which is
%% larger than each number.
march(Key, _Buckets, _Values, _Costs, _Width, Stop) when Key > Stop ->
    ok;
march(Key, Buckets, Values, Costs, Width, Stop) ->
    case Buckets of
        #{Key := Cells} ->
            %% A cell can go in this bucket during the work: do the
            %% bucket again.
            Rest = relax(lists:reverse(Cells), Key, maps:remove(Key, Buckets), Values, Costs, Width),
            march(Key, Rest, Values, Costs, Width, Stop);
        _ when map_size(Buckets) =:= 0 ->
            ok;
        _ ->
            march(next(Key + 1, Buckets, ?NEAR), Buckets, Values, Costs, Width, Stop)
    end.

%% The next bucket with cells. Most times it is one of the buckets after
%% this one. With costs that are very different, the next bucket can be
%% far: then it is the bucket with the least key.
next(Key, Buckets, _Tries) when is_map_key(Key, Buckets) -> Key;
next(_Key, Buckets, 0) -> lists:min(maps:keys(Buckets));
next(Key, Buckets, Tries) -> next(Key + 1, Buckets, Tries - 1).

relax([Ix | Cells], Key, Buckets0, Values, Costs, Width) ->
    case atomics:get(Values, Ix) of
        Value when Value bsr ?SHIFT =:= Key ->
            Buckets1 = update(Value, Ix + 1, Buckets0, Values, Costs, Width),
            Buckets2 = update(Value, Ix - 1, Buckets1, Values, Costs, Width),
            Buckets3 = update(Value, Ix + Width, Buckets2, Values, Costs, Width),
            Buckets4 = update(Value, Ix - Width, Buckets3, Values, Costs, Width),
            relax(Cells, Key, Buckets4, Values, Costs, Width);
        _Smaller ->
            %% The cell got a smaller value after: it is in the bucket
            %% of that value.
            relax(Cells, Key, Buckets0, Values, Costs, Width)
    end;
relax([], _Key, Buckets, _Values, _Costs, _Width) ->
    Buckets.

%% Calculate the value of a cell beside a cell with the value From. A
%% cell with a value that is not larger than From gets nothing from it.
update(From, Ix, Buckets, Values, Costs, Width) ->
    case element(Ix, Costs) of
        %% A blocked cell.
        0 ->
            Buckets;
        Cost ->
            case atomics:get(Values, Ix) of
                Old when Old =< From -> Buckets;
                Old -> lower(Old, solve(Ix, Cost, Values, Width), Ix, Buckets, Values)
            end
    end.

%% Each smaller value is a change, also a very small one. The values then
%% come to the one solution of the equations, in each order of the
%% cells. A small change that is not taken leaves an error, and the
%% error grows along a long way.
lower(Old, New, _Ix, Buckets, _Values) when New >= Old ->
    Buckets;
lower(_Old, New, Ix, Buckets, Values) ->
    atomics:put(Values, Ix, New),
    push(New bsr ?SHIFT, Ix, Buckets).

push(Key, Ix, Buckets) ->
    case Buckets of
        #{Key := Cells} -> Buckets#{Key := [Ix | Cells]};
        _ -> Buckets#{Key => [Ix]}
    end.

%% The value of a cell from the smaller neighbor of each axis, A and B
%% (A is the smaller of the two): the solution T of
%% (T - A)^2 + (T - B)^2 = Cost^2. When B is too large for that, the
%% value comes from A alone: A + Cost.
solve(Ix, Cost, Values, Width) ->
    X = min(atomics:get(Values, Ix - 1), atomics:get(Values, Ix + 1)),
    Y = min(atomics:get(Values, Ix - Width), atomics:get(Values, Ix + Width)),
    A = min(X, Y),
    case max(X, Y) - A of
        Gap when Gap >= Cost -> A + Cost;
        Gap -> A + (Gap + trunc(math:sqrt(2.0 * Cost * Cost - 1.0 * Gap * Gap))) div 2
    end.

%% --- The directions ---------------------------------------------------

%% The direction of a cell, as it is in the binary.
%%
%% A cell that has its value of the start goes straight to its goal.
%% Each other cell goes down the values: on each axis, the slope to the
%% smaller neighbor, when it is smaller than the cell. These are the
%% neighbors that gave the cell its value (solve/4). A blocked cell has
%% no value, so a direction does not go into a wall.
down(Ix, ?FAR, _Values, Costs, _Width, _Start, _Top) when element(Ix, Costs) =:= 0 ->
    {?NONE, ?NONE};
down(_Ix, ?FAR, _Values, _Costs, _Width, _Start, _Top) ->
    {?NONE, 0};
down(_Ix, 0, _Values, _Costs, _Width, _Start, _Top) ->
    {0, 0};
down(Ix, Value, Values, Costs, Width, Start, Top) ->
    case Value =< Top andalso Start of
        #{Ix := {Value, To}} ->
            bytes(To);
        _ ->
            Gx = slope(Value, atomics:get(Values, Ix - 1), atomics:get(Values, Ix + 1)),
            Gy = slope(Value, atomics:get(Values, Ix - Width), atomics:get(Values, Ix + Width)),
            bytes(corner(Gx, Gy, Ix, Costs, Width))
    end.

%% A direction as two signed bytes: a vector of the length 127.
bytes({Gx, Gy}) ->
    Length = math:sqrt(Gx * Gx + Gy * Gy),
    {round(127 * Gx / Length), round(127 * Gy / Length)}.

%% The slope of one axis: more than 0 when the way is to the neighbor
%% More (the next cell of the axis), less than 0 to the neighbor Less.
slope(Value, Less, More) when Less =< More, Less < Value -> Less - Value;
slope(Value, _Less, More) when More < Value -> Value - More;
slope(_Value, _Less, _More) -> 0.

%% A direction between two axes goes across the corner of the cell at
%% that side. When that cell is blocked, the direction goes along the
%% axis with the larger slope: a way does not cut the corner of a
%% blocked cell.
corner(Gx, Gy, Ix, Costs, Width) when Gx =/= 0, Gy =/= 0 ->
    case element(Ix + sign(Gx) + sign(Gy) * Width, Costs) of
        0 when abs(Gx) >= abs(Gy) -> {Gx, 0};
        0 -> {0, Gy};
        _Open -> {Gx, Gy}
    end;
corner(Gx, Gy, _Ix, _Costs, _Width) ->
    {Gx, Gy}.

sign(N) when N > 0 -> 1;
sign(_N) -> -1.

%% --- What a field is ----------------------------------------------------

-doc "True for a field of this module: on a grid of squares or of hexagons.".
-spec is_field(term()) -> boolean().
is_field(Term) -> is_record(Term, boids_field) orelse boids_hex_field:is_field(Term).

-doc "The number of cells of the grid of the field: `{Columns, Rows}`.".
-spec size(field()) -> {pos_integer(), pos_integer()}.
size(#boids_field{grid = Size}) -> Size;
size(Field) -> boids_hex_field:size(Field).

-doc "The side of a cell. For hexagons, the width of a hexagon (`boids_grid:cell_size/1`).".
-spec cell_size(field()) -> float().
cell_size(#boids_field{cell_size = Side}) -> Side;
cell_size(Field) -> boids_hex_field:cell_size(Field).

-doc "The corner of the cell `{0, 0}`. For hexagons, the origin of the grid (`boids_grid:origin/1`).".
-spec origin(field()) -> {float(), float()}.
origin(#boids_field{origin = Origin}) -> Origin;
origin(Field) -> boids_hex_field:origin(Field).

-doc "The goals of the field: its cells, in their order.".
-spec goals(field()) -> [cell()].
goals(#boids_field{goals = Goals}) -> Goals;
goals(Field) -> boids_hex_field:goals(Field).

%% --- The reads ----------------------------------------------------------

-doc """
The direction of the way to the nearest goal at a position: a vector of
length 1, or zero. What it is in each kind of place:

| The position is in | The direction |
|---|---|
| the cell of a goal | Zero: the boid is there. |
| an open cell with a way to a goal | The direction of the way (see below). |
| an open cell with no way to a goal, or out of the limit | Zero. |
| a blocked cell | To the center of the nearest open cell with a way to a goal (in the limit), at 3 cells or less on each axis. Zero when there is no such cell. |
| a place outside the grid | The same as in a blocked cell. |

In an open cell with a way:

- **In open land,** the direction is smooth from cell to cell: it is the
  mean of the directions of the 4 cells around the position, each with
  a weight for its distance.
- **Near a wall** (one of these 4 cells is blocked, or is across the
  corner of a blocked cell), the direction is from the position to the
  center of the next cell of the way. A boid thus keeps half a cell
  from a wall where it can, goes around a corner and not across it, and
  stays in the middle of a narrow way. A move in the direction, to that
  center, does not go into a blocked cell.

A field does not stop a boid at a wall: only the option `walkable` of a
boid does that. A boid with no such limit that other forces push into a
blocked cell, or out of the grid, gets the direction out of it, so it
comes back to the way.

On hexagons, the mean is of the 3 hexagons whose centers make the
triangle around the position, and the position is near a wall when a
neighbor of its hexagon has no way. From a blocked hexagon, the
direction goes to the nearest hexagon with a way at 3 rings or less (see
"A field on hexagons").
""".
-spec direction(field(), vec()) -> {float(), float()}.
direction(Field = #boids_field{cell_size = Side, origin = {Ox, Oy}}, {X, Y}) ->
    Gx = (X - Ox) / Side,
    Gy = (Y - Oy) / Side,
    I = floor(Gx),
    J = floor(Gy),
    case vector(Field, I, J) of
        wall ->
            out(Field, I, J, Gx, Gy);
        none ->
            {0.0, 0.0};
        {0, 0} ->
            {0.0, 0.0};
        Own ->
            case within(Field, I, J) of
                true -> direction(Field, I, J, Gx, Gy, Own);
                false -> {0.0, 0.0}
            end
    end;
direction(Field, Pos) ->
    boids_hex_field:direction(Field, Pos).

%% The direction in a cell with a way, in the limit. The cells beside the
%% cell of the position, on the sides of the position: one on each axis,
%% and the cell across the corner. Ax and Ay are their weights, from 0 to
%% 0.5. A cell beside the limit has its direction for this mean.
direction(Field, I, J, Gx, Gy, Own) ->
    {Si, Ax} = beside(Gx - I),
    {Sj, Ay} = beside(Gy - J),
    Beside = vector(Field, I + Si, J),
    Below = vector(Field, I, J + Sj),
    case across(Beside, Below, vector(Field, I + Si, J + Sj)) of
        none ->
            to_center(Own, Gx - I, Gy - J);
        Across ->
            mean(Own, Beside, Below, Across, Ax, Ay)
    end.

%% The mean of the directions of 4 cells, with the weights of the cells
%% beside (Ax and Ay), as a vector of length 1. Between two cells with
%% opposite directions (two goals), the mean can be zero: then the
%% direction is that of the cell of the position.
mean(Own = {Ox, Oy}, {Bx, By}, {Lx, Ly}, {Cx, Cy}, Ax, Ay) ->
    Sx = (Ox * (1 - Ax) + Bx * Ax) * (1 - Ay) + (Lx * (1 - Ax) + Cx * Ax) * Ay,
    Sy = (Oy * (1 - Ax) + By * Ax) * (1 - Ay) + (Ly * (1 - Ax) + Cy * Ax) * Ay,
    case math:sqrt(Sx * Sx + Sy * Sy) of
        Length when Length > 0 -> {Sx / Length, Sy / Length};
        _ -> boids_vec:normalize(Own)
    end.

%% The side of a position in its cell on one axis (-1 or 1), and the
%% weight of the cell at that side.
beside(Part) when Part < 0.5 -> {-1, 0.5 - Part};
beside(Part) -> {1, Part - 0.5}.

%% The cell across the corner has a part only with the two cells beside
%% it open: a way does not cut the corner of a blocked cell. A cell with
%% no way is an atom (none or wall).
across(Beside, Below, _Across) when is_atom(Beside); is_atom(Below) -> none;
across(_Beside, _Below, wall) -> none;
across(_Beside, _Below, Across) -> Across.

%% The direction from a place in a blocked cell, or out of the grid, to
%% the center of the nearest cell with a way to a goal, in the limit, at
%% ?OUT cells or less on each axis. Zero when there is no such cell.
out(Field, I, J, Gx, Gy) ->
    Cells = [
        {Dx * Dx + Dy * Dy, Dx, Dy}
     || Di <- lists:seq(-?OUT, ?OUT),
        Dj <- lists:seq(-?OUT, ?OUT),
        is_tuple(vector(Field, I + Di, J + Dj)),
        within(Field, I + Di, J + Dj),
        Dx <- [I + Di + 0.5 - Gx],
        Dy <- [J + Dj + 0.5 - Gy]
    ],
    case Cells of
        [] ->
            {0.0, 0.0};
        _ ->
            {Square, Dx, Dy} = lists:min(Cells),
            Length = math:sqrt(Square),
            {Dx / Length, Dy / Length}
    end.

%% The direction from a place in a cell (Px and Py, from 0 to 1) to the
%% center of the next cell of the way: the cell beside or across a
%% corner that the direction of the cell goes to. That cell is open, and
%% with a cell across a corner, the two cells beside it are open too
%% (corner/5).
to_center({Dx, Dy}, Px, Py) ->
    boids_vec:normalize({0.5 + toward(Dx) - Px, 0.5 + toward(Dy) - Py}).

%% One part of a direction as a step of cells: -1, 0 or 1. The limit is
%% the middle between an axis and the line across a corner (22.5
%% degrees).
toward(Part) when Part > 48 -> 1;
toward(Part) when Part < -48 -> -1;
toward(_Part) -> 0.

%% The direction of a cell as it is in the binary: a vector of the
%% length 127 for an open cell with a way (0 and 0 for a goal), none
%% for an open cell with no way and for a cell of the grid out of the
%% window, and wall for a blocked cell and for a cell outside the grid.
%% A cell beside the limit has its direction: within/3 tells that it
%% has no way of its own.
vector(#boids_field{first = {I0, J0}, cols = Cols, rows = Rows, dirs = Dirs}, I, J) when
    I >= I0, I < I0 + Cols, J >= J0, J < J0 + Rows
->
    Offset = ((J - J0) * Cols + I - I0) * 2,
    case Dirs of
        <<_:Offset/binary, ?NONE:8/signed, ?NONE:8/signed, _/binary>> -> wall;
        <<_:Offset/binary, ?NONE:8/signed, _/binary>> -> none;
        <<_:Offset/binary, Dx:8/signed, Dy:8/signed, _/binary>> -> {Dx, Dy}
    end;
vector(#boids_field{grid = {Cols, Rows}}, I, J) when I >= 0, I < Cols, J >= 0, J < Rows ->
    none;
vector(_Field, _I, _J) ->
    wall.

%% True when a cell with a direction is in the limit: it has a way of
%% its own. A cell with a direction has a cost.
within(#boids_field{limit = infinity}, _I, _J) ->
    true;
within(Field = #boids_field{limit = Limit}, I, J) ->
    value(Field, I, J) =< Limit.

-doc """
True when a position is in an open cell with a way to a goal (the cell
of a goal too), in the limit: `distance/2` gives a number there. It is
false in a blocked cell, in an open cell with no way, out of the limit,
and outside the grid.
""".
-spec has_way(field(), vec()) -> boolean().
has_way(Field = #boids_field{cell_size = Side, origin = {Ox, Oy}}, {X, Y}) ->
    I = floor((X - Ox) / Side),
    J = floor((Y - Oy) / Side),
    is_tuple(vector(Field, I, J)) andalso within(Field, I, J);
has_way(Field, Pos) ->
    boids_hex_field:has_way(Field, Pos).

-doc """
The cost of the way from a position to the nearest goal, or `infinity`
in a blocked cell, in a place with no way to a goal, out of the limit,
and outside the grid. A way across one cell with the cost 1 costs 1
(see the documentation of the module). The cost is the mean of the
costs of the cells around the position that have a way. On hexagons,
these are the 3 hexagons of the triangle around the position.
""".
-spec distance(field(), vec()) -> float() | infinity.
distance(Field = #boids_field{cell_size = Side, origin = {Ox, Oy}}, {X, Y}) ->
    Gx = (X - Ox) / Side,
    Gy = (Y - Oy) / Side,
    I = floor(Gx),
    J = floor(Gy),
    case value(Field, I, J) of
        none ->
            infinity;
        Own when Own > Field#boids_field.limit ->
            infinity;
        Own ->
            {Si, Ax} = beside(Gx - I),
            {Sj, Ay} = beside(Gy - J),
            Beside = value(Field, I + Si, J),
            Below = value(Field, I, J + Sj),
            Across = across(Beside, Below, value(Field, I + Si, J + Sj)),
            %% A cell with no way has no part: the mean is of the cells
            %% with a way, with their weights.
            {Sum1, Weight1} = weigh(Beside, Ax * (1 - Ay), Own * (1 - Ax) * (1 - Ay), (1 - Ax) * (1 - Ay)),
            {Sum2, Weight2} = weigh(Below, (1 - Ax) * Ay, Sum1, Weight1),
            {Sum, Weight} = weigh(Across, Ax * Ay, Sum2, Weight2),
            Sum / Weight
    end;
distance(Field, Pos) ->
    boids_hex_field:distance(Field, Pos).

weigh(none, _Part, Sum, Weight) -> {Sum, Weight};
weigh(Value, Part, Sum, Weight) -> {Sum + Value * Part, Weight + Part}.

%% The cost of a cell to its goal, or none. A cell beside the limit has
%% its cost.
value(#boids_field{first = {I0, J0}, cols = Cols, rows = Rows, costs = Costs}, I, J) when
    I >= I0, I < I0 + Cols, J >= J0, J < J0 + Rows
->
    Offset = ((J - J0) * Cols + I - I0) * 4,
    case Costs of
        <<_:Offset/binary, Value:32/float, _/binary>> when Value >= 0 -> Value;
        _ -> none
    end;
value(_Field, _I, _J) ->
    none.

-doc """
The way from a position to its goal: a list of points, from the position
to the center of the cell of the goal. A place with no way gives `[]`.

The way goes down the field in steps of half a cell, and the points on
a straight part of it are not in the list: each point of the way is at
a tenth of a cell or less from the lines of the list. Use it for the
rule `follow`, for a picture, or to know the length of a way.
""".
-spec path(field(), vec()) -> [vec()].
path(Field = #boids_field{cell_size = Side, least = Least}, Pos = {X, Y}) ->
    case distance(Field, Pos) of
        infinity ->
            [];
        Cost ->
            Start = {float(X), float(Y)},
            %% A step of the way can go across a cell beside the limit:
            %% such a cell has its exact cost and direction.
            All = Field#boids_field{limit = infinity},
            Way = [Last | _] = walk(All, Start, Cost, Least, [Start]),
            Down = [End | _] = descend(All, cell(Field, Last), Way),
            %% The way ends at the center of the cell of the goal.
            Goal = center(Field, cell(Field, End)),
            straight(lists:reverse([Goal || Goal =/= End] ++ Down), Side / 10)
    end;
path(Field, Pos) ->
    boids_hex_field:path(Field, Pos).

%% Go down the field in steps of half a cell, while each step makes the
%% cost smaller and the goal is not near. Each step makes the cost
%% smaller by a part of the least cost, so the steps have an end.
walk(Field = #boids_field{cell_size = Side}, Pos = {X, Y}, Cost, Least, Way) ->
    {Dx, Dy} = direction(Field, Pos),
    Next = {X + Dx * ?STEP * Side, Y + Dy * ?STEP * Side},
    case Cost > 1.5 * Least andalso distance(Field, Next) of
        Less when is_float(Less), Less =< Cost - Least / 20 -> walk(Field, Next, Less, Least, [Next | Way]);
        _ -> Way
    end.

%% From cell to cell, to the cell around with the least cost, to a
%% goal: the end of a way, where the steps of walk/5 stop.
descend(Field, {I, J}, Way) ->
    Around = [
        {Value, abs(Di) + abs(Dj), {I + Di, J + Dj}}
     || Di <- [-1, 0, 1],
        Dj <- [-1, 0, 1],
        Value <- [value(Field, I + Di, J + Dj)],
        Value =/= none,
        value(Field, I + Di, J) =/= none,
        value(Field, I, J + Dj) =/= none
    ],
    Own = value(Field, I, J),
    %% Of two cells with the same cost, the cell beside is before the
    %% cell across a corner.
    case lists:min(Around) of
        {Value, _Steps, Lower} when Value < Own -> descend(Field, Lower, [center(Field, Lower) | Way]);
        _ -> Way
    end.

cell(#boids_field{cell_size = Side, origin = {Ox, Oy}}, {X, Y}) ->
    {floor((X - Ox) / Side), floor((Y - Oy) / Side)}.

center(#boids_field{cell_size = Side, origin = {Ox, Oy}}, {I, J}) ->
    {Ox + (I + 0.5) * Side, Oy + (J + 0.5) * Side}.

%% Remove the points of a way that are on a straight part of it: the
%% points that stay are those that are farther than Far from the line
%% between two points that stay (the algorithm of Douglas and Peucker).
%% The field on hexagons uses it too.
-doc false.
straight([First | Rest = [_, _ | _]], Far) ->
    Last = lists:last(Rest),
    Middle = lists:droplast(Rest),
    {Distance, Point} = lists:max([{off(Point, First, Last), Point} || Point <- Middle]),
    case Distance > Far of
        true ->
            {Before, [Point | After]} = lists:splitwith(fun(Other) -> Other =/= Point end, [First | Rest]),
            straight(Before ++ [Point], Far) ++ tl(straight([Point | After], Far));
        false ->
            [First, Last]
    end;
straight(Points, _Far) ->
    Points.

%% The distance from a point to the line from A to B. The two are not
%% the same point: the cost of a way is smaller at each of its points.
off(Point, A, B) ->
    Line = boids_vec:sub(B, A),
    To = boids_vec:sub(Point, A),
    Along = min(max(boids_vec:dot(To, Line) / boids_vec:norm2(Line), 0.0), 1.0),
    boids_vec:dist(To, boids_vec:scale(Line, Along)).
