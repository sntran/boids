%% Exit Plan, a fork. A hall is full of people. Before the alarm, make a
%% plan: point in the hall, then press A for a pillar (A on a pillar or
%% a sign removes it), or an arrow for a sign. Press B to sound the
%% alarm: each person goes to a door. Too many people in a small place
%% make a crush, and people get hurt. Change a rule or a weight, then
%% press Run.

%% The hall, the half side of a sign, the radius of a pillar, and the
%% distance from a wall where the walls push a person.
{Wide, High} = {110, 66},
Sign = 7,
Pillar = 2.5,
Margin = 2.0,
%% The levels: the doors ({Wall, From, To}), the people and the area
%% where they start, the most pillars and signs, the good time and the
%% limit of the time in seconds.
Levels = [#{name => <<"One door">>, doors => [{right, 32, 34.5}], people => 36, area => {55, 10, 98, 56},
            pillars => 2, signs => 0, good => 18, limit => 45,
            hint => <<"All the people go to one door. A pillar about 10 units in front of the door divides the crowd.">>},
          #{name => <<"The far door">>, doors => [{right, 31.5, 34.5}, {left, 31.5, 34.5}], people => 40, area => {60, 8, 102, 58},
            pillars => 1, signs => 2, good => 22, limit => 60,
            hint => <<"The other door is empty. A sign sends people to the doors in its direction.">>},
          #{name => <<"Three doors">>, doors => [{right, 31.5, 34.5}, {top, 15, 18}, {bottom, 85, 88}], people => 44,
            area => {50, 10, 100, 56}, pillars => 2, signs => 3, good => 20, limit => 60,
            hint => <<"Use the signs to share the crowd, and a pillar where the crowd is thick.">>},
          #{name => <<"The narrow door">>, doors => [{right, 32, 34.5}, {left, 10, 18}], people => 46, area => {58, 8, 104, 58},
            pillars => 2, signs => 2, good => 22, limit => 60,
            hint => <<"The narrow door is near, and the wide door is far. Where do two signs help most?">>},
          #{name => <<"Full hall">>, doors => [{right, 31, 35}, {top, 54, 58}, {left, 31, 35}], people => 46, area => {60, 4, 106, 50},
            pillars => 3, signs => 3, good => 22, limit => 60,
            hint => <<"Three doors, and the crowd is near one of them. Share the crowd between all the doors.">>}],
Arrows = #{left => {-1.0, 0.0}, right => {1.0, 0.0}, up => {0.0, 1.0}, down => {0.0, -1.0}},
Out = #{left => {-1.0, 0.0}, right => {1.0, 0.0}, top => {0.0, 1.0}, bottom => {0.0, -1.0}},
DoorPoint = fun({right, A, B}) -> {Wide * 1.0, (A + B) / 2};
               ({left, A, B}) -> {0.0, (A + B) / 2};
               ({top, A, B}) -> {(A + B) / 2, High * 1.0};
               ({bottom, A, B}) -> {(A + B) / 2, 0.0}
            end,
InSign = fun({X, Y}, {SX, SY, _Arrow}) -> abs(X - SX) =< Sign andalso abs(Y - SY) =< Sign end,

%% The rules that are funs. They read the doors and the signs of the game
%% from what the person sees.
%% The walls: a person near a wall goes away from it, but in front of a door.
Push = fun(Doors, Wall, Along, Inside, Dir, Speed, V) when Inside < Margin ->
               case [D || {Side, A, B, _, _} = D <- Doors, Side =:= Wall, Along >= A - 0.5, Along =< B + 0.5] of
                   [] -> Dir * Speed * (1 + (Margin - Inside) / Margin) - V * 0.5;
                   _ -> 0.0
               end;
          (_Doors, _Wall, _Along, _Inside, _Dir, _Speed, _V) -> 0.0
       end,
