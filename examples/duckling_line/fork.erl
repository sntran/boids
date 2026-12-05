%% Duckling Line, a fork. You are a mother duck on a pond. A lost
%% duckling that sees you, or a duckling of your line, joins the end of
%% the line. Lead the line to the nest. Swim with the arrows, and hold A
%% to hurry: you are fast, but the ducklings cannot follow. Change a rule
%% or a weight, then press Run.

%% The ponds. A rock and a bed of reeds are {X, Y, Radius}: obstacles of
%% the world. The nest is {X0, Y0, X1, Y1}. A try in Par seconds or less
%% gets a star.
Ponds = [#{name => <<"Quiet corner">>, ducklings => 5, pikes => 0, mother => {12.0, 45.0}, nest => {138, 32, 156, 58},
           rocks => [{62, 62, 5}, {96, 24, 6}], reeds => [{40, 20, 6}, {112, 70, 7}], par => 60},
         #{name => <<"Reed maze">>, ducklings => 7, pikes => 1, mother => {12.0, 20.0}, nest => {138, 62, 156, 86},
           rocks => [{54, 40, 6}, {88, 66, 5}, {118, 30, 5}], reeds => [{36, 66, 7}, {72, 18, 7}, {100, 46, 6}, {130, 50, 5}], par => 80},
         #{name => <<"Pike water">>, ducklings => 9, pikes => 2, mother => {80.0, 8.0}, nest => {70, 72, 90, 88},
           rocks => [{40, 30, 6}, {120, 30, 6}, {80, 46, 5}], reeds => [{24, 62, 7}, {136, 62, 7}, {60, 70, 5}, {100, 70, 5}], par => 100},
         #{name => <<"Long way home">>, ducklings => 11, pikes => 3, mother => {148.0, 45.0}, nest => {4, 34, 22, 56},
           rocks => [{120, 20, 6}, {112, 68, 6}, {72, 45, 7}, {38, 22, 5}, {38, 70, 5}],
           reeds => [{92, 30, 6}, {92, 62, 6}, {56, 12, 6}, {56, 80, 6}], par => 120}],
Pond = {{2, 2}, {158, 88}},
Inside = fun({X, Y}, {X0, Y0, X1, Y1}) -> X >= X0 andalso X =< X1 andalso Y >= Y0 andalso Y =< Y1 end,

