%% Tag Yard, a fork. A game of tag in a school yard. One child is "it",
%% and the other children run from it. When "it" touches a child, that
%% child is it. You are one of the children: run with the arrows, and
%% hold A to sprint while you have stamina. In Classic, the child that is
%% it at the bell loses. In Freeze, three children are it: a child that
%% they touch is frozen, and a free child frees it with a touch. B starts
%% a round in the other mode. Change a rule or a weight, then press Run.

Mode = classic,
Rounds = #{classic => 90, freeze => 60},
Yard = {{4, 4}, {156, 86}},
Trees = [{38, 62, 5}, {80, 22, 6}, {118, 64, 5}, {58, 32, 4}, {132, 26, 4}],
Names = [<<"Ana">>, <<"Ben">>, <<"Cleo">>, <<"Dev">>, <<"Eli">>, <<"Fay">>, <<"Gus">>, <<"Hana">>, <<"Ivo">>, <<"Juno">>,
         <<"Kit">>, <<"Lea">>, <<"Milo">>, <<"Nia">>],
Touch = 2.6,

%% The rules that are funs. The neighbors come the nearest first. A
%% runner flees the nearest "it" inside its distance of fear: a tired
%% "it" is slow, so the runners come nearer to it (7, else 16). "It"
%% chases the nearest runner that it can tag. In Freeze, a runner goes to
%% a frozen friend when no "it" is near. (In a fork, map_get costs less
%% than a map pattern: the funs that run for each neighbor use it.)
Fear = fun(D) -> case map_get(tired, D) of true -> 7.0; false -> 16.0 end end,
Danger = fun(N) -> D = map_get(data, N), map_get(role, D) =:= it andalso map_get(dist, N) =< Fear(D) end,
Target = fun(N) -> D = map_get(data, N), map_get(role, D) =:= runner andalso not map_get(immune, D) end,
Chase = fun(B, Near, _Seen) ->
                case lists:search(Target, Near) of
                    {value, N} -> boids_steer:pursue(B, map_get(pos, N), map_get(vel, N), 1.0);
                    false -> {0.0, 0.0}
                end
        end,
Escape = fun(B, Near, _Seen) ->
                 case lists:search(fun(N) -> map_get(dist, N) > 16 orelse Danger(N) end, Near) of
                     {value, N} when map_get(dist, N) =< 16 -> boids_steer:evade(B, map_get(pos, N), map_get(vel, N), 1.0);
                     _ -> {0.0, 0.0}
                 end
         end,
Help = fun(B, Near, _Seen) ->
               Roles = [map_get(role, map_get(data, N)) || N <- Near, map_get(dist, N) =< 16],
               case lists:member(it, Roles) orelse lists:search(fun(N) -> map_get(role, map_get(data, N)) =:= frozen end, Near) of
                   {value, N} -> boids_steer:seek(B, map_get(pos, N));
                   _ -> {0.0, 0.0}
               end
       end,
