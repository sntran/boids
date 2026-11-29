-module(boids_hex).
-moduledoc false.

%% The geometry of a grid of regular hexagons: the calculations of
%% boids_grid for the shape {hex, Orientation, Offset}. This module has
%% no costs: boids_grid reads them.
%%
%% The cells are in offset coordinates {I, J}, the column and the row,
%% as boids_grid has them. The calculations change them to axial
%% coordinates {Q, R} (the cube coordinates {Q, R, S} with no S, because
%% Q + R + S = 0), and back. See "Hexagonal Grids" of Red Blob Games.
%%
%% A flat grid is a pointy grid with x and y changed. The functions
%% change the axes at the start and at the end, and between they work
%% on pointy hexagons in a frame {U, V}: a row of hexagons is along U,
%% and the rows are one after the other along V. Each row in offset is
%% half a hexagon farther along U. In that frame:
%%
%% - W is the width of a hexagon (the distance between the centers of
%%   two neighbors), and S = W / sqrt(3) is the length of a side.
%% - The center of the axial cell {Q, R} is at
%%   {W * (Q + R / 2), W * sqrt(3) / 2 * R} from the center of the cell
%%   {0, 0}.
%% - The 6 edges of a hexagon have the numbers 0 to 5. The normal of
%%   the edge E is at 60 * E degrees, and the neighbor across it is
%%   the axial cell plus step(E).
%% - A hexagon is in 3 slabs: the slab K has the points P with
%%   |N(K) . (P - Center)| =< W / 2, for the normals N(0), N(1) and
%%   N(2) of the edges 0, 1 and 2. In units of W, the slab K of the
%%   axial cell {Q, R} has its middle at Q + R / 2, Q / 2 + R and
%%   (R - Q) / 2.

-export([layout/4, cell/2, center/2, bounds/3, period/3]).
-export([neighbors/2, ring/3, far/2, span/3, facing/3, nearest/3, into/3]).
-export([axial/2, offset/2, step/2, inside/3, line/3, exits/2, point/2, start/1, normal/2]).

-export_type([layout/0, axial/0, edge/0, line/0]).

-record(layout, {
    flat :: boolean(),
    %% 1 when the even rows (pointy) or columns (flat) are in offset,
    %% and 0 when the odd ones are.
    even :: 0 | 1,
    %% The width of a hexagon.
    width :: float(),
    origin :: {float(), float()},
    %% The center of the cell {0, 0}, in the world.
    zero :: {float(), float()}
}).

%% A line from From to To. For each slab K: the place of From in units
%% of W (aK), the size of the change along the line (mK), the direction
%% of the change (sK: 1, -1 or 0), and the edge on the side where the line
%% goes (eK, or none). The length of the line is in units of W.
-record(line, {
    from :: vec(),
    to :: vec(),
    a0 :: float(),
    a1 :: float(),
    a2 :: float(),
    m0 :: float(),
    m1 :: float(),
    m2 :: float(),
    s0 :: -1 | 0 | 1,
    s1 :: -1 | 0 | 1,
    s2 :: -1 | 0 | 1,
    e0 :: edge() | none,
    e1 :: edge() | none,
    e2 :: edge() | none,
    length :: float()
}).

-opaque layout() :: #layout{}.
-type axial() :: {integer(), integer()}.
-type edge() :: 0..5.
-type vec() :: {number(), number()}.
-opaque line() :: #line{}.

-define(SQRT3, 1.7320508075688772).
-define(HALF_SQRT3, 0.8660254037844386).

%% The part of a hexagon between a point and the edges of the hexagon,
%% in widths of a hexagon: the gap of boids_grid.
-define(GAP, 1.0e-6).

%% Two edges where a line goes out of a hexagon at two points nearer
%% than this, in widths of a hexagon, are a corner.
-define(CORNER, 1.0e-9).

%% A line goes out of a hexagon a very short distance before its edge,
%% in widths of a hexagon. Thus a line that ends in a hexagon ends at
%% this distance from its edges or more, and cell/2 gives that hexagon
%% also with the errors of the floats.
-define(EDGE, 1.0e-10).

