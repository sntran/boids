-module(boids_steer).
-moduledoc """
The steering rules, as functions with no state.

Each function gives a steering force for one boid: the velocity that the
rule wants, minus the velocity of the boid. A force of zero changes
nothing. `boids_boid` multiplies each force by the weight of its rule,
and adds them.

A boid here is a map with `pos`, `vel` and `max_speed`. A neighbor is a
map with `pos`, `vel`, `offset` (the vector from the boid to the
neighbor) and `dist` (the length of `offset`), as `boids_space:near/3`
gives it.
""".

-export([heading/1]).
-export([seek/2, flee/2, arrive/3, pursue/4, evade/4, wander/4]).
-export([separation/2, separation/3, separation/4, alignment/2, cohesion/2]).
-export([avoid/4, contain/3, follow/5]).
-export([cruise/2, leader/5, dodge/4, dodge/5, dodge/6, flow/2, walls/3]).

-export_type([boid/0, neighbor/0, obstacle/0]).

-type vec() :: boids_vec:vec().
-type boid() :: #{pos := vec(), vel := vec(), max_speed := number(), _ => _}.
-type neighbor() :: #{pos := vec(), vel := vec(), offset := vec(), dist := number(), _ => _}.
-type obstacle() :: #{pos := vec(), radius := number(), _ => _}.

