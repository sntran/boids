%% Flock Wall, a fork. Bounce a ball at a wall of birds. Each bird holds
%% its place in the wall. A hit scatters the birds near it, and they come
%% back to new places: the wall closes its gaps. A bird flies away at its
%% second hit. Change a weight, then press Run.
%%
%% Tilt the phone (or move the mouse, or the arrows) to move the paddle.
%% A tap or A launches the ball. A flick as the ball meets the paddle (or
%% A and B) curves the ball.

%% The paddle (height, half width), and the radius of the ball and a bird.
Deck = 5.0, Half = 10.0, Rad = 1.2, Body = 2.3,
Rot = fun({X, Y}, A) -> {X * math:cos(A) - Y * math:sin(A), X * math:sin(A) + Y * math:cos(A)} end,
%% A place of a wall is {Ox, Oy, Dx, Dy}: a point of a part (it orbits
%% the middle) and the place from it (it turns with the wall). A wall
%% with N birds has the first N places: the front and the outer ring.
Disk = fun(Ox, Rings) ->
    [{Ox, 0.0, 6.2 * K * math:cos(2 * math:pi() * J / (6 * K)), 6.2 * K * math:sin(2 * math:pi() * J / (6 * K))}
     || K <- lists:seq(Rings, 1, -1), J <- lists:seq(0, 6 * K - 1)] ++ [{Ox, 0.0, 0.0, 0.0}]
end,
Ridge = [{0.0, 0.0, Dx, Dy} || {Dy, _, Dx} <- lists:sort([{L * 2.7, abs((C - 5.5) * 6.6), (C - 5.5) * 6.6} || L <- [-1, 1], C <- lists:seq(0, 11)])],
Skein = [{0.0, 0.0, 0.0, -15.0} | [P || {_, _, _, P} <- lists:sort([{L, I, S, {0.0, 0.0, S * (I * 4.4 - L * 3.05), -15.0 + I * 3.4 + L * 3.95}}
                                                                    || S <- [-1, 1], I <- lists:seq(1, 9), L <- [0, 1], L == 0 orelse I >= 2])]],
Twins = lists:append([[A, B] || {A, B} <- lists:zip(Disk(-15.0, 2), Disk(15.0, 2))]),
%% The levels: {Name, Places, Height, Sway, Bob, Turn, Orbit, Speed of
%% the ball}. Sway and bob: a distance and the seconds of a cycle.
Levels = [{"Ridge", list_to_tuple(Ridge), 60.0, {6.0, 10.0}, {0.0, 1.0}, 0.0, 0.0, 60.0},
          {"Skein", list_to_tuple(Skein), 58.0, {12.0, 9.0}, {3.0, 6.0}, 0.0, 0.0, 64.0},
          {"Wheel", list_to_tuple(Disk(0.0, 3)), 58.0, {14.0, 11.0}, {4.0, 7.0}, 0.3, 0.0, 68.0},
          {"Twins", list_to_tuple(Twins), 56.0, {8.0, 10.0}, {2.0, 6.0}, -0.5, 0.4, 72.0}],
%% The point of a place, T seconds after the start of the level.
Place = fun({_, _, Y0, {Sw, Sp}, {Bo, Bp}, Tu, Or, _}, {Ox, Oy, Dx, Dy}, T) ->
    Mid = {80 + Sw * math:sin(2 * math:pi() * T / Sp), Y0 + Bo * math:sin(2 * math:pi() * T / Bp)},
    boids_vec:add(Mid, boids_vec:add(Rot({Ox, Oy}, Or * T), Rot({Dx, Dy}, Tu * T)))
end,

%% The ball. The first time, from 0 to Dt, when the ball at the offset O
%% from a circle, with the velocity V, touches the circle; or none.
Contact = fun({Ox, Oy}, {Vx, Vy}, Dt, Radius) ->
    A = Vx * Vx + Vy * Vy, B = 2 * (Ox * Vx + Oy * Vy), C = Ox * Ox + Oy * Oy - Radius * Radius, Root = B * B - 4 * A * C,
    if C =< 0, B < 0 -> 0.0;
       A == 0; Root < 0; B >= 0 -> none;
       true -> case (-B - math:sqrt(Root)) / (2 * A) of Tc when Tc =< Dt -> Tc; _ -> none end
    end
