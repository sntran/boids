%% Rock Patrol, a fork. Fly a ship in a field of rocks. A queen makes
%% drones, and the drones hunt your ship and shoot bolts at it. Each hit
%% takes a part of the shield, and the third hit blows up the ship. Turn
%% with the arrows left and right, push with up, and shoot with A. With
%% no key for 5 seconds, the autopilot flies the ship. Change a rule or a
%% weight, then press Run.

%% The world wraps: a boid that goes out at one side comes in at the
%% opposite side.
Width = 160.0,
Height = 90.0,
Dir = fun(A) -> {math:cos(A), math:sin(A)} end,
Turn = fun({X, Y}, A) -> {X * math:cos(A) - Y * math:sin(A), X * math:sin(A) + Y * math:cos(A)} end,
%% The distance at which a shot or the ship touches a boid.
Radius = fun(#{group := rocks, data := #{size := S}}) -> S * 2.2; (#{group := queen}) -> 3.0; (_) -> 1.5 end,
Threat = fun(Group) -> lists:member(Group, [rocks, drones, queen]) end,

%% A rock moves in a line, and keeps away from the other rocks. Its size
%% is 3, 2 or 1: a shot breaks a rock into two smaller rocks.
Rock = fun(Pos, Vel, Size) ->
    Speed = boids_vec:norm(Vel),
    #{kind => rocks, group => rocks, pos => Pos, vel => Vel, perception => 12,
      min_speed => Speed * 0.6, max_speed => Speed * 1.4, data => #{kind => rocks, size => Size},
      rules => [{cruise, 1.0, #{speed => Speed}}, {separation, 2.0, #{radius => Size * 3.0, groups => [rocks]}}]}
end,

%% A drone stays near its queen: it has the relation guards to the
%% queen, and the rule leader follows that relation. A drone that sees
%% the ship hunts it.
Swarm = [{{separation, rocks}, 3.0, #{radius => 7, groups => [rocks]}},
         {separation, 1.5, #{radius => 3}}, {alignment, 0.8}, {cohesion, 0.8}],
Escort = [{leader, 1.5, #{target => {related, guards}, distance => 6}} | Swarm],
Hunt = [{pursue, 2.5, #{target => {group, ship}}} | Swarm],
%% Decide: hunt the ship while the drone sees it. A ship near the drone
%% (25 or less) and in front of it (0.35 radians) is its aim: the game
%% shoots a bolt from the drone.
Guard = fun(#{neighbors := Near}, B = #{vel := V, data := D = #{mode := Mode}}) ->
    Ship = [N || N = #{group := ship} <- Near],
    Aim = case Ship of
        [#{offset := O, dist := Dist} | _] when Dist > 0, Dist =< 25 ->
            case boids_vec:dot(V, O) >= math:cos(0.35) * boids_vec:norm(V) * Dist of
                true -> boids_vec:scale(O, 1 / Dist);
                false -> none
            end;
        _ -> none
    end,
    New = case Ship of [] -> escorts; _ -> hunts end,
    B1 = case New of
        Mode -> B;
        hunts -> boids_boid:update(B, #{rules => Hunt});
        escorts -> boids_boid:update(B, #{rules => Escort})
    end,
    B1#{data := D#{mode := New, aim => Aim}}
end,
Drone = fun(Id, {X, Y}) ->
    #{kind => drones, id => Id, group => drones, pos => {X + rand:uniform() * 4 - 2, Y + rand:uniform() * 4 - 2},
      perception => 26, max_speed => 13, min_speed => 4, rules => Escort,
      data => #{kind => drones, mode => escorts, aim => none}, decide => Guard}
end,
%% The queen moves slowly. Its size is the hits that it can take: 5.
Queen = fun(Pos) ->
    #{kind => queen, id => queen, group => queen, pos => Pos, perception => 16, max_speed => 6,
      rules => [{{separation, rocks}, 3.0, #{radius => 10, groups => [rocks]}}, {wander, 1.0}, {cruise, 1.0, #{speed => 5.0}}],
      data => #{kind => queen, size => 5}}
end,

%% A shot, a bolt or a piece lives for a short time: its decide counts
%% the seconds that are left, and the game removes it at 0. The size of
%% a piece is the tenths of its life that are left: the page fades it.
Age = fun(#{dt := Dt}, B = #{data := D = #{life := L, full := F}}) ->
    B#{data := D#{life := L - Dt, size => max(0, round(10 * (L - Dt) / F))}}
end,
Shot = fun(Kind, Pos, Vel, Life) ->
    Speed = boids_vec:norm(Vel),
    #{kind => Kind, group => Kind, pos => Pos, vel => Vel, min_speed => Speed, max_speed => Speed, perception => 0,
      rules => [], data => #{kind => Kind, life => Life, full => Life}, decide => Age}
end,
%% A piece of a ship that blew up. Its rule is a function: a force
%% against its movement, so that the piece becomes slower.
Drag = fun(#{vel := V}, _Near, _Seen) -> boids_vec:scale(V, -1.5) end,
Piece = fun(Pos, Vel, Life) ->
    #{kind => pieces, group => pieces, pos => Pos, vel => Vel, perception => 0, max_speed => boids_vec:norm(Vel),
      max_force => 60, rules => [{Drag, 1.0}], data => #{kind => pieces, life => Life, full => Life, size => 10}, decide => Age}
end,

%% The ship. Its force is a rule of its own, a fun that reads the keys:
%% a thrust in its direction with up, and a small force against its
%% movement.
Engine = fun(#{vel := V, state := #{heading := H}}, _Near, #{keys := Keys}) ->
    Thrust = case lists:member(up, Keys) of true -> 32.0; false -> 0.0 end,
    boids_vec:add(boids_vec:scale(Dir(H), Thrust), boids_vec:scale(V, -0.5))
end,
%% The autopilot is a list of rules of the library: away from the rocks,
%% and to the drones. It turns the ship to the nearest rock, drone or
%% queen, and shoots when that target is in front of the ship.
Autopilot = [{{separation, rocks}, 5.0, #{radius => 16, groups => [rocks]}}, {dodge, 3.0, #{radius => 6, horizon => 1.5}},
             {pursue, 0.8, #{target => {group, drones}}}, {wander, 0.6}, {cruise, 0.6, #{speed => 12.0}}],
Aim = fun(H, [], _Dt) -> {H, false};
         (H, [#{offset := {X, Y}, dist := D} | _], Dt) ->
             E = math:atan2(math:sin(math:atan2(Y, X) - H), math:cos(math:atan2(Y, X) - H)),
             {H + max(min(E, 5.0 * Dt), -5.0 * Dt), abs(E) < 0.15 andalso D < 30}
      end,
%% Decide: the ship follows the state of the game. While the game counts
%% down a wreck, the ship is in the group wreck, with no rule: no drone
%% sees a ship, and the page does not show it. Then the new ship comes at
%% the place of the game. Else the keys give the direction and the
%% trigger, or the autopilot after 5 seconds with no key. The size of
%% the ship is its shield, with 4 more while it is safe and 8 more while
%% its engine pushes: the page draws it so.
Pilot = fun(#{game := G, keys := Keys, neighbors := Near, dt := Dt},
            B = #{group := Group, state := S = #{heading := H, idle := Idle, auto := Was}}) ->
    case G of
        #{down := Down} when Down > 0, Group =:= ship ->
            B1 = boids_boid:update(B, #{group => wreck, rules => [], vel => {0.0, 0.0}}),
            B1#{state := S#{auto := none}, data := #{kind => ship, angle => H, size => 0}};
        #{down := Down} when Down > 0 ->
            B;
        #{shield := Shield, safe := Safe, time := T, spawn := Spawn} ->
            B1 = case Group of wreck -> boids_boid:update(B, #{group => ship, pos => Spawn}); ship -> B end,
            Idle1 = case [K || K <- Keys, lists:member(K, [up, left, right, a])] of [] -> Idle + Dt; _ -> 0.0 end,
            Auto = Idle1 >= 5.0,
            Key = fun(K) -> case lists:member(K, Keys) of true -> 1.0; false -> 0.0 end end,
            {H1, Fire} = case Auto of
                true -> Aim(H, [N || N = #{group := Gr} <- Near, Threat(Gr)], Dt);
                false -> {H + (Key(left) - Key(right)) * 3.5 * Dt, lists:member(a, Keys)}
            end,
            B2 = case Auto =:= Was of
                true -> B1;
                false -> boids_boid:update(B1, #{rules => case Auto of true -> Autopilot; false -> [{Engine, 1.0}] end})
            end,
            Size = Shield + case T < Safe of true -> 4; false -> 0 end
                 + case not Auto andalso lists:member(up, Keys) of true -> 8; false -> 0 end,
            B2#{state := S#{heading := H1, idle := Idle1, auto := Auto},
                data := #{kind => ship, angle => H1, size => Size, fire => Fire, auto => Auto}}
    end
end,
Ship = #{kind => ship, id => ship, group => ship, pos => {Width / 2, Height / 2}, perception => 34, max_speed => 28,
         max_force => 40, rules => [{Engine, 1.0}], state => #{heading => 0.0, idle => 0.0, auto => false},
         data => #{kind => ship, angle => 0.0, size => 7, fire => false, auto => false}, decide => Pilot},

%% The steps of the game, at each tick.
%% Look: the time, and the boids for the other steps.
Look = fun(#{world := W, time := T}, G) -> G#{time := T, boids => boids:snapshot(W)} end,
%% Shoot: a shot each 0.25 seconds while the ship fires (the key A, or
%% the autopilot). A drone with an aim shoots a bolt each 1.8 seconds.
Shoot = fun(#{world := W, time := T}, G = #{boids := Boids, reload := Reload, next := Next}) ->
    G1 = case [B || B = #{id := ship, group := ship, data := #{fire := true}} <- Boids] of
        [#{pos := P, vel := V, data := #{angle := H}}] when T >= Reload ->
            {ok, _} = boids:add(W, Shot(shots, boids_vec:add(P, boids_vec:scale(Dir(H), 2.5)),
                                        boids_vec:add(boids_vec:scale(Dir(H), 45.0), V), 1.2)),
            G#{reload := T + 0.25};
        _ -> G
    end,
    Ready = [{Id, P, A} || #{id := Id, group := drones, pos := P, data := #{aim := A}} <- Boids,
                           A =/= none, T >= maps:get(Id, Next, 0.0)],
    [{ok, _} = boids:add(W, Shot(bolts, boids_vec:add(P, boids_vec:scale(A, 2.0)), boids_vec:scale(A, 30.0), 1.0)) || {_, P, A} <- Ready],
    Alive = [Id || #{id := Id, group := drones} <- Boids],
    G1#{next := maps:with(Alive, maps:merge(Next, maps:from_list([{Id, T + 1.8} || {Id, _, _} <- Ready])))}
end,
%% A hit on the ship takes a part of its shield, and the ship is then
%% safe for 3 seconds. The hit on the last part blows up the ship: it
%% breaks into 10 pieces, and it is a wreck for 3 seconds.
Damage = fun(W, T, G = #{shield := Shield, safe := Safe, down := Down, lost := Lost}) ->
    if
        Down > 0; T < Safe -> G;
        Shield > 1 -> G#{shield := Shield - 1, safe := T + 3.0};
        true ->
            {ok, #{pos := P, vel := V}} = boids:lookup(W, ship),
            [{ok, _} = boids:add(W, Piece(P, boids_vec:add(boids_vec:scale(V, 0.5), boids_vec:scale(Dir(K * 0.63 + rand:uniform() * 0.3),
                                                                                                      10.0 + rand:uniform() * 14.0)),
                                          1.0 + rand:uniform() * 0.8)) || K <- lists:seq(1, 10)],
            G#{shield := 0, down := 3.0, lost := Lost + 1}
    end
end,
%% Hits: a shot hits a rock, a drone or the queen, and a bolt hits the
%% ship. A rock breaks, a drone goes, and the queen takes 5 hits. A rock,
%% a drone or the queen that touches the ship hits it too. A shot, a bolt
%% or a piece at the end of its life goes.
Points = #{rocks => 10, drones => 25, queen => 50},
Hits = fun(#{world := W, time := T}, G0 = #{boids := Boids}) ->
    Touches = fun(P, Test, More) ->
        [R || R = #{group := Gr, dist := D} <- boids:near(W, P, 10), Test(Gr), D =< Radius(R) + More]
    end,
    Shots = fun(#{id := Id, pos := P}, G = #{score := Score, best := Best}) ->
        case Touches(P, Threat, 1.0) of
            [] -> G;
            [R = #{id := Target, group := Gr} | _] ->
                boids:remove(W, Id),
                case R of
                    #{group := rocks, pos := RP, vel := RV, data := #{size := S}} ->
                        boids:remove(W, Target),
                        [{ok, _} = boids:add(W, Rock(RP, boids_vec:scale(Turn(RV, A), 1.4), S - 1)) || S > 1, A <- [-0.7, 0.7]];
                    #{group := queen, data := D = #{size := S}} when S > 1 -> boids:update(W, Target, #{data => D#{size := S - 1}});
                    _ -> boids:remove(W, Target)
                end,
                G#{score := Score + maps:get(Gr, Points), best := max(Best, Score + maps:get(Gr, Points))}
        end
    end,
    G1 = lists:foldl(Shots, G0, [B || B = #{group := shots} <- Boids]),
    Struck = [Id || #{group := bolts, id := Id, pos := P} <- Boids, Touches(P, fun(Gr) -> Gr =:= ship end, 1.0) =/= []],
    [boids:remove(W, Id) || Id <- Struck],
    Touched = [P || #{id := ship, group := ship, pos := P} <- Boids, Touches(P, Threat, 1.2) =/= []],
    [boids:remove(W, Id) || #{id := Id, data := #{life := L}} <- Boids, L =< 0],
    case Struck ++ Touched of [] -> G1; _ -> Damage(W, T, G1) end
end,
%% The wreck: after 3 seconds, a new ship with a full shield, safe for 3
%% seconds, and a new score. Its place: of 20 random places, the place
%% with the most room to the nearest rock, drone or queen.
Room = fun(W, P) -> lists:min([40.0 | [D - Radius(R) || R = #{group := Gr, dist := D} <- boids:near(W, P, 40), Threat(Gr)]]) end,
Wreck = fun(#{world := W, dt := Dt, time := T}, G = #{down := Down}) when Down > 0 ->
               case Down - Dt of
                   Left when Left > 0 -> G#{down := Left};
                   _ ->
                       {_, Spawn} = lists:max([{Room(W, P), P} || P <- [{rand:uniform() * Width, rand:uniform() * Height} || _ <- lists:seq(1, 20)]]),
                       G#{down := 0.0, shield := 3, safe := T + 3.0, score := 0, spawn := Spawn}
               end;
           (_Tick, G) -> G
        end,
%% The hive: a new drone each 2.5 seconds, 10 at most, with the relation
%% guards to the queen. A new large rock at a side when fewer than 6
%% rocks are left, and a new queen with 5 drones when the queen is gone.
Hatch = fun(W, Id, At) -> {ok, _} = boids:add(W, Drone(Id, At)), boids:relate(W, Id, guards, queen) end,
Hive = fun(#{world := W, time := T}, G = #{boids := Boids, hatch := Next, made := Made}) ->
    case length([x || #{group := rocks} <- Boids]) < 6 of
        true ->
            Side = lists:nth(rand:uniform(2), [{rand:uniform() * Width, 0.0}, {0.0, rand:uniform() * Height}]),
            [x || #{id := ship} <- boids:near(W, Side, 30)] =:= [] andalso
                boids:add(W, Rock(Side, boids_vec:scale(boids_vec:random_unit(2), 3.0 + rand:uniform() * 3.0), 3));
        false -> ok
    end,
    case [P || #{id := queen, pos := P} <- Boids] of
        [] ->
            At = {rand:uniform() * Width, rand:uniform() * 20.0},
            {ok, _} = boids:add(W, Queen(At)),
            [Hatch(W, {drone, Made + K}, At) || K <- lists:seq(1, 5)],
            G#{made := Made + 5, hatch := T + 2.5};
        [At] when T >= Next ->
            length(boids:related_to(W, queen, guards)) < 10 andalso Hatch(W, {drone, Made + 1}, At),
            G#{made := Made + 1, hatch := T + 2.5};
        _ -> G
    end
end,
%% The readings and the message for the page.
Show = fun(_Tick, G = #{boids := Boids, score := Score, best := Best, shield := Shield, lost := Lost, down := Down}) ->
    Pilot1 = case {Down > 0, [A || #{id := ship, data := #{auto := A}} <- Boids]} of
        {true, _} -> <<"none">>;
        {_, [true]} -> <<"autopilot">>;
        _ -> <<"you">>
    end,
    Message = case Down > 0 of
        true -> <<"Your ship blew up. A new ship comes soon.">>;
        false -> <<"Shoot the rocks, the drones and the queen. Each hit takes a part of your shield.">>
    end,
    maps:remove(boids, G#{message => Message, readings => [{<<"Score">>, Score}, {<<"Best">>, Best}, {<<"Shield">>, Shield},
                                                           {<<"Ships lost">>, Lost}, {<<"Pilot">>, Pilot1}]})
end,

%% The start: 5 large rocks, the queen and its 5 drones, and the ship in
%% the middle.
QueenAt = {40.0, 78.0},
Rocks = [Rock({X, Y}, {VX, VY}, 3) || {X, Y, VX, VY} <- [{140.0, 48.0, -3.0, 0.5}, {15.0, 30.0, 3.0, 2.5}, {120.0, 10.0, -2.0, 3.5},
                                                         {60.0, 12.0, 3.5, -1.0}, {105.0, 80.0, -2.5, -2.0}]],
#{box => {Width, Height},
  wrap => true,
  ground => night,
  kinds => [#{name => ship, shape => ship, color => warm, size => 2.4},
            #{name => rocks, shape => rock, color => rock, size => 2.2},
            #{name => drones, shape => dart, color => cool, size => 1.4},
            #{name => queen, shape => hex, color => cool, size => 3.0},
            #{name => shots, shape => spark, color => warm, size => 0.55},
            #{name => bolts, shape => spark, color => cool, size => 0.5},
            #{name => pieces, shape => piece, color => warm, size => 0.9}],
  boids => [Ship, Queen(QueenAt) | Rocks] ++ [Drone({drone, K}, QueenAt) || K <- lists:seq(1, 5)],
  relations => [{{drone, K}, guards, queen} || K <- lists:seq(1, 5)],
  keys => #{a => <<"Shoot">>},
  game => #{time => 0.0, score => 0, best => 0, shield => 3, safe => 3.0, down => 0.0, lost => 0, spawn => {Width / 2, Height / 2},
            reload => 0.0, next => #{}, hatch => 2.5, made => 5},
  step => [Look, Shoot, Hits, Wreck, Hive, Show]}.
