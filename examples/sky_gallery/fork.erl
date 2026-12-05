%% Sky Gallery, a fork. Shoot the balloon drones over the fair. Phone:
%% point it (aim), tap to fire, tap with two fingers or turn it face down
%% and up to load. Computer: the mouse or the arrows aim, a click or A
%% fires, B or R loads. Drones dodge the sight. Change a weight, Run.

%% The rounds: the goal, the flocks at one time, their size and speed,
%% the alert (times dodge), the points of the sky of a leader, the
%% seconds of the bonus flocks, and the decoys (most, seconds).
Rounds = [#{name => <<"Gates open">>, goal => 1500, flocks => 2, size => 4, speed => 8.0, alert => 1.0, stations => 3, bonus => [26], decoys => 1, every => 8.0},
          #{name => <<"Lantern hour">>, goal => 2200, flocks => 3, size => 4, speed => 9.0, alert => 1.1, stations => 3, bonus => [18, 44], decoys => 2, every => 6.5},
          #{name => <<"Night parade">>, goal => 3000, flocks => 3, size => 5, speed => 10.0, alert => 1.2, stations => 4, bonus => [14, 32, 50], decoys => 3, every => 5.0},
          #{name => <<"Last ride">>, goal => 3800, flocks => 4, size => 5, speed => 11.0, alert => 1.3, stations => 4, bonus => [12, 28, 46], decoys => 4, every => 4.0}],
%% The seconds of a round, and the shots of the gun.
Seconds = 60.0,
Shots = 6,
%% The points of a hit, and the largest gap from a shot to a boid hit.
Points = #{drones => 100, leaders => 300, racers => 250, decoys => -300},
Reach = #{drones => 3.0, leaders => 3.6, racers => 2.8, decoys => 3.2},

%% A point out of a side (1 to 4), the point out of the nearest side,
%% and points of the sky, each 30 or more from the last.
Entry = fun(1) -> {-4.0, 12 + rand:uniform() * 66}; (2) -> {164.0, 12 + rand:uniform() * 66};
    (3) -> {16 + rand:uniform() * 128, -4.0}; (_) -> {16 + rand:uniform() * 128, 94.0} end,
Exit = fun({X, Y}) -> element(2, lists:min([{X, {-14.0, Y}}, {160 - X, {174.0, Y}}, {Y, {X, -14.0}}, {90 - Y, {X, 104.0}}])) end,
Station = fun(From) -> hd([P || _ <- lists:seq(1, 20), P <- [{18 + rand:uniform() * 124, 14 + rand:uniform() * 62}], boids_vec:dist(P, From) >= 30] ++ [{80.0, 45.0}]) end,
Stations = fun(N, From) -> tl(lists:reverse(lists:foldl(fun(_, [L | _] = Acc) -> [Station(L) | Acc] end, [From], lists:seq(1, N)))) end,
%% The gap from a shot to the way of a boid in the last 0.15 seconds
%% (the page drew the boid a moment before).
Gap = fun(P, Pos, V) ->
    From = boids_vec:sub(Pos, boids_vec:scale(V, 0.15)), Way = boids_vec:sub(Pos, From), L2 = boids_vec:dot(Way, Way),
    K = case L2 > 0 of true -> min(max(boids_vec:dot(boids_vec:sub(P, From), Way) / L2, 0.0), 1.0); false -> 1.0 end,
    boids_vec:dist(P, boids_vec:add(From, boids_vec:scale(Way, K)))
end,

%% The rules of a role in a mode. A leader flies to its points of the
%% sky, holds its place while it calls its flock, and leaves. A drone
%% follows its leader (the relation follows), flees a shot, goes back,
%% drifts when its leader fell, and leaves. Racers cross the sky. All
%% dodge the sight.
Dodge = fun(A, R) -> {dodge, 6.0 * A, #{groups => [sight], radius => R, horizon => 1.0}} end,
Follow = fun(W, Slow, D) -> {leader, W, #{target => {related, follows}, distance => D, slow_radius => Slow}} end,
Rules = fun(leader, cruise, P, A) -> [{arrive, 2.0, #{target => P, slow_radius => 10.0}}, {wander, 0.6}, Dodge(A, 9.0),
        {separation, 1.0, #{radius => 10.0, groups => [leaders]}}, {contain, 2.0, #{margin => 8.0}}];
    (leader, call, P, A) -> [{arrive, 3.0, #{target => P, slow_radius => 6.0}}, Dodge(A, 9.0), {contain, 2.0, #{margin => 8.0}}];
    (leader, leave, P, A) -> [{arrive, 2.0, #{target => P, slow_radius => 1.0}}, {wander, 0.3}, Dodge(A, 9.0)];
    (drone, flock, _, A) -> [Follow(2.5, 3.0, 3.0), {separation, 1.5, #{radius => 3.0, groups => [drones, leaders]}}, Dodge(A, 8.0),
        {wander, 0.4}, {contain, 2.0, #{margin => 6.0}}];
    (drone, scatter, P, _) -> [{flee, 3.0, #{target => P, radius => 20.0}}, {separation, 2.0, #{radius => 5.0, groups => [drones]}}, {contain, 2.0, #{margin => 6.0}}];
    (drone, rejoin, _, A) -> [Follow(4.0, 5.0, 4.0), {separation, 1.5, #{radius => 3.0, groups => [drones, leaders]}}, Dodge(A, 8.0), {contain, 2.0, #{margin => 6.0}}];
    (drone, lost, _, A) -> [{wander, 1.5, #{jitter => 3.0}}, {separation, 1.2, #{radius => 4.0, groups => [drones]}}, Dodge(A / 2, 8.0), {contain, 2.0, #{margin => 6.0}}];
    (drone, leave, P, _) -> [Follow(2.0, 6.0, 4.0), {arrive, 1.0, #{target => P, slow_radius => 1.0}}, {separation, 1.0, #{radius => 3.0, groups => [drones]}}];
    (racer_lead, _, P, A) -> [{arrive, 2.0, #{target => P, slow_radius => 1.0}}, Dodge(A / 2, 6.0)];
    (racer, _, P, A) -> [Follow(3.0, 4.0, 3.0), {arrive, 0.5, #{target => P, slow_radius => 1.0}}, {separation, 1.5, #{radius => 2.5, groups => [racers]}}, Dodge(A / 2, 6.0)]
        end,
%% The speed of a mode, as a part of the speed of the flock.
Pace = fun(leader, leave) -> 1.3; (drone, flock) -> 1.25; (drone, scatter) -> 1.7; (drone, rejoin) -> 1.5; (drone, lost) -> 0.6; (drone, leave) -> 1.4;
    (racer, _) -> 1.15; (_, _) -> 1.0 end,
%% The size on the page: the mode of a drone, 1 for a leader that calls.
Size = fun(drone, M) -> maps:get(M, #{flock => 0, scatter => 1, rejoin => 2, lost => 3, leave => 4}); (leader, call) -> 1; (racer_lead, _) -> 1; (_, _) -> 0 end,
%% A new mode or target (set is not the mode): new rules and speed.
Switch = fun(B = #{data := D = #{role := R, mode := M, set := S, target := P, speed := V, alert := A}}) when M =/= S ->
        boids_boid:update(B#{data := D#{set := M, size := Size(R, M)}}, #{rules => Rules(R, M, P, A), max_speed => V * Pace(R, M)});
    (B) -> B end,
%% Decide of a drone. After a scatter it goes back to its leader, or it
%% is lost when its leader fell (and leaves 5 seconds later). It leaves
%% with its leader.
Think = fun(#{game := #{time := T}, related := Related, lookup := Lookup}, B = #{id := Id, pos := Pos, data := D = #{mode := M, since := Since}}) ->
    Go = fun(Mode, P) -> D#{mode := Mode, target := P, since := T} end,
    Leader = case M of lost -> none; leave -> none; _ -> case Related(Id, follows) of [L | _] -> Lookup(L); _ -> none end end,
    Switch(B#{data := case {M, Leader} of
        {scatter, _} when T - Since < 0.8 -> D;
        {scatter, {ok, _}} -> Go(rejoin, none);
        {lost, _} when T - Since >= 5.0 -> Go(leave, Exit(Pos));
        {lost, _} -> D;
        {leave, _} -> D;
        {_, {ok, #{data := #{mode := leave, target := X}}}} -> Go(leave, X);
        {rejoin, {ok, #{pos := At}}} -> case boids_vec:dist(Pos, At) =< 8.0 of true -> Go(flock, none); false -> D end;
        {_, {ok, _}} -> D;
        _ -> Go(lost, none)
    end})
end,
%% Decide of a leader. Near its point (or after 9 seconds) it goes to
%% the next one; after the last one it leaves. It calls 1.2 seconds, and
%% more until the drones that it sees are back (4 seconds at most).
Lead = fun(#{game := #{time := T}, neighbors := Near}, B = #{pos := Pos, data := D = #{flock := K, mode := M, since := Since, target := P, stations := S}}) ->
    Back = [x || #{group := drones, data := #{flock := F, mode := Dm}} <- Near, F =:= K, Dm =/= flock] =:= [],
    Switch(B#{data := case {M, boids_vec:dist(Pos, P) < 5.0 orelse T - Since > 9.0, S} of
        {cruise, true, [P1 | Rest]} -> D#{target := P1, stations := Rest, since := T, set := none};
        {cruise, true, []} -> D#{mode := leave, target := Exit(Pos), since := T};
        {call, _, [P1 | Rest]} when T - Since >= 4.0; T - Since >= 1.2, Back -> D#{mode := cruise, target := P1, stations := Rest, since := T};
        _ -> D
    end})
end,
%% Decide of a decoy: its size on the page is its life, from 10 to 0.
Fade = fun(#{game := #{time := T}}, B = #{data := D = #{until := U}}) -> B#{data := D#{size := max(0, round(2 * (U - T)))}} end,
%% The sight. Decide: its velocity is its move to the aim of the game
%% (45 at most), so drones see where it goes; its size is the shots
%% left (7 out of a round). Act: it is at the aim.
Aim = fun(#{game := #{aim := A, ammo := N, phase := Ph}, dt := Dt}, B = #{pos := P, data := D}) when Dt > 0 ->
        V = boids_vec:scale(boids_vec:sub(A, P), 1 / Dt),
        B#{vel := case boids_vec:norm(V) > 45.0 of true -> boids_vec:set_norm(V, 45.0); false -> V end,
           data := D#{aim := A, size := case Ph of play -> N; _ -> 7 end}};
    (_, B) -> B end,
Hold = fun(B = #{data := #{aim := A}}) -> B#{pos := A} end,

%% A flock: a leader, and drones that follow it. A bonus has racers.
Flock = fun(W, G = #{count := C, flocks := Fs, time := T}, Racers, Pos, [To | Rest], N, Speed, Alert) ->
    K = C + 1, Head = boids_vec:normalize(boids_vec:sub(To, Pos)),
    One = fun(Role, Mode, At, Data) ->
        V = Speed * Pace(Role, Mode),
        Own = case Role of leader -> #{decide => Lead}; drone -> #{decide => Think}; _ -> #{} end,
        Own#{group => maps:get(Role, #{leader => leaders, drone => drones, racer_lead => racers, racer => racers}), pos => At,
            vel => boids_vec:scale(Head, 0.8 * V), max_speed => V, rules => Rules(Role, Mode, To, Alert),
            perception => case Role of leader -> 14.0; _ -> 12.0 end, max_force => case Racers of true -> 60.0; false -> 40.0 end,
            data => Data#{flock => K, role => Role, mode => Mode, set => Mode, target => To, since => T, speed => Speed, alert => Alert, size => Size(Role, Mode)}}
    end,
    {Lr, Dr, Lm, Dm} = case Racers of true -> {racer_lead, racer, race, race}; false -> {leader, drone, cruise, flock} end,
    {ok, L} = boids:add(W, One(Lr, Lm, Pos, #{stations => Rest})),
    [begin
        Off = {rand:uniform() * 3 - 1.5, rand:uniform() * 3 - 1.5},
        {ok, Id} = boids:add(W, One(Dr, Dm, boids_vec:add(boids_vec:sub(Pos, boids_vec:scale(Head, 2.5 * I)), Off), #{})),
        boids:relate(W, Id, follows, L)
    end || I <- lists:seq(1, N)],
    G#{count := K, flocks := Fs#{K => {N + 1, 0}}}
end,
Add = fun(G = #{score := S, points := Pt}, N) -> G#{score := S + N, points := Pt + N} end,
%% A shot scatters the drones 16 or nearer, and their leaders call them.
Startle = fun(W, P, T, Bs) ->
    Ks = lists:usort([begin boids:update(W, Id, #{data => D#{mode := scatter, target := P, since := T, set := none}}), K end
        || #{id := Id, group := drones, pos := Pos, data := D = #{flock := K, mode := M}} <- Bs, M =/= leave, boids_vec:dist(Pos, P) =< 16.0]),
    [boids:update(W, Id, #{data => D#{mode := call, target := Pos, stations := [Tg | S], since := T}})
        || #{id := Id, group := leaders, pos := Pos, data := D = #{flock := K, mode := cruise, target := Tg, stations := S}} <- Bs, lists:member(K, Ks)]
end,
%% A shot costs one shot, and hits the boid nearest to it on its way. A
%% flock with no leader is lost. All of a flock gives 500 more.
Shoot = fun(W, P, G = #{phase := play, ammo := N, fired := F, hits := H, time := T, boids := Bs, flocks := Fs}) when N > 0 ->
        G1 = G#{ammo := N - 1, fired := F + 1},
        case lists:keysort(1, [{Gp, B} || B = #{group := Grp, pos := Pos, vel := V} <- Bs, is_map_key(Grp, Points), Gp <- [Gap(P, Pos, V)], Gp =< maps:get(Grp, Reach)]) of
            [] -> Startle(W, P, T, Bs), G1;
            [{_, Hit = #{id := Id, group := Grp, data := D}} | _] ->
                boids:remove(W, Id),
                Startle(W, P, T, Bs -- [Hit]),
                G2 = Add(G1#{hits := H + 1, boids := Bs -- [Hit]}, maps:get(Grp, Points)),
                Kf = maps:get(flock, D, none),
                case Fs of
                    #{Kf := {All, Got}} -> Add(G2#{flocks := Fs#{Kf := {All, Got + 1}}}, case Got + 1 =:= All of true -> 500; false -> 0 end);
                    _ -> G2
                end
        end;
    (_, _, G) -> G end,
%% The fair under the sky: tents and a carousel.
Fair = lists:append([[{X, Y, C, R}, {X, Y, wool, R * 0.75}, {X, Y, gold, R * 0.15}]
    || {X, Y, C, R} <- [{34, 68, warm, 11}, {128, 70, gold, 8}, {128, 20, cool, 7}, {36, 21, plum, 7}, {80, 45, cool, 9}]]),

%% The steps of the game, at each tick.
%% Look: the time, the boids, and the flocks that are in the sky.
Look = fun(#{world := W, time := T}, G = #{flocks := Fs}) ->
    Bs = boids:snapshot(W),
    G#{time := T, boids => Bs, flocks := maps:with([K || #{data := #{flock := K}} <- Bs], Fs)}
end,
%% Gun: the sight goes to the aim (on a phone, after the calibration) or
%% to a tap, and the arrows move it; face down, it stays. A tap or A
%% fires. Two fingers, B, or face down and up again loads.
Gun = fun(#{world := W, sense := #{aim := Now, face := Face, device := Dev, motion := Mo}, events := Es, keys := Keys, dt := Dt},
        G0 = #{keys := Was, calibrated := Cal0, aim := Old, seen := Seen0}) ->
    Aimed = Dev =:= computer orelse (Mo =:= on andalso Cal0),
    {Sight1, Fire, Loads, G1} = lists:foldl(
        fun(#{kind := tap, count := C}, {S, Fi, L, G}) when C >= 2 -> {S, Fi, L + 1, G};
           (#{kind := tap, point := P}, {S, Fi, L, G}) when Aimed; P =:= undefined -> {S, [sight | Fi], L, G};
           (#{kind := tap, point := P}, {_, Fi, L, G}) -> {P, [P | Fi], L, G};
           (#{kind := face, down := true}, {S, Fi, L, G}) -> {S, Fi, L, G#{flipped := true}};
           (#{kind := face, down := false}, {S, Fi, L, G = #{flipped := true}}) -> {S, Fi, L + 1, G#{flipped := false}};
           (#{kind := calibrate}, {S, Fi, L, G}) -> {S, Fi, L, G#{calibrated := true}};
           (_, Acc) -> Acc
        end, {Old, [], 0, G0}, Es),
    On = fun(K) -> length([x || K1 <- Keys, K1 =:= K]) end,
    Dir = {On(right) - On(left), On(up) - On(down)},
    {X, Y} = case Face of
        down -> Old;
        _ -> boids_vec:add(case Aimed andalso Now =/= Seen0 of true -> Now; false -> Sight1 end, boids_vec:scale(Dir, 60 * Dt))
    end,
    Sight = {min(max(X, 0.0), 160.0), min(max(Y, 0.0), 90.0)},
    New = fun(K) -> lists:member(K, Keys) andalso not lists:member(K, Was) end,
    #{ammo := N, phase := Ph} = G1,
    G2 = G1#{aim := Sight, seen := Now, keys := Keys, ammo := case Loads > 0 orelse New(b) of true when Ph =:= play -> Shots; _ -> N end},
    lists:foldl(fun(sight, G) -> Shoot(W, Sight, G); (P, G) -> Shoot(W, P, G) end, G2, lists:reverse(Fire) ++ [sight || New(a)])
end,
%% Sky: the flocks (a new one 1.5 seconds after the last), the bonus
%% flocks, and a decoy from a leader that the sight watches 0.6 seconds.
%% A boid that leaves stops out of the box; a decoy after 5 seconds.
Sky = fun(#{world := W, time := T, dt := Dt}, G = #{phase := Ph, round := N, t0 := T0, next := Nx, bonus := Bn, boids := Bs, aim := Sight, watch := Wt, decoy := Dc}) ->
    #{flocks := Most, size := Sz, speed := Sp, alert := A, stations := St, decoys := Dm, every := E} = lists:nth(N, Rounds),
    [boids:remove(W, Id) || #{id := Id, pos := Pos = {X, Y}, vel := V, data := #{mode := M}} <- Bs, M =:= leave orelse M =:= race,
        X < -6 orelse X > 166 orelse Y < -6 orelse Y > 96, boids_vec:dot(V, boids_vec:sub(Pos, {80.0, 45.0})) > 0],
    [boids:remove(W, Id) || #{id := Id, data := #{until := U}} <- Bs, T >= U],
    Watched = lists:sort([{boids_vec:dist(Pos, Sight), Pos} || #{group := leaders, pos := Pos} <- Bs, boids_vec:dist(Pos, Sight) =< 14.0]),
    G1 = case Watched of
        [{_, From} | _] when Ph =:= play, Wt + Dt >= 0.6, T >= Dc ->
            length([x || #{group := decoys} <- Bs]) < Dm andalso
                boids:add(W, #{group => decoys, pos => From, perception => 6.0, max_speed => 7.0, max_force => 20.0, decide => Fade, data => #{until => T + 5.0, size => 10},
                    rules => [{arrive, 2.0, #{target => {boid, sight}, slow_radius => 8.0}}, {wander, 0.5}, {separation, 1.0, #{radius => 3.0, groups => [decoys]}}]}),
            G#{watch := 0.0, decoy := T + E};
        [_ | _] -> G#{watch := Wt + Dt};
        [] -> G#{watch := 0.0}
    end,
    Active = length([x || #{group := leaders, data := #{mode := M}} <- Bs, M =/= leave]),
    G2 = case Ph =:= play andalso T >= Nx andalso Active < Most andalso length(Bs) + Sz + 1 =< 56 of
        true -> At = Entry(rand:uniform(4)), Flock(W, G1#{next := T + 1.5}, false, At, Stations(St, At), Sz, Sp, A);
        false -> G1
    end,
    case Bn of
        [Sec | Rest] when Ph =:= play, T - T0 >= Sec ->
            {Xr, Yr} = Entry(Side = rand:uniform(2)),
            Flock(W, G2#{bonus := Rest}, true, {Xr, Yr}, [{case Side of 1 -> 174.0; 2 -> -14.0 end, min(max(Yr + rand:uniform() * 40 - 20, 10.0), 80.0)}], 3, 26.0, A);
        _ -> G2
    end
end,
%% Clock: at the end of a round the flocks leave. With the goal, the next
%% round starts 4 seconds later (or you win); with less, you lose.
Clock = fun(#{world := W, time := T}, G = #{phase := play, t0 := T0, points := Pt, round := N, boids := Bs}) when T - T0 >= Seconds ->
        [boids:update(W, Id, #{data => D#{mode := leave, target := Exit(Pos), since := T, set := none}})
            || #{id := Id, pos := Pos, data := D = #{role := R, mode := M}} <- Bs, R =/= racer_lead, R =/= racer, M =/= leave],
        #{goal := Goal} = lists:nth(N, Rounds),
        G#{t0 := T, phase := if Pt < Goal -> over; N >= length(Rounds) -> won; true -> clear end};
    (#{time := T}, G = #{phase := clear, t0 := T0, round := N}) when T - T0 >= 4.0 ->
        #{bonus := Bn, every := E} = lists:nth(N + 1, Rounds),
        G#{phase := play, round := N + 1, t0 := T, points := 0, ammo := Shots, next := T + 1.0, bonus := Bn, watch := 0.0, decoy := T + E};
    (_, G) -> G end,
%% The end: the message and the readings.
End = fun(_, G = #{phase := Ph, round := N, t0 := T0, time := T, points := Pt, score := S, ammo := Am, hits := H, fired := F}) ->
    #{name := Name, goal := Goal} = lists:nth(N, Rounds),
    Of = length(Rounds),
    Text = fun(Fmt, Args) -> iolist_to_binary(io_lib:format(Fmt, Args)) end,
    Message = case Ph of
        play -> Text("Round ~b of ~b, ~s: make ~b points in ~b seconds. A drone sees your sight and moves out of its way, so aim and fire fast.", [N, Of, Name, Goal, round(Seconds)]);
        clear -> Text("Round ~b is clear, with ~b points. The next round has more flocks, and they are faster.", [N, Pt]);
        won -> Text("All ~b rounds are clear. Your score is ~b, with ~b hits in ~b shots. You win!", [Of, S, H, F]);
        over -> Text("The round ended with ~b of ~b points, and the game is over. Your score is ~b.", [Pt, Goal, S])
    end,
    Left = case Ph of play -> max(0, ceil(Seconds - (T - T0))); _ -> 0 end,
    maps:remove(boids, G#{message => Message,
        readings => [{<<"Round">>, Text("~b of ~b", [N, Of])}, {<<"Score">>, S}, {<<"Goal">>, Text("~b of ~b", [Pt, Goal])},
                     {<<"Time">>, Text("~b s", [Left])}, {<<"Shots">>, Text("~b of ~b", [Am, Shots])}]})
end,

#{box => {160, 90},
  ground => grass,
  kinds => [#{name => sight, shape => gunsight, color => warm, size => 3.0}, #{name => drones, shape => drone, color => cool, size => 2.2},
            #{name => leaders, shape => lead_drone, color => gold, size => 2.8}, #{name => racers, shape => racer, color => leaf, size => 1.9},
            #{name => decoys, shape => decoy, color => plum, size => 2.4}],
  sense => #{use => #{aim => <<"move the sight">>, tap => [<<"fire">>, <<"load the gun">>], face => <<"load the gun">>}, codes => #{face => [<<"KeyR">>]}},
  keys => #{a => <<"Fire">>, b => <<"Load">>},
  boids => [#{id => sight, group => sight, pos => {80.0, 45.0}, perception => 1.0, max_speed => 1000.0, rules => [], decide => Aim, act => Hold,
              data => #{aim => {80.0, 45.0}, size => Shots}}],
  game => #{time => 0.0, phase => play, round => 1, t0 => 0.0, next => 1.0, bonus => maps:get(bonus, hd(Rounds)), count => 0, flocks => #{},
        score => 0, points => 0, ammo => Shots, fired => 0, hits => 0, aim => {80.0, 45.0}, seen => {80.0, 45.0}, keys => [],
        flipped => false, calibrated => false, watch => 0.0, decoy => maps:get(every, hd(Rounds)), marks => Fair},
  step => [Look, Gun, Sky, Clock, End]}.
