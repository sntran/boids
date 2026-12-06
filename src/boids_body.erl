-module(boids_body).
-moduledoc """
A body: a circle with a terrain. In a world with three dimensions, a
body is a sphere.

A cell of a grid has a terrain: the properties that stop a boid, dim
its sight and change its speed (see "The terrains" in `boids_grid`). A
body gives the same properties to a thing that is not a cell: an
obstacle of a world (`boids:set_obstacle/5`). Thus a rock, a door,
smoke and a puddle are obstacles, with no new grid. A boid can have a
body too (see "The body of a boid").

```erlang
%% A rock: it stops a boid, and it hides the boids behind it.
Rock = boids_body:terrain(#{blocked => true}),
#{blocked := true, opacity := 1.0} = Rock,
%% A line into the rock has a contact at its edge.
{{X, Y}, {1.0, 0.0}} = boids_body:hit({0.0, 0.0}, {10.0, 0.0}, [{{5.0, 0.0}, 2.0}]),
true = X < 3.0 andalso X > 2.99 andalso Y == 0.0,
%% Smoke: a line through its center keeps 30 % of the sight.
true = abs(boids_body:clarity({0.0, 0.0}, {10.0, 0.0}, [{{5.0, 0.0}, 2.0, 0.7}]) - 0.3) < 1.0e-9.
```

## The keys of a body

| Key | Default | Description |
|---|---|---|
| `blocked` | `false` | `true`: a boid cannot be in the circle. |
| `opacity` | `1.0` for a blocked body, `0.0` for an open one | The part of the sight that a line through the center of the circle removes: from 0 (clear) to 1 (a rock). See "The sight through a body". |
| `speed` | `1.0` | In the circle, the limits of the speed of a boid are multiplied by this number, which is more than 0. |
| `traction` | `1.0` | In the circle, the force of the rules of a boid is multiplied by this number, which is 0 or more. |
| `cost` | `1 / speed` | No effect: a field of directions does not see a body. The key is here so that the terrain of a cell is a good terrain for a body. |
| `data` | `undefined` | A term of yours: a name, a color. The library does not read it. |
| `grid` | (none) | The name of a grid of the world. The body is then on that land: it acts only on the boids with the option `grid` of that name. With no such key, the body acts on all the boids. |
| `bottom` | `0.0` | The height at which the body starts. See "The heights". |
| `top` | `infinity` | The height at which the body ends. See "The heights". |

For a blocked body, `speed` and `traction` have no effect: no boid is
in it.

## The sight through a body

A line through the center of a body with the opacity `O` keeps `1 - O`
of the sight. A shorter line through the circle keeps more: a line of
the length `L` in a circle of the diameter `D` keeps `(1 - O) ^ (L / D)`.
This is the law of the cells of a grid, with the diameter as the side
of one cell (see "The sight through the cells" in `boids_grid`). The
parts of all the bodies and all the cells of a line are multiplied.

- **A rock** (the opacity 1) hides each boid behind it: a line that
  goes into the circle has the clarity 0.0. A line that only touches
  the circle stays clear.
- **Smoke** (an opacity between 0 and 1) dims the sight: a boid sees a
  neighbor only to the distance `perception * clarity`. A boid in the
  smoke sees a near neighbor, and not a far one.

## The body of a boid

A boid with the option `body` is a circle around its position
(`body/1`). Its body has these keys:

| Key | Default | Description |
|---|---|---|
| `radius` | `0.0` | The radius of the body. |
| `opacity` | `0.0` | The part of the sight that a line through the center of the body removes, as for an obstacle. |
| `blocked` | `false` | `true`: the body stops the other boids, as a blocked obstacle that moves. |
| `bottom` | `0.0` | The height at which the body starts: more than 0 for a bird. |
| `top` | `bottom` | The height at which the body ends. |
| `legs` | `0.0` | The height of the legs: the part of the body, from its bottom, that does not hide. |
| `eye` | `top` | The height from which the boid looks: from `bottom` to `top`. |

```erlang
#{radius := 1.5, opacity := +0.0, blocked := false} = boids_body:body(#{radius => 1.5}),
%% A boid with the radius 0.5, and a neighbor with the radius 1.5 at
%% 4 units: their edges are at 2 units.
Boid = boids_boid:new(#{pos => {0.0, 0.0}, body => #{radius => 0.5}}),
Neighbor = #{dist => 4.0, body => boids_body:body(#{radius => 1.5})},
1.5 = boids_body:radius(Neighbor),
2.0 = boids_body:gap(Boid, Neighbor).
```

The body of a boid has no speed and no traction. The rules `separation`
and `dodge` keep two bodies apart (`gap/2`), a body with an opacity
dims the sight of the other boids, and a blocked body stops them (see
"The body of a boid" in `boids_boid`).

## The heights

A body has two heights: it starts at `bottom`, and it ends at `top`
(`span/1`). A body stops, dims or pushes only a thing that has a height
in common with it. In a world with three dimensions, the heights have
no effect: the position has the height.

```erlang
%% A cloud from the height 2.0 to the height 5.0, and a low rock.
Cloud = {{5.0, 0.0}, 2.0, 1.0, 2.0, 5.0},
Rock = {{5.0, 0.0}, 2.0, 1.0, 0.0, 0.5},
%% A line at the height 1.7 goes below the cloud, and over the rock.
1.0 = boids_body:clarity({0.0, 0.0}, {10.0, 0.0}, [Cloud, Rock], {1.7, 1.7}),
%% A line with no height does not read the heights of the circles.
+0.0 = boids_body:clarity({0.0, 0.0}, {10.0, 0.0}, [Cloud, Rock]),
%% A person and a bird have no height in common: the radii do not count.
Person = boids_boid:new(#{pos => {0.0, 0.0}, body => #{radius => 0.3, top => 1.8}}),
Bird = #{dist => 4.0, body => boids_body:body(#{radius => 0.2, bottom => 10.0, top => 10.3})},
{+0.0, 1.8} = boids_body:span(Person),
{10.0, 10.3} = boids_body:span(Bird),
4.0 = boids_body:gap(Person, Bird).
```

- **An obstacle** has the keys `bottom` and `top` in its terrain: a
  cloud, a low rock, a door with a gap at the floor. With the defaults,
  it goes from the ground to the sky.
- **A boid** has the keys `bottom`, `top`, `legs` and `eye` in its
  body. A body hides only from the top of its legs to its top: a small
  boid sees between the legs of a tall one. See "The heights" in
  `boids_boid` for the walk and the sight of a boid.
- **A line of sight** has a height at each end (`clarity/4`). A circle
  dims only the part of the line in it that is at the heights of the
  circle.

The functions of this module have no state. `boids_boid` calls them for
the obstacles and the boids near a boid.
""".

