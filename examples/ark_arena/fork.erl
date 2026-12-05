%% Ark Arena, a fork. Drive a rover in an arena of sand with two sticks:
%% the left stick moves it, and the right stick aims and fires while you
%% hold it. A shake of the phone sends a shockwave. Waves of hordes come
%% in from the sides, and herds of goats graze. Touch a goat to save it.
%% The third hit on the rover ends the game. On a computer: W, A, S and D
%% move, the mouse aims, the mouse button fires, and Space sends a
%% shockwave (hold it longer for a larger one). Change a weight, then
%% press Run.

%% The waves: the packs of hordes, in the order in which they come, and
%% the goats of the herd of the wave. A splitter starts with the size 3.
Plan = [{[{grunts, 4}, {grunts, 4}, {grunts, 5}], 5},
        {[{grunts, 4}, {runners, 3}, {grunts, 5}, {runners, 3}], 5},
        {[{grunts, 5}, {splitters, 1}, {runners, 4}, {grunts, 5}, {splitters, 1}], 6},
        {[{grunts, 6}, {runners, 4}, {splitters, 2}, {grunts, 6}, {runners, 4}], 6},
        {[{grunts, 6}, {splitters, 2}, {runners, 5}, {grunts, 7}, {splitters, 1}, {runners, 5}], 6},
        {[{grunts, 7}, {runners, 5}, {splitters, 2}, {grunts, 7}, {runners, 6}, {splitters, 2}, {grunts, 8}], 6}],
