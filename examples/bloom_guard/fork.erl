%% Bloom Guard, a fork. Swarms of locusts dive from the sky at the flower
%% beds and the rain barrels of a garden. Move your rain cloud, and drop
%% showers in the way of the swarms: a shower scatters a swarm, and the
%% locusts that it covers leave for good. Change a weight, then press Run.
%%
%% On a phone: drag the field to roll the cloud, flick it to throw the
%% cloud, tap for a shower, tap with two fingers for a large shower, and
%% pinch to set the size of the next shower. On a computer: the cloud goes
%% to the mouse, the arrows push it, a click or A makes a shower, and a
%% right click or B a large shower.

%% The garden: the middles of the 5 beds and of the 2 barrels on the
%% ground. A bed is 16 wide and 6 high, a barrel 8 wide and 8 high.
Beds = [12.0, 34.0, 80.0, 126.0, 148.0],
Barrels = [57.0, 103.0],
%% The waves: {Swarms, Locusts in a swarm, Seconds between two swarms,
%% Speed of a dive}. Each wave is faster.
Waves = [{4, 6, 5.0, 17.0}, {5, 6, 4.2, 20.5}, {6, 7, 3.6, 24.5}, {7, 7, 3.1, 29.5}, {8, 8, 2.7, 35.5}, {9, 8, 2.4, 43.0}],

%% A target is {bed, I} or {barrel, I}. A swarm dives at its middle, on
%% the ground. A locust in its box reaches it.
Point = fun({bed, I}) -> {lists:nth(I, Beds), 2.0}; ({barrel, I}) -> {lists:nth(I, Barrels), 2.0} end,
Reach = fun({X, Y}, Target = {Kind, _}) ->
    {Mid, _} = Point(Target),
    {Half, High} = case Kind of bed -> {8.0, 6.0}; barrel -> {4.0, 8.0} end,
    abs(X - Mid) =< Half + 0.5 andalso Y =< High + 0.5
