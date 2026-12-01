# One world of boids on two nodes in workerd

This folder is a test. It is not a part of the library, and not a part
of the site of the examples. It answers two questions:

1. Can two VMs of BEAM.com on Workers connect as two Erlang nodes?
2. Can one world of boids (see [`docs/nodes.md`](../docs/nodes.md)) run
   on these two nodes?

The test runs only in `workerd` on a computer (`wrangler dev`). Do not
deploy it.

## The parts

- `lib/`: a small app (`nodes_test`) with the library `boids`. An HTTP
  server on `gen_tcp` (`NodesTest.Http`) gives the commands of the test
  (`NodesTest.Probe`). A process on each node (`NodesTest.Echo`)
  answers the messages of the other node. A process on each node
  (`NodesTest.Viewer`) makes the moments of a page, as the socket of the
  site does: at each tick, `boids:snapshot/1` of all the world, then
  JSON.
- `worker.js`: the class `Node`, a subclass of `Beam` of the npm
  package `beam.com` (0.1.0-rc.8, the version of the site). Each object
  of the class is one VM and one node: the object `n1` is the node
  `n1@10.0.0.1`, the object `n2` is the node `n2@10.0.0.2`. The node `n2`
  connects to `n1` (`DIST_CONNECT`), and each node listens
  (`DIST_LISTEN`). A request to `/n1/PATH` goes to the HTTP server of
  the node `n1`.
- `net.js`: the module `node:net` for the runtime (the `alias` of the
  configuration of Wrangler). The runtime uses `net.connect()` for each
  outgoing TCP connection of the VM. A Worker cannot open a TCP
  connection to another Worker. Thus `net.js` connects to the address
  `10.0.0.K` with a WebSocket to `/.tcp/4370` of the object of the node
  `nK`. The runtime of that object gives the WebSocket to the listener
  of the distribution, as for a native node that connects to a Worker.
- `nodes.js`: the way to the object of each node, in this Worker or in
  another Worker.
- `wrangler.jsonc`: one Worker with the two objects. The two objects are
  in one isolate, so the two VMs share one thread.
- `wrangler.n1.jsonc` and `wrangler.n2.jsonc`: one Worker for each node,
  with a service binding to the other Worker. Each VM has its own
  isolate and its own thread (each `wrangler dev` starts its own
  `workerd`).

## Run the test

At the root of the repository (`npm install` gives `wrangler` and
`beam.com`):

```sh
npx beam.com nodes_test -o nodes_test/app.com --target wasm32
cd nodes_test

# One Worker with the two nodes:
npx wrangler dev --port 8811

# Or one Worker for each node, each with its own wrangler dev:
npx wrangler dev -c wrangler.n1.jsonc --port 8812 --persist-to .wrangler/state-n1
npx wrangler dev -c wrangler.n2.jsonc --port 8813 --persist-to .wrangler/state-n2
```

Then, with the port of the Worker of `n1`:

```sh
curl localhost:8811/n1/info            # starts the VM of n1
curl localhost:8811/n2/info            # starts the VM of n2, which connects to n1
curl 'localhost:8811/n1/ping?to=n2@10.0.0.2'
curl 'localhost:8811/n1/rpc?to=n2@10.0.0.2&n=200'
curl 'localhost:8811/n1/msg?to=n2@10.0.0.2&n=200'
curl 'localhost:8811/n1/bench?n=80&steps=20'
curl 'localhost:8811/n1/world/start?n=400&tick=100&tile=16'
curl 'localhost:8811/n1/world/stats'
curl 'localhost:8811/n1/frame'
curl 'localhost:8811/n1/world/stop'
```

`NodesTest.Probe` tells each command and its parameters.

## The configuration that the test needs

- `DIST_NAME` in `vars` makes the runtime start the VM with
  `-proto_dist wasm_tcp`. The class `Node` gives each VM its own name in
  the environment of the VM (`makeVm`), because a var of the Worker is
  the same for all the objects.
- `BEAM_SNAPSHOT=off`. With a snapshot at the boot point, the second VM
  restores the snapshot of the first VM, and that snapshot has the
  distribution of the first VM: the node `n2` had the name `n1@10.0.0.1`.
- The WebSocket of `fetch()` gives a binary message as a `Blob` by
  default. `net.js` sets `binaryType` to `arraybuffer`.
- An alarm each 30 s (the class `Node`). `workerd` and Cloudflare evict
  an object 70 to 140 s after its last request, and the WebSocket that
  an object opens is not a request.

## The results

Measured in `workerd` of `wrangler dev` 4.142.0 on one computer
(x86_64, December 2026), with beam.com 0.1.0-rc.8. The clock of the VM
in `workerd` has steps of 1 ms: a time is the mean of many
measurements (500 messages, or 20 steps). These numbers are not from
Cloudflare.

**What works.** With the configuration above, the two VMs connect as
two Erlang nodes: `net_adm:ping/1` gives `pong`, `erpc:call/4` gives the
answer of the other node, and a message to a registered process of the
other node comes back. One world (`boids:start_world/1` with the same
name and options on the two nodes) has the boids of the two nodes, and
the boids move from node to node. With no alarm, `workerd` evicted the
object of `n2` 130 s after its last request (its only traffic was the
WebSocket that it opened), and the world lost the 43 boids of `n2`.
With the alarm, the two nodes stayed connected for 250 s and more.

**A message between the nodes** (the mean of a round trip):

| | `erpc:call/4` | A message and its answer |
|---|---|---|
| Two native nodes (TCP, for a comparison) | 0.06 ms | 0.06 ms |
| One Worker, two objects | 0.51 to 0.56 ms | 0.27 to 0.30 ms |
| Two Workers (a service binding of `wrangler dev`) | 1.2 ms | 1.0 ms |