Walls = fun(#{pos := {X, Y}, vel := {VX, VY}, max_speed := S}, _Near, #{game := #{doors := Doors}}) ->
                {Push(Doors, left, Y, X, 1.0, S, VX) + Push(Doors, right, Y, Wide - X, -1.0, S, VX),
                 Push(Doors, bottom, X, Y, 1.0, S, VY) + Push(Doors, top, X, High - Y, -1.0, S, VY)}
        end,
%% The signs: in the zone of a sign, a person goes in the direction of its arrow.
Signs = fun(#{pos := Pos, vel := Vel, max_speed := Speed}, _Near, #{game := #{signs := Signs}}) ->
                case [Arrow || {_, _, Arrow} = S <- Signs, InSign(Pos, S)] of
                    [Arrow | _] -> boids_vec:sub(boids_vec:scale(maps:get(Arrow, Arrows), Speed), Vel);
                    [] -> {0.0, 0.0}
                end
        end,
%% The doors: a person goes to the nearest door, to a point 3 units out
%% of the hall. After a sign, it goes to the nearest door in the
%% direction of the arrow.
ToDoor = fun(Boid = #{pos := Pos, state := #{hint := Hint}}, _Near, #{game := #{doors := Doors}}) ->
                 Ahead = case Hint of
                             none -> Doors;
                             _ -> [D || {_, _, _, P, _} = D <- Doors, boids_vec:dot(boids_vec:sub(P, Pos), maps:get(Hint, Arrows)) > 0]
                         end,
                 {_, Target} = lists:min([{boids_vec:dist(Pos, P), T} || {_, _, _, P, T} <- case Ahead of [] -> Doors; _ -> Ahead end]),
                 boids_steer:seek(Boid, Target)
         end,
Waiting = [{Walls, 3.0}, {avoid, 3.0, #{lookahead => 1.0}}, {separation, 1.0, #{radius => 2.0}}, {wander, 0.6}],
Leaving = [{Walls, 3.0}, {avoid, 3.0, #{lookahead => 0.8}}, {Signs, 2.0}, {ToDoor, 2.0}, {separation, 0.6, #{radius => 1.2}}],

%% Decide: at the alarm, a person goes out. A person that passes a sign
%% keeps its arrow. In a dense crowd, a person walks slowly: this makes
%% the jam at a door. A person in a crush (5 people or more at 1.5 or
%% less) for 1 second is hurt: it stops, and stays on the floor.
Decide = fun(#{game := #{phase := leaving, signs := Signs1}, neighbors := Near, dt := Dt},
             Boid = #{pos := Pos, state := State = #{mode := Mode, hint := Hint0, crush := Crush0}}) when Mode =/= hurt ->
                 Boid1 = case Mode of waiting -> boids_boid:update(Boid, #{rules => Leaving}); leaving -> Boid end,
                 Hint = case [Arrow || {_, _, Arrow} = S <- Signs1, InSign(Pos, S)] of [Arrow | _] -> Arrow; [] -> Hint0 end,
                 %% The neighbors come in the order of their distance.
                 Close = lists:takewhile(fun(#{dist := D}) -> D =< 2.0 end, Near),
                 Crush = case length([N || N = #{group := people, dist := D} <- Close, D =< 1.5]) >= 5 of
                             true -> Crush0 + Dt;
                             false -> max(Crush0 - Dt, 0.0)
                         end,
                 Dense = length(Close),
                 case Crush >= 1.0 of
                     true -> boids_boid:update(Boid1#{state := State#{mode := hurt}},
                                               #{rules => [], max_speed => 0.0, vel => {0.0, 0.0}, group => hurt, data => #{kind => hurt}});
                     false -> Boid1#{max_speed := max(1.0, 6.0 - 0.8 * Dense), state := State#{mode := leaving, hint := Hint, crush := Crush}}
                 end;
            (_Seen, Boid) -> Boid
         end,
Person = fun({X0, Y0, X1, Y1}) ->
                 #{kind => people, group => people, pos => {X0 + rand:uniform() * (X1 - X0), Y0 + rand:uniform() * (Y1 - Y0)},
                   perception => 6, max_speed => 1.2, max_force => 30, rules => Waiting,
                   state => #{mode => waiting, hint => none, crush => 0.0}, decide => Decide}
         end,

%% A level: its state of the game, with a plan or with no plan, and its
%% people.
Level = fun(N, Pillars, Signs1) ->
                #{doors := Doors, people := People} = lists:nth(N, Levels),
                #{number => N, phase => planning,
                  doors => [{Wall, A, B, DoorPoint(D), boids_vec:add(DoorPoint(D), boids_vec:scale(maps:get(Wall, Out), 3.0))}
                            || {Wall, A, B} = D <- Doors], pillars => Pillars, signs => Signs1,
                  inside => People, safe => 0, hurt => 0, start => 0.0, time => 0.0, result => none}
        end,
People = fun(N) -> #{area := Area, people := Count} = lists:nth(N, Levels), [Person(Area) || _ <- lists:seq(1, Count)] end,

%% The steps of the game, at each tick.
%% The pillars are obstacles of the world: the rule avoid sees them at once.
PutPillars = fun(World, Pillars) ->
                     [boids:remove_obstacle(World, Id) || #{id := Id} <- boids:obstacles(World)],
                     [boids:set_obstacle(World, {pillar, K}, P, Pillar) || {K, P} <- lists:enumerate(Pillars)]
             end,
Inside = fun({X, Y}, M) -> X >= M andalso X =< Wide - M andalso Y >= M andalso Y =< High - M end,
%% Plan: the keys that the person pressed now, at the pointer. A puts a
%% pillar, or removes the pillar or the sign there. An arrow puts a sign.
%% B sounds the alarm.
Plan = fun(#{world := World, keys := Keys, pointer := Pointer, time := T},
           G = #{phase := planning, last := Last, number := N, pillars := Pillars, signs := Signs1}) ->
               #{pillars := MostPillars, signs := MostSigns} = lists:nth(N, Levels),
               Pressed = Keys -- Last,
               Near = [P || P <- Pillars, Pointer =/= undefined, boids_vec:dist(P, Pointer) =< Pillar + 1],
               OnSign = [S || S <- Signs1, Pointer =/= undefined, InSign(Pointer, S)],
               case {lists:member(b, Pressed), lists:member(a, Pressed), [K || K <- Pressed, maps:is_key(K, Arrows)], Pointer} of
                   {true, _, _, _} -> G#{phase := leaving, start := T};
                   {_, _, _, undefined} -> G;
                   {_, true, _, _} when Near =/= [] -> PutPillars(World, Pillars -- Near), G#{pillars := Pillars -- Near};
                   {_, true, _, _} when OnSign =/= [] -> G#{signs := Signs1 -- OnSign};
                   {_, true, _, _} ->
                       case length(Pillars) < MostPillars andalso Inside(Pointer, Pillar + 0.5) of
                           true -> PutPillars(World, Pillars ++ [Pointer]), G#{pillars := Pillars ++ [Pointer]};
                           false -> G
                       end;
                   {_, _, [Arrow | _], {X, Y}} ->
                       case length(Signs1) < MostSigns andalso Inside(Pointer, 0) of
                           true -> G#{signs := Signs1 ++ [{X, Y, Arrow}]};
                           false -> G
                       end;
                   _ -> G
               end;
          (_Tick, G) -> G
       end,
%% Leave: a person at a door is out of the hall, and safe. The level
%% ends when no person is in the hall, or after its limit of time. The
%% stars: one for all out, one for the good time, and one for no person
%% hurt.
AtDoor = fun({X, Y}, {right, A, B, _, _}) -> X >= Wide - 0.3 andalso Y >= A andalso Y =< B;
            ({X, Y}, {left, A, B, _, _}) -> X =< 0.3 andalso Y >= A andalso Y =< B;
            ({X, Y}, {top, A, B, _, _}) -> Y >= High - 0.3 andalso X >= A andalso X =< B;
            ({X, Y}, {bottom, A, B, _, _}) -> Y =< 0.3 andalso X >= A andalso X =< B
         end,
Text = fun(Parts) -> iolist_to_binary([case P of _ when is_integer(P) -> integer_to_binary(P); _ -> P end || P <- Parts]) end,
Leave = fun(#{world := World, time := T}, G = #{phase := leaving, number := N, doors := Doors, start := Start, safe := Safe}) ->
                #{good := Good, limit := Limit} = lists:nth(N, Levels),
                Rows = boids:snapshot(World),
                Out1 = lists:usort([Id || {_, A, B, P, _} = D <- Doors, #{id := Id, group := people, pos := Q} <- boids:near(World, P, (B - A) / 2 + 1),
                                          AtDoor(Q, D)]),
                [boids:remove(World, Id) || Id <- Out1],
                Groups = [Group || #{group := Group} <- Rows],
                In = length([people || people <- Groups]) - length(Out1),
                Hurt = length([hurt || hurt <- Groups]),
                Time = T - Start,
                Stars = 1 + (case Time =< Good of true -> 1; false -> 0 end) + (case Hurt of 0 -> 1; _ -> 0 end),
                G1 = G#{inside := In, safe := Safe + length(Out1), hurt := Hurt, time := Time},
                if
                    In =:= 0, Stars =:= 3 ->
                        G1#{phase := done, result := {3, <<"3 of 3 stars. A safe and fast plan!">>}};
                    In =:= 0, Hurt > 0 ->
                        G1#{phase := done, result := {Stars, Text([Stars, <<" of 3 stars. ">>, Hurt,
                                                                   <<" people were hurt in the crush. Try a pillar in front of a door.">>])}};
                    In =:= 0 ->
                        G1#{phase := done, result := {Stars, Text([Stars, <<" of 3 stars. All are safe. Can you be out in ">>, Good, <<" seconds?">>])}};
                    Time > Limit ->
                        [boids:remove(World, Id) || #{id := Id, group := people} <- Rows],
                        G1#{phase := done, result := {0, Text([<<"The time is over: ">>, In, <<" people are still in the hall. Try again.">>])}};
                    true -> G1
                end;
           (_Tick, G) -> G
        end,
%% Next: after a level, B starts the next level, or the same level again
%% with the same plan when the level has no star.
Next = fun(#{world := World, keys := Keys}, G = #{phase := done, last := Last, number := N, result := {Stars, _}, pillars := Pillars, signs := Signs1}) ->
               case lists:member(b, Keys -- Last) of
                   true ->
                       {N1, Pillars1, Signs2} = case Stars > 0 andalso N < length(Levels) of
                                                    true -> {N + 1, [], []};
                                                    false -> {N, Pillars, Signs1}
                                                end,
                       [boids:remove(World, Id) || #{id := Id} <- boids:snapshot(World)],
                       PutPillars(World, Pillars1),
                       [{ok, _} = boids:add(World, P) || P <- People(N1)],
                       maps:merge(G, Level(N1, Pillars1, Signs2));
                   false -> G
               end;
          (_Tick, G) -> G
       end,
%% The end: the readings, the message, the doors and the signs for the
%% page, the pillars at once, and the pointer.
Labels = #{left => <<"←"/utf8>>, right => <<"→"/utf8>>, up => <<"↑"/utf8>>, down => <<"↓"/utf8>>},
End = fun(#{keys := Keys, pointer := Pointer}, G = #{number := N, phase := Phase, doors := Doors, pillars := Pillars, signs := Signs1}) ->
              #{name := Name, hint := Hint, good := Good, pillars := MostPillars, signs := MostSigns} = lists:nth(N, Levels),
              Message = case {Phase, maps:get(result, G)} of
                            {planning, _} -> Text([<<"Level ">>, N, <<", ">>, Name, <<". ">>, Hint, <<" Goal: all out in ">>, Good,
                                                   <<" seconds, with no one hurt. B sounds the alarm.">>]);
                            {leaving, _} -> <<"The alarm sounds. The people go out.">>;
                            {done, {0, Result}} -> Text([Result, <<" Press B to try again with this plan.">>]);
                            {done, {_, Result}} when N < length(Levels) -> Text([Result, <<" Press B for the next level.">>]);
                            {done, {_, Result}} -> Text([Result, <<" Press B to play this level again.">>])
                        end,
              Zones = [case Wall of
                           right -> {Wide - 6, A, Wide, B, cool, <<"Exit">>};
                           left -> {0, A, 6, B, cool, <<"Exit">>};
                           top -> {A, High - 6, B, High, cool, <<"Exit">>};
                           bottom -> {A, 0, B, 6, cool, <<"Exit">>}
                       end || {Wall, A, B, _, _} <- Doors]
                  ++ [{X - Sign, Y - Sign, X + Sign, Y + Sign, warm, maps:get(Arrow, Labels)} || {X, Y, Arrow} <- Signs1],
              G#{last := Keys, message => Message, zones => Zones,
                 marks => [{X, Y, rock, Pillar} || {X, Y} <- Pillars] ++ [{X, Y, ink, 0.6} || {X, Y} <- [Pointer], Phase =:= planning],
                 readings => [{<<"Level">>, N}, {<<"In the hall">>, maps:get(inside, G)}, {<<"Safe">>, maps:get(safe, G)},
                              {<<"Hurt">>, maps:get(hurt, G)}, {<<"Time">>, round(maps:get(time, G))},
                              {<<"Pillars">>, Text([length(Pillars), <<" of ">>, MostPillars])},
                              {<<"Signs">>, Text([length(Signs1), <<" of ">>, MostSigns])}]}
      end,

#{box => {Wide, High},
  ground => floor,
  kinds => [#{name => people, shape => person, color => cool, size => 1.1},
            #{name => hurt, shape => person, color => warm, size => 1.1}],
  boids => People(1),
  keys => #{a => <<"Pillar">>, b => <<"Alarm">>},
  game => (Level(1, [], []))#{last => []},
  step => [Plan, Leave, Next, End]}.