end,
Standing = fun(#{beds := Bs, barrels := Rs}) ->
    [{bed, I} || {I, true} <- lists:enumerate(Bs)] ++ [{barrel, I} || {I, true} <- lists:enumerate(Rs)]
end,
Inside = fun({X, Y}) -> {min(max(X, 3.0), 157.0), min(max(Y, 3.0), 87.0)} end,

%% The locusts. The group of a locust is its swarm ({swarm, N}), so
%% cohesion sees only its swarm. Its mode gives its rules. dive: to its
%% target, with its swarm. flee: a shower scared it, and it flies away
%% from the middle of the shower. gather: the swarm forms again, then it
%% dives again. leave: its swarm ate, or the rain washed most of it.
Rules = fun(dive, P) -> [{seek, 3.0, #{target => P}}, {cohesion, 0.8, #{radius => 10.0}}, {separation, 1.6, #{radius => 2.6}}];
           (flee, {P, R}) -> [{flee, 4.0, #{target => P, radius => R + 14.0}}, {separation, 1.5, #{radius => 2.6}},
                              {cohesion, 0.5, #{radius => 10.0}}];
           (gather, P) -> [{cohesion, 1.2, #{radius => 20.0}}, {arrive, 0.6, #{target => P, slow_radius => 6.0}},
                           {separation, 2.5, #{radius => 2.6}}];
           (leave, P) -> [{flee, 2.0, #{target => P}}, {separation, 1.0, #{radius => 2.6}}]
        end,
%% The speed in each mode, from the speed of the dive of the wave, the
%% seconds in each mode, and the kind on the page.
Speed = fun(dive, S) -> S; (flee, S) -> 4.0 + 0.6 * S; (gather, S) -> max(8.0, 0.4 * S); (leave, S) -> max(12.0, 0.8 * S) end,
Time = #{dive => never, flee => 1.0, gather => 1.5, leave => 15.0},
Looks = #{dive => locust, gather => locust, flee => scared, leave => leaving},
%% The changes of a locust for a mode, from its data: its rules, its speed,
%% its force (less in a flight: a locust near the middle of a shower does
%% not fly out of it in time), its group, its sight and its data.
Mode = fun(D = #{speed := S, swarm := N, target := Tg, by := By}, M, T) ->
    V = Speed(M, S),
    #{rules => Rules(M, case M of flee -> maps:get(scare, D); _ -> Point(Tg) end),
      max_speed => V, max_force => V * case M of flee -> 1.8; _ -> 4.0 end,
      group => case M of leave -> away; _ -> {swarm, N} end,
      perception => case M of gather -> 20.0; _ -> 10.0 end,
      data => D#{mode => M, kind => maps:get(M, Looks), by := case M of flee -> By; gather -> By; _ -> [] end,
                 until => case maps:get(M, Time) of never -> never; Secs -> T + Secs end}}
end,
%% Decide: the end of a flight, and of a gathering.
Locust = fun(#{game := #{time := T}}, B = #{data := D = #{mode := M, until := U}}) when M =/= leave, T >= U ->
                 boids_boid:update(B, Mode(D, case M of flee -> gather; gather -> dive end, T));
            (_, B) -> B
         end,
%% Act: a locust does not go into the ground.
Floor = fun(B = #{pos := {X, Y}, vel := {VX, VY}}) when Y < 0.5 -> B#{pos := {X, 0.5}, vel := {VX, abs(VY) * 0.3}};
           (B) -> B
        end,

%% A shower: a boid with no rule, at its place. It grows to its radius (a
%% larger shower grows slower), stays 1.4 seconds more, and goes. Its size
%% on the page is its radius now. A large shower is a storm.
Grow = fun(#{game := #{time := T}}, B = #{data := D = #{r := R, grow := Gr, born := T0, storm := St}}) ->
    K = max(0.0, min((T - T0) / Gr, 1.0)),
    B#{data := D#{size := round(R * K), kind := case {St, K >= 1.0} of {false, false} -> shower; {false, true} -> downpour;
                                                                       {true, false} -> storm; {true, true} -> flood end}}
end,

%% The rain cloud: a trackball. Its force is a rule of its own: to the
%% velocity that it wants, in one step. Decide gives that velocity from
%% your input (the key cloud of the game): grip (a finger rolls the ball,
%% and the cloud goes to a point), place (a mass on a spring to the
%% mouse), push (the arrows push it), or glide (it slows down). A flick
%% gives it a new velocity.
Steer = fun(#{vel := V, state := #{want := Want}}, _Near, #{dt := Dt}) when Dt > 0 -> boids_vec:scale(boids_vec:sub(Want, V), 1 / Dt);
           (_, _, _) -> {0.0, 0.0}
        end,
Trackball = fun(#{dt := Dt, game := #{cloud := In, fling := {N, Fl}, water := Wa}}, B = #{pos := P, vel := V0, state := S}) when Dt > 0 ->
                    V = case S of #{fling := N} -> V0; _ -> Fl end,
                    Glide = boids_vec:scale(V, math:exp(-1.1 * Dt)),
                    Want = case In of
                        {grip, To} -> boids_vec:limit(boids_vec:scale(boids_vec:sub(To, P), 1 / Dt), 100.0);
                        {place, To} -> Pull = boids_vec:sub(boids_vec:scale(boids_vec:sub(To, P), 20.0), boids_vec:scale(V, 7.0)),
                                       boids_vec:limit(boids_vec:add(V, boids_vec:scale(Pull, Dt)), 100.0);
                        {push, Pu} -> boids_vec:limit(boids_vec:add(Glide, boids_vec:scale(Pu, 110.0 * Dt)), max(45.0, boids_vec:norm(Glide)));
                        {glide} -> Glide
                    end,
                    B#{vel := V, state := #{fling => N, want => Want}, data := #{size => round(Wa / 10)}};
               (_, B) -> B
            end,
%% Act: the cloud bounces on the sides of the field.
Side = fun(P, V, Lo, _) when P < Lo -> {Lo, abs(V) * 0.6}; (P, V, _, Hi) when P > Hi -> {Hi, -abs(V) * 0.6}; (P, V, _, _) -> {P, V} end,
Bounce = fun(B = #{pos := {X, Y}, vel := {VX, VY}}) ->
    {X1, VX1} = Side(X, VX, 3.0, 157.0),
    {Y1, VY1} = Side(Y, VY, 3.0, 87.0),
    B#{pos := {X1, Y1}, vel := {VX1, VY1}}
end,

%% The steps of the game, at each tick.
%% Snap: the time, and the boids for the other steps.
Snap = fun(#{world := W, time := T}, G) -> G#{time := T, boids => boids:snapshot(W)} end,
%% A shower under the cloud, with the water of the cloud (about its area),
%% or a large shower (3 in a game). At its start, it scares the locusts
%% near it.
Shower = fun(W, R, Storm, G = #{water := Wa, storms := St, showers := N, time := T, boids := Bs}) ->
    Cost = 4.0 + R * R / 8,
    At = hd([P || #{id := cloud, pos := P} <- Bs] ++ [{80.0, 45.0}]),
    case Storm andalso St > 0 orelse not Storm andalso Wa >= Cost of
        false -> G;
        true ->
            Id = {shower, N},
            boids:add(W, #{id => Id, group => rain, pos => At, max_speed => 0.0, perception => 1.0, rules => [], decide => Grow,
                           data => #{kind => shower, size => 0, r => R, born => T, storm => Storm,
                                     grow => case Storm of true -> 0.6; false -> 0.08 * R end}}),
            [boids:update(W, L, Mode(D#{scare => {At, R}, by := [Id | By]}, flee, T))
             || #{id := L, group := {swarm, _}, pos := P, data := D = #{by := By}} <- Bs, boids_vec:dist(P, At) =< R + 6.0],
            case Storm of true -> G#{showers := N + 1, storms := St - 1}; false -> G#{showers := N + 1, water := Wa - Cost} end
    end
end,
%% Controls: your taps, pinches, flicks and drags, a press of A or B, the
%% arrows, and the mouse (it moves the tilt of a computer).
Controls = fun(#{world := W, sense := #{tilt := #{from := From}, device := Dev}, events := Evs, keys := Keys, pointer := Ptr},
               G0 = #{held := Held, boids := Bs}) ->
    At = hd([P || #{id := cloud, pos := P} <- Bs] ++ [{80.0, 45.0}]),
    Event = fun(#{kind := tap, count := 1}, G) -> Shower(W, maps:get(size, G), false, G);
               (#{kind := tap}, G) -> Shower(W, 20.0, true, G);
               (#{kind := key, key := a}, G) -> Shower(W, maps:get(size, G), false, G);
               (#{kind := key, key := b}, G) -> Shower(W, 20.0, true, G);
               (#{kind := pinch, change := C}, G = #{size := S}) -> G#{size := min(max(S * C, 5.0), 14.0)};
               (#{kind := flick, velocity := Vel}, G = #{fling := {N, _}}) ->
                   G#{fling := {N + 1, boids_vec:limit(boids_vec:scale(Vel, 0.35), 100.0)}, cloud := {glide}, thrown := Ptr};
               (#{kind := drag, phase := start}, G) when Dev =:= phone -> G#{drag := {At, {0.0, 0.0}}};
               (#{kind := drag, change := C}, G = #{drag := {Start, Sum}}) when Dev =:= phone ->
                   Way = boids_vec:add(Sum, C),
                   G#{drag := {Start, Way}, cloud := {grip, Inside(boids_vec:add(Start, boids_vec:scale(Way, 1.5)))}};
               (_, G) -> G
            end,
    G1 = #{thrown := Thrown} = lists:foldl(Event, G0, Evs ++ [#{kind => key, key => K} || K <- Keys -- Held]),
    Has = fun(K) -> case lists:member(K, Keys) of true -> 1.0; false -> 0.0 end end,
    Push = {Has(right) - Has(left), Has(up) - Has(down)},
    In = case maps:get(cloud, G1) of
        _ when Push /= {0.0, 0.0} -> {push, Push};
        {push, _} -> {glide};
        _ when From =:= mouse, Dev =:= computer, is_tuple(Ptr), Ptr /= Thrown -> {place, Ptr};
        Old -> Old
    end,
    G1#{cloud := In, held := Keys, thrown := case In of {place, _} -> none; _ -> Thrown end}
end,
%% Rain: the water comes back from the barrels that stand (6 in a second
%% from each one). A shower at its full size washes each locust that it
%% covers fully: 10 points, or 20 for a chain (another shower scared that
%% locust before). That locust leaves the garden for good.
Rain = fun(#{world := W, dt := Dt}, G = #{time := T, boids := Bs, barrels := Rs, water := Wa, swarms := Ss0, score := Sc}) ->
    Full = [{Id, P, R} || #{id := Id, group := rain, pos := P, data := #{r := R, grow := Gr, born := T0}} <- Bs, T - T0 >= Gr],
    [boids:remove(W, Id) || #{id := Id, group := rain, data := #{grow := Gr, born := T0}} <- Bs, T - T0 >= Gr + 1.4],
    Wash = fun(#{id := Id, group := {swarm, Sw}, pos := P, data := #{mode := M, by := By}}) ->
                   case [S || {S, C, R} <- Full, boids_vec:dist(P, C) + 0.9 =< R] of
                       [] -> [];
                       [S | _] -> boids:remove(W, Id),
                                  [{Sw, case (M =:= flee orelse M =:= gather) andalso By -- [S] =/= [] of true -> 20; false -> 10 end}]
                   end;
              (_) -> []
           end,
    Hits = lists:flatmap(Wash, Bs),
    Ss = lists:foldl(fun({Sw, _}, Acc) -> case Acc of #{Sw := Sm = #{alive := A}} -> Acc#{Sw := Sm#{alive := A - 1}}; _ -> Acc end end, Ss0, Hits),
    G#{water := min(100.0, Wa + 6.0 * length([x || true <- Rs]) * Dt), swarms := Ss, score := Sc + lists:sum([Pt || {_, Pt} <- Hits])}
end,
%% Leave: all the locusts of a swarm leave, and the swarm has no target.
Leave = fun(W, Sw, G = #{boids := Bs, swarms := Ss, time := T}) ->
    [boids:update(W, Id, Mode(D, leave, T)) || #{id := Id, group := {swarm, S}, data := D} <- Bs, S =:= Sw],
    G#{swarms := maps:remove(Sw, Ss)}
end,
%% Lose: a swarm reached a bed or a barrel that stands. A bed is lost for
%% the game, a barrel is empty until the next wave, and the swarms to it
%% go to the nearest bed or barrel that stands. With no bed, you lose.
Lose = fun(W, Tg = {Kind, I}, G0) ->
    case lists:member(Tg, Standing(G0)) of
        false -> G0;
        true ->
            Off = fun(L) -> lists:sublist(L, I - 1) ++ [false] ++ lists:nthtail(I, L) end,
            G = case Kind of bed -> G0#{beds := Off(maps:get(beds, G0))}; barrel -> G0#{barrels := Off(maps:get(barrels, G0))} end,
            #{swarms := Ss, boids := Bs, time := T} = G,
            case [x || true <- maps:get(beds, G)] of
                [] -> lists:foldl(fun(Sw, Acc) -> Leave(W, Sw, Acc) end, G#{phase := lost}, maps:keys(Ss));
                _ ->
                    {_, New} = lists:min([{boids_vec:dist(Point(Tg), Point(S)), S} || S <- Standing(G)]),
                    [boids:update(W, Id, case M of flee -> #{data => D#{target := New}}; _ -> Mode(D#{target := New}, M, T) end)
                     || #{id := Id, group := {swarm, Sw}, data := D = #{mode := M}} <- Bs,
                        case maps:find(Sw, Ss) of {ok, #{target := Old}} -> Old =:= Tg; _ -> false end],
                    G#{swarms := maps:map(fun(_, Sm = #{target := Old}) when Old =:= Tg -> Sm#{target := New}; (_, Sm) -> Sm end, Ss)}
            end
    end
end,
%% Swarms: a locust that reaches the target of its swarm (the swarm eats
%% there, and leaves), a swarm that the rain washed to a third of its
%% locusts or less (it gives up), and the locusts that left the garden.
Swarms = fun(#{world := W}, G0 = #{time := T, boids := Bs}) ->
    [boids:remove(W, Id) || #{id := Id, group := away, pos := {X, Y}, data := #{until := U}} <- Bs,
                            X < -3 orelse X > 163 orelse Y > 93 orelse T >= U],
    Eat = fun(#{group := {swarm, Sw}, pos := P}, G = #{swarms := Ss}) ->
                  case Ss of
                      #{Sw := #{target := Tg}} -> case Reach(P, Tg) of true -> Lose(W, Tg, Leave(W, Sw, G)); false -> G end;
                      _ -> G
                  end;
             (_, G) -> G
          end,
    G1 = lists:foldl(Eat, G0, Bs),
    lists:foldl(fun({Sw, #{alive := A, size := S}}, G) when A * 3 =< S -> Leave(W, Sw, G); (_, G) -> G end,
                G1, maps:to_list(maps:get(swarms, G1)))
end,
%% A swarm comes from the sky, to a bed or a barrel that stands.
Swarm = fun(W, G = #{made := M, count := C, time := T, swarms := Ss}, Size, S) ->
    Targets = Standing(G),
    Tg = lists:nth(rand:uniform(length(Targets)), Targets),
    P = {X, _} = Point(Tg),
    E = {min(max(X + (2 * rand:uniform() - 1) * 50, 8.0), 152.0), 93.0},
    V = boids_vec:scale(boids_vec:normalize(boids_vec:sub(P, E)), S),
    D = #{kind => locust, mode => dive, swarm => M, target => Tg, speed => S, by => []},
    [boids:add(W, maps:merge(Mode(D, dive, T), #{id => {locust, C + K}, vel => V, search => 2, decide => Locust, act => Floor,
                                                  pos => boids_vec:add(E, boids_vec:scale(boids_vec:random_unit(2), 3 * math:sqrt(rand:uniform())))}))
     || K <- lists:seq(1, Size)],
    G#{made := M + 1, count := C + Size, swarms := Ss#{M => #{target => Tg, size => Size, alive => Size}}}
end,
%% Wave: the swarms of a wave come one by one, when the garden has room
%% (50 locusts at most). When all of them came and left, each bed in
%% bloom gives 100 points, and the next wave comes, with the barrels full.
%% After the last wave, you win.
Wave = fun(#{world := W}, G = #{phase := Ph, time := T, next := Next, plan := Plan, wave := N, boids := Bs, beds := Bd, score := Sc}) ->
    Locusts = length([x || #{group := Gr} <- Bs, Gr =/= rain, Gr =/= cloud]),
    {_, Size, Every, S} = lists:nth(N, Waves),
    Bloom = 100 * length([x || true <- Bd]),
    if Ph =:= play, Plan > 0, T >= Next, Locusts + Size =< 50 -> (Swarm(W, G, Size, S))#{plan := Plan - 1, next := T + Every};
       Ph =:= play, Plan =:= 0, T >= Next, Locusts =:= 0, N =:= length(Waves) -> G#{phase := won, score := Sc + Bloom};
       Ph =:= play, Plan =:= 0, T >= Next, Locusts =:= 0 -> G#{phase := clear, next := T + 3.0, score := Sc + Bloom};
       Ph =:= clear, T >= Next -> G#{phase := play, wave := N + 1, plan := element(1, lists:nth(N + 1, Waves)), next := T + 1.0,
                                     barrels := [true || _ <- Barrels]};
       true -> G
    end
end,
%% Show: the readings, the message, and the beds and the barrels as zones.
Show = fun(_, G = #{phase := Ph, wave := N, score := Sc, beds := Bd, barrels := Rs, water := Wa, storms := St}) ->
    Text = case Ph of
        play -> "Wave ~b of ~b. Move the cloud into the way of a swarm, and drop a shower.";
        clear -> "Wave ~b of ~b is over: each bed in bloom gives 100 points. The next wave comes.";
        won -> "Wave ~b of ~b is over, and the garden is safe. You win!";
        lost -> "The locusts ate the last bed in wave ~b of ~b."
    end,
    Of = fun(K, L) -> iolist_to_binary(io_lib:format("~b of ~b", [K, length(L)])) end,
    maps:remove(boids, G#{message => iolist_to_binary(io_lib:format(Text, [N, length(Waves)])),
                          readings => [{<<"Score">>, Sc}, {<<"Wave">>, Of(N, Waves)}, {<<"Beds">>, Of(length([x || true <- Bd]), Bd)},
                                       {<<"Barrels">>, Of(length([x || true <- Rs]), Rs)}, {<<"Rain">>, round(Wa)}, {<<"Large">>, St}],
                          zones => [{X - 8, 0, X + 8, 6, case B of true -> leaf; false -> rock end, <<"Bed">>} || {X, B} <- lists:zip(Beds, Bd)] ++
                                   [{X - 4, 0, X + 4, 8, case B of true -> cool; false -> rock end} || {X, B} <- lists:zip(Barrels, Rs)]})
end,

#{box => {160, 90},
  ground => none,
  kinds => [#{name => cloud, shape => raincloud, color => wool, size => 6.0},
            #{name => shower, shape => shower, color => cool, size => 1.0}, #{name => downpour, shape => shower, color => cool, size => 1.0},
            #{name => storm, shape => shower, color => plum, size => 1.0}, #{name => flood, shape => shower, color => plum, size => 1.0},
            #{name => locust, shape => locust, color => leaf, size => 1.5}, #{name => scared, shape => locust, color => warm, size => 1.5},
            #{name => leaving, shape => locust, color => rock, size => 1.5}],
  sense => #{use => #{tilt => <<"move the cloud">>, drag => false, flick => <<"spin the ball, and the cloud glides on">>,
                      tap => [<<"a shower under the cloud">>, <<"a large shower">>], pinch => <<"the size of the next shower">>},
             motion => false},
  keys => #{a => <<"Shower">>, b => <<"Large shower">>},
  boids => [#{id => cloud, group => cloud, pos => {80.0, 45.0}, perception => 1.0, max_speed => 100.0, max_force => 1.0e6,
              rules => [{Steer, 1.0}], decide => Trackball, act => Bounce, data => #{size => 10}, state => #{fling => 0, want => {0.0, 0.0}}}],
  game => #{time => 0.0, phase => play, wave => 1, plan => element(1, hd(Waves)), next => 1.0, made => 0, count => 0, swarms => #{},
            beds => [true || _ <- Beds], barrels => [true || _ <- Barrels], water => 100.0, storms => 3, size => 8.0, showers => 0,
            score => 0, cloud => {glide}, fling => {0, {0.0, 0.0}}, thrown => none, drag => none, held => []},
  step => [Snap, Controls, Rain, Swarms, Wave, Show]}.
