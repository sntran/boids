%% Deep Reef, a fork. You are the predator of a reef: catch small fish
%% for 90 seconds. A fish in a school is hard to catch, because the fish
%% near it confuse you. Split a school, and catch the fish that stay
%% alone. Swim with the arrows, and hold A for a burst. Change a rule or
%% a weight, then press Run.

%% The rocks of the reef: {X, Y, Radius}. The rule avoid moves a fish
%% around them.
Rocks = [{48.0, 66.0, 7.0}, {82.0, 42.0, 6.0}, {118.0, 64.0, 8.0}, {104.0, 18.0, 6.0}, {34.0, 24.0, 5.0}],
Seconds = 90,

%% A fish stays with its school, moves around the rocks, stays in the
%% reef, and evades the predator that it sees. No fish knows that the
%% school protects it.
Swim = [{avoid, 4.0, #{lookahead => 1.2}},
        {contain, 3.0, #{margin => 6}},
        {evade, 3.2, #{target => {group, predator}, radius => 12}},
        {separation, 1.6, #{radius => 2.6}},
        {alignment, 1.0},
        {cohesion, 1.5},
        {wander, 0.25}],
Fish = fun(Pos, Vel) ->
               #{kind => fish, group => fish, pos => Pos, vel => Vel, perception => 10,
                 min_speed => 3, max_speed => 10.5, max_force => 30, rules => Swim}
       end,
%% A school: fish in a small circle around a point, in one direction.
School = fun({X, Y}, Count) ->
                 Vel = boids_vec:scale(boids_vec:random_unit(2), 5.0),
                 [Fish({X + 0.8 * math:sqrt(I) * math:cos(I * 2.4), Y + 0.8 * math:sqrt(I) * math:sin(I * 2.4)}, Vel)
                  || I <- lists:seq(1, Count)]
         end,

%% The predator: its force is a rule of its own, a fun that reads the
%% keys. With A, it swims fast while it has stamina. After the hunt, it
%% stops.
Fins = fun(#{vel := Vel, data := #{stamina := Stamina}}, _Near, #{keys := Keys, game := #{phase := Phase}}) ->
               Axis = fun(Plus, Minus) -> (case lists:member(Plus, Keys) of true -> 1.0; false -> 0.0 end)
                                              - (case lists:member(Minus, Keys) of true -> 1.0; false -> 0.0 end) end,
               Way = case Phase of hunt -> boids_vec:normalize({Axis(right, left), Axis(up, down)}); over -> {0.0, 0.0} end,
               Speed = case lists:member(a, Keys) andalso Stamina > 0 of true -> 14.0; false -> 7.5 end,
               boids_vec:scale(boids_vec:sub(boids_vec:scale(Way, Speed), Vel), 4.0)
       end,
%% Decide: a burst uses stamina, and with no burst the stamina comes back.
Breathe = fun(#{keys := Keys, dt := Dt}, Boid = #{vel := Vel, data := Data = #{stamina := S}}) ->
                  Burst = lists:member(a, Keys) andalso S > 0 andalso boids_vec:norm(Vel) > 1.0,
                  Boid#{data := Data#{stamina := case Burst of true -> max(S - 45 * Dt, 0.0); false -> min(S + 15 * Dt, 100.0) end}}
          end,
%% Act: the predator stays in the reef and out of the rocks, and looks
%% where it swims.
OutOfRock = fun({CX, CY, R}, At) ->
                    Offset = boids_vec:sub(At, {CX, CY}),
                    case boids_vec:norm(Offset) of
                        D when D >= R + 1.0 -> At;
                        D when D == 0 -> {CX + R + 1.0, CY};
                        D -> boids_vec:add({CX, CY}, boids_vec:scale(Offset, (R + 1.0) / D))
                    end
            end,
Bound = fun(Boid = #{pos := {X, Y}, vel := {VX, VY} = Vel, data := Data = #{angle := Angle}}) ->
                Pos = lists:foldl(OutOfRock, {min(max(X, 1.0), 159.0), min(max(Y, 1.0), 89.0)}, Rocks),
                Boid#{pos := Pos, data := Data#{angle := case boids_vec:norm(Vel) > 0.5 of true -> math:atan2(VY, VX); false -> Angle end}}
        end,
Predator = #{kind => predator, id => predator, group => predator, pos => {150.0, 82.0}, perception => 8,
             max_speed => 14.0, max_force => 80, rules => [{Fins, 1.0}], decide => Breathe, act => Bound,
             data => #{kind => predator, angle => 0.0, stamina => 100.0}},

%% The steps of the game, at each tick.
%% Catch: the predator catches the fish that it touches, with a chance
%% from the number of the other fish near that fish: sure with 0 or 1,
%% and 1 in 10 with 8 or more. After a try, it waits 0.6 second.
Chance = fun(Near) when Near =< 1 -> 1.0; (Near) when Near >= 8 -> 0.1; (Near) -> 1.0 - 0.9 * (Near - 1) / 7 end,
Catch = fun(#{world := W, time := T}, G = #{phase := hunt, wait := Wait, caught := Caught, misses := Misses}) when T >= Wait ->
                {ok, #{pos := At}} = boids:lookup(W, predator),
                Fish1 = [F || F = #{group := fish} <- boids:near(W, At, 8.0)],
                case [F || F = #{dist := D} <- Fish1, D =< 2.0] of
                    [] -> G;
                    [#{id := Id, offset := O} | _] ->
                        Near = length([F || F = #{id := Other, offset := P} <- Fish1, Other =/= Id, boids_vec:dist(P, O) =< 6.0]),
                        case rand:uniform() =< Chance(Near) of
                            true -> boids:remove(W, Id), G#{caught := Caught + 1, wait := T + 0.6};
                            false -> G#{misses := Misses + 1, wait := T + 0.6}
                        end
                end;
           (_Tick, G) -> G
        end,
%% Schools: each second, the schools are the flocks of the fish
%% (boids:flocks/2). A school of 3 fish or fewer swims to the nearest
%% larger school for 3 seconds. Each 8 seconds, a new school of 5 fish
%% comes in at a side of the reef, while the reef has fewer than 40 fish.
Center = fun(Points) -> boids_vec:scale(lists:foldl(fun(P, S) -> boids_vec:add(P, S) end, {0.0, 0.0}, Points), 1 / length(Points)) end,
Schools = fun(#{world := W, time := T}, G = #{phase := hunt, second := S, joins := Joins}) when T >= S ->
                  At = maps:from_list([{Id, P} || #{id := Id, group := fish, pos := P} <- boids:snapshot(W)]),
                  Flocks = [F || Flock <- boids:flocks(W, 10), F <- [[Id || Id <- Flock, maps:is_key(Id, At)]], F =/= []],
                  {Small, Large} = lists:partition(fun(F) -> length(F) =< 3 end, Flocks),
                  Centers = [Center([maps:get(Id, At) || Id <- F]) || F <- Large],
                  Sent = lists:append([begin
                                           Here = Center([maps:get(Id, At) || Id <- F]),
                                           {_, To} = lists:min([{boids_vec:dist(C, Here), C} || C <- Centers]),
                                           [boids:update(W, Id, #{rules => [{seek, 1.6, #{target => To}} | Swim]}) || Id <- F],
                                           F
                                       end || F <- Small, Centers =/= []]),
                  S rem 8 =:= 0 andalso maps:size(At) < 40 andalso
                      [boids:add(W, F) || F <- School({lists:nth(rand:uniform(2), [6.0, 154.0]), 15 + rand:uniform() * 60}, 5)],
                  G#{second := S + 1, joins := [{T + 3.0, Sent} | Joins],
                     schools := length(Large) + length([F || F = [_, _ | _] <- Small]), alone := length([F || F = [_] <- Small])};
             (_Tick, G) -> G
          end,
%% Back: after 3 seconds, a fish that went to another school has its own
%% rules again.
Back = fun(#{world := W, time := T}, G = #{joins := Joins}) ->
               {Over, Later} = lists:partition(fun({Until, _}) -> Until =< T end, Joins),
               [boids:update(W, Id, #{rules => Swim}) || {_, Ids} <- Over, Id <- Ids],
               G#{joins := Later}
       end,
%% The end: after 90 seconds, the hunt is over. The readings for the page.
End = fun(#{world := W, time := T}, G = #{phase := Phase, caught := Caught, misses := Misses}) ->
              Phase1 = case T >= Seconds of true -> over; false -> Phase end,
              {ok, #{data := #{stamina := Stamina}}} = boids:lookup(W, predator),
              G#{phase := Phase1,
                 message => case {Phase1, Caught} of
                                {over, _} -> iolist_to_binary(io_lib:format("The time is over. You caught ~b fish, with ~b misses.", [Caught, Misses]));
                                {hunt, 0} -> <<"Swim to a fish and touch it. A fish with many fish near it is hard to catch.">>;
                                {hunt, _} -> <<"Look for a fish that is alone: it is easy to catch.">>
                            end,
                 readings => [{<<"Time">>, max(0, ceil(Seconds - T))}, {<<"Caught">>, Caught}, {<<"Misses">>, Misses},
                              {<<"Schools">>, maps:get(schools, G)}, {<<"Alone">>, maps:get(alone, G)},
                              {<<"Stamina">>, round(Stamina)}]}
      end,

#{box => {160, 90},
  ground => water,
  obstacles => Rocks,
  kinds => [#{name => fish, shape => fish, color => gold, size => 1.0},
            #{name => predator, shape => shark, color => rock, size => 2.8}],
  boids => [Predator | lists:append([School(C, 10) || C <- [{20, 45}, {64, 14}, {132, 34}, {80, 78}]])],
  keys => #{a => <<"Burst">>},
  game => #{phase => hunt, caught => 0, misses => 0, wait => 0.0, second => 1, joins => [], schools => 4, alone => 0},
  step => [Catch, Schools, Back, End]}.
