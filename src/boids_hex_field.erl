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

%% The largest number of rings of hexagons between a goal and a cell with
%% a value of not more than Value times the least cost (see grow/7).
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
%% value from a triangle (tri/3): from one or two neighbors with smaller
%% values. These neighbors are in the inner part, with their values of
%% all the grid. A neighbor of a cell is in the column and the row of the
%% cell, or in the next or the last one, so X is in the window, and its
%% triangle gives it its value of all the grid. A cell of the start can
%% have its value from a goal: the cost of a straight line in cells with
%% the cost of the goal. Each cell of the parallelogram between X and the
%% goal (sight/5) is a cell of the start with a smaller value. So these
%% cells are in the inner part, and the window has the same start for X.
%% In each case, X has a value of not more than Stop in the window, and
%% it is out of the inner part: the check finds it.
%%
%% The cells beside a cell in the limit are then in the inner part, so
%% the largest cost of the window is not less than their costs, and they
%% have their values.
%%
%% The far sides. A value grows from cell to cell by sqrt(3) / 2 of the
%% least cost or more: the value of a triangle is not less than the
%% smaller value of its two corners and sqrt(3) / 2 of the cost of the
%% cell, the height of the triangle (tri/3). A cell of the start has the
%% cost of a straight line, and a cell at N rings from a goal is at
%% N * sqrt(3) / 2 widths or more from it. So a cell with a value of not
%% more than Stop is at rings(Stop / Least) rings or less from a goal, and
%% a step from a cell to a neighbor changes its column by 1 or less, and
%% its row by 1 or less. A side at that number of cells and ?OUT + 2 more
%% passes the check. Far changes when a larger window has a larger cost
%% or a smaller least cost.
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
            case check(Field, Size, Inner, Reaches, Far) of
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
check({Values, _, Width, _, _, _, _, Stop}, {Cols, Rows}, Inner, Reaches, Far) ->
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

%% The reach of a side for the next march, as side/7 of boids_field. A
%% side that fails the check moves out by an estimate: from the least
%% value Value near it, the march can go rings((Stop - Value) / Least)
%% rings more. The reach of the side becomes 2 times larger or more, and
%% not more than Far.
side(true, Room, Reach, Lines, Values, Stop, Far) when Room < ?OUT + 2 ->
    Value = lists:min([least(Values, Ix, Step, Count, ?FAR) || {Ix, Step, Count} <- Lines]),
    min(Far, max(2 * Reach, Reach + rings((Stop - Value) / ?ONE) + ?OUT + 2));
side(_Inner, _Room, Reach, _Lines, _Values, _Stop, _Far) ->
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
%% The buckets of boids_field. A cell that the march takes gives a value
%% to each of its 6 neighbors. A neighbor N in the direction K makes two
%% triangles with the cell: with the neighbors in the directions K - 1
%% and K + 1, which are also neighbors of N. The value of N is the
%% smaller value of the two triangles (tri/3), when it is smaller than
%% the value of N. The other triangles of N do not change: each one gets
%% its value when the march takes one of its corners. The value of a cell
%% is thus the least value of its 6 triangles, and the march comes to the
%% same values in each order of the cells: each value is the value of a
%% triangle with the last values of its corners, and a triangle gives a
%% smaller value only with smaller values.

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
            %% The neighbors in the directions 0 to 5.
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
            Buckets1 = update(Value, N0, V0, V5, V1, Buckets0, Values, Costs),
            Buckets2 = update(Value, N1, V1, V0, V2, Buckets1, Values, Costs),
            Buckets3 = update(Value, N2, V2, V1, V3, Buckets2, Values, Costs),
            Buckets4 = update(Value, N3, V3, V2, V4, Buckets3, Values, Costs),
            Buckets5 = update(Value, N4, V4, V3, V5, Buckets4, Values, Costs),
            Buckets6 = update(Value, N5, V5, V4, V0, Buckets5, Values, Costs),
            relax(Cells, Key, Buckets6, Values, Costs, Width, P);
        _Smaller ->
            relax(Cells, Key, Buckets0, Values, Costs, Width, P)
    end;
relax([], _Key, Buckets, _Values, _Costs, _Width, _P) ->
    Buckets.

%% The value of the neighbor Ix (with the value Old) from the cell with
%% the value From, and the values Left and Right of the two neighbors of
%% the two that make triangles with them.
update(From, _Ix, Old, _Left, _Right, Buckets, _Values, _Costs) when Old =< From ->
    Buckets;
update(From, Ix, Old, Left, Right, Buckets, Values, Costs) ->
    case element(Ix, Costs) of
        0 -> Buckets;
        Cost -> lower(Old, min(tri(From, Left, Cost), tri(From, Right, Cost)), Ix, Buckets, Values)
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
%% B - A = Cost / 2. The value is A and sqrt(3) / 2 of the cost or more
%% (at A = B), so it grows from cell to cell (grow/7). As integers, the
%% value is the floor of the value of the equation, with an exact integer
%% square root (isqrt/1): it does not become smaller when A or B becomes
%% larger, so the march comes to the same values in each order of the
%% cells. The square root of a float can be 1 more or less than the
%% integer square root.
tri(A, ?FAR, Cost) ->
    A + Cost;
