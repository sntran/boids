-module(boids_boid).
-moduledoc """
One boid, as a value: its position, its velocity, its limits and its
rules.

This module has no process and no table. A process holds a boid, and
calls `step/4` with the neighbors that it sees and the time that passed.
`gen_boid` does this. `boids:join/2` and `boids:advance/3` do the same
for a process with another behavior.

## The options of a boid

| Option | Default | Description |
|---|---|---|
| `pos` | (necessary) | The position: `{X, Y}` or `{X, Y, Z}`. |
| `vel` | zero | The velocity, in units for each second. |
| `id` | a reference | The name of the boid in its world. |
| `group` | `default` | The group of the boid: an atom, or another term. |
| `data` | `undefined` | A term of yours. The neighbors see it. |
| `max_speed` | `10.0` | The maximum speed. |
| `min_speed` | `0.0` | The minimum speed of a boid that moves. |
| `max_force` | `20.0` | The maximum of the sum of the forces. |
| `mass` | `1.0` | The acceleration is the force divided by the mass. |
| `perception` | `10.0` | The distance that the boid sees. |
| `fov` | `2 * pi` | The angle that the boid sees, around its direction. |
| `max_neighbors` | `infinity` | The boid sees only this number of the nearest boids. |
| `rules` | see below | The list of the rules. |
| `combine` | `sum` | How the forces of the rules become one force. |
| `grid` | `none` | The name of the grid of the world where the boid lives (`boids:set_grid/3`), or `none`. The cells of that grid stop the walk of the boid, stop or dim its sight, and change its speed. See "The grid of a boid". |
| `body` | `none` | The body of the boid: `none` for a point, or a map with a `radius`, an `opacity` and the key `blocked`. The rules `separation` and `dodge` then use the distance between the edges of the bodies, a body with an opacity hides or dims the boids behind it, and a blocked body stops the other boids. See "The body of a boid". |
| `state` | `undefined` | A term of yours. Only the boid sees it: the callbacks of a `gen_boid` keep their state here. |

The options are a map, or a list of `{Key, Value}`.

## The rules

A rule is `{Name, Weight}` or `{Name, Weight, Options}`. The default list
is the three rules of a flock:
`[{separation, 1.5}, {alignment, 1.0}, {cohesion, 1.0}]`.

| Rule | Options | Description |
|---|---|---|
| `separation` | `radius` (half of `perception`), `groups` (`all`), `oncoming` (`true`) | Move away from the near neighbors. |
| `alignment` | `radius` (`infinity`), `groups` (`same`), `oncoming` (`true`) | Move in the direction of the neighbors. |
| `cohesion` | `radius` (`infinity`), `groups` (`same`), `oncoming` (`true`) | Move to the center of the neighbors. |
| `seek` | `target` | Move to the target. |
| `flee` | `target`, `radius` (`infinity`) | Move away from a target that is in the radius. |
| `arrive` | `target`, `slow_radius` (`perception`) | Move to the target, and stop there. |
| `pursue` | `target`, `max_time` (`infinity`) | Move to where the target will be. |
| `evade` | `target`, `radius` (`infinity`), `max_time` (`infinity`) | Move away from where the target will be. |
| `wander` | `distance` (`2.0`), `radius` (`1.0`), `jitter` (`2.0`) | Move in a direction that changes slowly. |
| `avoid` | `lookahead` (`1.0` second), `clearance` (a tenth of `perception`) | Move around the obstacles of the world. |
| `contain` | `margin` (`perception`), `bounds` (those of the world) | Stay in the box. |
| `follow` | `path`, `ahead` (`perception`), `predict` (`0.5` second), `loop` (`false`) | Move along a list of points. |
| `cruise` | `speed` (`max_speed`) | Keep a speed in the direction of the movement. |
| `leader` | `target`, `distance` (half of `perception`), `slow_radius` (`perception`) | Stay behind a leader, and move out of its way. |
| `dodge` | `radius` (a quarter of `perception`), `horizon` (`2.0` seconds), `groups` (`all`), `brake` (`true`) | Move away from a neighbor that comes too near in the time of the horizon. With `brake => false`, the force does not brake the boid, and only steers it to a side: better in a narrow way, where a brake makes queues. In open land, the brake keeps the boids apart. For two streams, give `groups` the group of the other stream: in a crowd, the boids of the same stream are most of the threats. |
| `flow` | `field`, `predict` (`0.5` second) | Move in the direction of a field: a vector, a function of a position, or `{named, Name}` for a field of the world (`boids:set_field/3`, `boids_field`). |
| `walls` | `margin` (half of `perception`) | Move away from the walls of the grid of the boid (the option `grid`) that are nearer than the margin. |

`groups` is `all`, `same` (the group of the boid) or a list of groups.

With `oncoming => false`, a rule does not see a neighbor that comes from
the front: a neighbor whose velocity has a negative dot product with
the velocity of the boid. A neighbor with no velocity, and each
neighbor of a boid with no velocity, is seen (the product is 0): a boid
that stands keeps its space, and a neighbor that stands is in the way.
See "Two streams in a narrow way".

`target` is a point, `{boid, Id}` (a boid of the world), `{group,
Group}` (the nearest neighbor of that group) or `{related, Label}` (the
boid that this boid has the relation `Label` to, see `boids:relate/4`).
A target that does not exist gives no force.

A rule of your own is a function: `{Fun, Weight}`, where `Fun(Boid,
Neighbors, Seen)` gives the force. `Neighbors` are the boids that the
boid sees, the nearest first. `Seen` is what the boid perceives in this
step: `dt` (the seconds of the step), `obstacles`, `bounds`, `wrap`,
`grids` and `fields`.
`obstacles` has only the obstacles to the distance `reach/1` from the
boid, in the order of their ids: a rule that needs obstacles farther
than that does not get them. `grids` and `fields` are maps with the
grids and the fields that the boid uses, by their names (`named/1`).
Use `fun Module:Function/3` for a rule that stays when the code of the
module changes.

A boid can have a rule of the library two times, for example two
targets of `seek`. Give a name to each one: `{{seek, home}, 1.0,
#{target => {0, 0}}}`. The name of a rule is its first part: `seek`,
`{seek, home}` or the function. `add_rule/2` and `delete_rule/2` use it.

## The order of the rules

The rules of a boid are a list, and the list has an order.

- With `combine => sum` (the default), the order has no effect on the
  force. The force is the sum of the forces of all the rules, each
  multiplied by its weight, with the length `max_force` at most.
- With `combine => priority`, the order is the priority. Each rule, in
  the order of the list, takes a part of `max_force`, and the last rules
  get what stays. Put `avoid` first there.
- The order is also the order of `which_rules/1`, and `delete_rule/2`
  removes the first rule with a name.

`forces/3` gives the force of each rule, before the forces become one
force. Use it to see what each rule does, and to adjust the weights.

## Two streams in a narrow way

When two streams of boids go in opposite directions through a narrow
way (a bridge, a door, a corridor), `separation` pushes each boid back
from the boids that come to it, and the two streams stop each other.
Use these two rules together:

```erlang
%% Other is the group of the other stream.
[
    {separation, 1.5, #{radius => 0.7, oncoming => false}},
    {dodge, 4.0, #{groups => [Other], brake => false}}
]
```

- `separation` with `oncoming => false` keeps the space between the
  boids that go the same way, and does not push a boid back from a boid
  that comes from the front.
- `dodge` moves each boid to a side of a boid of the other stream that
  comes to it, before the two touch. When the two will be at the same
  point, each of them goes to its right (`boids_steer:dodge/4`): with
  walls, the two streams then make two lanes. With no option `groups`,
  `dodge` sees the boids of the same stream too. In a crowd they are
  most of its threats, and each of them pushes the boid to a side.
  With `brake => false`, `dodge` does not brake the boid: a boid that
  brakes in a narrow way stops the boids behind it.

The two rules are necessary to keep the streams apart. With
`oncoming => false` and no `dodge`, the two streams go through each
other: a boid is then as near to a boid from the front as with no
`separation` at all. When the boids may go through each other, leave
out `dodge`: that gives the most trips. The weight of `dodge` is the
adjustment: a smaller weight lets more boids through a very narrow way,
and a larger weight keeps the boids of the two streams farther apart.

## The grid of a boid

A world can have grids of cells, each with a name (`boids:set_grid/3`,
`boids_grid`). The world owns a grid. A boid has only the name of one
grid, in its option `grid`. That grid is the land where the boid lives:

- **The walk:** the boid cannot go into a blocked cell. See "The places
  where a boid can walk".
- **The sight:** the cells with an opacity stop or dim the sight of the
  boid. See "The sight".
- **The ground:** the terrain of the cell of the boid changes its speed
  and its force. See "The ground".
- **The rule `walls`** moves the boid away from the walls of this grid.

A boid with `grid => none` (the default) has none of these: a bird
flies over the town. The option is data: the option `defaults` of a
world can give it to all the boids, and a boid of another kind can have
another name. Thus walls can be for people, and water for boats. A name
with no grid in the world is as `none`. No grid can have the name
`none`.

A boid reads only the cells near it. It does not look at the full
grid, and it makes no plan with it:

- **At each step,** it reads one byte for its own cell: the number of
  steps to the nearest wall, and to the nearest cell with an opacity,
  to a limit of 15 (`boids_grid:clearance/3`). It also reads the
  terrain of its own cell.
- **Only when such a cell is near,** it reads the cells of its step
  (the slide), the cells in the margin of the rule `walls`, and the
  cells on the line to each neighbor that is not nearer than the
  clearance. No neighbor is farther than `perception`.

The process of a boid has a reference to the two binaries of the grid,
not a copy: all the boids of a node share them. The process reads the
grid of the world again only after a change of a grid.

A boid knows a far place only from a field of directions (the rule
`flow` with `field => {named, Name}`, `boids_field`). The world
calculates the field from the full grid, as signs on the ground, and
the boid reads only the direction at its own position.

## The places where a boid can walk

The rules give forces, and the forces add: a force can push a boid into
a wall. The grid of a boid is a hard limit, which no force can pass: a
boid with `grid => Name` can be only in the open cells of that grid.

- **The slide.** The limit is in the movement of a step
  (`integrate/4`), after the forces and before `handle_act/1` of a
  `gen_boid`. If the line from the old position to the new position
  goes into a blocked cell, the boid slides along the edge: the library
  removes the part of the movement into the edge, and the same part of
  the velocity. A boid that goes into a wall at 45 degrees thus slides
  along it at 0.71 of its speed. A boid stops only in a corner. The
  contact is exact, for each speed and each length of step.
- **All the steps.** The steps of a `gen_boid`, of `boids:step/2`, and of
  `boids:plan/3` and `boids:advance/3` (a process of `boids:join/2`)
  obey the limit. `boids:populate/3` puts boids only in walkable places.
  With `step/4` of this module, give the grid in `Seen`: `#{grids =>
  #{Name => Grid}}`.
- **A door.** `boids:set_grid/3` with a new grid for the same name
  changes the walls for all the boids, from their next step. A boid
  that is then in a blocked cell goes to the nearest walkable place at
  the start of its next step (`boids_grid:nearest/2`), and makes its
  step from there. So does a boid that starts in a blocked cell. When
  the grid has no open cell, the boid has no limit.
- **A blocked obstacle** (`boids:set_obstacle/5` with `blocked =>
  true`) is a wall with a round edge: a boid slides along it in the
  same step as along the cells, and the first contact of the line of
  its movement stops it. Such an obstacle acts on a boid with no grid
  too, unless its terrain has the key `grid`: then it acts only on the
  boids of that land. A boid in a blocked obstacle goes to the nearest
  place of its edge at the start of its next step, when no wall of its
  grid is on the way there. With `step/4` of this module, give the
  obstacles in `Seen`: `#{obstacles => boids:obstacles(World)}`.
- **Two dimensions.** A grid has two dimensions. A boid with three
  dimensions and a `grid` other than `none` is a bad option. An
  obstacle is a sphere in a world with three dimensions.
- **With `wrap`,** the cells are at their positions in the box: a boid
  that crosses a side of the box meets the walls of the opposite side.
- **The rule `walls`.** The limit only stops a movement into a wall. The
  rule `walls` moves a boid away from a wall before it touches it, so
  that the movement is smooth and the limit acts only a little. The
  force is larger when the wall is nearer, and it does not change with
  the thickness or the length of a wall (`boids_steer:walls/3`).

## The sight

The cells that stop a boid also stop or dim its sight. A boid with
`grid => Name` sees a neighbor through the cells of that
grid on the line between them (`boids_grid:clarity/4`). Each cell has a
terrain, and each terrain has an opacity (see "The terrains" in
`boids_grid`):

- **A wall** (the opacity 1) hides all the boids behind it.
- **Water, a pit, a low fence** (a blocked terrain with the opacity 0)
  stop the boid, but not its sight.
- **Deep water, dark glass, a bush, smoke** (an opacity between 0 and
  1) remove a part of the sight for each cell of the line. The result
  is the clarity of the line, from 1.0 to 0.0, and the boid sees a
  neighbor only when its distance is not more than `perception *
  clarity`. Thus a boid sees a near neighbor across deep water, and
  not a far one.
- **A neighbor that the boid sees with a clarity less than 1** has the
  key `clarity` in its map. Your rules and callbacks can use it: for
  example, a guard that is not sure of what it sees.

A door that is open for the boid is open for its sight too. The rules,
`handle_sense/2` and `handle_decide/2` get only the neighbors that the
boid sees: thus `separation`, `cohesion`, `flee` with `{group, Group}`
and the other rules do not act through a wall.

- **The obstacles.** An obstacle with a terrain that has an opacity
  (`boids:set_obstacle/5`) stops or dims the sight as a cell does, for
  each boid that it acts on: a rock hides the boids behind it, and
  smoke dims the sight (see "The sight through a body" in
  `boids_body`). The clarity of a line is the product of the parts of
  its cells and of its obstacles. An obstacle with no terrain
  (`boids:set_obstacle/4`) hides nothing, and stops no boid: only the
  rule `avoid` steers around it.

- **Only the grid of the boid.** A boid with `grid => none`, or with
  a name that has no grid, sees through all the walls: a bird over the
  town sees the people in the houses. A wall of the grid of another kind
  does not hide a boid either. Give each kind the grid of the cells that
  stop its movement and its sight.
- **A target `{boid, Id}`** comes from the world, not from the sight
  (the function `lookup` of `Seen`): a boid finds its leader behind a
  wall. A target `{group, Group}` is the nearest neighbor of that group,
  so a wall hides it.
- **A boid in a blocked cell** (a door closed on it) looks from the
  nearest walkable place, where it goes at the start of its movement.
  In a grid with no open cell, no wall hides a boid.
- **With `wrap`,** the line goes to the nearest position of the
  neighbor, and continues at the opposite side of the box.
- **`max_neighbors`** counts only the boids that the boid sees.
- **The bodies of the boids.** A boid with the option `body` and an
  opacity hides or dims the boids behind it, as an obstacle does (see
  "The body of a boid").
- **The cost** is one read of a byte for the boid (the distance around
  it in which no cell dims its sight, `boids_grid:clearance/3`), and
  one line through the grid for each neighbor in the angle of the boid
  that is farther than that distance. See "The sight" in the guide
  "Walls" for the measurements. A boid looks only at the obstacles to
  the distance `reach/1` from it: with no such obstacle with an
  opacity, the obstacles of the world cost nothing.
- **All the steps.** `gen_boid`, `boids:step/2` and `boids:sense/2` use
  the grid and the obstacles. `perceive/2` has no grid and no obstacle:
  give them in `Seen` to `perceive/3`.
- **The heights.** A boid with a body looks from the height of its
  eye, and a terrain with the keys `bottom` and `top` stops or dims
  only the lines at its heights: a person sees a person over a low
  wall, and a cat sees below a door with a gap at the floor. See "The
  heights".

## The ground

The terrain of the cell of a boid also changes its movement
(`boids_grid:ground/2`), for a boid with `grid => Name`:

- **The speed** of the terrain multiplies `max_speed` and `min_speed`
  of the boid while it is in the cell: 0.5 for mud, 1.5 for a road. A
  boid that comes into the mud is slow from its next step, and it gets
  its speed again from the rules when it comes out.
- **The traction** of the terrain multiplies the force of the rules:
  0.1 for ice. The boid keeps its velocity, and it turns, starts and
  stops slowly. With the traction 0, no rule changes the velocity.
- **The walls act as before:** a boid on ice slides along a wall, and
  does not go into a blocked cell.
- **The ways:** the cost of a terrain is `1 / speed` when you give no
  cost. A field of directions (`boids_field`) then goes around the mud
  when the way around takes less time.
- **A boid with `grid => none`** has no ground of cells: a bird flies
  over the mud. A grid in which no terrain has a speed or a traction
  costs no read.
- **An obstacle** with a `speed` or a `traction` in its terrain
  (`boids:set_obstacle/5`) is ground too: a puddle, a sheet of ice. For
  a boid in its circle, its numbers multiply those of the cell. Give
  the key `grid` to its terrain, and a bird flies over it.

## The body of a boid

A boid is a point. With the option `body`, it is a circle around its
position (a sphere in three dimensions), as an obstacle is:

| Key | Default | Description |
|---|---|---|
| `radius` | `0.0` | The radius of the body. |
| `opacity` | `0.0` | The part of the sight that a line through the center of the body removes: from 0 (the body hides nothing) to 1 (an ox: it hides the boids behind it). |
| `blocked` | `false` | `true`: no other boid goes into the body. The boid is then a blocked obstacle that moves. |
| `bottom` | `0.0` | The height at which the body starts: more than 0 for a bird. See "The heights". |
| `top` | `bottom` | The height at which the body ends. |
| `legs` | `0.0` | The height of the legs, from the bottom of the body: the part of the body that does not hide. |
| `eye` | `top` | The height from which the boid looks: from `bottom` to `top`. |

```erlang
{ok, World} = boids:start_world(),
{ok, Space, Me} = boids:join(World, #{id => me, pos => {0.0, 0.0}}),
Ox = #{radius => 1.0, opacity => 1.0},
{ok, ox} = boids:add(World, #{id => ox, pos => {4.0, 0.0}, tick => manual, body => Ox}),
{ok, hare} = boids:add(World, #{id => hare, pos => {8.0, 0.0}, tick => manual}),
%% The ox hides the hare. The edge of the ox is at 3 units.
[Seen = #{id := ox, dist := 4.0, body := #{radius := 1.0}}] = boids:sense(Space, Me),
3.0 = boids_body:gap(Me, Seen),
%% An ox with no opacity hides nothing.
ok = boids:update(World, ox, #{body => #{radius => 1.0}}),
[#{id := ox}, #{id := hare}] = boids:sense(Space, Me).
```

- **The rules `separation` and `dodge`** use the distance between the
  edges of the two bodies (`boids_body:gap/2`): the distance between
  the centers, less the two radii. The option `radius` of each of the
  two rules is then for that distance. Thus an ox and a hare stay apart
  by the same space between their edges, and a boid moves away from a
  large boid sooner. Bodies that touch or overlap count as bodies with
  their edges at 1 % of the sum of their radii: the force of
  `separation` has a limit.
- **The sight.** A body with an opacity hides or dims the boids behind
  it, with the law of an obstacle (see "The sight through a body" in
  `boids_body`). The clarity of a line is the product of the parts of
  its cells, of its obstacles and of its bodies. The body of a boid
  does not hide that boid, and a boid does not look through its own
  body. Only a body with its center in the `perception` of the boid
  dims its sight.
- **A body is soft.** With `blocked => false`, it does not stop
  another boid: the rules keep two bodies apart, as they keep two
  points apart. In a dense crowd, two bodies can overlap.
- **A blocked body is hard.** With `blocked => true`, each other boid
  stops with the edge of its body at the edge of this body, and slides
  along it, as along a blocked obstacle (`blockers/2`): a point stops
  at the edge. The library decides nothing more: no boid pushes
  another, and the rules of each boid steer it around. Give
  `blocked => true` to all the boids of a crowd, and no two of them
  overlap. A blocked body stops also a boid that does not see it.

  ```erlang
  %% A post: a boid with a blocked body, 5 units from a walker.
  Body = boids_body:body(#{radius => 2.0, blocked => true}),
  Post = #{id => post, offset => {5.0, 0.0}, dist => 5.0, body => Body},
  Walker = boids_boid:new(#{pos => {0.0, 0.0}, vel => {10.0, 0.0}, rules => []}),
  [{{5.0, 0.0}, 2.0}] = boids_boid:blockers(Walker, [Post]),
  %% The walker stops at the edge of the post.
  #{pos := {X, _}} = boids_boid:step(Walker, [Post], #{}, 1.0),
  true = X < 3.0 andalso X > 2.99.
  ```

  - Two boids that move in the same step can each go to the same free
    place. Their bodies then overlap for one step, by the movement of
    one step at most, and each boid goes out at its next step.
  - A jam is possible. A crowd of blocked bodies at a narrow door can
    stop, as a real crowd does: keep the rule `separation`, which
    gives each boid the space to move. Two streams that meet in a
    narrow way jam most: see the guide "Boid" for the measurements.
  - The way out of a body is not a movement of the rules: in that step,
    a boid can go farther than its `max_speed` permits.
  - The walls of the grid come first. When a wall is on the way out of
    a body, the boid stays in that body and makes its step there. Thus
    a crowd pushes no boid into a wall.
  - A boid that goes exactly to the center of a blocked body stops at
    its edge, as at a wall.
  - `boids:populate/3` does not look at the bodies: two new boids can
    overlap, and each then goes out at its first step.
- **The walls and the obstacles stop the center of a boid.** A body
  does not make the boid wider for a wall or for a door. To keep the
  edge of a body away from a wall, give the radius to the `margin` of
  the rule `walls`, and to the `clearance` of the rule `avoid`.
- **The other rules** use the centers: `cohesion`, `alignment`,
  `arrive`, `pursue` and the others do not change with a body.
- **A neighbor with a body** has the key `body` in its map
  (`boids_space:near/3`), and a neighbor with no body has no such key.
  A rule of yours can use `boids_body:radius/1` and `boids_body:gap/2`.
- **The body is a part of the row of the boid** in its world: the
  boids of all the nodes see it, `boids:update/3` changes it for all,
  and a save of the world has it.
- **The cost.** In a world with no body, the cost is one test for each
  step (`bodies/2`). A step of one boid with 14 neighbors took 2.1
  microseconds with no body, and 3.0 microseconds when each boid has a
  radius. When each body is blocked too, it took 5.9 microseconds: the
  movement tests the circle of each near boid. When each boid has an
  opacity and no blocked body, it took 9.0 microseconds: each line of
  sight then looks at each body that is nearer than its end. With
  `max_neighbors`, the boid makes no line after the last
  neighbor that it keeps. See the guide "Boid" for the measurements.

## The heights

A world with two dimensions is flat, but its things have heights. A
terrain starts at its key `bottom` and ends at its key `top` (see "The
heights" in `boids_grid`), and the body of a boid does too. A thing
stops, dims or pushes another thing only when the two have a height in
common.

```erlang
%% A low wall (w), and a door with a gap at the floor (d).
Yard = boids_grid:from_rows([
    "....w....d....",
    "....w....d....",
    "....w....d...."
], #{terrains => #{
    $w => #{blocked => true, top => 1.0},
    $d => #{blocked => true, bottom => 0.3}
}}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {14, 3}}}),
ok = boids:set_grid(World, yard, Yard),
Person = #{radius => 0.3, top => 1.8, eye => 1.7},
{ok, Space, Ann} = boids:join(World, #{id => ann, pos => {2.5, 1.5}, grid => yard, body => Person}),
{ok, bob} = boids:add(World, #{id => bob, pos => {7.5, 1.5}, tick => manual, body => Person}),
{ok, eve} = boids:add(World, #{id => eve, pos => {11.5, 1.5}, tick => manual, body => Person}),
%% Ann sees Bob over the low wall. The door hides Eve.
[#{id := bob}] = boids:sense(Space, Ann),
%% A cat between the wall and the door looks from the height 0.25. It
%% sees the feet of Eve below the door, and the wall hides Ann.
Cat = boids_boid:new(#{id => cat, pos => {6.5, 1.5}, grid => yard, body => #{radius => 0.2, top => 0.25}}),
[#{id := bob}, #{id := eve}] = boids:sense(Space, Cat),
%% The wall stops Ann. A bird flies over it.
false = boids_grid:walkable(Yard, {4.5, 1.5}, boids_body:span(Ann)),
Bird = boids_boid:new(#{pos => {4.5, 1.5}, grid => yard, body => #{radius => 0.2, bottom => 10.0, top => 10.3}}),
true = boids_grid:walkable(Yard, {4.5, 1.5}, boids_body:span(Bird)).
```

- **The body.** A body goes from its `bottom` to its `top`
  (`boids_body:span/1`). A person has `top => 1.8`, and a bird has
  `bottom => 10.0, top => 10.3`. Two things have a height in common
  when each of them starts at or below the end of the other: a touch
  counts.
- **The walk.** A blocked cell of the grid of the boid, a blocked
  obstacle and a blocked body stop the boid only when they have a
  height in common with its body. The legs are a part of the body. A
  person does not go through a low wall, and goes below a bridge. A
  bird flies over the two. A boid with its bottom at the top of a cell
  or of an obstacle, or over it, stands on that thing: the thing does
  not stop the boid.
- **The ground.** The speed and the traction of a cell or of an
  obstacle change the movement of a boid only when its body starts at
  the ground (`bottom => 0.0`): a bird is not slow over the mud.
- **The sight.** A boid looks from the height `eye`. One line goes to
  the top of a neighbor. When a thing dims that line, a second line
  goes to the bottom of the neighbor, and the clarity is that of the
  better line. A cell, an obstacle or a body dims a line only on the
  part of the line that is at its heights. Thus a tall boid sees over a
  crowd, a boid sees a neighbor over a low wall from near the wall and
  not from far, and a boid sees the feet of a neighbor below a door
  with a gap.
- **The length of a line** is its real length, with its heights: a
  line that goes down is longer than its length on the ground. Thus a
  fish in deep water sees less of a person in a boat than a fish near
  the surface, and a person who stands sees more of the fish than a
  person who sits (see "The heights" in the guide "Walls").
- **The legs.** A body hides only from the top of its legs
  (`bottom + legs`) to its top: a cat sees between the legs of a
  giraffe. The legs stop a boid as the other parts of the body do.
- **The rules.** The rule `walls` gets only the walls that have a
  height in common with the body, and the rule `avoid` only such
  obstacles. An obstacle with no terrain goes from the ground to the
  sky. For the rules `separation` and `dodge`, two bodies with no
  height in common are two points: the radii do not count.
- **A boid with no body** is a point on the ground. Its heights are
  from 0.0 to 0.0, and it looks from 0.0: it goes and looks below a
  door with a gap. Give a body with a `top` to each boid that such a
  door must stop.
- **The defaults** change nothing. A terrain with no heights goes from
  the ground to the sky, and a body with no heights is at the ground:
  each terrain then stops and dims each boid.
- **Three dimensions.** In a world with three dimensions, the heights
  have no effect: the position of a boid has its height.
- **A field of directions** does not read the heights (`boids_field`):
  a bridge is a wall for a way.
- **`boids:populate/3`** puts a boid only in a place where its body can
  be: not in a low wall, but below a bridge.
- **The cost.** A step in which nothing that dims has heights makes
  one line for each neighbor, as before: the measurements of such a
  step did not change. With heights, a boid makes a second line for
  each neighbor that a thing dims. For one boid with 14 neighbors, the
  sight and the rules took 9.0 microseconds when each boid has a radius
  and the opacity 0.3, and 10.1 microseconds when each boid also has a
  top and an eye. See "The heights" in the guide "Walls" for the
  measurements.
""".

