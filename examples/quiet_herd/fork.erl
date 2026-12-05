%% Quiet Herd, a fork. You are a fox: cross a field of grazing deer to
%% the far side. A deer that sees you too near becomes alert, then
%% afraid, and fear goes from deer to deer as a wave. When many deer are
%% afraid at one time, the alarm calls the guards. Move with the arrows,
%% and hold A to run: it is fast, but the deer see you from far away. At
%% the end, press B for the next field. Change a rule or a weight, then
%% press Run.

%% The fields. Each next field has more deer, less grass and more guards.
%% The limit is the number of afraid deer at one time that rings the alarm.
Fields = {#{deer => 22, limit => 6, guards => [{146, 45}, {80, 86}],
            grass => [{18, 30, 44, 62}, {52, 6, 80, 28}, {84, 58, 112, 84}, {112, 22, 138, 48}]},
          #{deer => 32, limit => 5, guards => [{146, 30}, {146, 60}, {80, 4}],
            grass => [{22, 34, 42, 58}, {70, 60, 92, 80}, {110, 16, 130, 36}]},
          #{deer => 38, limit => 5, guards => [{146, 33}, {146, 57}, {70, 4}, {100, 86}],
            grass => [{28, 46, 50, 68}, {94, 20, 116, 42}]}},
Goal = 152,
%% The neighbors (or the rows) of a kind. The deer and the game use it
%% often: a small fun with few variables runs fast in a fork.
OfKind = fun(Rows, Kind) -> [R || R <- Rows, map_get(kind, map_get(data, R)) =:= Kind] end,
InGrass = fun({X, Y}, Grass) ->
                  lists:any(fun({X0, Y0, X1, Y1}) -> X >= X0 andalso X =< X1 andalso Y >= Y0 andalso Y =< Y1 end, Grass)
          end,

