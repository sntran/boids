-module(boids_hex_field).
-moduledoc false.

%% The field of directions on a grid of hexagons: the solver and the
%% reads of boids_field for a grid of the shape {hex, Orientation,
%% Offset}. boids_field has the public functions, the options and their
%% documentation, and it calls this module for a grid of hexagons.
%%
%% The solver is the march of boids_field (the buckets, the integers, the
%% start with the exact distance, the margin and the window of the
%% limit), with the triangles between the centers of three neighbors in
%% place of the 4 neighbors of a square (Kimmel and Sethian).
%%
%% The frame. As in boids_hex, a flat grid is a pointy grid with x and y
%% changed. All the calculations of this module are on pointy hexagons
%% in a frame {U, V}: a row of hexagons is along U, and the rows are one
%% after the other along V. The cell {A, B} of the frame is the column A
%% and the row B: the cell {I, J} of a pointy grid is {I, J}, and of a
%% flat grid {J, I}. The row B is half a hexagon farther along U when
%% (B band 1) bxor Even is 1 (the offset of the row). In units of the
%% width W:
%%
%% - The center of the axial cell {Q, R} is at {Q + R / 2, R * sqrt(3) / 2}
%%   from the center of the cell {0, 0}. The axial cell of {A, B} is
%%   {A - ((B + Even) bsr 1), B}.
%% - The 6 neighbors of a cell are at the angles 0, 60, 120, 180, 240
%%   and 300 degrees (the directions 0 to 5, as the edges of boids_hex).
%%   Two neighbors at the directions K and K + 1 make a triangle with the
%%   cell: its three sides have the length 1.
%% - The field has the costs and the directions of its window row after
%%   row of the frame. A direction is in the frame, and the reads change
%%   it to the world.

-export([new/5, is_field/1, size/1, cell_size/1, origin/1, goals/1]).
-export([direction/2, distance/2, has_way/2, path/2]).

-export_type([field/0]).

-record(boids_hex_field, {
    %% The width of a hexagon.
    cell_size :: float(),
    origin :: {float(), float()},
    %% The size of the grid: {Columns, Rows}.
    grid :: {pos_integer(), pos_integer()},
    %% The frame: true for flat hexagons, the offset of the rows (1 when
    %% the even rows are in offset), the center of the cell {0, 0} in the
    %% world, and the size of the grid in the frame.
    flat :: boolean(),
    even :: 0 | 1,
    zero :: {float(), float()},
    frame :: {pos_integer(), pos_integer()},
    %% The calculations of the grid (boids_hex), for the centers of the
    %% cells in the world.
    layout :: boids_hex:layout(),
    %% The window: the cells of the frame that the field has. First is the
    %% cell at its corner, and Cols and Rows its size in the frame.
    first :: {non_neg_integer(), non_neg_integer()},
    cols :: pos_integer(),
    rows :: pos_integer(),
    limit :: float() | infinity,
    goals :: [boids_grid:cell()],
    %% The scale of the values: the least cost of the window of the march.
    least :: float(),
    %% The cost of each cell of the window, row after row of the frame, as
    %% a float of 32 bits. A cell with no way has -1.0.
    costs :: binary(),
    %% The direction of each cell of the window, in the frame: two signed
    %% bytes, a vector of the length 127. A goal has 0 and 0. A blocked
    %% cell has -128 and -128, and an open cell with no way -128 and 0.
    dirs :: binary()
}).

-opaque field() :: #boids_hex_field{}.
-type cell() :: boids_grid:cell().
-type vec() :: {number(), number()}.
-type axial() :: {integer(), integer()}.

%% The same numbers as boids_field: a cost of 1 (the least cost of the
%% window of the march) is 2^16, a bucket has the cells with a value in
%% one half of the least cost.
-define(ONE, 65536).
-define(FAR, (1 bsl 59)).
-define(SHIFT, 15).
-define(NEAR, 64).
-define(NONE, -128).
%% The largest number of rings of hexagons from a blocked cell to the
%% cell where direction/2 leads a boid out.
-define(OUT, 3).
%% The length of a step of path/2, in widths of a hexagon.
-define(STEP, 0.5).

-define(SQRT3, 1.7320508075688772).
-define(COS45, 0.7071067811865476).
-define(HALF_SQRT3, 0.8660254037844386).

%% The field of the ways to the goals. boids_field:new/3 checks the
%% options, and gives the goals (open cells, in their order), the limit,
%% the margin and the reach of the start.
-spec new(boids_grid:grid(), [cell()], number() | infinity, [number()], non_neg_integer()) -> field().
new(Grid, Goals, Limit, Margin, Reach) ->
    {hex, Orientation, Offset} = boids_grid:shape(Grid),
    Flat = Orientation =:= flat,
    Even =
        case Offset of
            odd -> 0;
            even -> 1
        end,
    Frame = frame(Flat, boids_grid:size(Grid)),
    Cells = [frame(Flat, Goal) || Goal <- Goals],
    Map = {Grid, Flat, Even, Frame},
    {Corner, {Cols, Rows}, Ix, Field = {_, _, _, _, _, _, Least, _}} = window(Map, Cells, Limit, Margin, Reach),
    {CostsOut, DirsOut} = cells(Ix, Cols, Rows, Cols, Field, <<>>, <<>>),
    #boids_hex_field{
        cell_size = boids_grid:cell_size(Grid),
        origin = boids_grid:origin(Grid),
        grid = boids_grid:size(Grid),
        flat = Flat,
        even = Even,
        zero = boids_grid:center(Grid, {0, 0}),
        frame = Frame,
        layout = boids_hex:layout(Orientation, Offset, boids_grid:cell_size(Grid), boids_grid:origin(Grid)),
        first = Corner,
        cols = Cols,
        rows = Rows,
        limit = limit(Limit),
        goals = Goals,
        least = Least,
        costs = CostsOut,
        dirs = DirsOut
    }.

%% A cell or a size of the grid in the frame, and back: the two are the
%% same change.
frame(false, {I, J}) -> {I, J};
frame(true, {I, J}) -> {J, I}.

limit(infinity) -> infinity;
limit(Limit) -> float(Limit).

key(infinity) -> infinity;
key(Stop) -> Stop bsr ?SHIFT.

%% The parity of the rows of a window whose first row is B0: the offset
%% of the row of the index Ix (1 or 0) is ((Ix - 1) div Width + P) band 1,
%% with the border row before the row B0 (cells/7).
parity(B0, Even) -> (B0 + Even + 1) band 1.

%% --- The window ---------------------------------------------------------

%% The window of the field and the values of the march: {Corner, Size,
%% Ix, Field}, as window/5 of boids_field, in the frame.
window(Map = {_Grid, _Flat, _Even, {Cols, Rows}}, Goals, infinity, Margin, Reach) ->
    {Corner, Size, Costs, Least} = rectangle(Map, {0, 0, Cols - 1, Rows - 1}, Margin),
    Field = field(Map, Goals, Corner, Size, Costs, Least, infinity, Reach),
    {Corner, Size, Cols + 4, Field};
window(Map = {Grid, Flat, _Even, _Frame}, Goals, Limit, Margin, Reach) ->
    %% The first window: the cells that a straight line from a goal can
    %% reach, in cells with the cost of the goal and the largest factor of
    %% the margin.
    Cost = lists:min([boids_grid:cost(Grid, frame(Flat, Goal)) || Goal <- Goals]),
    Far = rings((Limit + 2 * lists:max([1 | Margin]) * Cost) / Cost) + ?OUT + 2,
    grow(Map, Goals, Limit, Margin, Reach, [Far, Far, Far, Far], true).

