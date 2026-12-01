%% Hedge Run, a fork. You are a mouse in a maze of hedges: eat all the
%% seeds. Four cats hunt you, each in its own way. After a berry, the
%% cats run from you, and you can send a cat back to its den. Run with
%% the arrows. Change a rule or a weight, then press Run.

%% The maze: # is a hedge, . a seed, o a berry, M the nest of the mouse,
%% and T, A, P and W the dens of the tracker, the ambusher, the prowler
%% and the warden. The first row of the text is the top of the world.
Cell = 6.0,
Rows = ["###########################",
        "#T.......................A#",
        "#.###.#####.###.#####.###.#",
        "#o#...#...#.....#...#...#o#",
        "#.#.###.#.###.###.#.###.#.#",
        "#...#...#.........#...#...#",
        "#.###.#####.#.#.#####.###.#",
        "#.###.......#M#.......###.#",
        "#.###.#####.#.#.#####.###.#",
        "#...#...#.........#...#...#",
        "#.#.###.#.###.###.#.###.#.#",
        "#o#...#...#.....#...#...#o#",
        "#.###.#####.###.#####.###.#",
        "#W.......................P#",
        "###########################"],
Top = length(Rows) - 1,
Hedges = boids_grid:from_rows(lists:reverse([[case C of $# -> $#; _ -> $. end || C <- Row] || Row <- Rows]),
                              #{cell_size => Cell}),
Cells = fun(Chars) -> [{I, Top - J} || {J, Row} <- lists:enumerate(0, Rows),
                                       {I, C} <- lists:enumerate(0, Row), lists:member(C, Chars)] end,
Center = fun({I, J}) -> {(I + 0.5) * Cell, (J + 0.5) * Cell} end,
CellOf = fun({X, Y}) -> {floor(X / Cell), floor(Y / Cell)} end,
Open = fun(C) -> not boids_grid:blocked(Hedges, C) end,
Dirs = #{left => {-1, 0}, right => {1, 0}, up => {0, 1}, down => {0, -1}},
Next = fun({I, J}, D) -> {DI, DJ} = maps:get(D, Dirs), {I + DI, J + DJ} end,
Back = #{left => right, right => left, up => down, down => up},
[Nest] = Cells("M"),
Dens = #{tracker => hd(Cells("T")), ambusher => hd(Cells("A")), prowler => hd(Cells("P")), warden => hd(Cells("W"))},

%% The loop of the warden, and the fields that do not move: to each den,
%% and to the cells of the loop.
Corners = [{1, 1}, {1, 13}, {25, 13}, {25, 1}],
Loop = [Center(C) || C <- Corners],
Sign = fun(N) when N < 0 -> -1; (_) -> 1 end,
Beat = lists:usort([{I, J} || {{I0, J0}, {I1, J1}} <- lists:zip(Corners, tl(Corners) ++ [hd(Corners)]),
                              I <- lists:seq(I0, I1, Sign(I1 - I0)), J <- lists:seq(J0, J1, Sign(J1 - J0))]),
Fields = maps:from_list([{beat, boids_field:new(Hedges, Beat)} |
                         [{{den, K}, boids_field:new(Hedges, [D])} || {K, D} <- maps:to_list(Dens)]]),

%% The mouse. Its force is a rule of its own: along the path at its
%% speed, back to the middle of the path, and a stop before a hedge.
Clamp = fun(V, Most) -> max(-Most, min(Most, V)) end,
Run = fun(_Pos, undefined, _Speed) -> {0.0, 0.0};
         ({X, Y} = Pos, Dir, Speed) ->
              C = CellOf(Pos),
              {CX, CY} = Center(C),
              {DI, DJ} = maps:get(Dir, Dirs),
              Along = case Open(Next(C, Dir)) of
                          true -> Speed;
                          false -> Clamp(((CX - X) * DI + (CY - Y) * DJ) * 6.0, Speed)
                      end,
              {DI * Along + case DI of 0 -> Clamp((CX - X) * 6.0, Speed); _ -> 0.0 end,
               DJ * Along + case DJ of 0 -> Clamp((CY - Y) * 6.0, Speed); _ -> 0.0 end}
      end,
Legs = fun(#{pos := Pos, vel := Vel, state := #{dir := Dir}}, _Near, #{dt := Dt}) ->
               boids_vec:scale(boids_vec:sub(Run(Pos, Dir, 13.0), Vel), 1 / max(Dt, 0.02))
       end,
%% Decide: the last arrow that the person pressed. The mouse turns back
%% at once, and to a side at the next crossing.
Turn = fun(#{keys := Keys, dt := Dt}, Boid = #{pos := Pos, state := #{dir := Dir, want := Want0}}) ->
               Want = case [K || K <- Keys, maps:is_key(K, Dirs)] of [] -> Want0; Down -> lists:last(Down) end,
               C = CellOf(Pos),
               {CX, CY} = Center(C),
               Off = case Dir of _ when Dir =:= left; Dir =:= right -> abs(element(1, Pos) - CX); _ -> abs(element(2, Pos) - CY) end,
               New = if Want =:= undefined; Want =:= Dir -> Dir;
                        Dir =/= undefined, Want =:= map_get(Dir, Back) -> Want;
                        true -> case Open(Next(C, Want)) of
                                    false -> Dir;
                                    true when Dir =:= undefined; Off =< max(1.8, 13.0 * Dt) -> Want;
                                    true -> Dir
                                end
                     end,
               Angle = maps:get(New, #{right => 0.0, up => math:pi() / 2, left => math:pi(), down => -math:pi() / 2}, 0.0),
               Boid#{state := #{dir => New, want => Want}, data := #{kind => mouse, dir => New, angle => Angle}}
       end,
Mouse = #{kind => mouse, id => mouse, group => mouse, pos => Center(Nest), perception => 1.0, max_speed => 13.0,
          max_force => 600, walkable => {named, hedges}, rules => [{Legs, 1.0}],
          state => #{dir => undefined, want => undefined}, decide => Turn},

%% The cats. The mode of a cat gives its rules and its speed.
Wander = #{distance => 4.0, radius => 2.0, jitter => 3.0},
Speeds = #{tracker => 11.0, ambusher => 11.0, prowler => 9.5, warden => 9.0},
Smell = #{tracker => scent, ambusher => ahead},
Rules = fun(scent, K) -> {[{flow, 4.0, #{field => {named, map_get(K, Smell)}, predict => 0.2}}], map_get(K, Speeds)};
           (roam, K) -> {[{flow, 4.0, #{field => {named, map_get(K, Smell)}, predict => 0.2}},
                          {wander, 2.0, Wander}, {walls, 1.5, #{margin => 3.0}}], map_get(K, Speeds) * 0.8};
           (wander, K) -> {[{wander, 2.0, Wander}, {walls, 1.5, #{margin => 3.0}}], map_get(K, Speeds)};
           (chase, _) -> {[{pursue, 4.0, #{target => {boid, mouse}}}, {walls, 1.0, #{margin => 3.0}}], 12.0};
           (patrol, K) -> {[{follow, 4.0, #{path => Loop, loop => true, ahead => 4.0, predict => 0.3}}], map_get(K, Speeds)};
           (back, K) -> {[{flow, 4.0, #{field => {named, beat}}}], map_get(K, Speeds)};
           (flee, _) -> {[{evade, 4.0, #{target => {boid, mouse}}}, {wander, 1.0, Wander}, {walls, 1.5, #{margin => 3.0}}], 7.0};
           (home, K) -> {[{flow, 4.0, #{field => {named, {den, K}}}}], 20.0}
        end,
%% A cat sees the mouse near it, with no hedge between them. With Front,
%% only in front of the cat, or very near.
Sees = fun(#{neighbors := Near, grids := #{hedges := G}}, #{pos := Pos, vel := Vel}, Far, Front) ->
               case [N || N = #{group := mouse} <- Near] of
                   [#{pos := At, dist := D}] when D =< Far ->
                       Speed = boids_vec:norm(Vel),
                       boids_grid:hit(G, Pos, At) =:= none andalso
                           (not Front orelse D < 9.0 orelse Speed < 0.5 orelse
                            boids_vec:dot(Vel, boids_vec:sub(At, Pos)) / (Speed * D) >= 0.25);
                   _ -> false
               end
       end,
%% Decide: the mode of the cat. The game tells it when the mouse ate a
%% berry (fright), and when the mouse sent it back to its den (home).
Hunt = fun(Seen = #{game := Game, fields := Fs}, Boid = #{pos := Pos, data := #{cat := K, mode := Mode}}) ->
               New = case {maps:is_key(K, maps:get(home, Game, #{})), maps:get(fright, Game, 0) > 0, K} of
                         {true, _, _} -> home;
                         {_, true, _} -> flee;
                         {_, _, _} when K =:= tracker; K =:= ambusher ->
                             case maps:get(map_get(K, Smell), Fs, undefined) of
                                 undefined -> scent;
                                 F -> case boids_field:has_way(F, Pos) of true -> scent; false -> roam end
                             end;
                         {_, _, prowler} ->
                             case Sees(Seen, Boid, 24.0, false) of true -> chase; false -> wander end;
                         {_, _, warden} ->
                             case {Sees(Seen, Boid, 42.0, Mode =/= chase), Mode} of
                                 {true, _} -> chase;
                                 {false, chase} -> back;
                                 {false, back} ->
                                     case boids_field:distance(maps:get(beat, Fs), Pos) < 0.5 of true -> patrol; false -> back end;
                                 {false, _} -> patrol
                             end
                     end,
               case New of
                   Mode -> Boid;
                   _ ->
                       {R, Speed} = Rules(New, K),
                       Look = case New of flee -> afraid; home -> home; _ -> K end,
                       %% The size 1 shows a cat that chases the mouse.
                       Size = case New of chase -> 1; _ -> 0 end,
                       boids_boid:update(Boid, #{rules => R, max_speed => Speed,
                                                 data => #{kind => Look, cat => K, mode => New, size => Size}})
               end
       end,
Cat = fun(K, Mode) ->
              {R, Speed} = Rules(Mode, K),
              #{kind => K, id => {cat, K}, group => cats, pos => Center(map_get(K, Dens)),
                perception => case K of warden -> 42.0; _ -> 24.0 end, max_speed => Speed, max_force => 80,
                walkable => {named, hedges}, rules => R, data => #{kind => K, cat => K, mode => Mode}, decide => Hunt}
      end,

%% The steps of the game, at each tick.
%% The seeds and the berries for the page, made again only when they change.
Marks = fun(Seeds, Berries) ->
                [{X, Y, gold, 0.55} || {X, Y} <- [Center(S) || S <- Seeds]]
                    ++ [{X, Y, warm, 1.2} || {X, Y} <- [Center(B) || B <- Berries]]
        end,
%% Eat: the mouse eats the seed or the berry of its cell.
Eat = fun(_Tick, G = #{mouse := C, seeds := Seeds, berries := Berries}) ->
              case {lists:member(C, Seeds), lists:member(C, Berries)} of
                  {true, _} -> G#{seeds := Seeds -- [C], marks := Marks(Seeds -- [C], Berries)};
                  {_, true} -> G#{berries := Berries -- [C], fright := 6.0, marks := Marks(Seeds, Berries -- [C])};
                  _ -> G
              end
      end,
%% The fields that move: to the cell of the mouse (the tracker), and to
%% the cell 4 cells in front of it (the ambusher), each with a limit, the
%% nose of its cat. A field is made again only when its goal changes.
Ahead = fun Ahead(C, _D, 0) -> C;
            Ahead(C, undefined, _N) -> C;
            Ahead(C, D, N) ->
                case Open(Next(C, D)) of
                    true -> Ahead(Next(C, D), D, N - 1);
                    false ->
                        case [T || T <- maps:keys(Dirs), T =/= D, T =/= map_get(D, Back), Open(Next(C, T))] of
                            [T] -> Ahead(Next(C, T), T, N - 1);
                            _ -> C
                        end
                end
        end,
Smells = fun(#{world := W}, G = #{mouse := C, dir := D, goals := Goals}) ->
                 Goals1 = #{scent => C, ahead => Ahead(C, D, 4)},
                 [boids:set_field(W, Name, boids_field:new(Hedges, [Goal], #{limit => Limit}))
                  || {Name, Limit} <- [{scent, 16}, {ahead, 12}],
                     Goal <- [map_get(Name, Goals1)], Goal =/= maps:get(Name, Goals, none)],
                 G#{goals := Goals1}
         end,
%% A cat at the mouse: a cat that runs goes home, and another cat catches
%% the mouse. After a catch, all go back to their places.
Catch = fun(#{world := W, time := T}, G = #{home := Home, lives := Lives, grace := Grace}) ->
                Boids = boids:snapshot(W),
                [#{pos := At}] = [B || B = #{group := mouse} <- Boids],
                Near = [B || B = #{group := cats, pos := P} <- Boids, boids_vec:dist(P, At) =< 3.4],
                Sent = maps:from_list([{K, T + 5.0} || #{data := #{cat := K, mode := flee}} <- Near]),
                Caught = T >= Grace andalso [R || R = #{data := #{mode := M}} <- Near, M =/= flee, M =/= home] =/= [],
                Home1 = maps:filter(fun(_K, Until) -> Until > T end, maps:merge(Home, Sent)),
                case Caught of
                    true ->
                        boids:update(W, mouse, #{pos => Center(Nest), vel => {0.0, 0.0},
                                                 state => #{dir => undefined, want => undefined}}),
                        [boids:update(W, {cat, K}, #{pos => Center(D), vel => {0.0, 0.0}}) || {K, D} <- maps:to_list(Dens)],
                        G#{lives := Lives - 1, home := #{}, fright := 0.0, grace := T + 1.0};
                    false ->
                        G#{home := Home1}
                end
        end,
%% The end: all the seeds, or no life. The readings for the page.
End = fun(#{world := W, dt := Dt}, G = #{seeds := Seeds, lives := Lives, fright := Fright}) ->
              Phase = if Seeds =:= [] -> won; Lives =< 0 -> lost; true -> play end,
              Phase =/= play andalso boids:set_time_scale(W, 0.0),
              G#{fright := max(0.0, Fright - Dt),
                 message => case Phase of
                                won -> <<"You ate all the seeds. The cats go hungry today.">>;
                                lost -> <<"The cats caught you 3 times.">>;
                                play when Fright > 0 -> <<"The cats are afraid of you: catch them before the berry ends.">>;
                                play -> <<"Eat all the seeds of the maze.">>
                            end,
                 readings => [{<<"Seeds">>, length(Seeds)}, {<<"Lives">>, Lives}, {<<"Berry">>, ceil(Fright)}]}
      end,
%% Where the mouse is: its cell and its direction, for the other steps.
Where = fun(#{world := W}, G) ->
                {ok, #{pos := Pos, data := Data}} = boids:lookup(W, mouse),
                G#{mouse := CellOf(Pos), dir := maps:get(dir, Data, undefined)}
        end,

#{box => {27 * Cell, 15 * Cell},
  ground => grass,
  grids => #{hedges => Hedges},
  fields => Fields,
  paths => [Loop],
  kinds => [#{name => mouse, shape => mouse, color => fur, size => 2.8},
            #{name => tracker, shape => cat, color => warm, size => 3.8},
            #{name => ambusher, shape => cat, color => plum, size => 3.8},
            #{name => prowler, shape => cat, color => gold, size => 3.8},
            #{name => warden, shape => cat, color => cool, size => 3.8},
            #{name => afraid, shape => cat, color => rock, size => 3.6},
            #{name => home, shape => cat, color => rock, size => 3.2}],
  boids => [Mouse, Cat(tracker, scent), Cat(ambusher, scent), Cat(prowler, wander), Cat(warden, back)],
  game => #{seeds => Cells("."), berries => Cells("o"), marks => Marks(Cells("."), Cells("o")), lives => 3,
            fright => 0.0, home => #{}, grace => 0.0, mouse => Nest, dir => undefined, goals => #{}},
  step => [Where, Eat, Smells, Catch, End]}.
