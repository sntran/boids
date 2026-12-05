%% Caterpillar Drop, a fork. A caterpillar crawls down through a garden
%% of stones and leaves to your bed. Walk in the bed with the arrows, and
%% hold A to spray drops of water up at the caterpillar. A hit removes a
%% segment and cuts the caterpillar in two: each part crawls on with a
%% head of its own. Push B for the next garden. Change a rule or a
%% weight, then press Run.

%% The garden: the box of the segments. The bed of the gardener is at
%% the bottom of the garden.
Garden = {{2.0, 3.0}, {158.0, 88.0}},
Bed = {{3.0, 2.0}, {157.0, 20.0}},
%% The gardens: the speed of the heads, the chains ({Length, Side,
%% Row}), the stones and the leaves ({X, Y, Radius}).
Gardens = [{<<"Lettuce bed">>, 20.0, [{10, left, 0}],
            [{30, 70, 2.5}, {118, 56, 3}, {66, 42, 2.5}, {136, 35, 2.5}],
            [{92, 77, 3.5}, {46, 56, 3.5}, {100, 31, 3}, {22, 35, 3}]},
           {<<"Bean rows">>, 21.0, [{12, right, 0}],
            [{40, 74, 2.5}, {120, 74, 2.5}, {80, 46, 2.5}, {40, 32, 2.5}, {120, 32, 2.5}],
            [{80, 67, 3}, {40, 53, 3}, {120, 53, 3}, {80, 28, 3}, {140, 63, 3}]},
           {<<"Herb spiral">>, 22.0, [{14, left, 0}],
            [{80, 52, 4}, {94, 60, 2.5}, {66, 44, 2.5}, {98, 40, 2.5}, {58, 66, 2.5}],
            [{80, 72, 3.5}, {108, 50, 3}, {52, 52, 3}, {78, 33, 3.5}, {24, 70, 3}, {136, 34, 3}]},
           {<<"Cabbage patch">>, 23.0, [{16, right, 0}],
            [{20, 60, 3}, {140, 44, 3}, {100, 77, 2.5}],
            [{40, 70, 4}, {80, 70, 4}, {120, 66, 4}, {60, 52, 4}, {100, 50, 4}, {40, 34, 4}, {80, 33, 4}, {120, 30, 4}]},
           {<<"Old orchard">>, 24.0, [{12, left, 0}, {10, right, 1}],
            [{18, 62, 3}, {142, 62, 3}, {62, 48, 2.5}, {98, 48, 2.5}, {80, 30, 3}],
            [{40, 72, 3.5}, {120, 72, 3.5}, {80, 60, 4}, {36, 34, 3.5}, {124, 34, 3.5}, {80, 77, 3}]}],

%% The rows of a head: the top row is at 84, and each row is 7 lower. A
%% head goes down to the row at 7, then up to the row at 21 (the top of
%% the bed), then down again.
Row = fun(Y) -> min(max(84.0 - round((84.0 - Y) / 7.0) * 7.0, 7.0), 84.0) end,
NextRow = fun(R, -1) when R - 7.0 < 6.99 -> {R + 7.0, 1};
             (R, 1) when R + 7.0 > 21.01 -> {R - 7.0, -1};
             (R, Way) -> {R + Way * 7.0, Way}
          end,
