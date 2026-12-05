%% Ant Trail, a fork. Ants leave their nest and search for food. An ant
%% that finds food takes a piece and goes home. On its way home, it
%% leaves a scent on the ground. The other ants follow the scent, and a
%% trail grows from the nest to the food. No ant knows the trail: it
%% comes from the scent of many ants. Put the pointer on the ground: A
%% puts food there, B puts a rock there, and an arrow sends rain that
%% washes the scent away. Change a rule or a weight, then press Run.

%% The land at the start: piles (food near the nest and food far from
%% it), bridge (food behind a wall of rocks) or empty.
Layout = piles,
Nest = {20.0, 45.0},
NestRadius = 5.0,
MostAnts = 40,
MostPiles = 8,
MostRocks = 10,
Pieces = 40,
RockRadius = 4.0,

%% The scent: a map of the cells of the ground (2 by 2 units) to
%% {Scent, Time}. The scent of a cell falls to half in 8 seconds. An ant
%% with food marks its cell with 10 at the food: the scent of its mark
%% falls with the way that the ant walked from the food (to the half in
%% 28 units). So the scent is stronger near the food. A cell keeps the
%% stronger scent. A cell of less than 0.5 goes.
Cell = 2.0,
HalfLife = 8.0,
MostScent = 10.0,
Reach = 40.0,
Gone = 0.5,
MostCells = 1000,
CellOf = fun({X, Y}) when X >= 0, Y >= 0, X < 160, Y < 90 -> trunc(X / Cell) + 80 * trunc(Y / Cell);
            (_) -> none
         end,
ScentAt = fun(Scent, Pos, Now) ->
                  case maps:get(CellOf(Pos), Scent, none) of
                      none -> 0.0;
                      {Value, At} -> Value * math:pow(0.5, (Now - At) / HalfLife)
                  end
          end,
%% A mark: the cell gets the scent, and each of the 4 cells next to it
%% gets the half of the scent (a row of the ground has 80 cells).
Put = fun(Scent, Index, Value, Now) ->
              case maps:get(Index, Scent, none) of
                  none when map_size(Scent) >= MostCells -> Scent;
                  none -> Scent#{Index => {Value, Now}};
                  {Old, At} ->
                      case Value > Old * math:pow(0.5, (Now - At) / HalfLife) of
                          true -> Scent#{Index := {Value, Now}};
                          false -> Scent
                      end
              end
      end,
Mark = fun(Scent, Index, Value, Now) ->
               Half = Value / 2,
               lists:foldl(fun(I, S) -> Put(S, I, Half, Now) end, Put(Scent, Index, Value, Now),
                           [Index + 1, Index - 1, Index + 80, Index - 80])
       end,

%% The field of the scent: the direction to the stronger scent, from the
%% scent at 8 points on a circle of 3 units round a place. An ant does
%% not follow a faint scent (less than 1 at each point), or a scent that
%% is the same at all sides.
Ring = [{math:cos(K * math:pi() / 4), math:sin(K * math:pi() / 4)} || K <- lists:seq(0, 7)],
Field = fun(Scent, Now, {X, Y}) ->
                {Gx, Gy, Total} =
                    lists:foldl(fun({Ux, Uy}, {Ax, Ay, T}) ->
                                        S = ScentAt(Scent, {X + 3 * Ux, Y + 3 * Uy}, Now),
                                        {Ax + S * Ux, Ay + S * Uy, T + S}
                                end, {0.0, 0.0, 0.0}, Ring),
                case Total < 8.0 orelse math:sqrt(Gx * Gx + Gy * Gy) < 0.1 * Total of
                    true -> {0.0, 0.0};
                    false -> {Gx, Gy}
                end
        end,

%% The rules that are funs. Smell is the rule flow of the library, with
%% the field of the scent 0.3 second ahead of the ant. To food goes to
%% the food that the ant sees (decide finds it).
Smell = fun(B, _Near, Seen) ->
                G = map_get(game, Seen),
                case map_size(map_get(scent, G)) of
                    0 -> {0.0, 0.0};
                    _ ->
                        Ahead = boids_vec:add(map_get(pos, B), boids_vec:scale(map_get(vel, B), 0.3)),
                        boids_steer:flow(B, Field(map_get(scent, G), map_get(now, G), Ahead))
                end
        end,
