%% Hill Fort, a fork. Squads of tanks come in waves through a maze of
%% hexagons to the keep of your fort. Left and right turn your tank, up
%% and down drive it, and A shoots. A shell breaks timber, and stone at
%% the second hit. The squads shoot the walls on their way, then the
%% keep. One player (the game has two). Change a weight, then press Run.

Cell = 6.0,
%% The map, the top row first: . ground, # rock, t timber (1 hit), s stone
%% (2 hits), ~ water, K the keep, P your tank, E the camp of the enemy.
Rows = [
    "........t........s..#.....",
    "........t........s..#.....",
    ".....####..#~~#..####...E.",
    ".....#.....#~~#...........",
    "###ss#.....#~~#...........",
    ".....#..#ss#~~####..#.....",
    "...P.t..t...~~...s..t..t..",
    "#t...t..t........s..t.....",
    "#Kt..t###......tt###t...E.",
    "#t...t..t........s..t.....",
    ".....t..t...~~...s..t..t..",
    ".....#..#ss#~~####..#.....",
    "###ss#.....#~~#...........",
    ".....#.....#~~#...........",
    ".....####..#~~#..####...E.",
    "........t........s..#.....",
    "........t........s..#....."],
%% The waves: the squads of each wave. ram goes to the fort, flank goes
%% around the middle, and hunt hunts your tank.
Plan = [[ram, ram], [ram, flank, flank], [hunt, ram, flank], [flank, hunt, ram, flank], [ram, hunt, flank, hunt]],

%% The cells of some characters, {Column, Row}, the row 0 at the bottom.
Cells = fun(Chars) ->
    [{I, J} || {J, Row} <- lists:enumerate(0, lists:reverse(Rows)), {I, C} <- lists:enumerate(0, Row), lists:member(C, Chars)]
