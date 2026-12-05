%% Firefly Field, a fork. It is night, and groups of fireflies fly over
%% the field. Each firefly has a clock, and it flashes at the end of its
%% clock. A firefly that sees a neighbor flash moves its own clock a
%% little forward: so the fireflies that see each other come to flash
%% together. Move the lantern with the arrows, or point at the field: the
%% fireflies in its light follow it. Hold A to move it fast and leave
%% them. Make all the fireflies flash together, three times in a row,
%% before the dawn. Change a rule or a weight, then press Run.

%% The levels. A group is {{X, Y}, Count, Factor}: the fireflies start
%% near the point, and their clock is Factor times 2 seconds. A group
%% with a factor of 1.25 or more has slow clocks.
Levels = [#{title => <<"Two groups">>, dawn => 90, windy => false, groups => [{{42, 46}, 6, 1.0}, {{118, 44}, 6, 1.18}]},
          #{title => <<"Three groups">>, dawn => 110, windy => false, groups => [{{30, 24}, 6, 1.0}, {{82, 70}, 6, 1.16}, {{132, 26}, 6, 0.88}]},
          #{title => <<"Wind">>, dawn => 110, windy => true, groups => [{{34, 66}, 6, 1.0}, {{86, 22}, 6, 0.86}, {{130, 64}, 6, 1.14}]},
          #{title => <<"Slow clocks">>, dawn => 120, windy => false, groups => [{{30, 46}, 6, 1.0}, {{80, 18}, 5, 1.3}, {{130, 60}, 6, 0.9}]},
          #{title => <<"Far apart">>, dawn => 150, windy => true,
            groups => [{{22, 18}, 5, 1.0}, {{138, 18}, 5, 1.15}, {{22, 74}, 5, 0.88}, {{138, 74}, 5, 1.28}]}],
Radius = 24.0,
Now = fun() -> erlang:monotonic_time(millisecond) end,

%% The clock of a firefly, from 0 to 1, after Dt seconds. Each flash of
%% a neighbor multiplies it by 1.1 (5 flashes at most), but just after
%% its own flash (0.2). At 1 the firefly flashes, and its clock starts
%% again: {Clock, Flashed}.
Clock = fun(C0, Dt, Period, Flashes) ->
                C = C0 + Dt / Period,
                Nudged = C * (1 + 0.1 * min(Flashes, 5)),
                if C >= 1.0 -> {C - 1.0, true};
                   C > 0.2, Nudged >= 1.0 -> {0.0, true};
                   C > 0.2 -> {Nudged, false};
                   true -> {C, false}
                end
        end,
%% The new flashes of the neighbors: a flash that the firefly did not see
%% before, or a recent flash (500 ms) of a firefly that it did not know.
%% (In a fork, map_get costs less than a map pattern: the funs that run
%% for each neighbor use it.)
NewFlashes = fun(Near, Known, T) ->
                     Flashes = [{map_get(id, N), F} || N <- Near, map_get(group, N) =:= fireflies,
                                                      F <- [map_get(flash, map_get(data, N))], is_integer(F)],
                     New = [Id || {Id, F} <- Flashes, case maps:get(Id, Known, none) of F -> false; none -> T - F =< 500; _ -> true end],
                     {length(New), maps:from_list(Flashes)}
             end,

%% The rules that are funs. Home: back to the place where the lantern
%% left the firefly. Lantern: to the lantern, in its light. Wind: in the
%% direction of the wind (the steer flow of the library).
Home = fun(B, _Near, _Seen) ->
               H = map_get(home, map_get(state, B)),
               case boids_vec:dist(map_get(pos, B), H) > 3 of true -> boids_steer:arrive(B, H, 10); false -> {0.0, 0.0} end
       end,
Lantern = fun(B, _Near, Seen) ->
                  L = map_get(lantern, map_get(game, Seen)),
                  case boids_vec:dist(map_get(pos, B), L) =< Radius of true -> boids_steer:arrive(B, L, 8); false -> {0.0, 0.0} end
          end,
Wind = fun(B, _Near, Seen) -> boids_steer:flow(B, map_get(wind, map_get(game, Seen))) end,

%% Decide: the new flashes move the clock forward, and the firefly
%% flashes at the end of its clock. Its data has the time of its flash
%% (the signal for its neighbors) and its light for the page. In the
%% light of the lantern, its home goes with it.
%% The light for the page: 10 at the flash, and 0 after 0.7 second.
Light = fun(Flash, T) when is_integer(Flash) -> round(10 * max(0.0, 1.0 - (T - Flash) / 700));
             (_, _) -> 0
          end,