%% The number of rings of hexagons between a goal and a cell with a value
%% of Value times the least cost, about: a value grows by sqrt(3) / 2 of
%% the cost from a cell to a neighbor (the height of a triangle), or more.
rings(Value) -> ceil(Value / ?HALF_SQRT3).

%% March on a window of the grid, as grow/7 of boids_field. Reaches are
%% the numbers of the cells of the frame from the goals to the sides of
%% the window: left, top, right and bottom (columns, rows, columns and
%% rows). First is true before the first march.
%%
%% The march stops at Stop: the limit and 2 times the largest cost of the
%% window. A cell out of the window is a wall for the march, so a value
%% in the window is not less than the value of the cell on all the grid.
%% The check: each cell with a value of not more than Stop has ?OUT + 2
%% cells or more between it and each side of the window that is not a
%% side of the grid. When the check passes, each cell with a value of not
%% more than Stop on all the grid is in the inner part of the window
%% (with ?OUT + 2 cells or more to those sides), with the same value.
%%
%% The reason: think that this is false, and take the cell X with the
%% least value on all the grid for which it is false. A cell gets its
%% value from a triangle (tri/3) or an unfolded triangle (unfold/4): from
%% one or two cells with smaller values, a neighbor or a cell across a
%% corner. These cells are in the inner part, with their values of all
%% the grid, and they are at 2 columns and 2 rows or less from X. So X is
%% in the window, and its triangle gives it its value of all the grid
%% (the costs of its triangle, and which of its neighbors are blocked, are
%% those of the grid). A cell of the start can have its value from a goal:
%% the cost of a straight line in cells with the cost of the goal. Each
%% cell of the parallelogram between X and the goal (sight/5) is a cell
%% of the start with a smaller value. So these cells are in the inner
%% part, and the window has the same start for X.
%% In each case, X has a value of not more than Stop in the window, and
%% it is out of the inner part: the check finds it.
%%
%% The cells beside a cell in the limit are then in the inner part, so
%% the largest cost of the window is not less than their costs, and they
%% have their values.
%%
%% The end. The check alone gives the exactness. A side that fails the
%% check moves out by 2 times or more (side/7), so the marches end: at the
%% latest when the window is all the grid. Far is only an estimate of the
%% reach that the march needs, for the first window (rings/1).
grow(Map = {_Grid, _Flat, _Even, {GridCols, GridRows}}, Goals, Limit, Margin, Reach, Reaches, First) ->
    {Is, Js} = lists:unzip(Goals),
    [Left, Top, Right, Bottom] = Reaches,
    Window = {I0, J0, I1, J1} = {
        max(0, lists:min(Is) - Left),
        max(0, lists:min(Js) - Top),
        min(GridCols - 1, lists:max(Is) + Right),
        min(GridRows - 1, lists:max(Js) + Bottom)
    },
    Inner = [I0 > 0, J0 > 0, I1 < GridCols - 1, J1 < GridRows - 1],
    {Corner, Size, Costs, Least} = rectangle(Map, Window, Margin),
    Most = lists:max(tuple_to_list(Costs)) / ?ONE * Least,
    Stop = round((Limit + 2 * Most) / Least * ?ONE),
    Far = rings(Stop / ?ONE) + ?OUT + 2,
    %% Before the first march, a side at more than half of Far goes to
    %% Far, as in boids_field.
    case [lift(First andalso In, R, Far) || {In, R} <- lists:zip(Inner, Reaches)] of
        Reaches ->
            Field = {_, _, Width, _, _, _, _, _} = field(Map, Goals, Corner, Size, Costs, Least, Stop, Reach),
            case check(Field, Size, Inner, Reaches) of
                {box, {A0, B0, A1, B1}} ->
                    {{I0 + A0 - 1, J0 + B0 - 1}, {A1 - A0 + 1, B1 - B0 + 1}, B0 * Width + A0 + 1, Field};
                More ->
                    grow(Map, Goals, Limit, Margin, Reach, More, false)
            end;
        Wider ->
            grow(Map, Goals, Limit, Margin, Reach, Wider, First)
    end.

lift(true, Reach, Far) when Reach < Far, 2 * Reach >= Far -> Far;
lift(_Inner, Reach, _Far) -> Reach.

%% The check of a march, as check/5 of boids_field: {box, Box} when it
%% passes, or the reaches of the next window.
check({Values, _, Width, _, _, _, _, Stop}, {Cols, Rows}, Inner, Reaches) ->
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
    case [side(In, Room, R, Lines, Values, Stop) || {In, Room, {R, Lines}} <- Sides] of
        Reaches ->
            {box, {max(1, West - Band), max(1, Upper - Band), min(Cols, East + Band), min(Rows, Lower + Band)}};
        More ->
            More
    end.

%% The reach of a side for the next march, as side/7 of boids_field. A
%% side that fails the check moves out by an estimate: from the least
%% value Value near it, the march can go about rings((Stop - Value) /
%% Least) rings more. The reach of the side becomes 2 times larger or more.
%% There is no largest reach: an unfolded triangle has a corner at 2 rows,
%% so a value does not always grow by sqrt(3) / 2 of the least cost from a
%% cell to the next.
side(true, Room, Reach, Lines, Values, Stop) when Room < ?OUT + 2 ->
    Value = lists:min([least(Values, Ix, Step, Count, ?FAR) || {Ix, Step, Count} <- Lines]),
    max(2 * Reach, Reach + rings((Stop - Value) / ?ONE) + ?OUT + 2);
side(_Inner, _Room, Reach, _Lines, _Values, _Stop) ->
    Reach.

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

least(_Values, _Ix, _Step, 0, Least) ->
    Least;
least(Values, Ix, Step, Count, Least) ->
    least(Values, Ix + Step, Step, Count - 1, min(Least, atomics:get(Values, Ix))).

%% The costs of a rectangle of the frame, {I0, J0, I1, J1}: a tuple with
%% one more cell on each side, row after row of the frame, as
%% rectangle/3 of boids_field. The margin is calculated on a rectangle
%% with length(Margin) cells more on each side: a ring of N hexagons
%% around a cell is in N columns and N rows from it.
rectangle({Grid, Flat, Even, {Cols, Rows}}, Window = {I0, J0, I1, J1}, Margin) ->
    M = length(Margin),
    Large = {E0, F0, E1, _F1} = {max(0, I0 - M), max(0, J0 - M), min(Cols - 1, I1 + M), min(Rows - 1, J1 + M)},
    Lines = lines(Grid, Flat, Large),
    Least = lists:min([Cost || Line <- Lines, Cost <- Line, Cost > 0]),
    Width = E1 - E0 + 1,
    Border = lists:duplicate(Width + 2, 0),
    Fixed = [[0 | [fixed(Cost, Least) || Cost <- Line]] ++ [0] || Line <- Lines],
    Costs = margin(list_to_tuple(lists:append([Border | Fixed] ++ [Border])), Margin, Width + 2, parity(F0, Even)),
    {{I0, J0}, {I1 - I0 + 1, J1 - J0 + 1}, inner(Costs, Large, Window), Least}.