%% The mother: her force is a rule of her own, a fun that reads the keys.
%% With no key, she stops.
Paddle = fun(#{vel := Vel}, _Near, #{keys := Keys}) ->
                 Axis = fun(Plus, Minus) -> (case lists:member(Plus, Keys) of true -> 1.0; false -> 0.0 end)
                                                - (case lists:member(Minus, Keys) of true -> 1.0; false -> 0.0 end) end,
                 Speed = case lists:member(a, Keys) of true -> 12.0; false -> 6.0 end,
                 Want = boids_vec:scale(boids_vec:normalize({Axis(right, left), Axis(up, down)}), Speed),
                 boids_vec:scale(boids_vec:sub(Want, Vel), 4.0)
         end,
Mother = fun(Pos) ->
                 #{kind => mother, id => mother, group => mother, pos => Pos, perception => 8, max_speed => 12.0,
                   max_force => 60, rules => [{avoid, 2.0, #{lookahead => 0.6}}, {Paddle, 1.0}],
                   act => fun(B = #{pos := {X, Y}}) -> B#{pos := {min(max(X, 1.0), 159.0), min(max(Y, 1.0), 89.0)}} end}
         end,

%% The rules of a duckling for its look: lost, in a line, or safe in the
%% nest. A pike near it scares it: it flees fast.
Rules = fun({safe, _}, {X0, Y0, X1, Y1}) ->
                {[{contain, 3.0, #{bounds => {{X0, Y0}, {X1, Y1}}, margin => 1.5}}, {separation, 1.2, #{radius => 2}}, {wander, 0.4}], 1.5};
           ({lost, Scared}, _Nest) ->
                {[{avoid, 3.0, #{lookahead => 1.0}},
                  {contain, 2.0, #{bounds => Pond, margin => 5}},
                  {flee, case Scared of true -> 4.0; false -> 0.0 end, #{target => {group, pikes}, radius => 12}},
                  {separation, 1.2, #{radius => 2}},
                  {wander, 0.6}], case Scared of true -> 9; false -> 2.5 end};
           ({line, Scared}, _Nest) ->
                {[{avoid, 3.0, #{lookahead => 0.8}},
                  {contain, 2.0, #{bounds => Pond, margin => 4}},
                  {flee, case Scared of true -> 4.0; false -> 0.0 end, #{target => {group, pikes}, radius => 12}},
                  {leader, 2.0, #{target => {related, follows}, distance => 2.8, slow_radius => 5}},
                  {separation, 1.0, #{radius => 2.0}}], case Scared of true -> 10; false -> 8 end}
        end,

%% A duckling is in the line of the mother when its chain of leaders
%% comes to the mother, or to a duckling that is safe in the nest. It
%% reads the world with the funs lookup and related of Seen.
InLine = fun Up(_Id, _Lookup, _Related, 0) -> false;
             Up(none, _Lookup, _Related, _N) -> false;
             Up(mother, _Lookup, _Related, _N) -> true;
             Up(Id, Lookup, Related, N) ->
                 case Lookup(Id) of
                     {ok, #{data := #{safe := true}}} -> true;
                     {ok, _} -> case Related(Id, follows) of [Next | _] -> Up(Next, Lookup, Related, N - 1); [] -> false end;
                     error -> false
                 end
         end,

%% Decide: the look of a duckling, and what it asks the game (ask). With
%% no leader, it asks to join when it sees the mother, or a duckling of
%% her line, near it. A duckling too far from its leader for 2 seconds
%% asks to leave it. A duckling that comes into the nest in a line is
%% safe, and leaves its leader: the ducklings behind it follow it in.
Duckling = fun(_Seen, Boid = #{state := #{look := {safe, _}}}) -> Boid;
              (#{neighbors := Near, lookup := Lookup, related := Related, dt := Dt, game := #{nest := Nest}},
               Boid = #{id := Id, pos := Pos, state := State = #{look := Look, far := Far, scared := Scared0}}) ->
                   Leader = case Related(Id, follows) of [L | _] -> L; [] -> none end,
                   Pike = lists:any(fun(#{group := pikes, dist := D}) -> D =< 9.0; (_) -> false end, Near),
                   Scared = case Pike of true -> 1.5; false -> max(0.0, Scared0 - Dt) end,
                   Line = InLine(Leader, Lookup, Related, 30),
                   Far1 = case Leader =/= none andalso Lookup(Leader) of
                              {ok, #{pos := At}} -> case boids_vec:dist(Pos, At) > 12.0 of true -> Far + Dt; false -> 0.0 end;
                              _ -> 0.0
                          end,
                   Sees = lists:any(fun(#{group := mother, dist := D}) -> D =< 4.5;
                                       (#{dist := D, data := #{line := true, safe := false}}) -> D =< 4.5;
                                       (_) -> false
                                    end, Near),
                   {Look1, Data} =
                       case {Leader, Inside(Pos, Nest)} of
                           {none, _} ->
                               {{lost, Scared > 0}, #{kind => lost, line => false, safe => false,
                                                      ask => case Sees of true -> join; false -> none end}};
                           {_, true} ->
                               {{safe, false}, #{kind => safe, line => false, safe => true, ask => leave}};
                           {_, false} ->
                               {{line, Scared > 0}, #{kind => case Line of true -> line; false -> lost end, line => Line, safe => false,
                                                      ask => case Far1 >= 2.0 of true -> leave; false -> none end}}
                       end,
                   Boid1 = case Look1 of
                               Look -> Boid;
                               _ -> {R, Speed} = Rules(Look1, Nest), boids_boid:update(Boid, #{rules => R, max_speed => Speed})
                           end,
                   Boid1#{data := Data, state := State#{look := Look1, far := Far1, scared := Scared}}
           end,
Ducklings = fun(Places, Nest) ->
                    {R, Speed} = Rules({lost, false}, Nest),
                    [#{kind => lost, id => {duckling, N}, group => ducklings, pos => P, vel => boids_vec:random_unit(2), perception => 12,
                       max_speed => Speed, rules => R, data => #{kind => lost, line => false, safe => false, ask => none},
                       state => #{look => {lost, false}, far => 0.0, scared => 0.0}, decide => Duckling}
                     || {N, P} <- lists:enumerate(0, Places)]
            end,

%% A pike swims slowly under the water. It does not eat a duckling, but
%% it scares it.
Pike = fun(N, Pos) ->
               #{kind => pikes, id => {pike, N}, group => pikes, pos => Pos, vel => boids_vec:scale(boids_vec:random_unit(2), 2.0),
                 perception => 10, max_speed => 3.0, min_speed => 1.0,
                 rules => [{avoid, 3.0, #{lookahead => 1.5}}, {contain, 2.0, #{bounds => {{24, 8}, {136, 82}}, margin => 8}},
                           {separation, 1.0, #{radius => 12}}, {wander, 1.0}]}
       end,

%% A pond: random places on the water for the ducklings and the pikes,
%% not in an obstacle, not near the nest, and not near the mother.
Free = fun F(_P, 0, _Away, Acc) -> Acc;
           F(P = #{mother := M, nest := {X0, Y0, X1, Y1}, rocks := Rocks, reeds := Reeds}, Count, Away, Acc) ->
               Pos = {28 + rand:uniform() * 104, 8 + rand:uniform() * 74},
               Good = boids_vec:dist(Pos, M) > Away andalso not Inside(Pos, {X0 - 6, Y0 - 6, X1 + 6, Y1 + 6}) andalso
                   lists:all(fun({X, Y, R}) -> boids_vec:dist(Pos, {X, Y}) > R + 3 end, Rocks ++ Reeds),
               case Good of true -> F(P, Count - 1, Away, [Pos | Acc]); false -> F(P, Count, Away, Acc) end
       end,
Boids = fun(P = #{mother := M, nest := Nest, ducklings := D, pikes := K}) ->
                [Mother(M) | Ducklings(Free(P, D, 14, []), Nest)] ++ [Pike(N, Pos) || {N, Pos} <- lists:enumerate(0, Free(P, K, 30, []))]
        end,
Start = fun(Number, T) ->
                P = #{nest := Nest, rocks := Rocks, reeds := Reeds} = lists:nth(Number, Ponds),
                #{number => Number, pond => P, nest => Nest, total => maps:get(ducklings, P), safe => 0, line => 0,
                  breaks => 0, start => T, time => 0, phase => swimming, marks => [{X, Y, leaf, R} || {X, Y, R} <- Reeds],
                  obstacles => Rocks ++ Reeds}
        end,

%% The steps of the game, at each tick.
%% Look: the boids, for the other steps.
Look = fun(#{world := W}, G) -> G#{boids => boids:snapshot(W)} end,
%% Relate: the game does what the ducklings ask, one at a time, so two
%% ducklings never get the same place. A duckling joins the end of the
%% line of the mother: the last boid of the chain of followers.
Tail = fun T(_W, Id, 0) -> Id;
           T(W, Id, N) -> case boids:related_to(W, Id, follows) of [Next | _] -> T(W, Next, N - 1); [] -> Id end
       end,
Relate = fun(#{world := W}, G = #{boids := Boids, breaks := Breaks}) ->
                 Asks = [{Id, Ask, Line} || #{id := Id, data := #{ask := Ask, line := Line}} <- Boids, Ask =/= none],
                 G#{breaks := lists:foldl(
                                fun({Id, join, _}, N) ->
                                        boids:related(W, Id, follows) =:= [] andalso boids:relate(W, Id, follows, Tail(W, mother, 30)),
                                        N;
                                   ({Id, leave, Line}, N) ->
                                        case boids:related(W, Id, follows) of
                                            [] -> N;
                                            Leaders ->
                                                [boids:unrelate(W, Id, follows, L) || L <- Leaders],
                                                N + case Line of true -> 1; false -> 0 end
                                        end
                                end, Breaks, Asks)}
         end,
%% Count: the ducklings in the line, the safe ducklings, and the end of
%% the pond when all the ducklings are safe.
Count = fun(#{time := T}, G = #{boids := Boids, phase := Phase, start := Start0, total := Total}) ->
                Safe = length([B || B = #{data := #{safe := true}} <- Boids]),
                Line = length([B || B = #{data := #{line := true}} <- Boids]),
                Done = Phase =:= swimming andalso Safe >= Total,
                G#{safe := Safe, line := Line,
                   phase := case Done of true -> done; false -> Phase end,
                   time := case Phase of swimming -> floor(T - Start0); done -> maps:get(time, G) end}
        end,
%% The end of a pond: one star, a star for a try in Par seconds, and a
%% star for a line that did not break. The readings for the page.
End = fun(_Tick, G = #{number := N, pond := #{name := Name, par := Par}, nest := {X0, Y0, X1, Y1}, phase := Phase,
                       safe := Safe, line := Line, total := Total, breaks := Breaks, time := Time}) ->
              Lost = max(Total - Safe - Line, 0),
              Stars = 1 + case Time =< Par of true -> 1; false -> 0 end + case Breaks of 0 -> 1; _ -> 0 end,
              Message = case {Phase, Lost} of
                            {done, _} -> io_lib:format("All the ducklings are safe in ~b seconds: ~b of 3 stars. Press B for the next pond.", [Time, Stars]);
                            {_, 0} -> io_lib:format("Pond ~b of ~b, ~s. All the ducklings are with you. Lead the line to the nest.", [N, length(Ponds), Name]);
                            _ -> io_lib:format("Pond ~b of ~b, ~s. ~b lost: swim near them.", [N, length(Ponds), Name, Lost])
                        end,
              maps:remove(boids, G#{message => iolist_to_binary(Message),
                                    zones => [{X0, Y0, X1, Y1, gold, <<"Nest">>}],
                                    readings => [{<<"Pond">>, N}, {<<"In the line">>, Line}, {<<"Safe">>, iolist_to_binary(io_lib:format("~b of ~b", [Safe, Total]))}, {<<"Lost">>, Lost},
                                                 {<<"Breaks">>, Breaks}, {<<"Time">>, Time}]})
      end,
%% Next: B after the nest starts the next pond. The boids and the
%% obstacles go, and the boids and the obstacles of the pond come.
Next = fun(#{world := W, keys := Keys, time := T}, G = #{phase := done, number := N}) ->
               case lists:member(b, Keys) of
                   false -> G;
                   true ->
                       [boids:remove(W, Id) || #{id := Id} <- boids:snapshot(W)],
                       [boids:remove_obstacle(W, Id) || #{id := Id} <- boids:obstacles(W)],
                       G1 = #{pond := P, obstacles := Obstacles} = Start(N rem length(Ponds) + 1, T),
                       [boids:set_obstacle(W, {rock, K}, {X, Y}, R) || {K, {X, Y, R}} <- lists:enumerate(0, Obstacles)],
                       [{ok, _} = boids:add(W, B) || B <- Boids(P)],
                       maps:merge(G, G1)
               end;
          (_Tick, G) -> G
       end,

First = #{obstacles := Obstacles0, pond := Pond0} = Start(1, 0.0),
#{box => {160, 90},
  ground => water,
  obstacles => Obstacles0,
  kinds => [#{name => mother, shape => duck, color => fur, size => 2.6},
            #{name => lost, shape => duckling, color => wool, size => 1.5},
            #{name => line, shape => duckling, color => gold, size => 1.5},
            #{name => safe, shape => duckling, color => gold, size => 1.5},
            #{name => pikes, shape => shark, color => rock, size => 2.6}],
  boids => Boids(Pond0),
  keys => #{a => <<"Hurry">>, b => <<"Next pond">>},
  game => First,
  step => [Look, Relate, Count, End, Next]}.
