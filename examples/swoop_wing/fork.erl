%% Swoop Wing, a fork. Move your ship along the ground with the arrows,
%% and shoot with A. Wings of swifts fly in along curved paths and take
%% their places in a formation. Then a wing dives at your ship behind its
%% leader. Shoot a leader, and its wing scatters until a new leader takes
%% it. Change a rule or a weight, then press Run.

Width = 160.0,
Ground = 6.0,

%% The path of a wing that flies in: two cubic curves, each as 7 points.
Bezier = fun({X0, Y0}, {X1, Y1}, {X2, Y2}, {X3, Y3}) ->
                 [begin
                      T = K / 6,
                      {A, B, C, D} = {(1 - T) * (1 - T) * (1 - T), 3 * (1 - T) * (1 - T) * T, 3 * (1 - T) * T * T, T * T * T},
                      {A * X0 + B * X1 + C * X2 + D * X3, A * Y0 + B * Y1 + C * Y2 + D * Y3}
                  end || K <- lists:seq(0, 6)]
         end,
Curves = fun([P0, P1, P2, P3], [Q1, Q2, Q3]) -> Bezier(P0, P1, P2, P3) ++ tl(Bezier(P3, Q1, Q2, Q3)) end,
Mirror = fun(Points) -> [{Width - X, Y} || {X, Y} <- Points] end,
Side = Curves([{2.0, 80.0}, {44.0, 82.0}, {36.0, 30.0}, {80.0, 28.0}], [{118.0, 26.0}, {120.0, 52.0}, {100.0, 56.0}]),
High = Curves([{40.0, 88.0}, {40.0, 50.0}, {14.0, 34.0}, {44.0, 24.0}], [{74.0, 14.0}, {96.0, 36.0}, {78.0, 50.0}]),
Paths = [Side, Mirror(Side), High, Mirror(High)],

%% The formation: 2 rows of 12 places, 8 apart. Each half of a row has
%% one wing. The formation moves slowly from side to side.
Slots = fun(K, Size) ->
                Cols = case K rem 2 of 0 -> lists:seq(6 - Size, 5); 1 -> lists:seq(6, 5 + Size) end,
                Middle = lists:nth(Size div 2 + 1, Cols),
                [{(Col - 5.5) * 8.0, element(K div 2 + 1, {80.0, 72.0})} || Col <- [Middle | Cols -- [Middle]]]
        end,
Place = fun({DX, Y}, Leader, T) ->
                {Width / 2 + 10.0 * math:sin(2 * math:pi() * T / 8.0) + DX, Y + case Leader of true -> 2.0; false -> 0.0 end}
        end,