%% The costs of the grid in the rows F0 to F1 and the columns E0 to E1 of
%% the frame: a list of rows. A row of the frame of a pointy grid is a
%% row of the binary of the grid, and of a flat grid a column of it.
lines(Grid, false, {E0, F0, E1, F1}) ->
    {Cols, _} = boids_grid:size(Grid),
    Cells = boids_grid:costs(Grid),
    Size = (E1 - E0 + 1) * 8,
    [[Cost || <<Cost:64/float>> <= binary_part(Cells, (J * Cols + E0) * 8, Size)] || J <- lists:seq(F0, F1)];
lines(Grid, true, {E0, F0, E1, F1}) ->
    {Cols, _} = boids_grid:size(Grid),
    Cells = boids_grid:costs(Grid),
    [[at(Cells, (J * Cols + I) * 8) || J <- lists:seq(E0, E1)] || I <- lists:seq(F0, F1)].

at(Cells, Offset) ->
    <<_:Offset/binary, Cost:64/float, _/binary>> = Cells,
    Cost.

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

fixed(Least, Least) -> ?ONE;
fixed(Cost, Least) when Cost > 0 -> round(Cost / Least * ?ONE);
fixed(_Blocked, _Least) -> 0.

%% The costs with the option margin: the cost of an open cell near a wall
%% is multiplied by the number of its distance, in rings of hexagons. The
%% walls are the cells with the cost 0: the blocked cells, and the
%% border.
margin(Costs, [], _Width, _P) ->
    Costs;