**One step of all the boids** (`boids:step/2` with `tick => manual`,
`tile => 8`, a box of 640 x 320; the mean of 20 steps). "One node" is
the same world on one node only:

| Boids | Native, one node | Native, two nodes | One Worker, one node | One Worker, two nodes | Two Workers, two nodes |
|---|---|---|---|---|---|
| 80 | 0.6 to 1.0 ms | 1.8 to 2.2 ms | 2.2 ms | 22.6 ms | 23.6 ms |
| 200 | | | 5.3 ms | 49.5 ms | 50.8 ms |
| 400 | | | 11.6 ms | 69.8 ms | 79.7 ms |
| 200, `tile => 16` | | | 5.8 ms | 36.7 ms | 43.2 ms |

**The world with the clock** (`tick => 100`, as the site on Workers).
Each node makes 10 moments in a second when it can: a moment is
`boids:snapshot/1` of all the world and its JSON. "CPU" is the processor
time of the `workerd` processes that run the Workers (100 % is one
core). "Make" is the time to make one moment. "Moves" are the boids that
went to the other node in a second (a move starts a new process):

| Boids | Tile | One node: CPU, moments, make | One Worker, two nodes: CPU, moments, make, moves | Two Workers: CPU, moments, make, moves |
|---|---|---|---|---|
| 80 | 8 | 7 %, 10, 0.3 ms | 38 %, 10, 3 to 4 ms, 116 | 59 %, 10, 3 ms, 118 |
| 200 | 8 | 12 %, 10, 0.8 ms | 69 %, 10, 4 to 5 ms, 266 | 99 %, 10, 6 to 8 ms, 260 |
| 400 | 8 | 21 %, 10, 2 ms | 100 %, 10, 46 to 53 ms, 510 | 133 %, 9 to 10, 78 to 80 ms, 508 |
| 800 | 8 | 38 %, 10, 4 ms | 101 %, 4, 250 to 264 ms, 820 | 156 %, 2, 611 to 659 ms, 718 |
| 200 | 16 | 13 %, 10, 1 ms | 61 %, 9 to 10, 9 ms, 152 | 91 %, 10, 5 to 7 ms, 150 |
| 400 | 16 | 20 %, 10, 1.4 ms | 94 %, 10, 22 to 24 ms, 280 | 122 %, 10, 25 to 34 ms, 282 |
| 800 | 16 | 39 %, 10, 4 ms | 101 %, 9, 105 to 110 ms, 520 | 157 %, 5 to 6, 190 to 219 ms, 482 |
| 400 | 32 | | 80 %, 10, 13 to 15 ms, 158 | 107 %, 10, 8 to 13 ms, 164 |
| 800 | 32 | | 100 %, 10, 71 ms, 270 | 145 %, 9, 89 to 92 ms, 302 |

- The distribution sent about 600 messages (150 KB) in a second in each
  direction for 80 boids with `tile => 8`, and up to 3,200 messages
  (800 KB) in a second for 800 boids.
- A boid near a border often goes back and forth across it: with
  `tile => 8`, a boid moved 1.4 times in a second (also natively); with
  `tile => 32`, 0.4 times.
- The VM of a node used 35 MB at the start, and 50 to 65 MB with 400 to
  800 boids.
- The scheduler of a VM (`scheduler:utilization/1`) was busy for 5 % to
  40 % of the time. Most of the CPU is in the host: the events between
  the VM and JavaScript, and the WebSocket.

**The result.** One world on two VMs works, but in `workerd` it costs 4
to 7 times the CPU of the same world on one VM. One VM ran 800 boids
with 10 moments in a second at 38 % of one core; two VMs could not run
800 boids at 10 moments in a second. The two VMs of one Worker share one
thread. Two Workers give each VM its own thread, but in `wrangler dev`
the service binding between them is slower.

## A demo page

- One world for all the visitors, and not a scene for each visitor:
  for example 200 boids in a box of 640 x 320 with `tile => 16`, or 400
  boids with `tile => 32` (each node has half of the box).
- Each node has one process that makes one moment at each tick, and
  sends it to all the sockets of the node. A moment for each socket
  costs a `boids:snapshot/1` of all the world for each socket: 3 to 50
  ms on two nodes.
- Each boid of a moment has the index of its node (`node(Pid)` of its
  row), and the page draws the boid in the color of its node. The header
  has the node of each tile (`boids_space:home/2` at the center of the
  tile), and the page draws the tiles in a light color of their node.
  The server sends the header again when a node comes or goes.
- The front of the Worker gives the socket of a visitor to one node:
  the parameter `?node=n1` or `?node=n2` (two buttons), else a hash of
  the address of the visitor. The page shows "Your socket goes to n2",
  the boids of each node, the moves in a second, and the time of a
  message between the nodes.
- When a node goes (an eviction, a deploy, a reset of the object), the
  other node has all the tiles, and the boids of that node are gone.
  The page shows the count of the boids go down.
- On Cloudflare, put each node in its own Worker. Objects of one class
  can share one isolate: two VMs of 50 to 65 MB are near the limit of
  128 MB of an isolate, and they share one thread.

Two nodes do not raise the limit of 4 scenes of the site. A scene of
the site is a world of 60 to 120 boids, and four scenes with 231 boids
kept 10 moments in a second on one VM. A world on two nodes costs more
CPU than the same world on one node. More scenes need more VMs that do
not share their worlds: for example a second object (in its own Worker)
with 4 scenes of its own, and a front that gives a visitor to the object
with a free place. That needs no distribution.
