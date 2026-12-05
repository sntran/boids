%% Swarm Table, a fork. A pinball table with three swarms of wasps. Launch
%% the ball, keep it up with the flippers, and nudge the table. A ball
%% that crosses a swarm scores. Hit a built nest 3 times to open it, and
%% open the three nests to win. Change a weight, then press Run.
%%
%% Touch or click a half of the field for a flipper, pull down and let go
%% to launch, and shake the phone to nudge. Keys: the arrows (or Z and M)
%% for the flippers; hold A (or the down arrow) and let go to launch; B
%% or N to nudge. A hard shake, or three nudges in 4 seconds, is a tilt:
%% the flippers stop until the ball drains.

%% U goes across the table (0 to 90), V up it (0 to 160). Up the table is
%% +x of the world: on a phone in portrait, the table is upright.
At = fun(U, V) -> {V * 1.0, 90.0 - U} end,
Rad = fun(D) -> D * math:pi() / 180 end,
Rest = At(85, 5),
Nests = [At(16, 78), At(68, 78), At(42, 96)],
Bumpers = [At(30, 106), At(54, 106), At(42, 118)],
%% The flippers, 13 long: {Side, Pivot, Angle at rest, Angle up}.
Flippers = [{left, At(26, 20), Rad(-118), Rad(-60)}, {right, At(58, 20), Rad(118), Rad(60)}],
%% The walls: {Bounce, Kick, Tag, Points}. The gate lets the ball out of
%% the lane of the plunger, and not back.
Arch = [At(45 + 43 * math:cos(math:pi() * K / 8), 115 + 43 * math:sin(math:pi() * K / 8)) || K <- lists:seq(0, 8)],
Lines = [{0.45, 0.0, wall, [At(88, 0) | Arch] ++ [At(2, 56)]}, {0.5, 24.0, sling, [At(2, 56), At(17, 30)]},
    {0.45, 0.0, wall, [At(17, 30), At(26, 20), At(26, 0)]}, {0.45, 0.0, wall, [At(58, 0), At(58, 20), At(67, 30)]},
    {0.5, 24.0, sling, [At(67, 30), At(82, 56)]}, {0.45, 0.0, wall, [At(82, 0), At(82, 108)]},
    {0.2, 0.0, wall, [At(82, 2.9), At(88, 2.9)]}, {0.3, 0.0, gate, [At(82, 108), At(88, 114)]}]
    ++ [{0.5, 0.0, wall, [At(U, 128), At(U, 138)]} || U <- [24, 36, 48, 60]],
%% What the ball touches: a line from A along AB (K = 1 / |AB|²), with a
%% box, a normal, a reach (to a wall 2.1, to a bumper 5.0), a bounce, a
%% kick and a tag.
Thing = fun(A = {XA, YA}, B = {XB, YB}, R, E, K, Tg) ->
    {{min(XA, XB) - R, min(YA, YB) - R, max(XA, XB) + R, max(YA, YB) + R}, A, boids_vec:sub(B, A),
     1 / max(boids_vec:dist2(A, B), 1.0e-9), boids_vec:normalize(boids_vec:orthogonal(boids_vec:sub(B, A))), R, E, K, Tg}
end,
Things = [Thing(A, B, 2.1, E, K, Tg) || {E, K, Tg, Ps} <- Lines, {A, B} <- lists:zip(lists:droplast(Ps), tl(Ps))]
    ++ [setelement(5, Thing(C, C, 5.0, 0.6, 26.0, bumper), {0.0, 0.0}) || C <- Bumpers],
%% The things near each square of 8 by 8.
Grid = maps:groups_from_list(fun({Sq, _}) -> Sq end, fun({_, T}) -> T end,
    [{{I, J}, T} || T = {{Lx, Ly, Hx, Hy}, _, _, _, _, _, _, _, _} <- Things,
                    I <- lists:seq(floor(Lx / 8 - 1), floor(Hx / 8 + 1)), J <- lists:seq(floor(Ly / 8 - 1), floor(Hy / 8 + 1))]),
%% The point of a line nearest to P, and the distance to a line.
Closest = fun(P, A, AB, K) -> boids_vec:add(A, boids_vec:scale(AB, max(0.0, min(1.0, boids_vec:dot(boids_vec:sub(P, A), AB) * K)))) end,
Gap = fun(P, A, B) -> AB = boids_vec:sub(B, A), boids_vec:dist(P, Closest(P, A, AB, 1 / max(boids_vec:dot(AB, AB), 1.0e-9))) end,