margin(Costs, Margin, Width, P) ->
    Walls = [Ix || Ix <- lists:seq(1, tuple_size(Costs)), element(Ix, Costs) =:= 0],
    Factors = layers(Walls, Margin, Costs, Width, P, #{}),
    list_to_tuple([
        round(Cost * maps:get(Ix, Factors, 1))
     || {Ix, Cost} <- lists:enumerate(tuple_to_list(Costs))
    ]).

%% The cells at one more ring from the walls: the open cells around the
%% cells of the last distance that have no number yet. A step from a cell
%% of the border can come to another cell of the border (the index of a
%% cell after the end of a row is the first cell of the next row), and to
%% no open cell that is not beside it.
layers(_From, [], _Costs, _Width, _P, Factors) ->
    Factors;
layers(From, [Factor | Margin], Costs, Width, P, Factors) ->
    Next = lists:usort([
        To
     || Ix <- From,
        To <- around(Ix, Width, P),
        To >= 1,
        To =< tuple_size(Costs),
        element(To, Costs) =/= 0,
        not is_map_key(To, Factors)
    ]),
    layers(Next, Margin, Costs, Width, P, maps:merge(Factors, maps:from_keys(Next, Factor))).

%% The indexes of the 6 cells around the cell Ix, in the order of their
%% directions (0 to 5).
around(Ix, Width, P) ->
    D = ((Ix - 1) div Width + P) band 1,
    Up = Ix + Width + D,
    Down = Ix - Width + D - 1,
    [Ix + 1, Up, Up - 1, Ix - 1, Down, Down + 1].

%% The index of the cell beside the cell Ix in the direction K.
go(Ix, K, Width, P) -> lists:nth(K + 1, around(Ix, Width, P)).

fill(_Values, 0) ->
    ok;
fill(Values, Ix) ->
    atomics:put(Values, Ix, ?FAR),
    fill(Values, Ix - 1).

%% The march on a window: {Values, Costs, Width, P, Start, Top, Least,
%% Stop}, as field/7 of boids_field.
field({_Grid, _Flat, Even, _Frame}, Goals, {I0, J0}, {Cols, Rows}, Costs, Least, Stop, Reach) ->
    Width = Cols + 2,
    P = parity(J0, Even),
    Values = atomics:new(Width * (Rows + 2), [{signed, true}]),
    fill(Values, Width * (Rows + 2)),
    Start = lists:foldl(
        fun nearest/2,
        #{},
        [Cell || {I, J} <- Goals, Cell <- sight((J - J0 + 1) * Width + I - I0 + 2, Reach, Costs, Width, P)]
    ),
    Buckets = maps:fold(fun(Ix, Cell, Acc) -> start(Ix, Cell, Acc, Values) end, #{}, Start),
    march(0, Buckets, Values, Costs, Width, P, key(Stop)),
    Top = lists:max([Value || {Value, _To} <- maps:values(Start)]),
    {Values, Costs, Width, P, Start, Top, Least, Stop}.

%% The two binaries of a field, as cells/7 of boids_field.
cells(_Ix, 0, 1, _Cols, _Field, CostsOut, DirsOut) ->
    {CostsOut, DirsOut};
cells(Ix, 0, Rows, Cols, Field = {_, _, Width, _, _, _, _, _}, CostsOut, DirsOut) ->
    cells(Ix + Width - Cols, Cols, Rows - 1, Cols, Field, CostsOut, DirsOut);
cells(Ix, Left, Rows, Cols, Field = {Values, Costs, Width, P, Start, Top, Least, Stop}, CostsOut, DirsOut) ->
    Value =
        case atomics:get(Values, Ix) of
            Large when Large > Stop -> ?FAR;
            Small -> Small
        end,
    {Dx, Dy} = down(Ix, Value, Values, Costs, Width, P, Start, Top),
    cells(
        Ix + 1,
        Left - 1,
        Rows,
        Cols,
        Field,
        <<CostsOut/binary, (cost(Value, Least)):32/float>>,
        <<DirsOut/binary, Dx:8/signed, Dy:8/signed>>
    ).

cost(?FAR, _Least) -> -1.0;
cost(Value, Least) -> Value / ?ONE * Least.

%% --- The start: the cells near a goal ---------------------------------
%%
%% The cells near a goal where the straight line to the goal is in open
%% cells of the cost of the goal start with the exact cost. Between the
%% directions K and K + 1, the cell at I steps in the direction K and J
%% steps in the direction K + 1 from the goal is at
%% sqrt(I^2 + J^2 + I * J) widths from it. The straight line between
%% their centers is in the parallelogram of the cells at I' =< I and
%% J' =< J steps: the triangles between the centers of these cells cover
%% it, and each point of a triangle is in the hexagon of one of its three
%% corners. So a cell with all the cells of its parallelogram open with
%% the cost of the goal starts with that cost.

%% The cells of the start of one goal: [{Ix, {Value, To}}], with the value
%% of the cell, and the direction from the cell to the goal in the frame.
sight(Goal, Reach, Costs, Width, P) ->
    Cost = element(Goal, Costs),
    [
        {Ix, {round(Cost * math:sqrt(I * I + J * J + I * J)), to(K, I, J)}}
     || K <- [0, 1, 2, 3, 4, 5],
        {Ix, I, J} <- sector(Goal, K, Cost, 0, Reach, Reach, Costs, Width, P)
    ].

%% The cells of the start between the directions K and K + 1, row after
%% row (J) from the goal: the cells {I, J} where all the cells of the
%% parallelogram have the cost of the goal, and I + J =< Reach (the
%% number of rings). A cell of the border has the cost 0, so the rows
%% and the cells stop at the sides of the window.
sector(_Row, _K, _Cost, J, _Far, Reach, _Costs, _Width, _P) when J > Reach ->
    [];
sector(Row, K, Cost, J, Far, Reach, Costs, Width, P) ->
    case run(Row, K, Cost, 0, min(Far, Reach - J), Costs, Width, P) of
        [] ->
            [];
        Run ->
            [{Ix, I, J} || {Ix, I} <- Run] ++
                sector(go(Row, (K + 1) rem 6, Width, P), K, Cost, J + 1, length(Run) - 1, Reach, Costs, Width, P)
    end.

%% The cells of a row with the cost of the goal, in the direction K from
%% the cell Ix, to the cell Far.
run(Ix, K, Cost, I, Far, Costs, Width, P) when I =< Far ->
    case element(Ix, Costs) of
        Cost -> [{Ix, I} | run(go(Ix, K, Width, P), K, Cost, I + 1, Far, Costs, Width, P)];
        _ -> []
    end;
run(_Ix, _K, _Cost, _I, _Far, _Costs, _Width, _P) ->
    [].

%% The direction from the cell {I, J} of the sector K to the goal.
to(K, I, J) ->
    {Ax, Ay} = unit(K),
    {Bx, By} = unit((K + 1) rem 6),
    {-(I * Ax + J * Bx), -(I * Ay + J * By)}.

%% The unit vector of the direction K, in the frame.
unit(0) -> {1.0, 0.0};
unit(1) -> {0.5, ?HALF_SQRT3};
unit(2) -> {-0.5, ?HALF_SQRT3};
unit(3) -> {-1.0, 0.0};
unit(4) -> {-0.5, -?HALF_SQRT3};
unit(5) -> {0.5, -?HALF_SQRT3}.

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
%% The buckets of boids_field. The value of a cell comes from its 6
%% triangles: the triangle K has the neighbors in the directions K and
%% K + 1. When one of these two neighbors is blocked (the cost 0: also a
%% cell of the border), the triangle unfolds to the next center across
%% that neighbor, as Kimmel and Sethian do for a triangle that cannot give
%% its value: the open neighbor N (at 1 width) and the cell D across the
%% corner (at sqrt(3) widths, the 4th corner of the rhombus of the cell, N
%% and the blocked neighbor). The unfolded triangle is in the open
%% hexagons: the line from the cell to D is the edge between N and the
%% blocked neighbor. So a front along a wall goes at each angle, also
%% beside a zigzag of hexagons. Its cost is the larger of the costs of
%% the cell and of N (unfold/4). When the two neighbors are blocked, the
%% triangle has no value.
%%
%% The order of the cells. A cell that the march takes gives a value to
%% each cell whose triangle has it as a corner: to each neighbor (its 2
%% triangles with the cell, or their unfolded triangles), and to each cell
%% across a corner whose triangle unfolds to it (relax/7). The other
%% triangles of these cells do not change. So each triangle gets its value
%% after the last change of each of its corners (the march takes a cell
%% again after each change of its value), with the last values of its two
%% corners.
%%
%% Each value of a triangle is A + H(B - A): A is the value of a corner, G =
%% B - A, and H(G) is the least value, for the points Q of the far edge
%% of the triangle (from the corner with A to the corner with B), of
%% L * G + Cost * |XQ|, where L (from 0 to 1) is the part of the edge to Q
%% and X the cell. That is a minimum of lines in G with slopes from 0 to 1,
%% so H grows by 0 to 1 when G grows by 1. As integers, the value is
%% A + floor(H(G)), with an exact integer square root (isqrt/1), and
%% floor(H) grows by 0 or 1 when G grows by 1. Thus the value does not
%% become smaller when B becomes larger (G + 1), or when A becomes larger
%% (A + 1 and G - 1). The value of a cell is the least value of its
%% triangles (or of the start), each with the last values of its corners:
%% a triangle with larger values of its corners does not give a smaller
%% value. So the values of the march are the same in each order of the
%% cells, as the limit needs (rule 1 of "The limit" in docs/fields.md).

march(Key, _Buckets, _Values, _Costs, _Width, _P, Stop) when Key > Stop ->
    ok;
march(Key, Buckets, Values, Costs, Width, P, Stop) ->
    case Buckets of
        #{Key := Cells} ->
            Rest = relax(lists:reverse(Cells), Key, maps:remove(Key, Buckets), Values, Costs, Width, P),
            march(Key, Rest, Values, Costs, Width, P, Stop);
        _ when map_size(Buckets) =:= 0 ->
            ok;
        _ ->
            march(next(Key + 1, Buckets, ?NEAR), Buckets, Values, Costs, Width, P, Stop)
    end.

next(Key, Buckets, _Tries) when is_map_key(Key, Buckets) -> Key;
next(_Key, Buckets, 0) -> lists:min(maps:keys(Buckets));
next(Key, Buckets, Tries) -> next(Key + 1, Buckets, Tries - 1).

relax([Ix | Cells], Key, Buckets0, Values, Costs, Width, P) ->
    case atomics:get(Values, Ix) of
        Value when Value bsr ?SHIFT =:= Key ->
            %% The neighbors in the directions 0 to 5, their values and
            %% their costs.
            D = ((Ix - 1) div Width + P) band 1,
            N0 = Ix + 1,
            N1 = Ix + Width + D,
            N2 = N1 - 1,
            N3 = Ix - 1,
            N4 = Ix - Width + D - 1,
            N5 = N4 + 1,
            V0 = atomics:get(Values, N0),
            V1 = atomics:get(Values, N1),
            V2 = atomics:get(Values, N2),
            V3 = atomics:get(Values, N3),
            V4 = atomics:get(Values, N4),
            V5 = atomics:get(Values, N5),
            C0 = element(N0, Costs),
            C1 = element(N1, Costs),
            C2 = element(N2, Costs),
            C3 = element(N3, Costs),
            C4 = element(N4, Costs),
            C5 = element(N5, Costs),
            Buckets =
                if
                    C0 =/= 0, C1 =/= 0, C2 =/= 0, C3 =/= 0, C4 =/= 0, C5 =/= 0 ->
                        %% No blocked neighbor (most cells): no triangle
                        %% unfolds.
                        O1 = open(Value, N0, V0, C0, V5, V1, Buckets0, Values),
                        O2 = open(Value, N1, V1, C1, V0, V2, O1, Values),
                        O3 = open(Value, N2, V2, C2, V1, V3, O2, Values),
                        O4 = open(Value, N3, V3, C3, V2, V4, O3, Values),
                        O5 = open(Value, N4, V4, C4, V3, V5, O4, Values),
                        open(Value, N5, V5, C5, V4, V0, O5, Values);
                    true ->
                        walled(Ix, Value, element(Ix, Costs), Width, {N0, N1, N2, N3, N4, N5}, {V0, V1, V2, V3, V4, V5}, {C0, C1, C2, C3, C4, C5}, Buckets0, Values, Costs)
                end,
            relax(Cells, Key, Buckets, Values, Costs, Width, P);
        _Smaller ->
            relax(Cells, Key, Buckets0, Values, Costs, Width, P)
    end;
relax([], _Key, Buckets, _Values, _Costs, _Width, _P) ->
    Buckets.

%% The value of the neighbor Ix (the value Old, the cost Cost) from the cell
%% with the value From, when no neighbor of the cell is blocked: its two
%% triangles with the cell and the neighbors before and after it (the
%% values Left and Right).
open(From, _Ix, Old, _Cost, _Left, _Right, Buckets, _Values) when Old =< From ->
    Buckets;
open(From, Ix, Old, Cost, Left, Right, Buckets, Values) ->
    lower(Old, min(tri(From, Left, Cost), tri(From, Right, Cost)), Ix, Buckets, Values).

%% The same with a blocked neighbor: the triangles of the neighbors, and the
%% cells across a corner whose triangles unfold to the cell. Ns, Vs and Cs
%% are the indexes, the values and the costs of the 6 neighbors.
walled(Ix, Value, Own, Width, {N0, N1, N2, N3, N4, N5}, {V0, V1, V2, V3, V4, V5}, {C0, C1, C2, C3, C4, C5}, Buckets0, Values, Costs) ->
    %% Each neighbor: its triangles with the cell (the cost Own) and the
    %% neighbors before and after it.
    B1 = update({Value, Own}, N0, V0, C0, C5, V5, V4, C1, V1, V2, Buckets0, Values),
    B2 = update({Value, Own}, N1, V1, C1, C0, V0, V5, C2, V2, V3, B1, Values),
    B3 = update({Value, Own}, N2, V2, C2, C1, V1, V0, C3, V3, V4, B2, Values),
    B4 = update({Value, Own}, N3, V3, C3, C2, V2, V1, C4, V4, V5, B3, Values),
    B5 = update({Value, Own}, N4, V4, C4, C3, V3, V2, C5, V5, V0, B4, Values),
    B6 = update({Value, Own}, N5, V5, C5, C4, V4, V3, C0, V0, V1, B5, Values),
    %% Each cell across a corner, beside the neighbors J and J + 1, when
    %% exactly one of the two is blocked: its triangle unfolds to this cell.
    B7 = across(Value, N1 + 1, C0, V0, C1, V1, B6, Values, Costs),
    B8 = across(Value, Ix + 2 * Width, C1, V1, C2, V2, B7, Values, Costs),
    B9 = across(Value, N2 - 1, C2, V2, C3, V3, B8, Values, Costs),
    B10 = across(Value, N4 - 1, C3, V3, C4, V4, B9, Values, Costs),
    B11 = across(Value, Ix - 2 * Width, C4, V4, C5, V5, B10, Values, Costs),
    across(Value, N5 + 1, C5, V5, C0, V0, B11, Values, Costs).

%% The value of the neighbor Ix (the value Old and the cost Cost) from the
%% cell with the value From and the cost Own. The neighbor before (the
%% cost Cl and the value Vl) and the neighbor after (Cr and Vr) are the
%% other corners of its two triangles with the cell. When one of them is
%% blocked, its triangle unfolds to the next neighbor of the cell (Vll or
%% Vrr): the cell across the blocked one from Ix. The cell is then the
%% near corner of the unfolded triangle (see unfold/4).
update({From, _Own}, _Ix, Old, _Cost, _Cl, _Vl, _Vll, _Cr, _Vr, _Vrr, Buckets, _Values) when Old =< From ->
    Buckets;
update(_From, _Ix, _Old, 0, _Cl, _Vl, _Vll, _Cr, _Vr, _Vrr, Buckets, _Values) ->
    Buckets;
update(From, Ix, Old, Cost, Cl, Vl, Vll, Cr, Vr, Vrr, Buckets, Values) ->
    lower(Old, min(side(From, Cl, Vl, Vll, Cost), side(From, Cr, Vr, Vrr, Cost)), Ix, Buckets, Values).

side({From, Own}, 0, _V, Far, Cost) -> unfold(From, Far, Cost, Own);
side({From, _Own}, _C, V, _Far, Cost) -> tri(From, V, Cost).


%% The value of the cell Ix across a corner, beside two neighbors of the
%% cell with the value From (the far corner of an unfolded triangle): when
%% one of the two neighbors is blocked, the other is the near corner. Ix is
%% in the window of the march, or is a cell of its border (the cost 0): a
%% cell at 2 rows is across a corner of two neighbors in the same row, and
%% from the first or the last row of the window both are cells of the
%% border.
across(From, Ix, 0, _Va, Cb, Vb, Buckets, Values, Costs) when Cb =/= 0 ->
    unfolded(From, Ix, {Vb, Cb}, Buckets, Values, Costs);
across(From, Ix, Ca, Va, 0, _Vb, Buckets, Values, Costs) when Ca =/= 0 ->
    unfolded(From, Ix, {Va, Ca}, Buckets, Values, Costs);
across(_From, _Ix, _Ca, _Va, _Cb, _Vb, Buckets, _Values, _Costs) ->
    Buckets.

unfolded(From, Ix, {Near, NearCost}, Buckets, Values, Costs) ->
    case element(Ix, Costs) of
        0 ->
            Buckets;
        Cost ->
            case atomics:get(Values, Ix) of
                Old when Old =< From -> Buckets;
                Old -> lower(Old, unfold(Near, From, Cost, NearCost), Ix, Buckets, Values)
            end
    end.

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

%% The value of a cell with the cost Cost from two corners of one of its
%% triangles, with the values A and B (the method of Kimmel and Sethian on
%% a triangle with three equal sides, of the length 1). With A =< B and
%% B - A =< Cost / 2, the value is that of a plane front through the two:
%% (A + B) / 2 + (sqrt(3) / 2) * sqrt(Cost^2 - (B - A)^2). With a larger
%% difference, the front comes from outside the triangle, and the value
%% comes from A alone: A + Cost. The two are the same at
%% B - A = Cost / 2. So H(G) is (G + sqrt(3 * (Cost^2 - G^2))) / 2, and
%% Cost from G = Cost / 2: as integers, (G + isqrt(...)) div 2 is its
%% floor.
tri(A, ?FAR, Cost) ->
    A + Cost;
tri(A, B, Cost) when B < A ->
    tri(B, A, Cost);
tri(A, B, Cost) when 2 * (B - A) >= Cost ->
    A + Cost;
tri(A, B, Cost) ->
    Gap = B - A,
    A + (Gap + isqrt(3 * (Cost * Cost - Gap * Gap))) div 2.

%% The value of a cell with the cost Cost from the corners of an unfolded
%% triangle: the neighbor N with the value A (at 1 width) and the cell D
%% across the corner with the value B (at sqrt(3) widths). The angle at the
%% cell is 30 degrees. With G = B - A, the front through the two comes to
%% the cell from the triangle when -sqrt(3) / 2 * Cost < G < -Cost / 2;
%% then the value is A + (sqrt(3 * (Cost^2 - G^2)) - G) / 2. With
%% G >= -Cost / 2 it comes from N alone: A + Cost; with
%% G =< -sqrt(3) / 2 * Cost, from D alone: B + sqrt(3) * Cost. The values
%% are the same at the two limits. As integers, each is the floor of its
%% value: G is an integer, and isqrt/1 is exact.
unfold(A, ?FAR, Cost) ->
    A + Cost;
unfold(?FAR, B, Cost) ->
    B + isqrt(3 * Cost * Cost);
unfold(A, B, Cost) when 2 * (B - A) >= -Cost ->
    A + Cost;
unfold(A, B, Cost) when 4 * (B - A) * (B - A) >= 3 * Cost * Cost ->
    B + isqrt(3 * Cost * Cost);
unfold(A, B, Cost) ->
    Gap = B - A,
    A + (isqrt(3 * (Cost * Cost - Gap * Gap)) - Gap) div 2.

%% The value of a cell with the cost Cost from an unfolded triangle whose
%% near corner N has the cost Near. The unfolded triangle is in the
%% hexagons of the cell, of N and of the cell D across the corner, and its
%% side from the cell to D is the edge between N and the blocked neighbor.
%% A way from the cell to a point between N and D crosses the hexagon of
%% N, or goes along that edge, so it pays the cost of N too: the unfolded
%% triangle has the larger of the two costs. The way straight to N has the
%% cost of the cell, as in a triangle with no other corner (tri/3). With
%% the cost of the cell alone, a way from a cell of a low cost went along
%% the edge of a cell of a high cost (a gate in a wall) almost for free.
%% The value is A + min(Cost, H(G)), and min(Cost, H(G)) grows by 0 to 1
%% when G grows by 1, as H(G) does.
unfold(A, B, Cost, Near) when Near > Cost ->
    min(A + Cost, unfold(A, B, Near));
unfold(A, B, Cost, _Near) ->
    unfold(A, B, Cost).

%% The integer square root: the largest S with S * S =< N. Below 2^100,
%% the float of the square root has an error of less than 1/4 (two
%% roundings of 2^-53 of a number less than 2^50), so its integer part S0
%% is S - 1, S or S + 1: one step down when S0 * S0 > N (then N - S0 * S0
%% is less than 0, and its bits shifted by 63 are -1), and one step up when
%% (S1 + 1)^2 =< N. Above, the method of Newton from a number not less than
%% S comes down to S.
isqrt(N) when N < 1 bsl 100 ->
    S0 = trunc(math:sqrt(N)),
    S1 = S0 + ((N - S0 * S0) bsr 63),
    S1 + 1 + ((N - (S1 + 1) * (S1 + 1)) bsr 63);
isqrt(N) ->
    newton(trunc(math:sqrt(N)) + 1, N).

newton(X, N) ->
    case (X + N div X) div 2 of
        Y when Y >= X -> X;
        Y -> newton(Y, N)
    end.

%% --- The directions ---------------------------------------------------

%% The direction of a cell, as it is in the binary. A cell that has its
%% value of the start goes straight to its goal. Each other cell goes down
%% the plane through the triangle (or the unfolded triangle) that gives it
%% its value: the triangle of the least value, with the last values of its
%% corners.
down(Ix, ?FAR, _Values, Costs, _Width, _P, _Start, _Top) when element(Ix, Costs) =:= 0 ->
    {?NONE, ?NONE};
down(_Ix, ?FAR, _Values, _Costs, _Width, _P, _Start, _Top) ->
    {?NONE, 0};
down(_Ix, 0, _Values, _Costs, _Width, _P, _Start, _Top) ->
    {0, 0};
down(Ix, Value, Values, Costs, Width, P, Start, Top) ->
    case Value =< Top andalso Start of
        #{Ix := {Value, To}} ->
            bytes(To);
        _ ->
            Cost = element(Ix, Costs),
            D = ((Ix - 1) div Width + P) band 1,
            Up = Ix + Width + D,
            Down = Ix - Width + D - 1,
            Ns = {Ix + 1, Up, Up - 1, Ix - 1, Down, Down + 1},
            if
                element(Ix + 1, Costs) =/= 0, element(Up, Costs) =/= 0, element(Up - 1, Costs) =/= 0,
                element(Ix - 1, Costs) =/= 0, element(Down, Costs) =/= 0, element(Down + 1, Costs) =/= 0 ->
                    %% No blocked neighbor (most cells): no triangle unfolds.
                    V0 = atomics:get(Values, Ix + 1),
                    V1 = atomics:get(Values, Up),
                    V2 = atomics:get(Values, Up - 1),
                    V3 = atomics:get(Values, Ix - 1),
                    V4 = atomics:get(Values, Down),
                    V5 = atomics:get(Values, Down + 1),
                    Best0 = better(0, V0, V1, Cost, {infinity, none, none, none}),
                    Best1 = better(1, V1, V2, Cost, Best0),
                    Best2 = better(2, V2, V3, Cost, Best1),
                    Best3 = better(3, V3, V4, Cost, Best2),
                    Best4 = better(4, V4, V5, Cost, Best3),
                    {T, Corners, A, B} = better(5, V5, V0, Cost, Best4),
                    bytes(plane(Corners, A, B, T, Cost));
                true ->
                    %% The cells across the corners 0 to 5.
                    Ds = {Up + 1, Ix + 2 * Width, Up - 2, Down - 1, Ix - 2 * Width, Down + 2},
                    {T, Corners, A, B} = triangles(0, Ns, Ds, Values, Costs, Cost, {infinity, none, none, none}),
                    bytes(plane(Corners, A, B, T, Cost))
            end
    end.

%% The triangle of the least value of a cell with a blocked neighbor, from
%% the triangle K: {Value, Corners, A, B}, as better/5 gives. A triangle
%% with a blocked corner unfolds: {unfold, N, K} has the open neighbor N
%% (the value A) and the cell across the corner K (the value B), which is in
%% the array of the values, as in unfolded/6.
triangles(6, _Ns, _Ds, _Values, _Costs, _Cost, Best) ->
    Best;
triangles(K, Ns, Ds, Values, Costs, Cost, Best) ->
    Na = element(K + 1, Ns),
    Nb = element((K + 1) rem 6 + 1, Ns),
    Next =
        case {element(Na, Costs), element(Nb, Costs)} of
            {0, 0} -> Best;
            {0, Cb} ->
                Far = atomics:get(Values, element(K + 1, Ds)),
                better_unfolded(K, (K + 1) rem 6, atomics:get(Values, Nb), Far, {Cost, Cb}, Best);
            {Ca, 0} ->
                Far = atomics:get(Values, element(K + 1, Ds)),
                better_unfolded(K, K, atomics:get(Values, Na), Far, {Cost, Ca}, Best);
            _ -> better(K, atomics:get(Values, Na), atomics:get(Values, Nb), Cost, Best)
        end,
    triangles(K + 1, Ns, Ds, Values, Costs, Cost, Next).

%% When the value comes from N alone with the cost of the cell (unfold/4),
%% the cell goes straight to N, as from a triangle with no other corner.
better_unfolded(K, N, A, B, {Cost, Near}, Best = {Least, _, _, _}) ->
    case unfold(A, B, max(Cost, Near)) of
        T when T > A + Cost -> better(N, A, ?FAR, Cost, Best);
        T when T < Least -> {T, {unfold, N, K}, A, B};
        _ -> Best
    end.

%% The triangle K with the values A and B, when its value is less than that
%% of the best triangle before it: {Value, {tri, K}, A, B}.
better(K, A, B, Cost, Best = {Least, _, _, _}) ->
    case tri(A, B, Cost) of
        T when T < Least -> {T, {tri, K}, A, B};
        _ -> Best
    end.

%% The direction down the plane through the cell (the value T) and two
%% corners of its triangle: it is between the directions to the two
%% corners. When the value comes from one corner alone, the direction goes
%% to that corner.
plane({tri, K}, A, B, _T, Cost) when 2 * abs(B - A) >= Cost, A =< B ->
    unit(K);
plane({tri, K}, A, B, _T, Cost) when 2 * abs(B - A) >= Cost ->
    unit((K + 1) rem 6);
plane({tri, K}, A, B, T, _Cost) ->
    {Ax, Ay} = unit(K),
    {Bx, By} = unit((K + 1) rem 6),
    Wa = max(0, T + B - 2 * A),
    Wb = max(0, T + A - 2 * B),
    {Wa * Ax + Wb * Bx, Wa * Ay + Wb * By};
plane({unfold, N, K}, A, B, T, _Cost) ->
    %% The plane through the cell, N (the vector Pv) and the cell across the
    %% corner (the vector Qv), and its direction down in the cone of Pv and
    %% Qv.
    {Px, Py} = unit(N),
    {Ux, Uy} = unit(K),
    {Vx, Vy} = unit((K + 1) rem 6),
    {Qx, Qy} = {Ux + Vx, Uy + Vy},
    Det = Px * Qy - Py * Qx,
    Dx = ((T - A) * Qy - Py * (T - B)) / Det,
    Dy = (Px * (T - B) - (T - A) * Qx) / Det,
    case {(Dx * Qy - Dy * Qx) / Det, (Px * Dy - Py * Dx) / Det} of
        {Alpha, _} when Alpha < 0 -> {Qx, Qy};
        {_, Beta} when Beta < 0 -> {Px, Py};
        _ -> {Dx, Dy}
    end.

bytes({Gx, Gy}) ->
    Length = math:sqrt(Gx * Gx + Gy * Gy),
    {round(127 * Gx / Length), round(127 * Gy / Length)}.

%% --- What a field is ----------------------------------------------------

-spec is_field(term()) -> boolean().
is_field(Term) -> is_record(Term, boids_hex_field).

-spec size(field()) -> {pos_integer(), pos_integer()}.
size(#boids_hex_field{grid = Size}) -> Size.

-spec cell_size(field()) -> float().
cell_size(#boids_hex_field{cell_size = Width}) -> Width.

-spec origin(field()) -> {float(), float()}.
origin(#boids_hex_field{origin = Origin}) -> Origin.

-spec goals(field()) -> [cell()].
goals(#boids_hex_field{goals = Goals}) -> Goals.

%% --- The reads ----------------------------------------------------------
%%
%% A position goes to the frame, in widths from the center of the cell
%% {0, 0}. The centers of the hexagons make triangles of three
%% neighbors, and a position is in one of them: its three corners, each
%% with its barycentric weight. The corner with the largest weight is
%% the nearest center, so it is the hexagon of the position.

-spec direction(field(), vec()) -> {float(), float()}.
direction(Field, Pos) ->
    Local = local(Field, Pos),
    Corners = [{_, Cell} | _] = triangle(Local),
    case vector(Field, Cell) of
        wall ->
            world(Field, out(Field, Cell, Local));
        none ->
            {0.0, 0.0};
        {0, 0} ->
            {0.0, 0.0};
        Own ->
            case within(Field, Cell) of
                true -> world(Field, direction(Field, Corners, Own, Cell, Local));
                false -> {0.0, 0.0}
            end
    end.

%% The direction in a cell with a way, in the limit: the mean of the
%% directions of the three corners of the triangle, with their weights.
%% Near a wall (a neighbor of the cell has no way), the direction goes to
%% the center of the next cell of the way. The triangle has the cell and
%% two of its neighbors. A blocked cell that is not a neighbor is 1 /
%% sqrt(3) widths or more from the hexagon of the cell, so the mean does
%% not lead a boid into it at the next step.
direction(Field, Corners, Own, Cell, Local) ->
    case lists:all(fun(K) -> is_tuple(vector(Field, step(Cell, K))) end, [0, 1, 2, 3, 4, 5]) of
        true -> mean([{Weight, vector(Field, Corner)} || {Weight, Corner} <- Corners], Own);
        false -> to_center(Field, Own, Cell, Local)
    end.

%% Between two cells with opposite directions (two goals), the mean can be
%% zero: then the direction is that of the cell of the position. The
%% directions have the length 127, and the weights have the errors of the
%% floats: a mean of a length less than 1.0e-6 is zero.
mean(Vectors, Own) ->
    Sx = lists:sum([Weight * Dx || {Weight, {Dx, _Dy}} <- Vectors]),
    Sy = lists:sum([Weight * Dy || {Weight, {_Dx, Dy}} <- Vectors]),
    case math:sqrt(Sx * Sx + Sy * Sy) of
        Length when Length > 1.0e-6 -> {Sx / Length, Sy / Length};
        _ -> boids_vec:normalize(Own)
    end.

%% The direction from a place in a cell to the center of the next cell of
%% the way. Of the cells around with a smaller value (next/2) at 45 degrees
%% or less from the direction of the cell, the next cell is the one with
%% the steepest way down: the largest drop of the cost for each width.
%% Beside a wall along a column of pointy hexagons, the cell across a
%% corner in the same column is steeper than a neighbor: when the values
%% come straight along the wall, the drop for each width is the cost of 1
%% width to it, and of sqrt(3) / 2 widths to a neighbor at 30 degrees. So
%% the way goes straight along the wall, and not in a zigzag. When no cell
%% is in the 45 degrees, the next cell is the one whose direction is the
%% nearest. A line from a place of the cell to the center of a neighbor,
%% or of a cell across a corner, stays in the cell, the next cell and the
%% two neighbors beside them.
to_center(Field, Direction, Cell, {U, V}) ->
    {Own, Next} = next(Field, Cell),
    {Dx, Dy} = boids_vec:normalize(Direction),
    %% A cell in the 45 degrees ({true, ...}) comes before each other cell
    %% ({false, ...}).
    {_, _, _, To} = lists:max([choice(Dx * Ux + Dy * Uy, Own - Value, Length, To) || {{Ux, Uy}, Length, To, Value} <- Next]),
    {Cu, Cv} = center(To),
    boids_vec:normalize({Cu - U, Cv - V}).

%% The order of a cell around for to_center/4, from the cosine of the
%% angle between its direction and the direction of the cell, the drop of
%% the cost to it, and its distance.
choice(Cos, Drop, Length, To) when Cos >= ?COS45 -> {true, Drop / Length, -Length, To};
choice(Cos, _Drop, _Length, To) -> {false, Cos, 0, To}.

%% The cells around a cell with a smaller value, for the next step of a
%% way: {Own, Next}, each one {Direction, Length, Cell, Value}. These are
%% the neighbors (at 1 width), and the cells across a corner (at sqrt(3)
%% widths) when the two neighbors beside them have a value. When there is
%% no such cell, they are the cells across a corner beside a blocked
%% neighbor: the step goes along the edge of the blocked hexagon, as the
%% value of an unfolded triangle comes. The value of a cell comes from
%% corners with smaller values, so there is a next cell, but at a goal.
next(Field, Cell) ->
    Own = value(Field, Cell),
    Around = [{unit(K), step(Cell, K), value(Field, step(Cell, K))} || K <- [0, 1, 2, 3, 4, 5]],
    Lower = [{Unit, 1.0, To, Value} || {Unit, To, Value} <- Around, is_float(Value), Value < Own],
    Across = [
        {{(Ax + Bx) / ?SQRT3, (Ay + By) / ?SQRT3}, ?SQRT3, To, Value, Va =/= none andalso Vb =/= none}
     || {K, {{Ax, Ay}, A, Va}, {{Bx, By}, _B, Vb}} <- lists:zip3([1, 2, 3, 4, 5, 0], Around, tl(Around) ++ [hd(Around)]),
        Va =/= none orelse Vb =/= none,
        To <- [step(A, K)],
        Value <- [value(Field, To)],
        is_float(Value),
        Value < Own
    ],
    case Lower ++ [{Unit, Length, To, Value} || {Unit, Length, To, Value, true} <- Across] of
        [] -> {Own, [{Unit, Length, To, Value} || {Unit, Length, To, Value, false} <- Across]};
        Next -> {Own, Next}
    end.

%% The direction from a place in a blocked cell, or out of the grid, to
%% the center of the nearest cell with a way to a goal, in the limit, at
%% ?OUT rings of hexagons or less. Zero when there is no such cell.
out(Field, {Q, R}, {U, V}) ->
    Cells = [
        {Du * Du + Dv * Dv, Du, Dv}
     || Dq <- lists:seq(-?OUT, ?OUT),
        Dr <- lists:seq(max(-?OUT, -Dq - ?OUT), min(?OUT, -Dq + ?OUT)),
        Cell <- [{Q + Dq, R + Dr}],
        is_tuple(vector(Field, Cell)),
        within(Field, Cell),
        {Cu, Cv} <- [center(Cell)],
        Du <- [Cu - U],
        Dv <- [Cv - V]
    ],
    case Cells of
        [] ->
            {0.0, 0.0};
        _ ->
            {Square, Du, Dv} = lists:min(Cells),
            Length = math:sqrt(Square),
            {Du / Length, Dv / Length}
    end.

%% A position in the frame, in widths from the center of the cell {0, 0}.
local(#boids_hex_field{flat = false, cell_size = W, zero = {Zx, Zy}}, {X, Y}) -> {(X - Zx) / W, (Y - Zy) / W};
local(#boids_hex_field{flat = true, cell_size = W, zero = {Zx, Zy}}, {X, Y}) -> {(Y - Zy) / W, (X - Zx) / W}.

%% A position from the frame to the world, and a direction.
world(#boids_hex_field{flat = false}, Vector) -> Vector;
world(#boids_hex_field{flat = true}, {U, V}) -> {V, U}.

%% The center of an axial cell in the world, as boids_grid:center/2 gives
%% it.
place(#boids_hex_field{flat = Flat, even = Even, layout = Layout}, {Q, R}) ->
    boids_hex:center(Layout, frame(Flat, {Q + ((R + Even) bsr 1), R})).

%% The triangle of centers around a position of the frame: its three
%% axial cells, each after its weight, the largest weight first.
triangle({U, V}) ->
    R = V / ?HALF_SQRT3,
    Q = U - R / 2,
    Q0 = floor(Q),
    R0 = floor(R),
    Fq = Q - Q0,
    Fr = R - R0,
    Corners =
        case Fq + Fr < 1 of
            true -> [{1 - Fq - Fr, {Q0, R0}}, {Fq, {Q0 + 1, R0}}, {Fr, {Q0, R0 + 1}}];
            false -> [{Fq + Fr - 1, {Q0 + 1, R0 + 1}}, {1 - Fr, {Q0 + 1, R0}}, {1 - Fq, {Q0, R0 + 1}}]
        end,
    lists:reverse(lists:sort(Corners)).

%% The center of an axial cell in the frame.
center({Q, R}) -> {Q + R / 2, R * ?HALF_SQRT3}.

-spec step(axial(), 0..5) -> axial().
step({Q, R}, 0) -> {Q + 1, R};
step({Q, R}, 1) -> {Q, R + 1};
step({Q, R}, 2) -> {Q - 1, R + 1};
step({Q, R}, 3) -> {Q - 1, R};
step({Q, R}, 4) -> {Q, R - 1};
step({Q, R}, 5) -> {Q + 1, R - 1}.

%% The offset of the window of an axial cell, in bytes for the size Size of
%% a cell, or out (a cell of the grid out of the window) or wall (a cell
%% outside the grid).
offset(Field, {Q, R}, Size) ->
    #boids_hex_field{even = Even, first = {A0, B0}, cols = Cols, rows = Rows, frame = {Along, Across}} = Field,
    A = Q + ((R + Even) bsr 1),
    if
        A >= A0, A < A0 + Cols, R >= B0, R < B0 + Rows -> ((R - B0) * Cols + A - A0) * Size;
        A >= 0, A < Along, R >= 0, R < Across -> out;
        true -> wall
    end.

%% The direction of a cell as it is in the binary, as vector/3 of
%% boids_field.
vector(Field = #boids_hex_field{dirs = Dirs}, Cell) ->
    case offset(Field, Cell, 2) of
        out ->
            none;
        wall ->
            wall;
        Offset ->
            case Dirs of
                <<_:Offset/binary, ?NONE:8/signed, ?NONE:8/signed, _/binary>> -> wall;
                <<_:Offset/binary, ?NONE:8/signed, _/binary>> -> none;
                <<_:Offset/binary, Dx:8/signed, Dy:8/signed, _/binary>> -> {Dx, Dy}
            end
    end.

within(#boids_hex_field{limit = infinity}, _Cell) ->
    true;
within(Field = #boids_hex_field{limit = Limit}, Cell) ->
    value(Field, Cell) =< Limit.

%% The cost of a cell to its goal, or none.
value(Field = #boids_hex_field{costs = Costs}, Cell) ->
    case offset(Field, Cell, 4) of
        Offset when is_integer(Offset) ->
            case Costs of
                <<_:Offset/binary, Value:32/float, _/binary>> when Value >= 0 -> Value;
                _ -> none
            end;
        _ ->
            none
    end.

-spec has_way(field(), vec()) -> boolean().
has_way(Field, Pos) ->
    [{_, Cell} | _] = triangle(local(Field, Pos)),
    is_tuple(vector(Field, Cell)) andalso within(Field, Cell).

%% The mean of the costs of the corners of the triangle that have a way,
%% with their weights.
-spec distance(field(), vec()) -> float() | infinity.
distance(Field = #boids_hex_field{limit = Limit}, Pos) ->
    Corners = [{_, Cell} | _] = triangle(local(Field, Pos)),
    case value(Field, Cell) of
        none ->
            infinity;
        Own when Own > Limit ->
            infinity;
        _Own ->
            Values = [{Weight, Value} || {Weight, Corner} <- Corners, Value <- [value(Field, Corner)], Value =/= none],
            lists:sum([Weight * Value || {Weight, Value} <- Values]) / lists:sum([Weight || {Weight, _} <- Values])
    end.

%% The way down the field in steps of half a width, and then from cell to
%% cell, as path/2 of boids_field.
-spec path(field(), vec()) -> [vec()].
path(Field = #boids_hex_field{cell_size = W, least = Least}, Pos = {X, Y}) ->
    case distance(Field, Pos) of
        infinity ->
            [];
        Cost ->
            Start = {float(X), float(Y)},
            All = Field#boids_hex_field{limit = infinity},
            Way = [Last | _] = walk(All, Start, Cost, Least, [Start]),
            Down = [End | _] = descend(All, cell(Field, Last), Way),
            Goal = place(Field, cell(Field, End)),
            boids_field:straight(lists:reverse([Goal || Goal =/= End] ++ Down), W / 10)
    end.

walk(Field = #boids_hex_field{cell_size = W}, Pos = {X, Y}, Cost, Least, Way) ->
    {Dx, Dy} = direction(Field, Pos),
    Next = {X + Dx * ?STEP * W, Y + Dy * ?STEP * W},
    case Cost > 1.5 * Least andalso distance(Field, Next) of
        Less when is_float(Less), Less =< Cost - Least / 20 -> walk(Field, Next, Less, Least, [Next | Way]);
        _ -> Way
    end.

%% From cell to cell, to a goal: the end of a way, where the steps of
%% walk/5 stop. The next cell (next/2) is the one with the steepest way
%% down: the largest drop of the cost for each width. Of two cells with the
%% same drop, the neighbor is before the cell across a corner.
descend(Field, Cell, Way) ->
    case next(Field, Cell) of
        {_Own, []} ->
            Way;
        {Own, Next} ->
            {_, _, To} = lists:max([{(Own - Value) / Length, -Length, To} || {_Unit, Length, To, Value} <- Next]),
            descend(Field, To, [place(Field, To) | Way])
    end.

%% The axial cell of a position of the world.
cell(Field, Pos) ->
    [{_, Cell} | _] = triangle(local(Field, Pos)),
    Cell.