-export([new/1, update/2, options/1, options/2, entry/1, to_map/1]).
-export([add_rule/2, delete_rule/2, which_rules/1]).
-export([perceive/2, perceive/3, perceive/4, bodies/2, blockers/2]).
-export([reach/1, named/1, forces/3, force/3, integrate/4, step/4, walkable/2]).

-export_type([boid/0, rule/0, name/0, target/0, seen/0]).

-type vec() :: boids_vec:vec().
-type boid() :: #{
    id := term(),
    pos := vec(),
    vel := vec(),
    group := term(),
    data := term(),
    max_speed := number(),
    min_speed := number(),
    max_force := number(),
    mass := number(),
    perception := number(),
    fov := number(),
    max_neighbors := pos_integer() | infinity,
    rules := [{name(), number(), map()}],
    combine := sum | priority,
    grid := none | term(),
    body := none | boids_body:body(),
    memory := map(),
    state := term()
}.
-type rule_name() ::
    separation
    | alignment
    | cohesion
    | seek
    | flee
    | arrive
    | pursue
    | evade
    | wander
    | avoid
    | contain
    | follow
    | cruise
    | leader
    | dodge
    | flow
    | walls.
-type name() ::
    rule_name()
    | {rule_name(), Id :: term()}
    | fun((boid(), [boids_space:neighbor()], seen()) -> vec()).