-doc "The direction of the movement: a vector of length 1, or zero for a boid that does not move.".
-spec heading(boid()) -> vec().
heading(#{vel := Vel}) -> boids_vec:normalize(Vel).

-doc "Move to the point `Target` at the maximum speed.".
-spec seek(boid(), vec()) -> vec().
seek(#{pos := Pos, vel := Vel, max_speed := Max}, Target) ->
    Desired = boids_vec:set_norm(boids_vec:sub(Target, Pos), Max),
    boids_vec:sub(Desired, Vel).

-doc "Move away from the point `Target` at the maximum speed.".
-spec flee(boid(), vec()) -> vec().
flee(#{pos := Pos, vel := Vel, max_speed := Max}, Target) ->
    Desired = boids_vec:set_norm(boids_vec:sub(Pos, Target), Max),
    boids_vec:sub(Desired, Vel).

-doc """
Move to the point `Target`, and stop there. The speed decreases from the
distance `SlowRadius`.
""".
-spec arrive(boid(), vec(), number()) -> vec().
arrive(#{pos := Pos, vel := Vel, max_speed := Max}, Target, SlowRadius) ->
    Offset = boids_vec:sub(Target, Pos),
    Dist = boids_vec:norm(Offset),
    Speed =
        case Dist < SlowRadius of
            true -> Max * Dist / SlowRadius;
            false -> Max
        end,
    boids_vec:sub(boids_vec:set_norm(Offset, Speed), Vel).

-doc """
Move to the point where a target that moves will be. The target is at
`Pos` with the velocity `Vel`. The prediction looks `MaxTime` seconds
ahead at most.
""".
-spec pursue(boid(), vec(), vec(), number() | infinity) -> vec().
pursue(Boid, Pos, Vel, MaxTime) ->
    seek(Boid, predict(Boid, Pos, Vel, MaxTime)).

-doc """
Move away from the point where a target that moves will be. See
`pursue/4`.
""".
-spec evade(boid(), vec(), vec(), number() | infinity) -> vec().
evade(Boid, Pos, Vel, MaxTime) ->
    flee(Boid, predict(Boid, Pos, Vel, MaxTime)).

%% The time to the target at the maximum speed gives the prediction.
predict(#{pos := Own, max_speed := Max}, Pos, Vel, MaxTime) ->
    Time =
        case Max > 0 of
            true -> min(boids_vec:dist(Own, Pos) / Max, MaxTime);
            false -> 0.0
        end,
    boids_vec:add(Pos, boids_vec:scale(Vel, Time)).

-doc """
Move in a direction that changes slowly. `Point` is a vector of length 1:
a point on a circle (a sphere in 3D) of the radius `Radius`, at the
distance `Distance` ahead of the boid. The caller moves `Point` a small
random step before each call.
""".
-spec wander(boid(), vec(), number(), number()) -> vec().
wander(Boid = #{vel := Vel, max_speed := Max}, Point, Distance, Radius) ->
    Ahead = boids_vec:scale(heading(Boid), Distance),
    Desired = boids_vec:set_norm(boids_vec:add(Ahead, boids_vec:scale(Point, Radius)), Max),
    boids_vec:sub(Desired, Vel).

-doc """
Move away from the neighbors. A near neighbor counts more than a far
neighbor. For a neighbor at the same point, the direction is random.
""".
-spec separation(boid(), [neighbor()]) -> vec().
separation(#{vel := Vel = {_, _}, max_speed := Max}, Neighbors) ->
    wanted(away2(Neighbors, 0.0, 0.0), Vel, Max);
separation(#{vel := Vel = {_, _, _}, max_speed := Max}, Neighbors) ->
    wanted(away3(Neighbors, 0.0, 0.0, 0.0), Vel, Max).

-doc """
As `separation/2`, for boids with bodies. `Radius` is the radius of the
body of the boid, and a neighbor with a body has the key `body`
(`boids_space:near/3`). The distance between the edges of the two
bodies (`boids_body:gap/2`) has the place of the distance between the
centers: a neighbor counts more when the edges are nearer.

Bodies that touch or overlap count as bodies with their edges at 1 % of
the sum of their radii: the force has a limit.

Two bodies with no height in common are two points for each other: the
radii do not count (see "The heights" in `boids_boid`). In a world with
three dimensions, the heights have no effect.
""".
-spec separation(boid(), [neighbor()], number()) -> vec().
separation(Boid, Neighbors, Radius) ->
    separation(Boid, Neighbors, Radius, infinity).

%% separation/3 for the neighbors whose body has its edge at Reach at
%% most from the edge of the body of the boid: the rule `separation`
%% of boids_boid selects the neighbors and adds their forces in one
%% pass.
-doc false.
-spec separation(boid(), [neighbor()], number(), number() | infinity) -> vec().
separation(Boid = #{vel := Vel = {_, _}, max_speed := Max}, Neighbors, Radius, Reach) ->
    wanted(apart2(Neighbors, Radius, boids_body:span(Boid), limit(Reach), 0.0, 0.0), Vel, Max);
separation(#{vel := Vel = {_, _, _}, max_speed := Max}, Neighbors, Radius, Reach) ->
    wanted(apart3(Neighbors, Radius, limit(Reach), 0.0, 0.0, 0.0), Vel, Max).

%% A limit of distance as a float: a comparison of two floats is
%% quicker than one of a float and the atom infinity. No distance is
%% more than the largest float.
limit(infinity) -> 1.7976931348623157e308;
limit(Reach) -> float(Reach).

apart2([N = #{offset := {Ox, Oy}, dist := Dist} | Rest], Own, Span, Reach, X, Y) when
    Dist > 0, is_float(Reach), is_float(X), is_float(Y)
->
    Radii = float(boids_body:radii(Own, Span, N)),
    Gap = float(Dist) - Radii,
    case Gap =< Reach of
        true ->
            K = -1 / (Dist * edge(Gap, Radii)),
            apart2(Rest, Own, Span, Reach, X + Ox * K, Y + Oy * K);
        false ->
            apart2(Rest, Own, Span, Reach, X, Y)
    end;
apart2([_ | Rest], Own, Span, Reach, X, Y) ->
    {Rx, Ry} = boids_vec:random_unit(2),
    apart2(Rest, Own, Span, Reach, X + Rx, Y + Ry);
apart2([], _Own, _Span, _Reach, X, Y) ->
    {X, Y}.

apart3([N = #{offset := {Ox, Oy, Oz}, dist := Dist} | Rest], Own, Reach, X, Y, Z) when
    Dist > 0, is_float(Reach), is_float(X), is_float(Y), is_float(Z)
->
    Radii = float(Own + boids_body:radius(N)),
    Gap = float(Dist) - Radii,
    case Gap =< Reach of
        true ->
            K = -1 / (Dist * edge(Gap, Radii)),
            apart3(Rest, Own, Reach, X + Ox * K, Y + Oy * K, Z + Oz * K);
        false ->
            apart3(Rest, Own, Reach, X, Y, Z)
    end;
apart3([_ | Rest], Own, Reach, X, Y, Z) ->
    {Rx, Ry, Rz} = boids_vec:random_unit(3),
    apart3(Rest, Own, Reach, X + Rx, Y + Ry, Z + Rz);
apart3([], _Own, _Reach, X, Y, Z) ->
    {X, Y, Z}.

%% The distance between the edges of two bodies, for a force. Gap is
%% the distance between the centers, less the sum of the two radii.
%% The result is 1 % of that sum at least. For two points, it is the
%% distance.
edge(Gap, Radii) when is_float(Gap), is_float(Radii) ->
    Least = Radii * 0.01,
    case Gap > Least of
        true -> Gap;
        false -> Least
    end.

%% The sums have a function for each size of vector, with no tuple for
%% each neighbor: these rules are the largest part of a step.
away2([#{offset := {Ox, Oy}, dist := Dist} | Rest], X, Y) when Dist > 0, is_float(X), is_float(Y) ->
    K = -1 / (Dist * Dist),
    away2(Rest, X + Ox * K, Y + Oy * K);
away2([_ | Rest], X, Y) ->
    %% A neighbor at the position of the boid: move in a random direction.
    {Rx, Ry} = boids_vec:random_unit(2),
    away2(Rest, X + Rx, Y + Ry);
away2([], X, Y) ->
    {X, Y}.

away3([#{offset := {Ox, Oy, Oz}, dist := Dist} | Rest], X, Y, Z) when Dist > 0, is_float(X), is_float(Y), is_float(Z) ->
    K = -1 / (Dist * Dist),
    away3(Rest, X + Ox * K, Y + Oy * K, Z + Oz * K);
away3([_ | Rest], X, Y, Z) ->
    {Rx, Ry, Rz} = boids_vec:random_unit(3),
    away3(Rest, X + Rx, Y + Ry, Z + Rz);
away3([], X, Y, Z) ->
    {X, Y, Z}.

-doc "Move in the mean direction of the neighbors.".
-spec alignment(boid(), [neighbor()]) -> vec().
alignment(#{vel := Vel, max_speed := Max}, Neighbors) ->
    wanted(sum(vel, Neighbors, Vel), Vel, Max).

%% The sum of the vectors of a key of the neighbors: vel or offset.
sum(Key, Neighbors, {_, _}) -> sum2(Key, Neighbors, 0.0, 0.0);
sum(Key, Neighbors, {_, _, _}) -> sum3(Key, Neighbors, 0.0, 0.0, 0.0).

sum2(Key, [N | Rest], X, Y) when is_float(X), is_float(Y) ->
    #{Key := {Vx, Vy}} = N,
    sum2(Key, Rest, X + Vx, Y + Vy);
sum2(_Key, [], X, Y) ->
    {X, Y}.

sum3(Key, [N | Rest], X, Y, Z) when is_float(X), is_float(Y), is_float(Z) ->
    #{Key := {Vx, Vy, Vz}} = N,
    sum3(Key, Rest, X + Vx, Y + Vy, Z + Vz);
sum3(_Key, [], X, Y, Z) ->
    {X, Y, Z}.

%% The force for a wanted direction. No direction gives no force.
wanted(Direction, Vel, Max) ->
    case boids_vec:norm(Direction) of
        Norm when Norm == 0 -> boids_vec:zero(boids_vec:dim(Vel));
        Norm -> boids_vec:sub(boids_vec:scale(Direction, Max / Norm), Vel)
    end.

-doc "Move to the center of the neighbors.".
-spec cohesion(boid(), [neighbor()]) -> vec().
cohesion(#{vel := Vel}, []) ->
    boids_vec:zero(boids_vec:dim(Vel));
cohesion(Boid = #{pos := Pos}, Neighbors) ->
    Sum = sum(offset, Neighbors, Pos),
    Center = boids_vec:add(Pos, boids_vec:scale(Sum, 1 / length(Neighbors))),
    seek(Boid, Center).

-doc """
Move around the obstacles. An obstacle is a circle (a sphere in 3D) with
`pos` and `radius`.

The boid looks the distance `Ahead` along its direction. The first
obstacle that it will touch gives a force to the side, away from the
center of the obstacle. The force increases when the obstacle comes
near. `Clearance` is the distance that the boid keeps from each
obstacle. A boid in an obstacle moves out of it.
""".
-spec avoid(boid(), [obstacle()], number(), number()) -> vec().
avoid(Boid = #{pos := Pos, vel := Vel, max_speed := Max}, Obstacles, Ahead, Clearance) ->
    Heading = heading(Boid),
    Threats = [T || O <- Obstacles, T <- threat(Pos, Heading, O, Ahead, Clearance)],
    case lists:sort(Threats) of
        [] ->
            boids_vec:zero(boids_vec:dim(Vel));
        [{_Hit, Urgency, Direction} | _] ->
            boids_vec:scale(Direction, Max * Urgency)
    end.

%% A threat is {Hit, Urgency, Direction}: the distance to the point of
%% contact along the direction of the boid, how much force it needs
%% (0 to 1), and the direction of the force.
threat(Pos, Heading, #{pos := Center, radius := Radius}, Ahead, Clearance) ->
    Offset = boids_vec:sub(Center, Pos),
    Dist = boids_vec:norm(Offset),
    Reach = Radius + Clearance,
    Forward = boids_vec:dot(Offset, Heading),
    Side = boids_vec:sub(Offset, boids_vec:scale(Heading, Forward)),
    SideDist = boids_vec:norm(Side),
    if
        Dist < Radius ->
            %% In the obstacle: move out, away from the center.
            [{-Radius, 1.0, out(Offset, Dist, Heading)}];
        Forward =< 0; SideDist >= Reach ->
            [];
        true ->
            Hit = max(Forward - math:sqrt(Reach * Reach - SideDist * SideDist), 0.0),
            case Hit < Ahead of
                true -> [{Hit, 1 - Hit / Ahead, aside(Side, SideDist, Heading)}];
                false -> []
            end
    end.

%% At the center, each direction goes out: continue ahead.
out(Offset, Dist, Heading) when Dist == 0 ->
    case boids_vec:norm(Heading) of
        Norm when Norm == 0 -> boids_vec:random_unit(boids_vec:dim(Offset));
        _ -> Heading
    end;
out(Offset, Dist, _Heading) ->
    boids_vec:scale(Offset, -1 / Dist).

%% The direction to the side, away from the center. With the center
%% exactly ahead, a side has no better direction than the other.
aside(_Side, SideDist, Heading) when SideDist == 0 ->
    boids_vec:orthogonal(Heading);
aside(Side, SideDist, _Heading) ->
    boids_vec:scale(Side, -1 / SideDist).

-doc """
Stay in the box from `Min` to `Max`. Nearer than `Margin` to a side, or
out of the box, the boid moves away from that side at the maximum speed.
""".
-spec contain(boid(), {vec(), vec()}, number()) -> vec().
contain(#{pos := {X, Y}, vel := {Vx, Vy}, max_speed := S}, {{X1, Y1}, {X2, Y2}}, M) ->
    {contain1(X, Vx, X1, X2, M, S), contain1(Y, Vy, Y1, Y2, M, S)};
contain(#{pos := {X, Y, Z}, vel := {Vx, Vy, Vz}, max_speed := S}, {{X1, Y1, Z1}, {X2, Y2, Z2}}, M) ->
    {contain1(X, Vx, X1, X2, M, S), contain1(Y, Vy, Y1, Y2, M, S), contain1(Z, Vz, Z1, Z2, M, S)}.

%% One axis. A margin of more than half of the box is half of the box.
contain1(P, V, Lo, Hi, Margin0, Speed) ->
    Margin = min(Margin0, (Hi - Lo) / 2),
    if
        P < Lo + Margin -> Speed - V;
        P > Hi - Margin -> -Speed - V;
        true -> 0.0
    end.

-doc """
Move along a path: a list of one or more points.

The boid finds the point of the path nearest to its position in
`Predict` seconds. It moves to the point at the distance `Ahead` along
the path from there. With `Loop`, the path continues from its last point
to its first point. Without `Loop`, the boid stops at the last point.
""".
-spec follow(boid(), [vec(), ...], number(), number(), boolean()) -> vec().
follow(Boid = #{pos := Pos, vel := Vel}, Path, Ahead, Predict, Loop) ->
    Segments = segments(Path, Loop),
    Total = lists:sum([Length || {_, _, Length} <- Segments]),
    Future = boids_vec:add(Pos, boids_vec:scale(Vel, Predict)),
    Along = nearest(Future, Segments) + Ahead,
    case Loop of
        true when Total > 0 ->
            seek(Boid, point_at(Segments, Along - Total * floor(Along / Total)));
        _ when Along < Total ->
            seek(Boid, point_at(Segments, Along));
        _ ->
            arrive(Boid, lists:last(Path), max(Ahead, 1.0e-9))
    end.

segments(Path = [First | Rest], Loop) ->
    Ends =
        case Loop of
            true -> Rest ++ [First];
            false -> Rest
        end,
    [{A, B, boids_vec:dist(A, B)} || {A, B} <- lists:zip(lists:sublist(Path, length(Ends)), Ends)].

%% The distance along the path of its point nearest to Point.
nearest(Point, Segments) ->
    {_, Along, _} =
        lists:foldl(
            fun({A, B, Length}, {Best, BestAlong, Start}) ->
                T = project(Point, A, B, Length),
                Dist2 = boids_vec:dist2(Point, boids_vec:lerp(A, B, T)),
                case Best =:= none orelse Dist2 < Best of
                    true -> {Dist2, Start + T * Length, Start + Length};
                    false -> {Best, BestAlong, Start + Length}
                end
            end,
            {none, 0.0, 0.0},
            Segments
        ),
    Along.

project(_Point, _A, _B, Length) when Length == 0 ->
    0.0;
project(Point, A, B, Length) ->
    T = boids_vec:dot(boids_vec:sub(Point, A), boids_vec:sub(B, A)) / (Length * Length),
    max(0.0, min(1.0, T)).

point_at([{A, B, Length} | Rest], Along) ->
    case Along =< Length orelse Rest =:= [] of
        true when Length > 0 -> boids_vec:lerp(A, B, min(Along / Length, 1.0));
        true -> A;
        false -> point_at(Rest, Along - Length)
    end.

-doc """
Keep the speed `Speed` in the direction of the movement. A boid that
does not move gets no force.
""".
-spec cruise(boid(), number()) -> vec().
cruise(Boid = #{vel := Vel}, Speed) ->
    boids_vec:scale(heading(Boid), Speed - boids_vec:norm(Vel)).

-doc """
Follow a leader at `Pos` with the velocity `Vel`: go to the point at the
distance `Distance` behind it, and stop there (see `arrive/3`). A boid
ahead of the leader, in its way, also moves away from where the leader
will be.
""".
-spec leader(boid(), vec(), vec(), number(), number()) -> vec().
leader(Boid = #{pos := Own}, Pos, Vel, Distance, SlowRadius) ->
    Direction = boids_vec:normalize(Vel),
    Behind = boids_vec:sub(Pos, boids_vec:scale(Direction, Distance)),
    Ahead = boids_vec:add(Pos, boids_vec:scale(Direction, Distance)),
    Arrive = arrive(Boid, Behind, SlowRadius),
    case boids_vec:norm2(Direction) > 0 andalso boids_vec:dist(Own, Ahead) =< Distance of
        true -> boids_vec:add(Arrive, evade(Boid, Pos, Vel, infinity));
        false -> Arrive
    end.

-doc """
Move away from the neighbor that comes too near first. For each
neighbor, the boid calculates the moment when the two are the nearest,
if the two keep their velocities. A neighbor counts when that moment is
in the next `Horizon` seconds, and the distance is then less than
`Radius`. The force is away from where that neighbor will be, and it
increases when the moment comes near.

When the two will be at the same point, the force is to a side: the
direction `boids_vec:orthogonal/1` of the velocity of the neighbor
relative to the boid. The two boids of such a pair get opposite
directions, so they pass each other.

- In two dimensions, that direction is the right of a boid that meets
  another boid head-on. All the boids go to their right, as people on a
  road.
- In three dimensions, there is no right. The direction is at a right
  angle to the line of the two boids, and all the boids that go one way
  on that line get the same direction: for a line along x, the boids
  that go to +x move to +z, and the boids that go to -x move to -z.

This case makes the lanes of two streams in a narrow way. Boids that
slide along a wall are at the same distance from it, so two of them
that meet will be at the same point, and each of them goes to its side
of the way.

The direction away from the neighbor can have a part against the
velocity of the boid: the force then brakes the boid. `dodge/5` can
remove that part. `dodge/4` is `dodge/5` with `Brake` as `true`.
""".
-spec dodge(boid(), [neighbor()], number(), number()) -> vec().
dodge(Boid, Neighbors, Radius, Horizon) ->
    dodge(Boid, Neighbors, Radius, Horizon, true).

-doc """
`dodge/4`, with the choice to brake. With `Brake` as `true`, the force
is away from where the neighbor will be, also when that direction has a
part against the velocity of the boid: the boid brakes. With `false`,
the force does not have that part: it steers the boid to a side. The
part at a right angle to the velocity, and a part forward, stay. A boid
with no velocity gets the force as it is.

- In a narrow way, `false` is better: a boid that brakes for each boid
  that comes stops the boids behind it, and two streams make queues.
- In open land, `true` is better: a boid that crosses a stream can only
  brake to let the other boids pass, or turn, and a turn can take it
  along the other stream. The boids stay farther apart with the brake.
""".
-spec dodge(boid(), [neighbor()], number(), number(), boolean()) -> vec().
dodge(Boid, Neighbors, Radius, Horizon, Brake) ->
    steer(Boid, [Threat || N <- Neighbors, Threat <- approach(maps:get(vel, Boid), N, Radius, Horizon)], Horizon, Brake).

-doc """
As `dodge/5`, for boids with bodies. `Own` is the radius of the body of
the boid, and a neighbor with a body has the key `body`
(`boids_space:near/3`). `Radius` is then for the distance between the
edges of the two bodies: a neighbor counts when the distance between
the centers will be less than `Radius` and the two radii.

Two bodies with no height in common are two points for each other: the
radii do not count (see "The heights" in `boids_boid`). In a world with
three dimensions, the heights have no effect.
""".
-spec dodge(boid(), [neighbor()], number(), number(), boolean(), number()) -> vec().
dodge(Boid = #{vel := Vel}, Neighbors, Radius, Horizon, Brake, Own) ->
    Span =
        case Vel of
            {_, _} -> boids_body:span(Boid);
            _ -> {0.0, infinity}
        end,
    Threats = [
        Threat
     || N <- Neighbors, Threat <- approach(Vel, N, Radius + boids_body:radii(Own, Span, N), Horizon)
    ],
    steer(Boid, Threats, Horizon, Brake).

%% The force away from the neighbor that comes too near first.
steer(#{vel := Vel, max_speed := Max}, Threats, Horizon, Brake) ->
    case lists:sort(Threats) of
        [] ->
            boids_vec:zero(boids_vec:dim(Vel));
        [{Time, Away} | _] when Brake ->
            boids_vec:scale(Away, Max * (1 - Time / Horizon));
        [{Time, Away} | _] ->
            no_brake(boids_vec:scale(Away, Max * (1 - Time / Horizon)), Vel)
    end.

%% A force with no part against the velocity Vel. With no velocity, the
%% product is 0 and the force stays.
no_brake(Force, Vel) ->
    case boids_vec:dot(Force, Vel) of
        Dot when Dot < 0 -> boids_vec:sub(Force, boids_vec:scale(Vel, Dot / boids_vec:norm2(Vel)));
        _ -> Force
    end.

%% The moment when a neighbor is the nearest, and the direction away
%% from it then: {Time, Away}.
approach(Vel, #{offset := Offset, vel := Other}, Radius, Horizon) ->
    Relative = boids_vec:sub(Other, Vel),
    case boids_vec:norm2(Relative) of
        Speed2 when Speed2 > 0 ->
            Time = -boids_vec:dot(Offset, Relative) / Speed2,
            Gap = boids_vec:add(Offset, boids_vec:scale(Relative, Time)),
            case boids_vec:norm(Gap) of
                %% The two move apart, or the moment is too far.
                _ when Time =< 0; Time >= Horizon -> [];
                Dist when Dist >= Radius -> [];
                %% The two will be at the same point: go to a side.
                Dist when Dist == 0 -> [{Time, boids_vec:orthogonal(Relative)}];
                Dist -> [{Time, boids_vec:scale(Gap, -1 / Dist)}]
            end;
        _ ->
            %% The two have the same velocity: the distance does not change.
            []
    end.

-doc """
Move in the direction `Direction` at the maximum speed: the vector of a
field at the position of the boid. A zero vector gives no force.
""".
-spec flow(boid(), vec()) -> vec().
flow(#{vel := Vel, max_speed := Max}, Direction) ->
    wanted(Direction, Vel, Max).

-doc """
Move away from the walls near the boid, before the boid touches them.
`Points` are the points of the walls (`boids_grid:walls/3`: one point
for each straight wall that the boid can see). A point nearer than
`Margin` pushes the boid away from it, with the weight `1 - D / Margin`
at the distance `D`.

The force is the mean of the directions away from the points, with
their weights, multiplied by the maximum speed and by the weight of the
nearest point. The weights of the mean add to 1. Thus:

- the force is larger when a wall is nearer, and it comes to the maximum
  speed at a wall;
- two walls at the same distance on two sides give no force, and
  between two walls the force goes to zero at the middle;
- the force does not get larger with the number of the points: a thick
  wall, a thin wall and a long wall at the same distance give the same
  force.
""".
-spec walls(boid(), [vec()], number()) -> vec().
walls(#{pos := Pos, vel := Vel, max_speed := Max}, Points, Margin) ->
    {Sum, Total, Most} =
        lists:foldl(
            fun(Point, Acc = {Sum0, Total0, Most0}) ->
                Away = boids_vec:sub(Pos, Point),
                Dist = boids_vec:norm(Away),
                case Dist > 0 andalso Dist < Margin of
                    true ->
                        Weight = 1 - Dist / Margin,
                        {boids_vec:add(Sum0, boids_vec:scale(Away, Weight / Dist)), Total0 + Weight, max(Most0, Weight)};
                    false ->
                        Acc
                end
            end,
            {boids_vec:zero(boids_vec:dim(Vel)), 0.0, 0.0},
            Points
        ),
    push(Sum, Total, Max * Most).

%% The mean of the directions, with the length of the force. With no
%% point, the sum is zero.
push(Sum, Total, _Size) when Total == 0 -> Sum;
push(Sum, Total, Size) -> boids_vec:scale(Sum, Size / Total).
