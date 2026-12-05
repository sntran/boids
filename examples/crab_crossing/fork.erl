%% Crab Crossing, a fork. A race of crabs across lanes of fish, from the
%% beach to the rocks. The game on the site is one world that all the
%% visitors share. This fork runs in your own VM: you race 2 crabs of the
%% computer. Walk with the arrows. A slow school parts around your crab,
%% but a fast school sends it back to the beach. The first crab on the
%% rocks wins the round. Change a rule or a weight, then press Run.

%% The beach is from 0 to 20, and the rocks from 140. A crab starts at
%% the x 9. A round: a count of 3 seconds, a race of 90 seconds at most,
%% and a pause of 5 seconds.
Start = 9.0,
Finish = 140.0,
CountTime = 3.0,
RaceTime = 90.0,
Pause = 5.0,

%% The lanes: from, to, the direction of the stream (1 up, -1 down), the
%% speed of the fish, and the schools as {Y, Count}. The fish of a lane
%% at a speed of 9 or more are fast.
Lanes = [{20, 40, 1, 5.0, [{18, 5}, {63, 5}]},
         {40, 60, -1, 11.0, [{25, 5}, {70, 5}]},
         {60, 80, 1, 6.0, [{40, 5}, {85, 5}]},
         {80, 100, -1, 12.5, [{10, 5}, {55, 5}]},
         {100, 120, 1, 5.5, [{30, 5}, {75, 5}]},
         {120, 140, -1, 11.5, [{48, 5}, {88, 5}]}],

