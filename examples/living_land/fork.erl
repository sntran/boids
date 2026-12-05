%% Living Land, a fork. Grazers eat the food, have young, and die. A young
%% gets the genes of its parent with small changes: the weights of its
%% rules, its speed and the distance that it sees. Hunters do the same.
%% You do not control an animal: you change the land, and see what
%% evolves. Up and down: more or less food. Left: a drought. Point, then
%% right: a rock. A: 5 grazers. B: 3 hunters. Change a gene or a rule,
%% then press Run.

{Wide, High} = {140, 80},
%% The most animals and the most food of the land: 115 boids at most.
Cap = 60,
MostFood = 55,
%% The genes of each species: for each gene, its first value and its limits.
Genes = #{grazers => #{speed => {8.0, 3.0, 16.0}, perception => {10.0, 5.0, 24.0}, separation => {1.5, 0.0, 5.0},
                       cohesion => {0.6, 0.0, 5.0}, alignment => {0.6, 0.0, 5.0}, flee => {2.0, 0.0, 6.0},
                       food => {1.5, 0.0, 6.0}},
          hunters => #{speed => {12.0, 4.0, 20.0}, perception => {16.0, 6.0, 30.0}, separation => {1.0, 0.0, 5.0},
                       chase => {1.5, 0.0, 6.0}, wander => {0.8, 0.0, 5.0}}},
First = fun(Species) -> maps:map(fun(_, {Value, _, _}) -> Value end, maps:get(Species, Genes)) end,
%% The genes of a young: each gene of its parent with a random change of
%% 8 percent of its range at most, in its limits.
Mutate = fun(Species, Parent) ->
                 maps:map(fun(Gene, {_, Min, Max}) ->
                                  min(max(maps:get(Gene, Parent) + (rand:uniform() * 2 - 1) * 0.08 * (Max - Min), Min), Max)
                          end, maps:get(Species, Genes))
         end,