%% The fox: its force is a rule of its own, a fun that reads the keys.
Legs = fun(#{vel := Vel}, _Near, #{keys := Keys}) ->
               Axis = fun(Plus, Minus) -> (case lists:member(Plus, Keys) of true -> 1.0; false -> 0.0 end)
                                              - (case lists:member(Minus, Keys) of true -> 1.0; false -> 0.0 end) end,
               Speed = case lists:member(a, Keys) of true -> 14.0; false -> 5.0 end,
               Want = boids_vec:scale(boids_vec:normalize({Axis(right, left), Axis(up, down)}), Speed),
               boids_vec:scale(boids_vec:sub(Want, Vel), 5.0)
       end,
%% Act: the fox stays in the field. Its data shows its speed, and if it
%% is in the grass (its state has the grass of the field).
FoxAct = fun(Boid = #{pos := {X, Y}, vel := Vel, state := Grass}) ->
                 Pos = {min(max(X, 1.0), 159.0), min(max(Y, 1.0), 89.0)},
                 Speed = boids_vec:norm(Vel),
                 Boid#{pos := Pos, data := #{kind => fox, speed => Speed, hidden => InGrass(Pos, Grass), running => Speed > 9.0}}
         end,
Fox = fun(Grass) ->
              #{kind => fox, id => fox, group => fox, pos => {6.0, 45.0}, vel => {0.0, 0.0}, perception => 6,
                max_speed => 14.0, max_force => 70, rules => [{Legs, 1.0}], state => Grass, act => FoxAct,
                data => #{kind => fox, speed => 0.0, hidden => InGrass({6.0, 45.0}, Grass), running => false}}
      end,

%% The deer. Its fear is calm, alert or afraid, and each fear has its own
%% rules and speed. Its state is {Fear, From, Hop, Timer, Watch, Rest}:
%% the place that the fear comes from, the number of deer between it and
%% the fox, and three clocks in seconds. Its data shows the fear to its
%% neighbors.
Meadow = {{28, 4}, {132, 86}},
Rules = fun(calm, _From) -> {[{contain, 3.0, #{bounds => Meadow, margin => 6}}, {separation, 1.4, #{radius => 3}},
                              {cohesion, 0.5}, {alignment, 0.3}, {wander, 0.8}], 1.6};
           (alert, _From) -> {[{contain, 3.0, #{bounds => Meadow, margin => 6}}, {separation, 1.4, #{radius => 3}}], 0.6};
           (afraid, From) -> {[{contain, 3.0, #{bounds => {{2, 2}, {158, 88}}, margin => 4}}, {flee, 3.0, #{target => From}},
                               {separation, 1.6, #{radius => 3}}, {alignment, 1.0}], 15.0}
        end,
%% The new state of a deer. A change of the fear, or of its place,
%% changes the rules.
Fear = fun(Boid, New = {F, From, Hop, _, _, _}) ->
               Data = #{kind => F, from => From, hop => Hop},
               case map_get(state, Boid) of
                   {F, From, _, _, _, _} -> Boid#{state := New, data := Data};
                   _ ->
                       {R, Speed} = Rules(F, From),
                       boids_boid:update(Boid, #{rules => R, max_speed => Speed, state => New, data => Data})
               end
       end,
%% The distance at which a deer notices the fox: small when the fox is in
%% the grass, and larger when the fox goes fast.
Alarm = fun(FoxData) ->
                case map_get(hidden, FoxData) of true -> 4.0; false -> 5.0 + 1.1 * map_get(speed, FoxData) end
        end,
%% Decide: the fear of a deer, from the fox and from its afraid neighbors.
%% An alert deer becomes afraid when the fox comes nearer, runs, or stays
%% near for 2 seconds. Fear goes 3 deer far from the fox at most. After
%% the fear, for 4 seconds only the fox can make a deer afraid again.
%% Each deer decides 20 times in a second: in a fork, map_get/2 costs
%% less than a pattern of a map.
Deer = fun(Seen, Boid) ->
               Afraid = OfKind(map_get(neighbors, Seen), afraid),
               {F, From, Hop, Timer0, Watch0, Rest0} = map_get(state, Boid),
               Dt = map_get(dt, Seen),
               {ok, FoxRow} = (map_get(lookup, Seen))(fox),
               FoxData = map_get(data, FoxRow),
               Dist = boids_vec:dist(map_get(pos, Boid), map_get(pos, FoxRow)),
               A = Alarm(FoxData),
               Sees = Dist =< A,
               Scary = map_get(running, FoxData) orelse Dist =< 0.6 * A,
               Watch = case Sees of true -> Watch0 + Dt; false -> 0.0 end,
               {Timer, Rest} = {max(0.0, Timer0 - Dt), max(0.0, Rest0 - Dt)},
               %% The afraid neighbors: {Hop, From, Distance}.
               Waves = [{map_get(hop, map_get(data, N)), map_get(from, map_get(data, N)), map_get(dist, N)} || N <- Afraid],
               Close = [{H, P} || {H, P, D} <- Waves, H < 3, D =< 10],
               Closest = [D || {H, _, D} <- Waves, H < 3, D =< 4],
               if
                   Sees andalso (Scary orelse Watch >= 2.0 orelse F =:= afraid) ->
                       Fear(Boid, {afraid, map_get(pos, FoxRow), 0, 3.5, Watch, Rest});
                   Sees ->
                       Fear(Boid, {case F of afraid -> afraid; _ -> alert end, From, Hop, 2.0, Watch, Rest});
                   Rest == 0, F =/= afraid, length(Close) >= 2 orelse Closest =/= [] ->
                       {Hops, Source} = lists:min(Close),
                       Fear(Boid, {afraid, Source, Hops + 1, 3.0, 0.0, Rest});
                   Afraid =/= [], F =:= calm, Rest == 0 ->
                       Fear(Boid, {alert, From, Hop, 1.5, 0.0, Rest});
                   F =/= calm, Timer == 0 ->
                       Fear(Boid, {calm, none, 0, 0.0, 0.0, case F of afraid -> 4.0; _ -> 0.0 end});
                   true ->
                       Boid#{state := {F, From, Hop, Timer, Watch, Rest}}
               end
       end,
{CalmRules, CalmSpeed} = Rules(calm, none),
Doe = fun() ->
              #{kind => calm, group => deer, pos => {32 + rand:uniform() * 96, 8 + rand:uniform() * 74},
                vel => boids_vec:scale(boids_vec:random_unit(2), 0.5), perception => 22, max_speed => CalmSpeed,
                rules => CalmRules, data => #{kind => calm, from => none, hop => 0},
                state => {calm, none, 0, 0.0, 0.0, 0.0}, decide => Deer}
      end,

%% The guards. A guard rests at its post, and sees only near it. When the
%% alarm rings, it goes to the place of the fear. It hunts the fox that
%% it sees, faster than the fox runs. After 8 seconds with no fox, it
%% goes back to its post. Its state is {Mode, Post, Timer, Heard}: Heard
%% is the time of the last alarm that it heard.
Duty = fun(rests, Post) -> {[{arrive, 1.0, #{target => Post}}], 6.0};
          (hunts, _) -> {[{pursue, 1.0, #{target => {group, fox}}}], 20.0};
          ({searches, Point}, _) -> {[{seek, 1.0, #{target => Point}}], 12.0}
       end,
Become = fun(Boid, New = {Mode, Post, _, _}) ->
                 case map_get(state, Boid) of
                     {Mode, _, _, _} -> Boid#{state := New};
                     _ ->
                         {R, Speed} = Duty(Mode, Post),
                         boids_boid:update(Boid, #{rules => R, max_speed => Speed, state => New})
                 end
         end,
%% Decide: the mode of a guard. The grass hides the fox. The game tells
%% the place and the time of the last alarm.
Lookout = fun(Seen, Boid) ->
                  {Mode, Post, Timer0, Heard} = map_get(state, Boid),
                  {Point, Rang} = map_get(alarm, map_get(game, Seen)),
                  {ok, FoxRow} = (map_get(lookup, Seen))(fox),
                  Sight = case {Mode, map_get(hidden, map_get(data, FoxRow))} of {_, true} -> 5; {rests, _} -> 6; _ -> 24 end,
                  Sees = boids_vec:dist(map_get(pos, Boid), map_get(pos, FoxRow)) =< Sight,
                  Timer = max(0.0, Timer0 - map_get(dt, Seen)),
                  if
                      Sees -> Become(Boid, {hunts, Post, 8.0, Rang});
                      Rang > Heard, Mode =/= hunts -> Become(Boid, {{searches, Point}, Post, 8.0, Rang});
                      Mode =/= rests, Timer == 0 -> Become(Boid, {rests, Post, 0.0, Heard});
                      true -> Boid#{state := {Mode, Post, Timer, Heard}}
                  end
          end,
Guard = fun(Post, T) ->
                {R, Speed} = Duty(rests, Post),
                #{kind => guards, group => guards, pos => Post, perception => 24, max_force => 90, max_speed => Speed,
                  rules => R, state => {rests, Post, 0.0, T}, decide => Lookout}
        end,

%% The deer and the guards of field N at the time T: the deer at random
%% places in the middle, and the guards at their posts.
Herd = fun(N, T) ->
               #{deer := Count, guards := Posts} = element(N, Fields),
               [Doe() || _ <- lists:seq(1, Count)] ++ [Guard(P, T) || P <- Posts]
       end,
%% The state of the game for a new try of field N at the time T, with the
%% zones of the field for the page.
NewTry = fun(N, T) ->
              #{limit := Limit, grass := Grass} = element(N, Fields),
              #{field => N, state => sneaking, start => T, time => 0.0, limit => Limit, afraid => 0, most => 0,
                alarm => {none, T}, ringing => false, alarms => 0, shown => none,
                zones => [{Goal, 0, 160, 90, warm, <<"Far side">>}
                          | [{X0, Y0, X1, Y1, leaf, <<"Tall grass">>} || {X0, Y0, X1, Y1} <- Grass]]}
      end,

%% The steps of the game, at each tick.
%% Count the afraid deer. At the limit, the alarm rings: each guard goes
%% to the middle of the places of the fear. While the fear stays at the
%% limit, the alarm rings again each second.
Count = fun(#{world := W, time := T}, G = #{state := sneaking, limit := Limit, alarm := {_, Rang}, ringing := Ringing,
                                            most := Most, alarms := Alarms}) ->
                From = [map_get(from, map_get(data, R)) || R <- OfKind(boids:snapshot(W), afraid)],
                N = length(From),
                Ring = N >= Limit andalso (not Ringing orelse T - Rang >= 1.0),
                Alarm1 = case Ring of
                             true -> {{lists:sum([X || {X, _} <- From]) / N, lists:sum([Y || {_, Y} <- From]) / N}, T};
                             false -> maps:get(alarm, G)
                         end,
                G#{afraid := N, most := max(Most, N), alarm := Alarm1, ringing := N >= Limit,
                   alarms := Alarms + case Ring andalso not Ringing of true -> 1; false -> 0 end};
           (_Tick, G) -> G
        end,
%% The end: the fox at the far side, or a guard at the fox. Then the time
%% of the world stops.
End = fun(#{world := W, time := T}, G = #{state := sneaking, start := Start}) ->
              {ok, #{pos := {X, _} = At}} = boids:lookup(W, fox),
              Caught = [B || B <- boids:near(W, At, 3.0), map_get(group, B) =:= guards] =/= [],
              State = if X >= Goal -> done; Caught -> caught; true -> sneaking end,
              State =/= sneaking andalso boids:set_time_scale(W, 0.0),
              G#{state := State, time := T - Start};
         (_Tick, G) -> G
      end,
%% B after the end: the next field after the far side, or the same field
%% again. The fox goes back to the start, with the grass of the field.
Next = fun(#{world := W, keys := Keys, time := T}, G = #{state := State, field := N}) when State =/= sneaking ->
               case lists:member(b, Keys) of
                   true ->
                       New = case State of done -> N rem tuple_size(Fields) + 1; caught -> N end,
                       [boids:remove(W, map_get(id, B)) || B <- boids:snapshot(W), map_get(id, B) =/= fox],
                       [{ok, _} = boids:add(W, B) || B <- Herd(New, T)],
                       boids:update(W, fox, maps:with([pos, vel, state, data], Fox(maps:get(grass, element(New, Fields))))),
                       boids:set_time_scale(W, 1.0),
                       NewTry(New, T);
                   false -> G
               end;
          (_Tick, G) -> G
       end,
%% The message for the page.
Text = fun(Format, Args) -> iolist_to_binary(io_lib:format(Format, Args)) end,
Message = fun(sneaking, true, _G) ->
                  <<"The alarm rings: the guards come to the place of the fear. Hide in the grass, or go fast.">>;
             (sneaking, false, #{field := N, limit := Limit}) ->
                  Text("Field ~b of 3. Reach the far side. ~b afraid deer at one time ring the alarm.", [N, Limit]);
             (caught, _, _G) ->
                  <<"A guard caught the fox. Walk slowly near the deer. Press B to try again.">>;
             (done, _, #{field := N, time := Time, most := Most, alarms := Alarms}) ->
                  Rating = if Most =:= 0 -> "Silent"; Alarms =:= 0 -> "Careful"; true -> "Seen" end,
                  Text("The fox crossed field ~b in ~.1f seconds: ~s. Press B for the next field.", [N, Time, Rating])
          end,
%% The readings for the page, and a new message only when the state changes.
View = fun(_Tick, G = #{state := State, ringing := Ringing, shown := Shown, field := N, time := Time, afraid := Afraid,
                        most := Most}) ->
               G1 = case {State, Ringing} of
                        Shown -> G;
                        New -> G#{shown := New, message => Message(State, Ringing, G)}
                    end,
               G1#{readings => [{<<"Field">>, N}, {<<"Time">>, round(Time * 10) / 10}, {<<"Afraid">>, Afraid},
                                {<<"Most afraid">>, Most}]}
       end,

#{box => {160, 90},
  ground => grass,
  kinds => [#{name => calm, shape => deer, color => fur, size => 1.6},
            #{name => alert, shape => deer, color => gold, size => 1.7},
            #{name => afraid, shape => deer, color => plum, size => 1.7},
            #{name => fox, shape => fox, color => warm, size => 2.2},
            #{name => guards, shape => dog, color => ink, size => 2.3}],
  boids => [Fox(maps:get(grass, element(1, Fields))) | Herd(1, 0.0)],
  keys => #{a => <<"Run">>, b => <<"Next">>},
  game => NewTry(1, 0.0),
  step => [Count, End, Next, View]}.