%% Each lane is a stream: the fish swim along it (flow), and stay in it
%% (contain with the box of the lane). A school stays together with
%% alignment and cohesion, which do not see the fish that come from the
%% front (oncoming false): the next lanes go the other way. A school
%% parts around a crab with dodge and separation. A fast school sees a
%% crab only 0.3 seconds ahead (the horizon of dodge): it hits the crab.
Fish = fun({From, To, Dir, Speed, _}, Pos) ->
    Fast = Speed >= 9.0,
    #{group => fish, pos => Pos, vel => {0.0, Dir * Speed}, perception => 8,
      min_speed => Speed * 0.4, max_speed => Speed, max_force => case Fast of true -> 12; false -> 24 end,
      data => #{kind => case Fast of true -> fast; false -> fish end, fast => Fast},
      rules => [{flow, 1.0, #{field => {0.0, Dir * 1.0}}},
                {contain, 4.0, #{bounds => {{From * 1.0, -1000.0}, {To * 1.0, 1000.0}}, margin => 3}},
                {dodge, 3.0, #{groups => [crab], radius => 3.0, horizon => case Fast of true -> 0.3; false -> 1.5 end}},
                {separation, 1.5, #{radius => 2.5}},
                {alignment, 0.6, #{oncoming => false}},
                {cohesion, 0.8, #{oncoming => false}}]}
end,
%% The fish of a school start in a small group in the middle of the lane.
Schools = [Fish(Lane, {(From + To) / 2 + math:cos(I * 2.4) * math:sqrt(I), Y + 1.6 * math:sin(I * 2.4) * math:sqrt(I)})
           || Lane = {From, To, _, _, List} <- Lanes, {Y, N} <- List, I <- lists:seq(1, N)],

%% The force of a crab is a rule of its own: to the velocity that its keys
%% ask for. Your crab reads the keys of the page, and a crab of the
%% computer reads the keys of its plan. A crab stops while the race does
%% not run, and while it is dazed.
Legs = fun(#{vel := V, data := #{kind := Kind}, state := #{plan := Plan, speed := S, daze := Daze}}, _Near,
           #{keys := Keys, game := #{phase := Phase}}) ->
    K = case Kind of you -> Keys; rival -> Plan end,
    On = fun(Key) -> case lists:member(Key, K) of true -> 1.0; false -> 0.0 end end,
    Want = case Phase =:= race andalso Daze =< 0 of
        true -> boids_vec:scale(boids_vec:normalize({On(right) - On(left), On(up) - On(down)}), S);
        false -> {0.0, 0.0}
    end,
    boids_vec:scale(boids_vec:sub(Want, V), 8.0)
end,
%% The plan of a crab of the computer: to the rocks, but it waits when a
%% fast school comes to the lane ahead, and it goes back when a fast
%% school comes in its lane and the lane ahead is not clear. A fish
%% comes when it passes the line of the crab in the next 1.4 seconds.
Comes = fun(#{offset := {_, DY}, vel := {_, VY}}) -> DY * VY < 0 andalso abs(DY) < abs(VY) * 1.4 + 3.0 end,
Plan = fun(Near) ->
    Threats = [DX || F = #{group := fish, data := #{fast := true}, offset := {DX, _}} <- Near, Comes(F)],
    Here = lists:any(fun(DX) -> abs(DX) < 3.0 end, Threats),
    Ahead = lists:any(fun(DX) -> DX >= 3.0 andalso DX =< 9.0 end, Threats),
    if
        Here andalso Ahead -> [left];
        Here -> [right];
        Ahead -> [];
        true -> [right]
    end
end,
%% Decide: a fast fish that touches the crab (2.0 or less) sends it back
%% to the beach, where it waits 0.8 seconds. The data keeps the hits, and
%% the place and the time of the last hit. A crab of the computer makes
%% its plan again each 0.3 seconds.
Decide = fun(#{neighbors := Near, dt := Dt, game := #{phase := race, time := T}},
             B = #{pos := {X, Y}, data := D = #{kind := Kind, hits := Hits}, state := S = #{daze := Daze, think := Think}}) ->
                 case [F || F = #{group := fish, data := #{fast := true}, dist := Dist} <- Near, Dist =< 2.0] of
                     [_ | _] when Daze =< 0 ->
                         B1 = boids_boid:update(B, #{pos => {Start, Y}, vel => {0.0, 0.0}}),
                         B1#{state := S#{daze := 0.8}, data := D#{hits := Hits + 1, splash => {X, Y, T}}};
                     _ when Kind =:= rival, Think =< 0 -> B#{state := S#{daze := Daze - Dt, plan := Plan(Near), think := 0.3}};
                     _ -> B#{state := S#{daze := Daze - Dt, think := Think - Dt}}
                 end;
            (_Seen, B) -> B
         end,
%% A crab. Its size is its number: the page shows it over the crab. A
%% crab of the computer looks farther, to see the schools that come.
Crab = fun(Kind, N, Y) ->
    #{id => {crab, N}, group => crab, pos => {Start, Y}, perception => case Kind of you -> 5; rival -> 16 end,
      max_speed => 9.0, max_force => 90, rules => [{Legs, 1.0}],
      data => #{kind => Kind, number => N, size => N, angle => 0.0, hits => 0},
      state => #{plan => [], speed => case Kind of you -> 9.0; rival -> 7.0 end, daze => 0.0, think => 0.0},
      decide => Decide,
      act => fun(C = #{pos := {CX, CY}}) -> C#{pos := {min(max(CX, 1.0), 159.0), min(max(CY, 1.0), 89.0)}} end}
end,
Crabs = [Crab(you, 1, 6.0), Crab(rival, 2, 25.0), Crab(rival, 3, 44.0)],

%% The steps of the game, at each tick.
%% Look: the time, and the crabs for the other steps.
Look = fun(#{world := W, time := T}, G) -> G#{time := T, crabs => [C || C = #{group := crab} <- boids:snapshot(W)]} end,
%% The phases of a round: count, race, then over. The first crab on the
%% rocks wins the round. After the pause, a new round starts: the crabs
%% start again on the beach.
Round = fun(#{world := W, time := T}, G = #{phase := Phase, since := Since, crabs := Cs, round := R, wins := Wins, computer := Computer}) ->
    Across = lists:reverse(lists:sort([{X, Kind} || #{pos := {X, _}, data := #{kind := Kind}} <- Cs, X >= Finish])),
    case Phase of
        count when T - Since >= CountTime -> G#{phase := race, since := T};
        race when Across =/= [] ->
            {_, Winner} = hd(Across),
            G1 = G#{phase := over, since := T, winner := Winner},
            case Winner of you -> G1#{wins := Wins + 1}; rival -> G1#{computer := Computer + 1} end;
        race when T - Since >= RaceTime -> G#{phase := over, since := T, winner := none};
        over when T - Since >= Pause ->
            [boids:remove(W, Id) || #{id := Id} <- Cs],
            [{ok, _} = boids:add(W, C) || C <- Crabs],
            G#{phase := count, since := T, round := R + 1, winner := none};
        _ -> G
    end
end,
%% The readings, the message and the marks for the page: a splash where
%% a fast fish hit a crab.
Show = fun(#{time := T}, G = #{phase := Phase, since := Since, crabs := Cs, round := R, wins := Wins, computer := Computer, winner := Winner}) ->
    Hits = lists:sum([H || #{data := #{kind := you, hits := H}} <- Cs]),
    Text = fun(Parts) -> iolist_to_binary([case is_integer(P) of true -> integer_to_binary(P); false -> P end || P <- Parts]) end,
    Message = case {Phase, Winner} of
        {count, _} -> Text([<<"Round ">>, R, <<". The race starts in ">>, ceil(CountTime - (T - Since)), <<". Reach the rocks first.">>]);
        {race, _} when Hits > 0 -> Text([<<"A fast school sent you back to the beach. Hits: ">>, Hits, <<". Go again!">>]);
        {race, _} -> <<"Go! Cross the lanes to the rocks. A slow school parts around you. A fast school sends you back.">>;
        {over, you} -> Text([<<"You win round ">>, R, <<"! The next round starts soon.">>]);
        {over, rival} -> Text([<<"A crab of the computer wins round ">>, R, <<". The next round starts soon.">>]);
        {over, none} -> <<"No crab reached the rocks in time. The next round starts soon.">>
    end,
    Time = case Phase of race -> floor(T - Since); _ -> 0 end,
    maps:remove(crabs, G#{message => Message,
                          marks => [{X, Y, warm, 2.5 * (1 - (T - At))} || #{data := #{splash := {X, Y, At}}} <- Cs, T - At < 1.0],
                          readings => [{<<"Round">>, R}, {<<"Your wins">>, Wins}, {<<"Computer wins">>, Computer}, {<<"Hits">>, Hits},
                                       {<<"Time">>, Text([Time, <<" s">>])}]})
end,

#{box => {160, 90},
  wrap => true,
  ground => water,
  kinds => [#{name => fish, shape => fish, color => cool, size => 0.9},
            #{name => fast, shape => fish, color => warm, size => 1.0},
            #{name => you, shape => crab, color => gold, size => 1.8},
            #{name => rival, shape => crab, color => fur, size => 1.8}],
  obstacles => [{150, 76, 4}, {154, 46, 5}, {149, 17, 4}],
  paths => [[{X, 0}, {X, 90}] || {_, X, _, _, _} <- lists:droplast(Lanes)],
  boids => Crabs ++ Schools,
  game => #{time => 0.0, phase => count, since => 0.0, round => 1, wins => 0, computer => 0, winner => none,
            zones => [{0, 0, 20, 90, gold, <<"Beach">>}, {Finish, 0, 160, 90, rock, <<"Rocks">>}]},
  step => [Look, Round, Show]}.