-export([terrain/1, body/1, radius/1, span/1, gap/2]).
-export([hit/3, clarity/3, clarity/4, free/2, ground/2]).
-export([crowd/3, dim/6, radii/3]).

%% The test of one circle is in the loop of the lines of sight.
-compile({inline, [part/6, part/9, from/3, seen/5, hides/4]}).

-export_type([terrain/0, body/0, circle/0, veil/0, crowd/0]).

-type vec() :: boids_vec:vec().
-type terrain() :: #{
    blocked := boolean(),
    opacity := float(),
    speed := float(),
    traction := float(),
    cost := float() | infinity,
    data := term(),
    bottom := float(),
    top := float() | infinity,
    grid => term()
}.
-type body() :: #{
    radius := float(),
    opacity := float(),
    blocked := boolean(),
    bottom := float(),
    top := float(),
    legs := float(),
    eye := float()
}.
-type circle() :: {Center :: vec(), Radius :: number()}.
%% A circle that dims the sight. With heights, it dims a line only
%% where the height of the line is from Bottom to Top.
-type veil() ::
    {Center :: vec(), Radius :: number(), Opacity :: number()}
    | {Center :: vec(), Radius :: number(), Opacity :: number(), Bottom :: number(), Top :: number() | infinity}.
%% The bodies of the boids near a boid, for the lines of sight from its
%% eye (crowd/3). A body hides from the height Low (the top of its
%% legs) to the height High (its top).
-type crowd() :: [
    {
        Edge :: float(),
        Id :: term(),
        ToEye :: vec(),
        Outside :: float(),
        Radius :: float(),
        Opacity :: float(),
        Low :: float(),
        High :: float() | infinity
    }
].