-spec layout(pointy | flat, odd | even, float(), {float(), float()}) -> layout().
layout(Orientation, Offset, Width, Origin = {Ox, Oy}) ->
    Even =
        case Offset of
            odd -> 0;
            even -> 1
        end,
    %% The center of the cell {0, 0}: half a hexagon along U, and one
    %% more half when the row 0 is in offset.
    U = Width * (0.5 + 0.5 * Even),
    V = Width / ?SQRT3,
    Zero =
        case Orientation of
            pointy -> {Ox + U, Oy + V};
            flat -> {Ox + V, Oy + U}
        end,
    #layout{flat = Orientation =:= flat, even = Even, width = Width, origin = Origin, zero = Zero}.

%% The cell of a position: the hexagon that has it, with the rounding of
%% the cube coordinates.
-spec cell(layout(), vec()) -> {integer(), integer()}.
cell(#layout{flat = false, even = Even, width = W, zero = {Zx, Zy}}, {X, Y}) ->
    {Q, R} = round_axial((X - Zx) / W, (Y - Zy) / (W * ?HALF_SQRT3)),
    {Q + ((R + Even) bsr 1), R};
cell(#layout{flat = true, even = Even, width = W, zero = {Zx, Zy}}, {X, Y}) ->
    {Q, R} = round_axial((Y - Zy) / W, (X - Zx) / (W * ?HALF_SQRT3)),
    {R, Q + ((R + Even) bsr 1)}.

%% U and R in units of the frame: U along the row, R the row.
round_axial(U, R) ->
    Q = U - R / 2,
    S = -Q - R,
    Rq = round(Q),
    Rr = round(R),
    Rs = round(S),
    Dq = abs(Rq - Q),
    Dr = abs(Rr - R),
    Ds = abs(Rs - S),
    if
        Dq > Dr, Dq > Ds -> {-Rr - Rs, Rr};
        Dr > Ds -> {Rq, -Rq - Rs};
        true -> {Rq, Rr}
    end.

-spec center(layout(), {integer(), integer()}) -> vec().
center(L = #layout{flat = false}, {I, J}) ->
    {U, V} = frame_center(L, I, J),
    {Ox, Oy} = L#layout.origin,
    {Ox + U, Oy + V};
center(L = #layout{flat = true}, {I, J}) ->
    {U, V} = frame_center(L, J, I),
    {Ox, Oy} = L#layout.origin,
    {Ox + V, Oy + U}.

%% The center of the cell {A, B} of the frame (A along the row, B the
%% row), from the origin.
frame_center(#layout{even = Even, width = W}, A, B) ->
    {W * (A + 0.5 + 0.5 * ((B band 1) bxor Even)), W / ?SQRT3 * (1 + 1.5 * B)}.

%% The rectangle around all the hexagons of Cols x Rows cells.
-spec bounds(layout(), pos_integer(), pos_integer()) -> {vec(), vec()}.
bounds(#layout{flat = Flat, width = W, origin = {Ox, Oy}}, Cols, Rows) ->
    {Along, Across} =
        case Flat of
            false -> {Cols, Rows};
            true -> {Rows, Cols}
        end,
    {U, V} = {(Along + 0.5) * W, (1.5 * Across + 0.5) * W / ?SQRT3},
    case Flat of
        false -> {{Ox, Oy}, {Ox + U, Oy + V}};
        true -> {{Ox, Oy}, {Ox + V, Oy + U}}
    end.

%% The size of a box in which the grid repeats, or none: the grid
%% repeats only with an even number of the rows in offset.
-spec period(layout(), pos_integer(), pos_integer()) -> vec() | none.
period(#layout{flat = false, width = W}, Cols, Rows) when Rows rem 2 =:= 0 ->
    {Cols * W, Rows * W * ?HALF_SQRT3};
period(#layout{flat = true, width = W}, Cols, Rows) when Cols rem 2 =:= 0 ->
    {Cols * W * ?HALF_SQRT3, Rows * W};
period(_Layout, _Cols, _Rows) ->
    none.

%% --- The cells around a cell -------------------------------------

-spec axial(layout(), {integer(), integer()}) -> axial().
axial(#layout{flat = false, even = Even}, {I, J}) -> {I - ((J + Even) bsr 1), J};
axial(#layout{flat = true, even = Even}, {I, J}) -> {J - ((I + Even) bsr 1), I}.

-spec offset(layout(), axial()) -> {integer(), integer()}.
offset(#layout{flat = false, even = Even}, {Q, R}) -> {Q + ((R + Even) bsr 1), R};
offset(#layout{flat = true, even = Even}, {Q, R}) -> {R, Q + ((R + Even) bsr 1)}.

%% The neighbor across the edge E.
-spec step(axial(), edge()) -> axial().
step({Q, R}, 0) -> {Q + 1, R};
step({Q, R}, 1) -> {Q, R + 1};
step({Q, R}, 2) -> {Q - 1, R + 1};
step({Q, R}, 3) -> {Q - 1, R};
step({Q, R}, 4) -> {Q, R - 1};
step({Q, R}, 5) -> {Q + 1, R - 1}.

%% The 6 cells around a cell.
-spec neighbors(layout(), {integer(), integer()}) -> [{integer(), integer()}].
neighbors(L, Cell) ->
    Hex = axial(L, Cell),
    [offset(L, step(Hex, E)) || E <- [0, 1, 2, 3, 4, 5]].

%% The cells at R cells from a cell: a ring of 6 * R cells. The ring
%% starts at the corner across the edge 4, and goes round.
-spec ring(layout(), {integer(), integer()}, non_neg_integer()) -> [{integer(), integer()}].
ring(_L, Cell, 0) ->
    [Cell];
ring(L, Cell, R) ->
    {Q, R0} = axial(L, Cell),
    {_, Cells} = lists:foldl(
        fun(E, {Hex, Acc}) -> go(L, Hex, E, R, Acc) end,
        {{Q, R0 - R}, []},
        [0, 1, 2, 3, 4, 5]
    ),
    lists:reverse(Cells).

go(_L, Hex, _E, 0, Acc) -> {Hex, Acc};
go(L, Hex, E, N, Acc) -> go(L, step(Hex, E), E, N - 1, [offset(L, Hex) | Acc]).

%% The least distance from the center of a cell to a point of a hexagon
%% at N cells from it, or more: the centers of two hexagons at N cells
%% are at N * W * sqrt(3) / 2 or more, and a corner of a hexagon is at
%% S from its center.
-spec far(layout(), pos_integer()) -> float().
far(#layout{width = W}, N) -> N * W * ?HALF_SQRT3 - W / ?SQRT3.

%% The cells that can touch a rectangle: {I0, I1, J0, J1}. Some of them
%% do not touch it.
-spec span(layout(), vec(), vec()) -> {integer(), integer(), integer(), integer()}.
span(#layout{flat = false, width = W, origin = {Ox, Oy}}, {X0, Y0}, {X1, Y1}) ->
    {A0, A1} = along(W, X0 - Ox, X1 - Ox),
    {B0, B1} = across(W, Y0 - Oy, Y1 - Oy),
    {A0, A1, B0, B1};
span(#layout{flat = true, width = W, origin = {Ox, Oy}}, {X0, Y0}, {X1, Y1}) ->
    {A0, A1} = along(W, Y0 - Oy, Y1 - Oy),
    {B0, B1} = across(W, X0 - Ox, X1 - Ox),
    {B0, B1, A0, A1}.

%% A hexagon of the column A is from W * A to W * (A + 1.5) along U.
along(W, Low, High) -> {ceil(Low / W - 1.5), floor(High / W)}.

%% A hexagon of the row B is from 1.5 * S * B to S * (1.5 * B + 2)
%% along V.
across(W, Low, High) ->
    S = W / ?SQRT3,
    {ceil((Low - 2 * S) / (1.5 * S)), floor(High / (1.5 * S))}.

%% The cells across the edges of a cell that face a position: one for
%% each slab, on the side of the position. The other cells are not
%% nearer to the position than the cell.
-spec facing(layout(), {integer(), integer()}, vec()) -> [{integer(), integer()}].
facing(L, Cell, Pos) ->
    {U, V} = local(L, Cell, Pos),
    Hex = axial(L, Cell),
    [
        offset(L, step(Hex, if Dot > 0 -> E; true -> E + 3 end))
     || {E, Dot} <- [{0, U}, {1, 0.5 * U + ?HALF_SQRT3 * V}, {2, -0.5 * U + ?HALF_SQRT3 * V}],
        Dot /= 0
    ].

%% A position from the center of a cell, in the frame.
local(L = #layout{flat = Flat}, Cell, {X, Y}) ->
    {Cx, Cy} = center(L, Cell),
    case Flat of
        false -> {X - Cx, Y - Cy};
        true -> {Y - Cy, X - Cx}
    end.

%% --- The nearest points ------------------------------------------

%% The point of a hexagon that is the nearest to a position: the
%% position when it is in the hexagon, or a point of the edge whose
%% normal is the nearest to the direction of the position. In the frame
%% of that edge (its normal N, and T along it), the position {P, Q}
%% goes to {min(P, W / 2), Q}, and Q stays from -S / 2 to S / 2. A
%% position in the hexagon does not change: its Q is in these limits.
-spec nearest(layout(), {integer(), integer()}, vec()) -> vec().
nearest(L = #layout{flat = Flat, width = W}, Cell, Pos) ->
    {U, V} = local(L, Cell, Pos),
    A = 0.5 * U,
    B = ?HALF_SQRT3 * V,
    {P, E} = lists:max([{U, 0}, {A + B, 1}, {B - A, 2}, {-U, 3}, {-A - B, 4}, {A - B, 5}]),
    {Nu, Nv} = frame_normal(E),
    Half = W / (2 * ?SQRT3),
    Q = Nu * V - Nv * U,
    Out = max(P - W / 2, 0.0),
    In = min(max(Q, -Half), Half) - Q,
    {Pu, Pv} = {U - Out * Nu - In * Nv, V - Out * Nv + In * Nu},
    {Cx, Cy} = center(L, Cell),
    case Flat of
        false -> {Cx + Pu, Cy + Pv};
        true -> {Cx + Pv, Cy + Pu}
    end.

%% A point of a hexagon (on an edge, or in it), moved a very short
%% distance into the hexagon: the point moves to the center by 2 * GAP
%% of its distance, so it is at GAP widths from each edge, or more.
-spec into(layout(), {integer(), integer()}, vec()) -> vec().
into(L, Cell, {X, Y}) ->
    {Cx, Cy} = center(L, Cell),
    K = 1 - 2 * ?GAP,
    {Cx + (X - Cx) * K, Cy + (Y - Cy) * K}.

%% The normal of the edge E in the frame: a vector of length 1.
frame_normal(0) -> {1.0, 0.0};
frame_normal(1) -> {0.5, ?HALF_SQRT3};
frame_normal(2) -> {-0.5, ?HALF_SQRT3};
frame_normal(3) -> {-1.0, 0.0};
frame_normal(4) -> {-0.5, -?HALF_SQRT3};
frame_normal(5) -> {0.5, -?HALF_SQRT3}.

%% The normal of an edge, or of the corner of two edges (between them),
%% in the world: a vector of length 1.
-spec normal(layout(), [edge()]) -> vec().
normal(#layout{flat = Flat}, Edges) ->
    Sum = lists:foldl(fun(E, Acc) -> boids_vec:add(Acc, frame_normal(E)) end, {0.0, 0.0}, Edges),
    {U, V} = boids_vec:normalize(Sum),
    case Flat of
        false -> {U, V};
        true -> {V, U}
    end.

%% --- A line across the hexagons -----------------------------------

-spec line(layout(), vec(), vec()) -> line().
line(#layout{flat = Flat, width = W, zero = {Zx, Zy}}, From = {X0, Y0}, To = {X1, Y1}) ->
    {U, V, Du, Dv} =
        case Flat of
            false -> {(X0 - Zx) / W, (Y0 - Zy) / W, (X1 - X0) / W, (Y1 - Y0) / W};
            true -> {(Y0 - Zy) / W, (X0 - Zx) / W, (Y1 - Y0) / W, (X1 - X0) / W}
        end,
    {A0, D0} = {U, Du},
    {A1, D1} = {0.5 * U + ?HALF_SQRT3 * V, 0.5 * Du + ?HALF_SQRT3 * Dv},
    {A2, D2} = {-0.5 * U + ?HALF_SQRT3 * V, -0.5 * Du + ?HALF_SQRT3 * Dv},
    {S0, S1, S2} = {sign(D0), sign(D1), sign(D2)},
    #line{
        from = From,
        to = To,
        a0 = A0,
        a1 = A1,
        a2 = A2,
        m0 = abs(D0),
        m1 = abs(D1),
        m2 = abs(D2),
        s0 = S0,
        s1 = S1,
        s2 = S2,
        e0 = edge(0, S0),
        e1 = edge(1, S1),
        e2 = edge(2, S2),
        length = math:sqrt(Du * Du + Dv * Dv)
    }.

sign(D) when D > 0 -> 1;
sign(D) when D < 0 -> -1;
sign(_D) -> 0.

%% The edge of the slab K on the side where the line goes.
edge(K, 1) -> K;
edge(K, -1) -> K + 3;
edge(_K, 0) -> none.

%% Where the line goes out of the axial cell Hex: none when the line
%% ends in the cell, {T, Edge, none} across one edge at the part T of
%% the line, or {T, Edge, Other} across the corner of two edges.
-spec exits(line(), axial()) -> none | {float(), edge(), edge() | none}.
exits(Line, {Q, R}) ->
    #line{a0 = A0, a1 = A1, a2 = A2, m0 = M0, m1 = M1, m2 = M2, s0 = S0, s1 = S1, s2 = S2} = Line,
    #line{e0 = E0, e1 = E1, e2 = E2, length = Length} = Line,
    T0 = time(Q + R / 2, A0, M0, S0),
    T1 = time(Q / 2 + R, A1, M1, S1),
    T2 = time((R - Q) / 2, A2, M2, S2),
    if
        T0 =< T1, T0 =< T2 -> out(T0, E0, T1, E1, T2, E2, Length);
        T1 =< T2 -> out(T1, E1, T0, E0, T2, E2, Length);
        true -> out(T2, E2, T0, E0, T1, E1, Length)
    end.

%% The first exit, at the part T of the line across the edge E, and the
%% two others.
out(T, _E, _T1, _E1, _T2, _E2, _Length) when T > 1 ->
    none;
out(T, E, T1, E1, T2, E2, Length) ->
    {Next, Other} =
        if
            T1 =< T2 -> {T1, E1};
            true -> {T2, E2}
        end,
    case is_float(Next) andalso (Next - T) * Length =< ?CORNER of
        true -> {T, E, Other};
        false -> {T, E, none}
    end.

%% The part of the line where it goes out of the slab with the middle
%% C, or never. The part is not less than 0, and a part of 2 or more is
%% never: the line ends before. Thus there is no division by a very
%% small number.
time(_C, _A, _M, 0) ->
    never;
time(C, A, M, Sign) ->
    Left = Sign * (C - A) + 0.5 - ?EDGE,
    if
        Left =< 0 -> 0.0;
        Left >= 2 * M -> never;
        true -> Left / M
    end.

%% True when a position is in a hexagon, at more than EDGE from its
%% edges: then a line from a point of the hexagon to the position stays
%% in it.
-spec inside(layout(), {integer(), integer()}, vec()) -> boolean().
inside(L = #layout{width = W}, Cell, Pos) ->
    {U, V} = local(L, Cell, Pos),
    Most = (0.5 - ?EDGE) * W,
    A = 0.5 * U,
    B = ?HALF_SQRT3 * V,
    abs(U) < Most andalso abs(A + B) < Most andalso abs(B - A) < Most.

%% The point at the part T of the line.
-spec point(line(), float()) -> vec().
point(#line{from = {X0, Y0}, to = {X1, Y1}}, T) ->
    {X0 + (X1 - X0) * T, Y0 + (Y1 - Y0) * T}.

-spec start(line()) -> vec().
start(#line{from = From}) -> From.
