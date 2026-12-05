%% Last Seen, a fork. You are a thief in a market: steal purses, then go
%% out through a gate. The police know only what witnesses tell them,
%% late. Arrows: walk. Hold A: run (each citizen that sees it tells the
%% police). Stop next to a gold purse, then B: steal it. B at the Coats
%% stall: a new coat. At the end, B: the next level.

%% The stalls are obstacles. A level has citizens (some with a purse),
%% officers, stalls with a purse, the seconds of a call, the loot that it
%% needs, and new coats.
Stalls = [{<<"Fish">>, {38, 24}, 5}, {<<"Fruit">>, {38, 66}, 5}, {<<"Bread">>, {80, 66}, 5}, {<<"Coats">>, {80, 24}, 5},
          {<<"Spices">>, {122, 24}, 5}, {<<"Pots">>, {122, 66}, 5}, {<<"Cheese">>, {80, 45}, 4}],
Levels = {#{citizens => 34, purses => 5, officers => [{120, 45}, {60, 10}, {100, 80}], rich => [<<"Fish">>, <<"Pots">>],
            call => {1.5, 3.5}, need => 3, changes => 1},
          #{citizens => 30, purses => 4, officers => [{120, 45}, {60, 10}, {100, 80}, {40, 45}],
            rich => [<<"Fruit">>, <<"Spices">>], call => {1.0, 2.5}, need => 4, changes => 2},
          #{citizens => 26, purses => 4, officers => [{120, 45}, {60, 10}, {100, 80}, {40, 45}, {80, 30}],
            rich => [<<"Bread">>, <<"Fish">>, <<"Pots">>], call => {0.7, 1.8}, need => 5, changes => 2}},
Gates = [{0, 37, 5, 53, <<"Mill gate">>}, {155, 37, 160, 53, <<"Bridge gate">>}, {70, 85, 90, 90, <<"Hill gate">>},
         {70, 0, 90, 5, <<"Port gate">>}],
Start = {8.0, 45.0},
Colors = #{red => warm, green => leaf, blue => ink},
Text = fun(Format, Args) -> iolist_to_binary(io_lib:format(Format, Args)) end,

