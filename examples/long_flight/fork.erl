%% Long Flight, a fork. Lead a flock of birds to the exit of each land,
%% past rocks and hawks. You never control a bird: you give the flock
%% its rules. After each land, take one card with Left, Up or Right: a
%% card adds a rule, or changes the birds. B puts the last rule first (the
%% first rule uses the force first). A flies to the next land. Change a
%% rule, a weight or a card, then press Run.

Exit = 150,
Time = 90.0,
%% The ids of the boids of a group near a point. A small fun with few
%% variables runs fast in a fork.
Near = fun(W, Pos, Radius, Group) -> [map_get(id, B) || B <- boids:near(W, Pos, Radius), map_get(group, B) =:= Group] end,
Sees = fun(Neighbors, Group) -> [N || N <- Neighbors, map_get(group, N) =:= Group] =/= [] end,

%% The deck of a new run: the rules of each bird, in their order (with
%% combine => priority, the first rule uses the force first), and what
%% the cards change.
Deck = #{rules => [{flow, 1.0, #{field => {1, 0}}},
                   {separation, 1.5, #{radius => 3}},
                   {alignment, 1.0, #{}},
                   {cohesion, 1.0, #{}}],
         speed => 10, perception => 10, birds => 30, scatter => false, elders => false},

%% A card for a rule: a rule that the deck has gets 0.5 more weight, and
%% a new rule goes at the end of the deck.
Rule = fun(New = {Name, _, _}) ->
               fun(D = #{rules := Rules}) ->
                       case lists:keyfind(Name, 1, Rules) of
                           {Name, Weight, Options} -> D#{rules := lists:keyreplace(Name, 1, Rules, {Name, Weight + 0.5, Options})};
                           false -> D#{rules := Rules ++ [New]}
                       end
               end
       end,
%% The cards: a title, and a fun that changes the deck. Add a card of
%% your own here.
Cards = [{<<"Avoid the rocks">>, Rule({avoid, 4.0, #{lookahead => 1.5}})},
         {<<"Evade the hawks">>, Rule({evade, 3.0, #{target => {group, hawks}, radius => 16}})},
         {<<"Dodge">>, Rule({dodge, 2.0, #{}})},
         {<<"Stay together">>, Rule({cohesion, 1.0, #{}})},
         {<<"Keep a distance">>, Rule({separation, 1.5, #{radius => 3}})},
         {<<"One direction">>, Rule({alignment, 1.0, #{}})},
         {<<"Go to the exit">>, Rule({flow, 1.0, #{field => {1, 0}}})},
         {<<"Fast wings">>, fun(D = #{speed := Speed}) -> D#{speed := Speed + 2} end},
         {<<"Sharp eyes">>, fun(D = #{perception := Eyes}) -> D#{perception := Eyes + 4} end},
         {<<"New chicks">>, fun(D = #{birds := Birds}) -> D#{birds := Birds + 5} end},
         {<<"Scatter">>, fun(D) -> D#{scatter := true} end},
         {<<"Elders">>, fun(D = #{rules := Rules}) ->
                                D#{elders := true, rules := Rules ++ [{leader, 1.5, #{target => {related, follows}}}]}
                        end}],
%% Three cards. Scatter and Elders come one time only. While the deck has
%% no rule for the rocks, the offer has that card: without it, the rocks
%% take a third of the flock.
Shuffle = fun(List) -> [C || {_, C} <- lists:sort([{rand:uniform(), C} || C <- List])] end,
Offer = fun(#{rules := Rules, scatter := Scatter, elders := Elders}) ->
                Can = [C || C = {Title, _} <- Cards, not (Scatter andalso Title =:= <<"Scatter">>),
                            not (Elders andalso Title =:= <<"Elders">>)],
                case lists:keymember(avoid, 1, Rules) of
                    true -> lists:sublist(Shuffle(Can), 3);
                    false -> Shuffle([hd(Cards) | lists:sublist(Shuffle(tl(Can)), 2)])
                end
        end,

%% Decide, with the card Scatter: while a bird sees a hawk, the rules of
%% the scatter go before its deck. Its state is {Mode, Deck}.
Fright = [{evade, 4.0, #{target => {group, hawks}}}, {{separation, scatter}, 3.0, #{}}],
Startle = fun(Seen, Boid) ->
                  {Mode, Rules} = map_get(state, Boid),
                  case {Sees(map_get(neighbors, Seen), hawks), Mode} of
                      {true, deck} -> boids_boid:update(Boid, #{rules => Fright ++ Rules, state => {scatter, Rules}});
                      {false, scatter} -> boids_boid:update(Boid, #{rules => Rules, state => {deck, Rules}});
                      _ -> Boid
                  end
          end,
Bird = fun(Id, Pos, Elder, #{rules := Rules, speed := Speed, perception := Eyes, scatter := Scatter}) ->
               B = #{id => Id, kind => case Elder of true -> elders; false -> birds end, group => birds, pos => Pos,
                     vel => {Speed / 2, 0.0}, max_speed => Speed, min_speed => 4, perception => Eyes, combine => priority,
                     rules => Rules, state => {deck, Rules}},
               case Scatter of true -> B#{decide => Startle}; false -> B end
       end,

%% A hawk wanders, and hunts a bird that it sees. After a catch it rests
%% for 3 seconds: the game tells it (rest has the end of the rest of each
%% hawk). Its state is its mode.
Resting = [{avoid, 4.0, #{lookahead => 1.5}}, {wander, 1.0}, {cruise, 0.5, #{speed => 4.0}}],
Hunting = [{avoid, 4.0, #{lookahead => 1.5}}, {pursue, 1.0, #{target => {group, birds}}}],
Prowl = fun(Seen, Boid) ->
                Game = map_get(game, Seen),
                Rests = maps:get(map_get(id, Boid), map_get(rest, Game), 0) > map_get(time, Game),
                Mode = case Rests orelse not Sees(map_get(neighbors, Seen), birds) of true -> rests; false -> hunts end,
                case map_get(state, Boid) of
                    Mode -> Boid;
                    _ -> boids_boid:update(Boid, #{rules => case Mode of rests -> Resting; hunts -> Hunting end, state => Mode})
                end
        end,
Hawk = fun(Id, Pos) ->
               #{id => Id, kind => hawks, group => hawks, pos => Pos, perception => 22, max_speed => 13, combine => priority,
                 rules => Resting, state => rests, decide => Prowl}
       end,

%% Land N: its rocks, its hawks, and the birds of the deck. With the card
%% Elders, 3 birds are elders, and each other bird follows the nearest
%% elder (the relation follows, for the rule leader).
Land = fun(N, Deck1 = #{birds := Count, elders := Elders}) ->
               Rocks = [{45 + rand:uniform() * 80, 8 + rand:uniform() * 74, 4 + rand:uniform() * 4} || _ <- lists:seq(1, N + 2)],
               Hawks = [Hawk({hawk, N, K}, {60 + rand:uniform() * 80, rand:uniform() * 90}) || K <- lists:seq(1, 1 + N div 2)],
               Flock = [{{bird, N, K}, {5 + rand:uniform() * 20, 5 + rand:uniform() * 80}, Elders andalso K =< 3}
                        || K <- lists:seq(1, Count)],
               Heads = [{Id, Pos} || {Id, Pos, true} <- Flock],
               Follows = [{Id, follows, element(2, lists:min([{boids_vec:dist(Pos, At), E} || {E, At} <- Heads]))}
                          || {Id, Pos, false} <- Flock, Heads =/= []],
               #{rocks => Rocks, boids => Hawks ++ [Bird(Id, Pos, Elder, Deck1) || {Id, Pos, Elder} <- Flock],
                 relations => Follows}
       end,
First = Land(1, Deck),

%% The steps of the game, at each tick.
%% The rows of the boids of a group, and the ids of the birds at the
%% exit. Small funs with few variables run fast in a fork.
Of = fun(Rows, Group) -> [R || R <- Rows, map_get(group, R) =:= Group] end,
Home = fun(Birds) -> [map_get(id, B) || B <- Birds, element(1, map_get(pos, B)) >= Exit] end,
%% A hawk that rests not and touches a bird catches it: {Hawk, Bird}.
Catches = fun(W, T, Rests, Hawks) ->
                  [{map_get(id, H), hd(Prey)} || H <- Hawks, maps:get(map_get(id, H), Rests, 0) =< T,
                                                 Prey <- [Near(W, map_get(pos, H), 1.5, birds)], Prey =/= []]
          end,
InRocks = fun(W, Rocks) -> [B || {X, Y, R} <- Rocks, B <- Near(W, {X, Y}, R, birds)] end,
Text = fun(Format, Args) -> iolist_to_binary(io_lib:format(Format, Args)) end,

%% The message and the zones of the page, for each phase. Between two
%% lands, the zones show the three cards and the rules of the deck.
Board = fun(#{phase := choosing, offer := Hand, picked := Picked, deck := #{rules := Rules, speed := Speed, perception := Eyes}}) ->
                [{6 + 47 * (K - 1), 52, 50 + 47 * (K - 1), 80, case Picked of 0 -> gold; K -> cool; _ -> rock end,
                  Text("~s: ~s", [Key, Title])} || {K, Key, {Title, _}} <- lists:zip3([1, 2, 3], ["Left", "Up", "Right"], Hand)]
                    ++ [{6, 46 - 5 * K, 74, 50 - 5 * K, wool, Text("~b. ~s ~.1f", [K, Name, Weight * 1.0])}
                        || {K, {Name, Weight, _}} <- lists:enumerate(Rules)]
                    ++ [{80, 41, 144, 45, wool, Text("Speed ~b. The birds see ~b.", [Speed, Eyes])}];
           (_G) -> []
        end,
Message = fun(#{phase := flying, land := N, deck := #{rules := Rules}}) ->
                  Text("Land ~b: the flock flies to the exit. The rules, the first first: ~s.",
                       [N, lists:join(", ", [atom_to_list(Name) || {Name, _, _} <- Rules])]);
             (#{phase := choosing, land := N, safe := Safe, lost := Lost}) ->
                  Text("Land ~b is done: ~b birds are safe, and ~b are lost. Take one card with Left, Up or Right. "
                       "B puts the last rule first. A: fly to land ~b.", [N, Safe, Lost, N + 1]);
             (#{phase := over, land := N}) ->
                  Text("The run is over in land ~b: no bird is left. Press A to start again.", [N])
          end,
Show = fun(G) -> G#{message => Message(G), zones => [{Exit, 0, 160, 90, cool, <<"Exit">>} | Board(G)]} end,

%% The end of a land: the hawks go. With safe birds, the person takes a
%% card, and the next land has the safe birds. With no safe bird, the run
%% is over.
Over = fun(W, G = #{safe := Safe, deck := Deck1}) ->
               [boids:remove(W, map_get(id, H)) || H <- Of(boids:snapshot(W), hawks)],
               Show(case Safe of
                        0 -> G#{phase := over};
                        _ -> G#{phase := choosing, offer := Offer(Deck1), picked := 0, deck := Deck1#{birds := Safe}}
                    end)
       end,
%% A land: a hawk that touches a bird catches it, a bird in a rock is
%% lost, and a bird at the exit is safe. The world removes them. After 90
%% seconds, the birds that are still in the land are lost.
Fly = fun(#{world := W, time := T}, G = #{phase := flying}) ->
              Rows = boids:snapshot(W),
              Birds = Of(Rows, birds),
              Safe = Home(Birds),
              Late = case T > map_get(deadline, G) of true -> [map_get(id, B) || B <- Birds]; false -> [] end,
              Caught = Catches(W, T, map_get(rest, G), Of(Rows, hawks)),
              Lost = lists:usort([B || {_, B} <- Caught] ++ InRocks(W, map_get(rocks, G)) ++ Late) -- Safe,
              [boids:remove(W, B) || B <- Safe ++ Lost],
              G1 = G#{safe := map_get(safe, G) + length(Safe), lost := map_get(lost, G) + length(Lost),
                      alive := length(Birds) - length(Safe) - length(Lost),
                      rest := maps:merge(map_get(rest, G), maps:from_list([{H, T + 3.0} || {H, _} <- Caught]))},
              case map_get(alive, G1) of 0 -> Over(W, G1); _ -> G1 end;
         (_Tick, G) -> G
      end,
%% A new land: its rocks in place of the rocks before, its hawks, its
%% birds and their relations.
Start = fun(W, N, Deck1, T, G) ->
                #{rocks := Rocks, boids := Boids, relations := Follows} = Land(N, Deck1),
                [boids:remove_obstacle(W, {rock, K}) || K <- lists:seq(0, length(map_get(rocks, G)) - 1)],
                [boids:set_obstacle(W, {rock, K}, {X, Y}, R) || {K, {X, Y, R}} <- lists:enumerate(0, Rocks)],
                [{ok, _} = boids:add(W, B) || B <- Boids],
                [boids:relate(W, From, follows, To) || {From, follows, To} <- Follows],
                Show(G#{phase := flying, land := N, deck := Deck1, rocks := Rocks, safe := 0, lost := 0,
                        alive := map_get(birds, Deck1), offer := [], picked := 0, deadline := T + Time})
        end,
%% Between two lands: Left, Up and Right take the first, the second or
%% the third card (one card for each land). B puts the last rule first.
%% A flies to the next land. After the end of a run, A starts again.
Pressed = fun(#{keys := Keys}, #{was := Was}) -> Keys -- Was end,
Choose = fun(_Tick, G = #{phase := flying}) -> G;
            (Tick = #{world := W, time := T}, G = #{phase := choosing, offer := Hand, picked := Picked, land := N,
                                                    deck := Deck1 = #{rules := Rules}}) ->
                 Keys = Pressed(Tick, G),
                 Pick = [K || {Key, K} <- [{left, 1}, {up, 2}, {right, 3}], lists:member(Key, Keys)],
                 case {Pick, lists:member(b, Keys), lists:member(a, Keys)} of
                     {[K | _], _, _} when Picked =:= 0 ->
                         {_, Take} = lists:nth(K, Hand),
                         Show(G#{deck := Take(Deck1), picked := K});
                     {_, true, _} -> Show(G#{deck := Deck1#{rules := [lists:last(Rules) | lists:droplast(Rules)]}});
                     {_, _, true} -> Start(W, N + 1, Deck1, T, G);
                     _ -> G
                 end;
            (Tick = #{world := W, time := T}, G = #{phase := over}) ->
                 case lists:member(a, Pressed(Tick, G)) of
                     true -> Start(W, 1, Deck, T, G);
                     false -> G
                 end
         end,
%% The readings of the page, the time of the game (for the hawks) and
%% the keys (to see a new press at the next tick).
View = fun(#{keys := Keys, time := T}, G) ->
               Left = case map_get(phase, G) of flying -> max(0, round(map_get(deadline, G) - T)); _ -> 0 end,
               G#{was := Keys, time := T,
                  readings => [{<<"Land">>, map_get(land, G)}, {<<"Birds">>, map_get(alive, G)}, {<<"Safe">>, map_get(safe, G)},
                               {<<"Lost">>, map_get(lost, G)}, {<<"Seconds">>, Left}]}
       end,

#{box => {160, 90},
  ground => grass,
  kinds => [#{name => birds, shape => bird, color => ink, size => 1.4},
            #{name => hawks, shape => bird, color => warm, size => 2.8},
            #{name => elders, shape => bird, color => plum, size => 1.8}],
  obstacles => map_get(rocks, First),
  boids => map_get(boids, First),
  relations => map_get(relations, First),
  keys => #{a => <<"Fly">>, b => <<"Order">>},
  game => Show(#{phase => flying, land => 1, deck => Deck, rocks => map_get(rocks, First), alive => map_get(birds, Deck),
                 safe => 0, lost => 0, rest => #{}, offer => [], picked => 0, deadline => Time, time => 0.0, was => []}),
  step => [Fly, Choose, View]}.