%% You: your force is a rule of your own, a fun that reads the keys.
Legs = fun(#{vel := Vel, max_speed := Speed}, _Near, #{keys := Keys}) ->
               Axis = fun(Plus, Minus) -> (case lists:member(Plus, Keys) of true -> 1.0; false -> 0.0 end)
                                              - (case lists:member(Minus, Keys) of true -> 1.0; false -> 0.0 end) end,
               Want = boids_vec:scale(boids_vec:normalize({Axis(right, left), Axis(up, down)}), Speed),
               boids_vec:scale(boids_vec:sub(Want, Vel), 6.0)
       end,

%% The rules and the speed of a child for its role. In Classic, "it"
%% gets slower while it stays it: from 11 to 8 in 20 seconds.
Look = fun(frozen, _S) -> {[], 0.0};
          (_Role, #{person := true, running := Run}) ->
               {[{Legs, 1.0}, {avoid, 2.0, #{lookahead => 0.6}}], case Run of true -> 12.5; false -> 8.5 end};
          (it, #{mode := M, it_time := T}) ->
               Tired = case M of classic -> min(floor(T) / 20, 1.0); freeze -> 0.0 end,
               {[{contain, 2.0, #{bounds => Yard, margin => 5}}, {avoid, 3.0, #{lookahead => 1.0}}, {Chase, 2.5}, {wander, 0.4}],
                11.0 - 3.0 * Tired};
          (runner, #{mode := M}) ->
               {[{contain, 3.0, #{bounds => Yard, margin => 6}}, {avoid, 3.0, #{lookahead => 1.0}}, {Escape, 2.0},
                 {separation, 1.2, #{radius => 3}}] ++ [{Help, 0.8} || M =:= freeze] ++ [{wander, 0.6}, {cruise, 0.2, #{speed => 3.0}}],
                9.0}
       end,
Kind = fun(true, runner, _) -> you; (true, it, _) -> you_it; (true, frozen, _) -> you_frozen;
          (_, it, true) -> tired; (_, it, _) -> it; (_, frozen, _) -> frozen; (_, runner, _) -> runners
       end,

%% Decide: a tag goes from child to child in the data that the neighbors
%% see. "It" that touches a runner puts the id of the runner in its data
%% (tag) for 0.5 second, and in Classic it is then a runner that cannot
%% be tagged back for 3 seconds. The runner reads it and is it (or
%% frozen, in Freeze). In Freeze, a free runner that touches a frozen
%% child puts its id in free, and the frozen child is free again. (Small
%% funs cost less than a large fun in a fork: each call in a fun costs
%% more when the fun has more variables.)
Says = fun(Key, Close, Id) -> lists:any(fun(N) -> map_get(Key, map_get(data, N)) =:= Id end, Close) end,
Touched = fun(Test, Close) -> lists:search(fun(N) -> map_get(dist, N) =< Touch andalso Test(N) end, Close) end,
IsFrozen = fun(N) -> map_get(role, map_get(data, N)) =:= frozen end,
Turn = fun([], S, _Id) -> S;
          (Close, S, Id) ->
              case {map_get(role, S), map_get(mode, S)} of
                  {runner, M} ->
                      case map_get(immune, S) =< 0 andalso Says(tag, Close, Id) of
                          true when M =:= classic -> S#{role := it, immune := 0.0};
                          true -> S#{role := frozen};
                          false ->
                              case M =:= freeze andalso Touched(IsFrozen, Close) of
                                  {value, F} -> S#{free := {map_get(id, F), 0.5}};
                                  _ -> S
                              end
                      end;
                  {frozen, _} ->
                      case Says(free, Close, Id) of
                          true -> S#{role := runner, immune := 2.0};
                          false -> S
                      end;
                  {it, M} ->
                      case element(2, map_get(tag, S)) =< 0 andalso Touched(Target, Close) of
                          {value, R} when M =:= classic -> S#{role := runner, immune := 3.0, tag := {map_get(id, R), 0.5}};
                          {value, R} -> S#{tag := {map_get(id, R), 0.5}};
                          _ -> S
                      end
              end
       end,
%% You sprint when you hold A and an arrow. The times go down, and the
%% stamina goes down in a sprint and comes back after it.
Sprints = fun(S, Keys) ->
                  map_get(person, S) andalso map_get(role, S) =/= frozen andalso lists:member(a, Keys) andalso
                      lists:any(fun(K) -> lists:member(K, Keys) end, [left, right, up, down])
          end,
Clock = fun(S, Dt, Sprint) ->
                Stamina = case Sprint of
                              true -> max(map_get(stamina, S) - 30 * Dt, 0.0);
                              false -> min(map_get(stamina, S) + 12 * Dt, 100.0)
                          end,
                Less = fun({To, Left}) -> {To, Left - Dt} end,
                S#{immune := map_get(immune, S) - Dt, tag := Less(map_get(tag, S)), free := Less(map_get(free, S)),
                   stamina := Stamina, running := Sprint andalso Stamina > 0,
                   it_time := case map_get(role, S) of it -> map_get(it_time, S) + Dt; _ -> 0.0 end}
        end,
%% A change of the role, of the speed of "it" (each second) or of a
%% sprint changes the rules.
Rules = fun(B, S) ->
                Look1 = {map_get(role, S), floor(map_get(it_time, S)), map_get(running, S)},
                case map_get(look, S) of
                    Look1 -> B#{state := S};
                    _ ->
                        {R, Speed} = Look(map_get(role, S), S),
                        boids_boid:update(B#{state := S#{look := Look1}}, #{rules => R, max_speed => Speed})
                end
        end,
%% The data that the page and the other children see.
Shown = fun({To, Left}) when Left > 0 -> To; (_) -> none end,
Data = fun(D, S) ->
               Role = map_get(role, S),
               Tired = not map_get(person, S) andalso Role =:= it andalso map_get(mode, S) =:= classic andalso map_get(it_time, S) > 10,
               D#{kind := Kind(map_get(person, S), Role, Tired), role := Role, immune := map_get(immune, S) > 0, tired := Tired,
                  tag := Shown(map_get(tag, S)), free := Shown(map_get(free, S)), stamina := round(map_get(stamina, S))}
       end,
%% The role is in the data: a step of the game can change it.
Child = fun(Seen, B) ->
                S0 = (map_get(state, B))#{role => map_get(role, map_get(data, B))},
                Close = lists:takewhile(fun(N) -> map_get(dist, N) =< 5.0 end, map_get(neighbors, Seen)),
                S1 = Turn(Close, S0, map_get(id, B)),
                B1 = Rules(B, Clock(S1, map_get(dt, Seen), Sprints(S1, map_get(keys, Seen)))),
                B1#{data := Data(map_get(data, B), map_get(state, B1))}
        end,
Kid = fun(Name, Pos, Role, Person, M) ->
              S = #{mode => M, person => Person, immune => 0.0, it_time => 0.0, tag => {none, 0.0}, free => {none, 0.0},
                    stamina => 100.0, running => false, look => {Role, 0, false}},
              {R, Speed} = Look(Role, S),
              Child1 = #{group => children, pos => Pos, vel => boids_vec:scale(boids_vec:random_unit(2), 2.0), perception => 22,
                         max_force => case Person of true -> 70; false -> 30 end, max_speed => Speed, rules => R,
                         data => #{kind => Kind(Person, Role, false), role => Role, immune => false, tired => false, name => Name,
                                   tag => none, free => none, stamina => 100},
                         state => S, decide => Child},
              %% You stay in the yard.
              case Person of
                  true -> Child1#{act => fun(Boid = #{pos := {X, Y}}) -> Boid#{pos := {min(max(X, 1.0), 159.0), min(max(Y, 1.0), 89.0)}} end};
                  false -> Child1
              end
      end,

%% A round: the children at random places in the yard, away from the
%% trees and from you, and "it" (three of them in Freeze).
Place = fun P() ->
                Pos = {12 + rand:uniform() * 136, 10 + rand:uniform() * 70},
                case boids_vec:dist(Pos, {80.0, 45.0}) < 14 orelse lists:any(fun({X, Y, R}) -> boids_vec:dist(Pos, {X, Y}) < R + 4 end, Trees) of
                    true -> P();
                    false -> Pos
                end
        end,
Kids = fun(M) ->
               Its = lists:sublist([N || {_, N} <- lists:sort([{rand:uniform(), N} || N <- Names])], case M of classic -> 1; freeze -> 3 end),
               [Kid(<<"You">>, {80.0, 45.0}, runner, true, M) |
                [Kid(N, Place(), case lists:member(N, Its) of true -> it; false -> runner end, false, M) || N <- Names]]
       end,
Round = fun(M, T) ->
                #{mode => M, phase => playing, start => T, duration => maps:get(M, Rounds), left => maps:get(M, Rounds),
                  tags => 0, rescues => 0, free => 0.0, last => <<>>, roles => #{}, no_it => 0.0, text => <<>>, pressed => false}
        end,
Text = fun(N, Unit) -> <<(integer_to_binary(N))/binary, Unit/binary>> end,
Crowns = [{X, Y, leaf, R} || {X, Y, R} <- Trees],

%% The steps of the game, at each tick.
%% See: the children, and the role of each child by its name.
NameRole = fun(K) -> D = map_get(data, K), {map_get(name, D), map_get(role, D)} end,
See = fun(#{world := W}, G) ->
              Kids0 = boids:snapshot(W),
              G#{kids => Kids0, now => maps:from_list(lists:map(NameRole, Kids0))}
      end,
%% Tags: a child that is it (or frozen) now, and a runner before, was
%% tagged; a frozen child that is a runner now was freed. The game reads
%% who did it in the data of the children, and counts your tags and your
%% rescues.
Tags = fun(_Tick, G) when map_get(now, G) =:= map_get(roles, G) -> G;
          (_Tick, G = #{kids := Kids0, now := Now, roles := Roles, tags := Tags0, rescues := Rescues0, last := Last0, mode := M}) ->
               Who = fun(Key, Name) ->
                             [Id] = [I || #{id := I, data := #{name := N}} <- Kids0, N =:= Name],
                             case [By || #{data := #{name := By} = D} <- Kids0, maps:get(Key, D) =:= Id] of [By | _] -> By; [] -> none end
                     end,
               Events = [case Old of runner -> {tag, Who(tag, N), N}; frozen -> {free, Who(free, N), N} end
                         || {N, New} <- maps:to_list(Now), Old <- [maps:get(N, Roles, New)], Old =/= New, Old =/= it],
               Done = [E || E = {_, By, _} <- Events, By =/= none],
               G#{roles := Now,
                  tags := Tags0 + length([1 || {tag, <<"You">>, _} <- Done]),
                  rescues := Rescues0 + length([1 || {free, <<"You">>, _} <- Done]),
                  last := case Done of
                              [] -> Last0;
                              [{tag, By, To} | _] when M =:= classic -> <<By/binary, " tagged ", To/binary, ".">>;
                              [{tag, By, To} | _] -> <<By/binary, " froze ", To/binary, ".">>;
                              [{free, By, To} | _] -> <<By/binary, " freed ", To/binary, ".">>
                          end}
       end,
%% Score: your time as a free child. In Classic, when no child is it for
%% one second (a tag that found no runner), a child becomes it.
Score = fun(#{world := W, dt := Dt}, G = #{phase := playing, kids := Kids0, now := Now, free := Free, no_it := NoIt, mode := M}) ->
                NoIt1 = case M =:= classic andalso not lists:member(it, maps:values(Now)) of true -> NoIt + Dt; false -> 0.0 end,
                case NoIt1 >= 1.0 of
                    true ->
                        Others = [K || K = #{data := #{name := N}} <- Kids0, N =/= <<"You">>],
                        #{id := Id, data := D} = lists:nth(rand:uniform(length(Others)), Others),
                        boids:update(W, Id, #{data => D#{role := it}});
                    false -> ok
                end,
                G#{free := Free + case maps:get(<<"You">>, Now) of runner -> Dt; _ -> 0.0 end,
                   no_it := case NoIt1 >= 1.0 of true -> 0.0; false -> NoIt1 end};
           (_Tick, G) -> G
        end,
%% The bell, and the end: in Classic, you win when you are not it at the
%% bell. In Freeze, "it" wins when all the children are frozen, and the
%% runners win at the bell.
Bell = fun(#{world := W, time := T}, G = #{phase := playing, now := Now, mode := M, start := T0, duration := Duration}) ->
               Roles = maps:values(Now),
               Frozen = length([1 || frozen <- Roles]),
               Its = length([1 || it <- Roles]),
               Left = max(0, Duration - floor(T - T0)),
               Text1 = if M =:= freeze, Frozen > 0, Frozen + Its =:= length(Roles) -> <<"It froze all the children.">>;
                          Left > 0 -> none;
                          M =:= freeze -> <<"The bell rang before it froze all the children. The runners win.">>;
                          true -> case maps:get(<<"You">>, Now) of
                                      it -> <<"The bell rang, and you are it. You lose.">>;
                                      _ -> <<"The bell rang, and you are not it. You win!">>
                                  end
                       end,
               case Text1 of
                   none -> G#{left := Left};
                   _ -> boids:set_time_scale(W, 0.0), G#{left := Left, phase := over, text := Text1}
               end;
          (_Tick, G) -> G
       end,
%% The readings, and the marks for the page: the crowns of the trees, and
%% a ring under you and under "it".
Ring = fun(K) ->
               {X, Y} = map_get(pos, K),
               case NameRole(K) of
                   {<<"You">>, _} -> [{X, Y, gold, 3.0}];
                   {_, it} -> [{X, Y, warm, 3.0}];
                   _ -> []
               end
       end,
Message = fun(over, _You, G) -> <<(maps:get(text, G))/binary, " Press B for a round of the other mode.">>;
             (_, it, G) -> <<"You are it! Touch another child. ", (maps:get(last, G))/binary>>;
             (_, frozen, G) -> <<"You are frozen: a free child can free you. ", (maps:get(last, G))/binary>>;
             (_, runner, G) -> <<"Run from it. ", (maps:get(last, G))/binary>>
          end,
Readings = fun(G, Now) ->
                   Its = [N || {N, it} <- maps:to_list(Now)],
                   [{<<"Mode">>, case maps:get(mode, G) of classic -> <<"Classic">>; freeze -> <<"Freeze">> end},
                    {<<"It now">>, case Its of [] -> <<"nobody">>; _ -> iolist_to_binary(lists:join(<<" and ">>, Its)) end},
                    {<<"Bell in">>, Text(maps:get(left, G), <<" s">>)},
                    {<<"Your time free">>, Text(floor(maps:get(free, G)), <<" s">>)},
                    {<<"Your score">>, case maps:get(mode, G) of
                                           classic -> Text(maps:get(tags, G), <<" tags">>);
                                           freeze -> Text(maps:get(rescues, G), <<" rescues">>)
                                       end},
                    {<<"Frozen">>, length([1 || frozen <- maps:values(Now)])}]
           end,
Show = fun(_Tick, G) ->
               Now = map_get(now, G),
               maps:without([kids, now], G#{message => Message(map_get(phase, G), maps:get(<<"You">>, Now), G),
                                            marks => Crowns ++ lists:flatmap(Ring, map_get(kids, G)),
                                            readings => Readings(G, Now)})
       end,
%% B: a new round in the other mode.
Again = fun(#{world := W, keys := Keys, time := T}, G = #{mode := M, pressed := Pressed}) ->
                Down = lists:member(b, Keys),
                case Down andalso not Pressed of
                    true ->
                        M1 = case M of classic -> freeze; freeze -> classic end,
                        [boids:remove(W, Id) || #{id := Id} <- boids:snapshot(W)],
                        [{ok, _} = boids:add(W, K) || K <- Kids(M1)],
                        boids:set_time_scale(W, 1.0),
                        (Round(M1, T))#{pressed := true};
                    false -> G#{pressed := Down}
                end
        end,

#{box => {160, 90},
  ground => sand,
  obstacles => Trees,
  kinds => [#{name => runners, shape => child, color => cool, size => 2.4},
            #{name => it, shape => child, color => warm, size => 2.6},
            #{name => tired, shape => child, color => plum, size => 2.6},
            #{name => frozen, shape => child, color => rock, size => 2.4},
            #{name => you, shape => child, color => gold, size => 2.8},
            #{name => you_it, shape => child, color => warm, size => 2.8},
            #{name => you_frozen, shape => child, color => rock, size => 2.8}],
  boids => Kids(Mode),
  keys => #{a => <<"Sprint">>, b => <<"Other mode">>},
  game => Round(Mode, 0.0),
  step => [See, Tags, Score, Bell, Show, Again]}.
