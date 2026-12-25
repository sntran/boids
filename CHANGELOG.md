# Changelog

## 0.1.0

The first version. It needs Erlang/OTP 29, and has no dependency.

### A world and its boids

- A world, where boids are: a supervisor, a process that owns the tables
  of the world, and one process for each boid (`boids:start_world/1`,
  `boids:child_spec/1`, `boids:add/2`, `boids:populate/3`).
- Boids in two or three dimensions, with groups, an angle that a boid
  sees, and a maximum number of neighbors. A world can have a box, sides
  that continue at the opposite sides (`wrap`), obstacles, and a scale of
  the time.
- The behavior `gen_boid`: a boid is a process that senses, decides and
  acts on its own clock. A module of yours adds to each of these with a
  callback, answers messages, and has its own state. A boid can be a
  child of a supervisor of yours.
- The rules of a boid: `separation`, `alignment`, `cohesion`, `seek`,
  `flee`, `arrive`, `pursue`, `evade`, `wander`, `avoid`, `contain`,
  `follow`, `cruise`, `leader`, `dodge`, `flow`, `walls`, and a function
  of yours. A boid can have a rule two times, with a name for each one,
  and rules can change while it moves (`boids:add_rule/3`,
  `boids:delete_rule/3`, `boids:which_rules/2`).
- `boids_boid:options/2` checks the options of a boid that does not
  exist, for example from a file.
- A process with another behavior as a boid (`boids:join/2`,
  `boids:advance/3`).
- A boid that stops with an error goes from its world, and the other
  boids continue.

### The time

- Each boid moves on its own clock, or a program moves all the boids from
  one state of the world (`tick => manual`, `boids:step/2`), for tests,
  for games with one clock and for simulations.
- Two runs with `tick => manual` and a seed for each boid give the same
  result.

### The walls, the terrains and the bodies

- A grid of cells (`boids_grid`), with squares or with hexagons, from a
  list, from rows of text or from a function. A boid with the option
  `grid` can be only in the open cells of that grid: it slides along a
  wall, and does not see through it. A door is a change of some cells
  (`boids:set_terrain/4`).
- A terrain for each cell: it can stop a boid, hide or dim what is behind
  it, make a boid slow, or make it slide, and it has a cost for the ways.
- An obstacle with a terrain (`boids:set_obstacle/5`): a rock, a cloud of
  smoke or a puddle, with a round edge, that can move.
- The body of a boid (the option `body`): a radius for the rules and the
  distances between boids, an opacity that hides the boids behind it, and
  `blocked`, with which the boids of a crowd do not overlap.
- The heights of the terrains and of the bodies: a person goes below a
  bridge and sees over a low wall, and a bird flies over it.

### The ways to a goal

- A field of directions (`boids_field`): the shortest ways from all the
  cells of a grid to one goal or more, at each angle, on squares and on
  hexagons. The option `margin` keeps the ways away from the walls, and
  `limit` makes a small field on a large map.
- A field with a name is a fact of the world (`boids:set_field/3`), and
  one field leads all the boids with the rule `flow`.
- A field for a goal that moves (`boids_trail`), for example a player. It
  is calculated again only when the goal is in another cell, or when the
  grid changed.
- Two streams of boids that pass each other in a narrow way: the options
  `oncoming` of the rules of a flock, and `brake` of the rule `dodge`.

### The relations and the flocks

- Relations between the boids, as a graph with labels (`boids:relate/4`,
  `boids:relations/1`, `boids:related/3`, `boids:related_to/3`), and
  rules that use them (the target `{related, Label}`).
- The flocks of a world: the groups of boids that see each other
  (`boids:flocks/2`, `boids:graph/2`).

### A world on several nodes, and in a file

- A world with a name is one world on the connected nodes that start it.
  A boid moves from node to node with its state, and the obstacles, the
  grids and the fields are on all the nodes, also after a split of the
  network (`boids:nodes/1`, the option `tile`).
- A world can be saved and loaded (`boids:export/1`, `boids:import/2`),
  with the state of each boid, the relations, the obstacles, the grids
  and the fields. The optional callback `handle_load/2` changes the state
  of a save of an older version of your module.

### The documentation

- The pages of `docs/`, with the measurements and the limits of the
  library, and a tutorial that builds a complete game, Penguin Trek.
- Specifications of the flows in TLA+, which the tests check against the
  code.
- Games, a playground and notebooks on
  [the site of the examples](https://boids.mkfifo.workers.dev/examples).