tri(A, B, Cost) when B < A ->
    tri(B, A, Cost);
tri(A, B, Cost) when 2 * (B - A) >= Cost ->
    A + Cost;
tri(A, B, Cost) ->
    Gap = B - A,
    A + (Gap + isqrt(3 * (Cost * Cost - Gap * Gap))) div 2.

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
%% the plane through the triangle that gives it its value: the triangle
%% of the least value, with the last values of its corners.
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
            {T, K, A, B} = better(5, V5, V0, Cost, Best4),
            bytes(plane(K, A, B, T, Cost))
    end.

%% The triangle K, with the values A and B, when its value is less than
%% that of the best triangle before it: {Value, K, A, B}. A triangle with
%% no value at its two corners has no value.
better(_K, ?FAR, ?FAR, _Cost, Best) ->
    Best;
better(K, A, B, Cost, Best = {Least, _, _, _}) ->
    case tri(A, B, Cost) of
        T when T < Least -> {T, K, A, B};
        _ -> Best
    end.

%% The direction down the plane through the cell (the value T) and its
%% neighbors in the directions K (A) and K + 1 (B): it is between the two
%% directions. When the value comes from one corner alone, the direction
%% goes to that corner.
plane(K, A, B, _T, Cost) when 2 * abs(B - A) >= Cost, A =< B ->
    unit(K);
plane(K, A, B, _T, Cost) when 2 * abs(B - A) >= Cost ->
    unit((K + 1) rem 6);
plane(K, A, B, T, _Cost) ->
    {Ax, Ay} = unit(K),
    {Bx, By} = unit((K + 1) rem 6),
    Wa = max(0, T + B - 2 * A),
    Wb = max(0, T + A - 2 * B),
    {Wa * Ax + Wb * Bx, Wa * Ay + Wb * By}.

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
%% the way, as on squares: a neighbor, or the cell across a corner (beside
%% two neighbors, at sqrt(3) widths), whose direction is the nearest to the
%% direction of the cell. The next cell has a way. A cell across a corner
%% is the next cell only when the two neighbors beside it have a way: a
%% way does not go along the edge of a blocked cell. The direction of a
%% cell goes to a neighbor with a smaller value (plane/5), or straight to
%% its goal across open cells, so there is such a cell. A line from a place
%% of the cell to the center of the next cell stays in these cells.
to_center(Field, {Dx, Dy}, Cell, {U, V}) ->
    Way = fun(C) -> is_tuple(vector(Field, C)) end,
    Beside = [{unit(K), step(Cell, K)} || K <- [0, 1, 2, 3, 4, 5]],
    Across = [
        {{(Ax + Bx) / ?SQRT3, (Ay + By) / ?SQRT3}, step(A, K)}
     || {K, {{Ax, Ay}, A}, {{Bx, By}, B}} <- lists:zip3([1, 2, 3, 4, 5, 0], Beside, tl(Beside) ++ [hd(Beside)]),
        Way(A),
        Way(B)
    ],
    {_, Next} = lists:max([{Dx * Ux + Dy * Uy, To} || {{Ux, Uy}, To} <- Beside ++ Across, Way(To)]),
    {Cu, Cv} = center(Next),
    boids_vec:normalize({Cu - U, Cv - V}).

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
%% walk/5 stop. The next cell is the cell around with the steepest way
%% down: the largest drop of the cost for each width. The cells around are
%% the neighbors (at 1 width), and the cells across a corner (at sqrt(3)
%% widths) when the two neighbors beside them have a cost. Of two cells
%% with the same drop, the neighbor is before the cell across a corner.
descend(Field, Cell, Way) ->
    Own = value(Field, Cell),
    Costs = [{value(Field, step(Cell, K)), K, step(Cell, K)} || K <- [0, 1, 2, 3, 4, 5]],
    Across = [
        {Value, ?SQRT3, Next}
     || {{Va, K, A}, {Vb, _, _}} <- lists:zip(Costs, tl(Costs) ++ [hd(Costs)]),
        Va =/= none,
        Vb =/= none,
        Next <- [step(A, (K + 1) rem 6)],
        Value <- [value(Field, Next)]
    ],
    Around = [{Value, 1.0, Next} || {Value, _K, Next} <- Costs] ++ Across,
    case [{(Own - Value) / Length, -Length, Next} || {Value, Length, Next} <- Around, is_float(Value), Value < Own] of
        [] ->
            Way;
        Lower ->
            {_, _, Next} = lists:max(Lower),
            descend(Field, Next, [place(Field, Next) | Way])
    end.

%% The axial cell of a position of the world.
cell(Field, Pos) ->
    [{_, Cell} | _] = triangle(local(Field, Pos)),
    Cell.
