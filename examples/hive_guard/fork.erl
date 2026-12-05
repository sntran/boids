%% Hive Guard, a fork. Waves of beetles walk along a path to your hive.
%% Place guard bees with your nectar: point at the field, then press A
%% for a scout or B for a soldier. Each bee guards its post, chases the
%% beetles that it sees, and stings them. Change a rule or a weight, then
%% press Run.

%% The path of the beetles, from the left side to the hive.
Path = [{0, 72}, {40, 72}, {40, 22}, {85, 22}, {85, 70}, {125, 70}, {125, 40}, {150, 40}],
{HX, HY} = Hive = {152, 40},
%% The kinds of guard bees: the cost in nectar, the distance that a bee
%% sees, its speed, the health that a sting takes, the seconds of rest
%% after a sting, and the distance from its post that it goes at most.
Guards = #{scouts => #{cost => 25, range => 12, speed => 16, damage => 1, rest => 0.5, leash => 16},
           soldiers => #{cost => 50, range => 20, speed => 9, damage => 3, rest => 1.4, leash => 24}},

%% A beetle follows the path with its swarm. A large beetle has more
%% health, and is slower. The bees see its kind and its health.
Beetle = fun(Kind, Health) ->
                 Speed = case Kind of large -> 5.0; beetles -> 8.5 end,
                 #{kind => Kind, group => beetles, pos => {1 + rand:uniform() * 2, 69 + rand:uniform() * 6},
                   vel => {Speed, 0.0}, perception => 6, max_speed => Speed, min_speed => 1.0, max_force => 20,
                   rules => [{follow, 2.0, #{path => Path, ahead => 4, predict => 0.5}},
                             {separation, 1.2, #{radius => 2, groups => [beetles]}},
                             {alignment, 0.4, #{groups => [beetles]}},
                             {cohesion, 0.2, #{groups => [beetles]}}],
                   data => #{kind => Kind, health => Health}}
         end,
%% The beetles of a wave, in the order that they come. The waves get
%% larger, and from the wave 2 they have large beetles at the end.
Wave = fun(N) ->
               lists:duplicate(min(4 + 2 * N, 24), {beetles, 2 + (N - 1) div 3})
                   ++ lists:duplicate(case N >= 2 of true -> min(N div 2, 8); false -> 0 end, {large, 8 + 2 * N})
       end,

%% A guard bee at its post hovers around it. A bee that hunts pursues
%% the beetles that it sees.
Home = fun(Post) -> [{arrive, 2.0, #{target => Post, slow_radius => 6}},
                     {wander, 0.6, #{jitter => 3.0}},
                     {separation, 1.0, #{radius => 3, groups => [guards]}}] end,
Hunt = [{pursue, 3.0, #{target => {group, beetles}, max_time => 0.5}},
        {separation, 0.8, #{radius => 2.5, groups => [guards]}}],
%% Decide: a bee that does not rest stings the beetle that it touches,
%% then rests. The sting goes into the data of the bee, and the game
%% gives it to the beetle (the step Stings). Then the bee hunts, or it
%% goes back to its post: when it rests, when it is far from its post, or
%% when it sees no beetle.
Touch = fun(#{dist := D, data := #{kind := large}}) -> D =< 2.6; (#{dist := D}) -> D =< 1.8 end,
Guard = fun(#{neighbors := Near, dt := Dt},
            Boid = #{pos := Pos, data := Data = #{kind := Kind, stings := N}, state := State = #{post := Post, rest := Rest0, mode := Mode}}) ->
                #{rest := Pause, leash := Leash} = maps:get(Kind, Guards),
                Beetles = [B || B = #{group := beetles} <- Near],
                Rest = max(Rest0 - Dt, 0.0),
                {Rest1, Data1} = case Beetles of
                                     [B = #{id := Id} | _] when Rest == 0.0 ->
                                         case Touch(B) of
                                             true -> {Pause, Data#{stings := N + 1, target := Id}};
                                             false -> {Rest, Data}
                                         end;
                                     _ -> {Rest, Data}
                                 end,
                Mode1 = case Rest1 > 0 orelse boids_vec:dist(Pos, Post) > Leash orelse Beetles =:= [] of true -> home; false -> hunt end,
                Boid1 = Boid#{data := Data1, state := State#{rest := Rest1, mode := Mode1}},
                case Mode1 of
                    Mode -> Boid1;
                    home -> boids_boid:update(Boid1, #{rules => Home(Post)});
                    hunt -> boids_boid:update(Boid1, #{rules => Hunt})
                end
        end,
Bee = fun(Kind, Post) ->
              #{range := Range, speed := Speed} = maps:get(Kind, Guards),
              #{kind => Kind, group => guards, pos => Post, perception => Range, max_speed => Speed, max_force => 40,
                rules => Home(Post), data => #{kind => Kind, stings => 0, target => none},
                state => #{post => Post, rest => 0.0, mode => home}, decide => Guard}
      end,

%% The zones of the field for the page: the path, the hive, and a small
%% mark at the post of each bee.
Zones = fun(Posts) ->
                [{min(X1, X2) - 3, min(Y1, Y2) - 3, max(X1, X2) + 3, max(Y1, Y2) + 3, fur}
                 || {{X1, Y1}, {X2, Y2}} <- lists:zip(lists:droplast(Path), tl(Path))]
                    ++ [{HX - 6, HY - 8, min(HX + 6, 160), HY + 8, gold, <<"Hive">>}]
                    ++ [{X - 1.5, Y - 1.5, X + 1.5, Y + 1.5, case Kind of scouts -> cool; soldiers -> warm end}
                        || {Kind, {X, Y}} <- Posts]
        end,
%% The hive sends a free scout to the first bend of the path: it flies
%% from the hive to its post.
First = [{scouts, {44.0, 66.0}}],

%% The steps of the game, at each tick.
%% Look: the boids, for the other steps.
Look = fun(#{world := W}, G) -> G#{boids => boids:snapshot(W)} end,
%% Place: A puts a scout at the pointer, and B a soldier, for their
%% nectar. A post is in the field and not on the hive, 12 bees at most.
Place = fun(#{world := W, keys := Keys, pointer := Pointer}, G = #{last := Last, nectar := Nectar, posts := Posts, phase := Phase}) ->
                G1 = case {[maps:get(K, #{a => scouts, b => soldiers}) || K <- [a, b], lists:member(K, Keys -- Last)], Pointer} of
                         {[Kind | _], {X, Y}} when Phase =/= over, X >= 0, X =< 160, Y >= 0, Y =< 90 ->
                             #{cost := Cost} = maps:get(Kind, Guards),
                             case Nectar >= Cost andalso length(Posts) < 12 andalso not (abs(X - HX) < 7 andalso abs(Y - HY) < 9) of
                                 true ->
                                     {ok, _} = boids:add(W, Bee(Kind, {X, Y})),
                                     G#{nectar := Nectar - Cost, posts := Posts ++ [{Kind, {X, Y}}], zones := Zones(Posts ++ [{Kind, {X, Y}}])};
                                 false -> G
                             end;
                         _ -> G
                     end,
                G1#{last := Keys}
        end,
%% Stings: the game gives each new sting of a bee to its beetle. The
%% beetle loses health, and goes at 0. A killed beetle gives nectar.
Stings = fun(#{world := W}, G = #{boids := Boids, stung := Stung}) ->
                 New = [{Id, N, Target, Kind} || #{id := Id, group := guards, data := #{kind := Kind, stings := N, target := Target}} <- Boids,
                                                 N > maps:get(Id, Stung, 0)],
                 lists:foldl(fun({Id, N, Target, Kind}, G1 = #{nectar := Nectar, kills := Kills, stung := Stung1}) ->
                                     #{damage := Damage} = maps:get(Kind, Guards),
                                     G2 = G1#{stung := Stung1#{Id => N}},
                                     case boids:lookup(W, Target) of
                                         {ok, #{data := D = #{health := Health}}} when Health > Damage ->
                                             boids:update(W, Target, #{data => D#{health := Health - Damage}}),
                                             G2;
                                         {ok, #{data := #{kind := Beetle1}}} ->
                                             boids:remove(W, Target),
                                             G2#{nectar := Nectar + maps:get(Beetle1, #{beetles => 4, large => 12}), kills := Kills + 1};
                                         error -> G2
                                     end
                             end, G, New)
         end,
%% The hive: a beetle at the hive takes one life of the hive, and goes.
%% With no life, the game is over, and the beetles of the field go.
AtHive = fun(#{world := W}, G = #{boids := Boids, lives := Lives, phase := Phase}) when Phase =/= over ->
                 In = [Id || #{id := Id, group := beetles} <- boids:near(W, Hive, 5)],
                 [boids:remove(W, Id) || Id <- In],
                 case Lives - length(In) of
                     Left when Left =< 0 ->
                         [boids:remove(W, Id) || #{id := Id, group := beetles} <- Boids],
                         G#{lives := 0, phase := over, queue := []};
                     Left -> G#{lives := Left}
                 end;
            (_Tick, G) -> G
         end,
%% Waves: the next wave comes after a countdown of 8 seconds. Its
%% beetles come one at a time, each 0.7 seconds. When no beetle of the
%% wave is left, the hive stopped it: that gives nectar.
Waves = fun(#{dt := Dt}, G = #{phase := building, countdown := Count, wave := N}) ->
                case Count - Dt =< 0 of
                    true -> G#{phase := wave, wave := N + 1, queue := Wave(N + 1), since := 0.7};
                    false -> G#{countdown := Count - Dt}
                end;
           (#{world := W, dt := Dt}, G = #{phase := wave, queue := Queue, since := Since, boids := Boids, wave := N, nectar := Nectar}) ->
                case {Queue, Since + Dt >= 0.7, [B || B = #{group := beetles} <- Boids]} of
                    {[{Kind, Health} | Rest], true, _} -> {ok, _} = boids:add(W, Beetle(Kind, Health)), G#{queue := Rest, since := Since + Dt - 0.7};
                    {[], _, []} -> G#{phase := building, countdown := 8.0, done := N, nectar := Nectar + 15 + 5 * N};
                    _ -> G#{since := Since + Dt}
                end;
           (_Tick, G) -> G
        end,
%% The end: the readings, the message, and the pointer for the page.
Text = fun(Parts) -> iolist_to_binary([case P of _ when is_integer(P) -> integer_to_binary(P); _ -> P end || P <- Parts]) end,
End = fun(#{pointer := Pointer}, G = #{boids := Boids, phase := Phase, wave := N, done := Done, lives := Lives, nectar := Nectar, queue := Queue}) ->
              Message = case Phase of
                            building -> Text([<<"The next wave comes in ">>, ceil(maps:get(countdown, G)),
                                              <<" seconds. Point at the field, then A for a scout (25) or B for a soldier (50).">>]);
                            wave -> Text([<<"Wave ">>, N, <<": the beetles come.">>]);
                            over -> Text([<<"The hive fell. It stopped ">>, Done, <<" waves.">>])
                        end,
              maps:remove(boids, G#{message => Message,
                                    marks => [{X, Y, gold, 0.8} || {X, Y} <- [Pointer]],
                                    readings => [{<<"Wave">>, N}, {<<"Hive">>, Lives}, {<<"Nectar">>, Nectar},
                                                 {<<"Beetles">>, length([B || B = #{group := beetles} <- Boids]) + length(Queue)},
                                                 {<<"Waves survived">>, Done}]})
      end,

#{box => {160, 90},
  ground => grass,
  paths => [Path],
  kinds => [#{name => beetles, shape => beetle, color => ink, size => 1.3},
            #{name => large, shape => beetle, color => plum, size => 2.1},
            #{name => scouts, shape => bee, color => gold, size => 1.4},
            #{name => soldiers, shape => bee, color => warm, size => 1.9}],
  boids => [(Bee(Kind, Post))#{pos := {146.0, 40.0}} || {Kind, Post} <- First],
  keys => #{a => <<"Scout">>, b => <<"Soldier">>},
  game => #{phase => building, countdown => 8.0, wave => 0, done => 0, lives => 10, nectar => 80, queue => [], since => 0.0,
            kills => 0, stung => #{}, last => [], posts => First, zones => Zones(First)},
  step => [Look, Place, Stings, AtHive, Waves, End]}.