%% A head turns at 7 from a side of the garden, or at a stone or a leaf
%% just in front of it.
Turn = fun({X, Y}, Dir, Obstacles) ->
    (Dir > 0 andalso X >= 151.0) orelse (Dir < 0 andalso X =< 9.0) orelse
        lists:any(fun(#{pos := {OX, OY}, radius := R}) ->
                      Ahead = (OX - X) * Dir,
                      Ahead > 0 andalso Ahead - R < 2.5 andalso abs(OY - Y) < R + 1.3
                  end, Obstacles)
end,

%% The rule of a head is a fun: a force to the velocity across its row,
%% in its direction, and to the height of its row.
Crawl = fun(#{pos := {_, Y}, vel := V, state := #{dir := Dir, row := R, speed := S}}, _Near, _Seen) ->
    boids_vec:scale(boids_vec:sub({Dir * S, min(max((R - Y) * 3.0, -S), S)}, V), 5.0)
end,
%% A head crawls, avoid moves it around the stones and the leaves, and
%% contain keeps it in the garden.
Head = fun(Speed) ->
    #{max_speed => Speed * 1.15,
      rules => [{avoid, 4.0, #{lookahead => 0.5, clearance => 1.2}},
                {contain, 3.0, #{bounds => Garden, margin => 2.0}},
                {Crawl, 1.0},
                {separation, 1.0, #{radius => 1.6, groups => [segments]}}]}
end,
%% A body segment has the relation follows to the segment before it. The
%% rule leader with the target {related, follows} keeps it behind that
%% segment: it does not know the chain, only its leader.
Body = fun(Speed) ->
    #{max_speed => Speed * 1.8,
      rules => [{avoid, 3.0, #{lookahead => 0.4, clearance => 1.0}},
                {contain, 3.0, #{bounds => Garden, margin => 1.0}},
                {leader, 10.0, #{target => {related, follows}, distance => 2.0, slow_radius => Speed * 0.15}},
                {separation, 1.0, #{radius => 1.5, groups => [segments]}}]}
end,
%% Decide: a head turns at a side or at an obstacle, and goes to the next
%% row. A body segment with no leader (a drop hit the segment before it)
%% becomes a head, with the rules of a head.
Decide = fun(Seen = #{related := Related}, B = #{id := Id, pos := Pos = {_, Y}, vel := {VX, _}, data := #{kind := Kind},
                                                  state := S = #{dir := Dir, row := R, way := Way, speed := Speed, linked := Linked}}) ->
    case {Kind, Related(Id, follows)} of
        {heads, _} ->
            case Turn(Pos, Dir, maps:get(obstacles, Seen, [])) of
                true -> {R1, Way1} = NextRow(R, Way), B#{state := S#{dir := -Dir, row := R1, way := Way1}};
                false -> B
            end;
        {_, [_ | _]} when not Linked -> B#{state := S#{linked := true}};
        {_, []} when Linked ->
            B1 = boids_boid:update(B, Head(Speed)),
            B1#{data := #{kind => heads}, state := S#{dir := case VX < 0 of true -> -1; false -> 1 end, row := Row(Y), way := -1}};
        _ -> B
    end
end,
Segment = fun(Id, Pos = {_, Y}, Dir, Kind, Speed) ->
    maps:merge(#{id => Id, group => segments, pos => Pos, vel => {Dir * Speed, 0.0}, perception => 6, max_force => 600,
                 data => #{kind => Kind}, decide => Decide,
                 state => #{dir => Dir, row => Row(Y), way => -1, speed => Speed, linked => false}},
               case Kind of heads -> Head(Speed); segments -> Body(Speed) end)
end,
%% A chain lies along its row, with its tail at its side. The result is
%% the boids (the head first) and their relations.
Chain = fun(Round, C, Count, Side, Row0, Speed) ->
    {From, Dir} = case Side of left -> {4.0, 1}; right -> {156.0, -1} end,
    Id = fun(N) -> {seg, Round, C, N} end,
    {[Segment(Id(N), {From + Dir * (Count - 1 - N) * 2.8, 84.0 - Row0 * 7.0}, Dir, case N of 0 -> heads; _ -> segments end, Speed)
      || N <- lists:seq(0, Count - 1)],
     [{Id(N), follows, Id(N - 1)} || N <- lists:seq(1, Count - 1)]}
end,

%% A drop flies up in a line. Its decide looks along its way for this
%% step: a segment near that way is its hit, and a stone or a leaf on
%% that way stops it. The game removes the drop and the segment.
Pass = fun(O, Path) ->
    case boids_vec:dot(Path, Path) of
        L when L > 0 -> boids_vec:dist(O, boids_vec:scale(Path, min(max(boids_vec:dot(O, Path) / L, 0.0), 1.0)));
        _ -> boids_vec:norm(O)
    end
end,
Aim = fun(Seen = #{neighbors := Near, dt := Dt}, B = #{pos := P, vel := V, data := D}) ->
    Path = boids_vec:scale(V, Dt),
    Hit = case [Id || #{group := segments, id := Id, offset := O} <- Near, Pass(O, Path) =< 2.0] of
        [Id | _] -> Id;
        [] ->
            Blocked = lists:any(fun(#{pos := At, radius := R}) -> Pass(boids_vec:sub(At, P), Path) =< R end,
                                maps:get(obstacles, Seen, [])),
            case Blocked of true -> stone; false -> none end
    end,
    B#{data := D#{hit := Hit}}
end,
Drop = fun(Pos) ->
    #{group => drops, pos => Pos, vel => {0.0, 70.0}, min_speed => 70, max_speed => 70, perception => 9, rules => [],
      data => #{kind => drops, hit => none}, decide => Aim}
end,

%% The gardener. Its force is a rule of its own, a fun that reads the
%% keys, and contain keeps it in the bed. It blinks (size 1) while it is
%% safe after a bite.
Walk = fun(#{vel := V}, _Near, #{keys := Keys, game := G}) ->
    K = fun(Key) -> case maps:get(state, G) =:= playing andalso lists:member(Key, Keys) of true -> 1.0; false -> 0.0 end end,
    boids_vec:scale(boids_vec:sub(boids_vec:scale(boids_vec:normalize({K(right) - K(left), K(up) - K(down)}), 24.0), V), 8.0)
end,
Gardener = #{id => gardener, group => gardener, pos => {80.0, 6.0}, perception => 0, max_speed => 24, max_force => 300,
             rules => [{Walk, 1.0}, {contain, 2.0, #{bounds => Bed, margin => 1.0}}],
             data => #{kind => gardener, angle => math:pi() / 2, size => 0},
             decide => fun(#{game := #{time := T, safe := Safe}}, B = #{data := D}) ->
                           B#{data := D#{size := case T < Safe of true -> 1; false -> 0 end}}
                       end,
             act => fun(B = #{pos := {X, Y}}) -> B#{pos := {min(max(X, 3.0), 157.0), min(max(Y, 2.0), 20.0)}} end},

%% The steps of the game, at each tick.
%% Look: the time, and the boids for the other steps.
Look = fun(#{world := W, time := T}, G) -> G#{time := T, boids => boids:snapshot(W)} end,
%% Start a chain while the game runs: add its boids, then relate them.
Start = fun(W, Round, C, {Count, Side, Row0}, Speed) ->
    {Boids, Links} = Chain(Round, C, Count, Side, Row0, Speed),
    [{ok, _} = boids:add(W, B) || B <- Boids],
    [boids:relate(W, From, Label, To) || {From, Label, To} <- Links]
end,
%% Start a garden: its stones and leaves are the obstacles, and its
%% chains crawl in at the top.
Plant = fun(W, N, G = #{round := Round}) ->
    {_, Speed, Chains, Stones, Leaves} = lists:nth(N, Gardens),
    [boids:remove(W, Id) || #{id := Id, group := Gr} <- boids:snapshot(W), Gr =/= gardener],
    [boids:remove_obstacle(W, Id) || #{id := Id} <- boids:obstacles(W)],
    [boids:set_obstacle(W, {rock, K}, {X, Y}, R) || {K, {X, Y, R}} <- lists:enumerate(Stones ++ Leaves)],
    [Start(W, Round + 1, C, Chain1, Speed) || {C, Chain1} <- lists:enumerate(Chains)],
    G#{number := N, state := playing, round := Round + 1, speed := Speed, leaves := Leaves,
       left := lists:sum([Count || {Count, _, _} <- Chains])}
end,
%% Spray: a drop each 0.25 seconds while you hold A.
Spray = fun(#{world := W, keys := Keys, time := T}, G = #{state := playing, reload := Reload, boids := Boids}) ->
               case lists:member(a, Keys) andalso T >= Reload of
                   true ->
                       [P] = [P || #{id := gardener, pos := P} <- Boids],
                       {ok, _} = boids:add(W, Drop(boids_vec:add(P, {0.0, 2.0}))),
                       G#{reload := T + 0.25};
                   false -> G
               end;
           (_Tick, G) -> G
        end,
%% Hits: a drop that hit a segment removes it: 10 points, or 50 for a
%% head. A drop that hit a stone or a leaf, or that left the garden,
%% goes. With no segment left, the garden is clear (or the game is won
%% after the last garden).
Hits = fun(#{world := W, time := T}, G0 = #{boids := Boids}) ->
    Alive = maps:from_list([{Id, K} || #{id := Id, group := segments, data := #{kind := K}} <- Boids]),
    Drops = [D || D = #{group := drops} <- Boids],
    {G1, _} = lists:foldl(
        fun(#{id := Id, pos := {X, Y}, data := #{hit := Hit}}, {G = #{score := Score, left := Left, pops := Pops}, In}) ->
            case maps:find(Hit, In) of
                {ok, Kind} ->
                    boids:remove(W, Id),
                    boids:remove(W, Hit),
                    {Points, Color} = case Kind of heads -> {50, plum}; segments -> {10, leaf} end,
                    {G#{score := Score + Points, left := Left - 1, pops := [{X, Y, Color, T} | Pops]}, maps:remove(Hit, In)};
                error when Hit =:= stone -> boids:remove(W, Id), {G#{pops := [{X, Y, cool, T} | Pops]}, In};
                error when Y >= 89 -> boids:remove(W, Id), {G, In};
                error -> {G, In}
            end
        end, {G0, Alive}, Drops),
    case G1 of
        #{state := playing, left := Left, number := N} when Left =< 0 ->
            G1#{state := case N >= length(Gardens) of true -> won; false -> clear end};
        _ -> G1
    end
end,
%% Bite: a head that touches the gardener (2.6 or less) takes one of the
%% lives. The rest of the caterpillar climbs back to the top as one
%% chain, or the game is lost. The gardener is then safe for 2.5 seconds.
Bite = fun(#{world := W, time := T}, G = #{state := playing, safe := Safe, lives := Lives, boids := Boids,
                                            round := Round, left := Left, speed := Speed, pops := Pops}) when T >= Safe ->
              [P = {X, Y}] = [P || #{id := gardener, pos := P} <- Boids],
              case [x || #{data := #{kind := heads}, dist := D} <- boids:near(W, P, 3), D =< 2.6] of
                  [] -> G;
                  _ when Lives =< 1 -> G#{lives := 0, state := lost, safe := T + 2.5, pops := [{X, Y, warm, T} | Pops]};
                  _ ->
                      [boids:remove(W, Id) || #{id := Id, group := Gr} <- Boids, Gr =/= gardener],
                      Start(W, Round + 1, 1, {Left, lists:nth(rand:uniform(2), [left, right]), 0}, Speed),
                      G#{lives := Lives - 1, safe := T + 2.5, round := Round + 1, pops := [{X, Y, warm, T} | Pops]}
              end;
          (_Tick, G) -> G
       end,
%% The key B: the next garden after a clear garden, or a new game (the
%% first garden, a score of 0 and 3 lives) after a win or a loss.
Next = fun(#{world := W, keys := Keys}, G = #{state := State, number := N}) ->
    case lists:member(b, Keys) of
        true when State =:= clear -> Plant(W, N + 1, G);
        true when State =:= won; State =:= lost -> Plant(W, 1, G#{score := 0, lives := 3});
        _ -> G
    end
end,
%% The readings, the message and the marks for the page: the leaves, and
%% a short pop where a drop hit.
Show = fun(#{time := T}, G = #{boids := Boids, number := N, score := Score, lives := Lives, state := State,
                               pops := Pops, leaves := Leaves}) ->
    Kinds = [K || #{group := segments, data := #{kind := K}} <- Boids],
    Fresh = [Pop || Pop = {_, _, _, At} <- Pops, T - At < 0.4],
    Message = case State of
        playing -> <<"Walk with the arrows, and hold A to spray the caterpillar.">>;
        clear -> <<"The garden is clear. Push B for the next garden.">>;
        won -> <<"You saved all the gardens. Push B for a new game.">>;
        lost -> <<"The caterpillar took your last life. Push B for a new game.">>
    end,
    maps:remove(boids, G#{pops := Fresh, message => Message,
                          marks => [{X, Y, leaf, R * 1.2} || {X, Y, R} <- Leaves] ++
                                   [{X, Y, C, 0.6 + (T - At) * 4} || {X, Y, C, At} <- Fresh],
                          readings => [{<<"Garden">>, iolist_to_binary([integer_to_binary(N), <<" of ">>, integer_to_binary(length(Gardens))])},
                                       {<<"Score">>, Score}, {<<"Lives">>, Lives}, {<<"Segments">>, length(Kinds)},
                                       {<<"Chains">>, length([h || heads <- Kinds])}]})
end,

%% The start: the first garden, its chain, and the gardener in the bed.
{_, Speed1, [Chain1], Stones1, Leaves1} = hd(Gardens),
{Boids1, Links1} = Chain(1, 1, element(1, Chain1), element(2, Chain1), element(3, Chain1), Speed1),
#{box => {160, 90},
  ground => grass,
  kinds => [#{name => gardener, shape => gardener, color => warm, size => 2.8},
            #{name => heads, shape => caterpillar, color => plum, size => 1.5},
            #{name => segments, shape => caterpillar, color => leaf, size => 1.5},
            #{name => drops, shape => drop, color => cool, size => 0.85}],
  obstacles => Stones1 ++ Leaves1,
  boids => [Gardener | Boids1],
  relations => Links1,
  keys => #{a => <<"Spray">>, b => <<"Go">>},
  game => #{time => 0.0, number => 1, state => playing, round => 1, score => 0, lives => 3, left => element(1, Chain1),
            safe => 0.0, reload => 0.0, speed => Speed1, leaves => Leaves1, pops => [], zones => [{3, 2, 157, 20, fur}]},
  step => [Look, Spray, Hits, Bite, Next, Show]}.
