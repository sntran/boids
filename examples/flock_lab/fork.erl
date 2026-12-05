%% Flock Lab, a fork. Puzzles for young programmers: the program of each
%% level is a list of blocks, and each block is a rule of the sheep (or
%% of the dog). Change a program, or a level, then press Run. Left and
%% Right: choose a level. A: start the level that you chose. B: show the
%% program, or the goal again.

%% The level at the start.
First = 1,
%% The levels. A program is a list of blocks {Name, Strength}: the
%% strength (1 to 5) is the weight of the rule, and the first block is
%% the first rule. The block {sees, Group, Blocks} gives other blocks
%% while a sheep sees that group. These programs win with 3 stars:
%% finish in good seconds, with blocks blocks or fewer.
Levels = {#{title => "First steps", goal => "Bring all the sheep to the pen.", program => [{flag, 3}],
            sheep => 8, start => {6, 12, 30, 78}, pens => [{136, 28, 158, 62}], time => 35, good => 22, blocks => 1, need => 8},
          #{title => "Strong and weak", goal => "Bring all the sheep to the pen, against the wind.", program => [{flag, 5}],
            sheep => 8, start => {6, 30, 50, 82}, pens => [{136, 50, 158, 84}], wind => 1.5, time => 35, good => 25,
            blocks => 1, need => 8},
          #{title => "Two teams", goal => "Bring each team to its pen, with 3 bumps or fewer.",
            program => [{flag, 3}, {space, 3}], sheep => 14, teams => true, start => {8, 30, 30, 60},
            pens => [{136, 25, 158, 65}, {2, 25, 24, 65}], time => 35, good => 26, blocks => 2, need => 14, bumps => 3},
          #{title => "One flock", goal => "Make one flock, for 3 seconds.", program => [{friends, 3}, {wander, 2}],
            sheep => 16, start => {30, 130, 15, 75}, pens => [], perception => 40, time => 40, good => 20, blocks => 2,
            flock => 3},
          #{title => "First things first", goal => "Bring 8 of 10 sheep to the pen. A sheep that goes into a rock is lost.",
            program => [{rocks, 5}, {flag, 3}], sheep => 10, start => {6, 26, 25, 65}, pens => [{136, 28, 158, 62}],
            rocks => [{60, 45, 9}, {88, 30, 7}, {88, 60, 7}, {112, 45, 7}], combine => priority, time => 40, good => 26,
            blocks => 2, need => 8},
          #{title => "When", goal => "Bring 7 of 8 sheep to the pen. The wolf catches the sheep that it touches.",
            program => [{flag, 3}, {sees, wolf, [{wolf, 5}]}], sheep => 8, start => {6, 26, 25, 65},
            pens => [{136, 28, 158, 62}], wolf => {80, 45}, perception => 18, time => 40, good => 34, blocks => 3, need => 7},
          #{title => "Follow the leader", goal => "Bring 8 of 10 sheep to the pen, past the rocks.", program => [{leader, 4}],
            sheep => 9, leader => true, start => {6, 24, 35, 55}, pens => [{136, 28, 158, 62}],
            rocks => [{70, 21, 10}, {70, 71, 10}, {104, 38, 8}],
            path => [{40, 46}, {70, 46}, {88, 50}, {104, 60}, {124, 52}, {147, 45}], time => 40, good => 28, blocks => 2,
            need => 8},
          #{title => "The dog", goal => "Bring 8 of 10 sheep to the pen. The program is for the dog.", program => [{behind, 3}],
            sheep => 10, dog => {8, 45}, perception => 20, start => {40, 70, 25, 65}, pens => [{122, 15, 158, 75}], time => 45,
            good => 28, blocks => 1, need => 8}},
Text = fun(Format, Args) -> iolist_to_binary(io_lib:format(Format, Args)) end,
Center = fun({X0, Y0, X1, Y1}) -> {(X0 + X1) / 2, (Y0 + Y1) / 2} end,
Unpenned = fun(Rows) -> [R || R <- Rows, map_get(group, R) =:= sheep, map_get(kind, map_get(data, R)) =/= penned] end,