ToFood = fun(B, _Near, _Seen) ->
                 case map_get(food, map_get(state, B)) of
                     none -> {0.0, 0.0};
                     At -> boids_steer:seek(B, At)
                 end
         end,
%% The rules of an ant that searches, and of an ant with food.
Search = [{avoid, 4.0, #{lookahead => 0.8}}, {ToFood, 3.0}, {Smell, 2.2}, {wander, 1.0, #{jitter => 3.0}},
          {separation, 0.5, #{radius => 1.5}}, {contain, 3.0, #{margin => 5}}],
Carry = [{avoid, 4.0, #{lookahead => 0.8}}, {seek, 2.0, #{target => Nest}}, {wander, 0.3},
         {separation, 0.5, #{radius => 1.5}}, {contain, 3.0, #{margin => 5}}],

%% Decide. An ant that searches sees the nearest food at 8 or nearer. At
%% 1.6 or nearer, it asks the game for a piece (ask): the game gives each
%% piece to one ant only, and one piece for each trip. An ant with food
%% counts the way that it walks. At the nest, it gives the food, turns
%% back and searches again.
Nearest = fun(Piles, Pos) ->
                  maps:fold(fun(Id, {X, Y, _}, Best) ->
                                    D = boids_vec:dist(Pos, {X, Y}),
                                    case D < element(3, Best) of true -> {Id, {X, Y}, D}; false -> Best end
                            end, {none, none, 8.0}, Piles)
          end,
Searching = fun(Seen, B, D) ->
                    {Id, At, Dist} = Nearest(map_get(piles, map_get(game, Seen)), map_get(pos, B)),
                    B#{state := (map_get(state, B))#{food := At},
                       data := D#{ask := case Dist =< 1.6 of true -> Id; false -> none end}}
            end,
Home = fun(B, D) ->
               B1 = boids_boid:update(B#{state := #{rules => search, food => none}},
                                      #{rules => Search, vel => boids_vec:neg(map_get(vel, B))}),
               B1#{data := D#{kind := ants, mode := search, trips := map_get(trips, D) + 1, trip := map_get(walked, D),
                              walked := 0.0}}
       end,
Carrying = fun(Seen, B, D) ->
                   case boids_vec:dist(map_get(pos, B), Nest) =< NestRadius of
                       true -> Home(B, D);
                       false ->
                           B1 = case map_get(rules, map_get(state, B)) of
                                    carry -> B;
                                    search -> boids_boid:update(B#{state := #{rules => carry, food => none}}, #{rules => Carry})
                                end,
                           Walked = map_get(walked, D) + boids_vec:norm(map_get(vel, B)) * map_get(dt, Seen),
                           B1#{data := D#{walked := Walked}}
                   end
           end,
Ant = fun(Seen, B) ->
              D = map_get(data, B),
              case map_get(mode, D) of
                  search -> Searching(Seen, B, D);
                  carry -> Carrying(Seen, B, D)
              end
      end,
NewAnt = fun() ->
                 #{group => ants, pos => boids_vec:add(Nest, boids_vec:scale(boids_vec:random_unit(2), rand:uniform() * 4)),
                   vel => boids_vec:scale(boids_vec:random_unit(2), 5.0), max_speed => 9.0, min_speed => 3.0,
                   perception => 8, max_force => 30, rules => Search,
                   data => #{kind => ants, mode => search, ask => none, walked => 0.0, trips => 0, trip => 0.0},
                   state => #{rules => search, food => none}, decide => Ant}
         end,

%% The land of the layout: the piles of food are #{Id => {X, Y, Pieces}}.
Piles = fun(piles) -> #{0 => {55.0, 62.0, Pieces}, 1 => {135.0, 25.0, Pieces}};
           (bridge) -> #{0 => {130.0, 25.0, 2 * Pieces}};
           (empty) -> #{}
        end,
Rocks = fun(bridge) -> [{75.0, Y, RockRadius} || Y <- [36.0, 44.0, 52.0, 60.0, 68.0]];
           (_) -> []
        end,

%% The steps of the game, at each tick.
%% See: the ants, and the time.
See = fun(#{world := W, time := T}, G) -> G#{ants => boids:snapshot(W), now => T} end,
%% Take: the game gives a piece of food to each ant that asks for it, one
%% at a time. The last piece removes the pile.
Give = fun(W, #{id := Id, data := D}, G) ->
               PileId = map_get(ask, D),
               Given = map_get(given, G),
               case {maps:get(PileId, map_get(piles, G), none), maps:get(Id, Given, -1) < map_get(trips, D)} of
                   {{X, Y, N}, true} ->
                       boids:update(W, Id, #{data => D#{kind := carry, mode := carry, ask := none, walked := 0.0}}),
                       Left = case N of 1 -> maps:remove(PileId, map_get(piles, G)); _ -> (map_get(piles, G))#{PileId := {X, Y, N - 1}} end,
                       G#{piles := Left, given := Given#{Id => map_get(trips, D)}};
                   _ -> G
               end
       end,
Take = fun(#{world := W}, G) ->
               Asks = [A || A <- map_get(ants, G), map_get(ask, map_get(data, A)) =/= none],
               lists:foldl(fun(A, G1) -> Give(W, A, G1) end, G, Asks)
       end,
%% Scent: an ant with food marks the ground when it comes into a new
%% cell (in the same cell, its new mark is not stronger).
MarkBy = fun(A, {S, Marked}, Now) ->
                 Id = map_get(id, A),
                 case CellOf(map_get(pos, A)) of
                     none -> {S, Marked};
                     Index when Index =:= map_get(Id, Marked) -> {S, Marked};
                     Index -> {Mark(S, Index, MostScent * math:exp(-map_get(walked, map_get(data, A)) / Reach), Now), Marked#{Id => Index}}
                 end
         end,
Scent = fun(_Tick, G) ->
                Carriers = [A || A <- map_get(ants, G), map_get(mode, map_get(data, A)) =:= carry],
                {S, Marked} = lists:foldl(fun(A, Acc) -> MarkBy(A, Acc, map_get(now, G)) end,
                                          {map_get(scent, G), map_get(marked, G)}, Carriers),
                G#{scent := S, marked := Marked}
        end,
%% Fade: each second, the faint cells go. Draw: each second, between
%% two fades, the page gets the marks of the scent.
Fade = fun(#{time := T}, G) when T >= map_get(fade, G) ->
               Scent1 = maps:filter(fun(_, {V, At}) -> V * math:pow(0.5, (T - At) / HalfLife) >= Gone end, map_get(scent, G)),
               G#{scent := Scent1, fade := T + 1.0};
          (_Tick, G) -> G
       end,
Draw = fun(#{time := T}, G) when T >= map_get(draw, G) ->
               Marks = [{(I rem 80 + 0.5) * Cell, (I div 80 + 0.5) * Cell, plum, 0.3 + 0.06 * V * math:pow(0.5, (T - At) / HalfLife)}
                        || {I, {V, At}} <- maps:to_list(map_get(scent, G))],
               G#{scent_marks := lists:sublist(Marks, 590), draw := T + 1.0};
          (_Tick, G) -> G
       end,
%% Out: an ant comes out of the nest each 0.2 second, up to 40 ants.
Out = fun(#{world := W, time := T}, G) when T >= map_get(out, G) ->
              case length(map_get(ants, G)) < MostAnts of
                  true -> {ok, _} = boids:add(W, NewAnt());
                  false -> ok
              end,
              G#{out := T + 0.2};
         (_Tick, G) -> G
      end,
%% Change: a key that you press now (and not at the last tick). A puts
%% a pile of food at the pointer, B puts a rock there, and an arrow sends
%% rain: the scent goes.
Free = fun(G, {X, Y} = P, Margin) ->
               X >= 4 andalso X =< 156 andalso Y >= 4 andalso Y =< 86 andalso boids_vec:dist(P, Nest) > NestRadius + 5
                   andalso not lists:any(fun({Rx, Ry, R}) -> boids_vec:dist(P, {Rx, Ry}) < R + Margin end, map_get(rocks, G))
       end,
Food = fun(_W, undefined, G) -> G;
          (_W, P = {X, Y}, G = #{piles := Piles0}) ->
              Near = maps:filter(fun(_, {Fx, Fy, _}) -> boids_vec:dist(P, {Fx, Fy}) < 4 end, Piles0),
              case map_size(Piles0) < MostPiles andalso map_size(Near) =:= 0 andalso Free(G, P, 3.0) of
                  true -> G#{piles := Piles0#{map_get(next, G) => {X, Y, Pieces}}, next := map_get(next, G) + 1};
                  false -> G
              end
       end,
Rock = fun(_W, undefined, G) -> G;
          (W, P = {X, Y}, G = #{rocks := Rocks0}) ->
              case length(Rocks0) < MostRocks andalso Free(G, P, 0.0) of
                  true ->
                      ok = boids:set_obstacle(W, {rock, length(Rocks0)}, P, RockRadius),
                      %% The food under a rock goes.
                      Piles1 = maps:filter(fun(_, {Fx, Fy, _}) -> boids_vec:dist(P, {Fx, Fy}) >= RockRadius + 1 end, map_get(piles, G)),
                      G#{rocks := Rocks0 ++ [{X, Y, RockRadius}], piles := Piles1};
                  false -> G
              end
       end,
Change = fun(#{world := W, keys := Keys, pointer := P, time := T}, G) ->
                 New = Keys -- map_get(pressed, G),
                 Rain = lists:any(fun(K) -> lists:member(K, New) end, [up, down, left, right]),
                 G1 = case lists:member(a, New) of true -> Food(W, P, G); false -> G end,
                 G2 = case lists:member(b, New) of true -> Rock(W, P, G1); false -> G1 end,
                 case Rain of
                     true -> G2#{scent := #{}, scent_marks := [], rain := T + 3, pressed := Keys};
                     false -> G2#{pressed := Keys}
                 end
         end,
%% Show: four times in a second, the readings, the message and the marks
%% for the page.
Readings = fun(G) ->
                   Ants0 = map_get(ants, G),
                   Data = [map_get(data, A) || A <- Ants0],
                   Trips = [map_get(trip, D) || D <- Data, map_get(trips, D) > 0],
                   [{<<"Ants">>, length(Ants0)},
                    {<<"With food">>, length([1 || D <- Data, map_get(mode, D) =:= carry])},
                    {<<"Home">>, lists:sum([map_get(trips, D) || D <- Data])},
                    {<<"Food left">>, lists:sum([N || {_, _, N} <- maps:values(map_get(piles, G))])},
                    {<<"Trip">>, case Trips of
                                     [] -> <<"-">>;
                                     _ -> <<(integer_to_binary(round(lists:sum(Trips) / length(Trips))))/binary, " units">>
                                 end}]
           end,
Show = fun(#{time := T}, G) when T < map_get(show, G) -> maps:remove(ants, G);
          (#{time := T}, G) ->
               Message = if T < map_get(rain, G) -> <<"The rain washed the scent away.">>;
                            map_size(map_get(piles, G)) =:= 0 -> <<"No food is left. Put the pointer on the ground, and press A for food.">>;
                            true -> <<"Put the pointer on the ground: A puts food, B puts a rock, an arrow sends rain.">>
                         end,
               maps:remove(ants, G#{readings => Readings(G), message => Message, show := T + 0.25,
                                    marks => map_get(scent_marks, G) ++
                                                 [{X, Y, leaf, 1.0 + N / 20} || {X, Y, N} <- maps:values(map_get(piles, G))]})
       end,

#{box => {160, 90},
  ground => sand,
  obstacles => Rocks(Layout),
  kinds => [#{name => ants, shape => ant, color => ink, size => 1.1},
            #{name => carry, shape => ant, color => leaf, size => 1.1}],
  boids => [NewAnt() || _ <- lists:seq(1, 12)],
  keys => #{a => <<"Food">>, b => <<"Rock">>},
  game => #{piles => Piles(Layout), next => 10, rocks => Rocks(Layout), scent => #{}, scent_marks => [], given => #{},
            marked => #{}, now => 0.0, fade => 1.0, draw => 0.5, out => 0.2, show => 0.0, rain => -1, pressed => [],
            zones => [{14, 39, 26, 51, fur, <<"Nest">>}]},
  step => [See, Take, Scent, Fade, Draw, Out, Change, Show]}.