%% The thief: its force is a rule of its own, a fun that reads the keys.
%% It walks at 3.8 (the speed of the crowd), and runs at 8.
Legs = fun(#{vel := Vel}, _Near, #{keys := Keys}) ->
    On = fun(Key) -> case lists:member(Key, Keys) of true -> 1.0; false -> 0.0 end end,
    Want = boids_vec:scale(boids_vec:normalize({On(right) - On(left), On(up) - On(down)}), 3.8 + 4.2 * On(a)),
    boids_vec:scale(boids_vec:sub(Want, Vel), 5.0)
end,
%% Decide: the data of the thief is what the others see: its coat, the
%% time of its last theft (from the game), and if it runs.
Shows = fun(Seen, Boid) ->
    #{coat := Coat, theft_at := At} = map_get(game, Seen),
    Boid#{data := #{kind => Coat, coat => Coat, theft_at => At, running => boids_vec:norm(map_get(vel, Boid)) > 5.5}}
end,
%% Act: the thief stays in the square.
Square = fun(Boid = #{pos := {X, Y}}) -> Boid#{pos := {min(max(X, 0.5), 159.5), min(max(Y, 0.5), 89.5)}} end,
Thief = #{id => thief, group => thief, pos => Start, vel => {0.0, 0.0}, perception => 6, max_speed => 8.0, max_force => 60,
          combine => priority, rules => [{avoid, 3.0, #{lookahead => 0.6}}, {Legs, 1.0}],
          data => #{kind => red, coat => red, theft_at => -10.0, running => false}, decide => Shows, act => Square},

%% A citizen walks from stall to stall, and stays at a stall for some
%% seconds. Its state is {Mode, Timer, Rest}: Mode is {walk, Target},
%% shop or {call, Sighting}, and the clocks are in seconds.
Front = fun() ->
    {_, At, R} = lists:nth(rand:uniform(length(Stalls)), Stalls),
    boids_vec:add(At, boids_vec:scale(boids_vec:random_unit(2), R + 3))
end,
WalkTo = fun(Target) -> [{avoid, 3.0, #{lookahead => 1.2}}, {arrive, 1.0, #{target => Target, slow_radius => 4}},
                         {separation, 1.2, #{radius => 2.2}}, {wander, 0.3}, {contain, 2.0, #{margin => 4}}] end,
Stand = [{avoid, 3.0, #{lookahead => 1.0}}, {separation, 1.2, #{radius => 2.2}}],
Become = fun(Boid, Mode, Timer, Rest) ->
    Data = map_get(data, Boid),
    {Rules, Speed} = case Mode of {walk, Target} -> {WalkTo(Target), 3.4}; _ -> {Stand, 0.6} end,
    Kind = case {Mode, map_get(purse, Data)} of {{call, _}, _} -> witnesses; {_, true} -> purses; _ -> citizens end,
    boids_boid:update(Boid, #{rules => Rules, max_speed => Speed, state => {Mode, Timer, Rest}, data => Data#{kind => Kind}})
end,
%% What a citizen notices of the thief near it: a theft, a person that
%% runs, or a person in front of it with the coat that the police want
%% (for 20 seconds). After a call, it reports nothing for some seconds.
Notice = fun(Seen, Boid, Rest, #{pos := At, data := Data}, Dist) ->
    #{time := Now, wanted := {Wanted, Since}} = map_get(game, Seen),
    Coat = map_get(coat, Data),
    if
        Now - map_get(theft_at, Data) < 0.7 -> {At, Coat};
        Rest > 0 -> none;
        map_get(running, Data) -> {At, Coat};
        Wanted =/= Coat; Now - Since > 20.0 -> none;
        Dist =< 2.5 -> {At, Coat};
        Dist =< 4.5 -> case boids_vec:dot(map_get(vel, Boid), boids_vec:sub(At, map_get(pos, Boid))) > 0 of
                           true -> {At, Coat};
                           false -> none
                       end;
        true -> none
    end
end,
%% Decide: a witness stands, and calls the police for some seconds. Then
%% its sighting (said, in its data) has the place, the coat and the time
%% of the moment that it saw the thief: the thief is far from there now.
Citizen = fun(Seen, Boid) ->
    {Mode, Timer0, Rest0} = map_get(state, Boid),
    Dt = map_get(dt, Seen),
    {Timer, Rest} = {Timer0 - Dt, max(0.0, Rest0 - Dt)},
    {ok, Thief1} = (map_get(lookup, Seen))(thief),
    Dist = boids_vec:dist(map_get(pos, Boid), map_get(pos, Thief1)),
    What = case Mode of
               {call, _} -> none;
               _ when Dist > 10 -> none;
               _ -> Notice(Seen, Boid, Rest, Thief1, Dist)
           end,
    case {Mode, What} of
        {_, {At, Coat}} ->
            #{call := {Low, High}, time := Now} = map_get(game, Seen),
            Become(Boid, {call, {At, Coat, Now}}, Low + rand:uniform() * (High - Low), Rest);
        {{call, {At, Coat, Time}}, _} when Timer =< 0 ->
            Said = {{map_get(id, Boid), Time}, At, Coat, Time},
            Become(Boid#{data := (map_get(data, Boid))#{said := Said}}, {walk, Front()}, 0.0, 5.0);
        {shop, _} when Timer =< 0 -> Become(Boid, {walk, Front()}, 0.0, Rest);
        {{walk, Target}, _} ->
            case boids_vec:dist(map_get(pos, Boid), Target) < 2.0 of
                true -> Become(Boid, shop, 2.0 + rand:uniform() * 3.0, Rest);
                false -> Boid#{state := {Mode, Timer, Rest}}
            end;
        _ -> Boid#{state := {Mode, Timer, Rest}}
    end
end,
Person = fun(Purse) ->
    Target = Front(),
    %% A place in one of the 4 free columns between the stalls.
    Pos = {element(rand:uniform(4), {20, 59, 101, 140}) + rand:uniform() * 16 - 8, 8 + rand:uniform() * 74},
    #{group => citizens, pos => Pos, vel => boids_vec:scale(boids_vec:random_unit(2), 1.7), perception => 14, max_speed => 3.4,
      rules => WalkTo(Target), state => {{walk, Target}, 0.0, 0.0}, decide => Citizen,
      data => #{kind => case Purse of true -> purses; false -> citizens end, purse => Purse, said => none}}
end,

%% An officer knows sightings {Id, Place, Coat, Time}: from the radio, its
%% own, and the newest of each officer that it sees (in their data). Its
%% state is {Mode, Known, Checked, Lost, Since, Tired}: Checked is the time
%% of the last sighting that it checked.
Duty = fun(patrol) -> {[{avoid, 3.0, #{lookahead => 1.2}}, {contain, 2.0, #{margin => 8}}, {separation, 1.0, #{radius => 2.5}},
                        {wander, 1.0}, {cruise, 0.5, #{speed => 2.4}}], 2.6};
          ({search, At}) -> {[{avoid, 3.0, #{lookahead => 1.0}}, {arrive, 1.0, #{target => At, slow_radius => 3}},
                              {separation, 1.0, #{radius => 2.5}}], 7.0};
          (chase) -> {[{avoid, 2.0, #{lookahead => 0.5}}, {pursue, 1.0, #{target => {boid, thief}}}], 9.0}
       end,
%% Add a sighting, the newest first (6 at most), in place of one with the
%% same id (the sighting of an officer that chases).
Learn = fun(S = {Id, _, _, _}, Known) -> lists:sublist(lists:reverse(lists:keysort(4, [S | lists:keydelete(Id, 1, Known)])), 6) end,
Shared = fun(Near) -> [S || N <- Near, map_get(group, N) =:= officers, S <- [map_get(newest, map_get(data, N))], S =/= none] end,
%% A new mode changes the rules. The data shows the mode and the newest.
Post = fun(Boid, State = {Mode, Known, _, _, _, _}) ->
    Data = #{kind => officers, mode => Mode, newest => case Known of [N | _] -> N; [] -> none end},
    case element(1, map_get(state, Boid)) of
        Mode -> Boid#{state := State, data := Data};
        _ -> {Rules, Speed} = Duty(Mode),
             boids_boid:update(Boid, #{rules => Rules, max_speed => Speed, state => State, data => Data})
    end
end,
%% Decide: an officer chases the thief that it sees (12 at most) when the
%% thief steals now, runs near it, or has a coat of a sighting that it
%% knows. After 6 seconds of a chase, it rests 3 seconds. A thief that it
%% no longer sees: it goes to where it saw it last. Else it goes to its
%% newest sighting; there it finds nothing, and forgets the sightings to
%% that time. Else it patrols.
Officer = fun(Seen, Boid) ->
    #{time := Now, radio := Radio} = map_get(game, Seen),
    {Mode, Known0, Checked, Lost, Since, Tired} = map_get(state, Boid),
    Heard = [S || S <- maps:get(map_get(id, Boid), Radio, []) ++ Shared(map_get(neighbors, Seen)), element(4, S) > Checked,
                  not lists:member(S, Known0)],
    Known = [S || S <- lists:foldl(Learn, Known0, Heard), Now - element(4, S) < 40.0],
    {ok, #{pos := At, data := Data}} = (map_get(lookup, Seen))(thief),
    Dist = boids_vec:dist(map_get(pos, Boid), At),
    Knows = Dist =< 12 andalso Now >= Tired andalso
        (Now - map_get(theft_at, Data) < 0.7 orelse (map_get(running, Data) andalso Dist =< 9)
         orelse lists:keymember(map_get(coat, Data), 3, Known)),
    if
        Knows ->
            From = case Mode of chase -> Since; _ -> Now end,
            Mine = Learn({{officer, map_get(id, Boid)}, At, map_get(coat, Data), Now}, Known),
            case Now - From > 6.0 of
                true -> Post(Boid, {{search, At}, Mine, Checked, none, From, Now + 3.0});
                false -> Post(Boid, {chase, Mine, Checked, At, From, Tired})
            end;
        Mode =:= chase -> Post(Boid, {{search, Lost}, Known, Checked, none, Since, Tired});
        Known =/= [] ->
            [{_, Place, _, Time} | _] = Known,
            case Mode =:= {search, Place} andalso boids_vec:dist(map_get(pos, Boid), Place) < 4.0 of
                true -> Post(Boid, {patrol, [], Time, Lost, Since, Tired});
                false -> Post(Boid, {{search, Place}, Known, Checked, Lost, Since, Tired})
            end;
        true -> Post(Boid, {patrol, Known, Checked, Lost, Since, Tired})
    end
end,
Cop = fun(Pos) ->
    {Rules, Speed} = Duty(patrol),
    #{group => officers, pos => Pos, perception => 30, max_force => 40, max_speed => Speed, rules => Rules, decide => Officer,
      state => {patrol, [], -1.0, none, 0.0, 0.0}, data => #{kind => officers, mode => patrol, newest => none}}
end,
People = fun(N) ->
    #{citizens := Count, purses := Purses, officers := Posts} = element(N, Levels),
    [Person(K =< Purses) || K <- lists:seq(1, Count)] ++ [Cop(P) || P <- Posts]
end,

%% The game of level N at the time T, and the zones of the page: the
%% gates, and the stalls (gold: a purse, plum: new coats).
Zones = fun(G = #{rich := Rich}) ->
    Color = fun(<<"Coats">>) -> plum; (Stall) -> case lists:member(Stall, Rich) of true -> gold; false -> rock end end,
    G#{zones => [{X0, Y0, X1, Y1, cool, Gate} || {X0, Y0, X1, Y1, Gate} <- Gates]
                ++ [{X - R - 1, Y - R - 1, X + R + 1, Y + R + 4, Color(Stall), Stall} || {Stall, {X, Y}, R} <- Stalls]}
end,
NewLevel = fun(N, T) ->
    #{rich := Rich, call := Call, need := Need, changes := Changes} = element(N, Levels),
    Zones(#{level => N, state => sneaking, start => T, time => T, rich => Rich, call => Call, need => Need, changes => Changes,
            loot => 0, coat => red, theft_at => -10.0, wanted => {none, -100.0}, sightings => [], radio => #{}, chasing => 0,
            note => {"", 0.0}, was => [], shown => none, marked => none})
end,

%% The steps of the game, at each tick.
%% The radio: each new sighting of a witness goes to the nearest officer,
%% and its coat to the citizens. Small funs with few variables run fast.
News = fun(Rows, Old) ->
    [{S, map_get(pos, R)} || R <- Rows, S <- [maps:get(said, map_get(data, R), none)], S =/= none,
                             not lists:keymember(element(1, S), 1, Old)]
end,
Of = fun(Rows, Group) -> [R || R <- Rows, map_get(group, R) =:= Group] end,
Tell = fun({S, From}, Officers, T, G = #{radio := Radio, sightings := Old}) ->
    {_, O} = lists:min([{boids_vec:dist(map_get(pos, R), From), map_get(id, R)} || R <- Officers]),
    G#{radio := Radio#{O => lists:sublist([S | maps:get(O, Radio, [])], 6)}, sightings := [S | Old], wanted := {element(3, S), T}}
end,
Police = fun(#{world := W, time := T}, G = #{state := sneaking}) ->
    Rows = boids:snapshot(W),
    Officers = Of(Rows, officers),
    G1 = lists:foldl(fun(One, Acc) -> Tell(One, Officers, T, Acc) end, G#{time := T}, News(Rows, map_get(sightings, G))),
    G1#{chasing := length([O || O <- Officers, map_get(mode, map_get(data, O)) =:= chase])};
(#{time := T}, G) -> G#{time := T}
end,
%% B: steal the nearest purse of a citizen or of a stall (3 from you at
%% most; you must stop), or a new coat at the Coats stall (not the coat
%% now, and not the coat that the police want).
Note = fun(G, T, Say) -> G#{note := {[Say, " "], T + 2.5}} end,
Coat = fun(T, G = #{changes := 0}) -> Note(G, T, "You have no more new coats.");
          (T, G = #{coat := Old, wanted := {Wanted, _}, changes := Changes}) ->
              New = hd(([red, green, blue] -- [Old, Wanted]) ++ ([red, green, blue] -- [Old])),
              Note(G#{coat := New, changes := Changes - 1}, T, Text("A new coat: ~s.", [New]))
       end,
Steal = fun(W, T, G = #{rich := Rich, loot := Loot}) ->
    {ok, #{pos := At, vel := Vel}} = boids:lookup(W, thief),
    Purses = [{boids_vec:dist(At, map_get(pos, R)), R} || R <- boids:near(W, At, 3.0), map_get(group, R) =:= citizens,
                                                         map_get(purse, map_get(data, R))]
        ++ [{boids_vec:dist(At, P) - R, Stall} || {Stall, P, R} <- Stalls, lists:member(Stall, Rich),
                                                  boids_vec:dist(At, P) - R =< 3.0],
    AtCoats = boids_vec:dist(At, element(2, lists:keyfind(<<"Coats">>, 1, Stalls))) < 9.0,
    case {lists:sort(Purses), boids_vec:norm(Vel) > 1.0} of
        {[], _} when AtCoats -> Coat(T, G);
        {[], _} -> Note(G, T, "No purse is near you.");
        {_, true} -> Note(G, T, "Stop next to the purse.");
        {[{_, Stall} | _], false} when is_binary(Stall) -> Zones(G#{rich := Rich -- [Stall], loot := Loot + 1, theft_at := T});
        {[{_, Row} | _], false} ->
            Data = map_get(data, Row),
            Kind = case map_get(kind, Data) of purses -> citizens; K -> K end,
            boids:update(W, map_get(id, Row), #{data => Data#{purse := false, kind := Kind}}),
            G#{loot := Loot + 1, theft_at := T}
    end
end,
%% After the end: the next level after an escape, or the same level
%% again. The thief goes back to the start.
Next = fun(W, T, #{state := State, level := N}) ->
    New = case State of escaped -> N rem tuple_size(Levels) + 1; caught -> N end,
    [boids:remove(W, map_get(id, R)) || R <- boids:snapshot(W), map_get(id, R) =/= thief],
    [{ok, _} = boids:add(W, B) || B <- People(New)],
    boids:update(W, thief, #{pos => Start, vel => {0.0, 0.0}}),
    boids:set_time_scale(W, 1.0),
    NewLevel(New, T)
end,
Keys = fun(#{world := W, time := T, keys := Down}, G = #{state := State, was := Was}) ->
    case {lists:member(b, Down -- Was), State} of
        {false, _} -> G;
        {true, sneaking} -> Steal(W, T, G);
        {true, _} -> Next(W, T, G)
    end
end,
%% The end: the thief in a gate with the loot escapes, and an officer that
%% chases the thief and touches it catches it. Then the time stops.
End = fun(#{world := W, time := T}, G = #{state := sneaking, loot := Loot, need := Need}) ->
    {ok, #{pos := {X, Y} = At}} = boids:lookup(W, thief),
    Out = Loot >= Need andalso [Gate || {X0, Y0, X1, Y1, Gate} <- Gates, X >= X0, X =< X1, Y >= Y0, Y =< Y1] =/= [],
    Caught = [R || R <- boids:near(W, At, 1.6), map_get(group, R) =:= officers, map_get(mode, map_get(data, R)) =:= chase],
    case {Out, Caught} of
        {true, _} -> boids:set_time_scale(W, 0.0), G#{state := escaped, start := T - map_get(start, G)};
        {_, [_ | _]} -> boids:set_time_scale(W, 0.0), G#{state := caught};
        _ -> G
    end;
(_Tick, G) -> G
end,
%% The page: the readings and the message when they change, and the
%% sightings of the last 30 seconds as marks, in the color of the coat.
Message = fun(#{state := sneaking, level := N, loot := Loot, need := Need, wanted := {Wanted, _}}) ->
    [Text("Level ~b. ", [N]), case Loot >= Need of true -> "Go out through a gate. "; false -> "Steal purses. " end,
     case Wanted of none -> "The police know nothing."; _ -> Text("The police look for a ~s coat.", [Wanted]) end];
(#{state := escaped, start := Took}) -> Text("You escaped in ~.1f seconds. B: the next level.", [Took]);
(#{state := caught}) -> "An officer caught you. Walk with the crowd. B: try again."
end,
View = fun(#{keys := Down, time := T}, G) ->
    Say = case map_get(note, G) of {Note1, Until} when T < Until -> Note1; _ -> "" end,
    Sightings = map_get(sightings, G),
    Shown = {maps:with([state, loot, wanted, changes, coat, chasing, sightings], G), Say},
    G1 = case map_get(shown, G) of
             Shown -> G;
             _ -> G#{shown := Shown,
                     message => iolist_to_binary([Say, Message(G)]),
                     readings => [{<<"Level">>, map_get(level, G)}, {<<"Loot">>, Text("~b of ~b", [map_get(loot, G), map_get(need, G)])},
                                  {<<"Sightings">>, length(Sightings)}, {<<"Chasing">>, map_get(chasing, G)},
                                  {<<"Coat">>, atom_to_binary(map_get(coat, G))}, {<<"New coats">>, map_get(changes, G)}]}
         end,
    Marked = {length(Sightings), trunc(T)},
    G2 = case map_get(marked, G) of
             Marked -> G1;
             _ -> G1#{marked := Marked,
                      marks => [{X, Y, map_get(C, Colors), 1.2} || {_, {X, Y}, C, Time} <- Sightings, T - Time < 30.0]}
         end,
    G2#{was := Down}
end,

#{box => {160, 90},
  ground => sand,
  kinds => [#{name => citizens, shape => person, color => rock, size => 1.7},
            #{name => purses, shape => person, color => gold, size => 1.7},
            #{name => witnesses, shape => person, color => plum, size => 1.7},
            #{name => officers, shape => person, color => cool, size => 2.0}
            | [#{name => C, shape => person, color => map_get(C, Colors), size => 2.2} || C <- [red, green, blue]]],
  obstacles => [{X, Y, R} || {_, {X, Y}, R} <- Stalls],
  boids => [Thief | People(1)],
  keys => #{a => <<"Run">>, b => <<"Steal">>},
  game => NewLevel(1, 0.0),
  step => [Police, Keys, End, View]}.
