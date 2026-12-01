# Two streams of boids

Two streams of boids that go in opposite directions stop each other
when each boid keeps its space from all its neighbors. This page tells
which rules let two streams pass each other: in a narrow way between
walls, and in open land. It has the measurements of the examples
`bridge.exs` and `crossing.exs`.

## Two streams in a narrow way

When two streams of boids go in opposite directions through a narrow
way (a bridge, a door, a corridor), `separation` pushes each boid back
from the boids that come to it, and the two streams stop each other.
Use these two rules together: `separation` with `oncoming => false`,
and `dodge` for the boids of the other stream, with no brake. The group
of a boid is its stream.

```erlang
%% A way of 40 x 2 between two walls. With wrap, it has no end: a boid
%% that goes out at one end comes in at the other end.
Way = boids_grid:from_rows([
    "####################",
    "....................",
    "####################"
], #{cell_size => 2.0}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {40, 6}}, wrap => true, defaults => #{walkable => {named, way}}}),
ok = boids:set_grid(World, way, Way),
%% The two rules for a stream, with the group of the other stream.
Streams = fun(Other) -> [{separation, 1.5, #{radius => 0.7, oncoming => false}}, {dodge, 4.0, #{groups => [Other], brake => false}}] end,
People = #{max_speed => 4, max_force => 24, perception => 2},
{ok, _East} = boids:populate(World, 15, People#{group => east, rules => [{flow, 1.0, #{field => {1, 0}}} | Streams(west)]}),
{ok, _West} = boids:populate(World, 15, People#{group => west, rules => [{flow, 1.0, #{field => {-1, 0}}} | Streams(east)]}).
```

- **`separation` with `oncoming => false`** does not see a neighbor
  that comes from the front: a neighbor whose velocity is against the
  velocity of the boid (their dot product is negative). The boids that
  go the same way keep their space. `alignment` and `cohesion` have the
  option too. The default is `true`: a rule sees all its neighbors.
- **`dodge`** moves a boid to a side of a boid that comes to it, before
  the two touch. When the two will be at the same point, each of them
  goes to its right. Between walls, the two streams thus make two
  lanes, as the people on a road.
