-module(boids_trail).
-moduledoc """
The ways to a goal that moves: a player, a fire, the last sheep of a
flock.

A field of directions (`boids_field`) has goals that do not move: for a
goal that moves, a world needs a new field each time that the goal comes
to another cell. A trail does that. Your code gives it the places of the
goals as often as it likes, and the trail makes a new field only when
that is necessary: when a goal is in another cell, or when the grid of
the world changed.

```erlang
Land = boids_grid:from_rows([
    ".........",
    "....#....",
    "....#....",
    "....#...."
], #{}),
{ok, World} = boids:start_world(#{bounds => {{0, 0}, {9, 4}}, defaults => #{grid => land}}),
ok = boids:set_grid(World, land, Land),
%% The dogs follow the field to_cat. No field has that name yet.
{ok, _Dog} = boids:add(World, #{
    pos => {1.5, 3.5},
    rules => [{flow, 1.0, #{field => {named, to_cat}}}]
}),
Trail0 = boids_trail:new(World, to_cat, #{grid => land, limit => 40}),
%% At each tick of your game: where the cat is now.
Trail1 = boids_trail:lead(Trail0, [{7.5, 3.5}]),
%% The same cell: no new field.
Trail1 = boids_trail:lead(Trail1, [{7.9, 3.1}]),
Trail2 = boids_trail:lead(Trail1, [{7.5, 2.5}]),
{ok, Field} = boids:field(World, to_cat),
[{7, 2}] = boids_field:goals(Field),
%% The cat is gone: the world has no such field, and the dogs stop.
_Trail3 = boids_trail:lead(Trail2, []),
error = boids:field(World, to_cat).
```

A trail is a value, not a process: keep the last one in the state of
your process. That process makes the fields, so a large field takes its
time, and not that of the world. With the option `limit`, a field takes
some milliseconds on each grid (`boids_field`, "The limit"). Use one
process for each name.

- **In the cell of the goal, a field gives no direction.** For the last
  meters, give the boids another rule too: `pursue`, `seek` or `arrive`.
- **A goal in a wall** counts as the walkable place nearest to it
  (`boids_grid:nearest/2`), and so does a goal outside the grid.
- **A world with no grid of that name** has no field of the trail. The
  trail makes the field at the first call after the grid comes.
""".

-export([new/3, lead/2]).

-export_type([trail/0]).

-record(trail, {
    world :: boids:world(),
    name :: term(),
    %% The name of the grid, and the options of the field.
    grid :: term(),
    opts :: map(),
    %% The goals and the grid of the last field. With no field, there are
    %% no goals.
    cells = [] :: [boids_grid:cell()],
    last = none :: boids_grid:grid() | none
}).

-opaque trail() :: #trail{}.

-doc """
A trail for the field with the name `Name` of a world. It has no goal
yet, and it does not change the world. The options (a map, or a list of
`{Key, Value}`):

| Option | Default | Description |
|---|---|---|
| `grid` | (necessary) | The name of the grid of the world with the walls (`boids:set_grid/3`). |
| `exact`, `margin`, `limit` | | The options of the field: see `boids_field:new/3`. |

A bad option gives the error `{bad_option, {Key, Value}}`.
""".
-spec new(boids:world(), term(), map() | [{atom(), term()}]) -> trail().
new(World, Name, Opts0) ->
    Opts = boids_boid:to_map(Opts0),
    is_map_key(grid, Opts) orelse error({bad_option, {grid, undefined}}),
    {Grid, Rest} = maps:take(grid, Opts),
    _ = boids_field:options(Rest),
    #trail{world = World, name = Name, grid = Grid, opts = Rest}.

-doc """
Tell a trail where its goals are now: a list of positions. The world
gets a new field when a goal is in another cell than in the last call,
or when the grid changed. With no change, the call takes some
microseconds. An empty list removes the field.

The result is the trail for the next call. In a world on several nodes,
a node that gives no answer in time gets the field later, as with
`boids:set_field/3`.
""".
-spec lead(trail(), [boids_vec:vec()]) -> trail().
lead(Trail = #trail{world = World, grid = Name, cells = Cells0, last = Last}, Goals) ->
    {Grid, Cells} =
        case boids:grid(World, Name) of
            {ok, Found} -> {Found, cells(Found, Goals)};
            error -> {none, []}
        end,
    case Cells of
        Cells0 when Grid =:= Last; Cells =:= [] -> Trail;
        _ -> lay(Trail#trail{cells = Cells, last = Grid})
    end.

cells(Grid, Goals) ->
    Places = [boids_grid:nearest(Grid, Goal) || Goal <- Goals],
    lists:usort([boids_grid:cell(Grid, Place) || Place <- Places, Place =/= none]).

lay(Trail = #trail{world = World, name = Name, cells = []}) ->
    _ = boids:remove_field(World, Name),
    Trail;
lay(Trail = #trail{world = World, name = Name, opts = Opts, cells = Cells, last = Grid}) ->
    _ = boids:set_field(World, Name, boids_field:new(Grid, Cells, Opts)),
    Trail.