%% The rules of a swift in each mode.
Birds = #{radius => 2.5, groups => [birds]},
Rules = fun(enter, Path, _) -> {[{follow, 3.0, #{path => Path, ahead => 6.0, predict => 0.3}}, {separation, 1.5, Birds}], 24.0};
           (form, Place1, _) -> {[{arrive, 3.0, #{target => Place1, slow_radius => 5.0}}, {separation, 1.0, Birds}], 24.0};
           (dive, _, Speed) -> {[{pursue, 3.0, #{target => {boid, ship}, max_time => 1.5}}, {separation, 1.0, Birds}], Speed};
           (escort, _, Speed) -> {[{leader, 3.0, #{target => {related, follows}, distance => 3.0, slow_radius => 4.0}},
                                   {separation, 1.5, Birds}], Speed * 1.5};
           (scatter, Point, _) -> {[{flee, 3.0, #{target => Point, radius => 20.0}},
                                    {separation, 3.0, #{radius => 9.0, groups => [birds]}},
                                    {contain, 2.0, #{margin => 8.0}}], 20.0}
        end,
Switch = fun(Boid = #{data := Data}, Mode, Arg) ->
                 {R, Speed} = Rules(Mode, Arg, 22.0),
                 Size = case Mode of dive -> 1; escort -> 1; scatter -> 2; _ -> 0 end,
                 boids_boid:update(Boid, #{rules => R, max_speed => Speed,
                                           max_force => case Mode of escort -> 100.0; _ -> 60.0 end,
                                           data => Data#{mode := Mode, size => Size}})
         end,

%% Decide: the mode of a swift. The game tells it when its wing dives
%% (dives), and when its leader fell (scatters).
Swift = fun(#{game := #{time := T, dives := Dives, scatters := Scatters}, related := Related, lookup := Lookup},
            Boid = #{id := Id, pos := {_, Y} = Pos,
                     data := #{wing := K, leader := Leader, mode := Mode, slot := Slot},
                     state := State = #{path := Path, dove := Dove}}) ->
                Home = Place(Slot, Leader, T + 0.2),
                case {Mode, maps:get(K, Scatters, none), maps:get(K, Dives, none)} of
                    {scatter, {_, Until}, _} when T < Until -> Boid;
                    {scatter, _, _} -> Switch(Boid, form, Home);
                    {_, {Point, Until}, _} when T < Until -> Switch(Boid, scatter, Point);
                    {enter, _, _} ->
                        case boids_vec:dist(Pos, lists:last(Path)) < 6.0 of
                            true -> Switch(Boid, form, Home);
                            false -> Boid
                        end;
                    {form, _, {Until, Escorts}} when Until =/= Dove, T < Until ->
                        case {Leader, lists:member(Id, Escorts)} of
                            {true, _} -> (Switch(Boid, dive, none))#{state := State#{dove := Until}};
                            {_, true} -> (Switch(Boid, escort, none))#{state := State#{dove := Until}};
                            _ -> boids_boid:update(Boid, #{rules => element(1, Rules(form, Home, 0))})
                        end;
                    {dive, _, _} when Y < 12.0 -> Switch(Boid, form, Home);
                    {dive, _, {Until, _}} when T < Until -> Boid;
                    {dive, _, _} -> Switch(Boid, form, Home);
                    {escort, _, _} ->
                        Diving = case Related(Id, follows) of
                                     [L | _] -> case Lookup(L) of {ok, #{data := #{mode := dive}}} -> true; _ -> false end;
                                     [] -> false
                                 end,
                        case Diving andalso Y >= 12.0 of
                            true -> Boid;
                            false -> Switch(Boid, form, Home)
                        end;
                    {form, _, _} -> boids_boid:update(Boid, #{rules => element(1, Rules(form, Home, 0))})
                end
        end,
Bird = fun(Id, K, Slot, Path, Leader) ->
               {R, Speed} = Rules(enter, Path, 0),
               #{id => Id, group => birds, pos => hd(Path), vel => boids_vec:scale(boids_vec:normalize(boids_vec:sub(lists:nth(2, Path), hd(Path))), 16.0),
                 perception => 9.5, max_speed => Speed, max_force => 60.0, rules => R,
                 data => #{kind => case Leader of true -> leaders; false -> swifts end, wing => K, leader => Leader,
                           mode => enter, slot => Slot, size => 0},
                 state => #{path => Path, dove => none}, decide => Swift}
       end,

%% The ship: its force is a rule of its own, a fun that reads the keys.
Drive = fun(#{vel := {VX, _}}, _Near, #{keys := Keys}) ->
                Want = (case lists:member(right, Keys) of true -> 34.0; false -> 0.0 end)
                     - (case lists:member(left, Keys) of true -> 34.0; false -> 0.0 end),
                {(Want - VX) * 6.0, 0.0}
        end,
Ship = #{kind => ship, id => ship, group => ship, pos => {80.0, Ground}, perception => 6.0, max_speed => 40.0,
         max_force => 400.0, rules => [{Drive, 1.0}],
         decide => fun(#{game := #{time := T, safe := Safe}}, B = #{data := D}) -> B#{data := D#{size => case T < Safe of true -> 2; false -> 1 end}} end,
         act => fun(B = #{pos := {X, _}, vel := {VX, _}}) ->
                        Along = min(max(X, 4.0), 156.0),
                        B#{pos := {Along, Ground}, vel := {case Along == X of true -> VX; false -> 0.0 end, 0.0}}
                end,
         data => #{kind => ship, angle => math:pi() / 2, size => 2}},
Shot = fun(Kind, Pos, Vel) ->
               Speed = boids_vec:norm(Vel),
               #{kind => Kind, group => Kind, pos => Pos, vel => Vel, min_speed => Speed, max_speed => Speed,
                 perception => 1.0, rules => [], data => #{kind => Kind}}
       end,

%% The steps of the game, at each tick.
%% Look: the time, and the boids for the other steps.
Look = fun(#{world := W, time := T}, G) -> G#{time := T, boids => boids:snapshot(W)} end,
%% Shoot: a spark each 0.28 seconds while A is down, 2 in the sky at most.
Shoot = fun(#{world := W, keys := Keys, time := T}, G = #{boids := Boids, reload := Reload}) ->
                Sparks = [S || S = #{group := sparks} <- Boids],
                case {lists:member(a, Keys) andalso T >= Reload andalso length(Sparks) < 2, [P || #{id := ship, pos := P} <- Boids]} of
                    {true, [{X, Y}]} ->
                        {ok, _} = boids:add(W, Shot(sparks, {X, Y + 2.5}, {0.0, 64.0})),
                        G#{reload := T + 0.28};
                    _ -> G
                end
        end,
%% Hits: a spark hits a swift, a quill or a swift hits the ship, and a
%% shot that leaves the sky goes. A fallen leader scatters its wing.
Points = fun(#{mode := M, leader := L}) -> 50 * (case M of dive -> 2; escort -> 2; _ -> 1 end) * (case L of true -> 3; false -> 1 end) end,
Hits = fun(#{world := W, time := T}, G = #{boids := Boids, score := Score, ships := Ships, safe := Safe, scatters := Scatters}) ->
               Swifts = [B || B = #{group := birds} <- Boids],
               [#{pos := ShipPos}] = [B || B = #{id := ship} <- Boids],
               Hit = [{S, B} || #{group := sparks, id := S, pos := P} <- Boids, B = #{pos := Q} <- Swifts, boids_vec:dist(P, Q) < 3.0],
               Down = lists:usort([B || {_, B} <- Hit]),
               [boids:remove(W, Id) || Id <- lists:usort([S || {S, _} <- Hit]) ++ [Id || #{id := Id} <- Down]],
               [boids:remove(W, Id) || #{id := Id, group := Group, pos := {X, Y}} <- Boids, Group =:= sparks orelse Group =:= quills,
                                       Y > 92 orelse Y < -2 orelse X < -2 orelse X > 162],
               Scatter = maps:from_list([{K, {P, T + 1.4}} || #{pos := P, data := #{leader := true, wing := K}} <- Down]),
               Touch = T >= Safe andalso
                   [B || B = #{group := Group, pos := P} <- Boids, Group =:= birds orelse Group =:= quills,
                         boids_vec:dist(P, ShipPos) < 3.0] =/= [],
               Lost = case Touch of true -> 1; false -> 0 end,
               G#{score := Score + lists:sum([Points(D) || #{data := D} <- Down]),
                  ships := Ships - Lost, safe := case Touch of true -> T + 2.0; false -> Safe end,
                  scatters := maps:merge(Scatters, Scatter)}
       end,
%% Quills: a leader that dives throws a quill at the ship below it.
Quills = fun(#{world := W, time := T}, G = #{boids := Boids, throw := Throw}) ->
                 [#{pos := {SX, SY} = Ship1}] = [B || B = #{id := ship} <- Boids],
                 Aims = [P || #{pos := {X, Y} = P, data := #{mode := dive}} <- Boids, Y - SY > 16, Y - SY < 50, abs(X - SX) < 14],
                 case {Aims, T >= Throw} of
                     {[P | _], true} ->
                         Aim = boids_vec:normalize(boids_vec:sub(Ship1, P)),
                         {ok, _} = boids:add(W, Shot(quills, boids_vec:add(P, boids_vec:scale(Aim, 2.0)), boids_vec:scale(Aim, 30.0))),
                         G#{throw := T + 0.6};
                     _ -> G
                 end
         end,
%% Waves: a wave starts when the wave before it is gone. Its wings fly in
%% one after the other, the leader first. Each other swift of a wing gets
%% the relation follows to the leader.
Waves = fun(#{world := W, time := T}, G = #{boids := Boids, waves := Waves0, queue := Queue, wave := Wave}) ->
                Swifts = [B || B = #{group := birds} <- Boids],
                {Queue1, Wave1, Rest} =
                    case {Swifts, Queue, Waves0} of
                        {[], [], [Sizes | More]} ->
                            New = [{T + 1.0 + K * 1.8 + I * 0.3, {swift, Wave + 1, K, I}, K, Slot, lists:nth(K + 1, Paths), I =:= 0}
                                   || {K, Size} <- lists:enumerate(0, Sizes), {I, Slot} <- lists:enumerate(0, Slots(K, Size))],
                            {New, Wave + 1, More};
                        _ -> {Queue, Wave, Waves0}
                    end,
                {Due, Later} = lists:partition(fun(Entry) -> element(1, Entry) =< T end, Queue1),
                [begin
                     {ok, _} = boids:add(W, Bird(Id, K, Slot, Path, Leader)),
                     Leader orelse [boids:relate(W, Id, follows, L) || #{id := L, data := #{wing := K1, leader := true}} <- Boids, K1 =:= K]
                 end || {_, Id, K, Slot, Path, Leader} <- Due],
                G#{queue := Later, wave := Wave1, waves := Rest}
        end,
%% Dive: each 4.5 seconds, a wing in the formation dives: its leader, and
%% 2 of its swifts.
Dive = fun(#{time := T}, G = #{boids := Boids, next := Next, dives := Dives}) when T >= Next ->
               Ready = [K || #{data := #{leader := true, mode := form, wing := K}} <- Boids],
               case Ready of
                   [] -> G#{next := T + 0.5};
                   _ ->
                       K = lists:nth(rand:uniform(length(Ready)), Ready),
                       Escorts = lists:sublist([Id || #{id := Id, data := #{wing := K1, leader := false}} <- Boids, K1 =:= K], 2),
                       G#{next := T + 4.5, dives := Dives#{K => {T + 5.0, Escorts}}}
               end;
          (_Tick, G) -> G
       end,
%% Lead: after a scatter, the swift of the wing nearest to the place of
%% the old leader is the new leader. The other swifts follow it.
Lead = fun(#{world := W, time := T}, G = #{boids := Boids, scatters := Scatters}) ->
               Over = [K || {K, {_, Until}} <- maps:to_list(Scatters), Until =< T],
               [case lists:sort([{abs(element(1, S)) + element(2, S), B} || B = #{data := #{wing := K1, slot := S}} <- Boids, K1 =:= K]) of
                    [] -> ok;
                    [{_, #{id := New, data := D}} | Others] ->
                        boids:update(W, New, #{data => D#{leader := true, kind := leaders}}),
                        [begin
                             [boids:unrelate(W, Id, follows, Old) || Old <- boids:related(W, Id, follows)],
                             boids:relate(W, Id, follows, New)
                         end || {_, #{id := Id}} <- Others]
                end || K <- Over],
               G#{scatters := maps:without(Over, Scatters)}
       end,
%% The end: all the waves are gone, or all the ships. The readings, and
%% the places of the formation for the page.
End = fun(#{world := W, time := T}, G = #{boids := Boids, score := Score, ships := Ships, wave := Wave, waves := Rest, queue := Queue}) ->
              Swifts = [B || B = #{group := birds} <- Boids],
              Phase = if Ships =< 0 -> lost; Rest =:= [], Queue =:= [], Swifts =:= [], Wave > 0 -> won; true -> play end,
              Phase =/= play andalso boids:set_time_scale(W, 0.0),
              maps:remove(boids, G#{message => case Phase of
                                                    won -> <<"All the waves are gone. You win!">>;
                                                    lost -> <<"All your ships are gone.">>;
                                                    play -> <<"Shoot a leader with a gold crest, and its wing scatters.">>
                                                end,
                                    readings => [{<<"Score">>, Score}, {<<"Ships">>, max(Ships, 0)}, {<<"Wave">>, Wave}],
                                    marks => [{X, Y, wool, 0.9} || #{data := #{slot := S, leader := L}} <- Swifts, {X, Y} <- [Place(S, L, T)]]})
      end,

#{box => {Width, 90},
  ground => night,
  kinds => [#{name => ship, shape => skiff, color => warm, size => 2.6},
            #{name => swifts, shape => swift, color => wool, size => 2.0},
            #{name => leaders, shape => swift, color => gold, size => 2.4},
            #{name => sparks, shape => spark, color => warm, size => 0.55},
            #{name => quills, shape => quill, color => plum, size => 1.1}],
  boids => [Ship],
  keys => #{a => <<"Shoot">>},
  game => #{time => 0.0, score => 0, ships => 3, safe => 2.0, reload => 0.0, throw => 0.0, next => 6.0,
            wave => 0, waves => [[5, 5], [5, 5, 6]], queue => [], dives => #{}, scatters => #{}},
  step => [Look, Shoot, Hits, Quills, Waves, Dive, Lead, End]}.