Firefly = fun(Seen, B) ->
                  S = map_get(state, B),
                  T = Now(),
                  {Count, Known1} = NewFlashes(map_get(neighbors, Seen), map_get(known, S), T),
                  {C1, Flashed} = Clock(map_get(clock, S), (T - map_get(time, S)) / 1000, map_get(period, S), Count),
                  Flash = case Flashed of true -> T; false -> map_get(flash, map_get(data, B)) end,
                  Pos = map_get(pos, B),
                  Home1 = case boids_vec:dist(Pos, map_get(lantern, map_get(game, Seen))) =< Radius of true -> Pos; false -> map_get(home, S) end,
                  B#{data := (map_get(data, B))#{flash := Flash, size := Light(Flash, T)},
                     state := S#{clock := C1, known := Known1, time := T, home := Home1}}
          end,
Fireflies = fun(#{groups := Groups, windy := Windy}) ->
                    [begin
                         Pos = {CX + rand:uniform() * 8 - 4, CY + rand:uniform() * 8 - 4},
                         Kind = case F >= 1.25 of true -> slow; false -> fireflies end,
                         #{kind => Kind, group => fireflies, pos => Pos, vel => boids_vec:scale(boids_vec:random_unit(2), 1.0 + rand:uniform()),
                           perception => 12, max_speed => 6.0, min_speed => 0.6,
                           rules => [{separation, 1.6, #{radius => 2.6}}, {cohesion, 0.7}, {alignment, 0.3}, {wander, 0.7, #{jitter => 1.5}},
                                     {contain, 2.5, #{margin => 8}}, {Home, 0.6}, {Lantern, 1.6}] ++ [{Wind, 0.6} || Windy],
                           data => #{kind => Kind, flash => none, size => 0},
                           state => #{clock => rand:uniform(), period => 2.0 * F * (0.97 + rand:uniform() * 0.06), known => #{}, time => Now(), home => Pos},
                           decide => Firefly}
                     end || {{CX, CY}, Count, F} <- Groups, _ <- lists:seq(1, Count)]
            end,

%% A level: the lantern starts at the point of a grid that is the
%% farthest from the groups.
Away = fun(Points) ->
               element(2, lists:max([{lists:min([boids_vec:dist(S, P) || P <- Points]), S}
                                     || X <- lists:seq(10, 150, 10), Y <- lists:seq(10, 80, 10), S <- [{X * 1.0, Y * 1.0}]]))
       end,
Start = fun(Number, T) ->
                L = #{groups := Groups} = lists:nth(Number, Levels),
                L#{level => Number, phase => night, start => T, time => 0, lantern => Away([P || {P, _, _} <- Groups]), target => none,
                   pointer => undefined, wind => {0.0, 0.0}, total => lists:sum([N || {_, N, _} <- Groups]), burst => none,
                   last => 0, best => 0, streak => 0, known => #{}, count => length(Groups), second => 0}
        end,

%% The steps of the game, at each tick.
%% Move: the lantern goes with the arrows, or to a new point of the
%% pointer. An arrow stops a move to a point. A makes it fast.
Move = fun(#{keys := Keys, pointer := Pointer, dt := Dt}, G = #{lantern := L, target := Target0, pointer := Last}) ->
               Axis = fun(Plus, Minus) -> (case lists:member(Plus, Keys) of true -> 1.0; false -> 0.0 end)
                                              - (case lists:member(Minus, Keys) of true -> 1.0; false -> 0.0 end) end,
               Dir = {Axis(right, left), Axis(up, down)},
               Speed = case lists:member(a, Keys) of true -> 13.0; false -> 5.0 end,
               Target = if Dir =/= {0.0, 0.0} -> none;
                           Pointer =/= Last, Pointer =/= undefined -> Pointer;
                           true -> Target0
                        end,
               {L1, Target1} = case {Dir, Target} of
                                   {{0.0, 0.0}, none} -> {L, none};
                                   {{0.0, 0.0}, _} ->
                                       To = boids_vec:sub(Target, L),
                                       case boids_vec:norm(To) =< Speed * Dt of
                                           true -> {Target, none};
                                           false -> {boids_vec:add(L, boids_vec:scale(boids_vec:normalize(To), Speed * Dt)), Target}
                                       end;
                                   _ -> {boids_vec:add(L, boids_vec:scale(boids_vec:normalize(Dir), Speed * Dt)), none}
                               end,
               {X, Y} = L1,
               G#{lantern := {min(max(X, 2.0), 158.0), min(max(Y, 2.0), 88.0)}, target := Target1, pointer := Pointer}
       end,
%% Blow: on a level with wind, the wind turns slowly, one turn in 40 s.
Blow = fun(#{time := T}, G = #{windy := true, start := T0}) ->
               A = (T - T0) / 40 * 2 * math:pi(),
               G#{wind := {math:cos(A), math:sin(A)}};
          (_Tick, G) -> G
       end,
%% Flashes: the flashes that come one after the other, each 150 ms or
%% less after the last one (600 ms at most in all), are one flash of the
%% field. When all the fireflies flash in one flash of the field, three
%% times in a row, the level is done.
Same = fun(First, Last, T) -> T =< Last + 150 andalso T =< First + 600 end,
Close = fun(G = #{burst := {_, _, Ids}, total := Total, streak := Streak, best := Best, phase := Phase}) ->
                Size = map_size(Ids),
                Streak1 = case Size >= Total andalso Total > 0 of true -> Streak + 1; false -> 0 end,
                Done = Phase =:= night andalso Streak1 >= 3,
                G#{burst := none, last := Size, best := max(Best, Size), streak := Streak1,
                   phase := case Done of true -> done; false -> Phase end}
        end,
Flashes = fun(#{world := W, dt := Dt}, G0 = #{known := Known}) ->
                  T = Now(),
                  Rows = boids:snapshot(W),
                  Pairs = [{map_get(id, R), F} || R <- Rows, F <- [map_get(flash, map_get(data, R))], is_integer(F)],
                  New = lists:sort([{F, Id} || {Id, F} <- Pairs, maps:get(Id, Known, none) =/= F]),
                  G1 = lists:foldl(fun({F, Id}, G = #{burst := {First, Last, Ids}}) ->
                                           case Same(First, Last, F) of
                                               true -> G#{burst := {First, F, Ids#{Id => true}}};
                                               false -> (Close(G))#{burst := {F, F, #{Id => true}}}
                                           end;
                                      ({F, Id}, G) -> G#{burst := {F, F, #{Id => true}}}
                                   end,
                                   G0#{known := maps:from_list(Pairs), total := length(Rows)}, New),
                  case maps:get(burst, G1) of
                      {First, Last, _} -> case Same(First, Last, T - round(Dt * 1000)) of true -> G1; false -> Close(G1) end;
                      none -> G1
                  end
          end,
%% Each second: the groups of fireflies that see each other (flocks).
Groups = fun(#{world := W, time := T}, G = #{second := S}) when floor(T) =/= S ->
                 G#{second := floor(T), count := length(boids:flocks(W, 12))};
            (_Tick, G) -> G
         end,
%% The end: the dawn, the readings, the lantern and its light.
End = fun(#{time := T}, G = #{level := N, title := Title, phase := Phase0, start := T0, dawn := Dawn, lantern := {X, Y}}) ->
              #{last := Last, best := Best, total := Total, count := Count, streak := Streak, time := Time} = G,
              Left = max(0, Dawn - floor(T - T0)),
              Phase = case Phase0 =:= night andalso Left =< 0 of true -> dawn; false -> Phase0 end,
              Num = fun(I) -> integer_to_binary(I) end,
              Of = fun(I, J) -> <<(Num(I))/binary, " of ", (Num(J))/binary>> end,
              G#{phase := Phase,
                 time := case Phase of night -> floor(T - T0); _ -> Time end,
                 message => case Phase of
                                night -> <<"Level ", (Of(N, length(Levels)))/binary, ": ", Title/binary, ". The field has ", (Num(Count))/binary,
                                           " groups. Flashes of all, in a row: ", (Of(Streak, 3))/binary, ".">>;
                                done -> <<"All ", (Num(Total))/binary, " fireflies flashed together, three times in a row, in ", (Num(Time))/binary,
                                          " seconds. Press B for the next level.">>;
                                dawn -> <<"The dawn came. The best flash had ", (Of(Best, Total))/binary, " fireflies. Press B to try again.">>
                            end,
                 zones => [{X - Radius, Y - Radius, X + Radius, Y + Radius, gold}],
                 marks => [{X, Y, gold, 1.4}, {X, Y, wool, 0.6}],
                 readings => [{<<"Level">>, N}, {<<"Groups">>, Count}, {<<"Last flash">>, Of(Last, Total)},
                              {<<"Best">>, Of(Best, Total)}, {<<"Dawn in">>, <<(Num(Left))/binary, " s">>}]}
      end,
%% Next: B after the level is done starts the next level; after the
%% dawn, the same level again.
Next = fun(#{world := W, keys := Keys, time := T}, G = #{phase := Phase, level := N}) when Phase =/= night ->
               case lists:member(b, Keys) of
                   false -> G;
                   true ->
                       [boids:remove(W, Id) || #{id := Id} <- boids:snapshot(W)],
                       G1 = Start(case Phase of done -> N rem length(Levels) + 1; dawn -> N end, T),
                       [{ok, _} = boids:add(W, B) || B <- Fireflies(G1)],
                       G1
               end;
          (_Tick, G) -> G
       end,

First = Start(1, 0.0),
#{box => {160, 90},
  ground => night,
  kinds => [#{name => fireflies, shape => firefly, color => ink, size => 1.4},
            #{name => slow, shape => firefly, color => plum, size => 1.4}],
  boids => Fireflies(First),
  keys => #{a => <<"Fast">>, b => <<"Next level">>},
  game => First,
  step => [Move, Blow, Flashes, Groups, End, Next]}.