%% The energy that an animal uses in each second: more for a fast animal,
%% and for an animal that sees far: this is the cost of a gene.
Cost = fun(grazers, #{speed := S, perception := P}) -> 0.8 + 0.015 * S * S + 0.05 * P;
          (hunters, #{speed := S, perception := P}) -> 1.2 + 0.012 * S * S + 0.04 * P
       end,
%% The energy of each species: at the start, at most, for a young, and
%% from a meal. A hunter also gets a quarter of the energy of its grazer.
Energy = #{grazers => #{start => 40.0, max => 100.0, birth => 70.0, meal => 20.0},
           hunters => #{start => 80.0, max => 150.0, birth => 110.0, meal => 30.0}},

%% An animal: its genes give its speed, the distance that it sees and
%% the weights of its rules. Its data has its genes, its generation, its
%% energy, and what it wants of the game: none, die, young (a birth) or
%% {bite, Id} (a food or a grazer that it touches).
Animal = fun(Species, Pos, G = #{speed := Speed, perception := P}, Gen, E, Rules, Decide) ->
                 #{birth := Birth} = maps:get(Species, Energy),
                 #{group => Species, pos => Pos, vel => boids_vec:scale(boids_vec:random_unit(2), Speed / 2),
                   max_speed => Speed, min_speed => 1.0, perception => P, max_force => 30, rules => Rules,
                   data => #{genes => G, gen => Gen, energy => E, want => none},
                   state => #{cost => Cost(Species, G), birth => Birth, aim => none, mode => hunts}, decide => Decide}
         end,
%% What an animal wants: each step uses energy, and with no energy it
%% dies. It bites what it touches, and keeps the bite until the game
%% gives it. With enough energy, it wants a young when the land has a
%% place for one (the game tells it).
Want = fun(E, _Bite, _Birth, _Room, _Before) when E =< 0 -> die;
          (_E, _Bite, _Birth, _Room, {bite, Id}) -> {bite, Id};
          (_E, Bite, _Birth, _Room, _Before) when Bite =/= none -> {bite, Bite};
          (E, _Bite, Birth, Room, _Before) when E >= Birth, Room > 0 -> young;
          (_E, _Bite, _Birth, _Room, _Before) -> none
       end,
%% A grazer goes to the food that it sees (the rule Forage), stays with
%% the herd, and flees from the hunters.
Forage = fun(Boid = #{state := #{aim := {_, _} = Aim}}, _Near, _Seen) -> boids_steer:seek(Boid, Aim);
            (_Boid, _Near, _Seen) -> {0.0, 0.0}
         end,
%% Decide: the nearest food is the aim, and a grazer bites the food that
%% it touches. The neighbors come in the order of their distance.
Graze = fun(#{neighbors := Near, dt := Dt, game := #{room := Room}},
            Boid = #{data := D = #{energy := E0, want := Before}, state := S = #{cost := C, birth := Birth}}) ->
                E = E0 - C * Dt,
                {Aim, Bite} = case lists:search(fun(#{group := Group}) -> Group =:= food end, Near) of
                                  {value, #{id := Id, pos := P, dist := Dist}} when Dist =< 1.5 -> {P, Id};
                                  {value, #{pos := P}} -> {P, none};
                                  false -> {none, none}
                              end,
                Boid#{data := D#{energy := E, want := Want(E, Bite, Birth, Room, Before)}, state := S#{aim := Aim}}
        end,
Grazer = fun(Pos, G = #{flee := Flee, perception := P, food := Food, separation := Sep, alignment := Ali, cohesion := Coh}, Gen, E) ->
                 Animal(grazers, Pos, G, Gen, E,
                        [{avoid, 3.0, #{lookahead => 1.0}},
                         {evade, Flee, #{target => {group, hunters}, radius => P}},
                         {Forage, Food},
                         {separation, Sep, #{radius => 2.5, groups => same}},
                         {alignment, Ali, #{groups => same}},
                         {cohesion, Coh, #{groups => same}},
                         {wander, 0.6},
                         {contain, 2.0, #{margin => 6}}], Graze)
         end,
%% A hunter pursues the grazers that it sees. A full hunter does not
%% hunt: it walks slowly, at a distance from the other hunters.
Hunting = fun(#{chase := Chase, separation := Sep, wander := Wander}, hunts) ->
                  [{avoid, 3.0, #{lookahead => 1.0}},
                   {pursue, Chase, #{target => {group, grazers}, max_time => 1.0}},
                   {separation, Sep, #{radius => 6, groups => [hunters]}},
                   {wander, Wander},
                   {contain, 2.0, #{margin => 6}}];
             (#{separation := Sep, wander := Wander, speed := Speed}, full) ->
                  [{avoid, 3.0, #{lookahead => 1.0}},
                   {separation, Sep, #{radius => 6, groups => [hunters]}},
                   {wander, Wander + 0.5},
                   {cruise, 0.5, #{speed => Speed / 3}},
                   {contain, 2.0, #{margin => 6}}]
          end,
%% Decide: a hunter that is not full bites the grazer that it touches.
%% A hunter with 120 energy or more is full. A hunter needs prey for a
%% young: the land has 5 grazers or more for each hunter (3 hunters at
%% least).
Hunt = fun(#{neighbors := Near, dt := Dt, game := #{room := Room, prey := Prey}},
           Boid = #{data := D = #{genes := G, energy := E0, want := Before}, state := S = #{cost := C, birth := Birth, mode := Mode}}) ->
               E = E0 - C * Dt,
               Bite = case E < 120.0 andalso lists:search(fun(#{group := Group}) -> Group =:= grazers end, Near) of
                          {value, #{id := Id, dist := Dist}} when Dist =< 1.5 -> Id;
                          _ -> none
                      end,
               Mode1 = case E >= 120.0 of true -> full; false -> hunts end,
               Boid1 = Boid#{data := D#{energy := E, want := Want(E, Bite, Birth, case Prey of true -> Room; false -> 0 end, Before)},
                             state := S#{mode := Mode1}},
               case Mode1 of
                   Mode -> Boid1;
                   _ -> boids_boid:update(Boid1, #{rules => Hunting(G, Mode1)})
               end
       end,
Young = fun(grazers, Pos, G, Gen, E) -> Grazer(Pos, G, Gen, E);
           (hunters, Pos, G, Gen, E) -> Animal(hunters, Pos, G, Gen, E, Hunting(G, hunts), Hunt)
        end,
Spot = fun(M) -> {M + rand:uniform() * (Wide - 2 * M), M + rand:uniform() * (High - 2 * M)} end,
Founder = fun(Species) -> Young(Species, Spot(8), First(Species), 0, maps:get(start, maps:get(Species, Energy))) end,
%% A food is a boid with no step (tick manual): it does not move. It
%% grows out of the rocks.
InRock = fun({X, Y}, Rocks) -> lists:any(fun({RX, RY, R}) -> (RX - X) * (RX - X) + (RY - Y) * (RY - Y) < (R + 1) * (R + 1) end, Rocks) end,
Food = fun(Rocks) ->
               P = Spot(4),
               #{kind => food, group => food, tick => manual, pos => case InRock(P, Rocks) of true -> Spot(4); false -> P end}
       end,

%% The steps of the game, at each tick.
%% Change: the keys that the person pressed now. Up and down change the
%% rate of the food, left starts a drought of 20 seconds, right puts a
%% rock at the pointer (the food under it goes), A adds 5 grazers and B
%% adds 3 hunters, in the places that the land has.
Add = fun(W, Species, N, Room) -> length([ok || _ <- lists:seq(1, max(min(N, Room), 0)), {ok, _} <- [boids:add(W, Founder(Species))]]) end,
Change = fun(#{world := W, keys := Keys, pointer := Pointer}, G = #{last := Last}) ->
                 Key = fun(up, A = #{rate := Rate}) -> A#{rate := min(Rate + 2.0, 20.0)};
                          (down, A = #{rate := Rate}) -> A#{rate := max(Rate - 2.0, 0.0)};
                          (left, A) -> A#{drought := 20.0};
                          (right, A = #{rocks := Rocks, food := NF}) when Pointer =/= undefined, length(Rocks) < 12 ->
                               {X, Y} = Pointer,
                               boids:set_obstacle(W, {rock, length(Rocks) + 1}, Pointer, 5.0),
                               Under = [boids:remove(W, Id) || #{id := Id, group := food} <- boids:near(W, Pointer, 5.5)],
                               A#{rocks := Rocks ++ [{X, Y, 5.0}], food := NF - length(Under)};
                          (a, A = #{room := Room, grazers := NG}) -> K = Add(W, grazers, 5, Room), A#{room := Room - K, grazers := NG + K};
                          (b, A = #{room := Room, hunters := NH}) -> K = Add(W, hunters, 3, Room), A#{room := Room - K, hunters := NH + K};
                          (_, A) -> A
                       end,
                 (lists:foldl(Key, G, Keys -- Last))#{last := Keys}
         end,
%% Life: the game does what the animals want. A bite of a grazer takes
%% its food, and a bite of a hunter takes its grazer. An animal with no
%% energy dies. A young gets the genes of its parent with small changes,
%% and half of its energy. At each tick, the game reads a quarter of
%% the boids: each animal in 0.2 seconds.
Event = fun(W, #{id := Id, group := Species, data := #{want := die}}, G = #{starved := N}) ->
                boids:remove(W, Id),
                G#{starved := N + 1, Species := maps:get(Species, G) - 1};
           (W, #{id := Id, group := Species, data := D = #{want := {bite, B}, energy := E}}, G = #{food := NF, eaten := N, grazers := NG}) ->
                #{meal := Meal, max := Max} = maps:get(Species, Energy),
                case boids:lookup(W, B) of
                    {ok, #{group := Prey, data := PD}} ->
                        boids:remove(W, B),
                        boids:update(W, Id, #{data => D#{energy := min(E + Meal + maps:get(energy, PD, 0.0) / 4, Max), want := none}}),
                        case Prey of food -> G#{food := NF - 1}; _ -> G#{eaten := N + 1, grazers := NG - 1} end;
                    error ->
                        boids:update(W, Id, #{data => D#{want := none}}),
                        G
                end;
           (W, #{id := Id, group := Species, pos := Pos, data := D = #{want := young, genes := Gs, gen := Gen, energy := E}},
            G = #{born := N, room := Room}) when Room > 0 ->
                Place = boids_vec:add(Pos, boids_vec:scale(boids_vec:random_unit(2), 1.5)),
                case boids:add(W, Young(Species, Place, Mutate(Species, Gs), Gen + 1, E / 2)) of
                    {ok, _} ->
                        boids:update(W, Id, #{data => D#{energy := E / 2, want := none}}),
                        G#{born := N + 1, room := Room - 1, Species := maps:get(Species, G) + 1};
                    _ -> G
                end;
           (_W, _Row, G) -> G
        end,
%% Count: after the 4 quarters, the newest generation and the mean
%% speed of each species. The speed changes when the genes evolve. The
%% game counts the animals at each birth and death.
Text = fun(Parts) -> iolist_to_binary([case P of _ when is_integer(P) -> integer_to_binary(P); _ -> P end || P <- Parts]) end,
Mean = fun([]) -> <<"none">>; (Speeds) -> round(10 * lists:sum(Speeds) / length(Speeds)) / 10 end,
Count = fun(G = #{seen := Seen, grazers := NG, hunters := NH}) ->
                Alone = case {NG, NH} of
                            {0, _} -> <<"No grazer is left: press A. ">>;
                            {_, 0} -> <<"No hunter is left: press B. ">>;
                            _ -> <<>>
                        end,
                G#{seen := [], prey := NH < max(3, NG div 5),
                   generation := lists:max([0 | [Gen || {_, _, Gen} <- Seen]]),
                   speeds := {Mean([S || {grazers, S, _} <- Seen]), Mean([S || {hunters, S, _} <- Seen])},
                   message := Text([Alone, <<"Up or down: more or less food. Left: a drought. Point, then right: a rock. Born ">>,
                                    maps:get(born, G), <<", eaten ">>, maps:get(eaten, G), <<", starved ">>, maps:get(starved, G), <<".">>])}
        end,
Life = fun(#{world := W}, G = #{turn := Turn, seen := Seen}) ->
               Rows = lists:sublist(boids:snapshot(W), 1 + Turn * 30, 30),
               Animals = [{R, Species, D} || R = #{group := Species, data := D} <- Rows, Species =/= food],
               G1 = lists:foldl(fun(Row, A) -> Event(W, Row, A) end, G, [R || {R, _, #{want := Wish}} <- Animals, Wish =/= none]),
               G2 = G1#{turn := (Turn + 1) rem 4, room := Cap + maps:get(food, G1) - boids:count(W),
                        seen := [{Species, S, Gen} || {_, Species, #{genes := #{speed := S}, gen := Gen}} <- Animals] ++ Seen},
               case Turn of 3 -> Count(G2); _ -> G2 end
       end,
%% Grow: new food grows at the rate, up to the most food of the land.
%% In a drought, no food grows.
Grow = fun(#{dt := Dt}, G = #{drought := Dry}) when Dry > 0 -> G#{drought := max(Dry - Dt, 0.0)};
          (#{world := W, dt := Dt}, G = #{rate := Rate, grown := Grown, food := NF, rocks := Rocks}) ->
               New = Grown + Rate * Dt,
               Grew = [ok || _ <- lists:seq(1, max(min(trunc(New), MostFood - NF), 0)), {ok, _} <- [boids:add(W, Food(Rocks))]],
               G#{grown := New - trunc(New), food := NF + length(Grew)}
       end,
%% The end: the readings, and the rocks and the pointer for the page.
End = fun(#{time := T, pointer := Pointer}, G = #{rocks := Rocks, speeds := {SG, SH}, rate := Rate, drought := Dry}) ->
              G#{marks => [{X, Y, rock, R} || {X, Y, R} <- Rocks] ++ [{X, Y, gold, 0.8} || {X, Y} <- [Pointer]],
                 readings => [{<<"Time">>, Text([trunc(T), <<" s">>])}, {<<"Grazers">>, maps:get(grazers, G)},
                              {<<"Hunters">>, maps:get(hunters, G)}, {<<"Generation">>, maps:get(generation, G)},
                              {<<"Food">>, maps:get(food, G)},
                              {<<"Food rate">>, case Dry > 0 of
                                                    true -> Text([<<"drought ">>, ceil(Dry), <<" s">>]);
                                                    false -> Text([round(Rate), <<" a second">>])
                                                end},
                              {<<"Grazer speed">>, SG}, {<<"Hunter speed">>, SH}]}
      end,

#{box => {Wide, High},
  ground => grass,
  kinds => [#{name => food, shape => leaf, color => leaf, size => 1.2},
            #{name => grazers, shape => deer, color => fur, size => 1.5},
            #{name => hunters, shape => wolf, color => warm, size => 2.4}],
  boids => [Founder(grazers) || _ <- lists:seq(1, 26)] ++ [Founder(hunters) || _ <- lists:seq(1, 4)]
      ++ [Food([]) || _ <- lists:seq(1, 40)],
  keys => #{a => <<"5 grazers">>, b => <<"3 hunters">>},
  game => #{grazers => 26, hunters => 4, food => 40, room => Cap - 30, prey => true, rate => 6.0, drought => 0.0, grown => 0.0,
            rocks => [], last => [], turn => 0, seen => [], born => 0, eaten => 0, starved => 0, generation => 0,
            speeds => {8.0, 12.0}, message => <<>>},
  step => [Change, Life, Grow, End]}.
