%% Night Fold, a fork. You are a sheepdog: bring the sheep into the fold
%% before the night. At night, wolves take the sheep that are outside.
%% Move with the arrows, and hold A to run. Change a rule or a weight,
%% then press Run.

%% The fold is a pen with an opening in its wall at the left.
{FX0, FY0, FX1, FY1} = {128, 30, 152, 60},
Opening = 16,
InFold = fun({X, Y}) -> X > FX0 + 1.5 andalso X < FX1 - 1.5 andalso Y > FY0 + 1.5 andalso Y < FY1 - 1.5 end,
Middle = (FY0 + FY1) / 2,

%% The fence posts are obstacles: the rule avoid moves a sheep around them.
Posts = [{X * 1.0, Y * 1.0, 1.1} || X <- lists:seq(FX0, FX1, 2), Y <- [FY0, FY1]]
     ++ [{FX1 * 1.0, Y * 1.0, 1.1} || Y <- lists:seq(FY0 + 2, FY1 - 2, 2)]
     ++ [{FX0 * 1.0, Y * 1.0, 1.1} || Y <- lists:seq(FY0 + 2, FY1 - 2, 2), abs(Y - Middle) >= Opening / 2],

%% A sheep grazes, stays near the other sheep, and flees the dog and the wolves.
Graze = [
    {avoid, 4.0, #{lookahead => 1.2}},
    {contain, 3.0, #{bounds => {{2, 2}, {158, 88}}, margin => 5}},
    {{flee, dog}, 4.0, #{target => {group, dog}, radius => 14}},
    {{flee, wolves}, 4.0, #{target => {group, wolves}, radius => 12}},
    {separation, 1.5, #{radius => 2.5}},
    {cohesion, 1.0},
    {alignment, 0.6},
    {wander, 0.5}
],
Penned = [
    {contain, 4.0, #{bounds => {{FX0 + 3, FY0 + 3}, {FX1 - 3, FY1 - 3}}, margin => 3}},
    {separation, 1.5, #{radius => 2.5}},
    {wander, 0.3}
],

%% Decide: a sheep that sees the dog or a wolf near it runs fast.
Afraid = fun(#{group := dog, dist := D}) -> D =< 14;
            (#{group := wolves, dist := D}) -> D =< 12;
            (_) -> false
         end,
SheepDecide = fun(#{neighbors := Near}, Boid = #{group := sheep}) ->
                      Speed = case lists:any(Afraid, Near) of true -> 8.0; false -> 2.2 end,
                      boids_boid:update(Boid, #{max_speed => Speed});
                 (_Seen, Boid) ->
                      Boid
              end,

%% Act: the fence stops a sheep, but at the opening. A sheep that comes
%% into the fold through the opening is penned: other group, other rules.
Through = fun({X1, Y1}, {X2, Y2}) ->
                  Line = FX0 + 1.5,
                  X1 =< Line andalso X2 > Line andalso
                      abs(Y1 + (Y2 - Y1) * (Line - X1) / (X2 - X1) - Middle) < Opening / 2
          end,
SheepAct = fun(Boid = #{group := sheep, pos := Pos, vel := Vel, state := Last}) ->
                   case {InFold(Pos), InFold(Last) orelse Through(Last, Pos)} of
                       {false, _} -> Boid#{state := Pos};
                       {true, true} -> boids_boid:update(Boid#{state := Pos}, #{group => penned, rules => Penned, max_speed => 2.0, data => #{kind => penned}});
                       {true, false} -> Boid#{pos := Last, vel := boids_vec:scale(Vel, -0.3)}
                   end;
              (Boid) ->
                   Boid
           end,

%% The dog: its force is a rule of its own, a fun that reads the keys.
Legs = fun(#{vel := Vel}, _Near, #{keys := Keys}) ->
               Axis = fun(Plus, Minus) -> (case lists:member(Plus, Keys) of true -> 1.0; false -> 0.0 end)
                                              - (case lists:member(Minus, Keys) of true -> 1.0; false -> 0.0 end) end,
               Speed = case lists:member(a, Keys) of true -> 14.0; false -> 7.0 end,
               Want = boids_vec:scale(boids_vec:normalize({Axis(right, left), Axis(up, down)}), Speed),
               boids_vec:scale(boids_vec:sub(Want, Vel), 5.0)
       end,
DogAct = fun(Boid = #{pos := {X, Y}}) -> Boid#{pos := {min(max(X, 1.0), 159.0), min(max(Y, 1.0), 89.0)}} end,

%% The wolves come at night. A wolf hunts the sheep outside the fold, and flees the dog.
Wolf = fun(Pos) ->
               #{kind => wolves, group => wolves, pos => Pos, perception => 30, max_speed => 9.5, max_force => 40,
                 rules => [{avoid, 4.0, #{lookahead => 1.0}},
                           {contain, 3.0, #{bounds => {{1, 1}, {159, 89}}, margin => 3}},
                           {flee, 5.0, #{target => {group, dog}, radius => 10}},
                           {pursue, 1.5, #{target => {group, sheep}}},
                           {wander, 0.6}]}
       end,

%% The sheep start in two groups, away from the fold and the dog.
Centers = [{35 + rand:uniform() * 70, 15 + rand:uniform() * 60} || _ <- [1, 2]],
Sheep = [begin
             {CX, CY} = lists:nth(1 + I rem 2, Centers),
             Pos = {CX + rand:uniform() * 12 - 6, CY + rand:uniform() * 12 - 6},
             #{kind => sheep, group => sheep, pos => Pos, vel => boids_vec:random_unit(2), perception => 20,
               max_speed => 2.2, rules => Graze, state => Pos, decide => SheepDecide, act => SheepAct}
         end || I <- lists:seq(1, 14)],
Dog = #{kind => dog, id => dog, group => dog, pos => {10.0, 45.0}, perception => 6, max_speed => 14,
        max_force => 80, rules => [{Legs, 1.0}], act => DogAct},

%% The steps of the game, at each tick: the count, the night, the wolves, and the end.
Day = 60, Night = 25,
Count = fun(#{world := W}, G) ->
                Rows = boids:snapshot(W),
                G#{penned := length([R || R = #{group := penned} <- Rows]),
                   outside := length([R || R = #{group := sheep} <- Rows])}
        end,
Dark = fun(#{world := W, time := T}, G = #{phase := day}) when T >= Day ->
               [{ok, _} = boids:add(W, Wolf(P)) || P <- [{2.0, 20.0}, {80.0, 88.0}, {2.0, 70.0}]],
               G#{phase := night};
          (_Tick, G) -> G
       end,
Hunt = fun(#{world := W}, G = #{lost := Lost}) ->
               Rows = boids:snapshot(W),
               Taken = lists:usort([Id || #{group := wolves, pos := P} <- Rows,
                                          #{group := sheep, id := Id, pos := Q} <- Rows, boids_vec:dist(P, Q) =< 1.6]),
               [boids:remove(W, Id) || Id <- Taken],
               G#{lost := Lost + length(Taken)}
       end,
End = fun(#{time := T}, G = #{phase := Phase, penned := In, outside := Out, lost := Lost}) ->
              Done = Phase =/= done andalso (Out =:= 0 orelse T >= Day + Night),
              Phase1 = case Done of true -> done; false -> Phase end,
              Left = max(0, round(case Phase1 of day -> Day - T; _ -> Day + Night - T end)),
              Message = case Phase1 of
                            day -> <<"Bring the sheep into the fold before the night.">>;
                            night -> <<"Night: the wolves hunt the sheep outside the fold.">>;
                            done when In * 2 >= In + Out + Lost -> <<"Well done: half of the sheep or more are in the fold.">>;
                            done -> <<"The night is over, and fewer than half of the sheep are in the fold.">>
                        end,
              Zones = [{FX0, FY0, FX1, FY1, cool, <<"Fold">>}] ++ [{0, 0, 160, 90, rock} || Phase1 =:= night],
              G#{phase := Phase1, message => Message, zones => Zones,
                 readings => [{<<"In the fold">>, In}, {<<"Lost">>, Lost}, {<<"Clock">>, Left}]}
      end,

#{box => {160, 90},
  ground => grass,
  obstacles => Posts,
  kinds => [#{name => sheep, shape => sheep, color => wool, size => 1.4},
            #{name => penned, shape => sheep, color => gold, size => 1.4},
            #{name => dog, shape => dog, color => fur, size => 2.2},
            #{name => wolves, shape => wolf, color => rock, size => 2.5}],
  boids => [Dog | Sheep],
  keys => #{a => <<"Run">>},
  game => #{phase => day, penned => 0, outside => 14, lost => 0},
  step => [Count, Dark, Hunt, End]}.