Hordes = [grunts, runners, splitters],
%% The points of each kind of horde.
Points = #{grunts => 10, runners => 25, splitters => 20},
%% The distance from the middle of a boid to its edge, for a touch.
Reach = fun(grunts, _) -> 1.5; (runners, _) -> 1.3; (splitters, #{size := S}) -> 0.7 + 0.5 * S; (rover, _) -> 1.8; (_, _) -> 1.0 end,
IsHorde = fun(Group) -> lists:member(Group, Hordes) end,
Dir = fun(A) -> {math:cos(A), math:sin(A)} end,
Speed = fun(grunts, W) -> 10.0 + 0.5 * (W - 1); (runners, W) -> 14.0 + 0.5 * (W - 1); (splitters, W) -> 5.5 + 0.3 * (W - 1) end,

%% The rules of each kind. A grunt hunts the rover in a pack (pursue, with
%% separation and cohesion), and takes the goats on its way. A runner is
%% fast, and evades the sight of the rover: it comes from a flank. A
%% splitter hunts alone, or follows the splitter that made it (follow).
%% A goat flees each kind of horde, and keeps with its herd.
Apart = fun(W, R) -> {separation, W, #{radius => R, groups => Hordes}} end,
Rules = fun(grunts) -> [{pursue, 3.0, #{target => {boid, rover}}}, {{pursue, goats}, 3.5, #{target => {group, goats}}},
                        Apart(1.5, 2.6), {cohesion, 0.6, #{radius => 12}}, {contain, 3.0, #{margin => 4}}];
           (runners) -> [{pursue, 2.0, #{target => {boid, rover}}}, {evade, 4.0, #{target => {boid, sight}, radius => 12, max_time => 0.5}},
                         {wander, 1.5}, Apart(2.0, 3.0), {contain, 3.0, #{margin => 4}}];
           (hunt) -> [{pursue, 1.5, #{target => {boid, rover}}}, {wander, 0.8}, Apart(1.5, 3.0), {contain, 3.0, #{margin => 5}}];
           (follow) -> [{leader, 4.0, #{target => {related, made_by}, distance => 3.5, slow_radius => 4.0}}, Apart(1.5, 3.0), {contain, 3.0, #{margin => 5}}];
           (goats) -> [{{flee, grunts}, 3.0, #{target => {group, grunts}, radius => 12}}, {{flee, runners}, 3.0, #{target => {group, runners}, radius => 12}},
                       {{flee, splitters}, 3.0, #{target => {group, splitters}, radius => 12}}, {separation, 1.5, #{radius => 2.6, groups => [goats]}},
                       {alignment, 0.8}, {cohesion, 1.0}, {wander, 0.5}, {contain, 4.0, #{margin => 10}}]
        end,

%% Your rover. Its rule is a fun: the force to the velocity of the left
%% stick (20 in a second at a full stick).
Drive = fun(#{vel := V}, _Near, #{sense := #{sticks := #{left := #{x := X, y := Y}}}, dt := Dt}) ->
    boids_vec:scale(boids_vec:sub({X * 20.0, Y * 20.0}, V), min(8.0, 0.9 / max(Dt, 0.02)))
end,
%% Decide: the aim and the trigger. The right stick aims and fires while
%% it is held; on a computer, the aim follows the mouse. The hordes that
%% touch the rover go into its data (hits), for the game. The size of the
%% rover on the page is its hull, and 10 more while it is safe.
Steer = fun(#{sense := #{sticks := #{right := R}, device := Device}, pointer := Pointer, neighbors := Near, game := G},
            B = #{pos := {X0, Y0}, data := D = #{aim := Aim0}}) ->
    Aim = case {R, Device, Pointer} of
        {#{down := true, x := X, y := Y}, _, _} when X * X + Y * Y > 0.04 -> math:atan2(Y, X);
        {#{down := false}, computer, {PX, PY}} when abs(PX - X0) + abs(PY - Y0) > 1 -> math:atan2(PY - Y0, PX - X0);
        _ -> Aim0
    end,
    Touching = [Id || #{id := Id, group := Grp, data := HD, dist := Dist} <- Near, IsHorde(Grp), Dist =< 1.8 + Reach(Grp, HD)],
    Safe = case maps:get(time, G) < maps:get(safe, G) of true -> 10; false -> 0 end,
    B#{data := D#{aim := Aim, angle => Aim, fire => maps:get(down, R), hits => Touching, size => maps:get(hull, G) + Safe}}
end,
%% Act: the rover stays in the arena. It stops at a side.
Side = fun(P, V, _) when P < 1.5 -> {1.5, max(V, 0.0)}; (P, V, Size) when P > Size - 1.5 -> {Size - 1.5, min(V, 0.0)}; (P, V, _) -> {P, V} end,
Inside = fun(B = #{pos := {X, Y}, vel := {VX, VY}}) ->
    {X1, VX1} = Side(X, VX, 160.0), {Y1, VY1} = Side(Y, VY, 90.0),
    B#{pos := {X1, Y1}, vel := {VX1, VY1}}
end,

%% The sight: a boid 12 in front of the rover, along the aim. Its rule
%% moves it to that place in one step, so it has the velocity of the aim,
%% and the runners evade it.
Keep = fun(#{pos := Pos, vel := V}, _Near, #{dt := Dt, lookup := Lookup}) when Dt > 0 ->
               case Lookup(rover) of
                   {ok, #{pos := R, data := #{aim := A}}} ->
                       Want = boids_vec:scale(boids_vec:sub(boids_vec:add(R, boids_vec:scale(Dir(A), 12.0)), Pos), 1 / Dt),
                       boids_vec:scale(boids_vec:sub(Want, V), 1 / Dt);
                   _ -> boids_vec:scale(V, -1 / Dt)
               end;
          (_, _, _) -> {0.0, 0.0}
       end,

%% A shot flies in a line for 0.65 seconds. Decide: it looks for a horde
%% near the line of its move in this step (a fast shot does not jump over
%% a horde), and keeps it in its data (hit) for the game.
Aimed = fun(#{neighbors := Near, dt := Dt}, B = #{vel := V, data := D = #{hit := none}}) ->
                S2 = max(boids_vec:dot(V, V), 0.01),
                case [Id || #{id := Id, group := Grp, data := HD, offset := O} <- Near, IsHorde(Grp),
                            boids_vec:dist(O, boids_vec:scale(V, min(max(boids_vec:dot(O, V) / S2, 0.0), Dt))) =< Reach(Grp, HD) + 0.5] of
                    [Id | _] -> B#{data := D#{hit := Id}};
                    [] -> B
                end;
           (_, B) -> B
        end,
Shot = fun(Pos, A, T) ->
    #{group => shots, pos => boids_vec:add(Pos, boids_vec:scale(Dir(A), 2.2)), vel => boids_vec:scale(Dir(A), 50.0),
      min_speed => 50.0, max_speed => 50.0, perception => 9.0, rules => [], decide => Aimed, data => #{hit => none, until => T + 0.65}}
end,
%% A shockwave: a ring that grows from the rover for 0.45 seconds, to a
%% radius of 12 to 28 (the strength of the shake). Decide: the hordes that
%% the ring reaches go into its data (hits). Its size on the page is half
%% its radius now (its kind has the size 2).
Grow = fun(#{neighbors := Near, game := #{time := T}}, B = #{data := D = #{born := Born, radius := R, hits := Hits}}) ->
    Now = R * max(0.0, min((T - Born) / 0.45, 1.0)),
    New = [Id || #{id := Id, group := Grp, data := HD, dist := Dist} <- Near, IsHorde(Grp), Dist =< Now + Reach(Grp, HD), not lists:member(Id, Hits)],
    B#{data := D#{size := round(Now / 2), hits := New ++ Hits}}
end,
Wave = fun(Pos, S, T) ->
    #{group => shockwaves, pos => Pos, vel => {0.0, 0.0}, max_speed => 0.0, perception => 31.0, rules => [], decide => Grow,
      data => #{born => T, radius => 12.0 + 16.0 * S, size => 0, hits => []}}
end,

%% A splitter. Decide: a splitter that follows its maker hunts alone when
%% the maker is gone (its relations went with it).
Orphan = fun(#{related := Related}, B = #{id := Id, data := D = #{mode := follow, speed := S}}) ->
                 case Related(Id, made_by) of
                     [] -> boids_boid:update(B, #{rules => Rules(hunt), max_speed => S, data => D#{mode := hunt}});
                     _ -> B
                 end;
            (_, B) -> B
         end,
%% A horde: a grunt, a runner, or a splitter (its size, and its mode).
Horde = fun(splitters, Pos, V, S, Size, Mode) ->
                #{group => splitters, pos => Pos, vel => V, perception => 12.0, max_force => 30, rules => Rules(Mode), decide => Orphan,
                  max_speed => case Mode of follow -> S * 1.5; hunt -> S end, data => #{size => Size, mode => Mode, speed => S}};
           (Kind, Pos, V, S, _, _) ->
                #{group => Kind, pos => Pos, vel => V, max_speed => S, rules => Rules(Kind),
                  perception => case Kind of runners -> 16.0; _ -> 14.0 end, max_force => case Kind of runners -> 45; _ -> 30 end}
        end,
%% A goat. Decide: the rover that touches it saves it, and a horde that
%% touches it takes it. Its fate stays in its data, for the game.
Fate = fun(#{neighbors := Near}, B = #{data := D = #{fate := none}}) ->
               Meets = fun(Groups) -> [x || #{group := Grp, data := HD, dist := Dist} <- Near, lists:member(Grp, Groups), Dist =< 1.0 + Reach(Grp, HD)] =/= [] end,
               case {Meets([rover]), Meets(Hordes)} of
                   {true, _} -> B#{data := D#{fate := saved}};
                   {_, true} -> B#{data := D#{fate := taken}};
                   _ -> B
               end;
          (_, B) -> B
       end,
%% A herd of goats at a place far from the rover.
Herd = fun(Count, Rover) ->
    {_, Center} = lists:max([{boids_vec:dist(P, Rover), P} || _ <- lists:seq(1, 12), P <- [{30.0 + rand:uniform() * 100.0, 22.0 + rand:uniform() * 46.0}]]),
    [#{group => goats, pos => boids_vec:add(Center, {(rand:uniform() - 0.5) * 8.0, (rand:uniform() - 0.5) * 8.0}),
       vel => boids_vec:scale(boids_vec:random_unit(2), 2.0), perception => 13.0, max_speed => 8.5, max_force => 25,
       rules => Rules(goats), decide => Fate, data => #{fate => none}} || _ <- lists:seq(1, Count)]
end,
%% A pack comes in just out of the arena, at one of the 3 sides farthest
%% from the rover. The rule contain brings it in.
Pack = fun(W, Kind, Count, Rover, Wave1) ->
    Sides = [{{-2.0, 45.0}, {0.0, 1.0}, {1.0, 0.0}}, {{162.0, 45.0}, {0.0, 1.0}, {-1.0, 0.0}},
             {{80.0, -2.0}, {1.0, 0.0}, {0.0, 1.0}}, {{80.0, 92.0}, {1.0, 0.0}, {0.0, -1.0}}],
    [_ | Far] = lists:sort([{boids_vec:dist(P, Rover), S} || S = {P, _, _} <- Sides]),
    {_, {At, Along, In}} = lists:nth(rand:uniform(3), Far),
    Span = case Along of {1.0, _} -> 56.0; _ -> 31.5 end,
    Center = boids_vec:add(At, boids_vec:scale(Along, (rand:uniform() - 0.5) * 2 * Span)),
    S = Speed(Kind, Wave1),
    [boids:add(W, Horde(Kind, boids_vec:add(Center, boids_vec:add(boids_vec:scale(Along, (K - (Count + 1) / 2) * 2.5), boids_vec:scale(In, -rand:uniform() * 3))),
                        boids_vec:scale(In, S * 0.8), S, 3, hunt)) || K <- lists:seq(1, Count)]
end,
RoverAt = fun(Boids) -> case [P || #{group := rover, pos := P} <- Boids] of [P | _] -> P; [] -> {80.0, 45.0} end end,

%% The steps of the game, at each tick.
%% Look: the time, and the boids for the other steps.
Look = fun(#{world := W, time := T}, G) -> G#{time := T, boids => boids:snapshot(W)} end,
%% Fire: the rover shoots each 0.12 seconds while the right stick is
%% held. A shake sends a shockwave, 3 in a game.
Fire = fun(#{world := W, time := T, events := Events}, G0 = #{boids := Boids, reload := Reload, phase := Phase}) when Phase =:= between; Phase =:= play ->
               case [B || B = #{group := rover} <- Boids] of
                   [#{pos := Pos, data := #{aim := A, fire := Trigger}}] ->
                       G1 = case Trigger andalso T >= Reload of
                           true -> boids:add(W, Shot(Pos, A, T)), G0#{reload := max(Reload, T - 0.12) + 0.12};
                           false -> G0
                       end,
                       lists:foldl(fun(S, G = #{blasts := N}) when N > 0 -> boids:add(W, Wave(Pos, S, T)), G#{blasts := N - 1}; (_, G) -> G end,
                                   G1, [S || #{kind := shake, strength := S} <- Events]);
                   _ -> G0
               end;
          (_, G) -> G
       end,
%% Hits: a horde that a shot or a shockwave found. A hit on a splitter of
%% the size 2 or 3 makes it one size smaller, and starts one more
%% splitter of that size, with the relation made_by to its maker.
Hit = fun(W, Id, G = #{boids := Boids, score := Score, kills := Kills}) ->
    case [B || B = #{id := I} <- Boids, I =:= Id] of
        [#{group := splitters, pos := P, vel := V, data := D = #{size := S, speed := Sp}}] when S > 1 ->
            boids:update(W, Id, #{data => D#{size := S - 1}}),
            Out = Dir(rand:uniform() * 2 * math:pi()),
            {ok, Child} = boids:add(W, Horde(splitters, boids_vec:add(P, boids_vec:scale(Out, 1.5)), boids_vec:add(V, boids_vec:scale(Out, 6.0)), Sp, S - 1, follow)),
            boids:relate(W, Child, made_by, Id),
            G#{score := Score + 10};
        [#{group := Grp}] -> boids:remove(W, Id), G#{score := Score + maps:get(Grp, Points), kills := Kills + 1};
        [] -> G
    end
end,
Hits = fun(#{world := W, time := T}, G = #{boids := Boids}) ->
    Shots = [{Id, H} || #{group := shots, id := Id, data := #{hit := H, until := U}} <- Boids, H =/= none orelse T >= U],
    [boids:remove(W, Id) || {Id, _} <- Shots],
    [boids:remove(W, Id) || #{group := shockwaves, id := Id, data := #{born := Born}} <- Boids, T > Born + 0.6],
    Found = lists:usort([H || {_, H} <- Shots, H =/= none] ++ lists:append([H || #{group := shockwaves, data := #{hits := H}} <- Boids])),
    lists:foldl(fun(Id, Acc) -> Hit(W, Id, Acc) end, G, Found)
end,
%% Touch: a horde that touches the rover hits it, and stops with no
%% points; the rover is then safe for 2 seconds. A goat that the rover
%% touches is saved: each goat of a wave gives 100 points more than the
%% goat before it. A horde that touches a goat takes it.
Touch = fun(#{world := W, time := T}, G0 = #{boids := Boids, safe := Safe, hull := Hull}) ->
    G1 = case [H || #{group := rover, data := #{hits := H}} <- Boids] of
        [[_ | _] = Crash] when T >= Safe -> [boids:remove(W, H) || H <- Crash], G0#{hull := Hull - 1, safe := T + 2.0};
        _ -> G0
    end,
    lists:foldl(fun(#{id := Id, data := #{fate := saved}}, G = #{run := N, score := S, saved := K}) -> boids:remove(W, Id), G#{run := N + 1, score := S + 100 * (N + 1), saved := K + 1};
                   (#{id := Id, data := #{fate := taken}}, G = #{taken := K}) -> boids:remove(W, Id), G#{taken := K + 1};
                   (_, G) -> G
                end, G1, [B || B = #{group := goats} <- Boids])
end,
%% Waves: the packs of a wave come one after the other, when the arena
%% has room (36 hordes at most). A later wave has less time between two
%% packs, and faster hordes. The wave ends when no pack is left and no
%% horde is in the arena; 3 seconds later, the next wave comes, with its
%% herd (10 goats at most in the arena).
Waves = fun(#{world := W, time := T}, G = #{phase := between, until := U, wave := N, boids := Boids}) when T >= U ->
                {Packs, Goats} = lists:nth(N + 1, Plan),
                Gap = max(3.7 - 0.2 * (N + 1), 2.0),
                Left = 10 - length([x || #{group := goats} <- Boids]),
                N > 0 andalso [boids:add(W, Goat) || Goat <- Herd(min(Goats, Left), RoverAt(Boids))],
                G#{phase := play, wave := N + 1, run := 0, queue := [{T + 0.5 + K * Gap, P} || {K, P} <- lists:enumerate(0, Packs)]};
           (#{world := W, time := T}, G = #{phase := play, queue := Queue, wave := N, boids := Boids}) ->
                Count = length([x || #{group := Grp} <- Boids, IsHorde(Grp)]),
                case Queue of
                    [{At, {Kind, C}} | Rest] when At =< T, Count + C =< 36 -> Pack(W, Kind, C, RoverAt(Boids), N), G#{queue := Rest};
                    [] when Count =:= 0, N >= length(Plan) -> G#{phase := won};
                    [] when Count =:= 0 -> G#{phase := between, until := T + 3.0};
                    _ -> G
                end;
           (_, G) -> G
        end,
%% The end: the third hit on the rover loses the game, and the world
%% stops. The readings and the message.
End = fun(#{world := W, time := T}, G = #{phase := Phase0, hull := Hull, wave := N, score := S, saved := K, run := Run, until := U}) ->
    Phase = case Hull =< 0 of true -> lost; false -> Phase0 end,
    (Phase =:= won orelse Phase =:= lost) andalso boids:set_time_scale(W, 0.0),
    Of = io_lib:format("~b of ~b", [max(N, 1), length(Plan)]),
    Tail = io_lib:format(" Score ~b, with ~b goats saved.", [S, K]),
    Message = case Phase of
        won -> [<<"You won: the arena is clear after all the waves.">>, Tail];
        lost -> [<<"The hordes broke your rover in wave ">>, Of, <<".">>, Tail];
        between when N =:= 0 -> io_lib:format("Wave 1 comes in ~b s. Save the goats: touch them with your rover.", [ceil(max(U - T, 0.0))]);
        between -> io_lib:format("Wave ~b is clear. The next wave comes in ~b s.", [N, ceil(max(U - T, 0.0))]);
        play -> io_lib:format("Wave ~s. The next goat gives ~b points.", [Of, 100 * (Run + 1)])
    end,
    maps:remove(boids, G#{phase := Phase, message => iolist_to_binary(Message),
                          readings => [{<<"Wave">>, iolist_to_binary(Of)}, {<<"Score">>, S}, {<<"Hull">>, max(Hull, 0)},
                                       {<<"Shockwaves">>, maps:get(blasts, G)}, {<<"Goats saved">>, K}]})
end,

#{box => {160, 90},
  ground => sand,
  kinds => [#{name => rover, shape => rover, color => cool, size => 2.8}, #{name => sight, shape => rover_sight, color => cool, size => 1.8},
            #{name => shots, shape => spark, color => gold, size => 0.6}, #{name => grunts, shape => grunt, color => warm, size => 1.8},
            #{name => runners, shape => runner, color => plum, size => 1.7}, #{name => splitters, shape => splitter, color => leaf, size => 1.0},
            #{name => goats, shape => goat, color => fur, size => 1.7}, #{name => shockwaves, shape => shockwave, color => cool, size => 2.0}],
  sense => #{use => #{sticks => [<<"move the rover">>, <<"aim and fire">>], shake => <<"send a shockwave">>},
             sticks => #{from => rover}, codes => #{shake => [<<"Space">>]}},
  boids => [#{id => rover, group => rover, pos => {80.0, 45.0}, perception => 6.0, max_speed => 20.0, max_force => 400,
              rules => [{Drive, 1.0}], decide => Steer, act => Inside, data => #{aim => 0.0, fire => false, hits => []}},
            #{id => sight, group => sight, pos => {92.0, 45.0}, perception => 0.0, max_speed => 500, max_force => 1.0e6, rules => [{Keep, 1.0}]}
            | Herd(element(2, hd(Plan)), {80.0, 45.0})],
  game => #{time => 0.0, phase => between, wave => 0, until => 2.5, queue => [], hull => 3, blasts => 3, safe => 2.0, reload => 0.0,
            score => 0, run => 0, saved => 0, taken => 0, kills => 0},
  step => [Look, Fire, Hits, Touch, Waves, End]}.