%% The part of a radius between a contact with a circle and the edge of
%% that circle: the boid stays out of the circle.
-define(GAP, 1.0e-6).

-doc """
Check the terrain of a body, and give it with all its keys (see "The
keys of a body"): a map, or a list of `{Key, Value}`. A bad terrain
gives the error `badarg`. So does the name `none` for the key `grid`,
and a grid or a function as that name.
""".
-spec terrain(map() | [{atom(), term()}]) -> terrain().
terrain(Terrain0) ->
    try
        Terrain = boids_boid:to_map(Terrain0),
        Land = boids_grid:terrain(maps:remove(grid, Terrain)),
        case Terrain of
            #{grid := Name} ->
                false = Name =:= none orelse boids_grid:is_grid(Name) orelse is_function(Name),
                Land#{grid => Name};
            _ ->
                Land
        end
    catch
        error:_ -> error(badarg)
    end.

-doc """
Check the body of a boid, and give it with all its keys (see "The body
of a boid"): a map, or a list of `{Key, Value}`. A bad body gives the
error `badarg`.
""".
-spec body(map() | [{atom(), term()}]) -> body().
body(Body0) ->
    try
        Body = boids_boid:to_map(Body0),
        [] = maps:keys(Body) -- [radius, opacity, blocked, bottom, top, legs, eye],
        Radius = maps:get(radius, Body, 0.0),
        Opacity = maps:get(opacity, Body, 0.0),
        Blocked = maps:get(blocked, Body, false),
        Bottom = maps:get(bottom, Body, 0.0),
        Top = maps:get(top, Body, Bottom),
        Legs = maps:get(legs, Body, 0.0),
        Eye = maps:get(eye, Body, Top),
        true = boids_vec:is_size(Radius),
        true = is_number(Opacity) andalso Opacity >= 0 andalso Opacity =< 1,
        true = is_boolean(Blocked),
        true = boids_vec:is_size(Bottom) andalso boids_vec:is_size(Top) andalso Top >= Bottom,
        true = boids_vec:is_size(Legs) andalso Bottom + Legs =< Top,
        true = is_number(Eye) andalso Eye >= Bottom andalso Eye =< Top,
        %% The sum with 0.0 makes 0.0 of the float -0.0.
        #{
            radius => Radius + 0.0,
            opacity => Opacity + 0.0,
            blocked => Blocked,
            bottom => Bottom + 0.0,
            top => Top + 0.0,
            legs => Legs + 0.0,
            eye => Eye + 0.0
        }
    catch
        error:_ -> error(badarg)
    end.