-type rule() :: {name(), number()} | {name(), number(), map() | [{atom(), term()}]}.
-type target() :: vec() | {boid, term()} | {group, term()} | {related, term()}.
-type seen() :: #{
    neighbors => [boids_space:neighbor()],
    dt => number(),
    bounds => {vec(), vec()} | undefined,
    wrap => boolean(),
    obstacles => [boids_steer:obstacle()],
    grids => #{term() => boids_grid:grid()},
    fields => #{term() => boids_field:field()},
    bodies => boolean(),
    blockers => [boids_body:circle()],
    lookup => fun((term()) -> {ok, #{pos := vec(), vel := vec(), _ => _}} | error),
    related => fun((term(), term()) -> [term()]),
    _ => _
}.

-define(FULL_CIRCLE, 6.283185307179586).

%% The most contacts with walls in the movement of one step. A boid that
%% goes into a corner has two. Three are possible when the line goes
%% exactly through a corner of cells.
-define(CONTACTS, 3).

-doc """
Make a boid from its options. A bad option gives the error
`{bad_option, {Key, Value}}`. Each number is 1.0e100 at most, and each
vector of a rule has the size of the position.
""".
-spec new(map() | [{atom(), term()}]) -> boid().
new(Opts0) ->
    Opts = to_map(Opts0),
    Pos = check(pos, maps:get(pos, Opts, undefined)),
    Base = #{
        id => make_ref(),
        vel => boids_vec:zero(boids_vec:dim(Pos)),
        group => default,
        data => undefined,
        max_speed => 10.0,
        min_speed => 0.0,
        max_force => 20.0,
        mass => 1.0,
        perception => 10.0,
        fov => ?FULL_CIRCLE,
        max_neighbors => infinity,
        rules => [{separation, 1.5}, {alignment, 1.0}, {cohesion, 1.0}],
        combine => sum,
        grid => none,
        body => none,
        memory => #{},
        state => undefined
    },
    validate(maps:merge(Base, Opts)).