end,
%% A grid of pointy hexagons, with the cells of some characters blocked.
Grid = fun(Blocked) ->
    boids_grid:from_rows([[case lists:member(C, Blocked) of true -> $#; false -> $. end || C <- Row] || Row <- lists:reverse(Rows)],
                         #{cell_size => Cell, shape => {hex, pointy, odd}})
end,
%% The grids. land: tanks do not go into walls, rock, water or the keep.
%% shots: a shell flies over water. costs: a way of the enemy goes through
%% a wall at a cost, about the time to break it (timber 4, stone 7).
%% Flank(Costs): the middle costs 5 more, for the squads that go around.
Land = Grid("ts#~K"),
Costs = lists:foldl(fun({C, Cost}, G) -> boids_grid:set_cost(G, Cells([C]), Cost) end, Grid(""),
                    [{$t, 4}, {$s, 7}, {$#, blocked}, {$~, blocked}, {$K, blocked}]),
Middle = [C || C = {I, J} <- Cells(".tsPE"), I >= 5, I =< 21, J >= 5, J =< 11],
Flank = fun(G) -> lists:foldl(fun(C, F) -> boids_grid:set_cost(F, [C], boids_grid:cost(G, C) + 5) end, G, Middle) end,
Center = fun(C) -> boids_grid:center(Land, C) end,
[Keep] = Cells("K"),
[Start] = Cells("P"),
[Low, Mid, High] = Cells("E"),
KeepAt = Center(Keep),
%% The goals of the fields: the cells around the keep that are not rock.
Hex = boids_hex:layout(pointy, odd, Cell, {0.0, 0.0}),
Goals = [C || C <- boids_hex:neighbors(Hex, Keep), not boids_grid:blocked(Costs, C)],
Dir = fun(A) -> {math:cos(A), math:sin(A)} end,
Wrap = fun(A) -> math:atan2(math:sin(A), math:cos(A)) end,
Has = fun(Key, Keys, Value) -> case lists:member(Key, Keys) of true -> Value; false -> 0.0 end end,
%% The cell behind the point where a line meets a wall.
Wall = fun(G, {At, N}) -> boids_grid:cell(G, boids_vec:add(At, boids_vec:scale(N, 0.5))); (_, _) -> none end,

%% Your tank. Its rule is a fun: up drives it forward, down back.
Tracks = fun(#{vel := V, data := #{heading := H}}, _Near, #{keys := Keys, dt := Dt}) ->
    Want = boids_vec:scale(Dir(H), Has(up, Keys, 11.0) - Has(down, Keys, 6.0)),
    boids_vec:scale(boids_vec:sub(Want, V), 1 / max(Dt, 0.02))
end,
%% Decide: left and right turn the tank. The game tells its armor: at 0
%% the tank is a wreck, and later a new tank comes at the start. Its size
%% on the page is its armor, and 4 more while it is safe.
Driver = fun(#{keys := Keys, dt := Dt, game := #{armor := Armor, safe := Safe, time := T}}, B = #{group := Group, data := D}) ->
    case {Group, Armor} of
        {player, 0} -> boids_boid:update(B, #{group => wreck, rules => [], vel => {0.0, 0.0}, data => D#{kind => wreck, size => 0}});
        {player, _} ->
            H = Wrap(maps:get(heading, D) + (Has(left, Keys, 2.8) - Has(right, Keys, 2.8)) * Dt),
            B#{data := D#{heading := H, angle => H, size => Armor + case T < Safe of true -> 4; false -> 0 end}};
        {wreck, 0} -> B;
        _ -> boids_boid:update(B, #{group => player, rules => [{Tracks, 1.0}], pos => Center(Start), vel => {0.0, 0.0},
                                    data => D#{kind => player, heading => 0.0}})
    end
end,

%% The rules of a tank of the enemy in each mode. lead: the leader follows
%% the field of its squad. follow: the other tanks follow the leader.
%% rejoin: a tank that does not see its leader follows the field. chase:
%% a squad that hunts chases your tank when it sees it. breach: at a wall,
%% the field pushes the tank to the wall (no rule walls), and it shoots.
Walls = {walls, 1.0, #{margin => 2.5}},
Apart = fun(W, R) -> {separation, W, #{radius => R, groups => [enemies]}} end,
Flow = fun(W, F) -> {flow, W, #{field => {named, F}}} end,
Rules = fun(lead, F) -> [Flow(3.0, F), {separation, 1.5, #{radius => 5.0}}, Walls];
           (follow, F) -> [{leader, 3.0, #{target => {related, follows}, distance => 4.0, slow_radius => 2.0}}, Apart(2.0, 4.5), Flow(0.5, F), Walls];
           (rejoin, F) -> [Flow(3.0, F), Apart(2.0, 4.5), Walls];
           (chase, _) -> [{pursue, 3.0, #{target => {boid, player}}}, Apart(1.5, 5.0), Walls];
           (breach, F) -> [Flow(1.0, F), Apart(1.5, 4.5)]
        end,
%% The leader is slower: the other tanks keep up with it.
Speed = fun(lead) -> 7.0; (follow) -> 9.1 end,
%% The wall in front of a tank: a wall next to its cell, 60 degrees or
%% less from the way of the field, with a cost to the fort of not much
%% more than here. Rock has no cost in a field: no shot breaks it.
Ahead = fun(L, F, Pos) ->
    Own = boids_grid:cell(L, Pos),
    case {boids_field:direction(F, Pos), boids_field:distance(F, Center(Own))} of
        {{DX, DY}, Here} when DX * DX + DY * DY > 0, is_number(Here) ->
            case [{Cos, C} || C <- boids_hex:neighbors(Hex, Own), boids_grid:blocked(L, C), boids_field:distance(F, Center(C)) < Here + 12,
                              To <- [boids_vec:sub(Center(C), Pos)], boids_vec:norm(To) =< 4.5,
                              Cos <- [boids_vec:dot(To, {DX, DY}) / boids_vec:norm(To)], Cos >= 0.5] of
                [] -> none;
                Fronts -> element(2, lists:max(Fronts))
            end;
        _ -> none
    end
end,
%% Decide: the mode and the turret. The game tells the leader and the
%% field of each squad. The turret turns to your tank when it sees it,
%% else to the wall in front, else to the keep. On its target, it fires.
Enemy = fun(#{neighbors := Near, dt := Dt, grids := #{land := L}, fields := Fs, game := #{squads := Squads, hurt := Hurt}},
            B = #{id := Id, pos := Pos, vel := {VX, VY}, data := D = #{squad := S, kind := Kind, aim := Aim}}) ->
    {Leader, _, Field} = maps:get(S, Squads, {Id, Kind, maps:get(field, D)}),
    Role = case Leader of Id -> lead; _ -> follow end,
    Clear = fun(At) -> boids_grid:hit(L, Pos, At) =:= none end,
    Prey = [P || P = #{group := player, pos := At} <- Near, Clear(At)],
    Front = case maps:find(Field, Fs) of {ok, F} when Kind =/= hunt; Prey =:= [] -> Ahead(L, F, Pos); _ -> none end,
    Mode = if Kind =:= hunt, Prey =/= [] -> chase;
              Front =/= none -> breach;
              Role =:= lead -> lead;
              true -> case [x || #{id := Lid, pos := At} <- Near, Lid =:= Leader, Clear(At)] of [] -> rejoin; _ -> follow end
           end,
    Target = case {Prey, Front} of
        {[#{dist := Dist, offset := O} | _], _} when Dist =< 24.0 -> O;
        {_, none} -> case boids_vec:dist(Pos, KeepAt) < 28 andalso Wall(L, boids_grid:hit(L, Pos, KeepAt)) =:= Keep of
                         true -> boids_vec:sub(KeepAt, Pos); false -> none end;
        {_, C} -> boids_vec:sub(Center(C), Pos)
    end,
    Want = case Target of {X, Y} -> math:atan2(Y, X); none when VX * VX + VY * VY > 0.25 -> math:atan2(VY, VX); none -> Aim end,
    Turn = Wrap(Aim + max(min(Wrap(Want - Aim), 3.0 * Dt), -3.0 * Dt)),
    Data = D#{mode := Mode, role := Role, field := Field, aim := Turn, angle => Turn, fire => Target =/= none andalso abs(Wrap(Want - Turn)) < 0.12,
              size => case {Role, lists:member(Id, Hurt)} of {follow, _} -> 0; {lead, false} -> 1; {lead, true} -> 2 end},
    case maps:with([mode, role, field], Data) =:= maps:with([mode, role, field], D) of
        true -> B#{data := Data};
        false -> boids_boid:update(B, #{rules => Rules(Mode, Field), max_speed => Speed(Role), data => Data})
    end
end,
Tank = fun(Id = {enemy, S, K}, Kind, Pos, Field) ->
    Role = case K of 0 -> lead; _ -> follow end,
    #{id => Id, group => enemies, pos => Pos, vel => {-1.0, 0.0}, perception => 24.0, search => 3, max_speed => Speed(Role),
      max_force => 30, walkable => {named, land}, rules => Rules(Role, Field), decide => Enemy,
      data => #{kind => Kind, squad => S, role => Role, mode => Role, field => Field, aim => 3.14}}
end,

%% The steps of the game, at each tick.
%% Look: the time, and the boids for the other steps.
Look = fun(#{world := W, time := T}, G) -> G#{time := T, boids => boids:snapshot(W)} end,
%% Strike: a shell hits a wall. A shell of the enemy takes a hit from the
%% keep. Stone cracks (it then costs as timber), and timber breaks: its
%% cell is open in each grid, and the fields are made again.
Strike = fun(W, Cell1, Kind, G = #{fort := Fort}) ->
    {ok, C} = boids:grid(W, costs),
    case boids_grid:cost(C, Cell1) of
        _ when Cell1 =:= Keep, Kind =:= shell -> G#{fort := Fort - 1};
        infinity -> G;
        Cost when Cost > 5 -> boids:set_grid(W, costs, boids_grid:set_cost(C, [Cell1], 4)), G;
        Cost when Cost > 1.5 ->
            [boids:set_grid(W, Name, boids_grid:set_cost(element(2, boids:grid(W, Name)), [Cell1], 1)) || Name <- [land, shots]],
            Open = boids_grid:set_cost(C, [Cell1], 1),
            boids:set_grid(W, costs, Open),
            boids:set_field(W, fort, boids_field:new(Open, Goals)),
            boids:set_field(W, flank, boids_field:new(Flank(Open), Goals)),
            G#{hunted := {none, 0.0}};
        _ -> G
    end
end,
%% Back: a new tank 2.5 seconds after a wreck, while you have tanks.
Back = fun(#{time := T}, G = #{back := At}) when T >= At -> G#{armor := 3, safe := T + 2.0, back := never}; (_, G) -> G end,
%% Fire: your tank shoots each 0.45 seconds while A is down, a tank of the
%% enemy each 2.4 seconds while its turret is on a target. A shell flies
%% in a line, and a wall just in front of the gun takes it at once.
Fire = fun(#{world := W, keys := Keys, time := T}, G0 = #{boids := Boids, reload := Reload}) ->
    {ok, Shots} = boids:grid(W, shots),
    Shoot = fun(Kind, Pos, Angle, V, Life, G) ->
        Gun = boids_vec:add(Pos, boids_vec:scale(Dir(Angle), 2.6)),
        case Wall(Shots, boids_grid:hit(Shots, Pos, Gun)) of
            none -> boids:add(W, #{group => shells, pos => Gun, vel => boids_vec:scale(Dir(Angle), V), min_speed => V, max_speed => V,
                                   perception => 1.0, rules => [], data => #{kind => Kind, from => Gun, until => T + Life}}), G;
            Cell1 -> Strike(W, Cell1, Kind, G)
        end
    end,
    G1 = case {lists:member(a, Keys) andalso T >= Reload, [B || B = #{group := player} <- Boids]} of
        {true, [#{pos := P, data := #{heading := H}}]} -> (Shoot(shot, P, H, 40.0, 1.4, G0))#{reload := T + 0.45};
        _ -> G0
    end,
    lists:foldl(fun(#{id := Id, pos := P, data := #{aim := A}}, G = #{reloads := R}) ->
        case T >= maps:get(Id, R, 0.0) of true -> (Shoot(shell, P, A, 26.0, 1.6, G))#{reloads := R#{Id => T + 2.4}}; false -> G end
    end, G1, [B || B = #{group := enemies, data := #{fire := true}} <- Boids])
end,
%% Hits: a shell that passes near a tank of the other side hits it, else
%% a wall on its way takes it, else it flies until its time ends. A
%% leader takes 2 hits. Your tank is safe for 2 seconds after a hit.
Hit = fun(_W, #{group := player}, G = #{time := T, safe := Safe, armor := A, tanks := N}) ->
              if A =:= 0; T < Safe -> G;
                 A > 1 -> G#{armor := A - 1, safe := T + 2.0};
                 true -> G#{armor := 0, tanks := N - 1, back := case N > 1 of true -> T + 2.5; false -> never end}
              end;
         (W, #{id := Id, data := #{role := Role}}, G = #{hurt := Hurt, downs := Downs}) ->
              case Role =:= lead andalso not lists:member(Id, Hurt) of
                  true -> G#{hurt := [Id | Hurt]};
                  false -> boids:remove(W, Id), G#{downs := Downs + 1, hurt := Hurt -- [Id]}
              end
      end,
Hits = fun(#{world := W, time := T, dt := Dt}, G0 = #{boids := Boids}) ->
    {ok, Shots} = boids:grid(W, shots),
    lists:foldl(fun(#{id := Id, pos := Pos, vel := V, data := #{kind := Kind, from := From, until := Until}}, G) ->
        Before = boids_vec:sub(Pos, boids_vec:scale(V, 1.5 * Dt)),
        A = case boids_vec:dist(Pos, From) < boids_vec:dist(Pos, Before) of true -> From; false -> Before end,
        {To, Cell1} = case boids_grid:hit(Shots, A, Pos) of {At, _} = Contact -> {At, Wall(Shots, Contact)}; _ -> {Pos, none} end,
        Side = case Kind of shot -> enemies; shell -> player end,
        case {[B || B = #{group := Group, pos := P} <- Boids, Group =:= Side, lists:min([boids_vec:dist(P, X) || X <- [A, To, boids_vec:scale(boids_vec:add(A, To), 0.5)]]) < 2.4], Cell1} of
            {[Target | _], _} -> boids:remove(W, Id), Hit(W, Target, G);
            {[], none} when T < Until -> G;
            {[], none} -> boids:remove(W, Id), G;
            {[], _} -> boids:remove(W, Id), Strike(W, Cell1, Kind, G)
        end
    end, G0, [B || B = #{group := shells} <- Boids])
end,
%% Squads: a squad whose leader is down forms again under its tank
%% nearest to the fort. A squad with no tank is gone.
Squads = fun(#{world := W}, G = #{boids := Boids, squads := Squads0}) ->
    {ok, Fort} = boids:field(W, fort),
    Lead = fun(Leader, Tanks) ->
        case lists:keymember(Leader, 1, Tanks) of
            true -> Leader;
            false ->
                [{_, New} | _] = lists:sort([{boids_field:distance(Fort, P), Id} || {Id, P} <- Tanks]),
                [boids:relate(W, Id, follows, New) || {Id, _} <- Tanks, Id =/= New],
                New
        end
    end,
    G#{squads := maps:from_list([{S, {Lead(Leader, Tanks), Kind, Field}} || {S, {Leader, Kind, Field}} <- maps:to_list(Squads0),
                                 Tanks <- [[{Id, P} || #{group := enemies, id := Id, pos := P, data := #{squad := S1}} <- Boids, S1 =:= S]],
                                 Tanks =/= []])}
end,
%% Hunts: the field to your tank, with a limit of 10, made again when
%% your tank is in another cell, at most once in 1.5 seconds. A squad
%% that hunts follows it when it smells you, else the field to the fort.
Hunts = fun(#{world := W, time := T}, G = #{boids := Boids, squads := Sq, hunted := {Old, When}}) ->
    {ok, C} = boids:grid(W, costs),
    Me = [boids_grid:cell(C, P) || #{group := player, pos := P} <- Boids],
    G1 = case {Me, [x || {_, {_, hunt, _}} <- maps:to_list(Sq)]} of
        {[Goal], [_ | _]} when Goal =/= Old, T >= When + 1.5 ->
            boids:set_field(W, hunt, boids_field:new(C, [Goal], #{limit => 10})), G#{hunted := {Goal, T}};
        _ -> G
    end,
    Way = fun(L) -> Me =/= [] andalso [x || #{id := Id, pos := Q} <- Boids, Id =:= L, boids_field:distance(element(2, boids:field(W, hunt)), Q) =< 10] =/= [] end,
    G1#{squads := maps:map(fun(_, {L, hunt, _}) -> {L, hunt, case Way(L) of true -> hunt; false -> fort end}; (_, V) -> V end, Sq)}
end,
%% Waves: the squads of a wave come 5 seconds apart, at the camp of the
%% enemy. When no tank is left, the next wave comes 4 seconds later. A
%% squad: a leader, and 2 tanks behind it that follow it.
Waves = fun(#{world := W, time := T}, G = #{phase := Phase, boids := Boids, queue := Queue, waves := Rest, wave := Wave, next := Next, number := N}) ->
    case {Phase, Queue, Rest, [x || #{group := enemies} <- Boids]} of
        {play, [Kind | More], _, _} when T >= Next ->
            S = N + 1,
            Place = case Kind of ram -> Mid; flank -> element(S rem 2 + 1, {High, Low}); hunt -> element(S rem 3 + 1, {High, Mid, Low}) end,
            [{_, One}, {_, Two} | _] = lists:reverse(lists:sort([{element(1, Center(C)), C} || {C, _} <- boids_grid:steps(Land, Place)])),
            Field = case Kind of flank -> flank; _ -> fort end,
            [boids:add(W, Tank({enemy, S, K}, Kind, Center(C), Field)) || {K, C} <- [{0, Place}, {1, One}, {2, Two}]],
            [boids:relate(W, {enemy, S, K}, follows, {enemy, S, 0}) || K <- [1, 2]],
            G#{queue := More, next := T + 5.0, number := S, squads := (maps:get(squads, G))#{S => {{enemy, S, 0}, Kind, Field}}};
        {play, [], [Kinds | More], []} -> G#{queue := Kinds, waves := More, wave := Wave + 1, next := T + case Wave of 0 -> 1.0; _ -> 4.0 end};
        {play, [], [], []} -> G#{phase := won};
        _ -> G
    end
end,
%% The end: the fort falls, or you have no tank: you lose. All the waves
%% are gone: you win. The readings.
End = fun(#{world := W}, G = #{boids := Boids, phase := Phase0, fort := Fort, tanks := Tanks, wave := Wave, downs := Downs}) ->
    Phase = case Fort =< 0 orelse Tanks =< 0 of true -> lost; false -> Phase0 end,
    Phase =/= play andalso boids:set_time_scale(W, 0.0),
    Message = case Phase of won -> <<"All the waves are gone. You win!">>; lost when Fort =< 0 -> <<"The fort fell.">>;
                            lost -> <<"No tanks are left.">>; play -> <<"Stop the squads. A leader has a flag.">> end,
    maps:remove(boids, G#{phase := Phase, message => Message,
                          readings => [{<<"Wave">>, Wave}, {<<"Fort">>, max(Fort, 0)}, {<<"Tanks">>, max(Tanks, 0)},
                                       {<<"Enemy">>, length([x || #{group := enemies} <- Boids])}, {<<"Downs">>, Downs}]})
end,

#{box => {159, 91},
  ground => grass,
  kinds => [#{name => player, shape => tank, color => cool, size => 2.6}, #{name => wreck, shape => tank, color => rock, size => 2.6},
            #{name => ram, shape => tank, color => warm, size => 2.4}, #{name => flank, shape => tank, color => plum, size => 2.4},
            #{name => hunt, shape => tank, color => gold, size => 2.4}, #{name => shot, shape => shell, color => cool, size => 0.7},
            #{name => shell, shape => shell, color => warm, size => 0.7}],
  grids => #{land => Land, shots => Grid("ts#K"), costs => Costs, water => Grid("~")},
  draw => #{land => none, shots => none, costs => rock, water => cool},
  fields => #{fort => boids_field:new(Costs, Goals), flank => boids_field:new(Flank(Costs), Goals)},
  boids => [#{id => player, kind => player, group => player, pos => Center(Start), perception => 1.0, max_speed => 11.0,
              max_force => 400, walkable => {named, land}, rules => [{Tracks, 1.0}], decide => Driver, data => #{heading => 0.0}}],
  keys => #{a => <<"Shoot">>, up => <<"Forward">>, down => <<"Back">>},
  game => #{time => 0.0, phase => play, fort => 12, armor => 3, tanks => 3, safe => 2.0, back => never, reload => 0.0, reloads => #{},
            downs => 0, hurt => [], wave => 0, waves => Plan, queue => [], next => 0.0, number => 0, squads => #{}, hunted => {none, -9.0}},
  step => [Look, Back, Fire, Hits, Squads, Hunts, Waves, End]}.