- **`dodge` with `brake => false`** steers, and does not brake: its
  force has no part against the velocity of the boid. In a narrow way, a
  boid that brakes for each boid that comes stops the boids behind it,
  and the streams make queues. In open land, keep the brake (the
  default): a boid that crosses a stream can only brake to let the other
  boids pass, or turn, and a turn can take it along the other stream.
  See [Two streams in open land](#two-streams-in-open-land) below.
- **`dodge` with `groups => [Other]`** sees only the boids of the other
  stream. With no option `groups`, it sees all the neighbors. In a
  crowd, a boid of the same stream is then a threat too (a slower boid
  in front, or a boid that a push turned), and each threat pushes the
  boid to a side. With 150 boids on a bridge of 1 cell, the boids of
  the same stream are 75 % of the threats of `dodge`, and the two
  streams make 78 % of the trips of `pass` (below), against 93 % with
  `groups` (the two with `brake => false`).
- **Leave a group that stands or waits out of the `groups` of
  `dodge`.** A boid that stands is a threat in each step to each boid
  that comes near it, so `dodge` pushes each of them to a side. In the
  scene of a game (a long bridge with a neck of 1 cell, and 200 boids
  that wait at the far end; 60 s, the mean of 10 seeds), 150 carriers
  make 69 trips with `groups => [Other]`, and 22 with `groups =>
  [Other, waiting]` (the two with `brake => false`; with the brake, 43
  and 5). With no `dodge`, they make 144. With 30 carriers (2 seeds):
  29.5, 11 and 34.5. With 150 carriers, the queues at the neck stay: in
  that scene, `dodge` keeps the streams apart (19 % of the near pairs
  of no `dodge`) for half of the trips.
- **The two rules are necessary to keep the streams apart.**
  `oncoming => false` with no `dodge` lets the two streams go through
  each other: the boids of the two streams are then as near to each
  other as with no `separation`. When the boids may go through each
  other, leave out `dodge`: `separation` with `oncoming => false` alone
  gives the most trips.
- **The weight of `dodge` is the trade-off between trips and near pairs
  in a crowd.** With 150 boids on the bridge of 1 cell and
  `brake => false`, the weight 4 gives 93 % of the trips of
  `oncoming => false` alone, with 8 % of its
  near pairs. The weight 2 gives 95 % of the trips, with 24 % of the
  near pairs. With 30 boids in the corridors below, the weight 2 has up
  to 111 near pairs (the weight 4: 42), and lanes of 0.46 (the weight
  4: 0.60).
- **In three dimensions,** the option is the same. There is no right
  there: `dodge` gives the same side to all the boids that go one way
  (`boids_steer:dodge/4`).

In a corridor of 40 x 1 with walls, 30 boids that go from end to end
make 19 to 131 crossings in 120 seconds with `separation` and the
default of the option, and 313 to 320 with the two rules. With no
`separation`, they make 320 to 330. In the steps of that time, the
pairs of boids of the two streams that are nearer than 0.35 are 15 to
42 with the two rules, and 1,356 to 1,631 with `oncoming => false` and
no `dodge`.

`examples/bridge.exs` has the two rules as its mode `streams`: boids
that go two ways across a bridge, with a field of directions for each
way (`mix run examples/bridge.exs streams 1`). Its mode `pass` has
`separation` with `oncoming => false` and no `dodge`, and its mode
`walkable` has `separation` as now. A near pair is a boid that goes one
way and a boid that goes the other way with a distance less than 0.35,
in one step. The scene is chaotic, so the table has the means of 10
runs with different seeds (`mix run examples/bridge.exs streams 1 150
60 SEED`), and the spread of one run in brackets. The other modes are a
percent of `pass`.

| Bridge | Boids, seconds | `pass`: trips, near pairs | `streams` | `dodge` for all the neighbors, no brake | `walkable` |
|---|---|---|---|---|---|
| 1 cell | 30, 120 | 187 (1), 3,119 (132) | 82 %, 0.5 % | 83 %, 0.7 % | 55 %, 18 % |
| 2 cells | 30, 120 | 187 (1), 1,500 (45) | 96 %, 0.5 % | 96 %, 0.6 % | 77 %, 35 % |
| 1 cell | 150, 60 | 180 (5), 14,276 (456) | 93 %, 8 % | 78 %, 10 % | 32 %, 19 % |
| 2 cells | 150, 60 | 255 (3), 11,970 (168) | 80 %, 6 % | 83 %, 9 % | 35 %, 24 % |

With the two rules, a boid stood for 0.8 s in 1 of 20 runs of 150 boids
on the bridge of 1 cell. In the other runs, no boid stands. With the
brake, the two rules make 80 % of the trips of `pass` on the bridge of 1
cell with 150 boids, and 72 % on the bridge of 2 cells.

## Two streams in open land

In open land, with no walls, keep the brake of `dodge`.
`examples/crossing.exs` has two streams of 80 boids that cross on land
of 40 x 40, head-on or at a right angle, with `flow`, `separation` with
`oncoming => false`, and `dodge` (`mix run examples/crossing.exs head
all true`). A contact is a pair of boids of the two streams nearer than
0.35, in one step. The means of 5 seeds, 60 s:

| Streams | `dodge` sees | Contacts: brake, no brake | Crossings: brake, no brake |
|---|---|---|---|
| Head-on | all | 14.6, 28.8 | 703, 708 |
| Head-on | the other stream | 9.4, 15.6 | 695, 699 |
| Right angle | all | 0.6, 7.0 | 691, 701 |
| Right angle | the other stream | 1.2, 3.4 | 688, 684 |

A boid that crosses a stream at a right angle can only brake to let the
other boids pass, or turn. With no brake it turns, and the turn can take
it along the other stream.
