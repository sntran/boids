%% Spin Well, a fork. Your lantern rides the rim of a well, and shoots
%% sparks down its lane. Flocks of beetles climb behind their leaders,
%% and bats fly up the dark lanes. Phone: circle a finger around the
%% well, or turn the phone flat; touch and hold to shoot. Computer: the
%% wheel or the arrow keys turn, Space shoots. Change a weight, then Run.

%% The wells: the groups in the order in which they come (one each
%% `every` seconds), the speeds, and the seconds between two jumps.
Levels = [#{name => <<"the ring">>, shape => ring, groups => [{flock, 5}, {flock, 5}, {swarm, 6}, {flock, 5}, {flock, 5}],
            every => 4.0, climb => 5.0, bats => 7.0, rim => 11.0, jump => 3.0},
          #{name => <<"the star">>, shape => star, groups => [{flock, 6}, {swarm, 7}, {flock, 6}, {flock, 6}, {swarm, 7}, {flock, 6}],
            every => 3.5, climb => 6.0, bats => 8.0, rim => 13.0, jump => 2.5},
          #{name => <<"the square">>, shape => square, groups => [{flock, 6}, {swarm, 8}, {flock, 6}, {swarm, 8}, {flock, 6}, {flock, 6}, {swarm, 8}, {flock, 6}],
            every => 3.0, climb => 7.0, bats => 9.0, rim => 15.0, jump => 2.0}],
Points = #{beetles => 50, leaders => 150, bats => 80},
Creatures = [beetles, bats, rim],

%% The well: 16 lanes around {80, 45}. The lane K is between the corners
%% K and K + 1 of the rim. The deep water is at the part 0.15.
Step = 2 * math:pi() / 16,
Radius = fun(ring, _) -> 40.0; (star, K) when K rem 2 =:= 0 -> 42.0; (star, _) -> 27.0;
            (square, K) -> 34.0 / max(abs(math:cos(K * Step)), abs(math:sin(K * Step))) end,
Rim = fun(Shape, K) -> R = Radius(Shape, K band 15), {80.0 + R * math:cos(K * Step), 45.0 + R * math:sin(K * Step)} end,
Deepen = fun({X, Y}, P) -> {80.0 + (X - 80.0) * P, 45.0 + (Y - 45.0) * P} end,
Top = fun(Shape, K) -> boids_vec:lerp(Rim(Shape, K), Rim(Shape, K + 1), 0.5) end,
Bottom = fun(Shape, K) -> Deepen(Top(Shape, K), 0.15) end,
LaneOf = fun({X, Y}) -> floor(math:atan2(Y - 45.0, X - 80.0) / Step) band 15 end,
%% How far up the lane K a point is: 0 in the deep water, 1 at the rim.
Depth = fun(Shape, K, P) ->
    A = Bottom(Shape, K), AB = boids_vec:sub(Top(Shape, K), A),
    boids_vec:dot(boids_vec:sub(P, A), AB) / boids_vec:dot(AB, AB)
end,
%% The way from a lane to a lane (1, -1 or 0), and the lanes between.
Way = fun(From, To, Prefer) -> case (To - From) band 15 of 0 -> 0; D when D < 8 -> 1; D when D > 8 -> -1; _ -> Prefer end end,
Apart = fun(A, B) -> D = (A - B) band 15, min(D, 16 - D) end,
%% The path along the rim: two lane middles, and the corners between.
RimPath = fun(Shape, From, To, Turn) ->
    [Top(Shape, From)] ++ [Rim(Shape, case Turn of 1 -> From + I; _ -> From - I + 1 end) || I <- lists:seq(1, ((To - From) * Turn) band 15)] ++ [Top(Shape, To) || To =/= From]
end,
%% The field of the bats: up to the rim, and away from the light.
Dark = fun(Lane) ->
    Lit = (Lane + 0.5) * Step,
    fun({X, Y}) ->
        A = math:atan2(Y - 45.0, X - 80.0),
        Off = A - Lit - 2 * math:pi() * round((A - Lit) / (2 * math:pi())),
        Push = 1.6 * max(0.0, 1.0 - abs(Off) / (5 * Step)) * case Off >= 0 of true -> 1.0; false -> -1.0 end,
        boids_vec:normalize({0.7 * math:cos(A) - Push * math:sin(A), 0.7 * math:sin(A) + Push * math:cos(A)})
    end
