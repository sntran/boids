# boids

Flocks of boids for Erlang and Elixir, with one process for each boid:
an agent that senses its neighbors, decides and acts, on its own clock.

A boid is an object that moves by simple rules, and sees only the boids
near it. Many boids together move as a flock of birds, a school of fish
or a crowd of people. Craig Reynolds described the model in 1987, and
the steering rules in 1999.

- **A boid is alone.** It moves on its own clock. It reads its
  neighbors, calculates its force, moves, and writes its position. It
  sends no message to do this.
- **A boid is yours.** A module of yours with the behavior `gen_boid`
  tells what a boid perceives, what it decides and what it does at each
  step. It answers messages, and it has its own state. A person, a
  vehicle or an animal of your program is such a module.
- **A boid has relations.** A boid follows a leader, or fears an enemy.
  The world keeps the relations as a graph.
- **A boid that stops with an error goes from its world.** The other
  boids continue.
- **No dependency.** The library is Erlang code. It uses only `kernel`
  and `stdlib`, from Erlang/OTP 29.

## The rules

| Rule | The boid... |
|---|---|
| `separation` | moves away from the near neighbors |
| `alignment` | moves in the direction of the neighbors |
| `cohesion` | moves to the center of the neighbors |
| `seek`, `flee` | moves to a target, or away from it |
| `arrive` | moves to a target, and stops there |
| `pursue`, `evade` | moves to where a target will be, or away from there |
| `wander` | moves in a direction that changes slowly |
| `avoid` | moves around the obstacles |
| `contain` | stays in a box |
| `follow` | moves along a path |
| `cruise` | keeps a speed |
| `leader` | stays behind a leader, and moves out of its way |
| `dodge` | moves away from a neighbor that will come too near |
| `flow` | moves in the direction of a field: to a goal around the walls (`boids_field`), also to a goal that moves (`boids_trail`) |
| `walls` | moves away from the walls of its grid |
| a function of yours | gets the force that the function gives |

## Install

With Mix:

```elixir
def deps do
  [{:boids, "~> 0.1"}]
end
```

With rebar3:

```erlang
{deps, [{boids, "~> 0.1"}]}.
```

## A first flock

In Erlang:

```erlang
1> {ok, World} = boids:start_world(#{bounds => {{0, 0}, {100, 100}}, wrap => true}).
2> {ok, Ids} = boids:populate(World, 200, #{}).
3> boids:snapshot(World).
[#{id => #Ref<0.1.2.3>, pos => {61.2, 8.9}, vel => {-3.1, 7.4},
   group => default, data => undefined, pid => <0.153.0>} | _]
```

In Elixir, the module is `:boids`, and the options can be a keyword
list:

```elixir
{:ok, world} = :boids.start_world(bounds: {{0, 0}, {100, 100}}, wrap: true)
{:ok, ids} = :boids.populate(world, 200, max_speed: 12.0)
:boids.snapshot(world)
```

The 200 boids now move in real time: each is a process that makes a step
each 50 ms. `snapshot/1` reads their positions, for example to draw
them. It gives the boids in the order in which they came to the world:
two runs that add the same boids give them in the same order.

The id of a boid is the option `id`, or a new reference. It is not the
process of the boid, because that process changes when the boid moves
to another node (see [A world on several nodes](docs/nodes.md)).
`boids:whereis/2` gives the process of an id.

## A boid with a behavior

At each step, a boid senses (it finds its neighbors), decides (it
calculates the force of its rules) and acts (it moves). A module with
the behavior `gen_boid` adds to each of these with a callback, and
answers messages:

```erlang
-module(hawk).
-behavior(gen_boid).
-export([init/1, handle_sense/2, handle_decide/2, handle_act/1, handle_call/3]).

%% The boid starts: its options. The key state is for this module.
init(Pos) ->
    {ok, #{pos => Pos, group => hawks, perception => 25, rules => [{wander, 1.0}], state => #{energy => 10.0}}}.

%% After the library found the neighbors: add what this boid perceives.
handle_sense(Seen = #{neighbors := Neighbors}, Boid) ->
    {ok, Seen#{prey => [N || N = #{group := birds} <- Neighbors]}, Boid}.

%% Before the forces: the rules for this step.
handle_decide(#{prey := [_ | _]}, Boid = #{state := #{energy := Energy}}) when Energy > 2 ->
    {ok, boids_boid:update(Boid, #{rules => [{pursue, 1.0, #{target => {group, birds}}}]})};
handle_decide(_Seen, Boid) ->
    {ok, boids_boid:update(Boid, #{rules => [{wander, 1.0}]})}.

%% After the movement: the effects.
handle_act(Boid = #{vel := Vel, state := State = #{energy := Energy}}) ->
    {ok, Boid#{state := State#{energy := Energy - 0.01 * boids_vec:norm(Vel)}}}.

handle_call(energy, _From, Boid = #{state := #{energy := Energy}}) ->
    {reply, Energy, Boid}.
```

`gen_boid:start(World, hawk, {50, 50})` starts the hawk. The same module
in Elixir, and all the callbacks: [A boid](docs/boid.md).

## The documentation

- [Tutorial: Penguin Trek](docs/tutorial.md): build a complete game with boids, one part at a time: first in the playground, then in a project of your own.
- [A boid](docs/boid.md): a module with the behavior `gen_boid`, the rules of a boid and their order, a rule of your own, a process with another behavior as a boid, and a boid that stops.
- [A world of boids](docs/world.md): the box and the obstacles, the time, the relations, the flocks, the save and the load of a world.
- [The walls of a world](docs/walls.md): a grid where a boid can walk, the doors, the sight that the walls stop, the terrains (water, glass, mud, ice), and a grid of hexagons.
- [The fields of directions](docs/fields.md): the ways to a goal around the walls, how the library makes them, and their measurements.
- [Two streams of boids](docs/streams.md): the rules that let two streams pass each other, in a narrow way and in open land.
- [A world on several nodes](docs/nodes.md): the tiles of the nodes, the move of a boid, and the faults of the network.
- [The speed and the limits](docs/speed.md): how many boids a computer moves, and what the library cannot do.
- [How it works, and the specifications](docs/specs.md): the tables of a world, and the flows that TLA+ checks.
- [Development](docs/development.md): the tests and CI.

## Examples

The folder [`examples`](https://github.com/sntran/boids/tree/main/examples)
has games made with the library, where each thing that moves is a boid:
play them on [the site of the examples](https://boids.mkfifo.workers.dev/examples).
`mix run examples/terminal.exs` draws a flock and a hawk in a terminal.

## License

Apache License 2.0. See [`LICENSE`](LICENSE).