-doc """
Change options of a boid. The id and the size of the position do not
change. A bad option gives the error `{bad_option, {Key, Value}}`.
""".
-spec update(boid(), map() | [{atom(), term()}]) -> boid().
update(Boid = #{pos := Old}, Changes0) ->
    Changes = to_map(Changes0),
    [error({bad_option, {Key, maps:get(Key, Changes)}}) || Key <- [id, memory], is_map_key(Key, Changes)],
    case validate(maps:merge(Boid, Changes)) of
        #{pos := New} when tuple_size(New) =/= tuple_size(Old) -> error({bad_option, {pos, New}});
        %% A rule that the boid has no more has no memory.
        Changed = #{rules := Rules, memory := Memory} ->
            Changed#{memory := maps:with([Name || {Name, _, _} <- Rules], Memory)}
    end.

-doc """
Add a rule at the end of the rules of a boid: `{Name, Weight}` or
`{Name, Weight, Options}`. A bad rule gives the error `{bad_option,
{rules, Rule}}`.
""".
-spec add_rule(boid(), rule()) -> boid().
add_rule(Boid = #{rules := Rules}, Rule) ->
    update(Boid, #{rules => Rules ++ [Rule]}).

-doc "Remove the first rule with the name `Name` from a boid. A boid with no such rule does not change.".
-spec delete_rule(boid(), name()) -> boid().
delete_rule(Boid = #{rules := Rules}, Name) ->
    update(Boid, #{rules => lists:keydelete(Name, 1, Rules)}).

-doc "The names of the rules of a boid, in their order.".
-spec which_rules(boid()) -> [name()].
which_rules(#{rules := Rules}) ->
    [Name || {Name, _, _} <- Rules].

-doc """
Check options with no boid, and give them as a map: each value alone,
and not the values together. `boids:start_world/1` checks the
`defaults` of a world with this function.
""".
-spec options(map() | [{atom(), term()}]) -> map().
options(Opts) ->
    maps:map(fun check/2, to_map(Opts)).

-doc """
As `options/1`, for a boid of a world with `Dim` dimensions, and also
the values together: the vectors have `Dim` numbers, and `min_speed` is
not more than `max_speed`. A key that the options do not have is not
checked. Use it for options that come from a file or from a player,
before there is a boid:

```erlang
Rules = [{seek, 1.0, #{target => {8, 5}}}, {separation, 1.5}],
#{rules := [_, {separation, 1.5, #{}}]} = boids_boid:options(#{max_speed => 4, rules => Rules}, 2),
%% The target has three numbers, and the world has two dimensions.
Bad = {seek, 1.0, #{target => {8, 5, 0}}},
{bad_option, {rules, {seek, 1.0, _}}} =
    try boids_boid:options(#{rules => [Bad]}, 2) catch error:Reason -> Reason end.
```
""".
-spec options(map() | [{atom(), term()}], 2 | 3) -> map().
options(Opts, Dim) when Dim =:= 2; Dim =:= 3 ->
    together(options(Opts), Dim).

-doc """
The part of a boid that the other boids see: the row of `boids_space`.
Only a boid with a body has the key `body`.
""".
-spec entry(boid()) -> boids_space:entry().
entry(Boid = #{body := none}) -> maps:with([id, pos, vel, group, data], Boid);
entry(Boid) -> maps:with([id, pos, vel, group, data, body], Boid).

-doc false.
to_map(Opts) when is_map(Opts) -> Opts;
to_map(Opts) when is_list(Opts) ->
    try
        maps:from_list(Opts)
    catch
        error:badarg -> error({bad_option, Opts})
    end;
to_map(Opts) -> error({bad_option, Opts}).

validate(Boid) ->
    Checked = #{pos := Pos} = options(Boid),
    together(Checked, tuple_size(Pos)).

%% The options that agree only together. Each vector has the size Dim.
together(Checked, Dim) ->
    Rules = maps:get(rules, Checked, []),
    [error({bad_option, {rules, Rule}}) || Rule = {Name, _, Opts} <- Rules, not is_function(Name), not sized(Opts, Dim)],
    case Checked of
        #{pos := Pos} when tuple_size(Pos) =/= Dim -> error({bad_option, {pos, Pos}});
        #{vel := Vel} when tuple_size(Vel) =/= Dim -> error({bad_option, {vel, Vel}});
        #{min_speed := Min, max_speed := Max} when Min > Max -> error({bad_option, {min_speed, Min}});
        %% A grid has two dimensions.
        #{grid := Name} when Dim =:= 3, Name =/= none -> error({bad_option, {grid, Name}});
        _ -> Checked
    end.

sized(Opts, Dim) ->
    Vectors =
        [Point || #{target := Point} <- [Opts], is_tuple(Point), not is_atom(element(1, Point))] ++
            [Vector || #{field := Vector} <- [Opts], is_tuple(Vector), not is_atom(element(1, Vector))] ++
            [Corner || #{bounds := {Min, Max}} <- [Opts], Corner <- [Min, Max]] ++
            maps:get(path, Opts, []),
    lists:all(fun(Vector) -> tuple_size(Vector) =:= Dim end, Vectors) andalso flat(Opts, Dim).

%% A field of the world has two dimensions.
flat(#{field := {named, _Name}}, Dim) -> Dim =:= 2;
flat(_Opts, _Dim) -> true.

check(Key, Value) ->
    case ok(Key, Value) of
        true -> Value;
        false -> error({bad_option, {Key, Value}});
        {ok, Other} -> Other
    end.

ok(id, _) -> true;
ok(group, _) -> true;
ok(data, _) -> true;
ok(memory, Memory) -> is_map(Memory);
ok(state, _) -> true;
ok(pos, Pos) -> boids_vec:is_vec(Pos);
ok(vel, Vel) -> boids_vec:is_vec(Vel);
ok(max_speed, N) -> boids_vec:is_size(N);
ok(min_speed, N) -> boids_vec:is_size(N);
ok(max_force, N) -> boids_vec:is_size(N);
ok(mass, N) -> boids_vec:is_size(N) andalso N > 0;
ok(perception, N) -> boids_vec:is_size(N);
ok(fov, N) -> boids_vec:is_size(N);
ok(max_neighbors, N) -> N =:= infinity orelse (is_integer(N) andalso N > 0);
ok(combine, Combine) -> Combine =:= sum orelse Combine =:= priority;
%% A grid or a function is not a name: the world has the grid.
ok(grid, Name) -> not (boids_grid:is_grid(Name) orelse is_function(Name));
ok(body, none) -> true;
ok(body, Body) ->
    try
        {ok, boids_body:body(Body)}
    catch
        error:badarg -> false
    end;
ok(rules, Rules) when is_list(Rules) -> {ok, [rule(Rule) || Rule <- Rules]};
ok(_, _) -> false.

%% --- The rules: the check --------------------------------------------

rule({Name, Weight}) ->
    rule({Name, Weight, #{}});
rule({Name, Weight, Opts}) when is_list(Opts) ->
    try maps:from_list(Opts) of
        Map -> rule({Name, Weight, Map})
    catch
        error:badarg -> error({bad_option, {rules, {Name, Weight, Opts}}})
    end;
rule(Rule = {Name, Weight, Opts}) when is_number(Weight), is_map(Opts) ->
    case keys(base(Name)) of
        {Necessary, Optional} ->
            Base = base(Name),
            Good =
                Necessary -- maps:keys(Opts) =:= [] andalso
                    maps:keys(Opts) -- (Necessary ++ Optional) =:= [] andalso
                    lists:all(fun({Key, Value}) -> opt(Base, Key, Value) end, maps:to_list(Opts)),
            Good orelse error({bad_option, {rules, Rule}}),
            Rule;
        custom when is_function(Name, 3), Opts =:= #{} ->
            Rule;
        custom ->
            error({bad_option, {rules, Rule}})
    end;
rule(Rule) ->
    error({bad_option, {rules, Rule}}).

%% The rule of the library of a name: seek for seek and for {seek, Id}.
base({Base, _Id}) -> Base;
base(Base) -> Base.

%% The necessary options and the other options of each rule of the library.
keys(separation) -> {[], [radius, groups, oncoming]};
keys(alignment) -> {[], [radius, groups, oncoming]};
keys(cohesion) -> {[], [radius, groups, oncoming]};
keys(seek) -> {[target], []};
keys(flee) -> {[target], [radius]};
keys(arrive) -> {[target], [slow_radius]};
keys(pursue) -> {[target], [max_time]};
keys(evade) -> {[target], [radius, max_time]};
keys(wander) -> {[], [distance, radius, jitter]};
keys(avoid) -> {[], [lookahead, clearance]};
keys(contain) -> {[], [bounds, margin]};
keys(follow) -> {[path], [ahead, predict, loop]};
keys(cruise) -> {[], [speed]};
keys(leader) -> {[target], [distance, slow_radius]};
keys(dodge) -> {[], [radius, horizon, groups, brake]};
keys(flow) -> {[field], [predict]};
keys(walls) -> {[], [margin]};
keys(_) -> custom.

opt(Name, radius, N) when Name =:= wander; Name =:= dodge -> boids_vec:is_size(N);
opt(_, radius, N) -> is_distance(N);
opt(_, max_time, N) -> is_distance(N);
opt(_, groups, Groups) -> Groups =:= all orelse Groups =:= same orelse is_list(Groups);
opt(_, oncoming, Oncoming) -> is_boolean(Oncoming);
opt(_, brake, Brake) -> is_boolean(Brake);
opt(_, target, {boid, _}) -> true;
opt(_, target, {group, _}) -> true;
opt(_, target, {related, _}) -> true;
opt(_, target, Point) -> boids_vec:is_vec(Point);
opt(_, bounds, {Min, Max}) -> boids_vec:is_box(Min, Max);
opt(_, path, Path) -> is_list(Path) andalso Path =/= [] andalso lists:all(fun boids_vec:is_vec/1, Path);
opt(_, loop, Loop) -> is_boolean(Loop);
opt(_, field, {named, _Name}) -> true;
opt(_, field, Field) -> is_function(Field, 1) orelse boids_vec:is_vec(Field);
opt(_, Key, N) when Key =/= bounds -> boids_vec:is_size(N);
opt(_, _, _) -> false.

is_distance(N) -> N =:= infinity orelse boids_vec:is_size(N).

%% --- One step --------------------------------------------------------

-doc """
As `perceive/3`, with no walls and no obstacles: the boid sees through
the walls of its grid. Give the grid and the obstacles in `Seen` to
`perceive/3`.
""".
-spec perceive(boid(), [boids_space:neighbor()]) -> [boids_space:neighbor()].
perceive(Boid, Near) ->
    perceive(Boid, Near, #{}).

-doc """
The neighbors that a boid sees, from the boids near it (the result of
`boids_space:near/3`, in the order of the distance). The boid does not
see itself, and it sees only the boids in its angle `fov`. A boid with
the option `grid` sees through the cells of its grid (the key
`grids` of `Seen`, with `wrap` and `bounds`): it does not see a boid
behind a wall, and it sees a boid behind cells with an opacity only to
the distance `perception * Clarity`. Such a neighbor has the key
`clarity` (see "The sight"). The obstacles with an opacity that act on
the boid (the key `obstacles` of `Seen`) hide and dim in the same way.
With `max_neighbors`, the boid sees only the nearest of the boids that
it sees.
""".
-spec perceive(boid(), [boids_space:neighbor()], seen()) -> [boids_space:neighbor()].
perceive(Boid, Near, Seen = #{bodies := Bodies}) ->
    perceive(Boid, Near, Seen, Bodies);
perceive(Boid, Near, Seen) ->
    perceive(Boid, Near, Seen, bodies(Boid, Near)).

-doc """
As `perceive/3`, with the result of `bodies/2` for these boids.
`gen_boid` calls this function, so that one test of the bodies is for
the sight and for the rules of a step.
""".
-spec perceive(boid(), [boids_space:neighbor()], seen(), boolean()) -> [boids_space:neighbor()].
perceive(Boid = #{id := Id, pos := Pos, vel := Vel, fov := Fov, max_neighbors := Max}, Near, Seen, Bodies) ->
    Heading = boids_vec:normalize(Vel),
    All = Fov >= ?FULL_CIRCLE orelse boids_vec:norm2(Heading) == 0,
    Cos = math:cos(Fov / 2),
    InView = [N || N = #{id := Other} <- Near, Other =/= Id, All orelse in_view(N, Heading, Cos)],
    case sight(Boid, Seen, Pos, Bodies, Near) of
        none when Max =:= infinity -> InView;
        none -> lists:sublist(InView, Max);
        Sight -> through(InView, Sight, Pos, maps:get(perception, Boid), Max)
    end.

-doc """
True when a boid has a body, or when one of the boids of a list has
one: the boids near the boid (`boids_space:near/3`), or its neighbors.
The bodies can then dim the sight of the boid, and its rules
`separation` and `dodge` use the distance between the edges of the
bodies (see "The body of a boid").

`gen_boid` calls this function one time at each step, and gives the
result in the key `bodies` of `Seen`. In a world with no body, this
test is the only cost of the bodies.
""".
-spec bodies(boid(), [boids_space:neighbor()]) -> boolean().
bodies(#{body := none}, Near) -> bodied(Near);
bodies(_Boid, _Near) -> true.

bodied([#{body := _} | _]) -> true;
bodied([_ | Rest]) -> bodied(Rest);
bodied([]) -> false.

-doc """
The circles that stop the movement of a boid: one for each boid of a
list that has a blocked body (see "The body of a boid"). The list has
the boids near the boid (`boids_space:near/3`), or its neighbors.

The center of a circle is the nearest position of the other boid, and
its radius is the sum of the radii of the two bodies. The boid moves as
a point that stays out of these circles (`integrate/4`), so the two
bodies do not overlap.

`gen_boid` calls this function at each step in which `bodies/2` is
true, and gives the result in the key `blockers` of `Seen`.
""".
-spec blockers(boid(), [boids_space:neighbor()]) -> [boids_body:circle()].
blockers(Boid = #{id := Id, pos := Pos}, Near) ->
    Own = boids_body:radius(Boid),
    Span = boids_body:span(Boid),
    [
        {boids_vec:add(Pos, Offset), Radius + Own}
     || #{id := Other, offset := Offset, body := #{blocked := true, radius := Radius, bottom := Bottom, top := Top}} <- Near,
        Other =/= Id,
        Radius + Own > 0,
        boids_grid:overlap({Bottom, Top}, Span)
    ].

%% What dims the sight of a boid: the cells of its grid (eye/3), the
%% obstacles with an opacity that act on it (Veils, the circles of
%% boids_body:clarity/4), and the bodies of the boids near it (Crowd,
%% of boids_body:crowd/3). The cells and the circles each have a
%% distance from the boid in which they dim nothing: Free for the
%% cells, and Clear for the circles. With no grid, the eye is at the
%% position of the boid. Look is the height of the eye (look/2).
sight(Boid = #{id := Id}, Seen, Pos, Bodies, Near) ->
    Veils = [
        veil(Center, Radius, Terrain, Pos)
     || #{pos := Center, radius := Radius, terrain := Terrain = #{opacity := Opacity}} <- acting(Boid, Seen),
        Opacity > 0,
        Radius > 0
    ],
    case eye(Boid, Seen, Pos) of
        none ->
            case {Veils, crowd(Bodies, Near, Id, none)} of
                {[], []} ->
                    none;
                {_, Crowd} ->
                    Clear = clear(Crowd, boids_body:free(Pos, Veils)),
                    {none, box(Seen), Pos, infinity, Veils, Clear, Crowd, look(Boid, Bodies, none, Veils, Crowd)}
            end;
        {Grid, Box, Pos, Free} ->
            Crowd = crowd(Bodies, Near, Id, none),
            Clear = clear(Crowd, boids_body:free(Pos, Veils)),
            {Grid, Box, Pos, Free, Veils, Clear, Crowd, look(Boid, Bodies, Grid, Veils, Crowd)};
        {Grid, Box, Eye, Free} ->
            %% The eye is not at the position of the boid: the
            %% distances of its neighbors are not from the eye.
            Crowd = crowd(Bodies, Near, Id, boids_vec:sub(Pos, Eye)),
            {Grid, Box, Eye, Free, Veils, 0.0, Crowd, look(Boid, Bodies, Grid, Veils, Crowd)}
    end.

%% The circle of an obstacle that dims the sight. In a world with two
%% dimensions, an obstacle whose terrain has heights gives them: a line
%% of sight can go below it, or over it.
veil(Center, Radius, #{opacity := Opacity, bottom := Bottom, top := Top}, {_, _}) when Bottom > 0; Top =/= infinity ->
    {Center, Radius, Opacity, Bottom, Top};
veil(Center, Radius, #{opacity := Opacity}, _Pos) ->
    {Center, Radius, Opacity}.

%% The height of the eye of a boid, for its lines of sight. flat: each
%% line of the step has the height 0.0, and the boid makes one line for
%% each neighbor. That is:
%% - a step with no body: the boid and the boids near it are points on
%%   the ground;
%% - a step in which nothing that dims has heights (no cell of the
%%   grid, no obstacle, and no body of a boid dims): each line then has
%%   the same clarity at each height;
%% - each step in a world with three dimensions, where the heights
%%   have no effect.
look(Boid = #{pos := {_, _}}, true, Grid, Veils, Crowd) ->
    case Crowd =:= [] andalso level(Grid) andalso lists:all(fun(Veil) -> tuple_size(Veil) =:= 3 end, Veils) of
        true -> flat;
        false -> eye_height(Boid)
    end;
look(_Boid, _Bodies, _Grid, _Veils, _Crowd) ->
    flat.

level(none) -> true;
level(Grid) -> boids_grid:level(Grid).

eye_height(#{body := #{eye := Eye}}) -> Eye;
eye_height(_Point) -> 0.0.

%% The bodies of the boids near a boid that dim its sight. With no body
%% in the step (bodies/2), there is no read of the boids.
crowd(false, _Near, _Id, _Shift) -> [];
crowd(true, Near, Id, Shift) -> boids_body:crowd(Near, Id, Shift).

%% The distance from a boid in which no circle dims its sight: the
%% least distance to the edge of an obstacle (Free) or of a body. The
%% first body of a crowd is the nearest. A number is less than
%% infinity.
clear([Body | _], Free) -> min(Free, element(1, Body));
clear([], Free) -> Free.

%% The cells that dim the sight of a boid: its grid, the box of wrap,
%% the place of its eye, and the distance from the eye in which no cell
%% dims the sight (boids_grid:clearance/3). A boid in a blocked cell (a
%% door closed on it) looks from the nearest walkable place, where it
%% goes at the start of its movement: the distances of its neighbors
%% are not from that place, so the distance is 0. In a grid with no
%% open cell, no wall hides a boid.
eye(Boid, Seen, Pos) ->
    case grid(Boid, Seen) of
        none ->
            none;
        Grid ->
            Box = box(Seen),
            Span = boids_body:span(Boid),
            case boids_grid:walkable(Grid, Pos, Span) of
                true ->
                    {Grid, Box, Pos, boids_grid:clearance(Grid, Pos, sight)};
                false ->
                    case boids_grid:nearest(Grid, Pos, Box, Span) of
                        none -> none;
                        Eye -> {Grid, Box, Eye, 0.0}
                    end
            end
    end.

%% The obstacles of Seen with a terrain that act on a boid, each at the
%% nearest of its positions (with wrap). A boid does not see an obstacle
%% with a center of another size.
acting(Boid = #{pos := Pos}, Seen) ->
    [
        Obstacle#{pos := seen_at(Seen, Pos, At)}
     || Obstacle = #{pos := At, terrain := Terrain} <- maps:get(obstacles, Seen, []),
        tuple_size(At) =:= tuple_size(Pos),
        on_land(Terrain, Boid)
    ].

%% An obstacle with the key grid in its terrain is on that land: it
%% acts only on a boid with that grid.
on_land(#{grid := Name}, #{grid := Own}) -> Name =:= Own;
on_land(_Terrain, _Boid) -> true.

%% True when the rule avoid of a boid with the heights Span sees an
%% obstacle: the obstacle acts on the boid, the two have a height in
%% common, and the boid does not stand on the obstacle
%% (boids_grid:bars/2). An obstacle with no terrain acts on all the
%% boids, and goes from the ground to the sky.
acts(#{terrain := Terrain = #{bottom := Bottom, top := Top}}, Boid, Span) ->
    on_land(Terrain, Boid) andalso boids_grid:bars({Bottom, Top}, Span);
acts(_Obstacle, _Boid, _Span) ->
    true.

%% The neighbors that a boid sees through the cells of its grid,
%% through the obstacles and through the bodies of the other boids. A
%% neighbor nearer than the two clear distances needs no line. For the
%% others, the line goes from the eye to the neighbor: with wrap, to
%% its nearest position (its offset), and the line continues at the
%% opposite side of the box. The boid sees a neighbor to the distance
%% perception * Clarity: a wall or a rock (0.0) hides it at each
%% distance. The body of a neighbor does not hide that neighbor.
%%
%% The boid sees Max neighbors at most (max_neighbors): the lines to
%% the neighbors after them are not necessary.
through([], _Sight, _Pos, _Perception, _Max) ->
    [];
through(_Neighbors, _Sight, _Pos, _Perception, 0) ->
    [];
through([N | Rest], Sight, Pos, Perception, Max) ->
    case visible(N, Sight, Pos, Perception) of
        false -> through(Rest, Sight, Pos, Perception, Max);
        Seen when Max =:= infinity -> [Seen | through(Rest, Sight, Pos, Perception, Max)];
        Seen -> [Seen | through(Rest, Sight, Pos, Perception, Max - 1)]
    end.

%% A neighbor as the boid sees it, or false. With heights, one line
%% goes from the eye of the boid to the top of the neighbor, and a
%% second line goes to its bottom: the clarity is that of the better
%% line. The second line is necessary only when a thing dims the first.
visible(N = #{dist := Dist}, {_Grid, _Box, _Eye, Free, _Veils, Clear, _Crowd, _Look}, _Pos, _Perception) when
    Dist =< Free, Dist =< Clear, Free > 0
->
    N;
visible(N = #{dist := Dist, offset := Offset}, Sight, Pos, Perception) ->
    To = boids_vec:add(Pos, Offset),
    Clarity =
        case {element(8, Sight), N} of
            {flat, _} ->
                line(Sight, To, Pos, N, 0.0, 0.0);
            %% Two lines: to the top of the neighbor and, when
            %% something dims that line, to its bottom.
            {Look, #{body := #{bottom := Bottom, top := Top}}} ->
                case line(Sight, To, Pos, N, Look, Top) of
                    Dim when Dim < 1.0, Bottom < Top -> max(Dim, line(Sight, To, Pos, N, Look, Bottom));
                    Clear -> Clear
                end;
            %% A neighbor with no body is a point on the ground.
            {Look, _} ->
                line(Sight, To, Pos, N, Look, 0.0)
        end,
    case Clarity of
        1.0 -> N;
        _ when Dist =< Perception * Clarity -> N#{clarity => Clarity};
        _Dim -> false
    end.

%% The part of the sight that stays along one line from the eye of a
%% boid, at the height H0, to a neighbor at To, at the height H1. A
%% line shorter than the clear distance of the cells needs no read of
%% a cell (Free), and a line shorter than that of the circles needs no
%% circle (Clear).
%%
%% In a cell that dims (Free is 0), a line with no length on the ground
%% has a length when it goes up or down: a neighbor over the boid, or
%% below it.
line({Grid, Box, Eye, Free, Veils, Clear, Crowd, _Look}, To, Pos, N = #{dist := Dist}, H0, H1) ->
    case {Dist =< Free andalso (Free > 0 orelse H0 == H1), Dist =< Clear} of
        {true, _} ->
            veiled(Eye, To, Veils, Crowd, Pos, N, H0, H1);
        {false, true} ->
            boids_grid:clarity(Grid, Eye, To, Box, {H0, H1});
        {false, false} ->
            case boids_grid:clarity(Grid, Eye, To, Box, {H0, H1}) of
                Open when Open > 0 -> Open * veiled(Eye, To, Veils, Crowd, Pos, N, H0, H1);
                Hidden -> Hidden
            end
    end.

%% The part of the sight that stays along a line from the eye to a
%% neighbor at To, through the circles: the obstacles (Veils), and the
%% bodies of the other boids (Crowd). From the position of the boid,
%% the line is the offset of the neighbor.
veiled(Eye, To, Veils, [], _Pos, _Neighbor, H0, H1) ->
    boids_body:clarity(Eye, To, Veils, {H0, H1});
veiled(Eye, To, Veils, Crowd, Pos, #{id := Id, dist := Dist, offset := Offset}, H0, H1) ->
    Through =
        case Eye of
            Pos ->
                boids_body:dim(Offset, Crowd, Id, Dist, H0, H1);
            _ ->
                Move = boids_vec:sub(To, Eye),
                boids_body:dim(Move, Crowd, Id, boids_vec:norm(Move), H0, H1)
        end,
    case Through of
        Clarity when Clarity > 0, Veils =/= [] -> Clarity * boids_body:clarity(Eye, To, Veils, {H0, H1});
        Other -> Other
    end.

in_view(#{dist := Dist}, _Heading, _Cos) when Dist == 0 -> true;
in_view(#{offset := Offset, dist := Dist}, Heading, Cos) -> boids_vec:dot(Heading, Offset) / Dist >= Cos.

-doc """
The distance to which a boid gets the obstacles of its world, from its
position to the edge of an obstacle: the largest of `perception` and of
`Speed * lookahead + clearance`. `Speed` is the largest of `max_speed`
and of the speed of the boid. `lookahead` and `clearance` are the options
of the rule `avoid`, with their defaults when the boid has no such
rule. Thus the rule `avoid` gets each obstacle that it can touch.
""".
-spec reach(boid()) -> float().
reach(#{perception := Perception, max_speed := Max, vel := Vel, rules := Rules}) ->
    Speed = max(Max, boids_vec:norm(Vel)),
    Avoid = [Opts || {Name, _Weight, Opts} <- Rules, Name =:= avoid orelse is_tuple(Name) andalso element(1, Name) =:= avoid],
    Ahead = [
        Speed * maps:get(lookahead, Opts, 1.0) + maps:get(clearance, Opts, Perception / 10)
     || Opts <- case Avoid of
            [] -> [#{}];
            _ -> Avoid
        end
    ],
    float(lists:max([Perception | Ahead])).

-doc """
The force of each rule of a boid, in the order of its rules: a list of
`{Name, Force}`. Each force is multiplied by the weight of its rule. The
result also has the boid with the memory of its rules (the point of
`wander`).

`force/3` makes one force of these forces. Use this function to see what
each rule gives, for example to adjust the weights:

```erlang
{Forces, _Boid} = boids_boid:forces(Boid, Neighbors, #{dt => 0.05}),
[{separation, {1.2, 0.0}}, {alignment, {0.0, 0.4}}, {cohesion, {-0.3, 0.1}}] = Forces.
```
""".
-spec forces(boid(), [boids_space:neighbor()], seen()) -> {[{name(), vec()}], boid()}.
forces(Boid = #{rules := Rules, memory := Memory0}, Neighbors, Seen) ->
    {Forces, Memory} =
        lists:mapfoldl(
            fun({Name, Weight, Opts}, Memory1) ->
                case apply_rule(base(Name), Opts, Boid, Neighbors, Seen, Memory1, Name) of
                    %% A force is a tuple of numbers. Only a rule of the
                    %% library keeps a memory.
                    {Force, Kept} when is_tuple(Force), not is_function(Name) ->
                        {{Name, boids_vec:scale(Force, Weight)}, Memory1#{Name => Kept}};
                    Force ->
                        {{Name, boids_vec:scale(Force, Weight)}, Memory1}
                end
            end,
            Memory0,
            Rules
        ),
    %% Most boids have no rule with a memory: the boid does not change.
    case Memory =:= Memory0 of
        true -> {Forces, Boid};
        false -> {Forces, Boid#{memory := Memory}}
    end.

-doc """
The force of all the rules of a boid, and the boid with the memory of
its rules (the point of `wander`). See the module for `Seen`, and for
how the forces of the rules become one force (`combine`).
""".
-spec force(boid(), [boids_space:neighbor()], seen()) -> {vec(), boid()}.
force(Boid0 = #{combine := Combine, max_force := MaxForce, pos := Pos}, Neighbors, Seen) ->
    {Forces, Boid} = forces(Boid0, Neighbors, Seen),
    Zero = boids_vec:zero(boids_vec:dim(Pos)),
    {combine(Combine, [Force || {_Name, Force} <- Forces], MaxForce, Zero), Boid}.

combine(sum, Forces, MaxForce, Zero) ->
    boids_vec:limit(lists:foldl(fun boids_vec:add/2, Zero, Forces), MaxForce);
combine(priority, [Force | Rest], Left, Acc) when Left > 0 ->
    Part = boids_vec:limit(Force, Left),
    combine(priority, Rest, Left - boids_vec:norm(Part), boids_vec:add(Acc, Part));
combine(priority, _Forces, _Left, Acc) ->
    Acc.

-doc """
The facts with a name that a boid uses: the keys of the facts of its
world that the boid needs in `Seen`. A boid with `grid => Name` uses
the grid `{grid, Name}`, and a boid with a rule `flow` with `field =>
{named, Name}` uses the field `{field, Name}`.
`boids_space:named/3` reads them, and `gen_boid` and `boids:plan/3` put
them in the keys `grids` and `fields` of `Seen`.
""".
-spec named(boid()) -> [{grid | field, term()}].
named(#{grid := none, rules := Rules}) -> fields(Rules);
named(#{grid := Name, rules := Rules}) -> [{grid, Name} | fields(Rules)].

fields(Rules) -> [{field, Name} || {_Rule, _Weight, #{field := {named, Name}}} <- Rules].

-doc """
Move a boid for `Dt` seconds with a force. The speed stays in the limits
of the boid. With `wrap` in `Seen`, the position stays in the box.

A boid with the option `grid` does not go into a blocked cell of
its grid (the key `grids` of `Seen`): it slides along the edge. A boid
does not go into a blocked obstacle that acts on it either (the key
`obstacles` of `Seen`). See "The places where a boid can walk". The
terrain of its cell, and of each obstacle that has the boid in its
circle, multiplies the force (the traction) and the limits of the
speed: see "The ground".
""".
-spec integrate(boid(), vec(), seen(), number()) -> boid().
integrate(Boid, _Force, _Seen, Dt) when Dt =< 0 ->
    Boid;
integrate(Boid = #{pos := Pos, vel := Vel, mass := Mass, min_speed := Min, max_speed := Max}, Force, Seen, Dt) ->
    case {grid(Boid, Seen), acting(Boid, Seen), maps:get(blockers, Seen, [])} of
        {none, [], []} ->
            Vel1 = speed(boids_vec:add(Vel, boids_vec:scale(Force, Dt / Mass)), Min, Max),
            Boid#{pos := place(Seen, boids_vec:add(Pos, boids_vec:scale(Vel1, Dt))), vel := Vel1};
        {Grid, Bodies, Blockers} ->
            Span = boids_body:span(Boid),
            %% The ground of the boid: its traction is the part of the
            %% force that moves the boid, and its speed changes the
            %% limits of the speed of the boid.
            {Speed, Traction} = ground(Grid, Bodies, Pos, Span),
            Push = boids_vec:scale(Force, Traction * Dt / Mass),
            Vel1 = speed(boids_vec:add(Vel, Push), Min * Speed, Max * Speed),
            %% The blocked bodies of the other boids are walls with a
            %% round edge too.
            Walls = {Grid, box(Seen), circles(Bodies, Span) ++ Blockers, Span},
            {Pos1, Vel2} = slide(Walls, Pos, boids_vec:scale(Vel1, Dt), Vel1, ?CONTACTS),
            Boid#{pos := place(Seen, Pos1), vel := Vel2}
    end.

%% The ground at a position: the terrain of the cell of a grid, and the
%% terrain of each obstacle that has the position in its circle. Only a
%% boid with its bottom on the ground has a ground.
ground(_Grid, _Bodies, _Pos, {Bottom, _Top}) when Bottom > 0 ->
    {1.0, 1.0};
ground(none, Bodies, Pos, _Span) ->
    boids_body:ground(Pos, Bodies);
ground(Grid, [], Pos, _Span) ->
    boids_grid:ground(Grid, Pos);
ground(Grid, Bodies, Pos, _Span) ->
    {Speed, Traction} = boids_grid:ground(Grid, Pos),
    {Faster, Grip} = boids_body:ground(Pos, Bodies),
    {Speed * Faster, Traction * Grip}.

%% The circles of the blocked obstacles that stop a boid with the
%% heights Span: the walls with a round edge. An obstacle stops the
%% boid only when the two have a height in common, and the boid does
%% not stand on the obstacle.
circles(Bodies, Span) ->
    [
        {Center, Radius}
     || #{pos := Center, radius := Radius, terrain := #{blocked := true, bottom := Bottom, top := Top}} <- Bodies,
        Radius > 0,
        boids_grid:bars({Bottom, Top}, Span)
    ].

%% The grid that limits a boid: the grid of Seen with the name of its
%% option grid, or none.
grid(#{grid := Name}, #{grids := Grids}) when Name =/= none -> maps:get(Name, Grids, none);
grid(_Boid, _Seen) -> none.

%% With wrap, the cells of a grid are at their positions in the box.
box(#{wrap := true, bounds := Bounds}) -> Bounds;
box(_Seen) -> none.

%% Move from From by Move between the walls of a boid: {Grid, Box,
%% Circles, Span}, with the grid of the boid (or none), the box of
%% wrap, the circles of the blocked obstacles, and the heights of the
%% boid. At a blocked cell or a blocked
%% obstacle, the boid slides along the edge: the movement and the
%% velocity lose their part into the edge, and the rest of the movement
%% continues from the contact. In a corner, the movement has nothing
%% left. After the last contact that a step permits, the boid stays at
%% that contact.
%%
%% A boid in a blocked cell or in a blocked obstacle (a door closed on
%% it, or it started there) goes to the nearest walkable place, and
%% makes its step from there. The walls of the grid come first: when a
%% wall is on the way out of an obstacle or of a body, the boid makes its
%% step in it.
slide(Walls, From, Move, Vel, Contacts) ->
    To = boids_vec:add(From, Move),
    case Contacts > 0 andalso contact(Walls, From, To) of
        none ->
            {To, Vel};
        {inside, Place} ->
            slide(Walls, Place, Move, Vel, Contacts - 1);
        {At, Normal} ->
            slide(Walls, At, without(boids_vec:sub(To, At), Normal), without(Vel, Normal), Contacts - 1);
        false ->
            {From, Vel}
    end.

%% The first contact of the line from From to To with a wall of a boid:
%% none, {At, Normal}, or {inside, Place} with the nearest walkable
%% place for a line that starts in a wall. A circle stops the line
%% only before its contact with a cell. A grid with no open cell is no
%% limit.
contact({none, _Box, Circles, _Span}, From, To) ->
    boids_body:hit(From, To, Circles);
contact({Grid, Box, Circles, Span}, From, To) ->
    case boids_grid:hit(Grid, From, To, Box, Span) of
        none ->
            outward(Grid, Box, Span, From, boids_body:hit(From, To, Circles));
        inside ->
            case boids_grid:nearest(Grid, From, Box, Span) of
                none -> boids_body:hit(From, To, Circles);
                Place -> {inside, Place}
            end;
        Edge = {At, _Normal} ->
            case outward(Grid, Box, Span, From, boids_body:hit(From, At, Circles)) of
                none -> Edge;
                Nearer -> Nearer
            end
    end.

%% A contact with a circle (boids_body:hit/3) that gives no place in a
%% wall. A boid in a circle has no contact when a wall is on the line to
%% the nearest place out of it. The place of a contact is a very short
%% distance out of the circle: when that is in a wall, the boid has its
%% contact where it is.
outward(_Grid, _Box, _Span, _From, none) ->
    none;
outward(Grid, Box, Span, From, Contact) ->
    {Place, Else} =
        case Contact of
            {inside, Out} -> {Out, none};
            {At, Normal} -> {At, {From, Normal}}
        end,
    case boids_grid:hit(Grid, From, Place, Box, Span) of
        none -> Contact;
        _Wall -> Else
    end.

%% A vector with no part into an edge (Normal has the length 1). A part
%% away from the edge stays.
without(Vec, Normal) ->
    boids_vec:sub(Vec, boids_vec:scale(Normal, max(0.0, boids_vec:dot(Vec, Normal)))).

speed(Vel, Min, Max) ->
    case boids_vec:norm(Vel) of
        Speed when Speed > Max -> boids_vec:scale(Vel, Max / Speed);
        Speed when Speed < Min, Speed > 0 -> boids_vec:scale(Vel, Min / Speed);
        _ -> Vel
    end.

place(#{wrap := true, bounds := {Min, Max}}, Pos) -> boids_vec:wrap(Pos, Min, Max);
place(_Seen, Pos) -> Pos.

-doc """
True when a boid can be at its position: in an open cell of its grid
(the key `grids` of `Seen`), and in no blocked obstacle that acts on it
(the key `obstacles` of `Seen`). A boid with no grid, in a world with no
blocked obstacle, can be at each position. `boids:populate/3` uses this
function.
""".
-spec walkable(boid(), seen()) -> boolean().
walkable(Boid = #{pos := Pos}, Seen) ->
    Span = boids_body:span(Boid),
    Open =
        case grid(Boid, Seen) of
            none -> true;
            Grid -> boids_grid:walkable(Grid, Pos, Span)
        end,
    Open andalso boids_body:hit(Pos, Pos, circles(acting(Boid, Seen), Span)) =:= none.

-doc """
One step of a boid: the force of its rules, then the movement for `Dt`
seconds. `Neighbors` is the result of `perceive/2`.
""".
-spec step(boid(), [boids_space:neighbor()], seen(), number()) -> boid().
step(Boid, _Neighbors, _Seen, Dt) when Dt =< 0 ->
    Boid;
step(Boid, Neighbors, Seen, Dt) ->
    {Force, Boid1} = force(Boid, Neighbors, Seen#{dt => Dt}),
    integrate(Boid1, Force, blocked(Seen, Boid, Neighbors), Dt).

%% Seen with the circles of the blocked bodies (the key blockers).
%% gen_boid gives them, from all the boids near the boid. If not, they
%% come from the neighbors, when the step has bodies.
blocked(Seen = #{blockers := _}, _Boid, _Neighbors) ->
    Seen;
blocked(Seen, Boid, Neighbors) ->
    case sized(Seen, Boid, Neighbors) of
        true -> Seen#{blockers => blockers(Boid, Neighbors)};
        false -> Seen
    end.

%% --- The rules: the forces -------------------------------------------

%% The force of one rule, or {Force, Kept} for a rule that keeps a
%% memory: the boid has it for the name of the rule at the next step.
apply_rule(separation, Opts, B = #{perception := Perception}, Ns, Seen, _Memory, _Name) ->
    case sized(Seen, B, Ns) of
        false ->
            boids_steer:separation(B, select(Ns, B, Opts, Perception / 2, all));
        true ->
            %% With bodies, the radius of the rule is for the distance
            %% between the edges of the two bodies.
            Radius = maps:get(radius, Opts, Perception / 2),
            Others = select(Ns, B, Opts#{radius => infinity}, infinity, all),
            boids_steer:separation(B, Others, boids_body:radius(B), Radius)
    end;
apply_rule(alignment, Opts, B, Ns, _Seen, _Memory, _Name) ->
    boids_steer:alignment(B, select(Ns, B, Opts, infinity, same));
apply_rule(cohesion, Opts, B, Ns, _Seen, _Memory, _Name) ->
    boids_steer:cohesion(B, select(Ns, B, Opts, infinity, same));
apply_rule(seek, Opts, B, Ns, Seen, _Memory, _Name) ->
    to_target(Opts, B, Ns, Seen, fun(Pos, _Vel) -> boids_steer:seek(B, Pos) end);
apply_rule(flee, Opts, B, Ns, Seen, _Memory, _Name) ->
    to_target(Opts, B, Ns, Seen, fun(Pos, _Vel) -> boids_steer:flee(B, Pos) end);
apply_rule(arrive, Opts, B = #{perception := Perception}, Ns, Seen, _Memory, _Name) ->
    Slow = maps:get(slow_radius, Opts, Perception),
    to_target(Opts, B, Ns, Seen, fun(Pos, _Vel) -> boids_steer:arrive(B, Pos, Slow) end);
apply_rule(pursue, Opts, B, Ns, Seen, _Memory, _Name) ->
    Time = maps:get(max_time, Opts, infinity),
    to_target(Opts, B, Ns, Seen, fun(Pos, Vel) -> boids_steer:pursue(B, Pos, Vel, Time) end);
apply_rule(evade, Opts, B, Ns, Seen, _Memory, _Name) ->
    Time = maps:get(max_time, Opts, infinity),
    to_target(Opts, B, Ns, Seen, fun(Pos, Vel) -> boids_steer:evade(B, Pos, Vel, Time) end);
apply_rule(wander, Opts, B = #{pos := Pos}, _Ns, Seen, Memory, Name) ->
    Dim = boids_vec:dim(Pos),
    Point0 =
        case Memory of
            #{Name := Known} -> Known;
            _ -> boids_vec:random_unit(Dim)
        end,
    %% The square root makes the change in a second the same for each
    %% length of step.
    Step = maps:get(jitter, Opts, 2.0) * math:sqrt(maps:get(dt, Seen, 0.0)),
    Point = wander_point(Point0, boids_vec:scale(boids_vec:random_unit(Dim), Step)),
    {boids_steer:wander(B, Point, maps:get(distance, Opts, 2.0), maps:get(radius, Opts, 1.0)), Point};
apply_rule(avoid, Opts, B = #{pos := Pos, vel := Vel, perception := Perception}, _Ns, Seen, _Memory, _Name) ->
    %% A boid does not see an obstacle with a center of another size,
    %% and not an obstacle of another land. It goes below an obstacle
    %% that is above it, and over one that is below it.
    Span = boids_body:span(B),
    Obstacles = [
        O#{pos := seen_at(Seen, Pos, At)}
     || O = #{pos := At} <- maps:get(obstacles, Seen, []), tuple_size(At) =:= tuple_size(Pos), acts(O, B, Span)
    ],
    Ahead = boids_vec:norm(Vel) * maps:get(lookahead, Opts, 1.0),
    boids_steer:avoid(B, Obstacles, Ahead, maps:get(clearance, Opts, Perception / 10));
apply_rule(contain, Opts, B = #{pos := Pos, perception := Perception}, _Ns, Seen, _Memory, _Name) ->
    case maps:get(bounds, Opts, maps:get(bounds, Seen, undefined)) of
        undefined -> boids_vec:zero(boids_vec:dim(Pos));
        Bounds -> boids_steer:contain(B, Bounds, maps:get(margin, Opts, Perception))
    end;
apply_rule(follow, Opts = #{path := Path}, B = #{perception := Perception}, _Ns, _Seen, _Memory, _Name) ->
    Ahead = maps:get(ahead, Opts, Perception),
    Predict = maps:get(predict, Opts, 0.5),
    boids_steer:follow(B, Path, Ahead, Predict, maps:get(loop, Opts, false));
apply_rule(cruise, Opts, B = #{max_speed := Max}, _Ns, _Seen, _Memory, _Name) ->
    boids_steer:cruise(B, maps:get(speed, Opts, Max));
apply_rule(leader, Opts, B = #{perception := Perception}, Ns, Seen, _Memory, _Name) ->
    Distance = maps:get(distance, Opts, Perception / 2),
    Slow = maps:get(slow_radius, Opts, Perception),
    to_target(Opts, B, Ns, Seen, fun(Pos, Vel) -> boids_steer:leader(B, Pos, Vel, Distance, Slow) end);
apply_rule(dodge, Opts, B = #{perception := Perception}, Ns, Seen, _Memory, _Name) ->
    Near = select(Ns, B, maps:remove(radius, Opts), infinity, all),
    Radius = maps:get(radius, Opts, Perception / 4),
    Horizon = maps:get(horizon, Opts, 2.0),
    Brake = maps:get(brake, Opts, true),
    case sized(Seen, B, Ns) of
        false -> boids_steer:dodge(B, Near, Radius, Horizon, Brake);
        true -> boids_steer:dodge(B, Near, Radius, Horizon, Brake, boids_body:radius(B))
    end;
apply_rule(flow, Opts = #{field := Field}, B = #{pos := Pos, vel := Vel}, _Ns, Seen, _Memory, _Name) ->
    Ahead = boids_vec:add(Pos, boids_vec:scale(Vel, maps:get(predict, Opts, 0.5))),
    Direction =
        case Field of
            {named, Name} -> down(Name, Seen, Pos, Ahead);
            _ when is_function(Field) -> Field(Ahead);
            _ -> Field
        end,
    boids_steer:flow(B, Direction);
apply_rule(walls, Opts, B = #{pos := Pos, perception := Perception}, _Ns, Seen, _Memory, _Name) ->
    Margin = maps:get(margin, Opts, Perception / 2),
    case grid(B, Seen) of
        none -> boids_vec:zero(boids_vec:dim(Pos));
        Grid -> boids_steer:walls(B, boids_grid:walls(Grid, place(Seen, Pos), Margin, box(Seen), boids_body:span(B)), Margin)
    end;
apply_rule(Fun, _Opts, B, Ns, Seen, _Memory, _Name) ->
    Fun(B, Ns, Seen).

%% The direction of a field of the world (the key fields of Seen) at
%% the place ahead of a boid. When that place has no way (a blocked
%% cell, a place out of the grid) or is a goal, the direction at the
%% position of the boid: so a boid near a wall or near its goal
%% continues on its way. A boid that is in a blocked cell gets the
%% direction out of it there. A name with no field gives no force.
down(Name, #{fields := Fields}, Pos, Ahead) when is_map_key(Name, Fields) ->
    Field = map_get(Name, Fields),
    case boids_field:has_way(Field, Ahead) andalso boids_field:direction(Field, Ahead) of
        {X, Y} when X /= 0; Y /= 0 -> {X, Y};
        _ -> boids_field:direction(Field, Pos)
    end;
down(_Name, _Seen, _Pos, _Ahead) ->
    {0.0, 0.0}.

%% Move the point of wander a step on its circle. A step that moves the
%% point to the center changes nothing.
wander_point(Point, Step) ->
    Moved = boids_vec:normalize(boids_vec:add(Point, Step)),
    case boids_vec:norm2(Step) == 0 orelse boids_vec:norm2(Moved) == 0 of
        true -> Point;
        false -> Moved
    end.

%% True when the bodies are a part of this step: the key bodies of
%% Seen (gen_boid gives it), or the test of bodies/2.
sized(#{bodies := Bodies}, _Boid, _Neighbors) -> Bodies;
sized(_Seen, Boid, Neighbors) -> bodies(Boid, Neighbors).

%% The neighbors of a rule: in its radius, and of its groups. With
%% oncoming => false, not the neighbors that come from the front.
select(Ns, B = #{group := Own}, Opts, Radius0, Groups0) ->
    Near =
        case {maps:get(radius, Opts, Radius0), maps:get(groups, Opts, Groups0)} of
            {infinity, all} ->
                Ns;
            {infinity, same} ->
                [N || N = #{group := Group} <- Ns, Group =:= Own];
            {Radius, all} ->
                [N || N = #{dist := Dist} <- Ns, Dist =< Radius];
            {Radius, Groups} ->
                [N || N = #{dist := Dist, group := Group} <- Ns, Dist =< Radius, in_groups(Group, Groups, Own)]
        end,
    case Opts of
        #{oncoming := false} -> not_oncoming(Near, maps:get(vel, B));
        _ -> Near
    end.

%% The neighbors that do not come from the front of a boid with the
%% velocity Vel. A neighbor comes from the front when the dot product of
%% its velocity and Vel is less than 0: the two go in opposite
%% directions, also a neighbor that is behind the boid and goes away. A
%% product of 0 is not from the front: a boid or a neighbor that stands,
%% and a neighbor that goes across.
not_oncoming(Ns, Vel) ->
    [N || N = #{vel := Other} <- Ns, boids_vec:dot(Vel, Other) >= 0].

in_groups(Group, same, Own) -> Group =:= Own;
in_groups(Group, Groups, _Own) -> lists:member(Group, Groups).

%% The force of a rule with a target. No target, or a target out of the
%% radius of the rule, gives no force.
to_target(Opts = #{target := Target}, B = #{pos := Pos}, Ns, Seen, Force) ->
    Radius = maps:get(radius, Opts, infinity),
    case target(Target, B, Ns, Seen) of
        {At, Vel} ->
            case boids_vec:dist(Pos, At) =< Radius of
                true -> Force(At, Vel);
                false -> boids_vec:zero(boids_vec:dim(Pos))
            end;
        none ->
            boids_vec:zero(boids_vec:dim(Pos))
    end.

target({boid, Id}, #{id := Id}, _Ns, _Seen) ->
    none;
target({boid, Id}, #{pos := Pos}, Ns, Seen) ->
    case [N || N = #{id := Other} <- Ns, Other =:= Id] of
        [#{pos := At, vel := Vel} | _] ->
            {At, Vel};
        [] ->
            Lookup = maps:get(lookup, Seen, fun(_) -> error end),
            case Lookup(Id) of
                {ok, #{pos := At, vel := Vel}} -> {seen_at(Seen, Pos, At), Vel};
                error -> none
            end
    end;
target({related, Label}, B = #{id := Id}, Ns, Seen) ->
    Related = maps:get(related, Seen, fun(_, _) -> [] end),
    case Related(Id, Label) of
        [To | _] -> target({boid, To}, B, Ns, Seen);
        [] -> none
    end;
target({group, Group}, _B, Ns, _Seen) ->
    case [N || N = #{group := Other} <- Ns, Other =:= Group] of
        [#{pos := At, vel := Vel} | _] -> {At, Vel};
        [] -> none
    end;
target(Point, #{pos := Pos}, _Ns, Seen) ->
    {seen_at(Seen, Pos, Point), boids_vec:zero(boids_vec:dim(Pos))}.

%% With wrap, a boid sees a point at the nearest of its positions.
seen_at(#{wrap := true, bounds := {Min, Max}}, From, To) ->
    boids_vec:add(From, boids_vec:shortest(boids_vec:sub(To, From), Min, Max));
seen_at(_Seen, _From, To) ->
    To.