-doc """
The radius of the body of a boid, or of a neighbor of a boid (a map of
`boids_space:near/3`): 0.0 with no body.
""".
-spec radius(#{body => none | body(), _ => _}) -> float().
radius(#{body := #{radius := Radius}}) -> Radius;
radius(_Boid) -> 0.0.

-doc """
The distance between the edges of the bodies of a boid and of a
neighbor of it (a map of `boids_space:near/3`): the distance of the
neighbor, less the two radii. It is less than 0 when the two bodies
overlap. With no body, it is the distance between the two points.

The rules `separation` and `dodge` use this distance. Use it in a rule
of yours.
""".
-spec gap(#{body => none | body(), _ => _}, boids_space:neighbor()) -> float().
gap(Boid, Neighbor = #{dist := Dist}) ->
    Dist - radii(radius(Boid), span(Boid), Neighbor).

-doc """
The heights of a boid, or of a neighbor of a boid (a map of
`boids_space:near/3`): `{Bottom, Top}`, the keys `bottom` and `top` of
its body. With no body, the result is `{0.0, 0.0}`: a point on the
ground. See "The heights".

In a world with three dimensions, the heights have no effect. The
result is then `{0.0, infinity}`, which has a height in common with
each thing.
""".
-spec span(#{pos => vec(), body => none | body(), _ => _}) -> boids_grid:span().
span(#{pos := {_, _, _}}) -> {0.0, infinity};
span(#{body := #{bottom := Bottom, top := Top}}) -> {Bottom, Top};
span(_Boid) -> {0.0, 0.0}.

-doc false.
%% The sum of the radius Own of a boid with the heights Span, and of
%% the radius of the body of a neighbor. When the two have no height in
%% common, the result is 0.0: the two are points for each other. A
%% neighbor with no body is a point on the ground.
-spec radii(number(), boids_grid:span(), boids_space:neighbor()) -> number().
radii(Own, {Bottom, Top}, #{body := #{radius := Radius, bottom := Low, top := High}}) when Bottom =< High, Low =< Top ->
    Own + Radius;
radii(_Own, _Span, #{body := _}) ->
    0.0;
radii(Own, {Bottom, _Top}, _Point) when Bottom == 0 ->
    Own;
radii(_Own, _Span, _Point) ->
    0.0.

-doc """
The first contact of the line from `From` to `To` with a circle of the
list `Circles`: `none`, or `{At, Normal}`. `At` is the last point of the
line before the circle, a very short distance from its edge, and
`Normal` is a vector of length 1 into the circle: the direction from
`At` to the center. This is the result of `boids_grid:hit/3`, for a
wall with a round edge.

`From` in a circle gives `{inside, Place}`: `Place` is the point of the
edge of that circle that is the nearest to `From`, a very short
distance out of the circle. With `From` at the center, `Place` is on
the side where the line comes from. A line that only touches a circle
has no contact, and a circle with the radius 0 stops no line.
""".
-spec hit(vec(), vec(), [circle()]) -> none | {inside, vec()} | {vec(), vec()}.
hit(_From, _To, []) ->
    none;
hit(From, To, Circles) ->
    Move = boids_vec:sub(To, From),
    first(Circles, From, Move, boids_vec:norm2(Move), none).

%% Best is the nearest contact before this circle: {T, Center, Radius},
%% where T is the part of the line before the contact.
first([{Center, Radius} | Circles], From, Move, Length2, Best) ->
    Out = boids_vec:sub(From, Center),
    Outside = boids_vec:norm2(Out) - Radius * Radius,
    Along = boids_vec:dot(Out, Move),
    Root = Along * Along - Length2 * Outside,
    if
        Outside < 0 ->
            {inside, edge(Center, Radius, Out, Move)};
        Along < 0, Root > 0 ->
            %% The line goes to the circle, and into it.
            T = (-Along - math:sqrt(Root)) / Length2,
            first(Circles, From, Move, Length2, nearer(T, Center, Radius, Best));
        true ->
            first(Circles, From, Move, Length2, Best)
    end;
first([], _From, _Move, _Length2, none) ->
    none;
first([], From, Move, _Length2, {T, Center, Radius}) ->
    Touch = boids_vec:add(From, boids_vec:scale(Move, T)),
    Normal = boids_vec:normalize(boids_vec:sub(Center, Touch)),
    {boids_vec:sub(Center, boids_vec:scale(Normal, Radius * (1 + ?GAP))), Normal}.

%% A contact after the end of the line is no contact.
nearer(T, _Center, _Radius, Best) when T > 1 -> Best;
nearer(T, _Center, _Radius, Best = {Least, _, _}) when Least =< T -> Best;
nearer(T, Center, Radius, _Best) -> {T, Center, Radius}.

%% The point of the edge of a circle nearest to a point in it (Out is
%% the vector from the center to that point), a very short distance out
%% of the circle. From the center, each direction is as near: the point
%% is on the side where the movement Move comes from, or along x when
%% there is no movement.
edge(Center, Radius, Out, Move) ->
    Direction =
        case {boids_vec:norm2(Out) > 0, boids_vec:norm2(Move) > 0} of
            {true, _} -> boids_vec:normalize(Out);
            {false, true} -> boids_vec:normalize(boids_vec:neg(Move));
            {false, false} -> setelement(1, boids_vec:zero(boids_vec:dim(Center)), 1.0)
        end,
    boids_vec:add(Center, boids_vec:scale(Direction, Radius * (1 + ?GAP))).

-doc """
The part of the sight that stays along the line from `From` to `To`
through the circles `Veils` (`{Center, Radius, Opacity}`): from 1.0
(no circle dims the line) to 0.0. See "The sight through a body".

Multiply the result by `boids_grid:clarity/4` for the cells of the
same line.
""".
-spec clarity(vec(), vec(), [veil()]) -> float().
clarity(From, To, Veils) ->
    clarity(From, To, Veils, flat).

-doc """
As `clarity/3`, for a line with heights: `Slope` is `{FromHeight,
ToHeight}`, the heights of the line at `From` and at `To`. A circle
with heights (`{Center, Radius, Opacity, Bottom, Top}`) dims the line
only where the height of the line is from `Bottom` to `Top`: the line
goes below a cloud, and over a low rock. A circle with no heights goes
from the ground to the sky.

The length of the line is its real length, with its heights, as for
`boids_grid:clarity/5`: a line that goes down through a circle is
longer than its length on the ground. A line with no length on the
ground touches no circle.

With the slope `flat` (`clarity/3`), and in a world with three
dimensions, the heights of the circles have no effect.
""".
-spec clarity(vec(), vec(), [veil()], flat | boids_grid:slope()) -> float().
clarity(_From, _To, [], _Slope) ->
    1.0;
clarity({Fx, Fy}, {Tx, Ty}, Veils, Slope) ->
    Mx = float(Tx - Fx),
    My = float(Ty - Fy),
    clear2(Veils, float(Fx), float(Fy), Mx, My, Mx * Mx + My * My, Slope, rise2(Slope), 1.0);
clarity({Fx, Fy, Fz}, {Tx, Ty, Tz}, Veils, _Slope) ->
    Mx = Tx - Fx,
    My = Ty - Fy,
    Mz = Tz - Fz,
    clear3(Veils, {Fx, Fy, Fz}, {Mx, My, Mz}, float(Mx * Mx + My * My + Mz * Mz), 1.0).

%% The square of the height that a line goes up or down. With the
%% square of the length of the line on the ground, it gives the real
%% length of the line.
rise2({H0, H1}) -> float((H1 - H0) * (H1 - H0));
rise2(flat) -> 0.0.

%% A boid looks along one line for each neighbor that it sees: the
%% function for two dimensions makes no tuple, and its numbers are
%% floats.
%% The bodies of the boids near a boid that dim its sight, for
%% boids_boid:perceive/4. Near has the boids of boids_space:near/3, and
%% Id is the boid that looks: it does not look through its own body.
%% Shift is none when the eye of the boid is at its position. If not,
%% it is the vector from the eye to that position.
%%
%% The eye is the start of each line of sight of a step. Thus each body
%% is prepared one time for all the lines: the vector from its center
%% to the eye, and the square of the distance of the eye less the
%% square of the radius (Outside). The list is in the sequence of the
%% edges, the nearest first, so a line stops at the first body that is
%% farther than its end (dim/4).
-doc false.
-spec crowd([boids_space:neighbor()], term(), vec() | none) -> crowd().
crowd(Near, Id, Shift) ->
    lists:sort([
        seen(Other, from(Offset, Dist, Shift), float(Radius), float(Opacity), hides(Offset, Bottom, Legs, Top))
     || #{
            id := Other,
            offset := Offset,
            dist := Dist,
            body := #{radius := Radius, opacity := Opacity, bottom := Bottom, legs := Legs, top := Top}
        } <- Near,
        Other =/= Id,
        Opacity > 0,
        Radius > 0
    ]).

%% The heights of a body that hide: from the top of its legs to its
%% top. In a world with three dimensions, the heights have no effect.
hides({_, _}, Bottom, Legs, Top) -> {Bottom + Legs, Top};
hides(_Offset, _Bottom, _Legs, _Top) -> {0.0, infinity}.

from(Offset, Dist, none) ->
    {Offset, float(Dist)};
from(Offset, _Dist, Shift) ->
    Seen = boids_vec:add(Offset, Shift),
    {Seen, boids_vec:norm(Seen)}.

seen(Id, {Offset, Dist}, Radius, Opacity, {Low, High}) ->
    {Dist - Radius, Id, boids_vec:scale(Offset, -1.0), Dist * Dist - Radius * Radius, Radius, Opacity, Low, High}.

%% The part of the sight that stays through the bodies of a crowd,
%% along the line from the eye with the vector Move: clarity/4 for the
%% circles of crowd/3. The line goes to the boid Id, and its length is
%% Limit: the body of a boid does not hide that boid, and a body with
%% its edge farther than the end of the line is not on the line. The
%% line has the height H0 at the eye and the height H1 at its end: a
%% body dims it only where the height of the line is one of the heights
%% that the body hides.
-doc false.
-spec dim(vec(), crowd(), term(), number(), number(), number()) -> float().
dim({X, Y}, Crowd, Id, Limit, H0, H1) ->
    Mx = float(X),
    My = float(Y),
    dim2(Crowd, Id, Limit, Mx, My, Mx * Mx + My * My, H0, H1, 1.0);
dim({X, Y, Z}, Crowd, Id, Limit, _H0, _H1) ->
    Mx = float(X),
    My = float(Y),
    Mz = float(Z),
    dim3(Crowd, Id, Limit, Mx, My, Mz, Mx * Mx + My * My + Mz * Mz, 1.0).

dim2([{Edge, _, _, _, _, _, _, _} | _], _Id, Limit, _Mx, _My, _Length2, _H0, _H1, Clarity) when Edge >= Limit ->
    Clarity;
dim2([{_, Id, _, _, _, _, _, _} | Crowd], Id, Limit, Mx, My, Length2, H0, H1, Clarity) ->
    dim2(Crowd, Id, Limit, Mx, My, Length2, H0, H1, Clarity);
dim2([{_, _, {Ox, Oy}, Outside, Radius, Opacity, Low, High} | Crowd], Id, Limit, Mx, My, Length2, H0, H1, Clarity) when
    is_float(Ox), is_float(Oy), is_float(Mx), is_float(My), is_float(Clarity)
->
    Along = Ox * Mx + Oy * My,
    case Along >= 0.0 andalso Outside >= 0.0 of
        %% The eye is out of the body, and the line goes away from it.
        true ->
            dim2(Crowd, Id, Limit, Mx, My, Length2, H0, H1, Clarity);
        false ->
            case part(Along, Outside, Length2, Radius, Opacity, Low, High, H0, H1) of
                1.0 -> dim2(Crowd, Id, Limit, Mx, My, Length2, H0, H1, Clarity);
                +0.0 -> 0.0;
                Part -> dim2(Crowd, Id, Limit, Mx, My, Length2, H0, H1, Clarity * Part)
            end
    end;
dim2([], _Id, _Limit, _Mx, _My, _Length2, _H0, _H1, Clarity) ->
    Clarity.

dim3([{Edge, _, _, _, _, _, _, _} | _], _Id, Limit, _Mx, _My, _Mz, _Length2, Clarity) when Edge >= Limit ->
    Clarity;
dim3([{_, Id, _, _, _, _, _, _} | Crowd], Id, Limit, Mx, My, Mz, Length2, Clarity) ->
    dim3(Crowd, Id, Limit, Mx, My, Mz, Length2, Clarity);
dim3([{_, _, {Ox, Oy, Oz}, Outside, Radius, Opacity, _, _} | Crowd], Id, Limit, Mx, My, Mz, Length2, Clarity) when
    is_float(Ox), is_float(Oy), is_float(Oz), is_float(Mx), is_float(My), is_float(Mz), is_float(Clarity)
->
    Along = Ox * Mx + Oy * My + Oz * Mz,
    case Along >= 0.0 andalso Outside >= 0.0 of
        true ->
            dim3(Crowd, Id, Limit, Mx, My, Mz, Length2, Clarity);
        false ->
            case part(Along, Outside, Length2, 0.0, Radius, Opacity) of
                1.0 -> dim3(Crowd, Id, Limit, Mx, My, Mz, Length2, Clarity);
                +0.0 -> 0.0;
                Part -> dim3(Crowd, Id, Limit, Mx, My, Mz, Length2, Clarity * Part)
            end
    end;
dim3([], _Id, _Limit, _Mx, _My, _Mz, _Length2, Clarity) ->
    Clarity.

%% Rise2 is the square of the height that the line goes up or down
%% (rise2/1): a circle with no heights goes from the ground to the sky,
%% and it dims the real length of the line in it.
clear2([{{Cx, Cy}, Radius, Opacity} | Veils], Fx, Fy, Mx, My, Length2, Slope, Rise2, Clarity) when
    Clarity > 0,
    is_float(Cx),
    is_float(Cy),
    is_float(Radius),
    is_float(Fx),
    is_float(Fy),
    is_float(Mx),
    is_float(My),
    is_float(Length2),
    is_float(Rise2),
    is_float(Clarity)
->
    Ox = Fx - Cx,
    Oy = Fy - Cy,
    Part = part(Ox * Mx + Oy * My, Ox * Ox + Oy * Oy - Radius * Radius, Length2, Rise2, Radius, Opacity),
    clear2(Veils, Fx, Fy, Mx, My, Length2, Slope, Rise2, Clarity * Part);
clear2([{{Cx, Cy}, Radius, Opacity} | Veils], Fx, Fy, Mx, My, Length2, Slope, Rise2, Clarity) when Clarity > 0 ->
    %% A circle with a number that is not a float.
    clear2([{{float(Cx), float(Cy)}, float(Radius), Opacity} | Veils], Fx, Fy, Mx, My, Length2, Slope, Rise2, Clarity);
clear2([{Center, Radius, Opacity, _Bottom, _Top} | Veils], Fx, Fy, Mx, My, Length2, flat, Rise2, Clarity) when Clarity > 0 ->
    clear2([{Center, Radius, Opacity} | Veils], Fx, Fy, Mx, My, Length2, flat, Rise2, Clarity);
clear2([{{Cx, Cy}, Radius, Opacity, Bottom, Top} | Veils], Fx, Fy, Mx, My, Length2, Slope = {H0, H1}, Rise2, Clarity) when
    Clarity > 0
->
    Ox = Fx - Cx,
    Oy = Fy - Cy,
    Along = float(Ox * Mx + Oy * My),
    Outside = float(Ox * Ox + Oy * Oy - Radius * Radius),
    Part = part(Along, Outside, Length2, float(Radius), Opacity, Bottom, Top, H0, H1),
    clear2(Veils, Fx, Fy, Mx, My, Length2, Slope, Rise2, Clarity * Part);
clear2(_Veils, _Fx, _Fy, _Mx, _My, _Length2, _Slope, _Rise2, Clarity) ->
    Clarity.

clear3([Veil | Veils], From, Move, Length2, Clarity) when Clarity > 0 ->
    Center = element(1, Veil),
    Radius = element(2, Veil),
    Out = boids_vec:sub(From, Center),
    Part = part(
        float(boids_vec:dot(Out, Move)), float(boids_vec:norm2(Out) - Radius * Radius), Length2, 0.0, float(Radius), element(3, Veil)
    ),
    clear3(Veils, From, Move, Length2, Clarity * Part);
clear3(_Veils, _From, _Move, _Length2, Clarity) ->
    Clarity.

%% The part of the sight that one circle keeps. Along is the product of
%% the vector from the center to the start of the line with the vector
%% of the line, Outside is the square of the distance from the center
%% to the start less the square of the radius, and Length2 is the
%% square of the length of the line. In two dimensions, that length is
%% on the ground, and Rise2 is the square of the height that the line
%% goes up or down: the two give the real length of the line.
part(Along, Outside, Length2, Rise2, Radius, Opacity) when
    is_float(Along), is_float(Outside), is_float(Length2), is_float(Rise2), is_float(Radius)
->
    Root = Along * Along - Length2 * Outside,
    case Root > 0 of
        true ->
            Half = math:sqrt(Root),
            %% The parts of the line where it comes into the circle, and
            %% where it goes out of it.
            In = max(0.0, (-Along - Half) / Length2),
            End = min(1.0, (-Along + Half) / Length2),
            case {End > In, 1 - Opacity} of
                %% A rock: the line stops in it.
                {true, +0.0} -> 0.0;
                {true, Keep} -> math:pow(Keep, (End - In) * math:sqrt(Length2 + Rise2) / (2 * Radius));
                %% The circle is before the start of the line, or after its end.
                {false, _} -> 1.0
            end;
        %% The line does not come into the circle, or it has no length.
        false ->
            1.0
    end.

%% As part/6, for a circle that dims only the heights from Low to High,
%% and a line with the height H0 at its start and H1 at its end. The
%% circle dims only the part of the line in it that has these heights,
%% with the real length of that part.
part(Along, Outside, Length2, Radius, Opacity, Low, High, H0, H1) when
    is_float(Along), is_float(Outside), is_float(Length2), is_float(Radius)
->
    Root = Along * Along - Length2 * Outside,
    case Root > 0 of
        true ->
            Half = math:sqrt(Root),
            In = max(0.0, (-Along - Half) / Length2),
            End = min(1.0, (-Along + Half) / Length2),
            case End > In andalso boids_grid:shared(In, End, Low, High, H0, H1) of
                %% The circle is before the start of the line, or after
                %% its end.
                false ->
                    1.0;
                %% The line goes below the circle, or over it.
                none ->
                    1.0;
                Part ->
                    case 1 - Opacity of
                        %% A rock: the line stops in it.
                        +0.0 -> 0.0;
                        Keep ->
                            Rise = float(H1 - H0),
                            math:pow(Keep, Part * math:sqrt(Length2 + Rise * Rise) / (2 * Radius))
                    end
            end;
        false ->
            1.0
    end.

-doc """
A distance around the position `Pos` in which no circle of the list is:
the least distance to the edge of a circle, or 0.0 for a position in a
circle. With no circle, the result is `infinity`. Each term of the list
is a tuple that starts with a center and a radius.

A line from `Pos` that is shorter than this distance touches no circle:
one result is for many lines, as with `boids_grid:clearance/3`.
""".
-spec free(vec(), [circle() | veil()]) -> float() | infinity.
free(Pos, Circles) ->
    lists:foldl(
        fun(Circle, Free) ->
            min(Free, max(0.0, boids_vec:dist(Pos, element(1, Circle)) - element(2, Circle)))
        end,
        infinity,
        Circles
    ).

-doc """
The speed and the traction of the ground at a position, from the
obstacles `Obstacles` (maps with `pos`, `radius` and `terrain`, as
`boids:obstacles/1` gives them): `{Speed, Traction}`. The result is
the product of the keys `speed` and `traction` of each obstacle that
has the position in its circle, and `{1.0, 1.0}` with no such
obstacle. Multiply it with `boids_grid:ground/2` for the cell of the
same position.
""".
-spec ground(vec(), [#{pos := vec(), radius := number(), terrain := terrain(), _ => _}]) -> {float(), float()}.
ground(Pos, Obstacles) ->
    lists:foldl(
        fun(#{pos := Center, radius := Radius, terrain := #{speed := Speed, traction := Traction}}, Ground = {S, T}) ->
            case boids_vec:dist2(Pos, Center) < Radius * Radius of
                true -> {S * Speed, T * Traction};
                false -> Ground
            end
        end,
        {1.0, 1.0},
        Obstacles
    ).