%% The block "behind" of the dog is a rule that is a fun: go to a point
%% behind the sheep that the dog sees, on the side away from the pen (the
%% state of the dog).
Behind = fun(Dog, Near, _Seen) ->
    case [map_get(pos, N) || N <- Unpenned(Near)] of
        [] -> {0.0, 0.0};
        Points ->
            Middle = boids_vec:scale(lists:foldl(fun(P, Sum) -> boids_vec:add(P, Sum) end, {0.0, 0.0}, Points), 1 / length(Points)),
            Away = boids_vec:normalize(boids_vec:sub(Middle, map_get(state, Dog))),
            boids_steer:arrive(Dog, boids_vec:add(Middle, boids_vec:scale(Away, 5)), 4)
    end
end,
%% The blocks: each one is a rule of the library. Flag (and pen, for the
%% dog) is the center of the pen of the sheep.
Block = fun(flag, S, Flag) -> {seek, S, #{target => Flag}};
           (friends, S, _) -> {cohesion, S, #{}};
           (space, S, _) -> {separation, S, #{radius => 5}};
           (align, S, _) -> {alignment, S, #{}};
           (rocks, S, _) -> {avoid, S, #{lookahead => 1.5}};
           (wolf, S, _) -> {flee, S, #{target => {group, wolf}}};
           (leader, S, _) -> {leader, S, #{target => {related, follows}, distance => 3}};
           (wander, S, _) -> {wander, S, #{}};
           (sheep, S, _) -> {pursue, S, #{target => {group, sheep}}};
           (behind, S, _) -> {Behind, S, #{}};
           (pen, S, Flag) -> {seek, S, #{target => Flag}}
        end,
%% The rules of a program: first the rules of the level (the fence, and
%% the wind of level 2), then a rule for each block. The second part is
%% the rules of each block "sees".
Fixed = fun(#{wind := Wind}) -> [{contain, 3, #{margin => 4}}, {flow, Wind, #{field => {0, -1}}}];
           (_) -> [{contain, 3, #{margin => 4}}]
        end,
Rules = fun(L, Program, Flag) ->
    {Fixed(L) ++ [Block(Name, S, Flag) || {Name, S} <- Program],
     [{Group, Fixed(L) ++ [Block(Name, S, Flag) || {Name, S} <- Inner]} || {sees, Group, Inner} <- Program]}
end,
Size = fun(Program) -> lists:sum([case B of {sees, _, Inner} -> 1 + length(Inner); _ -> 1 end || B <- Program]) end,

%% Decide: a sheep in its pen stays in the pen. While a sheep sees the
%% group of a block "sees", it has the rules of that block. Its state is
%% {Mode, Rules, Sees, Pen}.
Sheep = fun(Seen, Boid) ->
    case map_get(state, Boid) of
        penned -> Boid;
        {Mode, Main, Sees, Pen} ->
            {X, Y} = map_get(pos, Boid),
            case Pen of
                {X0, Y0, X1, Y1} when X >= X0, X =< X1, Y >= Y0, Y =< Y1 ->
                    boids_boid:update(Boid, #{rules => [{contain, 5, #{bounds => {{X0, Y0}, {X1, Y1}}, margin => 1.5}},
                                                        {separation, 1, #{radius => 2}}],
                                              max_speed => 3, combine => sum, state => penned, data => #{kind => penned}});
                _ ->
                    Near = map_get(neighbors, Seen),
                    {Mode1, Rules1} = case [S || S = {G, _} <- Sees, [N || N <- Near, map_get(group, N) =:= G] =/= []] of
                                          [S | _] -> S;
                                          [] -> {main, Main}
                                      end,
                    case Mode1 of
                        Mode -> Boid;
                        _ -> boids_boid:update(Boid, #{rules => Rules1, state => {Mode1, Main, Sees, Pen}})
                    end
            end
    end
end,
%% The sheep of level 8 run from the dog, and stay together.
Herd = fun(L) -> [{flee, 4, #{target => {group, dog}, radius => 20}} | Fixed(L)]
                 ++ [{separation, 2, #{radius => 3}}, {cohesion, 3, #{}}, {alignment, 1, #{}}] end,
%% Sheep K of a try. In level 3, the brown team starts at the other side.
Ewe = fun(L = #{start := {X0, X1, Y0, Y1}, pens := Pens, program := Program}, Try, K) ->
    Team = case maps:is_key(teams, L) of true -> K rem 2; false -> 0 end,
    Pen = case Pens of [] -> none; _ -> lists:nth(Team + 1, Pens) end,
    Flag = case Pen of none -> {80, 45}; _ -> Center(Pen) end,
    {Main, Sees} = case maps:is_key(dog, L) of true -> {Herd(L), []}; false -> Rules(L, Program, Flag) end,
    X = X0 + rand:uniform() * (X1 - X0),
    #{id => {sheep, Try, K}, group => sheep, kind => element(Team + 1, {sheep, brown}), max_speed => 8, rules => Main,
      pos => {abs(160 * Team - X), Y0 + rand:uniform() * (Y1 - Y0)}, perception => maps:get(perception, L, 10),
      combine => maps:get(combine, L, sum), state => {main, Main, Sees, Pen}, decide => Sheep}
end,
%% The wolf of level 6 wanders in the middle, and hunts a sheep that it
%% sees. After a catch, it rests 1 second (the game tells it).
Middle = {contain, 4, #{bounds => {{50, 12}, {110, 78}}, margin => 6}},
Wolf = fun(Seen, Boid) ->
    #{rest := Rest, time := T} = map_get(game, Seen),
    Mode = case T >= Rest andalso Unpenned(map_get(neighbors, Seen)) =/= [] of true -> hunts; false -> rests end,
    case map_get(state, Boid) of
        Mode -> Boid;
        _ -> boids_boid:update(Boid, #{state => Mode, rules => case Mode of
                                                                 hunts -> [Middle, {pursue, 1.5, #{target => {group, sheep}}}];
                                                                 rests -> [Middle, {wander, 1}, {cruise, 0.5, #{speed => 4.0}}]
                                                             end})
    end
end,
%% The boids of level N: the sheep, the leader of level 7 (it follows the
%% path; each sheep has the relation follows to it), the wolf of level 6,
%% and the dog of level 8, with the program.
Boids = fun(N, Try) ->
    L = #{sheep := Count, pens := Pens, program := Program} = element(N, Levels),
    Sheep1 = [Ewe(L, Try, K) || K <- lists:seq(1, Count)],
    Fence = hd(Fixed(L)),
    Leader = [#{id => {leader, Try}, group => sheep, kind => leader, pos => {14, 45}, max_speed => 6,
                rules => [Fence, {avoid, 4, #{lookahead => 1.5}}, {follow, 2, #{path => P}}],
                state => {main, [], [], hd(Pens)}, decide => Sheep} || P <- [maps:get(path, L, none)], P =/= none],
    Wolf1 = [#{id => {wolf, Try}, group => wolf, kind => wolf, pos => P, perception => 16, max_speed => 11, combine => priority,
               rules => [Middle], state => none, decide => Wolf} || P <- [maps:get(wolf, L, none)], P =/= none],
    Dog = [#{group => dog, kind => dog, pos => P, max_speed => 12, perception => 90, state => Center(hd(Pens)),
             rules => element(1, Rules(L, Program, Center(hd(Pens))))} || P <- [maps:get(dog, L, none)], P =/= none],
    {Sheep1 ++ Leader ++ Wolf1 ++ Dog, [{map_get(id, S), follows, {leader, Try}} || S <- Sheep1, Leader =/= []]}
end,
%% The game of a try of level N at the time T, and the pens and the path
%% for the page.
NewTry = fun(N, Try, T) ->
    L = #{sheep := Count, pens := Pens} = element(N, Levels),
    Leader = length([x || true <- [maps:is_key(leader, L)]]),
    #{level => N, attempt => Try, start => T, time => T, seconds => 0.0, result => running, stars => 0, penned => 0,
      lost => 0, bumps => 0, close => [], flocks => 0, together => none, rest => 0.0, was => [], shown => none,
      code => false, chosen => N, total => Count + Leader, others => length([x || K <- [wolf, dog], maps:is_key(K, L)]),
      zones => [{X0, Y0, X1, Y1, Color, Label} || {{X0, Y0, X1, Y1}, {Color, Label}} <- lists:zip(Pens,
                  lists:sublist([{cool, <<"Pen">>}, {warm, <<"Brown pen">>}], length(Pens)))],
      marks => [{X, Y, cool, 0.6} || {X, Y} <- maps:get(path, L, [])]}
end,

%% The steps of the game, at each tick.
%% What the sheep did: in the pen, lost (in a rock, or caught by the
%% wolf), the bumps of level 3 (two sheep nearer than 1: a pair that stays
%% near is one bump), and the flocks of level 4.
Watch = fun(#{world := W, time := T}, G = #{result := running}) ->
    L = element(map_get(level, G), Levels),
    Rows = boids:snapshot(W),
    InRock = [map_get(id, R) || {X, Y, Radius} <- maps:get(rocks, L, []), R <- Unpenned(boids:near(W, {X, Y}, Radius))],
    Caught = case boids:lookup(W, {wolf, map_get(attempt, G)}) of
                 {ok, #{pos := P}} when T >= map_get(rest, G) -> [map_get(id, R) || R <- lists:sublist(Unpenned(boids:near(W, P, 2.0)), 1)];
                 _ -> []
             end,
    [boids:remove(W, Id) || Id <- InRock ++ Caught],
    Close = case maps:is_key(bumps, L) of
                true -> [{A, B} || R <- Unpenned(Rows), A <- [map_get(id, R)], Other <- Unpenned(boids:near(W, map_get(pos, R), 1.0)),
                                   B <- [map_get(id, Other)], A < B];
                false -> []
            end,
    Flocks = case maps:is_key(flock, L) of true -> length(boids:flocks(W, 14)); false -> 0 end,
    G#{time := T, seconds := T - map_get(start, G), close := Close, flocks := Flocks,
       penned := length([x || penned <- [map_get(kind, map_get(data, R)) || R <- Rows]]),
       lost := map_get(total, G) + map_get(others, G) - length(Rows) + length(InRock ++ Caught),
       bumps := map_get(bumps, G) + length(Close -- map_get(close, G)),
       rest := case Caught of [] -> map_get(rest, G); _ -> T + 1.0 end,
       together := case {Flocks, map_get(together, G)} of {1, none} -> T; {1, Since} -> Since; _ -> none end};
(_Tick, G) -> G
end,
%% The result: a win, with its stars (1, one more for good seconds, and
%% one more for blocks blocks or fewer), or a loss with a reason. Then the
%% time of the world stops.
Judge = fun(#{world := W, time := T}, G = #{result := running}) ->
    L = element(map_get(level, G), Levels),
    Seconds = map_get(seconds, G),
    Need = maps:get(need, L, 0),
    Penned = map_get(penned, G),
    Flock = maps:get(flock, L, 0),
    Over = if
               map_get(bumps, G) > map_get(bumps, L) -> "Too many bumps. Try a block that keeps the sheep apart.";
               Need > 0, Penned >= Need -> won;
               is_number(map_get(together, G)), T - map_get(together, G) >= Flock -> won;
               map_get(total, G) - map_get(lost, G) < Need -> "Too many sheep are lost. Look at your blocks again.";
               Seconds < map_get(time, L) -> running;
               Need =:= 0 -> "Time is up. The sheep are not one flock yet.";
               true -> Text("Time is up. ~b of ~b sheep are in the pen.", [Penned, Need])
           end,
    case Over of
        running -> G;
        won -> boids:set_time_scale(W, 0.0),
               G#{result := won, code := false, chosen := map_get(level, G) rem 8 + 1, stars := 1 + length([x || Seconds =< map_get(good, L)] ++ [x || Size(map_get(program, L)) =< map_get(blocks, L)])};
        Reason -> boids:set_time_scale(W, 0.0), G#{result := Reason, code := false}
    end;
(_Tick, G) -> G
end,
%% Left and Right: choose the level before or after. A: start the level
%% that you chose: a new try clears the world, then adds the rocks and the
%% boids. B: show the program in the message, or the goal again.
Begin = fun(W, N, T, Try) ->
    [boids:remove(W, map_get(id, R)) || R <- boids:snapshot(W)],
    [boids:remove_obstacle(W, Id) || #{id := Id} <- boids:obstacles(W)],
    [boids:set_obstacle(W, {rock, K}, {X, Y}, R) || {K, {X, Y, R}} <- lists:enumerate(0, maps:get(rocks, element(N, Levels), []))],
    {Boids1, Follows} = Boids(N, Try),
    [{ok, _} = boids:add(W, B) || B <- Boids1],
    [boids:relate(W, From, follows, To) || {From, follows, To} <- Follows],
    boids:set_time_scale(W, 1.0),
    NewTry(N, Try, T)
end,
Press = fun(#{world := W, time := T}, G = #{chosen := C, attempt := Try}, Pressed) ->
    case [K || K <- [left, right, a, b], lists:member(K, Pressed)] of
        [left | _] -> G#{chosen := (C + 6) rem 8 + 1, code := false};
        [right | _] -> G#{chosen := C rem 8 + 1, code := false};
        [a | _] -> Begin(W, C, T, Try + 1);
        [b | _] -> G#{code := not map_get(code, G)};
        [] -> G
    end
end,
Keys = fun(Tick, G) ->
    Down = map_get(keys, Tick),
    case Down =:= map_get(was, G) of
        true -> G;
        false -> (Press(Tick, G, Down -- map_get(was, G)))#{was := Down}
    end
end,
%% The program as text: "flag 3, when I see a wolf (wolf 5)".
Plain = fun(Blocks) -> lists:join(", ", [io_lib:format("~s ~p", [Name, S]) || {Name, S} <- Blocks]) end,
Words = fun(Program) ->
    lists:join(", ", [case B of {sees, Group, Inner} -> ["when I see a ", atom_to_list(Group), " (", Plain(Inner), ")"];
                                _ -> Plain([B]) end || B <- Program])
end,
%% The message of the program, of the level that you chose, or of the
%% result. After a win, the next level is the chosen level.
Goal = fun(N) -> #{title := Title, goal := Goal1} = element(N, Levels), [Text("Level ~b: ~s. ", [N, Title]), Goal1] end,
Say = fun(#{level := N}, true) ->
             #{program := Program, blocks := Blocks} = element(N, Levels),
             [Text("The program of level ~b: ", [N]), Words(Program), Text(". Number of blocks: ~b. With ~b or fewer, you get a star. B: the goal.",
                                                                          [Size(Program), Blocks])];
         (G = #{level := N, result := Result, chosen := C}, false) ->
             #{program := Program, good := Good, blocks := Blocks} = element(N, Levels),
             case {Result, C} of
                 {running, N} -> [Goal(N), " Left, Right: choose a level. A: start again. B: the program."];
                 {won, _} when C =:= N rem 8 + 1 ->
                     [Text("~b of 3 stars. ", [map_get(stars, G)]), [Text("Try to finish in ~b seconds. ", [Good]) || map_get(seconds, G) > Good],
                      ["Use fewer blocks. " || Size(Program) > Blocks], "A: the next level. Left: this level again."];
                 {won, _} -> [Goal(C), " A: start this level."];
                 {_, N} -> [Result, " Change the program, then press Run. A: start again."];
                 _ -> [Goal(C), " A: start this level."]
             end
      end,
%% The page: the readings, and the message when it changes.
Labels = [<<"Level">>, <<"Time">>, <<"In the pen">>, <<"Lost">>, <<"Bumps">>, <<"Flocks">>, <<"Stars">>],
View = fun(_Tick, G = #{level := N, result := Result, code := Code, chosen := C}) ->
    G1 = case {N, Result, Code, C} =:= map_get(shown, G) of
             true -> G;
             false -> G#{shown := {N, Result, Code, C}, message => iolist_to_binary(Say(G, Code))}
         end,
    G1#{readings => lists:zip(Labels, [N, trunc(map_get(seconds, G)) | [map_get(K, G) || K <- [penned, lost, bumps, flocks, stars]]])}
end,

{Start, Follows} = Boids(First, 0),
#{box => {160, 90},
  ground => grass,
  kinds => [#{name => sheep, shape => sheep, color => wool, size => 1.8},
            #{name => penned, shape => sheep, color => gold, size => 1.8},
            #{name => brown, shape => sheep, color => fur, size => 1.8},
            #{name => leader, shape => sheep, color => plum, size => 2.0},
            #{name => wolf, shape => wolf, color => rock, size => 2.6},
            #{name => dog, shape => dog, color => fur, size => 2.2}],
  obstacles => maps:get(rocks, element(First, Levels), []),
  boids => Start,
  relations => Follows,
  keys => #{a => <<"Again">>, b => <<"Program">>},
  game => NewTry(First, 0, 0.0),
  step => [Watch, Judge, Keys, View]}.