%% The wasps. The group of a wasp is its swarm. The mode gives the rules:
%% home (near its nest), scatter (away from the ball), build (back home).
Rules = fun
    (home, C, _) -> [{wander, 1.2}, {arrive, 0.8, #{target => C, slow_radius => 7}}, {cohesion, 0.5},
                     {separation, 1.2, #{radius => 1.8}}, {flee, 5.0, #{target => {group, ball}, radius => 9}}];
    (scatter, _, P) -> [{flee, 3.0, #{target => P}}, {separation, 1.0, #{radius => 2.5}}, {wander, 0.6},
                        {contain, 2.0, #{margin => 4, bounds => {{24.0, 10.0}, {150.0, 86.0}}}}];
    (build, C, _) -> [{arrive, 2.5, #{target => C, slow_radius => 6}}, {cohesion, 1.0},
                      {flee, 5.0, #{target => {group, ball}, radius => 9}}]
end,
%% The changes for a mode. The size on the page shows the mode.
Swarm = fun(M, I, P, T) ->
    #{rules => Rules(M, lists:nth(I, Nests), P), max_speed => maps:get(M, #{home => 6.0, scatter => 16.0, build => 10.0}),
      data => #{kind => wasp, mode => M, size => maps:get(M, #{home => 0, scatter => 1, build => 2}), nest => I,
                until => T + 1.5 + rand:uniform()}}
end,
%% Decide: the end of a scatter, and a change between build and home.
Wasp = fun(#{game := #{time := T}}, B = #{pos := P, data := #{mode := M, nest := I, until := U}}) ->
    F = boids_vec:dist(P, lists:nth(I, Nests)),
    case M of
        scatter when T >= U -> boids_boid:update(B, Swarm(build, I, P, T));
        build when F =< 3.5 -> boids_boid:update(B, Swarm(home, I, P, T));
        home when F >= 9.0 -> boids_boid:update(B, Swarm(build, I, P, T));
        _ -> B
    end
end,

%% A flipper turns up at 15 radians in a second, and down at 9.
Move = fun(A, Held, {_, _, Lo, Up}, Dt) ->
    {To, W} = case Held of true -> {Up, 15.0}; false -> {Lo, 9.0} end,
    case A < To of true -> min(A + W * Dt, To); false -> max(A - W * Dt, To) end
end,
Flip = fun(#{game := #{flips := Fl}}, B = #{id := {flipper, S}}) -> B#{data := #{angle => element(1, maps:get(S, Fl))}} end,
Spring = fun(#{game := #{pull := Pu}}, B) -> B#{pos := boids_vec:sub(Rest, {1.6 + 3.0 * Pu, 0.0}), data => #{size => round(Pu * 10)}} end,

%% The ball: ready (on the plunger), play, or gone (not shown). In play,
%% its one rule is the slope of the table, a rule of its own.
Slope = fun(_, _, _) -> {-40.0, 0.0} end,
%% A contact in a step from P0 to P1: the ball goes back out, and bounces.
Contact = fun(P0, {_, A, AB, K, Nm, R, E, Kk, Tg}, {P1, V, Hs}) ->
    S0 = boids_vec:dot(boids_vec:sub(P0, A), Nm),
    S1 = boids_vec:dot(boids_vec:sub(P1, A), Nm),
    Hit = case S0 * S1 < 0 of
        true -> X = boids_vec:lerp(P0, P1, S0 / (S0 - S1)), Cx = Closest(X, A, AB, K),
                [{Cx, boids_vec:scale(Nm, S0 / abs(S0))} || boids_vec:dist(X, Cx) < R];
        false -> C = Closest(P1, A, AB, K), D = boids_vec:dist(P1, C),
                 [{C, boids_vec:scale(boids_vec:sub(P1, C), 1 / D)} || D < R, D > 1.0e-6]
    end,
    case Hit of
        [] -> {P1, V, Hs};
        [{C1, N}] ->
            Vn = boids_vec:dot(V, N),
            V1 = case Vn < 0 of true -> boids_vec:sub(V, boids_vec:scale(N, (1 + E) * Vn)); false -> V end,
            case Kk > 0 andalso Vn < -4.0 of
                true -> {boids_vec:add(C1, boids_vec:scale(N, R)), boids_vec:add(V1, boids_vec:scale(N, Kk)), [Tg | Hs]};
                false -> {boids_vec:add(C1, boids_vec:scale(N, R)), V1, Hs}
            end
    end
end,
%% A flipper that turns from A0 to A1 pushes the ball out of its face,
%% with the speed of the face.
Paddle = fun(P0, Dt, {Pv, A0, A1}, {P1, V, Hs}) ->
    S0 = boids_vec:dot(boids_vec:sub(P0, Pv), {-math:sin(A0), math:cos(A0)}),
    Nm = {-math:sin(A1), math:cos(A1)},
    S1 = boids_vec:dot(boids_vec:sub(P1, Pv), Nm),
    L = boids_vec:dot(boids_vec:sub(P1, Pv), {math:cos(A1), math:sin(A1)}),
    case (S0 * S1 < 0 orelse abs(S1) < 2.9) andalso L > -2.9 andalso L < 15.9 of
        false -> {P1, V, Hs};
        true ->
            N = boids_vec:scale(Nm, case S0 < 0 of true -> -1.0; false -> 1.0 end),
            Vn = boids_vec:dot(boids_vec:sub(V, boids_vec:scale(Nm, (A1 - A0) / Dt * min(max(L, 0.0), 13.0))), N),
            {boids_vec:add(P1, boids_vec:scale(N, 2.9 - boids_vec:dot(boids_vec:sub(P1, Pv), N))),
             case Vn < 0 of true -> boids_vec:sub(V, boids_vec:scale(N, 1.3 * Vn)); false -> V end, Hs}
    end
end,
%% Decide: a launch, a nudge, or the place on the plunger. In play, keep
%% the start of the step and the flippers.
Ball = fun(#{dt := Dt, game := #{phase := Ph, shot := {N, What}, pull := Pu, flips := Fl}},
           B = #{pos := P, vel := V, data := D = #{mode := M0}, state := S = #{shot := N0}}) ->
    {M, P1, V1} = case {M0, Ph, N =/= N0, What} of
        {_, End, _, _} when End =:= over; End =:= won -> {gone, Rest, {0.0, 0.0}};
        {ready, _, true, {launch, Sp}} -> {play, Rest, {Sp, 0.0}};
        {play, _, true, {nudge, Push}} -> {play, P, boids_vec:limit(boids_vec:add(V, Push), 120.0)};
        {play, _, _, _} -> {play, P, V};
        {_, ready, _, _} -> {ready, boids_vec:sub(Rest, {3.0 * Pu, 0.0}), {0.0, 0.0}};
        {Mo, _, _, _} -> {Mo, P, V}
    end,
    B1 = case M of M0 -> B; _ -> boids_boid:update(B, #{rules => [{Slope, 1.0} || M =:= play]}) end,
    B1#{pos := P1, vel := V1, data := D#{mode := M, size := case M of gone -> 0; _ -> 1 end},
        state := S#{shot := N, from := P1, dt := Dt,
                    fl := [{Pv, A, Move(A, H, F, Dt)} || M =:= play, F = {Sd, Pv, _, _} <- Flippers, {A, H} <- [maps:get(Sd, Fl)]]}}
end,
%% Act: the true way of the ball in its step, with the things near it and
%% the flippers. It counts its kicks, and drains under the flippers.
Roll = fun(B = #{vel := V0, data := D = #{mode := play, hits := {Bu, Sl}}, state := #{from := P0 = {X0, Y0}, dt := Dt0, fl := Fl}}) when Dt0 > 0 ->
    Dt = min(Dt0, 0.06),
    Near = [T || T = {_, _, _, _, _, _, _, _, Tg} <- maps:get({floor(X0 / 8), floor(Y0 / 8)}, Grid, []), Tg =/= gate orelse X0 + Y0 >= 116.0],
    Acc = lists:foldl(fun(T, Ac) -> Contact(P0, T, Ac) end, {boids_vec:add(P0, boids_vec:scale(V0, Dt)), V0, []}, Near),
    {P1 = {X, Y}, V1, Hs} = lists:foldl(fun(F, Ac) -> Paddle(P0, Dt, F, Ac) end, Acc, [F || F = {Pv, _, _} <- Fl, boids_vec:dist(P0, Pv) < 22.0]),
    Sp = boids_vec:norm(V1),
    {M, P, V} = if X < 1.0, Y > 8.0 -> {gone, Rest, {0.0, 0.0}};
                   X < 9.0, Y =< 8.0, Sp < 6.0 -> {ready, Rest, {0.0, 0.0}};
                   true -> {play, P1, boids_vec:limit(V1, 120.0)}
                end,
    Nb = length([x || bumper <- Hs]),
    B1 = case M of play -> B; _ -> boids_boid:update(B, #{rules => []}) end,
    B1#{pos := P, vel := V, data := D#{mode := M, size := case M of gone -> 0; _ -> 1 end, hits := {Bu + Nb, Sl + length(Hs) - Nb}}};
   (B) -> B
end,

%% The steps of the game. A pull of the plunger, a launch and a nudge.
Pull = fun(K, G = #{phase := ready}) -> G#{pull := min(max(K, 0.0), 1.0)}; (_, G) -> G end,
Launch = fun
    (K, G = #{phase := ready, shot := {N, _}}) when K > 0.05 ->
        G#{phase := play, pull := 0.0, shot := {N + 1, {launch, 45.0 + 75.0 * min(K, 1.0)}}};
    (_, G) -> G#{pull := 0.0}
end,
Nudge = fun
    (K, G = #{phase := play, tilt := false, nudges := Ns, time := T, shot := {N, _}}) ->
        Recent = [T | [X || X <- Ns, T - X < 4.0]],
        case K >= 0.9 orelse length(Recent) >= 3 of
            true -> G#{tilt := true, nudges := []};
            false -> G#{nudges := Recent, shot := {N + 1, {nudge, {12.0 + 16.0 * K, (rand:uniform() - 0.5) * 10.0}}}}
        end;
    (_, G) -> G
end,
%% The events of the page: a press holds a flipper (the half of the field
%% with the point, or the side of the key), a pull launches, and a shake
%% nudges.
Event = fun
    (#{kind := press, down := Dn, side := Sd, point := Pt, id := Id}, G = #{fingers := Fg}) ->
        Key = case Id of key -> {key, Sd}; _ -> Id end,
        Side = case Pt of {_, Y} when Y > 45 -> left; {_, _} -> right; _ -> Sd end,
        G#{fingers := case Dn of true -> Fg#{Key => Side}; false -> maps:remove(Key, Fg) end};
    (#{kind := pull, phase := Ph, strength := K, vector := {VX, VY}, point := Pt}, G) ->
        K1 = case Pt of undefined -> K; _ -> K * max(0.0, -VX) / max(math:sqrt(VX * VX + VY * VY), 1.0e-9) end,
        case Ph of 'end' -> Launch(K1, G); _ -> Pull(K1, G) end;
    (#{kind := shake, strength := K}, G) -> Nudge(K, G);
    (_, G) -> G
end,
%% Input: the events and the keys. A is a pull that grows for a second.
Input = fun(#{world := W, time := T, keys := Keys, events := Evs}, G0 = #{pressed := Was, hold := Hd}) ->
    G = lists:foldl(Event, G0#{time := T, boids => boids:snapshot(W)}, Evs),
    G1 = case {lists:member(a, Keys), Hd} of
        {true, none} -> G#{hold := T};
        {true, _} -> Pull(min(T - Hd, 1.0), G);
        {false, none} -> G;
        {false, _} -> Launch(maps:get(pull, G), G#{hold := none})
    end,
    G2 = case lists:member(b, Keys) andalso not lists:member(b, Was) of true -> Nudge(0.4, G1); false -> G1 end,
    G2#{pressed := Keys}
end,
%% Flips: the angle of each flipper. After a tilt, they stay down.
Flips = fun(#{dt := Dt, keys := Keys}, G = #{fingers := Fg, flips := Fl, tilt := Tl}) ->
    Held = fun(S) -> not Tl andalso (lists:member(S, Keys) orelse lists:member(S, maps:values(Fg))) end,
    G#{flips := maps:from_list([{S, {Move(element(1, maps:get(S, Fl)), Held(S), F, Dt), Held(S)}} || F = {S, _, _, _} <- Flippers])}
end,
%% The points: 50 for a bumper, 10 for a sling, and 10 times the
%% multiplier for each wasp that the ball struck. A built nest: 250 times
%% the multiplier for a hit, and 2,000 when it opens. Open the three to
%% win, with 1,000 for each ball left. No points after a tilt.
Score = fun(K, G = #{score := S}) -> G#{score := S + K} end,
Hit = fun
    (_, _, G = #{tilt := true}) -> G;
    (_, {kicks, Bu, Sl}, G) -> Score(50 * Bu + 10 * Sl, G);
    (W, {wasps, Ws, V}, G = #{mult := M, time := T}) ->
        U = boids_vec:normalize(V),
        [boids:update(W, Id, (Swarm(scatter, I, boids_vec:sub(Q, boids_vec:scale(U, 2.0)), T))#{
             vel => boids_vec:add(boids_vec:scale(U, 12.0), boids_vec:scale(boids_vec:random_unit(2), 5.0))}) || {Id = {wasp, I, _}, Q} <- Ws],
        Score(10 * length(Ws) * M, G);
    (W, {nest, I, P}, G = #{nests := Ns, mult := M, time := T, boids := Bs, balls := Bl}) ->
        case lists:nth(I, Ns) of
            {Bt, H, O} when Bt * 2 >= 12 ->
                [boids:update(W, Id, Swarm(scatter, I, P, T)) || #{id := Id = {wasp, J, _}} <- Bs, J =:= I],
                Set = fun(Nest) -> lists:sublist(Ns, I - 1) ++ [Nest | lists:nthtail(I, Ns)] end,
                G1 = case H < 2 of
                    true -> Score(250 * M, G#{nests := Set({0, H + 1, O})});
                    false -> Score(250 * M + 2000, G#{nests := Set({0, 0, true}), mult := min(M + 1, 6)})
                end,
                case lists:all(fun({_, _, Op}) -> Op end, maps:get(nests, G1)) of
                    true -> (Score(1000 * Bl, G1))#{phase := won};
                    false -> G1
                end;
            _ -> G
        end
end,
%% Play: a drain, a ball back on the plunger, or the hits on the way of
%% the ball since the last tick: wasps 2.5 or less from it, nests 6.
Play = fun(#{world := W}, G = #{boids := Bs, phase := Ph, kicks := {Bu0, Sl0}, last := L, inside := In, balls := Bl, time := T}) ->
    case {[X || X = #{id := ball} <- Bs], Ph, L} of
        {[#{data := #{mode := gone}}], play, {_, _}} -> G#{balls := Bl - 1, phase := drain, until := T + 1.5, last := none};
        {[#{data := #{mode := ready}}], play, {_, _}} -> G#{phase := ready, last := none};
        {[#{pos := P, vel := V, data := #{mode := play, hits := {Bu, Sl}}}], play, _} ->
            Struck = [{Id, Q} || L =/= none, #{id := Id = {wasp, _, _}, pos := Q, data := #{mode := Wm}} <- Bs, Wm =/= scatter, Gap(Q, L, P) =< 2.5],
            Inside = [I || L =/= none, {I, C} <- lists:enumerate(Nests), Gap(C, L, P) =< 6.0],
            lists:foldl(fun(E, Acc) -> Hit(W, E, Acc) end, G#{kicks := {Bu, Sl}, last := P, inside := Inside},
                        [{kicks, Bu - Bu0, Sl - Sl0}] ++ [{wasps, Struck, V} || Struck =/= []] ++ [{nest, I, P} || I <- Inside, not lists:member(I, In)]);
        _ -> G#{last := none}
    end
end,
%% Count: the wasps at home near each nest. After a drain: the next ball,
%% or the end.
Count = fun(_, G = #{boids := Bs, nests := Ns, phase := Ph, until := U, time := T, balls := Bl, number := Nb}) ->
    Home = [{J, P} || #{group := {wasps, J}, pos := P, data := #{mode := home}} <- Bs],
    G1 = G#{nests := [{length([x || {J, P} <- Home, J =:= I, boids_vec:dist(P, C) =< 5.5]), H, O}
                      || {I, {C, {_, H, O}}} <- lists:enumerate(lists:zip(Nests, Ns))]},
    if Ph =:= drain, T >= U, Bl =< 0 -> G1#{phase := over};
       Ph =:= drain, T >= U -> G1#{phase := ready, number := Nb + 1, tilt := false, mult := 1};
       true -> G1
    end
end,
%% Show: the readings, the message and the marks. A nest has a gold dot
%% for each hit, and a gold ring when it is open.
Slings = [{X, Y, warm, 0.8} || {_, _, sling, [A, B]} <- Lines, K <- [0.0, 0.25, 0.5, 0.75, 1.0], {X, Y} <- [boids_vec:lerp(A, B, K)]],
Show = fun(_, G = #{phase := Ph, score := S, balls := Bl, number := Nb, mult := M, nests := Ns, tilt := Tl}) ->
    Text = case Ph of
        ready -> io_lib:format("Ball ~b of ~b is on the plunger. Pull back the plunger, and let go.", [Nb, Nb + Bl - 1]);
        play when Tl -> "Tilt! The flippers stop until the ball drains.";
        play -> "Hit a built nest 3 times to open it. Open the three nests to win.";
        drain -> io_lib:format("The ball drained. Balls left: ~b.", [Bl]);
        won -> io_lib:format("The three nests are open. You win, with ~b points!", [S]);
        over -> io_lib:format("All your balls drained. Your score is ~b.", [S])
    end,
    Marks = [{X, Y, cool, 3.4} || {X, Y} <- Bumpers] ++ [{X, Y, wool, 1.3} || {X, Y} <- Bumpers] ++ Slings
        ++ lists:append([[{X, Y, gold, 5.4} || O] ++ [{X, Y, fur, 1.2 + 0.3 * Bt}] ++ [{X + 6.3, Y + 2.2 * (K - 2), gold, 0.55} || K <- lists:seq(1, H)]
                         || {{X, Y}, {Bt, H, O}} <- lists:zip(Nests, Ns)]),
    maps:remove(boids, G#{message => iolist_to_binary(Text), marks => Marks,
                          readings => [{<<"Score">>, S}, {<<"Balls">>, Bl}, {<<"Multiplier">>, M},
                                       {<<"Nests open">>, iolist_to_binary(io_lib:format("~b of 3", [length([x || {_, _, true} <- Ns])]))}]})
end,

#{box => {160, 90},
  ground => night,
  kinds => [#{name => ball, shape => ball, color => wool, size => 1.6}, #{name => flipper, shape => flipper, color => warm, size => 1.3},
            #{name => plunger, shape => plunger, color => rock, size => 1.0}, #{name => wasp, shape => wasp, color => gold, size => 1.1}],
  paths => [Ps || {_, _, _, Ps} <- Lines],
  sense => #{use => #{press => <<"the flippers">>, pull => <<"launch the ball">>, shake => <<"nudge the table">>},
             codes => #{press => #{left => [<<"KeyZ">>, <<"ShiftLeft">>], right => [<<"KeyM">>, <<"ShiftRight">>]}, pull => [<<"ArrowDown">>]}},
  keys => #{a => <<"Launch">>, b => <<"Nudge">>},
  boids => [#{id => ball, group => ball, pos => Rest, perception => 0.0, max_speed => 120.0, max_force => 100.0, rules => [], decide => Ball,
              act => Roll, data => #{kind => ball, mode => ready, size => 1, hits => {0, 0}}, state => #{shot => 0, from => Rest, dt => 0.0, fl => []}},
            #{id => plunger, group => plunger, pos => boids_vec:sub(Rest, {1.6, 0.0}), perception => 0.0, rules => [], decide => Spring}]
      ++ [#{id => {flipper, S}, group => flipper, pos => Pv, perception => 0.0, rules => [], decide => Flip, data => #{angle => Lo}}
          || {S, Pv, Lo, _} <- Flippers]
      ++ [maps:merge(Swarm(home, I, C, 0.0), #{id => {wasp, I, K}, group => {wasps, I}, perception => 10.0, max_force => 30.0, decide => Wasp,
                                               vel => boids_vec:scale(boids_vec:random_unit(2), 2.0),
                                               pos => boids_vec:add(C, boids_vec:scale(boids_vec:random_unit(2), 4 * rand:uniform()))})
          || {I, C} <- lists:enumerate(Nests), K <- lists:seq(1, 12)],
  game => #{time => 0.0, phase => ready, balls => 3, number => 1, score => 0, mult => 1, tilt => false, nudges => [], until => 0.0,
            shot => {0, none}, pull => 0.0, hold => none, pressed => [], fingers => #{}, kicks => {0, 0}, last => none, inside => [],
            flips => maps:from_list([{S, {Lo, false}} || {S, _, Lo, _} <- Flippers]), nests => [{12, 0, false} || _ <- Nests]},
  step => [Input, Flips, Play, Count, Show]}.