end,

%% The rules of each mode. A leader climbs its lane (follow). A beetle
%% follows its leader (leader, with the relation follows). A bat flows in
%% the dark field. At the rim, a creature walks to the lantern (follow).
Rules = fun(climb, Path) -> [{follow, 3.0, #{path => Path, ahead => 4.0, predict => 0.3}}, {separation, 1.0, #{radius => 2.0, groups => [beetles]}}];
           (trail, _) -> [{leader, 3.0, #{target => {related, follows}, distance => 2.5, slow_radius => 1.5}}, {separation, 1.5, #{radius => 2.2, groups => [beetles]}}];
           (swarm, Field) -> [{flow, 2.5, #{field => Field, predict => 0.3}}, {separation, 2.0, #{radius => 2.6, groups => [bats]}}];
           (rim, Path) -> [{follow, 4.0, #{path => Path, ahead => 3.0, predict => 0.2}}, {separation, 1.0, #{radius => 2.0, groups => [rim]}}]
        end,
%% A beetle that follows is faster than its leader.
Speed = fun(trail, Lv) -> 1.5 * maps:get(climb, Lv); (swarm, Lv) -> maps:get(bats, Lv); (Mode, Lv) -> maps:get(Mode, Lv) end,
Set = fun(B = #{data := D}, Mode, Arg, Lv) -> boids_boid:update(B#{data := D#{mode := Mode, set := Mode}}, #{rules => Rules(Mode, Arg), max_speed => Speed(Mode, Lv)}) end,
%% The path along the rim to the lantern, made again when the lantern
%% changes its lane. For half a turn, the creature keeps its way.
Walk = fun(B = #{pos := Pos, data := D = #{goal := Goal, turn := Was}}, Shape, To) when is_integer(To), To =/= Goal ->
    From = LaneOf(Pos), Turn = Way(From, To, Was),
    boids_boid:update(B#{data := D#{goal := To, turn := case Turn of 0 -> Was; _ -> Turn end}}, #{rules => Rules(rim, RimPath(Shape, From, To, Turn))});
   (B, _, _) -> B end,
%% Decide of a creature. A leader under the light jumps to the next
%% lane, then waits. A bat makes its field again when the light moves. A
%% beetle that the game made the leader takes the rules of a leader.
Think = fun(#{game := #{shape := Shape, time := T, level := N, light := Light}}, B = #{pos := Pos, data := D = #{mode := Mode, lane := L}}) ->
    Lv = lists:nth(N, Levels),
    High = Depth(Shape, LaneOf(Pos), Pos),
    case {Mode, High >= 0.97, D} of
        {rim, _, _} -> Walk(B, Shape, Light);
        {_, true, _} -> Walk(boids_boid:update(B#{data := D#{mode := rim, size := 1, goal := none}}, #{group => rim, max_speed => Speed(rim, Lv)}), Shape, Light);
        {climb, _, #{set := trail}} -> Set(B, climb, [Bottom(Shape, L), Top(Shape, L)], Lv);
        {climb, _, #{wait := Wait}} when T >= Wait, High < 0.85, Light =:= L ->
            Next = (L + 2 * rand:uniform(2) - 3) band 15,
            Set(B#{data := D#{lane := Next, wait := T + maps:get(jump, Lv)}}, climb, [Bottom(Shape, Next), Top(Shape, Next)], Lv);
        {swarm, _, #{light := Was}} when is_integer(Light), Light =/= Was -> boids_boid:update(B#{data := D#{light := Light}}, #{rules => Rules(swarm, Dark(Light))});
        _ -> B
    end
end,
%% Decide of a spark: the creature of its lane nearest to the rim on its
%% way in this step (hit). At its first step, also a creature on the rim.
Aim = fun(#{neighbors := Near, dt := Dt, game := #{shape := Shape}}, B = #{pos := Pos, data := D = #{lane := L, first := First}}) ->
    Long = boids_vec:dist(Top(Shape, L), Bottom(Shape, L)),
    Now = Depth(Shape, L, Pos), Next = Now - 80.0 * Dt / Long, M = 3.0 / Long,
    Found = [{H, Id} || #{id := Id, group := Grp, pos := At} <- Near, lists:member(Grp, Creatures), LaneOf(At) =:= L,
                        H <- [Depth(Shape, L, At)], H >= Next - M, First orelse H =< Now + M],
    B#{data := D#{first := false, done := Now =< 0.0, hit := case Found of [] -> none; _ -> element(2, lists:max(Found)) end}}
end,
%% The lantern. Decide: at most 2 lanes in a step to the lane of the
%% person, and the creatures that touch it (hits). Its size: 1, 2 while it
%% is safe, 3 in a dive, 0 at the end. Act: its place.
Ride = fun(#{game := #{lane := Want, phase := Phase, time := T, safe := Safe, shape := Shape, dive := Dive}, neighbors := Near}, B = #{data := D = #{lane := At}}) ->
    Next = case {Phase, Way(At, Want band 15, 1)} of {play, Turn} when Turn =/= 0 -> (At + Turn * min(Apart(At, Want), 2)) band 15; _ -> At end,
    {X, Y} = Top(Shape, Next),
    B#{data := D#{lane := Next, shape := Shape, angle := math:atan2(45.0 - Y, 80.0 - X),
        hits := [Id || Phase =:= play, #{id := Id, group := Grp, dist := Dist} <- Near, lists:member(Grp, Creatures), Dist =< 3.0],
        size := case Phase of play when T < Safe -> 2; play -> 1; over -> 0; _ -> 3 end,
        part := case Phase of play -> 0.0; over -> 0.0; _ -> min(max((T - Dive) / 2.0, 0.0), 1.0) end}}
end,
Place = fun(B = #{data := #{lane := L, shape := Shape, part := P}}) -> B#{pos := boids_vec:lerp(Top(Shape, L), Bottom(Shape, L), P), vel := {0.0, 0.0}} end,

%% A creature. A beetle of a flock with no leader is the leader; each
%% other beetle gets the relation follows to the leader.
Born = fun(W, G = #{bands := Bands, shape := Shape, light := Light, lane := Lane}, Kind, Band, L, Lv) ->
    Leader = maps:get(Band, Bands, none),
    Mode = case {Kind, Leader} of {swarm, _} -> swarm; {flock, none} -> climb; _ -> trail end,
    Lit = case Light of none -> Lane band 15; _ -> Light end,
    {Pos, Arg} = case Mode of swarm -> {boids_vec:lerp(Bottom(Shape, L + rand:uniform(3) - 2), Top(Shape, L), rand:uniform() * 0.15), Dark(Lit)};
        _ -> {Bottom(Shape, L), [Bottom(Shape, L), Top(Shape, L)]} end,
    Group = case Kind of swarm -> bats; flock -> beetles end,
    {ok, Id} = boids:add(W, #{group => Group, pos => Pos, vel => boids_vec:scale(boids_vec:normalize(boids_vec:sub(Top(Shape, L), Bottom(Shape, L))), 2.0),
        perception => case Kind of swarm -> 7.0; flock -> 6.0 end, max_speed => Speed(Mode, Lv), max_force => 40.0, rules => Rules(Mode, Arg), decide => Think,
        data => #{kind => case Mode of climb -> leaders; _ -> Group end, flock => Band, mode => Mode, set => Mode, lane => L,
                  wait => 0.0, light => Lit, goal => none, turn => 1, size => 0}}),
    case Mode of climb -> G#{bands := Bands#{Band => Id}}; trail -> boids:relate(W, Id, follows, Leader), G; swarm -> G end
end,
%% A new leader for a flock whose leader fell: its beetle nearest to the
%% rim. The other beetles get the relation follows to it.
Lead = fun(W, Bs, Ids, Shape, Band, Leader) ->
    case lists:member(Leader, Ids) andalso lists:reverse(lists:sort([{Depth(Shape, LaneOf(P), P), Id, P, D}
            || #{id := Id, pos := P, data := D = #{flock := Bn, mode := trail}} <- Bs, Bn =:= Band, not lists:member(Id, Ids)])) of
        false -> Leader;
        [] -> none;
        [{_, Next, P, D} | Others] ->
            boids:update(W, Next, #{data => D#{mode := climb, kind := leaders, lane := LaneOf(P)}}),
            [boids:relate(W, Id, follows, Next) || {_, Id, _, _} <- Others],
            Next
    end
end,
%% The marks of the well: the water, the lanes, the rim, and the light.
Marks = fun(Shape, Light) ->
    [{80.0, 45.0, cool, 4.6}] ++
    [{X, Y, cool, 1.0} || K <- lists:seq(0, 15), {X, Y} <- [Deepen(Rim(Shape, K), 0.15)]] ++
    [{X, Y, edge, 0.3} || K <- lists:seq(0, 15), P <- [0.3, 0.5, 0.7, 0.9], {X, Y} <- [Deepen(Rim(Shape, K), P)]] ++
    [{X, Y, rock, 2.0} || K <- lists:seq(0, 15), P <- [0.0, 0.33, 0.67], {X, Y} <- [Deepen(boids_vec:lerp(Rim(Shape, K), Rim(Shape, K + 1), P), 1.07)]] ++
    [{X, Y, gold, 1.5 - 0.15 * I} || is_integer(Light), I <- lists:seq(0, 7), {X, Y} <- [boids_vec:lerp(Top(Shape, Light), Bottom(Shape, Light), I / 8)]]
end,

%% The steps of the game, at each tick.
%% Look: the time, the boids, and the lane of the lantern on the rim.
Look = fun(#{world := W, time := T}, G = #{phase := Phase}) ->
    Bs = boids:snapshot(W),
    G#{time := T, boids => Bs, light := case [L || Phase =:= play, #{id := lantern, data := #{lane := L}} <- Bs] of [L1] -> L1; _ -> none end}
end,
%% Turn: the angle that the person turns (spin, and heading with no
%% finger down) gives a lane for each 1/16 of a turn. The first finger
%% turns; a second finger, or a finger that stays, shoots. A key left or
%% right gives a lane at once, then one each 0.13 s after 0.26 s.
Turn = fun(#{sense := #{heading := H, spin := S}, events := Es, keys := Keys, time := T}, G0) ->
    G1 = lists:foldl(fun(#{kind := press, down := true, id := Id}, G = #{fingers := F, shots := N}) -> G#{fingers := F#{Id => {map_size(F) =:= 0, 0.0}}, shots := N + 1};
            (#{kind := press, down := false, id := Id}, G = #{fingers := F}) -> G#{fingers := maps:remove(Id, F)};
            (#{kind := spin, change := C}, G = #{fingers := F}) -> G#{fingers := maps:map(fun(_, {true, A}) -> {true, A + abs(C)}; (_, V) -> V end, F)};
            (_, G) -> G end, G0, Es),
    #{fingers := F1, head := H0, spun := S0, dial := Dial0, lanes := Ln0, lane := Lane0, held := Held0} = G1,
    Dial = Dial0 + case H0 of none -> 0.0; _ when map_size(F1) =:= 0, abs(H - H0) < 1 -> H - H0; _ -> 0.0 end + case S0 of none -> 0.0; _ -> S - S0 end,
    Ln = round(Dial / Step), Base = Lane0 + Ln - Ln0,
    Dir = length([x || left <- Keys]) - length([x || right <- Keys]),
    {Lane, Held} = case Held0 of
        _ when Dir =:= 0 -> {Base, none};
        none -> {Base + Dir, T + 0.26};
        _ when T >= Held0 -> {Base + Dir, T + 0.13};
        _ -> {Base, Held0}
    end,
    On = lists:member(a, Keys) orelse lists:member(b, Keys) orelse map_size(F1) >= 2
         orelse lists:any(fun({First, A}) -> not First orelse A < 0.15 end, maps:values(F1)),
    G1#{dial := Dial, lanes := Ln, lane := Lane, held := Held, head := H, spun := S, fire := On}
end,
%% Strike: a spark that found a creature stops, and the creature falls
%% (points). A creature that touches the lantern burns, and puts out a
%% flame; then the lantern is safe for 2 seconds.
Strike = fun(#{world := W, time := T}, G0 = #{boids := Bs, score := Score, flames := F, safe := Safe, bands := Bands, shape := Shape}) ->
    Sparks = [{Id, H} || #{group := sparks, id := Id, data := #{hit := H, done := Done}} <- Bs, H =/= none orelse Done],
    [boids:remove(W, Id) || {Id, _} <- Sparks],
    Shot = [H || {_, H} <- Sparks, H =/= none],
    Burnt = lists:append([H || #{id := lantern, data := #{hits := H}} <- Bs]),
    Gone = [B || B = #{id := Id} <- Bs, lists:member(Id, Shot ++ Burnt)],
    Ids = [Id || #{id := Id} <- Gone],
    [boids:remove(W, Id) || Id <- Ids],
    Gain = lists:sum([maps:get(K, Points) || #{id := Id, data := #{kind := K}} <- Gone, lists:member(Id, Shot)]),
    G1 = case Ids -- Shot =/= [] andalso T >= Safe of true -> G0#{flames := F - 1, safe := T + 2.0}; false -> G0 end,
    G1#{score := Score + Gain, bands := maps:map(fun(Band, Leader) -> Lead(W, Bs, Ids, Shape, Band, Leader) end, Bands)}
end,
%% Fire: a spark each 0.2 seconds while the fire is on (or one for a new
%% finger), with 3 sparks at most: a spark that misses costs time.
Fire = fun(#{world := W, time := T}, G = #{phase := play, light := L, shots := N, fire := On, reload := R, shape := Shape, boids := Bs}) when is_integer(L) ->
    case (N > 0 orelse On) andalso T >= R andalso length([x || #{group := sparks} <- Bs]) < 3 of
        true ->
            From = Top(Shape, L),
            boids:add(W, #{group => sparks, pos => From, vel => boids_vec:scale(boids_vec:normalize(boids_vec:sub(Bottom(Shape, L), From)), 80.0),
                min_speed => 80.0, max_speed => 80.0, perception => 14.0, rules => [], decide => Aim, data => #{lane => L, first => true, hit => none, done => false}}),
            G#{shots := 0, reload := T + 0.2};
        false -> G#{shots := 0}
    end;
   (_, G) -> G#{shots := 0} end,
%% Come: the next group at its time, when the well has room (52 at
%% most). A flock comes up a lane 2 lanes or more from the lantern, one
%% beetle each 0.35 s; a swarm of bats 5 lanes or more from it.
Come = fun(#{world := W, time := T}, G0 = #{phase := play, level := N, lane := Lane, boids := Bs}) ->
    Lv = lists:nth(N, Levels),
    Alive = length([x || #{group := Grp} <- Bs, lists:member(Grp, Creatures)]),
    G1 = case G0 of
        #{groups := [{Kind, Size} | Rest], next := At, queue := Q, count := Band} when T >= At, Alive + length(Q) + Size =< 52 ->
            Ks = [K || K <- lists:seq(0, 15), Apart(K, Lane) >= case Kind of swarm -> 5; flock -> 2 end],
            L = lists:nth(rand:uniform(length(Ks)), Ks),
            Gap = case Kind of swarm -> 0.06; flock -> 0.35 end,
            G0#{groups := Rest, next := T + maps:get(every, Lv), count := Band + 1, queue := Q ++ [{T + I * Gap, Kind, Band, L} || I <- lists:seq(0, Size - 1)]};
        _ -> G0
    end,
    {Due, Later} = lists:partition(fun({At, _, _, _}) -> At =< T end, maps:get(queue, G1)),
    lists:foldl(fun({_, Kind, Band, L}, G) -> Born(W, G, Kind, Band, L, Lv) end, G1#{queue := Later}, Due);
   (_, G) -> G end,
%% Clear: a well with no creatures and no group to come is clear. The
%% lantern dives for 2.5 seconds, then the next well starts, or you win.
Clear = fun(#{time := T}, G = #{phase := play, groups := [], queue := [], boids := Bs}) ->
    case [x || #{group := Grp} <- Bs, lists:member(Grp, Creatures)] of [] -> G#{phase := dive, dive := T}; _ -> G end;
   (#{time := T}, G = #{phase := dive, dive := At, level := N}) when T >= At + 2.5 ->
    case N >= length(Levels) of
        true -> G#{phase := won};
        false -> #{shape := Shape, groups := Gs} = lists:nth(N + 1, Levels),
                 G#{phase := play, level := N + 1, shape := Shape, groups := Gs, next := T + 1.0, bands := #{}}
    end;
   (_, G) -> G end,
%% The end: with no flame the world stops. The readings, the message,
%% and the marks (made again only when the well or the light changes).
End = fun(#{world := W}, G = #{phase := Phase0, flames := F, level := N, score := S, shape := Shape, light := Light, groups := Gs, queue := Q, boids := Bs, drawn := Drawn}) ->
    Phase = case F =< 0 of true -> over; false -> Phase0 end,
    (Phase =:= won orelse Phase =:= over) andalso boids:set_time_scale(W, 0.0),
    Left = length([x || #{group := Grp} <- Bs, lists:member(Grp, Creatures)]) + length(Q) + lists:sum([Z || {_, Z} <- Gs]),
    Of = io_lib:format("~b of ~b", [N, length(Levels)]),
    Message = case Phase of
        play -> io_lib:format("Well ~s: ~s. Shoot the creatures down the lanes before they reach the rim. A beetle with a gold shell leads its flock.",
            [Of, maps:get(name, lists:nth(N, Levels))]);
        dive when N < length(Levels) -> io_lib:format("The well is clear. Your lantern dives to the next well: ~s.", [maps:get(name, lists:nth(N + 1, Levels))]);
        dive -> "The last well is clear. Your lantern dives to the deep water.";
        won -> io_lib:format("All ~b wells are clear, with ~b points. You win!", [N, S]);
        over -> io_lib:format("The last flame of your lantern is out. Your score is ~b.", [S])
    end,
    G1 = case Drawn =:= {Shape, Light} of true -> G; false -> G#{drawn := {Shape, Light}, marks => Marks(Shape, Light)} end,
    maps:remove(boids, G1#{phase := Phase, message => iolist_to_binary(Message),
        readings => [{<<"Score">>, S}, {<<"Flames">>, max(F, 0)}, {<<"Well">>, iolist_to_binary(Of)}, {<<"Creatures">>, Left}]})
end,

#{box => {160, 90},
  ground => night,
  kinds => [#{name => lantern, shape => lantern, color => gold, size => 2.4}, #{name => beetles, shape => crawler, color => leaf, size => 1.5},
            #{name => leaders, shape => crawler, color => gold, size => 1.8}, #{name => bats, shape => bat, color => plum, size => 1.8},
            #{name => sparks, shape => spark, color => gold, size => 0.6}],
  sense => #{use => #{spin => <<"turn the lantern around the rim">>, heading => <<"turn the lantern around the rim">>, hold => <<"shoot down the lane">>, press => false},
             codes => #{press => #{left => [], right => []}}},
  keys => #{a => <<"Shoot">>, b => <<"Shoot">>},
  boids => [#{id => lantern, group => lantern, pos => Top(ring, 4), perception => 5.0, rules => [], decide => Ride, act => Place,
              data => #{lane => 4, shape => ring, angle => 0.0, hits => [], size => 1, part => 0.0}}],
  game => #{time => 0.0, phase => play, level => 1, shape => ring, groups => maps:get(groups, hd(Levels)), next => 1.0, queue => [], bands => #{}, count => 0,
            lane => 4, dial => 0.0, lanes => 0, head => none, spun => none, held => none, fingers => #{}, shots => 0, fire => false, reload => 0.0,
            flames => 3, safe => 0.0, score => 0, dive => 0.0, light => none, drawn => none},
  step => [Look, Turn, Strike, Fire, Come, Clear, End]}.