end,
%% A bounce on a surface with the normal N. Steep: the part up or down is
%% 0.3 of the speed or more.
Bounce = fun(V, N) -> case boids_vec:dot(V, N) of In when In < 0 -> boids_vec:sub(V, boids_vec:scale(N, 2 * In)); _ -> V end end,
Sign = fun(Num) when Num < 0 -> -1.0; (_) -> 1.0 end,
Steep = fun(V = {Vx, Vy}) ->
    Sp = boids_vec:norm(V),
    case abs(Vy) < 0.3 * Sp of true -> {Sign(Vx) * Sp * 0.954, Sign(Vy) * Sp * 0.3}; false -> V end
end,
%% The way of the ball after the paddle, from the point of the touch
%% (from -1 to 1): up at the middle, 60 degrees at an end.
FromPaddle = fun(Part, Sp) -> An = max(min(Part, 1.0), -1.0) * math:pi() / 3, {Sp * math:sin(An), Sp * math:cos(An)} end,
%% The rule of the ball, a fun: spin turns its velocity.
Curve = fun(#{vel := {Vx, Vy}, state := #{spin := S}}, _, _) -> {-S * Vy, S * Vx} end,
%% The ball touches a thing at the time Tm of the step. Its data has the
%% time of its last bounce on the paddle, and its last hits.
Touch = fun(B = #{pos := P, vel := V, data := D = #{hits := Hs}, state := S = #{seq := Q, spin := Sp}}, {Tm, What, Nrm}, T) ->
    At = boids_vec:add(P, boids_vec:scale(V, Tm)),
    {New, B1} = case What of
        side -> {Steep(Bounce(V, Nrm)), B};
        {paddle, Part} -> {FromPaddle(Part + (rand:uniform() - 0.5) * 0.08, boids_vec:norm(V)), B#{data := D#{bounce := T}}};
        {bird, Id, O} -> {Steep(Bounce(V, boids_vec:normalize(boids_vec:sub(At, boids_vec:add(P, O))))),
                          B#{data := D#{hits := lists:sublist([{Q + 1, Id, At, abs(Sp) >= 0.25} | Hs], 4)},
                             state := S#{seq := Q + 1, last := Id, wait := 3}}}
    end,
    B1#{vel := New, pos := boids_vec:sub(At, boids_vec:scale(New, Tm))}
end,
%% Decide: the spin (from the game, less with the time), and the first
%% thing on the way in this step: a side, the paddle or a bird. Its size
%% is its spin, and its kind is curl for a negative spin.
Ball = fun(#{dt := Dt}, B) when Dt =< 0 -> B;
          (#{neighbors := Ns, lookup := Look, dt := Dt, game := #{time := T, spin := {SN, SV}}},
           B = #{pos := {X, Y}, vel := V = {Vx, Vy}, data := D, state := S = #{n := N0, spin := Sp0, last := La, wait := Wa}}) ->
    Sp1 = case N0 of SN -> Sp0; _ -> SV end * math:exp(-Dt / 1.2),
    Sp = case abs(Sp1) < 0.05 of true -> 0.0; false -> Sp1 end,
    Sides = [E || E = {Tm, _, _} <- [Vx < 0 andalso {(X - Rad) / -Vx, side, {1.0, 0.0}}, Vx > 0 andalso {(160 - Rad - X) / Vx, side, {-1.0, 0.0}},
                                      Vy > 0 andalso {(90 - Rad - Y) / Vy, side, {0.0, -1.0}}], Tm >= 0, Tm =< Dt],
    Pad = case Look(paddle) of
        {ok, #{pos := {Px, Py}}} when Vy < 0 ->
            Top = Py + 1.0 + Rad, Tp = max((Y - Top) / -Vy, 0.0), Part = (X + Vx * Tp - Px) / (Half + Rad),
            [{Tp, {paddle, Part}, none} || Y >= Top - 0.6, Tp =< Dt, abs(Part) =< 1.0];
        _ -> []
    end,
    Birds = [{Tb, {bird, Id, O}, none} || #{id := Id, group := birds, offset := O} <- Ns, Id =/= La orelse Wa =< 0,
                                         Tb <- [Contact(boids_vec:scale(O, -1), V, Dt, Body + Rad)], Tb =/= none],
    B1 = B#{state := S#{n := SN, spin := Sp, wait := max(Wa - 1, 0)},
            data := D#{size := round(abs(Sp) + 0.3), kind := case Sp < 0 of true -> curl; false -> ball end}},
    case lists:sort(Sides ++ Pad ++ Birds) of [] -> B1; [First | _] -> Touch(B1, First, T) end
end,
%% Act: the ball stays in the box, but for the ground.
Keep = fun(B = #{pos := {X, Y}, vel := {Vx, Vy}}) ->
    {X1, Vx1} = if X < Rad -> {Rad, abs(Vx)}; X > 160 - Rad -> {160 - Rad, -abs(Vx)}; true -> {X, Vx} end,
    {Y1, Vy1} = if Y > 90 - Rad -> {90 - Rad, -abs(Vy)}; true -> {Y, Vy} end,
    B#{pos := {X1, Y1}, vel := {Vx1, Vy1}}
end,

%% The paddle. Its rule is a fun: the velocity to its target in one step.
%% Decide: the target from your input. Its size is 1 while it holds the
%% ball.
Clamp = fun(Px) -> min(max(Px, Half), 160 - Half) end,
Drive = fun(#{pos := {X, _}, vel := V, state := #{to := To}}, _, #{dt := Dt}) when Dt > 0 ->
                boids_vec:scale(boids_vec:sub({max(-130.0, min(130.0, (To - X) / Dt)), 0.0}, V), 1 / Dt);
           (_, _, _) -> {0.0, 0.0}
        end,
Paddle = fun(#{dt := Dt, game := #{paddle := In, ball := Bl, phase := Ph}}, B = #{state := #{to := To0}}) ->
    To = case In of {place, Px} -> Clamp(Px); {move, Mv} -> Clamp(To0 + Mv * 100 * Dt) end,
    B#{state := #{to => To}, data := #{size => case {Bl, Ph} of {false, play} -> 1; _ -> 0 end}}
end,
Ground = fun(B = #{pos := {X, _}, vel := {Vx, _}}) -> X1 = Clamp(X), B#{pos := {X1, Deck}, vel := {case X1 == X of true -> Vx; false -> 0.0 end, 0.0}} end,

%% The birds. hold and back: to the place in the wall. scatter: away from
%% a hit near it. away: its second hit.
Rules = fun(scatter, Pt) -> [{flee, 3.0, #{target => Pt, radius => 14.0}}, {separation, 2.5, #{radius => 6.0, groups => [birds]}},
                             {alignment, 1.0, #{radius => 9.0}}, {cohesion, 0.4, #{radius => 9.0}}, {contain, 2.0, #{margin => 6.0}}];
           (away, Pt) -> [{flee, 3.0, #{target => Pt}}, {separation, 1.0, #{radius => 3.0, groups => [away]}}];
           (_, Pt) -> [{arrive, 3.0, #{target => Pt, slow_radius => 6.0}}, {separation, 1.0, #{radius => 2.6, groups => [birds]}}]
        end,
%% The changes of a bird for a mode. Its size is its mode (0 hold, 1
%% back, 2 scatter, 3 away), and its kind is hurt after a hit.
Mode = fun(M, Pt, T, D = #{hits := H}) ->
    #{rules => Rules(M, Pt), max_speed => case M of back -> 30.0; _ -> 34.0 end, group => case M of away -> away; _ -> birds end,
      data => D#{mode := M, size := maps:get(M, #{back => 1, scatter => 2, away => 3}), kind := if M =:= away -> away; H >= 1 -> hurt; true -> birds end,
                 until := case M of scatter -> T + 0.9; away -> T + 5.0; back -> never end}}
end,
%% Decide: the target is the place of the bird (its number is in the key
%% birds of the game), 0.2 seconds later.
Bird = fun(#{game := #{time := T, t0 := T0, level := N, birds := Bd}}, B = #{id := Id, pos := P, data := D = #{mode := M, until := U}, rules := [{_, Wt, O} | Rest]}) ->
    Lv = {_, Sl, _, _, _, _, _, _} = lists:nth(N, Levels),
    case M of
        away -> B;
        scatter when T < U -> B;
        _ ->
            Pl = Place(Lv, element(maps:get(Id, Bd, 0) + 1, Sl), T - T0 + 0.2),
            if M =:= scatter -> boids_boid:update(B, Mode(back, Pl, T, D));
               true ->
                   B1 = case boids_vec:dist(Pl, maps:get(target, O)) >= 0.25 of
                       true -> boids_boid:update(B, #{rules => [{arrive, Wt, O#{target := Pl}} | Rest]});
                       false -> B
                   end,
                   case M =:= back andalso boids_vec:dist(P, Pl) < 1.5 of true -> B1#{data := D#{mode := hold, size := 0}}; false -> B1 end
            end
    end
end,
Face = fun(B = #{vel := {Vx, Vy}, data := D}) when Vx * Vx + Vy * Vy > 1.0 -> B#{data := D#{angle := math:atan2(Vy, Vx)}}; (B) -> B end,
%% A new bird, from the sky to its place.
NewBird = fun(Id, I, Lv = {_, Sl, _, _, _, _, _, _}, T) ->
    Pl = {Bx, _} = Place(Lv, element(I + 1, Sl), 0.0),
    maps:merge(Mode(back, Pl, T, #{hits => 0, mode => back, size => 1, kind => birds, until => never, angle => 0.0}),
               #{id => Id, pos => {Bx + (rand:uniform() - 0.5) * 30, 94 + 4 * rand:uniform()}, perception => 9.5, search => 2,
                 max_force => 80.0, decide => Bird, act => Face})
end,

%% The steps of the game. A flick (from -1 to 1) spins the ball in the
%% 0.45 seconds before it leaves the paddle, or the 0.3 seconds after.
Spin = fun(S, G = #{spin := {N, _}}) -> G#{spin := {N + 1, -1.5 * S}, swipe := none} end,
Served = fun(G = #{swipe := {S, At}, time := T}) when T - At =< 0.45 -> Spin(S, G);
            (G = #{time := T}) -> G#{swipe := none, bounced := T}
         end,
Swipe = fun(S, G = #{phase := play, ball := true, time := T, bounced := Bt}) when T - Bt =< 0.3 -> Spin(S, G#{bounced := -9.0});
           (S, G = #{phase := play, time := T}) -> G#{swipe := {S, T}};
           (_, G) -> G
        end,
%% The paddle launches the ball, a little to a side at random.
Launch = fun(_, G = #{phase := Ph, ball := Bl}) when Ph =/= play; Bl -> G;
            (W, G = #{level := N, boids := Bs, time := T, spin := {SN, _}}) ->
    Sp = element(8, lists:nth(N, Levels)),
    [Px] = [X || #{id := paddle, pos := {X, _}} <- Bs],
    boids:add(W, #{id => ball, group => ball, pos => {Px, Deck + 1.0 + Rad + 0.2}, vel => FromPaddle((rand:uniform() - 0.5) * 0.5, Sp),
                   min_speed => Sp, max_speed => Sp, max_force => 1000.0, perception => 16.0, search => 2, rules => [{Curve, 1.0}],
                   decide => Ball, act => Keep, data => #{kind => ball, size => 0, hits => [], bounce => T},
                   state => #{n => SN, spin => 0.0, seq => 0, last => none, wait => 0}}),
    Served(G#{ball := true, launch := never, lastb := T})
end,
%% Input: a tap, a flick, A or B, and the place of the paddle (the tilt,
%% the mouse, the arrows, or a finger on a phone with no motion).
Input = fun(#{world := W, time := Tn, sense := #{tilt := #{x := TX, from := From}, device := Dev, motion := Mo}, events := Evs, keys := Keys, pointer := Ptr},
            G00 = #{pressed := Old}) ->
    G0 = G00#{time := Tn, boids => boids:snapshot(W)},
    Event = fun(#{kind := tap}, G) -> Launch(W, G);
               (#{kind := flick, velocity := {Fx, _}}, G) when abs(Fx) >= 45 -> Swipe(min(max(Fx / 300, -1.0), 1.0), G);
               (#{kind := key, key := a}, G = #{ball := false}) -> Launch(W, G);
               (#{kind := key, key := a}, G) -> Swipe(-0.7, G);
               (#{kind := key, key := b}, G) -> Swipe(0.7, G);
               (_, G) -> G
            end,
    G1 = lists:foldl(Event, G0, Evs ++ [#{kind => key, key => K} || K <- Keys -- Old]),
    Move = length([x || right <- Keys]) - length([x || left <- Keys]),
    In = if Move /= 0 -> {move, Move};
            Dev =:= phone, Mo =:= denied orelse Mo =:= none, is_tuple(Ptr) -> {place, element(1, Ptr)};
            From =:= keys; From =:= stick -> {move, TX};
            From =:= motion -> {place, 80 + 92 * TX};
            true -> {place, 80 + 80 * TX}
         end,
    G1#{paddle := In, pressed := Keys}
end,
%% A hit: 10 points times the level, or 25 for a bird that flies away, two
%% times more with a curve. The birds near it scatter.
Hit = fun(W, {Q, Id, At, Cv}, G = #{birds := Bd, boids := Bs, level := N, score := Sc, time := T, loose := Lo, regroup := Rg}) ->
    case [Bo || Bo = #{id := I, group := birds} <- Bs, I =:= Id, is_map_key(Id, Bd)] of
        [#{pos := P, data := D = #{hits := H0}}] ->
            Away = H0 >= 1,
            boids:update(W, Id, Mode(case Away of true -> away; false -> scatter end, At, T, D#{hits := H0 + 1})),
            Near = [{I, Dn} || #{id := I, group := birds, pos := P2, data := Dn} <- Bs, I =/= Id, boids_vec:dist(P, P2) =< 9.0],
            [boids:update(W, I, Mode(scatter, At, T, Dn)) || {I, Dn} <- Near],
            G#{seen := Q, score := Sc + case Away of true -> 25; false -> 10 end * N * case Cv of true -> 2; false -> 1 end,
               birds := case Away of true -> maps:remove(Id, Bd); false -> Bd end,
               loose := (Lo -- [Id]) ++ [I || {I, _} <- Near] ++ [Id || not Away], regroup := min(Rg, T + 1.0)};
        _ -> G#{seen := Q}
    end
end,
%% Hits: the new bounce and the new hits of the ball.
Hits = fun(#{world := W}, G0 = #{boids := Bs, lastb := Lb}) ->
    case [D || #{id := ball, data := D} <- Bs] of
        [#{hits := Hs, bounce := Bt}] ->
            G1 = case Bt > Lb of true -> Served(G0#{lastb := Bt}); false -> G0 end,
            lists:foldl(fun(H, G) -> Hit(W, H, G) end, G1, lists:reverse([H || H = {Q, _, _, _} <- Hs, Q > maps:get(seen, G1)]));
        _ -> G0
    end
end,
%% Regroup: the wall has the first N places for its N birds. The loose
%% birds take the free places, the nearest first.
Regroup = fun(_, G = #{regroup := Rg, time := T}) when T < Rg -> G;
             (_, G = #{birds := Bd, loose := Lo, boids := Bs, level := N, t0 := T0, time := T}) ->
    Cnt = map_size(Bd),
    {Loose, Fixed} = lists:partition(fun({Id, I}) -> I >= Cnt orelse lists:member(Id, Lo) end, maps:to_list(Bd)),
    Lv = {_, Sl, _, _, _, _, _, _} = lists:nth(N, Levels),
    Free = [{I, Place(Lv, element(I + 1, Sl), T - T0)} || I <- lists:seq(0, Cnt - 1) -- [I || {_, I} <- Fixed]],
    Pairs = lists:sort([{boids_vec:dist(P, Pl), Id, I} || #{id := Id, pos := P} <- Bs, lists:keymember(Id, 1, Loose), {I, Pl} <- Free]),
    Pick = fun({_, Id, I}, {C, Ids, Us}) ->
                   case lists:member(Id, Ids) orelse lists:member(I, Us) of true -> {C, Ids, Us}; false -> {C#{Id => I}, [Id | Ids], [I | Us]} end
           end,
    {Chosen, _, _} = lists:foldl(Pick, {#{}, [], []}, Pairs),
    G#{birds := maps:merge(Bd, Chosen), loose := [], regroup := never}
end,
%% A new level: a new wall, and the paddle holds the ball.
Level = fun(W, N, G = #{boids := Bs, time := T, count := C}) ->
    [boids:remove(W, Id) || #{id := Id} <- Bs, Id =/= paddle],
    Lv = {_, Sl, _, _, _, _, _, _} = lists:nth(N, Levels),
    Ids = [{{bird, C + I}, I} || I <- lists:seq(0, tuple_size(Sl) - 1)],
    [boids:add(W, NewBird(Id, I, Lv, T)) || {Id, I} <- Ids],
    G#{phase := play, level := N, t0 := T, count := C + length(Ids), birds := maps:from_list(Ids), loose := [], regroup := never,
       ball := false, launch := T + 5.0, swipe := none}
end,
%% Play: a lost ball, the end of a level, a launch after 5 seconds, and
%% the next level 3 seconds after a clear.
Play = fun(#{world := W}, G = #{phase := Ph, time := T, boids := Bs, birds := Bd, balls := Bl, launch := La, level := N, next := Nx}) ->
    [boids:remove(W, Id) || #{id := Id, group := away, pos := {X, Y}, data := #{until := U}} <- Bs, abs(X - 80) > 84 orelse abs(Y - 45) > 49 orelse T >= U],
    Lost = [x || #{id := ball, pos := {_, Y}} <- Bs, Y < -2],
    if Lost /= [], Bl =< 1 -> boids:remove(W, ball), G#{phase := over, balls := 0, ball := false};
       Lost /= [] -> boids:remove(W, ball), G#{balls := Bl - 1, ball := false, launch := T + 5.0};
       Ph =:= play, map_size(Bd) =:= 0 ->
           boids:remove(W, ball),
           G#{phase := case N < length(Levels) of true -> clear; false -> won end, ball := false, next := T + 3.0};
       Ph =:= play, T >= La -> Launch(W, G);
       Ph =:= clear, T >= Nx -> Level(W, N + 1, G);
       true -> G
    end
end,
%% Show: the readings and the message.
Show = fun(_, G = #{phase := Ph, level := N, score := Sc, balls := Bl, birds := Bd}) ->
    Name = element(1, lists:nth(N, Levels)),
    {Text, Args} = case Ph of
        play -> {"Level ~b of ~b, ~s. Hit each bird two times. Flick as the ball meets the paddle: it curves.", [N, length(Levels), Name]};
        clear -> {"The wall of level ~b is gone, with ~b points. The next wall comes.", [N, Sc]};
        won -> {"All the walls are gone, with ~b points. You win!", [Sc]};
        over -> {"All your balls are lost. Your score is ~b.", [Sc]}
    end,
    maps:remove(boids, G#{message => iolist_to_binary(io_lib:format(Text, Args)),
                          readings => [{<<"Score">>, Sc}, {<<"Balls">>, Bl}, {<<"Level">>, iolist_to_binary(io_lib:format("~b of ~b", [N, length(Levels)]))},
                                       {<<"Birds">>, map_size(Bd)}]})
end,

%% The numbers of the birds of the first wall.
First = lists:seq(0, tuple_size(element(2, hd(Levels))) - 1),
#{box => {160, 90},
  ground => none,
  kinds => [#{name => paddle, shape => bough, color => fur, size => 1.0}, #{name => ball, shape => seed, color => gold, size => 1.2},
            #{name => curl, shape => seed, color => gold, size => 1.2}, #{name => birds, shape => starling, color => cool, size => 2.7},
            #{name => hurt, shape => starling, color => warm, size => 2.7}, #{name => away, shape => starling, color => rock, size => 2.7}],
  sense => #{use => #{tilt => <<"move the paddle">>, flick => <<"curve the ball as it meets the paddle">>, tap => <<"launch the ball">>}},
  keys => #{a => <<"Launch, curve ↶"/utf8>>, b => <<"Curve ↷"/utf8>>},
  boids => [#{id => paddle, group => paddle, pos => {80.0, Deck}, perception => 4.0, max_speed => 130.0, max_force => 1.0e6, rules => [{Drive, 1.0}],
              decide => Paddle, act => Ground, data => #{size => 1}, state => #{to => 80.0}}
            | [NewBird({bird, I}, I, hd(Levels), 0.0) || I <- First]],
  game => #{time => 0.0, phase => play, level => 1, t0 => 0.0, count => length(First), birds => maps:from_list([{{bird, I}, I} || I <- First]),
            loose => [], regroup => never, ball => false, launch => 5.0, next => 0.0, balls => 3, score => 0, spin => {0, 0.0}, swipe => none,
            bounced => -9.0, lastb => 0.0, seen => 0, paddle => {place, 80.0}, pressed => []},
  step => [Input, Hits, Regroup, Play, Show]}.
