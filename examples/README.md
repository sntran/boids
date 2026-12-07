# The examples of boids

Games made with the library, and a site that shows them: a home page
whose text is boids (the README of the library), the pages of `docs/`,
25 games in `/examples`, and a playground. The site runs at
<https://boids.mkfifo.workers.dev>. Each thing that moves in a game is a
boid: one Erlang process with the behavior `gen_boid`. The site is one
Cowboy app, and each boid on a page is a process of its VM.

The examples and the files that deploy the site (`package.json`,
`wrangler.jsonc` and `worker.js` at the root of the repository) are not
a part of the library: the Hex package does not have them.

- Each game is a folder here, with three files: its module, its page and
  its tests. For example [`rock_patrol`](rock_patrol) has
  `rock_patrol.ex`, `rock_patrol.html` and `rock_patrol_test.exs`.
- The folder [`lib`](lib) has the site: the pages, the socket, and the
  behaviors of a scene and of a game.
- All the games pass the common test [`test/games_test.exs`](test/games_test.exs):
  each game starts with the library of this repository, runs for two
  seconds, and stops. CI runs these tests at each push, so a change of
  the library that breaks an example fails CI.
- `terminal.exs` draws a flock of birds and a hawk in the terminal, and
  `speed.exs` measures the speed of a flock on your computer. They are
  scripts of the library: run them from the root of the repository with
  `mix run examples/terminal.exs`.

| Game | What you do | What it shows of the library |
|---|---|---|
| [Rock Patrol](rock_patrol/rock_patrol.ex) | Fly a ship in a field of rocks. A queen makes drones, and the drones hunt you and shoot at you. Each hit damages your ship, and the third hit blows it up. | A boid that a person controls, a rule that is a function, messages between boids, boids that start other boids (the smaller rocks of a rock, and the pieces of a ship), a boid that changes its group (a wreck), and a relation from each drone to its queen. |
| [Long Flight](long_flight/long_flight.ex) | Lead a flock to the exit of each land, past rocks and hawks. You never control a bird: after each land, you take a card and put the rules of the flock in an order. | Rules as data that change while the boids run, the priority order of the rules, and relations to elders. |
| [Last Seen](last_seen/last_seen.ex) | Steal purses in a busy market, then leave through a gate. The police know only what the witnesses tell them: walk with the crowd, and change your coat. | Information that goes from boid to boid with delays (a witness, a call, officers that share), boids that act on old information, and a crowd as cover. |
| [Flock Lab](flock_lab/flock_lab.ex) | Puzzles for young programmers. Snap rule blocks together to tell the sheep what to do, then press Run and see if they reach the pen. | A program as a list of rules, an order, numbers that change a behavior, "when" blocks, and the same program as Erlang and Elixir code. |
| [Quiet Herd](quiet_herd/quiet_herd.ex) | Cross a field of grazing deer to reach the far side. A deer that sees you too near becomes afraid, and fear goes from deer to deer. Do not start a wave. | A state of each boid (its fear) that changes its rules, and a behavior of the herd that no boid has: the wave of fear. |
| [Living Land](living_land/living_land.ex) | Grazers eat, have young, and die. Their young get the weights of their rules with small changes. Hunters do the same. Change the land, and see what evolves. | Processes that are born and die all the time, rule weights as genes, and a world that a person changes while it runs. |
| [Night Fold](night_fold/night_fold.ex) | You are a sheepdog. Bring the scattered sheep into the fold before the night: they run from you, so come from the correct side. At night, wolves take the sheep that are outside. | One boid that a person controls moves a whole flock, because each sheep flees from it, and the flock is something that no sheep is (flocks/2). |
| [Exit Plan](exit_plan/exit_plan.ex) | Place pillars and signs in a full hall, then sound the alarm. Bring all the people out fast, with no one hurt in the crush at the doors. | A crowd as boids, rules that are functions, obstacles that a person places while the world runs, and a crush that no person makes alone. |
| [Hive Guard](hive_guard/hive_guard.ex) | Waves of beetles walk along a path to your hive. Place guard bees with your nectar. Each bee guards its post, chases the beetles that it sees, and stings them. | The rule follow along a path, pursue of a group, messages that change the state of another boid, and boids that the person starts while the world runs. |
| [Deep Reef](deep_reef/deep_reef.ex) | Be the predator of a reef, and catch small fish for 90 seconds. A fish in a school is hard to catch, because its neighbors confuse you. Split a school, and catch the fish that stay alone. | A school that protects each fish with no fish that knows it: the confusion comes from the neighbors of the target. Also the rule evade, and the schools from flocks/2. |
| [Duckling Line](duckling_line/duckling_line.ex) | Swim as a mother duck, and collect the lost ducklings into a line behind you. Lead the line around the rocks and the pikes to the nest. Do not go too fast, or the line breaks. | Relations that the boids make and remove while the game runs, a chain of leaders, and the rule leader with the target {related, follows}. |
| [Ant Trail](ant_trail/ant_trail.ex) | Ants search for food, and an ant with food leaves a scent on its way home. Place food and rocks, and see the ants make a trail. | The rule flow with a field that is a function, a grid of scent that the boids read and write, and a trail that no ant knows. |
| [Tag Yard](tag_yard/tag_yard.ex) | Play tag in a school yard. Run from the child that is "it". When it touches you, you are it, and you must touch another child. | A state that goes from boid to boid by a message, rules that change with the state, and a role that moves through a crowd. |
| [Firefly Field](firefly_field/firefly_field.ex) | Lead groups of fireflies with a lantern at night. The fireflies that see each other flash together. Make all of them flash at one moment before the dawn. | Data that the neighbors see as a signal (the time of a flash), a sync that no firefly makes: it comes from small changes of each clock. Also the groups from flocks/2. |
| [Swoop Wing](swoop_wing/swoop_wing.ex) | Move your ship along the ground and shoot at the sky. Wings of swifts fly in and take their places in a formation, then a wing dives at you behind its leader. Shoot a leader, and its wing scatters until a new leader takes it. | The rule follow along a curved path, arrive at a place that moves, pursue of a boid, the rule leader with the target {related, follows}, separation and flee, and relations that change while the game runs (a new leader for a wing). |
| [Hedge Run](hedge_run/hedge_run.ex) | Run through a hedge maze as a mouse, and eat all the seeds of three gardens. Four cats hunt you, each in its own way. After a berry, the cats run from you, and you can send a cat back to its den. | Fields of directions whose goal moves: each field is made again only when the cell of its goal changes, with a limit and a window. A grid of hedges with the option grid, and the rules flow, wander, pursue, follow and evade. |
| [Caterpillar Drop](caterpillar_drop/caterpillar_drop.ex) | A caterpillar comes out of the hedge and winds through a garden of stones and leaves to your bed. Spray it with water: a hit removes one segment and cuts the caterpillar in two, and each part crawls on with a head of its own. | A chain of boids with the rule leader and the target {related, follows}, relations that change while the game runs (a hit splits a chain, and a segment with no leader becomes a head with new rules), the rules avoid and contain, and drops that send a message to the segment that they hit. |
| [Crab Crossing](crab_crossing/crab_crossing.ex) | Race other people across lanes of fish, from the beach to the rocks. A slow school parts around your crab, but a fast school sends it back to the beach. The first crab on the rocks wins the round. | One world that all the visitors share (see [A world that the visitors share](#a-world-that-the-visitors-share)). Lanes of fish as two streams in a narrow way (`contain`, and `alignment` and `cohesion` with `oncoming => false`), and schools that part around a crab with `dodge` and `separation`. |
| [Hill Fort](hill_fort/hill_fort.ex) | Defend a fort on a hill in a maze of hexagons, with one or two tanks on one device (couch co-op, with the keyboard or two controllers). Waves of enemy squads come through the maze: around a wall, or through it. Shoot through timber and stone to open your own ways. | Fields of directions where a wall is a cost and not a block: a squad goes around a wall, or stops and breaks through it. A grid of hexagons that changes while the world runs (a broken wall is a new grid for the same name), fields made again only where a broken wall changes them, squads with the rules leader and separation and a relation to the leader, a squad that forms again under a new leader, and pursue. |
| [Ark Arena](ark_arena/ark_arena.ex) | Drive a rover in an arena with two thumbs: one moves it, and one aims and fires. Waves of grunts, runners and splitters come in from the sides. Save the goats of the herds before a horde takes them, and shake the phone for a shockwave. | Two sticks and a shake of `sense.js`. Packs with pursue, separation and cohesion; evade of a boid that moves (the sight of the rover); herds that flee and keep together with cohesion and alignment; a boid that starts boids (a hit splits a splitter), with a relation to the boid that made it and the rule leader. |
| [Spin Well](spin_well/spin_well.ex) | Ride the rim of a deep well with a lantern, and shoot sparks down the lanes. Turn the lantern with a finger that circles the well, or with the phone flat on a table as a dial (on a computer, the wheel or the arrows). Flocks of beetles climb behind their leaders, bats fly up the dark lanes, and a creature at the rim walks to you. | The rule follow along a lane and along the rim, the rule leader with a relation to the leader of a flock (a leader that jumps to the next lane takes its flock with it), relations that change while the game runs (a new leader), the rule flow with a field that is a function, and separation. The control is the spinner of `sense.js`: the spin of a finger and the heading of the phone. |
| [Sky Gallery](sky_gallery/sky_gallery.ex) | A light gun at a fair: point your phone to move the sight, tap to fire, and turn the phone face down and up again to load the gun (on a computer, the mouse and a click). Flocks of balloon drones fly over the fair, and each drone dodges the sight. Make the points of each round in 60 seconds, and do not hit the decoys. | The rule dodge of a boid that the person moves (the sight), flee from a shot, a leader that holds its place with arrive while its flock comes back with the rule leader and the target {related, follows}, wander of a lost flock, decoys that arrive at the sight, and the inputs aim, tap and face of `sense.js`. |
| [Bloom Guard](bloom_guard/bloom_guard.ex) | Swarms of locusts dive from the sky at the flower beds and the rain barrels of a garden, faster in each wave. Guard them with a rain cloud. The field is a trackball: flick it, and the cloud glides on and slows down. Tap for a shower under the cloud, tap with two fingers for a large shower, and pinch to set the size of the next shower. A shower scatters a swarm, and the locusts that it covers leave the garden for good. The barrels that stand fill the cloud. | The rule seek at a bed or a barrel, cohesion and separation in a swarm (its group), flee from a shower, a swarm that forms again with cohesion and arrive, a shower that reads its neighbors, and a rule of its own (the trackball of the cloud, with inertia). The drag, the flick, the taps and the pinch of `sense.js`, with no motion of the phone (`motion: false`). |
| [Flock Wall](flock_wall/flock_wall.ex) | Tilt your phone to move a paddle, and break a wall of birds with a ball. A hit scatters the birds near it, and they come back to new places, so the wall closes its gaps. A bird that the ball hits two times flies away. A swipe as the ball meets the paddle curves the ball. | The rule arrive at a place that moves (each bird of the wall, and the paddle), flee and separation in a scatter, alignment and cohesion that keep the scattered birds together, a rule of its own (the curve of the ball), and the tilt and a swipe of a phone (see [Gestures and motion](#gestures-and-motion)). |
| [Swarm Table](swarm_table/swarm_table.ex) | A pinball. Pull back the plunger and let go, keep the ball up with the two flippers (a touch on each half of the field), and shake the phone to nudge the table. Swarms of wasps live on the table: a ball that crosses a swarm scores, and a nest that the ball hits three times opens. Open the three nests before the three balls drain. | A boid with a physics of its own: the slope is a rule that is a function, and the ball checks its way along each step, so that it does not go through a wall or a flipper with a step of 100 ms. Swarms that wander near their nests, flee the ball, and build their nests again with arrive and cohesion. The gestures and the motion of `sense.js`: a press, a pull and a shake. |

**The playground** (`/examples/playground`) starts boids from a
definition that you write: kinds of boids with their animals, their
rules, what they do when they see another kind, and chains of boids that
follow each other.

| Address | Page |
|---|---|
| `/` | The README of the library. All its text, but the tables and the code, is boids: a hawk and a touch scatter the words, and the sentences form again. Each row of the table of the rules acts out its rule (see [The home page](#the-home-page)). |
| `/docs` | The pages of the documentation (the files of [`docs/`](../docs)), as a grid of cards. |
| `/docs/NAME` | The page `docs/NAME.md` (see [The documentation on the site](#the-documentation-on-the-site)). |
| `/examples` | The games as a grid of cards, with what each one shows of the library. The last card, "Create your own", goes to the playground. |
| `/examples/SLUG` | The page of one game. A game with a fork has the button Fork (see [Code forks](#code-forks)). |
| `/examples/SLUG/fork` | The scripts of the fork of a game, or of a chapter of the tutorial (`tutorial-N`), as JSON. |
| `/examples/playground` | A visitor defines kinds of boids and their rules, and sees them move, or runs the fork of a game (`?fork=SLUG`) or a chapter of the tutorial (`?fork=tutorial-N`, see [the tutorial](../docs/tutorial.md)). |
| `/ws/SCENE`, `/assets/...` | The socket of a scene, and the files of the pages. |

The addresses of the versions of the site before go to the new
addresses (301): `/showcases` to `/examples`, `/showcases/SLUG` to
`/examples/SLUG`, `/playground` to `/examples/playground`, `/game` to
`/examples/rock-patrol`, and `/flight` to `/examples/long-flight`. Each
page has the same navigation: boids (the home page), Docs, Examples,
Playground and GitHub.

[beam.com](https://github.com/sntran/BEAM.com) makes one file of the
app, `app.com`. That file runs on a computer, and on Cloudflare Workers
with the BEAM in WebAssembly.

## Run it on this computer

With Mix:

```sh
cd examples
mix deps.get
mix assets.build
mix run --no-halt
```

Then open `http://localhost:4000`. `PORT` gives another port.
`mix assets.build` makes the CSS of the site (see [The styles](#the-styles)).

In the runtime of Cloudflare Workers (`workerd`), with the BEAM in
WebAssembly, at the root of the repository:

```sh
npm install
npm run build
npm run dev
```

`npm run build` runs `beam.com examples -o app.com`: it builds the app of
this folder, and writes `app.com` at the root.

## Deploy it to Cloudflare Workers

The Worker has the name `boids` ([`wrangler.jsonc`](../wrangler.jsonc), at
the root of the repository). It needs no secret. It has one Durable
Object, which runs the VM for all the visitors.

Cloudflare deploys the site with Workers Builds: the repository is
connected to the Worker `boids` in the dashboard of Cloudflare, with
these settings (Settings, then Build):

| Setting | Value |
|---|---|
| Root directory | `/` (the root of the repository), for Production and for the Previews (the Base of each) |
| Build command | `npm install --no-audit --no-fund && npm run build` |
| Deploy command | `npx wrangler deploy` |
| Preview command | `npx wrangler preview`, with the builds of the branches that are not `main` on |

- **The build is at the root of the repository.** `package.json`,
  `wrangler.jsonc` and `worker.js` are at the root, and `npm run build`
  runs `beam.com examples -o app.com`: the app of `examples/` (the site),
  with the README and the pages of `docs/` in it, in `app.com` at the
  root. Before this, the Root directory was `examples`: change it to `/`
  in the dashboard when this change comes to `main`.
- **The build command installs the npm packages.** The repository has no
  `package-lock.json`, and Workers Builds installs the packages only when
  it finds a lockfile. Without them, `npx` gets the latest `wrangler`,
  and no build makes `app.com`. `beam.com` brings its own Erlang/OTP and
  Elixir, so the build image needs neither. The build takes about 30
  seconds.
- **A push to `main` deploys the site.** Workers Builds does not wait for
  CI: CI runs at the same time, with the tests of the examples and the
  check of each page on a phone. A pull request has the results of CI
  before its merge.
- **A push to another branch makes a Preview of that branch**, with an
  address of its own: the name of the branch, then `-boids.` and the
  subdomain of the account on `workers.dev`. A Preview has a Durable
  Object of its own, so a VM of its own. It gets none of the settings
  of the site: the block `previews` of [`wrangler.jsonc`](../wrangler.jsonc)
  has its bindings (`BEAM` and `BEAM_VERSION`) and its vars, the same
  as the site. Use a Preview to try a pull request on a phone before
  its merge.

From a computer, with an account of Cloudflare in `wrangler`, at the
root of the repository:

```sh
npm install
npm run build
npx wrangler deploy
```

`npx wrangler preview` makes a Preview of the branch, and
`npx wrangler preview delete` deletes it.

## The site on GitHub Pages

The workflow "Pages"
([`.github/workflows/pages.yml`](../.github/workflows/pages.yml))
publishes the same site at `https://sntran.github.io/boids/` at each push
to `main`, with the workflow of BEAM.com (`beam.com --target wasm32`,
and its folder `page`). There, the app runs in the browser of each
visitor, in BEAM compiled to WebAssembly: each visitor has a VM of their
own.

- **The build is from the root too.** The workflow of BEAM.com checks out
  all the repository, and builds the app of its input `path`. `path`
  stays `examples`, because the app is there; the app takes the README
  and the pages of `docs/` of the root when it compiles (see
  [The documentation on the site](#the-documentation-on-the-site)). The
  workflow runs for a change of the README and of `docs/` too: they are
  pages of the site.
- **The workflow is the release `edge` of BEAM.com** (the newest build
  of its main), and it gets the `beam.com` of `edge`. The release
  0.1.0-rc.8 has only `--page`, which puts all the native `app.com` in
  the site. When BEAM.com has a release after 0.1.0-rc.8, pin the
  workflow to its tag. The deploy to Workers still uses the npm package
  `beam.com` 0.1.0-rc.8 of the `package.json` of the root.
- **The scenes of the visitors share no limit.** A browser has the limit
  of the app (`BOIDS_SCENES`, default 8), and a step each 50 ms
  (`BOIDS_TICK`, default 50). In Chromium on a computer, 8 scenes at one
  time each got 19.4 moments a second.
- **A start page loads the VM,** then the site runs in a frame. The
  address of a page of the site is in the fragment:
  `https://sntran.github.io/boids/#/examples/rock-patrol`.
- **The base path.** In the frame, the app is at `/boids/app`. The service
  worker of the start page gives the app each path with no prefix, and
  the VM has the prefix in `BEAM_BASE_PATH`.
  [`BoidsExamples.Page`](lib/boids_examples/page.ex) puts the prefix
  before each address that a page writes (`/assets/scene.js`, the links
  of the documentation: `/docs/world`). With no
  base path, on a computer and on Workers, a page does not change. The
  sockets of the scenes need no prefix: the shim of the frame takes them
  to the VM.
- **The browser needs JSPI:** Chrome and Edge 137 or later, or Firefox 153
  or later (Safari 27 has it, but nobody tested this page in Safari yet).
  Another browser gets a text: the site on Workers is for it.
- **The first visit downloads about 15 MB:** `release.bin` (the release
  of the app for WebAssembly, 8.5 MB) and `beam.wasm` (6.4 MB). With
  `--page`, it was about 49 MB, with all the native `app.com`. The next
  visits use the cache of the browser.

Pages must be on one time: Settings, Pages, Source "GitHub Actions". To
try the static site on a computer, get the `beam.com` of the release
`edge` of BEAM.com, with its SHA-256:

```sh
curl -fsSLO https://github.com/sntran/BEAM.com/releases/download/edge/beam.com
curl -fsSLO https://github.com/sntran/BEAM.com/releases/download/edge/beam.com.sha256
sha256sum -c beam.com.sha256
chmod +x beam.com
```

Then, at the root of the repository:

```sh
./beam.com examples -o /tmp/site --target wasm32
```

Serve `/tmp/site/page` over HTTP at the path `/boids/`, and open it in
Chrome or Edge 137 or later. The npm package `beam.com` 0.1.0-rc.8 has
the old option: `npx beam.com examples -o /tmp/site --page` writes the
site in `/tmp/site`, with all the native `app.com`.

## Add a game

Make a folder `my_game` here, with three files:

1. `my_game.ex`: a module with `use BoidsExamples.Game` and
   `@behaviour BoidsExamples.Scene`. As a scene, it starts the world of
   the game, tells how the page draws each boid, and takes the input of
   the person. As a game, its `info/0` gives its slug, its title, what
   the person does, what it shows of the library, an icon, and its place
   in the list.
2. `my_game.html`: its page. The page connects to the socket `/ws/SLUG`
   with `Boids.scene` of `/assets/scene.js`. `use BoidsExamples.Game`
   puts the page in the module. The page uses the classes of the
   components and utility classes, with no `<style>` (see
   [The styles](#the-styles)).
3. `my_game_test.exs`: its tests.

A game can also have a fork: `fork.erl` and `fork.exs` in its folder
(see [Add the fork of a game](#add-the-fork-of-a-game)).

The site finds the new game with no other change: the list of the
examples, the address of its page (`/examples/SLUG`) and its socket come
from `info/0`. Its slug is not `playground`.
The common test starts it and checks its page.

On a phone in portrait, the scene turns the world of the game (see
[On a phone](#on-a-phone)). The module of the game does not know the
turn, but its page must do these things:

1. **The keys come from data.** The page gives the option `keys` to
   `Boids.scene`, and has no key of its own. The scene makes the keys,
   and changes an arrow of the screen to a direction of the world. For
   another control with an arrow (the signs of Exit Plan), the page uses
   `scene.direction("left")`.
2. **A point of the field comes from `scene.toWorld(event)`.** The page
   does not calculate it from the rectangle of the canvas.
3. **A drawing with a top and a bottom is upright.** The page draws on
   the field with the options `beneath` and `above`, in pixels of the
   world, not on a canvas of its own. A circle or an arrow of the world
   turns with the world, and that is correct. But a text, a stall or a
   lantern has a top and a bottom: draw it with
   `view.upright(x, y, function () { ... })`, where `view` is the last
   argument of `beneath` and `above`. In the function, the point is
   `0, 0`.
4. **A text names a thing, not a direction.** "Reach the far side", not
   "on the right": the right side of the world is the top of a phone.
   This is also for the texts that the module sends (a hint, a label of
   a zone).
5. **The message of the game is in an element** that the page gives as
   the option `message`. On a phone, the scene shows it on the field.
   The button for the end of a level is in the list `mirror` of `keys`:
   a copy of it shows on the field, and the message stays while the copy
   shows.
6. **The tools are just below the field**: an element with the tools of
   the game has the attribute `data-phone="tools"`.

A game with gestures on the field or with the motion of the phone (a
tilt, a shake) gives the option `sense` to `Boids.scene`, and gets the
values in the directions of the world: see
[Gestures and motion](#gestures-and-motion).

The common test checks the parts that need no browser: no key in the
markup of the page, no point from the rectangle of the canvas, no canvas
over the field, no text that names a direction, a text of `beneath` or
`above` only with `view.upright`, and the option `message` for a page
with a message. [`phone.js`](phone.js) checks the pages in a browser.
Look at its picture of your game before you make a pull request.

## On a phone

The world of a game is a box of 16 by 9, and a phone in portrait is 9 by
16. So on a phone in portrait (a screen of 700 pixels wide or less,
taller than it is wide), [`scene.js`](priv/assets/scene.js) turns the
world by 90 degrees: the +x of the world is up on the screen.

- All the world shows, and no game changes. On a screen of 390 by 844
  pixels, one unit of the world is 4.3 pixels (2.4 with no turn), and
  the animals are 1.25 times larger.
- The height of the field has a limit (`100svh`): the field, its bar of
  readings, its keys and the tools of the page are on the screen at one
  time. With the bars of a browser (a screen of 390 by 664 pixels), one
  unit is 3.8 pixels.
- The turn is in the scene only: the transform of the canvas, and
  `scene.toWorld(event)` (its inverse). The labels of the zones, the
  numbers on the boids, the stones and the shadows are upright. The
  server and the modules of the games do not know the turn.
- The readings are in a bar at the top of the field.
- The message of the game shows in a band below the readings: for some
  seconds when the message changes, and at the end of a level or of the
  game until the person presses the button. A number that changes (a
  clock) is not a new message. A touch on the band removes it.
- The scene makes the keys from the option `keys`. The arrows are
  directions of the screen: the scene changes them to directions of the
  world before it sends them. The keys are on the field at the bottom
  corners, and the field shows through them. On a screen that has room
  for the field at its full width and a bar, the keys are in a bar below
  the canvas.
- On a phone in landscape (a screen of 500 pixels high or less), there
  is no turn: the field fills the height, with the keys at its two
  sides. The tools of a page are lower in the page.

A page tells `Boids.scene` what it needs:

| Option or attribute | What |
|---|---|
| `keys: {into, pad, actions, mirror}` | The keys of the game. `into` is the element of the page that gets the keys on a large screen. `pad: true` gives four arrows. An action is `{label, key, codes}` (a key that the person holds) or `{label, send, codes}` (a message at each press); `side: "left"` puts it at the left corner. `phone: false` gives an action no key on the field of a phone (the keys of a second player), and `player: 2` gives it to the second controller (see [Controllers](#controllers)). `mirror` is a list of buttons of the page: while a button shows in the page, a copy of it shows on the field. An entry can be `{button, when, end}`: `when` is a function that tells when the copy shows, and `end: false` is for a button that is not for the end of a level. |
| `message: element` | The element with the message of the game, or a list of elements (the first one that shows and has a text). `{from, stay}` has a function `stay` that tells when the message stays: for a game with no copy of a button on the field. |
| `data-phone="tools"` | An element of the page (the tools of a game) that is just below the field on a phone. `data-phone="open"` on an element between it and the column of the page lets it go there. |
| `scene.toWorld(event)` | The point of the world under a click or a touch. |
| `scene.direction("left")` | The direction of the world for a direction of the screen. |
| `beneath`, `above` | Drawings of the page under and over the boids, in pixels of the world. Their last argument is the view: `view.upright(x, y, draw)` draws at a point with no turn. |
| `shapes: {name: draw}` | Shapes of the page. The scene draws a boid of a kind with such a shape with `draw(ctx, boid, size, c, now, view)`: the canvas is at the point of the boid and not turned, `boid.angle` is its direction, `boid.size` its size in the moment, and `size` the size of its kind in pixels. Rock Patrol draws its ship and the pieces of the ship. |
| `turn: "down"`, `turn: false` | The +x of the world is down on the screen, or no turn. |
| `server`, `onClose(event, opened)` | `server` is the origin of the socket, for example `"wss://boids.mkfifo.workers.dev"`, or a function that gives it or null: the socket then goes to another site. With no `server`, the socket goes to the site of the page. `onClose` tells the page that its socket closed, and if it was open. Crab Crossing uses them on GitHub Pages. |
| `crop: {shape, follow}` | No turn: the field shows all the height of the world and a part of its width, and follows the boids of these kinds. |
| `sense: {use, on, send}` | The gestures and the motion of the person, in the directions of the world (see [Gestures and motion](#gestures-and-motion)). |

- Hive Guard uses `turn: "down"`: the hive is at the bottom, near the
  tools, and the beetles come down to it.
- The playground uses `turn: false`: a definition has coordinates, and
  its x must go to the right. A visitor can give a tall box.

### The check of each page on a phone

[`phone.js`](phone.js) opens each page in Chromium at 390 by 844 pixels,
with touch, and takes a picture of each page: the home page, `/docs` and
each page of the documentation, `/examples`, the playground, and each
game. It fails when:

- a page has an error, or a sideways scroll;
- a page of the documentation has no title;
- a field does not get the moments of its scene;
- a field, its bar of readings, its keys or the tools of its page are
  not on the screen at one time;
- a game does not show all its world, turned, with 3.5 pixels or more
  for one unit;
- a point of the screen and a point of the world do not agree, for a
  boid;
- an arrow does not move the animal the way of the arrow on the screen
  (Quiet Herd and Night Fold);
- a tap does not give the point of the world under the finger (Hive
  Guard and Firefly Field);
- on the home page: the words do not get the moments, a tap on a word
  moves no word, the words do not come back to their places, the
  sections with boids do not follow the screen, a tap on a row of the
  table of the rules plays no demo, the words of that row do not come
  back to their places, or the words of the row `seek, flee` do not
  come near a finger that moves on the row (to half of their distance,
  and less than 40 pixels).

A page that did not load gets one more try. An error of a font of
another host is not an error of the site.

At the root of the repository:

```sh
npm install
npx playwright install chromium
(cd examples && mix assets.build && mix run --no-halt) &
npm run phone -- http://localhost:4000
```

The pictures are in `examples/phone/`. CI runs the check in the job
"Examples", after the build of `app.com` at the root, at each push and
for each pull request, and keeps the pictures of the pages as the
artifact `phone-pictures` of the run: look at them before a merge. A
merge to `main` deploys the site.

## Controllers

A controller that the computer or the phone paired (with Bluetooth or a
cable) plays each game with keys, with no other step. The site uses the
Gamepad API of the browser (`navigator.getGamepads()` and the event
`gamepadconnected`), not Web Bluetooth.
[`gamepad.js`](priv/assets/gamepad.js) gives the keys of the game: the
option `keys` of `Boids.scene`. `scene.js` loads it for each scene with
keys, so a game needs no change.

| Part of the controller | Key of the game |
|---|---|
| The d-pad and the left stick | The arrows: the four arrows of the pad (`pad: true`), or an action with the code of an arrow key or of W, A, S or D (`ArrowLeft` or `KeyA` for left, and so on). In Rock Patrol: Left, Right and Thrust. |
| A, B, X and Y | The other actions, in their order. A is the main action: Fire, Steal, Burst. |
| The shoulder buttons and the triggers | The action with the code of Shift (Run, Hurry, Fast), or else the action of A. In a game with no other action, A gives the action with Shift too. |
| Start | The button of the page for the end of a level (the list `mirror`): Next, Play again. In a game with no action, A gives it too. |

- **Two players:** the first controller is player 1, and the second one
  is player 2. An action with `player: 2` is for the second controller
  (Hill Fort). In a game with no action for player 2, each controller is
  player 1. One controller and the keyboard also work: the controller is
  player 1, and the keyboard plays player 2 with the keys of player 2.
- **The arrows are directions of the screen,** as the arrows on the
  field: on a phone in portrait, the scene turns them to directions of
  the world.
- **A note on the field** tells when a controller connects: "Controller
  1 connected", for 3 seconds.
- **A browser gives a controller to a page only after a press of one of
  its buttons** while the page shows. That is a rule of the browsers for
  privacy: press a button first.
- **On GitHub Pages,** the site runs in a frame at `/boids/app`, of the
  same origin as the start page. The permission of the Gamepad API (the
  policy `gamepad`) has the default `self`, so the frame gets the
  controllers with no change of the start page of beam.com. In Chromium,
  `document.featurePolicy.allowsFeature("gamepad")` is true in the
  frame, and `navigator.getGamepads()` works there. A check with two
  fake controllers in the frame moved the two tanks of Hill Fort, and
  they shot.

## Gestures and motion

A game can use the controls of a phone in place of keys: the motion of
the phone (tilt it, turn it, point it, shake it, turn it face down) and
gestures on the field with many fingers at one time.
[`sense.js`](priv/assets/sense.js) gives them to the page as one API.
`scene.js` loads it only for a scene with the option `sense`, as it
loads `gamepad.js`. Each input also has a way with the mouse and the
keys of a computer, and the sticks come from a controller too.

All the values and the events are in the directions of the world, also
when the scene turns the world on a phone in portrait: a tilt to the top
of the screen of a phone in portrait is a tilt to +x. A point is a point
of the world (`[x, y]`, as `scene.toWorld` gives it), a vector is in
units of the world, and an angle is in radians, counter-clockwise.

### Use it in a game

The page gives the option `sense` to `Boids.scene`:

```js
var scene = Boids.scene({
  name: "flock-wall", canvas: el("field"), source: el("source"), readings: el("readings"),
  message: el("message"),
  sense: {
    // The inputs of the game, and what each one does.
    use: {tilt: "move the paddle", flick: "spin the ball", tap: "launch the ball"},
    // The line of the controls for the device goes in this element.
    help: el("help"),
    on: {
      flick: function (flick) { scene.sense.post({spin: Math.round(flick.velocity[0])}); },
      tap: function () { scene.sense.post({launch: true}); },
      motion: function (event) { if (event.state === "denied" || event.state === "none") { /* show the keys of the game */ } }
    },
    // At each moment of the scene: the values that the server needs.
    send: function (sense) { return {paddle: Math.round(sense.tilt.x * 100) / 100}; }
  }
});
```

The module of the game reads the keys of the message in `input/2`, for
example `%{"paddle" => x}`.

| Option | What |
|---|---|
| `use` | The inputs of the game (the table below), and what each one does: `{tilt: "move the paddle"}`, or a list of names. For `tap`, a list gives the text of a tap of one finger and of two fingers: `tap: ["fire", "a large burst"]`. For `sticks`, a list gives the text of the left stick and of the right stick. An input with `false` gives its events, and has no part in the line of the controls: for example `{hold: "fire", press: false}`, where the game reads each finger with `press`, and the line tells "Touch and hold: fire". An input that is not in `use` gives no event, and its keys do nothing. |
| `on` | A function for each event: `on: {shake: function (shake) { ... }}`. |
| `send(sense)` | At each moment of the scene, the values for the server as an object, or null. |
| `help` | The element for the line of the controls. With no element, the line shows on the field for 6 seconds. |
| `codes` | Other keys for an input, as the codes of `KeyboardEvent.code`: `codes: {shake: ["KeyB"]}`, or `{tilt: {left: [...], right: [...], up: [...], down: [...]}}`. The defaults are in `BoidsSense.codes`. |
| `spin: {center}` | The point of the world that a finger circles for `spin`, or a function that gives it. The default is the middle of the world. |
| `sticks: {from}` | The point of the world from which the mouse aims the right stick (the ship of the person), or a function that gives it. The default is the middle of the world. |
| `motion: false` | The game uses no motion of the phone: the tilt comes only from the keys, the mouse and the left stick of a controller, the state of the motion is `"off"`, and the page asks for no permission. On a phone, the line of the controls has no tilt. Bloom Guard moves its rain cloud so. |

`scene.sense` has the values at once, with their defaults: the page can
read them in `beneath` and `above`. `scene.sense.ready` is true when
`sense.js` runs; the functions `post`, `calibrate`, `ask` and `help` are
there from then on (the functions of `on` and `send` run only then).

| Value of `scene.sense` | What |
|---|---|
| `tilt` | `{x, y, from}`: `x` and `y` from -1 to 1, and `from` the input that moved the tilt last: `"motion"`, `"mouse"`, `"keys"` or `"stick"`. A paddle takes a place from the motion and the mouse, and a speed from the keys and a stick. |
| `heading` | An angle with no limit: the game uses the change between two moments (a spinner), or the angle modulo 2π (a dial). |
| `aim` | The point of the world where the phone or the mouse points (a light gun). The middle of the world before the first aim, and null before the scene starts. |
| `face` | `"up"` or `"down"`. |
| `spin` | The angle of a finger that circles a point, with no limit. |
| `sticks.left`, `sticks.right` | `{x, y, down}`: a vector of the length 1 or less, and `down` while a thumb, a key, the mouse or a controller holds the stick. |
| `pointer` | The point of the world under the mouse or the last finger, or null. |
| `motion` | The state of the motion: `"wait"` (no reading yet), `"ask"` (the button shows), `"on"`, `"denied"` (the person said no), `"none"` (no motion sensors), or `"off"` (the game uses no motion). |
| `device` | `"phone"` or `"computer"`: the last input (a touch, or the mouse and the keys). The line of the controls follows it. |
| `post(part)` | Adds the keys of `part` to the next message (see below). |
| `calibrate()` | The pose of the phone now is the middle: the tilt along the screen is 0, and the aim is at the middle of the field. |
| `ask()` | Asks for the motion from a tap of the page (for example the button Start of the game), on iOS. |
| `help()` | The line of the controls for the device now. |

### The inputs

| Input | Gives | On a phone | On a computer |
|---|---|---|---|
| `tilt` | `sense.tilt` | Tilt the phone. Across the screen, 0 is level (the gravity). Along the screen, 0 is the pose of the calibration: the first reading, or `calibrate()`. 25 degrees is a full tilt (1). | The arrows (1 while a key is down), or the place of the mouse on the field (0 at the middle, 1 at a side). A controller: the left stick, in a game with no `sticks`. |
| `heading` | `sense.heading` | Turn the phone flat on a table, as a dial (the angle alpha of the event `deviceorientation`). | The wheel on the field (15 degrees for one step), Q and E (half a turn in a second). A controller: a full circle of the right stick is a full turn. |
| `aim` | `sense.aim`, the event `calibrate` | Point the phone. First the field shows "Hold the phone at the middle, and tap": that tap is the middle, and the game gets no event `tap` for it. The long side of the field is 50 degrees. | The point under the mouse. A controller: the left stick moves the aim from where it is, 0.7 of the width of the world in a second at a full tilt. |
| `shake` | the event `shake` `{strength}` | Shake the phone. An acceleration of 12 m/s² or more (with no gravity) starts a shake, and 150 ms later the event gives the peak / 30 m/s², at most 1. The next shake can start 350 ms later. | N gives 0.4, and more when you hold it longer: 1 at 0.6 seconds. |
| `face` | `sense.face`, the event `face` `{down}` | Turn the phone face down, and face up again. | Hold F. |
| `tap` | the event `tap` `{count, point, side}` | A touch of one finger or more, shorter than 0.3 seconds, that moves 10 pixels or less. `count` is the most fingers on the field at one time. | A click (1), a right click or Shift and a click (2). |
| `hold` | the event `hold` `{point, side}` | Touch and hold for 0.5 seconds. Then the touch is not a tap. | Click and hold. |
| `press` | the event `press` `{down, side, point, id}` | Each finger that touches the field (`down: true`) and goes up. `side` is the half of the field on the screen: `"left"` or `"right"`. | The mouse button. Z or Left Shift (left), / or Right Shift (right): `point` is null. |
| `drag` | the event `drag` `{phase, point, start, change}` | One finger that moves. `change` is the vector since the last event. | Drag with the mouse. |
| `flick` | the event `flick` `{velocity, speed, point}` | A drag that is fast at the release: 0.5 pixels in a millisecond or more, in its last 100 ms. `velocity` is in units of the world in a second. | Drag fast, and let go. |
| `pinch` | the event `pinch` `{phase, scale, change, point}` | Two fingers. `scale` is from the start of the pinch, `change` from the last event: multiply a size by `change`. | Ctrl and the wheel (also a pinch of a trackpad), - and +. In a game with no `heading`, the wheel alone too. |
| `twist` | the event `twist` `{phase, angle, change}` | Two fingers that turn. | Shift and the wheel. |
| `spin` | `sense.spin`, the event `spin` `{angle, change}` | A finger that circles the point `spin.center`. Near that point (0.08 of the short side of the world), the finger turns nothing. The spin follows the first finger of a gesture, also while other fingers touch the field. | Drag in a circle. |
| `pull` | the event `pull` `{phase, strength, vector, point}` | Pull a finger, and let go. `vector` goes from the start to the finger; `strength` is 1 at 0.35 of the short side of the field. A pull is also a drag: the game checks the direction of `vector`. | Drag, or hold Space (1 after one second). The vector of Space is down the screen. |
| `sticks` | `sense.sticks` | A thumb on each half of the field: a stick starts where the thumb touches, with a radius of 0.12 of the short side of the field (40 pixels or more). A ring shows under each thumb. Less than 0.15 is 0. | W, A, S and D (the left stick); the arrows, or the mouse button (the right stick, to the mouse from the point `sticks.from`). A controller: its two sticks. |

`phase` is `"start"`, `"move"` or `"end"`. A wheel and a key give one
event with the phase `"move"`. A drag and a pull stop when a second
finger comes (then a pinch and a twist start), but the spin does not
stop: a second finger can fire while the first one turns a spinner. A
pull that stops so, or that the browser cancels, ends with the strength
0. One gesture can give more than one event: a fast drag gives `drag`,
`pull` and `flick`, and the game gets only the events of the inputs of
`use`. Do not give
one key to two inputs of a game, and do not give a key of the sense to
the option `keys` of the scene too (the arrows are `tilt` and the right
stick).

The field of a game with a gesture does not scroll the page and does not
zoom: the canvas has `touch-action: none`, and no menu opens on a long
press. A game with only motion lets the page scroll.

**The filter.** The tilt, the heading and the aim of the motion go
through a One Euro filter (Casiez, Roussel and Vogel, 2012): a value
that changes slowly changes little, and a fast change comes with a short
delay. In the check, readings that go 1 degree up and 1 degree down at
each frame (0.08 of a full tilt from one to the next) change the tilt by
0.0065 (3 runs).

### The permission of the motion

- **iOS** needs `DeviceOrientationEvent.requestPermission()` and
  `DeviceMotionEvent.requestPermission()` from a tap. The layer calls
  the first one with no tap: iOS rejects it while the person has not
  answered, and then the field shows one button, "Tap to start the
  motion". The tap asks with the two functions, one time. A page can ask
  from its own button with `scene.sense.ask()`.
- **The answer.** Yes: the state is `"wait"`, then `"on"` at the first
  reading. No: the state is `"denied"`, the button goes, and the page
  gets the event `motion` `{state: "denied"}`. Then the game uses its
  other controls (its keys, or the gestures), and the line of the
  controls has no motion.
- **Android and the other browsers** answer with no tap, or have no such
  function. A browser with no reading in 2 seconds has no motion sensors
  (a computer): the state is `"none"`, with the event `motion`. A later
  reading makes it `"on"`.

### The messages to the server

The layer gives the values to the page, and the page sends what its
game needs, at most one message for each moment of the scene, as the
keys do (Crab Crossing closes a socket that sends too many messages: see
[A world that the visitors share](#a-world-that-the-visitors-share)):

- At each moment, the layer calls `send(sense)`. It sends the result
  when it is not the same as the last result that it sent: a value that
  does not change goes one time.
- `scene.sense.post(part)` adds the keys of `part` to the next message,
  also when the value of `send` did not change: an event (a tap, a
  flick) goes with the next moment. A later part with the same key
  replaces the earlier one in that message, so count a key that can
  come two times in one moment (`{taps: n}`).
- Round the numbers: a message is JSON, and the tilt changes at each
  frame.
- `scene.onMoment(function (moment) { ... })` gets each moment, for a
  page that sends its messages itself.

### The sticks of a controller

`gamepad.js` gives the two sticks of the first controller to the scene
(the left stick and the right stick of the standard map, with a dead
zone of 0.15), for `sticks`. The right stick also turns `heading`: a full
circle of the stick is a full turn. The left stick also moves `aim`, as
a cursor (a light gun with a controller): a phone that points after its
calibration keeps the aim. In a game with `tilt` and no `sticks`, the
left stick gives the tilt. The buttons give the keys of the option
`keys`, as for the other games (see [Controllers](#controllers)).

### Fake sensors for the checks

A check in a browser gives the sensors with an object `window.__sense`
before the page loads. `sense.js` then adds functions to it that send
the events `deviceorientation` and `devicemotion` of the browser:

```js
await context.addInitScript(() => { window.__sense = {}; });
// ...open the page of the game...
await page.evaluate(() => window.__sense.pose(0, 45, 0));   // alpha, beta, gamma in degrees: the state is "on"
await page.evaluate(() => window.__sense.tilt(1, 0));       // a full tilt to the right of the screen
await page.evaluate(() => window.__sense.turn(30));         // turn the phone 30 degrees counter-clockwise
await page.evaluate(() => window.__sense.shake(0.8));       // a shake of the strength 0.8
await page.evaluate(() => window.__sense.face("down"));     // face down; face("up") again
await page.waitForFunction(() => window.Boids.scenes[0].sense.tilt.y < -0.97);
```

- `window.__sense = {permission: "granted"}` (or `"denied"`) is iOS: the
  button shows, and a tap on it gives that answer.
- `window.__sense = {sensors: false}` is a browser with no motion
  sensors.
- With `window.__sense`, the layer does not change the state to `"none"`
  after 2 seconds.
- The filter needs some frames: wait for a value
  (`page.waitForFunction`), and do not read it at once.
- Many fingers at one time: in Chromium, `Input.dispatchTouchEvent` of
  CDP, with a context with `hasTouch: true` (each point has an `id`):

  ```js
  const cdp = await context.newCDPSession(page);
  await cdp.send("Input.dispatchTouchEvent", {type: "touchStart", touchPoints: [{x: 100, y: 600, id: 0}, {x: 300, y: 600, id: 1}]});
  await cdp.send("Input.dispatchTouchEvent", {type: "touchMove", touchPoints: [{x: 100, y: 530, id: 0}, {x: 370, y: 600, id: 1}]});
  await cdp.send("Input.dispatchTouchEvent", {type: "touchEnd", touchPoints: []});
  ```
- The virtual sensors of Chromium also work, with the real events of the
  browser: `context.grantPermissions(["accelerometer", "gyroscope",
  "magnetometer"])`, then before the page opens
  `Emulation.setSensorOverrideEnabled` and
  `Emulation.setSensorOverrideReadings` of CDP for `relative-orientation`
  (a quaternion), `accelerometer`, `linear-acceleration` and
  `gyroscope`.

[`sense_check.js`](sense_check.js) checks the layer with these fakes. It
has a demo page of its own (the scene of the playground and all the
inputs), which the site does not have. At the root of the repository,
with the site on port 4000:

```sh
npm run sense -- http://localhost:4000
```

It checks each input on a computer (the mouse, the keys, the wheel, a
fake controller), on a phone in portrait with the world turned (touch
with many fingers, the fake sensors, the permission of iOS with a yes
and a no, no sensors), with `turn: "down"`, and with the virtual sensors
of Chromium on the page and in a frame. It checks the messages too: at
most one for each moment. CI runs it after the check of the pages on a
phone.

### On GitHub Pages

The site runs in a frame at `/boids/app`, of the same origin as the
start page of beam.com. The frame has `allow="clipboard-read;
clipboard-write; fullscreen"`, with no `accelerometer`, `gyroscope` or
`magnetometer`. These features of the permission policy have the default
`self`: a frame of the same origin gets them with no change of the
start page. In Chromium, `document.featurePolicy.allowsFeature()` is
true for the three in such a frame, and the events of the virtual
sensors reach it: the tilt, the heading and a shake of the check work
there. On iOS, the button and its tap are in the frame; nobody checked
the permission there on an iPhone yet.

### The decisions

- **One layer, loaded only on request.** The values have their defaults
  in `scene.sense` at once, so a page can draw before the file loads.
- **The world, not the screen.** The layer turns each vector and angle
  with the turn of the scene, so a game does not know the turn. The
  sticks and the sides of `press` are halves of the screen (the thumbs),
  and their vectors are in the world.
- **The tilt.** Across the screen, the gravity gives 0, so a paddle
  needs no calibration. Along the screen, a person holds the phone at an
  angle, so the first reading (or `calibrate()`) is 0. The layer computes
  the tilt from the vector "up" of the phone in the frame of the screen,
  so it works at all angles and in landscape (`screen.orientation`).
- **The source of the tilt** (`tilt.from`): the mouse and the motion
  give a place (the mouse stays where it is), but a key and a stick go
  back to 0 when the person lets go. A game that uses the tilt as a
  place (a paddle) reads `from`, and moves with a speed for the keys and
  a stick. A key or a stick takes the tilt at once; the motion takes it
  back when the phone moves 0.1 of a full tilt (2.5 degrees), so a phone
  that lies still on a table does not take it from a controller.
- **The aim** is the rotation of the phone since the calibration: the
  back of the phone in the frame of the phone at the calibration, then
  two angles. The calibration is a tap, because the person must hold the
  phone at a good place first.
- **The heading** is relative (the gyroscope of iOS has no north for
  `deviceorientation`). It has no limit, so a spinner counts its turns.
- **The shake and face down** use the acceleration with no gravity, and
  the vector "up" of the orientation. The signs of
  `accelerationIncludingGravity` can be different on iOS and Android: the
  layer uses only the size of an acceleration.
- **Pointer events.** One code for the mouse, a pen and the fingers,
  with `setPointerCapture`: a finger that leaves the field stays in its
  gesture.
- **The events of a gesture all come.** The layer does not choose
  between a drag, a pull and a flick: the game names the ones that it
  uses.
- **The messages** go with the moments of the scene, as the keys, so a
  game sends at most one message for each moment.
- **The fake sensors send the events of the browser**, so a check goes
  through all the code: the permission, the filter and the turn.

### Not checked

- A real phone: no check on Android or on iOS with real sensors. The
  numbers (25 degrees for a full tilt, 12 m/s² for a shake, 50 degrees
  for the aim, the cutoffs of the filter) are first values: change them
  after a test with persons on phones.
- iOS Safari: the rejection of `requestPermission()` with no tap, the
  permission in the frame of GitHub Pages, and the event
  `gesturestart`.
- Firefox and Safari on a computer: the check runs only in Chromium.
- A phone in landscape: the angle of `screen.orientation` turns the tilt
  and the aim, with the sign of three.js (`DeviceOrientationControls`).
  The check has the fake sensors in portrait only. One run by hand in
  Chromium at 844 by 390 pixels (the angle 90) gave a tilt to the right
  of the screen as +x, and a tilt to the top as +y.

## How it works

- The old addresses move to their new addresses (see the table of the
  addresses at the top).
- A page opens one WebSocket for its scene (for example `/ws/words`, `/ws/rock-patrol` and `/ws/playground`). The server starts one world with its boids for
  that socket (or the socket joins a world that the visitors share: see
  [A world that the visitors share](#a-world-that-the-visitors-share)),
  and sends one moment of it at each tick: the position, the
  direction and the kind of each boid. The page draws the moments.
- A scene stops when its socket closes, and the page closes its socket
  when the visitor leaves the page or hides it (see
  [The limit of the scenes](#the-limit-of-the-scenes)). With no visitor,
  the VM has no world and does no work.
- A scene is a module with the behavior `BoidsExamples.Scene`
  ([`lib/boids_examples/scene.ex`](lib/boids_examples/scene.ex)). The scenes are
  in their folders.
- The game is the example of the library for a boid with a module of
  its own: see [`rock_patrol.ex`](rock_patrol/rock_patrol.ex). Each hit
  takes one part of the shield of the ship, and the page shows more
  damage. The last hit blows up the ship: it starts its pieces, which are
  boids with a life of 1 to 2 seconds, as a rock starts smaller rocks.
  For 3 seconds, the ship is a wreck: a boid in the group `wreck`, which
  no drone hunts and no bolt hits. Then a new ship comes at a place with
  no rock near it.
- Long Flight is the example for rules as data:
  [`long_flight.ex`](long_flight/long_flight.ex). The deck of the person
  is the list of the rules of each bird, and the order of the list is
  the priority of the rules (`combine => priority`). A card adds a
  rule, changes a weight, makes a bird change its rules when it sees a
  hawk, or gives each bird a relation to an elder. A hawk sends a
  message to the bird that it catches, and a bird that is safe or lost
  stops. One process, the director, has the land, the deck and the
  counts of a run.
- Flock Lab waits for a program of the page (the callback `waits/0`):
  [`flock_lab.ex`](flock_lab/flock_lab.ex). A block of the kid is one
  rule from a fixed list, and the server checks each block. The levels
  have stars for the goal, the time and the number of blocks.
- Quiet Herd is the example for a state of each boid:
  [`quiet_herd.ex`](quiet_herd/quiet_herd.ex). The fear of a deer is its
  state, and changes its rules. The data of each boid tells its
  neighbors how fast the fox moves and how afraid a deer is, so fear
  goes from deer to deer with no message.
- Living Land is the example for processes that start and stop all the
  time: [`living_land.ex`](living_land/living_land.ex). The genes of an
  animal give the weights of its rules, its speed and its sight. An
  animal starts its young as a new process, and a hunter calls the
  process of the grazer that it catches.
- Swoop Wing is the example for relations that change while the game
  runs: [`swoop_wing.ex`](swoop_wing/swoop_wing.ex). The mode of a swift
  gives its rules: `follow` along the path of its wing, `arrive` at its
  place, `pursue` of the ship (the leader of a dive), `leader` with the
  target `{related, follows}` (the swifts that dive with it), and `flee`
  with `separation` when the leader falls. The place of a swift moves
  with the formation, so the swift gives `arrive` a new target at each
  step. When a leader falls, the director of the game removes the
  relations of its wing and makes new ones to a new leader. On the
  settings of Workers (`BOIDS_TICK=100`), the largest wave (36 swifts,
  48 boids at most) used about 375,000 reductions in a second on a
  computer, about the same for each boid as Rock Patrol.
- Hedge Run is the example for fields of directions whose goal moves:
  [`hedge_run.ex`](hedge_run/hedge_run.ex). The maze is a grid of the
  world (`boids:set_grid/3`) of 27 by 15 cells of 6 units, and each
  animal has the option `grid` with it. The force of the mouse is a
  rule of its own (`Mouse.legs/3`, weight 1). Each cat hunts in its own
  way, with these rules (`combine => sum`):

  | Cat | Mode | Rules and weights |
  |---|---|---|
  | Tracker | `scent` | `flow` 4 with the field `scent`: its goal is the cell of the mouse |
  | | `roam`: out of the limit of the field | `flow` 4, `wander` 2, `walls` 1.5 |
  | Ambusher | `scent`, `roam` | the same, with the field `ahead`: its goal is 4 cells in front of the mouse, along its corridor |
  | Prowler | `wander` | `wander` 2, `walls` 1.5 |
  | | `chase`: the mouse at 4 cells or less, with no hedge between them | `pursue` 4 of the mouse, `walls` 1 |
  | Warden | `patrol` | `follow` 4 along its loop |
  | | `chase`: the mouse at 7 cells or less, in front of it, with no hedge between them | `pursue` 4 of the mouse, `walls` 1 |
  | | `back`: it lost the mouse | `flow` 4 with the field `beat`: its goals are all the cells of the loop |
  | Each cat | `flee`: for some seconds after a berry | `evade` 4 of the mouse, `wander` 1, `walls` 1.5 |
  | | `home`, then `rest`: the mouse caught it | `flow` 4 with the field of its den, then `arrive` 4 at its den for 2 seconds |

  The decisions:

  - **A field is made again only when the cell of its goal changes.**
    At each tick, the director reads the cell of the mouse and the cell
    in front of it. A mouse that runs all the time changes its cell
    about 2 times in a second: in 10 seconds, the director made 40 to
    48 fields, and not 200 (a field for each cat at each tick).
  - **The limit of a field is the nose of its cat:** 16 cells for the
    tracker and 12 for the ambusher in the first garden, more in the
    next gardens. A cat out of the limit smells nothing, and wanders:
    the limit is also a rule of the game. The tint of the page shows
    the cells in the nose of the tracker.
  - **The maze is small, so a field is cheap:** 10,000 to 14,000
    reductions, about 0.1 ms on a computer. The window of a field with a
    limit is all the maze for a goal in its middle, and smaller near a
    side: on average 356 of the 405 cells with `limit => 12`. With the
    limits of the first garden, a field takes 16 % (`limit => 16`) and
    27 % (`limit => 12`) fewer reductions than with no limit
    (`hedge_run_test.exs` measures it for each goal).
  - **The fields of a goal that does not move** (each den, and the loop
    of the warden) are made one time for each garden.
  - **The work of the scene** for 10 seconds (`BOIDS_TICK=100`, one
    scheduler, a moment for the page at each tick, a person that runs
    all the time): 1.14 to 1.25 million reductions in 5 runs (median
    1.17 million), and about 0.5 million of them are the fields. The
    moments are 6 KB/s. Rock Patrol, measured in the same way, does 1.39
    to 1.49 million. A field for each cat at each tick would be about
    2.5 million for the fields alone.
  - **After a catch,** the world stops for 1.5 seconds. Then each animal
    goes back to its place, and for 0.3 second no cat can catch the
    mouse: an animal writes its new place in the world only at its next
    step.
  - **The seeds and the cells of the scent go to the page as maps of
    hexadecimal digits** (102 characters for the 405 cells), and the
    mazes of all the gardens are in the header of the scene.
  - **The mouse keeps to the middle of the path,** and turns at the next
    crossing for a key that the person pressed before it. On a phone, a
    swipe on the field gives it a direction (`scene.direction`), and the
    field does not scroll the page (`phone:[touch-action:none]`).
- Caterpillar Drop is the example for a chain that splits:
  [`caterpillar_drop.ex`](caterpillar_drop/caterpillar_drop.ex). Each
  segment makes its relation `follows` to the segment before it at its
  first step, and follows it with the rule `leader`. A drop that hits a
  segment sends it `hit`, and the segment stops: the world removes it
  and its relations. The segment behind it then has no leader, so it
  becomes a head: it changes its rules, and crawls on alone. A head
  turns at a side of the garden or at a stone or a leaf in its way, and
  goes one row nearer to the bed. The rules `avoid` and `contain` keep
  the segments out of the stones and in the garden. The options of the
  rule `leader` (a slow radius of 0.15 of the speed, a weight of 10)
  keep a chain tight with a step of 50 ms and of 100 ms: with a larger
  ratio of the speed to the slow radius, a chain swings with a step of
  100 ms.
- Crab Crossing is the example for a world that the visitors share:
  [`crab_crossing.ex`](crab_crossing/crab_crossing.ex). Its director has
  the rounds (a count from 3, the race, and 5 seconds with the winner),
  the players, the visitors that watch, the crabs and the wins. Each
  lane of fish is a stream: `flow` along the lane, `contain` with the box
  of the lane (weight 4, margin 3), `alignment` (0.6) and `cohesion`
  (0.8) with `oncoming => false`, `separation` (1.5, radius 2.5) and
  `dodge` of the crabs (3.0, radius 3). A slow school (5 to 6 units in a
  second) looks 1.5 seconds ahead with `dodge`, and parts around a crab:
  in the tests, its nearest fish passes at 1.5 to 1.7 units from the
  crab, and fish pass at the two sides of it; with no `dodge` and no
  `separation`, at 0.1 to 0.2. A fast school (11 to 12.5) looks only 0.3
  second ahead: it hits the crab, and the crab goes back to the beach.
- Hill Fort is the example for fields of directions where a wall is a
  cost and not a block, for a grid that changes while the world runs,
  and for two players on one device: [`hill_fort.ex`](hill_fort/hill_fort.ex).
  The battlefield is a maze of 26 by 17 pointy hexagons of the width 6
  (`{hex, pointy, odd}`): a lattice of rooms of 2 by 2 hexagons with
  walls of one hexagon between them, so each way is 2 hexagons wide or
  more (a tank that steers freely sticks in a way of one hexagon). The
  walls are rock (67 hexagons: no shot breaks it), timber (25: one hit)
  and stone (16: two hits), with a river of 20 hexagons and three fords.
  The lower half and the upper half are mirrors. The keep is at the
  edge, with rock behind it and a palisade of timber in front of it, in
  a bailey with a gate of timber and two gates of stone. Each tank has
  the option `grid` with the grid `land` (all the walls, the keep
  and the water), and each shell with the grid `shots` (the walls and
  the keep, not the water). The rules of each kind of boid
  (`combine => sum`):

  | Boid | Mode | Rules and weights |
  |---|---|---|
  | The tank of a player | | `Tank.tracks/3` 1, a rule of its own: the velocity of its keys in one step. Speed 11 forward and 6 back, a turn of 2.8 radians in a second, a shell each 0.45 second, 3 parts of armor. A shell of a player hits only the enemy |
  | The leader of a squad | `lead` | `flow` 3 with the field of its squad, `separation` 1.5 (radius 5), `walls` 1 |
  | The other tanks of a squad | `follow`: it sees its leader | `leader` 3 with the target `{related, follows}` (distance 4), `separation` 2 in the squad (radius 4.5), `flow` 0.5, `walls` 1. They are 1.3 times as fast as the leader, so they keep up with it, and in a narrow way they go in a line behind it |
  | | `rejoin`: a wall between it and its leader | `flow` 3 with the field of its squad, `separation` 2 in the squad, `walls` 1 |
  | Each tank of the enemy | `breach`: a wall of timber or of stone in front of it, on its way | `flow` 1 (it pushes the tank to the wall, which stops it), `separation` 1.5. The turret aims at the wall, and the tank shoots it. It goes on when the wall breaks |
  | A tank of a squad that hunts | `chase`: it sees a player at 24 or less, with no wall between them | `pursue` 3 of that player, `separation` 1.5, `walls` 1 |
  | A shell | | No rule: it flies straight, at 40 for 1.4 seconds (a player) or at 26 for 1.6 seconds (the enemy) |

  The fields: `fort` goes to the palisade (the cells next to the keep
  that are not rock); `flank` goes to the same goals on a grid where
  each cell of the middle costs 5 more, so its way goes around the
  middle; `{hunt, N}` goes to the cell of player N. A squad that hunts
  follows the field of the player nearest to its leader when the way to
  that player costs 10 or less, and else the field of the fort.

  The decisions:

  - **A wall is a cost in the fields of the enemy:** timber 4, stone 7.
    That is about the hexagons that a tank crosses in the time to break
    the wall: a tank shoots each 2.4 seconds and goes 7 units (1.2
    hexagons) in a second, so one shot is 2.8 hexagons, and the wall
    itself is one more (timber: 1 + 2.8; stone: 1 + 5.6). A squad then
    goes around a wall when the way around costs less, and through it
    when not. From the middle of the camp, the way to the fort goes
    around the gate of timber of the camp (with no cost, the way through
    it is 0.35 shorter, but the timber costs 3 more than the ground), and
    through the gate of timber of the bailey and the palisade. The squads that go around the middle
    break the fence of timber at the edge and a gate of stone of the
    bailey.
  - **Rock, water and the keep are blocked in the fields.** A way
    through a gate between rock pays the cost of the gate: from out of
    the gate of stone of the bailey, the way costs 6.66 more than from
    behind it, the same as with rock of the cost 100
    (`hill_fort_test.exs` checks it). Before the fix of the fields on
    hexagons, a way went along the edge between a blocked hexagon and a
    hexagon with a cost, and paid only the ground (2.7). Then rock,
    water and the keep cost 100 and were not blocked, and the field to
    a player had no limit: with the cost 100 near the goal, the window of
    a field with a limit was all the grid (78,000 reductions, and with no
    limit 52,000). Now the field to a player has the limit 10, the nose:
    it takes 30,000 to 48,000 reductions (median 44,000, from 45 cells).
    The field `fort` takes 48,000 reductions in place of 52,000, and
    `flank` 55,000 in place of 61,000: the march does not go into the
    blocked hexagons.
  - **A tank stops at the wall in front of it:** a cell next to its cell
    that is blocked for the tank, in the direction of its field (60
    degrees or less from it), with its center 4.5 or less from the tank,
    and that is not rock. The tank shoots it, and goes on when it
    breaks. A tank checks its way at one step of 2.
  - **A field is made again only when the new open cell changes it:**
    when the way through the broken wall, from one cell next to it to
    another one, costs less than the way of the field by more than a
    quarter of a hexagon (`Director.shorter?/4`). In the maze, where the
    walls are costs, nearly each broken wall changes the fields: 33 of
    the 41 walls change the field `fort`, 30 the field `flank`, and 4
    change no field (with rock of the cost 100: 37, 38 and 0, because a
    way through the broken wall into the rock behind it was a change).
    So the director makes the changed fields at once, and then at most
    once in 2 seconds: the walls that break in that
    time share one field. Until then, the old field leads through the
    broken wall with its old cost. A field takes 30,000 to 55,000
    reductions, 0.4 to 0.7 ms on a computer.
  - **The field to a player is made again only when the player is 2
    hexagons or more from its goal, and 1.5 seconds after the last
    one,** and only for a player that a squad hunts. A squad near the
    player sees it, and chases it with `pursue`.
  - **No squad stays stuck:** a tank that follows and has a wall between
    it and its leader follows the field of its squad (`rejoin`). A test
    sends each kind of squad from each place of the camp, and each one
    comes into the bailey in 60 seconds, with no tank that stays at one
    place for 8 seconds when no tank of its squad shoots a wall.
  - **A squad forms again under a new leader:** when the leader is gone,
    the director gives the squad the tank nearest to its goal as the new
    leader (the message `lead`), and relates the other tank to it
    (`boids:relate/4`). The relations of a tank go with the tank.
  - **The tanks of the enemy search for their neighbors at one step of
    3** (`search => 3`): the search is the largest part of a step.
  - **Two players on one device (couch co-op), together against the
    tanks of the computer:** a shell of a player hits only the enemy.
    The two tanks are in the scene of one visitor, so the game needs no
    server of its own and works on GitHub Pages too. The keys of player
    2 end with `2`, and a key of player 2 brings the second tank into
    the battle. Their actions have `phone: false` and `player: 2`: on a
    phone there is one player, and the second controller is player 2.
    The players shoot through timber and stone to open short ways.
  - **The work of the scene** on the settings of Workers (`BOIDS_TICK=100`,
    one scheduler, a moment for the page at each tick) for 10 seconds,
    with two players that drive, turn and shoot all the time, and the 4
    squads of the last wave in the maze: 2.75 to 3.40 million reductions
    in 5 runs (median 3.12 million). Of these, 13 to 23 fields made
    (0.69 to 1.18 million reductions, about 52,000 for each field); 6
    or 7 walls broke, and 14 to 25 of the 24 to 28 checks of a field
    after a break found a change. The
    moments are 7.1 KB/s. The first wave with one player: 1.50 to 1.61
    million. With rock of the cost 100 and no limit, the last wave did
    2.91 to 3.43 million (median 3.07 million, about 56,000 for each
    field), and the first wave 1.31 to 1.74 million: the random keys of
    the players change the work more than the fields do. Rock Patrol, measured in the same
    way, does 1.39 to 1.49 million. Before the maze (an open field with
    walls as blocks), the last wave did 2.15 to 3.02 million.
  - **The page draws the hull of a tank of the enemy in the direction of
    its way** (from the moments), and its turret in the direction of the
    boid. Rock is in the header with the map; the state of the walls of
    timber and of stone goes to the page as one digit for each wall (41
    characters).
- Ark Arena is the example for the sticks and the shake of `sense.js`,
  for `evade` of a boid that moves, and for a boid that starts a boid
  with a relation to it: [`ark_arena.ex`](ark_arena/ark_arena.ex). The
  page sends the two sticks with the moments (`{"move": [x, y], "aim":
  [x, y], "fire": true}`, at most one message for each moment), and a
  shake as `{"wave": strength}`. A director has the waves, the score,
  the hull of the rover (3 hits) and its shockwaves (3 for a game). The
  rules of each kind of boid (`combine => sum`):

  | Boid | Rules and weights |
  |---|---|
  | The rover | `Rover.drive/3` 1, a rule of its own: to the velocity of the left stick, 20 units in a second at most. It stops at the sides of the arena. While the right stick is held, a shot each 0.12 second, at 50 units in a second for 0.65 second |
  | The sight | `Sight.keep/3` 1, a rule of its own: to its place 12 units in front of the rover, along the aim, in one step |
  | A grunt | `pursue` 3 of the rover, `pursue` 3.5 of the group `goats` (a goat that it sees), `separation` 1.5 from the hordes (radius 2.6), `cohesion` 0.6 with the grunts (radius 12), `contain` 3 (margin 4). Speed 10, and 0.5 more for each wave |
  | A runner | `pursue` 2 of the rover, `evade` 4 of the sight (radius 12, `max_time` 0.5), `wander` 1.5, `separation` 2 (radius 3), `contain` 3. Speed 14, and 0.5 more for each wave |
  | A splitter that hunts | `pursue` 1.5 of the rover, `wander` 0.8, `separation` 1.5 (radius 3), `contain` 3 (margin 5). Speed 5.5, and 0.3 more for each wave |
  | A splitter with a maker | `leader` 4 with the target `{related, made_by}` (distance 3.5, slow radius 4), `separation` 1.5, `contain` 3. 1.5 times as fast as a splitter that hunts |
  | A goat | `flee` 3 of each kind of horde (three rules, radius 12), `separation` 1.5 from the goats (radius 2.6), `alignment` 0.8, `cohesion` 1, `wander` 0.5, `contain` 4 (margin 10). Speed 8.5 |
  | A shot, a shockwave | No rule. A shot flies straight. A shockwave stays at its place, and its ring grows in 0.45 second to 12 + 16 times the strength of the shake |

  The decisions:

  - **The sight is a boid,** so `evade` has a target that moves with the
    aim. In front of the rover, `pursue` and `evade` push against each
    other, and a runner stops at the edge of the radius. `wander` takes it
    to a side, where the sight is farther than 12 units, and it comes to
    the rover from a flank. In `ark_arena_test.exs`, a runner that starts
    60 units in front of the rover comes to it at 82 to 90 degrees from
    the aim, after 6.3 to 9.1 seconds, and never nearer than 9.8 units to
    the sight (5 runs). With no `evade`, it comes in 4.2 to 4.7 seconds,
    at 0 to 55 degrees, and through the sight (0.3 to 7.5 units).
  - **A hit makes the splitter one size smaller, and it starts one more
    splitter of that size,** so a hit makes two smaller splitters, and the
    first splitter stays: the new one can have a relation to it. The new
    splitter makes the relation `made_by` at its first step. When its
    maker goes, the relations of the maker go too: the splitter gets no
    boid from `related`, and hunts alone. A family of splitters is a tree
    of relations, and the page draws it.
  - **The weights of a pack.** Each rule steers to a velocity of its own,
    so `separation` and `cohesion` make a pack slower. With `pursue` 2,
    `separation` 2 and `cohesion` 1.2, a pack went 3.5 to 4 units in a
    second (with a speed of 9). With the weights of the table, it goes
    about 6: a line of 6 grunts closes 31 units on the rover in 5 seconds.
    The pack of that line gathers to a spread of 4.6 units (7.3 with no
    `cohesion`), and a tight group of 6 keeps 2.4 units between the
    nearest two grunts (0.01 with no `separation`).
  - **A herd.** A goat 10 units from a grunt that comes keeps 14 units
    from it after 2 seconds; with no `flee`, the grunt takes it, or is
    nearer than 4 units. Six goats that go out in six directions go one
    way after 4 seconds: the length of the mean of their directions is
    0.92 to 0.99 (0.10 to 0.21 with no `alignment` and no `cohesion`), and
    their spread is 2.1 to 2.5 units (23 to 24).
  - **The limit of the boids.** A pack comes in only when the arena has
    room for it: 36 hordes at most, and 10 goats. With the splits, the
    shots (about 6), the rover, its sight and the shockwaves, a scene has
    70 boids at most. A test of the last wave, with a rover that fires all
    the time in a direction that turns, found 30 to 39 (6 runs).
  - **The controls.** On a computer, the sight follows the mouse, and the
    mouse button fires. Space is the shake (the option `codes` of
    `sense`): hold it longer for a larger shockwave. The page has no key
    of its own: on a phone with no motion (denied, or no sensors), a copy
    of the button Shockwave of the page shows on the field (the list
    `mirror`, with `when`). A controller gives that button with A, and
    Play again with Start.
  - **The work of the scene** on the settings of Workers (`BOIDS_TICK=100`,
    one scheduler, a moment for the page at each tick, and a message of
    the page at each tick: a rover that drives in a circle and fires all
    the time) for 10 seconds: the first wave 1.65 to 1.82 million
    reductions (27 or 28 boids at most, 8 KB/s of moments), and the last
    wave 2.1 to 3.8 million (33 to 49 boids, 12 to 15 KB/s), in 6 runs
    each. The work goes with the number of boids: about 65,000 to 78,000
    reductions for each boid. Rock Patrol, measured in the same way, does
    1.02 to 1.45 million.
    `search => 2` for the hordes and the goats saved about 4 % in the
    first wave, and nothing clear in the last one: the game does not use
    it.

- Spin Well is the example for a spinner, a control of an arcade
  machine, with the gestures and the motion of a phone:
  [`spin_well.ex`](spin_well/spin_well.ex). A well, seen from above, has
  16 lanes from the deep water in the middle to the rim, in three shapes:
  a ring, a star and a square. The lantern of the person rides the rim,
  a lane at a time, and shoots sparks down its lane. The rules of each
  kind of boid (`combine => sum`):

  | Boid | Mode | Rules and weights |
  |---|---|---|
  | The lantern | | No rule: at each step it goes at most 2 lanes to the lane of the spinner, the short way. While the fire is on, it shoots a spark each 0.2 second, with 3 sparks in the well at most. A creature at 3 or less puts out one of its 3 flames; then the lantern is safe for 2 seconds |
  | The leader of a flock of beetles | `climb` | `follow` 3 with its lane as the path (ahead 4), `separation` 1 of the beetles (radius 2). When the lantern stands over its lane, the leader jumps to the next lane (a new path), and then waits 3 seconds (2 in the last well) before the next jump |
  | The other beetles of a flock | `trail` | `leader` 3 with the target `{related, follows}` (distance 2.5, slow radius 1.5), `separation` 1.5 of the beetles (radius 2.2). They are 1.5 times as fast as the leader |
  | A bat of a swarm | `swarm` | `flow` 2.5 with the field of the dark lanes, `separation` 2 of the bats (radius 2.6) |
  | A beetle or a bat at the rim (the group `rim`) | `rim` | `follow` 4 with the rim as the path, to the lane of the lantern the short way (ahead 3), `separation` 1 of the creatures at the rim (radius 2) |
  | A spark | | No rule: it flies down its lane at 80, and hits the first creature of its lane on its way in each step |

  The decisions:

  - **The spinner is an angle with no limit.** The page adds the turn of
    a finger that circles the well (`spin` of `sense.js`) and the turn of
    the heading (the phone flat on a table, the wheel, Q and E, the right
    stick of a controller), and sends the sum (`dial`) when it changes.
    The server moves the lantern one lane for each 1/16 of a turn. A
    spinner is relative: the lantern does not jump to the finger, it
    turns as the finger turns. On a computer, the arrows (or A and D)
    and the d-pad of a controller move the lantern one lane at a press,
    then one lane each 0.13 second; Space and the button A shoot. The
    left arrow turns the lantern counter-clockwise, as a knob, so the
    lantern starts near the top of the well.
  - **The heading counts only while no finger touches the field,** and a
    change of one radian or more in one moment does not count: a phone in
    the hand turns too, and the heading of the gyroscope can jump.
  - **The fire.** A finger on the field that does not turn the spinner
    shoots ("Touch and hold"), and so does a second finger while the
    first one turns. A touch also shoots one spark at once (`shot`), so a
    short tap shoots. The page reads each finger with `press`. For this
    game, `sense.js` got two small changes: the spin follows its finger
    while other fingers touch the field, and an input of `use` with
    `false` (here `press`) has no part in the line of the controls.
  - **The light of the lantern moves the creatures.** A leader jumps out
    of a lit lane, and the field of the bats (`SpinWell.dark/1`, a
    function of a point) turns a bat near the light to the dark lanes at
    its side, up to 5 lanes away. Each creature reads the row of the
    lantern from the world, and a bat makes its field again only when the
    lantern changes its lane. In the tests, a swarm in the light goes
    1.75 to 2.25 lanes from its lane in 2 seconds, with no bat in the lit
    lane; a swarm far from the light stays 0.4 to 0.75 lanes from it.
  - **A spark checks all of its way** in a step (8 units in a step of 100
    ms), in its lane only. At its first step it also hits a creature on
    the rim of its lane: on a star and on a square, the rim is not across
    the lane, so a part of it is higher than the middle of the lane.
  - **The rim gives no more points.** With two times more points at the
    rim, a lantern that stayed at one lane and shot the creatures that
    came to it got more points in the ring than a lantern that hunted
    them. Now a bot that holds the fire and never turns clears the ring
    and the star with a flame lost in each, and loses in the square (4,850
    points). A bot that turns to the creature nearest to the rim clears
    the 3 wells in 77 seconds with no flame lost (12,920 points).
  - **The wells:** the ring (5 groups, 26 creatures), the star (6
    groups, 38) and the square (8 groups, 54), with 52 creatures at most
    at one time. A well is clear when its creatures are gone. Then the
    lantern dives down its lane for 2.5 seconds, and the next well grows
    from the deep water.
  - **The path along the rim has only the corners between its ends:** the
    middle of a lane is on the straight edge between two corners. The
    rule `follow` reads each segment of its path at each step, so a path
    with fewer points costs less. In a measurement, a creature at the rim
    still did about 3 times the reductions of a beetle that climbs (7,000
    and 2,700 in a second).
  - **The work of the scene** on the settings of Workers (`BOIDS_TICK=100`,
    one scheduler, a moment for the page at each tick) for 10 seconds,
    with a person that holds the fire and turns the lantern one lane each
    0.3 second (and back each 3 seconds): in the ring, 1.05 to 1.50
    million reductions in 5 runs (median 1.40 million, 16 to 24 boids at
    most); in the square, the last well, 2.02 to 3.27 million (median
    2.46 million, 30 to 40 boids at most). Rock Patrol, measured in the
    same way at the same time, did 1.04 to 1.68 million.
- Sky Gallery is the example for a light gun with `sense.js`, and for
  `dodge` of a boid that the person moves: [`sky_gallery.ex`](sky_gallery/sky_gallery.ex).
  The page sends the point of the sight (the input `aim`) at each
  moment, and the boid `sight` goes there: its velocity is its move in
  the last step, so the rule `dodge` of each drone sees where the sight
  goes. A tap (the input `tap`) is a shot: the page gives each shot a
  number, and sends its last 4 shots with each message
  (`{"shots": [[n, x, y], ...]}`), so two shots in one moment are two
  shots. The gun has 6 shots. The phone face down and up again (the
  input `face`), a tap with two fingers, a right click, R or the button B
  of a controller loads it. The rules of each kind of boid
  (`combine => sum`):

  | Boid | Mode | Rules and weights |
  |---|---|---|
  | The sight | | No rule: it is at the point of the aim, and its velocity is its move in the last step (45 at most) |
  | A leader | `cruise` | `arrive` 2 at its next point of the sky (slow radius 10), `wander` 0.6, `dodge` 6 of the group `sight` (radius 9, horizon 1 second), `separation` 1 from the other leaders (radius 10), `contain` 2 |
  | | `call`: a shot scattered its flock | `arrive` 3 at its place (slow radius 6), `dodge` 6, `contain` 2 |
  | | `leave`: after its last point, or at the end of the round | `arrive` 2 at a point out of the box, `wander` 0.3, `dodge` 6 |
  | A drone of a flock | `flock` | `leader` 2.5 with the target `{related, follows}` (distance 3, slow radius 3), `separation` 1.5 (radius 3), `dodge` 6 of the sight (radius 8), `wander` 0.4, `contain` 2. It is 1.25 times as fast as its leader |
  | | `scatter`: a shot at 16 or less, for 0.8 second | `flee` 3 from the point of the shot (radius 20), `separation` 2 (radius 5), `contain` 2 |
  | | `rejoin`: after the scatter, until it is at 8 or less from its leader | `leader` 4 (slow radius 5), `separation` 1.5, `dodge` 6, `contain` 2 |
  | | `lost`: its leader fell, for 5 seconds | `wander` 1.5 (jitter 3), `separation` 1.2, `dodge` 3, `contain` 2. It is 0.6 times as fast |
  | | `leave` | `leader` 2, `arrive` 1 at a point out of the box, `separation` 1 |
  | A racer of a bonus flock | | The first racer: `arrive` 2 at a point past the other side of the box, `dodge` 3 (radius 6). The other racers: `leader` 3 (distance 3), `arrive` 0.5 at that point, `separation` 1.5, `dodge` 3. The speed is 26 |
  | A decoy | | `arrive` 2 with the target `{boid, sight}` (slow radius 8), `wander` 0.5, `separation` 1 from the other decoys. The speed is 7, and the life 5 seconds |

  The weight of `dodge` above is for the first round: it is 6 times the
  alert of the round (1, 1.1, 1.2 and 1.3). The speed of a flock is 8, 9,
  10 and 11.

  The decisions:

  - **The sight is a boid,** so `dodge` of the library reads it as a
    neighbor: its place and its velocity. A sight that waits in the way
    of a flock seldom hits it. In 8 runs, the 5 boids of a flock passed a
    still sight at about 6 on average (5.2 to 7.8), and 4 or 5 of them out
    of the reach of a shot (3). With the weight 0 for `dodge`, they passed
    at about 2 (1.2 to 3.5), the nearest at 0.1 to 1.7. A sight that comes
    fast hits, because a shot is at once.
  - **The page draws the sight** from `scene.sense.aim` at each frame,
    and does not wait for the boid of the sight, which is one moment late.
  - **A shot looks back.** The page draws a drone between the last two
    moments, and its shot goes to the server with the next moment. So a
    shot hits the boid nearest to it on the way of the boid in the last
    `2 * BOIDS_TICK + 50` milliseconds (250 on Workers), at 3 (a drone),
    3.6 (a leader), 2.8 (a racer) or 3.2 (a decoy) at most.
  - **The point of a shot.** On a phone with the motion, a shot goes to
    the sight, where the phone points, and not to the finger. On a
    computer, and on a phone with no motion (the person said no, or the
    phone has no sensors), it goes to the point of the click or of the
    tap, and the sight shows there.
  - **A leader calls its flock.** A shot, a hit or a miss, scatters the
    drones at 16 or less (`flee`). Their leader holds its place (`arrive`
    at its place) and calls them, for 1.2 seconds at least and 4 at most,
    until 3 of 4 are at 9 or less from it. In 6 runs, the drones went from
    7.8 to 12 from the shot in 0.6 second. The call took 1.3 to 1.6
    seconds, and the leader moved 0.8 to 1.1 in that time (it flies 7.8
    in a second). Its drones went from 9 to 11 to 4 to 5 from it. While
    it calls, a leader is an easy target: a miss can be a good shot.
  - **A flock with no leader is lost.** A hit on a leader stops it, and
    the world removes its relations. Its drones scatter, then drift with
    `wander` for 5 seconds, and leave the sky. In 4 runs, a lost drone
    turned 77 to 104 degrees in 3 seconds, and 0 to 22 with no `wander`.
    The last drone of a flock that the gun took all of gives 500 points
    more.
  - **Decoys.** A leader that sees the sight at 14 or less for 0.6
    second asks the director for a decoy: a leader lets one go each 8 to
    4 seconds at most, and the sky has 1 to 4 decoys at one time (by the
    round). A decoy goes to the sight, and does not dodge it.
  - **Face down,** the phone points at the floor: the page does not send
    the aim, and the sight stays. Face up again, the gun loads.
  - **The keys.** R is the key of `face` (`codes: {face: ["KeyR"]}`): press
    R and let go to load the gun. The keys of the scene, Fire (the space
    bar) and Load, are for a controller: A fires at the sight, and B
    loads the gun. The left stick moves the aim (`sense.js`, see
    [The sticks of a controller](#the-sticks-of-a-controller)).
  - **The work of the scene** on the settings of Workers
    (`BOIDS_TICK=100`, one scheduler, a moment for the page at each tick,
    the aim at each moment and a shot each 0.5 second) for 10 seconds:
    in the last round (4 flocks of 6, a bonus flock and decoys, 28 to 31
    boids on average and 36 at most), 2.43 to 2.69 million reductions in
    3 runs; in the first round (12 to 13 boids), 1.03 to 1.10 million.
    Rock Patrol, measured in the same way, does 1.39 to 1.49 million. A
    round has 56 boids at most.
- Bloom Guard is the example for a trackball, a control of an arcade
  machine, with the gestures of `sense.js`, and for swarms that are
  groups: [`bloom_guard.ex`](bloom_guard/bloom_guard.ex). The page shows
  a garden from the side. Swarms of locusts dive from the sky at the five
  flower beds and the two rain barrels on the ground, and the person
  drops showers in their way from a rain cloud. The page sends the way of
  a finger since the start of its drag (`{"roll": [x, y, n]}`, for the
  drag number n), a flick (`{"fling": [vx, vy]}`), the point of the mouse
  (`{"to": [x, y]}`), the push of the arrows or of a stick (`{"push": [x,
  y]}`), the size of the next shower (`{"size": r}`), and a tap
  (`{"rain": r}`, or `{"storm": true}` for two fingers). A director has
  the waves, the swarms, the beds and the barrels that stand, the rain of
  the cloud (100, and 6 more in a second from each barrel that stands)
  and the 3 large showers of a game. The rules of each kind of boid
  (`combine => sum`):

  | Boid | Mode | Rules and weights |
  |---|---|---|
  | The cloud | | `Cloud.steer/3` 1, a rule of its own: the velocity that the trackball wants, in one step. A drag: to the place of the cloud at the start of the drag, plus 1.5 times the drag. A flick: 0.35 times the velocity of the flick (100 at most), then a friction: the speed becomes 1/e of its value in 0.9 second. The arrows and a stick: 110 units in a second each second, 45 at most. The mouse: a mass on a spring (20, with a damping of 7). It bounces on the sides of the field with 0.6 of its speed |
  | A locust | `dive` | `seek` 3 at its bed or its barrel (the middle of it, on the ground), `cohesion` 0.8 with its swarm (radius 10), `separation` 1.6 from all the locusts (radius 2.6). The speed of its wave: 17, 20.5, 24.5, 29.5, 35.5 and 43, with a force of 4 times the speed. It sees 10 units, and searches its neighbors at one step of 2 |
  | | `flee`: a shower scared it, for 1 second | `flee` 4 from the middle of the shower (in its radius and 14 more), `separation` 1.5, `cohesion` 0.5 (radius 10). Speed 4 and 0.6 times the speed of the dive, with a force of 1.8 times that speed: it turns slowly |
  | | `gather`: for 1.5 seconds | `cohesion` 1.2 (radius 20: it sees 20 units in this mode), `arrive` 0.6 at its target (slow radius 6), `separation` 2.5. Speed 0.4 times the speed of the dive, 8 at least |
  | | `leave`: its swarm ate, or the rain washed most of the swarm | `flee` 2 from its target, `separation` 1. Speed 0.8 times the speed of the dive, 12 at least. Its group is `away`, so no shower scares it, and it stops out of the garden |
  | A shower | | No rule: it stays at its place, and grows to its radius in 0.08 second for each unit (a large shower: 20 in 0.6 second). At its first step it sends `scare` to each locust in its radius and 6 more. From its full size, and for 1.4 seconds, it sends `wash` to each locust that it covers fully (the distance and 0.9 is its radius or less) |

  The decisions:

  - **The trackball is on the server.** The cloud is a boid, and its
    inertia is its rule, not a drawing of the page: on Workers (a moment
    each 100 ms) the page draws the cloud between two moments. A drag
    sends its way since its start, not the change of each moment: the
    layer sends the values of the page again when one of them changes
    (the size), and the same way gives the same place.
  - **A finger on the field catches the ball.** A drag starts from the
    place where the cloud is, and the cloud stops when the finger stops:
    only a flick lets it glide. A tap does not stop the cloud, so the
    person can drop showers while it glides. In the check of the page on
    a phone (a moment each 100 ms), a flick of the finger gave the cloud
    43 to 62 units in a second (3 runs), and it went 42 units and stopped.
  - **On a computer, the mouse is a place:** the cloud is a mass on a
    spring to the point of the mouse, so it comes with inertia, 40 units
    in less than a second (a test measures it). A softer spring (10, with
    a damping of 4.4) took about a second: too slow for a swarm that
    comes down in 3 seconds. A fast drag and a release throws the cloud, and
    it does not go back to the mouse until the mouse moves. The arrows
    and the left stick of a controller push it. The keys of the scene,
    Shower (the space bar) and Large shower (B), are for a controller: A
    and B.
  - **No motion of the phone.** The arrows and the stick come from the
    input `tilt` of `sense.js`, which also reads the motion of a phone.
    For this game, `sense.js` got three small changes: the option
    `motion: false` (the tilt with no motion, and no button for the
    permission on iOS), Shift and a click as a tap of two fingers, and the
    wheel alone as a pinch in a game with no heading.
  - **A swarm is a group** (`{swarm, N}`), so `cohesion` sees only the
    locusts of its swarm: two swarms to one bed stay two swarms, and
    `separation` sees all the locusts. A shower scares the locusts, and
    does not scare a swarm: the locusts that it reaches fly away, and
    the others go on.
  - **The swarms dive, faster in each wave.** A swarm comes from over the
    top of the field, at most 50 units to a side of its target, and
    `seek` takes it straight to the target. `cohesion` and `separation`
    steer too, so a swarm flies at about two thirds of its speed. From
    the top to the middle bed (`BOIDS_TICK=100`, 3 runs): 7.0 to 7.3
    seconds in the first wave (8.1 to 8.3 at a slope of 50 units), 5.9
    to 6.1, 5.0 to 5.4, 4.2 to 4.3, 3.7, and 3.1 to 3.3 seconds in the
    last wave (3.4 or 3.5 at a slope).
  - **Drop a shower in the way of a swarm.** A shower scares the locusts
    in its radius and 6 more at its start, and washes only from its full
    size. So a shower on a fast swarm scatters it, and a shower in its
    way, a little farther than that, is full when the swarm flies into
    it. A swarm of 8 that dives straight down at the middle bed, and a
    shower that starts when the middle of the swarm is 0, 8, 16 or 24
    units over it (3 runs; the locusts washed, and "lost" when the swarm
    ate the bed):

    | Shower | First wave (17): 0 | 8 | 16 | 24 | Last wave (43): 0 | 8 | 16 | 24 |
    |---|---|---|---|---|---|---|---|---|
    | 5 | 1 to 2 | 1 to 2 | 6 or 7 | 5 to 7 | 0, lost | 4 or 5 | 6 or 7 | 6 or 7 |
    | 8 | 1 to 3 | 3 to 6 | 6 or 7 | 6 or 7 | 0, lost | 0 to 2 (1 lost) | 5 or 6 | 6 to 8 |
    | 14 | 3 to 5 | 6 to 8 | 0 to 4 | 8 | 0, lost | 0 to 2 | 2 to 6 | 7 |
    | large | 8 | 8 | 8 | 0 | 5 to 8 (2 lost) | 8 | 8 | 4 to 7 |

    A shower of 14 that starts 16 units in front of a swarm scares it
    away (its radius and 6 more is 20), and the swarm comes back after
    the shower. A shower takes rain about its area (4 and r² / 8: 7 for
    5, 12 for 8, 28.5 for 14).
  - **A large shower grows fast** (0.6 second), so it washes a fast swarm
    in its middle too. With 1 second, it washed no locust of a swarm of
    the last wave in its middle, and the swarm ate the bed.
  - **A locust turns slowly in a flight** (a force of 1.8 times its
    speed): a locust near the middle of a shower does not fly out of it
    in time.
  - **A swarm that the rain washed down to a third gives up**, and its
    last locusts leave. With no such rule, the one or two locusts that a
    good shower left formed a swarm again, and one locust ate a bed.
  - **The rules, measured** (`bloom_guard_test.exs` checks each one):
    the dive with `seek` (above). Swarms of 9 that start 6 units apart
    and dive at a far point (3 worlds, 10 moments, 3 runs): their spread
    is 2.8 or 2.9 with `cohesion` and 5.3 or 5.4 without; the nearest
    two are 1.8 to 2.0 apart with `separation`, and 0.1 without. A scare
    3 units to the side of a swarm of 7 that dives: the locusts go from 3
    to 8.6 to 9.0 units to the side in 0.9 second (`flee`; with no
    scare, they dive straight down), their spread goes from 5.3 to 5.7
    to 2.7 to 3.0 while they form again (`cohesion`, `arrive`), and they
    dive again and reach their bed 6.8 seconds after the scare (4 runs).
  - **A chain.** A locust keeps the showers that scared it since it last
    dived. A shower that washes it while another shower scared it is a
    chain: 20 points, and not 10.
  - **The beds and the barrels.** A bed that a swarm reaches is lost at
    once, for all the game, and the swarm flies away. A barrel that a
    swarm reaches is empty until the next wave, and the cloud gets 6 less
    rain in a second. The swarms to a lost bed or barrel go to the
    nearest one that stands. After a wave, each bed in bloom gives 100
    points. With no player, the game was lost in wave 2 after 53 to 56
    seconds. A bot that sends the mouse 24 units in front of the lowest
    swarm, drops a shower of 8 when the cloud is in its way, and a large
    shower for a swarm near the ground, won the 6 waves in 142 seconds,
    with 3 beds in bloom and 5,240 points.
  - **The limit of the boids.** A swarm comes only when the garden has
    room for it: 50 locusts at most. With the cloud and the showers, a
    scene has about 56 boids at most.
  - **The work of the scene** on the settings of Workers
    (`BOIDS_TICK=100`, one scheduler, a moment for the page at each
    tick) for 10 seconds, 3 runs each. With the bot: the first wave 0.53
    to 0.58 million reductions (9 or 10 boids, 7.5 to 7.7 KB/s of
    moments), and the last wave 0.80 to 1.16 million (14 to 23 boids,
    8.3 to 9.8 KB/s). The heaviest case, 49 locusts at one time (7 swarms
    of 7 that come each 0.3 second) and a shower on a swarm each 1.5
    seconds, so the swarms scatter and form again: 3.46 to 3.86 million
    (45 to 52 boids, 16.7 to 18.7 KB/s), about 72,000 for each boid, as
    Ark Arena. The last wave with no player: 1.0 million (26 to 29
    boids), because the swarms eat the beds fast. Rock Patrol, measured
    in the same way, did 1.47 million.
  - **On a phone in portrait**, the world turns as in all the games: the
    ground is at the right of the screen, and the swarms dive from the
    left.
- Flock Wall is the example for the tilt and the gestures of a phone
  (see [Gestures and motion](#gestures-and-motion)), and for a formation
  that keeps its shape when it loses boids:
  [`flock_wall.ex`](flock_wall/flock_wall.ex). The rules of each kind of
  boid (`combine => sum`):

  | Boid | Mode | Rules and weights |
  |---|---|---|
  | A bird of the wall | `hold`, `back` | `arrive` 3 at its place (slow radius 6), `separation` 1 (radius 2.6). The place moves with the wall, and the target of `arrive` is the place 0.2 seconds later. Speed 30 |
  | | `scatter`: 0.9 seconds after a hit on a bird 9 or less from it | `flee` 3 from the point where the ball touched the bird (radius 14), `separation` 2.5 (radius 6), `alignment` 1 and `cohesion` 0.4 (radius 9), `contain` 2 (margin 6). Speed 34 |
  | | `away`: the ball hit it two times | `flee` 3 from the point of the hit, `separation` 1 from the other birds that fly away. It stops out of the box |
  | The paddle | | `arrive` at the place of the person, on the ground, with the weight 1 / step and the slow radius 130 × step (a step is 0.05 or 0.1 second). Speed 130 |
  | The ball | | `Ball.curve/3` 1, a rule of its own: the spin times the velocity turned by 90 degrees, a force across the way. Speed 60, 64, 68 and 72 in the four levels |

  The decisions:

  - **The tilt gives a place, as the knob of a paddle.** The place of
    the paddle is 80 + 92 × the tilt (a full tilt of 25 degrees is a
    little more than the side), and the mouse gives the place under it.
    A tilt as a speed is slow to turn back, and a ball is fast. The keys
    and the left stick of a controller go back to 0 when the person lets
    go, so they give a speed (100 units in a second): the page reads
    `tilt.from` of `sense.js`. A phone with no motion (no sensors, or a
    "no" on iOS): the paddle goes to the finger on the field.
  - **On a phone in landscape,** the paddle is at the bottom of the
    screen, and the tilt across the screen (level is 0, with no
    calibration) moves it. In portrait the world turns: the paddle is
    along the long side of the screen, and the tilt along the screen
    moves it. Its 0 is the first reading; the button "Reset the tilt"
    makes the pose now the 0.
  - **The spin is a swipe at the time of the bounce:** 0.45 seconds
    before the ball meets the paddle (or a launch), or 0.3 seconds after.
    A flick ends when the finger goes up, and its message goes with the
    next moment. The speed of the swipe along the ground gives a spin of
    -1 to 1, and a spin of 1 turns the ball 1.5 radians in a second,
    less with the time (to 1/e in 1.2 seconds). In the tests, the ball
    turns 0.54 to 0.61 radians in 0.5 seconds. A hit of a ball that
    curves gives two times more points. On a computer, a fast drag is a
    swipe, and Z and X curve the ball too.
  - **The wall closes its gaps.** A wall of N birds has the first N
    places of its shape. The first places are the front line and the
    outer rings, and the last places are the back and the middle. One
    second after the first hit of a group of hits, the director gives
    places again: a bird that did not scatter keeps its place, and the
    scattered birds and a bird out of the first N places take the free
    places, the nearest pair first. So a bird of the back flies to the
    gap of a bird that flew away, and the wall keeps its outline and its
    front, and becomes thin from the back. In a first version, the
    middle of a shape came first: the wall became narrow from its ends,
    and the ball missed it more often.
  - **The weight of the paddle is 1 / step.** The force of a rule changes
    the velocity by the force times the time of the step. With the
    weight 1, the paddle took 0.9 seconds to its full speed, and a
    program that aims lost its 3 balls in 15 seconds. With 1 / step, it comes
    to its place in one or two steps (40 units in 0.36 seconds).
  - **The ball checks all of its way in a step:** the first touch of a
    circle of a bird (the radius 2.3 + 1.2), the top of the paddle, or a
    side of the box. It bounces there, and goes on in its new direction
    for the rest of the step. After a bounce, the part of the speed up
    or down is 0.3 or more, and the paddle adds a random angle of 2.4
    degrees at most: with no random part, a player that aims well made
    the same loop for 80 seconds. The middle of the paddle sends the
    ball up, and an end at 60 degrees.
  - **The scatter:** in the tests, the scattered birds go from 8.3 to
    19.4 to 20.0 units from the bird of the hit in 0.64 seconds, and the
    closest two stay 3.5 or more apart (4.5 or more in 4 runs of a check
    with 8 birds). With `alignment` and `cohesion`, the order of their
    directions (the length of the mean direction) is 0.80 to 0.81, and
    their spread (the mean distance to the nearest bird) is 6.8 to 7.0;
    with no such rules, 0.66 to 0.68 and 8.0 to 8.4.
  - **A level is about 1.5 to 2 minutes** for a player that aims at the
    middle of the wall: a program that does it cleared the first level
    in 92 seconds and the third in 103, with no ball lost.
  - **The work of the scene** on the settings of Workers (`BOIDS_TICK=100`,
    one moment for the page at each tick, and a player that moves the
    paddle at each tick) for 10 seconds: the first wall (24 birds, 26
    boids) 2.10 to 2.15 million reductions, and the last wall (38 birds,
    40 boids at most) 3.6 to 3.7 million. The moments are 9.5 KB/s and
    13.5 KB/s. A bird does about 850 reductions in a step. The birds
    search their neighbors at one step of 2, and give `arrive` a new
    target only when their place moved 0.25 or more: a change of the
    rules is about a third of a step, because the library checks the
    rules. Rock Patrol, measured in the same way, does 0.94 to 1.53
    million, and Swoop Wing at its start 1.12 million.
- Swarm Table is the example for a boid with a physics of its own, and
  for the controls of a phone: [`swarm_table.ex`](swarm_table/swarm_table.ex).
  Up the table is +x of the world, so on a phone in portrait the table is
  upright; on a computer it lies on its side. The rules of each kind of
  boid (`combine => sum`):

  | Boid | Mode | Rules and weights |
  |---|---|---|
  | The ball | `play` | `Ball.slope/3` 1, a rule of its own: 40 units in a second for each second, down the table. Top speed 120. Then `handle_act/1` puts the ball on its true way (`Table.travel/6`) |
  | | `ready`, `gone` | No rule: the ball stays on the plunger, or it is not on the table |
  | A flipper | | No rule: it stays at its pivot, and its angle comes from the times of the presses (`Flip`): up at 15 radians in a second, down at 9 |
  | The plunger | | No rule: the pull moves it down the lane |
  | A wasp | `home` | `wander` 1.2, `arrive` 0.8 at the nest (slow radius 7), `cohesion` 0.5 (its own swarm: the group `{wasps, N}`), `separation` 1.2 (radius 1.8), `flee` 5 of `{group, ball}` (radius 9). Speed 6 |
  | | `scatter`: the ball struck it, or hit its nest | `flee` 3 of the point of the hit, `separation` 1 (radius 2.5), `wander` 0.6, `contain` 2 in the playfield. Speed 16, for 1.5 to 2.5 seconds |
  | | `build`: after a scatter, or 9 or more from its nest | `arrive` 2.5 at the nest (slow radius 6), `cohesion` 1, `flee` 5 of the ball. Speed 10. At 3.5 or less from the nest, it is `home` again |

  The decisions:

  - **The library moves the ball with its rule, and the ball corrects the
    way.** At each step the library gives the ball the velocity of the
    slope, and moves it. Then `handle_act/1` moves the ball again from
    the start of the step, along the walls, the bumpers and the flippers,
    with that velocity. The way has parts: each part moves the ball, and
    the face of a flipper that turns, by less than 0.45 of the radius of
    the ball (0.72 units). So a fast ball (12 units in a step of 100 ms)
    touches each wall on its way, as the shots of Swoop Wing do. At a
    contact the ball goes back out of the wall to the side where it came
    from, and bounces: 0.45 for a wall, 0.5 and a kick of 24 for a sling,
    0.6 and a kick of 26 for a bumper, 0.3 for a flipper with the velocity
    of its face. A test sends the ball from 400 random points of the
    table in 4 random directions at the top speed, with a step of 100 ms:
    it never goes through a wall, a bumper or a flipper. A gate lets the
    ball out of the lane of the plunger, and not back.
  - **A press has a time on the server.** The page sends each press of a
    flipper at once, as a key (`scene.hold`), and not with the next moment
    (`scene.sense.post`): the next moment can be 100 ms later. The director
    gives the press the time of the server, and sends it to the flipper
    and to the ball. The angle of a flipper is a function of the times,
    so the ball finds the flipper at each part of its step, also for a
    press in the middle of a step. The page draws a press at once too,
    before the moment of the server shows it.
  - **The controls of `sense.js`.** `press`: the half of the table with
    the point of the press (a finger or the mouse) is its flipper, or the
    key (Z and Left Shift, M and Right Shift). Each finger counts, so two
    thumbs hold the two flippers, and one thumb that goes up lowers only
    its flipper. `pull`: the strength of the part of the pull down the
    table (to the drain); the down arrow pulls with no direction. A pull
    is also a press, so a flipper goes up during the pull: that does
    nothing while the ball is on the plunger. `shake`: a nudge of that
    strength, a push of the ball up the table. A nudge of 0.9 or more, or
    the third nudge in 4 seconds, is a tilt: the flippers stop until the
    ball drains, and the ball scores nothing. The posts of the sense go at
    most one for each moment. A controller: the d-pad for the flippers
    (the actions with the codes of the left and right arrows), A to launch
    (hold it and let go: the pull grows for one second), and B to nudge.
    These actions have `phone: false`: on a phone the gestures do it.
  - **The nests.** A nest is built when half of its wasps or more are at
    home 5.5 or less from it; the page draws a cell for each one. The ball
    hits a nest when its way goes 6 or less from the middle of a built
    nest (the edge of the drawn nest): 250 points times the multiplier,
    and the swarm scatters. The third hit opens the nest: 2,000 points, and
    the multiplier goes up by one. A wasp on the way of the ball (2.5 or
    less) that is not in a scatter: 10 points times the multiplier. A slow
    ball finds no wasps, because they flee it. The three lanes at the top
    also make the multiplier go up. The three open nests win, with 1,000
    points for each ball that is left. A ball that drains in the 8 seconds
    after its launch comes back, one time for each ball.
  - **In the mode `build`, a wasp has no `separation`.** With it, two wasps
    that came back side by side could stop far from the nest: separation
    pushed each one back as much as arrive pulled it. The test measures it:
    after a scatter, each wasp is nearer to its nest. After a hit, the nest
    is built again in 5.5 to 6.2 seconds (6 runs with `BOIDS_TICK=100`): a
    second hit needs that time.
  - **The balance.** A bot that presses a flipper when the ball comes near
    it, and that does not aim or nudge, won 2 games of 3 in about 2.5
    minutes, and lost one with 2 nests open.
  - **The work of the scene** on the settings of Workers (`BOIDS_TICK=100`,
    one scheduler, a moment for the page at each tick, a ball in play all
    the time and a bot on the flippers) for 10 seconds: 3.83 to 3.91
    million reductions in 5 runs (median 3.90 million), with 40 boids. The
    wasps do 3.0 million of them (about 830 for a wasp in a step, as a
    swift of Swoop Wing), and the ball 0.27 million. With 14 wasps in each
    swarm in place of 12, the scene did 4.6 to 4.7 million. The moments
    are 13.5 KB/s.

## The limit of the scenes

All the scenes use the processor of one VM, so the site shows
`BOIDS_SCENES` scenes at one time (4 on Workers). A scene keeps its
place only while its visitor sees the page:

- **The visitor leaves the page or hides it**: another address, another
  tab or app, a phone that locks, or a page that goes into the
  back-forward cache of the browser. The page sends `{"bye": true}` and
  closes its socket (code 1000). The server stops the scene at once, and
  its place is free.
- **The visitor comes back**: the page shows again, or the browser shows
  it from its back-forward cache. The page connects again, and a new
  scene starts: its note is "The scene started again" for 5 seconds. A
  game starts again from its start, because the server keeps nothing of
  a scene that stopped. A page that sends a definition (the playground,
  Flock Lab) sends it again when it connects.
- **A page that is gone sends no `bye`**: a page that is frozen, or a
  network that stops with no close. The page sends a ping each 10
  seconds, and the server closes a socket that sends nothing for 27
  seconds (`idle_timeout` of the socket). Cowboy checks this time in 10
  steps, so the socket closes 27 to 30 seconds after its last message:
  the scene of a page that is gone stops in 30 seconds at most. A page
  that shows, with no key or touch, keeps its scene: the ping keeps it.
- **All the scenes are in use**: the page shows "All 4 scenes are in
  use. You are number 1 in the line. Your scene starts when a scene is
  free." The socket stays open, and the page waits in the line of the
  server ([`line.ex`](lib/boids_examples/line.ex)): first in, first out.
  When a scene stops, the first page of the line gets its place at once,
  and the other pages get their new numbers. A page that waits and is
  hidden leaves the line. When it shows again, it goes to the end of the
  line.
- **The home page does not wait in the line.** Its text reads well with
  no scene, so it takes a scene only when one is free and no visitor
  waits (`take/0` of the line, and `line/0` of its scene). Else it gets
  "All 4 scenes are in use." at once, its words stay at their places,
  and it asks again each 30 seconds. So a visitor of a game never waits
  for the home page.
- A new definition of the playground or of Flock Lab keeps the place of
  the scene before it, also when other pages wait.
- A page that cannot connect tries again 3 times, then each 10 seconds
  while it shows.

The page does not send `{"again": true}` each 10 seconds: the line is
better, and it is simple (one process with the places and a list of the
pages that wait). A page gets a free scene at once, and not 10 seconds
later. The first page that waited gets it, and not the page that asked at
the correct time. The server does no work for a page that waits.

On Workers, the Durable Object accepts 16 WebSockets at one time
(`BEAM_MAX_WEBSOCKETS` in [`wrangler.jsonc`](../wrangler.jsonc)): 4 scenes
and 12 pages in the line. One more page gets no connection, and tries
again each 10 seconds. The pages of a shared world (below) count in
these 16 WebSockets, each with its own socket.

## A world that the visitors share

A scene has one visitor, but a scene with `shared/0` (true) is one world
for all the visitors of its page:
[`BoidsExamples.World`](lib/boids_examples/world.ex). Crab Crossing is
such a scene: a race with 6 crabs at most.

- **One place of the line.** The first visitor starts the world, and the
  world takes one place of the line for all its visitors. When all the
  places are in use, the world waits in the line, and all its visitors
  wait with it: each one gets the text of the line. When the world gets
  its place, its visitors join it at once.
- **The last visitor stops it.** A visitor that leaves the page, hides
  it, or loses its connection goes from the world: its crab goes too.
  After the last visitor, the world stops, and its place is free.
- **The key `player`.** The scene that a visitor gets has the key
  `player`, the process of its socket. So `look/2` draws the crab of the
  visitor as "you", `more/2` gives the readings of that visitor, and
  `input/2` moves only the crab of that visitor. The callbacks `join/2`
  and `leave/2` tell the module that a visitor comes or goes.
- **Each message is checked.** A shared scene gets each message of its
  page, also a text that is not JSON. Crab Crossing takes only `{"keys":
  [NAME]}` with the names `up`, `down`, `left` and `right` (4 at most,
  each one time), and `{"ping": 1}`. A page sends at most one message for
  each moment: each moment adds one message to a reserve of 10, and each
  message takes one, so fast keys are not a problem. A bad message
  changes nothing: `input/2` gives `{:close, TEXT}`, and the socket
  closes with the code 1008.
- **The moments.** The socket of each visitor makes its own moments, as
  for the other scenes: a moment has "you" and the readings of its
  visitor. The work of the race for 10 seconds (`BOIDS_TICK=100`, one
  scheduler, the median of 3 runs, each visitor holds a key): 1 visitor
  (60 fish and 3 crabs) does 5.6 million reductions, and 6 visitors (60
  fish and 6 crabs) do 9.0 million, with 19 to 20 KB/s of moments for
  each page. 6 scenes of one visitor would take 6 places of the line.

**On GitHub Pages**, each visitor has a VM in the browser, so a world in
that VM has one visitor. The page of Crab Crossing connects to the world
of the site on Workers, `wss://boids.mkfifo.workers.dev/ws/crab-crossing`,
so that the visitors of the two sites race each other:

- **The origin.** A WebSocket has no CORS. The Worker gives the app the
  `Origin` of a page of another site as it is, and Cowboy does not check
  it. An upgrade to the site on Workers with the `Origin`
  `https://sntran.github.io` got 101, then the code 1008 of the app for
  a scene that does not exist ("no such scene"): the site accepts a
  socket from GitHub Pages, and that check took no place of a scene.
- **The frame.** The shim of the frame of beam.com takes only a socket
  to the host of the frame to the VM of the browser. A socket to another
  host is a real WebSocket.
- **The base path.** A page knows that it is on GitHub Pages when the
  address of `scene.js` has a prefix (`/boids/app/assets/scene.js`, from
  `BEAM_BASE_PATH`). Only then it gives `server` to `Boids.scene`. The
  path of the socket on Workers has no prefix.
- **A fallback.** When the world on Workers does not answer 2 times (no
  connection, or the code 1008), the page connects to the VM of the
  browser: the visitor races 2 crabs of the computer, and the page shows
  the link "Race other people" to the site on Workers.

A check in Chromium gave a page of another origin, with the base path, a
socket to the site of the computer: it joined the same world as a page
of that site (Chromium has a check of the local network that blocks
this between a page of the internet and a computer; the check was off
for this test, and it does not apply between GitHub Pages and Workers).
With a world that did not answer, the page raced in its own world, with
the link.

## The documentation on the site

The home page is the README of the repository, and each file
`docs/NAME.md` is the page `/docs/NAME`
([`docs.ex`](lib/boids_examples/docs.ex)). So the documentation of the
library has one source: GitHub, HexDocs and the site show the same
files.

- **Markdown to HTML when the app compiles.**
  [`markdown.ex`](lib/boids_examples/markdown.ex) reads the files with
  Earmark, a Hex package in pure Elixir, and writes the HTML. Earmark is
  a dependency with `runtime: false`: the release (`app.com`) has the
  HTML, and not Earmark and not the Markdown. The app needs no file of
  the root at run time, also in WebAssembly. The files are
  `@external_resource`: a change of the README or of a page compiles the
  pages again, and a new file of `docs/` too.
- **The links.** A link to `README.md` goes to `/`, and a link to
  `docs/NAME.md` (from `docs/`, also `NAME.md`) goes to `/docs/NAME`,
  with its anchor. A link to another file of the repository (the
  CHANGELOG, this file, `src/...`) goes to its page on GitHub. Each
  heading gets an `id` as on GitHub, so the same links work on GitHub
  and on the site. A test checks each link and each anchor of the pages.
- **The HTML comes from this app.** The app writes each tag, and escapes
  each text and each value of an attribute: a page has no HTML of its
  Markdown. (Earmark 1.4.50 has an advisory for HTML attributes, and the
  app does not use the HTML of Earmark.)
- **The order of the pages** of `/docs` is the order of the list of the
  documentation in the README.
- A table scrolls on a small screen, and a page of `docs/` has the list
  of the pages beside it (below it on a phone).
- Each page goes through `BoidsExamples.Page.html/1`, for the base path
  of the static site.

## The home page

The home page is the README of the repository
([`index.html`](priv/index.html) is its template). All its text, but the
navigation, the tables and the blocks of code, is boids: each word of
the text is a boid of the scene `words`
([`words.ex`](lib/boids_examples/scenes/words.ex)). A hawk hunts the
words, and a click or a tap scares them. When the danger goes, each
word goes back to its exact place, and the page is a normal page again.
The hawk follows the cursor, and flies around the blocks of code and
the table of the rules. Each row of the table of the rules acts out its
rule (see [The table of the rules](#the-table-of-the-rules)).

- **The parts of the README.** A heading is a `title`, a paragraph is
  `prose`, and an item of a list is a `note` (an item with a block of
  code in it is not a note, and its paragraph is prose). A table and a block of code stay still: in a part that
  scrolls on a phone, a word that flies goes out of its view, a table
  reads well with no motion, and the long lines of a block of code made
  the motion look odd. The table of the rules is `rules`: its rows act
  out their rules. The control "Still text" is after the first
  paragraph of the README.
- **The size of the README.** The README has 770 words in 36 sections
  (61 groups); 117 of the words are in the descriptions of the 16 rows
  of the table of the rules. Its definition is 29,099 bytes on a
  computer of 1280 pixels (with the rectangles of 6 blocks; 24,053 with
  no table and no blocks). With the
  words of its code, it was more than the largest message of a socket
  before (32 KB), so the socket of the scene `words` takes a message of
  256 KB at most (32 KB for the other scenes). The scene takes 3,000
  words at most, a page of 5,000 units at most (a phone: 662 units),
  1,000 sections, 10,000 groups, 100 rows of the rules and 200 blocks.

- **The text stays text.** [`words.js`](priv/assets/words.js) puts each
  word in a `<span>` when the page starts: a screen reader, a search
  engine and a copy get the text, and the HTML file has the plain text.
  A code in a sentence keeps its font and its color, and a title its size.
  The page moves each span with a CSS transform, from the moments of the
  scene and the interpolation of `scene.js` (the option `show` of
  `Boids.scene`, with no canvas). A word that flies tilts with its
  direction, 20 degrees at most. A word at 2 pixels or less from its
  place shows exactly at its place, so the text does not shake.
- **The page is the world.** After its fonts, the page measures the
  place of each word, and sends the places as the definition of the
  scene: one unit of the world is 8 pixels of the page, and y goes down.
  The box of the world is the width of the window and the height of the
  page: x starts at the left side of the window. The key `page` of the
  definition has the x of the sides of the page (the column of 1,120
  pixels at most): the words stay in the page (the rule `contain`, with
  these bounds), and the hawk flies also in the margins at the sides of
  the page. On a phone, the page is the width of the window. A resize
  that changes the places sends them again, and starts a new scene.
- **Only the part on the screen moves.** Each part of the page with
  `data-flock` is a section: a title, a paragraph, a note, the table of
  the rules, the footer. The page watches the sections (an
  `IntersectionObserver`, with a quarter of the screen above and below
  it), and sends `{"sections": [N], "view": [TOP, BOTTOM]}` when they
  change. The scene starts the boids of a section that comes, and stops
  the boids of a section that goes. A section with no boids shows its
  text still, at its place. The scene has 240 boids of words at most:
  the sections nearest to the view get boids first, and the sections
  after that number stay still (see the numbers below). At the end of
  the README, the footer has boids, and the long list of the pages above
  it can stay still. The hawk hunts and rests in the view.
- **The hawk** hunts while it has energy: about 5 seconds near the
  words (its flight to the words is free), then a rest of about 30
  seconds at the place of the view that is farthest from the words, at
  a side. The words do not fear a hawk that rests. A word flies when a
  hawk that hunts is at 9 units (72 pixels) or less, and goes back about
  1 second after the danger. So the text is formed most of the time: in
  105 seconds at the top of the page with no touch, 95 % of the words
  were at their places on average, and all the words 55 % of the time
  (on a computer and on a phone).
- **The blocks.** The hawk does not fly in a block of code or in the
  table of the rules ([`blocks.ex`](lib/boids_examples/scenes/blocks.ex)).
  The definition has the rectangle of each one (`"blocks": [[X0, Y0,
  X1, Y1]]`), and the scene adds a margin of 3 units. A grid of the page
  (cells of 2 units) has the blocks blocked, and the hawk has
  the option `grid` with it: no force can move it into a block, as the library tells
  for the walls of a world. The rule `walls` turns it away 4 units
  before a block, as `contain` turns it away from the side of the view.
  The hawk takes only a word and a place of rest that it can reach. A
  block with 10 units of room or more at a side (on a computer, the
  text column leaves about 35 units at its right) has a way around it:
  the hawk flies to the corner of the block (or along that room, when
  it is already in it), and to its target on the other side. On a
  phone, the blocks are the width of the page: the hawk stays on its
  side of a block, and when the view is all on the other side, the hawk,
  then out of the view, goes to that side at once.
- **The cursor.** When the mouse moves on the page or in its margins,
  out of the blocks, the page sends `{"cursor": [X, Y]}` at most once
  for each moment. The
  cursor wakes the hawk: it follows the cursor with the rule `arrive`
  (at 24 units a second, around the blocks), and the words near it fly,
  as from a hawk that hunts. After 3 seconds with no move, the hawk
  flies on its own again (autopilot). In a block, or out of the window,
  the page sends `{"cursor": null}`: the autopilot comes at once. A
  cursor in a block, or on the other side of a block with no way around
  it, changes nothing. The hawk is a canvas of the body, not of the
  page, so it shows in the margins too. At a side of the window, the
  hawk is as near to the cursor as its size lets it: the rule `walls`
  turns it away from the edge of the grid at 4 units (32 pixels), and
  its canvas stays in the window. Before, the box of the world was the
  page: the page sent no cursor in the margins, and the hawk stopped
  about 5 units (40 pixels) from the side of the page.
- **A touch.** A click or a tap on the text, not on a link, a button or
  the navigation, sends `{"scare": [X, Y]}`. The scene puts a boid of
  the group `hands` at the point for 1 second, and the words at 8 units
  (64 pixels) or less fly, as from the hawk. The hawk also flies to the
  point, as to a cursor: a phone has no cursor, and a finger that moves
  scrolls the page, so a tap is its cursor. The page does not stop the
  scroll of a touch. A tap on a block of code scares no word.
- **No scene.** With no connection, all the scenes in use, or
  `prefers-reduced-motion`, the words stay at their places, and no row
  of the table of the rules plays. The button
  "Still text" stops the scene, and the page keeps that choice in the
  browser. To stop its scene, the page sends `{"scene": null}`: the
  server stops the scene, and starts no other one. The scene counts in
  `BOIDS_SCENES`, as the scene of a game, and it stops when no section
  is on the screen. It does not wait in the line of the visitors: when
  all the scenes are in use, or a visitor waits, the page asks again
  each 30 seconds (see "The limit of the scenes").
- **A word at its place costs little.** It sees no neighbor
  (`perception` 0), and it has one rule: `arrive` to its place, with a
  weight that gives 0.8 of the wanted velocity in one step, for each
  length of step (`Word.back/3`). So it stops at its place and does not
  go past it, also when a step comes late. It reads the rows of the hawk
  and of the hand to know when to fly.

Each kind of text (the value of `data-flock`) has its behavior, and
shows another part of the library:

| Kind | When the danger comes near | What it shows |
|---|---|---|
| `title` (a heading) | Each word flies away on its own path. Heavy: it flies only when the danger is at 5 units (9 for prose), at 6 units a second (13 for prose), with the weight 1.5 for `evade` (3 for prose), and it goes back 0.3 second after the danger (0.8 for prose). | `max_speed`, the weight of a rule |
| `prose` (`p`, the footer; an inline code or a link is with its sentence) | Each word flies away on its own path, away from the danger and from the words near it, and the words of a sentence scatter. | `evade`, `separation`, `wander` |
| `note` (an item of a list) | As prose, at 10 units a second, and it goes back 1 second after the danger. | the same rules, with other options |

**Each word on its own.** A word that flies has these rules, in this
order (`combine: priority`, so the first rules get the force first):

| Rule | Weight | Options | Why |
|---|---|---|---|
| `contain` | 4 | the page (`bounds`), `margin` 2 | the word stays in the page |
| `evade` of the hawk | 3 (1.5 for a title) | `radius` 9 (5 for a title) | away from the hawk, from where the word is |
| `evade` of the hand | 3 (1.5 for a title) | `radius` 8 | away from a click or a tap |
| `separation` | 2 | `radius` 3, `groups` `same` | away from the other words that fly (all of them are in the group `flies`): the words spread |
| `wander` | 0.6 | | two words side by side do not take the same path |
| `arrive` to its place | 0.4 | `slow_radius` 4 | the word stays near its place |

No word flies as a group: no `alignment`, no `cohesion`, no leader and
no relation. When the danger is gone, each word goes back to its own
place with `arrive` (`Word.back/3`), on its own path, and the sentence
forms again: the words do not wait for each other. In a scare at the
middle of a sentence of 16 words (and of a note), the 8 words near it
scatter: the length of the mean of their unit headings is 0.1 (1 is
one direction for all; the flock of before, with `alignment`,
`cohesion` and a leader for a note, gave 1.0), and their mean distance
from each other becomes 2.7 times its value at rest. Each word is at
its place again, to 0.5 units, about 4 seconds after the scare
(`test/scenes_test.exs`).

The decisions:

- Words, not letters: a word keeps its meaning while it flies, and
  letters are about 5 times more boids.
- The footer is prose: it is sentences, as a paragraph.
- The words scatter one by one. Before, the words of a sentence flocked
  (`alignment`, `cohesion`), and each word of a note kept its place near
  the first word of the note (a relation `follows`): the sentences and
  the notes flew as groups, and the groups passed over each other.
- The code wraps on the home page (`white-space: pre-wrap`), and its
  block has no scroll: a phone shows all of the code.
- The blocks of code have no boids. Their tokens flew as chains (the
  rule `leader`), and the long lines of the README made long chains that
  looked odd. So the sections of code do not count in the limit of 240
  boids, and the hawk flies around the blocks.
- The hawk follows the cursor with `arrive`, and not with `pursue`: it
  stops at a cursor that stops, and the cursor needs no velocity.
- The way around a block is a column in the room at its side, and not a
  field of directions (`boids_field`): a field for each new point of the
  cursor costs too much for the VM of the site. On a phone there is no
  such room, so the hawk stays on its side of a block, and goes to the
  other side only while nobody sees it.

The work of the scene, for 10 seconds with a hunt of the hawk, against
the scenes of the site before it (`BOIDS_TICK=100`, one scheduler,
Erlang/OTP 29 with its JIT, on a computer of the development; the
median of 3 runs, with a moment for the page at each tick):

| Scene | Boids | Reductions | Milliseconds of the processor | Moments to the page |
|---|---|---|---|---|
| The flock of the first home page | 61 | 6.2 million | 1,080 to 1,180 | 16 KB/s |
| Rock Patrol | 13 to 21 | 1.0 to 1.6 million | 380 to 520 | 5 KB/s |
| The words: a phone at the top of the page (160 words) | 161 | 7.0 million | 1,040 to 1,620 | 43 KB/s |
| The words: a computer at the top of the page (240 words) | 241 | 9.9 million | 1,300 to 1,940 | 65 KB/s |
| The words: 294 words | 295 | 11.9 million | | 80 KB/s |
| The words: all the page (336 words) | 337 | 13.6 million | | 91 KB/s |

Other programs ran on the computer at the same time, so the time of the
processor changes from run to run; the reductions do not. The
reductions grow with the boids: about 40,000 for each boid of a word in
10 seconds. With 240 boids, the work is 1.6 times the work of the flock
of the first home page; with 300 boids, 1.9 times; with all the page,
2.2 times. So the scene has 240 boids at most. These numbers are of the
first page of words (336 words); the README has more words, but the
scene has the same 240 boids at most, so the same work. At the top of
the README, 9 sections near the screen have 208 boids, on a computer
(1280 by 800 pixels) and on a phone.

### The table of the rules

The table "The rules" of the README is still, but each of its rows acts
out its rule ([`rules.ex`](lib/boids_examples/scenes/rules.ex)). For
some seconds, the words of the description of a row are boids that obey
the rule of the row, with the rule of the library and its options. Then they go back to
their places, and the table is a normal table again.

- **When a row plays.** A click or a tap on a row starts its demo at
  once, and stops the demo before it. With no tap, the rows on the
  screen take turns, in the order of the table: a demo of 3.2 seconds (4
  for `leader`), the way back to the places (about 1 second), and a
  pause of 1.5 seconds. The first demo starts 1 second after the table
  comes on the screen, and a demo whose row goes out of the screen
  stops. With "Still text", `prefers-reduced-motion` or a hidden page,
  the page has no scene, so no row plays, and the pointer does nothing.
  The label under the table ("Tap a row to see its rule. Point at a row
  with a target: the pointer is the target.") shows while the page has
  a scene.
- **The pointer is the target** of the rows whose rule has a target:
  `seek`, `flee`; `arrive`; `pursue`, `evade`; and `avoid` (the header
  of the scene has their groups in `aims`). On a computer, the mouse on
  such a row is the target: the words seek it, arrive at it, pursue it
  (to where it will be), or move along the row and go around it (the
  obstacle is at the mouse). A click does the second rule from its
  point: the words flee or evade, for 2 seconds; then they come to the
  mouse again. On a phone, a finger on the row does the same, and the
  finger that goes up does the second rule. A short tap keeps its point
  as the target for 1.5 seconds first, so a tap plays the demo of the
  row with the point of the tap as the target. While the pointer is on
  a row, that row plays and the turns wait; 1 second after the pointer
  leaves the row, the words go back, and the turns continue. The page
  draws the target at the pointer (a ring), or the obstacle of `avoid`.
- **The message `aim`.** The page sends `{"aim": [GROUP, X, Y]}` at most
  once for each moment of the scene, while the pointer moves on the
  row, and again each second while it stays (with no point for 3
  seconds, the server ends the demo). A click, or a finger that goes up,
  sends `"away": true` with the point; the pointer that leaves the row
  sends `{"aim": null}`. The server checks each message: numbers, a
  group of a row with a target, and a point in the box, which it puts in
  the stage of the row. A bad message changes nothing. The target is a
  boid at the point (`Rules.Aim`): the server measures the velocity of
  the pointer from its points and from the times when they come (a
  mean of the last ones, 30 units a second at most), so `pursue` and
  `evade` go to where the pointer will be. For `avoid`, the obstacle of
  the world moves to the point.
- **The words of a row.** The names of the rules (the first cell of a
  row) stay still: only the words of the description are boids. The
  page puts each word of the description in a span, as the other words,
  with the kind `rule`. The definition has the key `rules`: for each
  row, its group, the names of the rules in its first cell (for the
  demo of the row), and its rectangle. A word of the table has no boid
  while its row does not play. In a demo, each word of the description
  is a boid
  (`Rules.Actor`) with the rules of the demo: the word keeps its text,
  its font, its color and its tilt. A boid with no body (`Rules.Turns`)
  starts the demos, one at a time. The hawk and a touch on the text do
  as before, and the words of a demo do not fly from them.
- **The stage.** The words of a row move in the stage of the row: the
  row from the left of its description (the names of the rules stay
  still, and no word flies over them), 2 units (16 pixels) above and
  below it, and 1.5 units at its sides. The rule `contain` keeps all the word in the stage (in `flow`
  and `walls`, the walls of the grid of the stage do it), so no word
  goes out of the page, on a computer and on a phone. The page shows the
  stage as a pale band under the words.
- **What a rule needs** shows under the words, with thin lines in the
  colors of the site (the key `x.demo` of the moments): the target, the
  obstacle, the path, the box, the walls and the goal. The target of
  `pursue` and `evade` is a boid that moves (a red dot).
- **The limit of 240 boids stays.** The words of a demo count in it:
  while the table is near the screen, the sections get the boids of the
  largest row less (16 words: the row `flow`).

| Row | Demo | The test measures |
|---|---|---|
| `separation` | The words move apart, and stop. | The distance of each word to its nearest word grows 1.3 times or more (about 1.5). |
| `alignment` | The words start in directions from -150 to 150 degrees, and turn to one direction together. | The length of the mean of the directions: less than 0.4 at the start, more than 0.95 after 2.5 seconds. |
| `cohesion` | The words come together to their center. | The distance to their center: 0.4 times or less. |
| `seek`, `flee` | The words go to a target (`seek`), then away from it (`flee`, from 1.6 seconds). | The distance to the target: half or less, then 2 times or more. |
| `arrive` | The words go to a target, slow down, and stop at it. | At the end, each word is at 1 unit or less from the target, at less than 1.5 units a second. |
| `pursue`, `evade` | A target moves on a loop. The words go to where it will be, then away (from 1.8 seconds). | The distance to the target: 0.6 times or less, then 1.5 times or more. |
| `wander` | The words wander. | Each word moves, and its direction changes slowly: by less than 10 degrees in 50 ms on average. |
| `avoid` | The words move along the row, and go around an obstacle on their way. | No word goes into the obstacle, and 2 words or more go past it. |
| `contain` | The words move fast in the box of the row. | All of each word stays in the box. |
| `follow` | The words move along a loop around the row. | From 1.5 seconds, each word is at 2 units or less from the path (1 on average). |
| `cruise` | The words start with speeds from 1 to 11, and keep the speed 6. | From 1.5 seconds, 90 % of the speeds are 6 ± 0.3. |
| `leader` | The first word of the description leads. The other words move out of its way, and come behind it. | From 3 seconds, 85 % of the words are behind the leader, at 8 units from it on average. |
| `dodge` | The words go in two directions, and go around each other. | No two words come nearer than 1 unit, and 3 pairs or more pass each other. |
| `flow` | The words go to a goal around a wall, in the direction of a field (`boids_field`). | No word goes into the wall, the words before the wall go below it and past it, and the cost of the way to the goal is 0.4 times or less. |
| `walls` | The words move in a grid of the stage, with walls at its sides and in its middle, and turn away from the walls. | No word goes into a wall, or nearer than 0.1 unit to it. |
| a function of yours | A function of the site (`Rules.wave/3`) makes a wave of the words. | Each word goes up and down by more than 3 units, and all the words are on one wave of the function. |

With the pointer:

| Row | The test measures |
|---|---|
| `seek`, `flee` | With an aim far from the center of the row, the distance of the words to the aim becomes less than 0.4 times; after `away`, more than 2 times. |
| `arrive` | Each word ends at less than 1 unit from the aim, at less than 1.5 units a second. |
| `pursue`, `evade` | With an aim that moves (6 units a second), the target has about that velocity, and the words are nearer to the aim than 0.6 times their distance to its old place; after `away`, the distance grows 1.5 times. |
| `avoid` | No word comes nearer than 1.5 units (the radius of the obstacle) to the aim, and the words move along the row. |

Other tests: a new aim moves the target and the obstacle, and a point
out of the stage goes to its side; `{"aim": null}` ends the demo after
1 second, and the words go back; a bad aim (not numbers, a row with no
target, a group that is not a row, a point out of the box, an `away`
that is not true or false) changes nothing; the turns wait while a row
has an aim, and continue after. On a computer, a check in Chromium put
the mouse on each of the four rows for 3.5 seconds: the mean distance
of the words to the mouse went from 163 to 6 pixels (`seek`), 190 to 2
(`arrive`), and 111 to 3 (`pursue`, with a mouse that moved); a click
then took it to 132 (`flee`) and 117 (`evade`); with `avoid`, the
center of each word stayed 24 pixels or more from the mouse (the
obstacle is 12 pixels).

[`test/rules_test.exs`](test/rules_test.exs) has these tests, with the
words of the table of the README on a computer, and the tests of the
turns, of a tap, of the way back, of the limit, of a phone, of the
pointer, of the hawk and the blocks, and of the cursor.

The decisions:

- The table of the rules does not scroll on the home page: it is not in
  `<div class="wide">`, so its words can move out of their row. It has
  two columns, and it fits a phone (358 pixels). The other tables scroll
  on a small screen, and stay still.
- A weight of a rule is also how fast the rule acts: with the weight 1,
  the force changes the velocity in about 1 second, and a demo is 3.2
  seconds. So the rules of a demo have larger weights (for example
  `arrive` 6), and `contain` has a thin margin where it would stop the
  rule of the demo (`follow`, `cruise`, `dodge`, the wave).
- The target of `seek`, `flee` and `arrive` is the center of the text of
  the row: all the words get to it in the time of the demo, on a
  computer and on a phone.
- `avoid`: the words move along the row to the side with more room, and
  the obstacle is on the middle line of the row, after its last word.
- `flow` uses a field of `boids_field`, as the text of its row tells: a
  wall from the top of the stage to below the text, between two words at
  30 % of the text, and the goal at 65 %. `walls` uses a grid of the
  stage too.
- "a function of yours" makes a wave: a function of a force down (the
  example of [A boid](../docs/boid.md#a-rule-of-your-own)) would put the
  words at the bottom of the stage, 16 pixels lower, where they read
  less well.
- `leader` has 4 seconds: the other words start in front of the leader,
  and need the time to come behind it.
- One demo at a time: a tap stops the demo before it. Its words go to
  their places in 0.4 second (a CSS transition).
- The server measures the velocity of the pointer, from its points: a
  page sends no velocity that the server must check, and the mean of the
  last points makes the times of the network smooth.
- A short tap keeps its point as the target for 1.5 seconds before the
  second rule: else a tap on `seek, flee` would only make the words
  flee.
- The other rows do not use the pointer: their rules have no target.
  The goal of `flow` and the leader of `leader` could follow the pointer
  too; that is not done.

The work of the scene for 10 seconds on a computer at the top of the
page (1280 by 800 pixels: the table of the rules is on the screen),
measured as above: 208 words and the hawk (with the grid of the
blocks) do 9.3 million reductions (56 KB/s of moments); with the turns
of the rows (a row of 7 or 8 words), 11.0 million (58 KB/s), 18 %
more.

## The playground

A visitor sends a definition in JSON: the box, the rocks, and the kinds
of boids with their rules. The page `/examples/playground` has the list of the
keys.

- A definition is data, and not code. The site runs no code of a
  visitor.
- A name of a visitor never becomes an atom. The names of the rules and
  of their options come from a fixed list, and a group is a string.
- The library checks the options and the rules. A bad definition gives a
  text for the visitor, and starts no world.

## Code forks

A visitor can fork a game into the playground: the core of the game as
a script in Erlang or in Elixir, which the visitor reads, changes and
runs. The button Fork is on the page of each game with a fork, and on
its card in `/examples`. Each game has a fork (see
[The forks of the games](#the-forks-of-the-games)). The model is the restricted shell of
[BEAM.com](https://github.com/sntran/BEAM.com)
(`examples/worker/src/worker_shell.erl`): `erl_eval` evaluates the code,
and an allowlist checks each call.

### How it works

- **The script of a fork** is in the folder of its game: `fork.erl` and
  `fork.exs`. `use BoidsExamples.Game` puts them in the module (the
  callback `fork/0`), and `/examples/SLUG/fork` gives them as JSON. A
  script is not the module of the game: it is shorter, and it shows how
  the game uses the library. Its value is a map, the spec of the fork:

  | Key | Value |
  |---|---|
  | `box`, `wrap`, `ground` | The world: `{Width, Height}` (each from 40 to 400), `true` for a world that wraps, and the ground of the page |
  | `kinds` | How the page draws the boids: `#{name, shape, color, size}`. The page draws a boid with the kind of `kind` in its data, else with the kind of the name of its group |
  | `boids` | The boids at the start: the options of `boids_boid`, with rules that can be funs, and `kind`, `decide` (`fun(Seen, Boid) -> Boid`, before the forces) and `act` (`fun(Boid) -> Boid`, after the movement) |
  | `grids`, `fields`, `obstacles`, `relations` | The grids (`boids_grid`, of squares or of hexagons), the fields (`boids_field`), the obstacles (`{X, Y, Radius}`, or `{X, Y, Radius, Terrain}` for an obstacle with a terrain) and the relations of the world |
  | `draw` | `#{Grid => Color}`: the color of the blocked cells of a grid on the page (default `leaf`), or `none` for a grid that the page does not draw |
  | `paths`, `zones`, `keys` | For the page: lines, zones, and the labels of the actions A and B |
  | `game`, `step` | The state of the game, and a fun (or a list of small funs) `fun(Tick, Game) -> Game` for each step of the game: the score, the waves, a win and a loss |
  | `sense` | The gestures and the motion that the fork uses: see [Gestures and motion in a fork](#gestures-and-motion-in-a-fork) |

  The shapes of `kinds` are the shapes of `scene.js` (`bird`, `sheep`,
  `dog`, `wolf`, `fish`, `shark`, `deer`, `fox`, `bee`, `beetle`, `ant`,
  `duck`, `duckling`, `firefly`, `person`, `child`, `penguin`, `chick`,
  `seal`, `leaf`, `spark`, `dart`, `dot`, `hex`, `rock`) and the shapes
  of the games in
  `shapes.js`: Hedge Run (`mouse`, `cat`), Swoop Wing (`skiff`, `swift`,
  `quill`), Rock Patrol (`ship`, `piece`), Caterpillar Drop (`gardener`,
  `caterpillar`, `drop`), Crab Crossing (`crab`), Hill Fort (`tank`,
  `shell`), Ark Arena (`rover`, `rover_sight`, `grunt`, `runner`,
  `splitter`, `goat`, `shockwave`), Spin Well (`lantern`, `crawler`,
  `bat`), Sky Gallery (`drone`, `lead_drone`, `racer`, `decoy`,
  `gunsight`), Bloom Guard (`raincloud`, `shower`, `locust`), Flock Wall
  (`bough`, `seed`, `starling`) and Swarm Table (`ball`, `flipper`,
  `plunger`, `wasp`). The colors are `ink`, `warm`, `cool`, `rock`,
  `wool`, `fur`, `gold`, `leaf`, `plum`, `edge`, `shade` and `panel`.
  Another name gives `dart` or `ink`.

  `Tick` is `#{world, dt, time, keys, pointer, sense, events}`: the
  world, the seconds of the step and from the start, the keys that are
  down (`up`, `down`, `left`, `right`, `a`, `b`), the pointer, and the
  values and the events of the gestures and the motion. The boids see
  the game, the keys, the pointer and the values of `sense` in `Seen`.
  The page shows the keys `readings`, `message`, `marks` and `zones` of
  the game.
- **The player still plays a fork:** a boid of the script reads the keys
  in a rule or in `decide` (the mouse of Hedge Run, the dog of Night
  Fold, the ship of Swoop Wing). The keys come from the keyboard, from
  the keys on the field of a phone, from a controller (`gamepad.js`),
  and the pointer from the mouse or a finger on the field. A fork with
  the key `sense` also gets the motion of the phone and the gestures of
  `sense.js`. As on the page of its game, the field of a phone then shows
  no keys: the gestures play the fork there.
- **The page** sends `{"scene": {"code": TEXT, "language": "erlang"}}`
  to the socket of the playground, and `{"stop": true}`. The server
  evaluates the code, checks the spec, and starts the world of the fork
  ([`fork.ex`](lib/boids_examples/fork.ex)). A fork gives the page data
  only, and no HTML and no script: the page draws the boids with the
  shapes of `scene.js` and of [`shapes.js`](priv/assets/shapes.js) (the
  shapes of the games, which their pages use too), the grids, the paths and the marks, and puts each text in the
  page as text. A grid of squares or of hexagons (pointy or flat) shows
  its blocked cells, and a shade for each cell with a cost of 2 or more.
  When a step of the game changes a grid of the world
  (`boids:set_grid/3`), the next moment gives the new grids to the page
  (`h.grids`). On a phone in portrait, the world of a fork turns as the
  world of a game does. An error has its line: the page shows "Line 12:
  ...", with a button that selects that line of the code.
- **The processes of a fork:** the world, a boid process for each boid
  ([`fork/boid.ex`](lib/boids_examples/fork/boid.ex)), the game
  ([`fork/director.ex`](lib/boids_examples/fork/director.ex)), and the
  warden ([`fork/warden.ex`](lib/boids_examples/fork/warden.ex)), which
  keeps the budgets and has the table of the fork. At the end of a
  session (the page closes its socket, or sends a new code or Stop), the
  world stops, and the boids, the game and the warden stop with it.
- **Share** gives a link with the code in its fragment: the code,
  compressed (deflate) and in base64url. The fragment does not go to a
  server. A page that opens such a link shows the code and does not run
  it: the visitor reads it and presses Run. Then the code runs only
  through the restricted evaluation, as each code.

### The allowlist

[`fork/allow.ex`](lib/boids_examples/fork/allow.ex) has one allowlist
and two checks:

- **The check of the forms**, before the evaluation. It refuses a call
  of a function that is not in the list (when the code names the module
  and the function), a reference to a named function (`fun M:F/A`,
  `fun F/A`, `&M.f/1`: such a fun calls its function with no check), a
  local call (a fork has no module), `receive`, a record, a map
  generator, the name of an Elixir module that is not in the list, a
  struct (the atom `__struct__`, but the struct of a range), and a
  segment of a binary with a size that is not a number in the code.
- **The check of each call**, while the code runs: each call, each
  operator, and each call of a fun that does not come from the code.
  `erl_eval` gives it the line of the call: an error gets that line.

The list:

| Part | What |
|---|---|
| The data modules of `worker_shell.erl` | `lists`, `maps`, `string`, `binary`, `unicode`, `math`, `proplists`, `sets`, `gb_sets`, `gb_trees`, `orddict`, `ordsets`, `dict`, `queue`, `array`, `calendar`, `base64`, `uri_string`, `json`, `rand`; from `io_lib` only `format/2` and `fwrite/2` |
| `erlang` | The operators, the guard functions, and the functions of data (`element`, `setelement`, `tuple_to_list`, `integer_to_binary`, `error`, `throw`, `exit/1`, ...) |
| The library | `boids_vec`, `boids_steer`, `boids_grid`, `boids_field`, `boids_hex`, `boids_hex_field` and `boids_boid`: values only, with no process |
| The boids API | `snapshot`, `lookup`, `near`, `count`, `related`, `related_to`, `relations`, `flocks`, `graph`, `grid`, `field`, `obstacles`, `which_rules`, `boid`, `set_field`, `remove_field`, `set_grid`, `remove_grid`, `relate`, `unrelate`, `remove`, `update`, `add_rule`, `delete_rule`, `set_obstacle`, `remove_obstacle`, `set_time_scale` and `add`: each one only for the world of the fork |
| Elixir | `Enum`, `Map`, `List`, `Keyword`, `Tuple`, `Integer`, `Float`, `MapSet`, `Range`, a part of `String`, `Access.get/2,3`, `Kernel.inspect/1`, `Kernel.**/2`, `String.Chars.to_string/1`, and the exceptions of `raise` |
| The text of the code | `IO.puts/1`, `IO.inspect/1,2` and `io:format/1,2`, with no device (a device is a process). A cell of a notebook shows the text; elsewhere, it goes to the output of the VM |

- **The world of the session.** The process of each boid and of the game
  has the world of its fork in its process dictionary, which the code
  cannot read or change (no `get/1`, no `put/2`). A call of the boids API
  with another world is refused, as a message to another process is in
  `worker_shell.erl`. The script itself has no world: it runs before the
  world starts. `boids:add/2` starts a boid of the fork, with the budgets
  of its steps, and with the limit of the boids.
- **A fun of the code keeps the check.** `erl_eval` evaluates its body
  with the same checks, also when a boid calls it as a rule, in the
  process of the boid. The funs `lookup` and `related` of `Seen` come
  from the library: the code can call them, and no other fun that does
  not come from the code.
- **No new atom from a text:** no `list_to_atom`, `binary_to_atom`,
  `list_to_existing_atom`, `binary_to_existing_atom` or
  `String.to_atom`, and no `io_lib:fread/2` (it makes atoms).
- **No struct that the code makes.** A protocol of Elixir (`Enumerable`,
  `Collectable`, `String.Chars`, `Access`) calls the module of a struct.
  A struct of `File.Stream` or `IO.Stream` reads or writes a file or a
  device, so the code cannot make the key `__struct__`: not as an atom
  in the code, not from the keys of a struct (`maps` and `Map` get no
  struct, and there is no map generator), and not from a text. And an
  Elixir module that is not in the list is not a value of the code. A
  sorter of `Enum` (an atom there is a module with `compare/2`) is a fun,
  `:asc` or `:desc`.
- **The changes from `worker_shell.erl`:** no message and no process at
  all (a fork does not need them), no `filename` (it reads the
  environment and the current folder), no `gen_tcp`, `crypto` or
  `timer`, and no function that makes a large value from a small one in
  one call (`binary:copy/2`, `binary:replace/3,4`, `string:copies/2`,
  `Enum.join`, `List.to_string`). A function that joins many parts
  (`iolist_to_binary/1`, `list_to_binary/1`, `term_to_binary/1`,
  `unicode:characters_to_binary/1`) makes 1 MB at most, a tuple has
  100,000 elements at most, and a grid 65,536 cells at most.

**Elixir** goes through the same checks: the compiler of Elixir expands
the code to Erlang forms, as `Code.eval_quoted/3` does
(`:elixir.quoted_to_erl/2`), and the forms go to the same check and to
`erl_eval` with the same handler. There is no second list for Elixir.
But the expansion runs macros before the check of the forms, so it has
three limits that act before a macro or a module runs:

- the code has no `require`, no `import` and no struct (`%Name{}`):
  these load a module when they expand (a short walk of the quoted code
  refuses them);
- a tracer of the compiler ([`fork/eval.ex`](lib/boids_examples/fork/eval.ex))
  allows only some macros of `Kernel` (`if`, `unless`, `|>`, `..`,
  `raise`, `in`, `then`, the sigils of text, ...): no `defmodule`, no
  `def`, no `use`, no `@`, no `Application.compile_env`;
- the expansion is as in a function, so the compiler does not load the
  module of a call to check for a deprecation.

### The budgets

Also in the visitor's own VM, a script must not freeze the page.

| Process | Time | Reductions | Memory |
|---|---|---|---|
| The evaluation of the script | 5 s | | 32 MB |
| A step of a boid (from its sense to its act, with its rules) | 200 ms | 200,000 | 16 MB |
| A step of the game | 500 ms | 2,000,000 | 32 MB |

- A fork has `BOIDS_MAX` boids at most (120, 80 on Workers), and a
  script 20,000 bytes at most.
- The world keeps some data out of the memory of the processes: the
  fork writes 32 names of fields, 32 names of grids, 256 obstacles and
  16 labels of relations at most, and the data of a boid (in its row,
  which each neighbor reads) has 10,000 words at most.
- A boid checks its step at its end. A step that does not end (a loop
  in a rule) has a mark in the table of the fork: the warden reads the
  marks each 20 ms, and stops the process of a step over its budget.
- A boid that goes over stops, and the other boids continue. The page
  tells it: "The boid {cat, tracker} stopped: its step used more than
  200000 reductions." A boid that gives an error stops in the same way,
  with the line of the error.
- A step of the game that goes over, or that gives an error, stops the
  game: the boids continue, and the page shows the error.
- The memory is the limit `max_heap_size` of the process, with its
  binaries (`include_shared_binaries`). The process stops above it.

### Where it runs, and why

Code forks run only where the VM is the visitor's own:

- in the browser of the visitor: the static site of GitHub Pages
  (`beam.com --target wasm32`), where `beam.com` sets
  `BEAM_HOST=browser`;
- on a computer with `BOIDS_FORKS=code`
  (`BOIDS_FORKS=code mix run --no-halt`).

`BOIDS_FORKS=off` turns them off. On Cloudflare Workers, all the
visitors share one VM, and the restricted shell "is no sandbox"
(`SECURITY.md` of BEAM.com): a mistake in the allowlist would be a
mistake for all the visitors. So [`wrangler.jsonc`](../wrangler.jsonc)
has `BOIDS_FORKS=off` (also in `previews`). When forks are off, the
server refuses each code, the playground does not show the editor of
code, and the button Fork goes to the same fork on GitHub Pages
(`https://sntran.github.io/boids/#/examples/playground?fork=SLUG`). In
the visitor's own VM, the allowlist protects the visitor from the code
of a link of another person, and the budgets keep the page alive.

### What a fork can do, and what it cannot do

A fork can: make a world with its grids, fields, obstacles and
relations; start boids whose rules, decisions and acts are funs; read
the world and change it (fields, grids, relations, the boids, the time)
in its steps; start boids in its steps (`boids:add/2`); read the keys,
the pointer, and the gestures and the motion of a phone; give the page
readings, a message, marks, zones and grids.

A fork cannot: define a module, load or compile code, read or write a
file, use the network, send a message or start a process, read or
change another world, make an atom from a text, make a struct, use the
process dictionary, give the page HTML or a script, or run on the site
on Workers.

The limits that stay:

- The names in a code (its variables and its atoms) become atoms of the
  VM when the parser reads them, as in each parser of Erlang. A code
  has 20,000 bytes at most, and the server refuses a code when the VM
  has used three quarters of its atoms.
- The memory budget acts when a process collects its garbage: one call
  that makes a very large term at once can still stop the VM. The list
  has no function that makes a large value from a small one, but that
  is not a proof.
- The allowlist makes a fork hard to misuse, but it is no sandbox, as
  the restricted shell of BEAM.com: this is why a fork runs only in the
  VM of its visitor.

### Gestures and motion in a fork

A fork with the key `sense` gets the inputs of
[`sense.js`](priv/assets/sense.js) (see [Gestures and motion](#gestures-and-motion)):
the tilt, the heading, the aim, a shake and face down of a phone, and the
gestures on the field (a tap with a count of fingers, a hold, a press, a
drag, a flick, a pinch, a twist, the spin, a pull, and two sticks). Each
input also has a way with the mouse and the keys of a computer.

- **The key `sense`** is data only, as the options of `sense.js`. The
  playground makes the functions of the layer.

  ```erlang
  sense => #{use => #{tilt => <<"steer the ship">>, tap => [<<"drop a seed">>, <<"drop 3 seeds">>]},
             motion => false,
             spin => #{center => {80, 45}},
             sticks => #{from => ship},
             codes => #{shake => [<<"KeyB">>]}}
  ```

  `use` has the inputs of the fork and what each one does: a text, two
  texts for `tap` (one finger and two fingers) and for `sticks` (the
  left stick and the right stick), or `false` for an input with events
  and no line in the help of the controls (or `use` is a list of the
  names). `motion => false`: the fork uses no motion of the phone. The
  center of `spin` and the point `from` of the sticks are a point
  `{X, Y}`, or the name of a kind (the first boid of that kind).
  `codes` gives other keys of the keyboard to an input (the codes of
  `KeyboardEvent.code`).
- **The page** loads `sense.js` for a fork with `sense`, shows the help
  of the controls, and sends the values and the events of the inputs of
  the fork: at most one message for each moment, only when a value
  changed or an event came. A point is a point of the world, also when
  the world turns on a phone in portrait.

  ```json
  {"sense": {"tilt": [0.5, -0.2, "motion"], "device": "phone", "motion": "on"},
   "events": [{"kind": "tap", "count": 1, "point": [40.5, 22.0], "side": "left"}]}
  ```

  A page has one layer of `sense.js`, for one sense. When the visitor
  runs a fork with another sense (or with none) after a fork with
  `sense`, the page loads again with the code (in the storage of the
  session), and runs it.
- **The server does not trust the data of the page**
  ([`fork/sense.ex`](lib/boids_examples/fork/sense.ex)). It keeps only
  the inputs of the fork, numbers that are finite (JSON has no other
  numbers) and in their ranges (it clamps a number out of its range),
  points in the box of the world (clamped), and the texts of a fixed
  list (no other text becomes an atom). A value with a bad part does not
  change. An event with a bad field, or of an input that the fork does
  not use, goes away. A message has 16 events at most, and the table of
  the fork keeps the last 64 events for the step of the game.
- **What the fork gets:** `Tick` has `sense` (the values) and `events`
  (the events since the last step of the game, oldest first: each event
  comes in one tick only). `Seen` of a boid has `sense` (the values
  only). Each fork with `sense` gets the values `device` and `motion`,
  and the events `motion` and `calibrate`.

  | Value | What |
  |---|---|
  | `tilt` | `#{x => X, y => Y, from => From}`: X and Y from -1 to 1, From `motion`, `mouse`, `keys` or `stick` |
  | `heading`, `spin` | An angle in radians |
  | `aim` | A point `{X, Y}` of the world |
  | `face` | `up` or `down` |
  | `sticks` | `#{left => #{x, y, down}, right => #{x, y, down}}`: each vector has the length 1 or less |
  | `device` | `phone` or `computer` |
  | `motion` | `wait`, `ask`, `on`, `denied`, `none` or `off` |

  An event is a map with its `kind` and its fields, for example
  `#{kind => tap, count => 2, point => {40.5, 22.0}, side => left}` or
  `#{kind => flick, velocity => {VX, VY}, speed => S, point => P}`.
  `BoidsExamples.Fork.Sense.fields/0` gives the fields of each kind. A
  point that the page does not have is `undefined`.

An example: tilt the phone (or press the arrows, or move the mouse on
the field) to steer the ship, and tap the field to drop a seed.

```erlang
%% A small fork with the gestures and the motion: tilt the phone (or
%% press the arrows, or move the mouse on the field) to steer the ship,
%% and tap the field to drop a seed.
Tilt = fun(#{vel := V}, _Near, #{sense := #{tilt := #{x := X, y := Y}}, dt := Dt}) ->
               boids_vec:scale(boids_vec:sub({X * 30.0, Y * 30.0}, V), 1 / max(Dt, 0.02))
       end,
Drop = fun(#{world := W, events := Events}, G = #{seeds := N}) ->
               Taps = [P || #{kind := tap, point := P} <- Events, P =/= undefined],
               [boids:add(W, #{group => seeds, pos => P, max_speed => 0.0}) || P <- Taps],
               G#{seeds := N + length(Taps), readings => [{<<"Seeds">>, N + length(Taps)}]}
       end,
#{box => {160, 90}, ground => grass,
  kinds => [#{name => ship, shape => dart, color => warm, size => 3.0},
            #{name => seeds, shape => leaf, color => leaf, size => 1.5}],
  sense => #{use => #{tilt => <<"steer the ship">>, tap => <<"drop a seed">>}},
  boids => [#{id => ship, group => ship, pos => {80.0, 45.0}, max_speed => 30.0, max_force => 600,
              rules => [{Tilt, 1.0}]}],
  game => #{seeds => 0},
  step => Drop}.
```

The same fork in Elixir:

```elixir
# A small fork with the gestures and the motion: tilt the phone (or
# press the arrows, or move the mouse on the field) to steer the ship,
# and tap the field to drop a seed.
tilt = fn %{vel: v}, _near, %{sense: %{tilt: %{x: x, y: y}}, dt: dt} ->
  :boids_vec.scale(:boids_vec.sub({x * 30.0, y * 30.0}, v), 1 / max(dt, 0.02))
end

drop = fn %{world: w, events: events}, %{seeds: n} = g ->
  taps = for %{kind: :tap, point: p} <- events, p != :undefined, do: p
  for p <- taps, do: :boids.add(w, %{group: :seeds, pos: p, max_speed: 0.0})
  %{g | seeds: n + length(taps)} |> Map.put(:readings, [{"Seeds", n + length(taps)}])
end

%{
  box: {160, 90},
  ground: :grass,
  kinds: [
    %{name: :ship, shape: :dart, color: :warm, size: 3.0},
    %{name: :seeds, shape: :leaf, color: :leaf, size: 1.5}
  ],
  sense: %{use: %{tilt: "steer the ship", tap: "drop a seed"}},
  boids: [%{id: :ship, group: :ship, pos: {80.0, 45.0}, max_speed: 30.0, max_force: 600, rules: [{tilt, 1.0}]}],
  game: %{seeds: 0},
  step: drop
}
```

`test/fork_test.exs` checks a fork with `sense` in the two languages:
the values in `Tick` and in `Seen`, the events in one tick only, and
each kind of bad message of a page.

### The forks of the games

Each fork is shorter than the module of its game, and shows how the
game uses the library. A fork plays with the keys, the pointer and the
gestures of its game. It does the work of the messages of the game in
its steps, because a fork sends no messages.

| Game | What its fork shows |
|---|---|
| Ant Trail | The scent as a map of cells in the state of the game: an ant with food marks it, and an ant that searches follows it with the rule `flow`. A, B and an arrow put food, a rock and rain at the pointer. The layout is a variable of the script. |
| Ark Arena | A rover that two sticks drive and aim (W, A, S, D and the mouse on a computer) against waves of grunts, runners and splitters, the goats to save, and a shockwave at a shake of the phone (or Space). |
| Bloom Guard | A rain cloud that rolls as a trackball, with a rule of its own (a drag and a flick of a finger, or the mouse and the arrows), the showers of a tap (two fingers for a large one, a pinch for the size), and swarms of locusts that dive at the beds, scatter from a shower (`flee`), form again (`cohesion`, `arrive`) and dive again. |
| Caterpillar Drop | A chain of segments with `leader` on the relation `follows`, heads that crawl with a rule that is a fun and turn at stones and leaves, and steps for the drops, the score, the lives and the 5 gardens. |
| Crab Crossing | A race of your crab against 2 crabs of the computer across 6 lanes of fish (`flow`, `contain`, `dodge`). The game on the site is one world for all the visitors; a fork runs in your own VM. |
| Deep Reef | You are the predator of a reef: schools of fish with `evade`, and a step that finds the schools with `boids:flocks/2`. |
| Duckling Line | The chain of `follows` relations: a duckling asks to join or to leave in its data, and a step of the game makes the relation, counts the breaks and gives the stars. B starts the next of 4 ponds. |
| Exit Plan | Pillars and signs in a hall before the alarm, the rules of the doors and of the signs, the people that a dense crowd hurts, and 5 levels with 0 to 3 stars. |
| Firefly Field | The clock of each firefly, the nudge of the flashes of its neighbors, a lantern that the arrows or the pointer move, and the steps that find one flash of all the field. |
| Flock Lab | The 8 levels, with the program of each level as a list of blocks that become the rules of the sheep (or of the dog), and the stars. B shows the program as text; the script is the editor. |
| Flock Wall | A wall of birds that hold their places with `arrive`, and scatter at a hit with `flee`, `separation`, `alignment` and `cohesion`; a ball with a rule of its own for its spin; and a paddle that the tilt of the phone moves (or the mouse, or the arrows). A tap launches the ball, and a flick curves it. |
| Hedge Run | You are a mouse in a maze of hedges, and four cats hunt you, each in its own way. After a berry, the cats run from you. |
| Hill Fort | Squads of tanks with leaders come through a maze of hexagons whose walls cost, and break walls on their way to the keep. One player (the game has two). |
| Hive Guard | Guard bees at the pointer for nectar (A a scout, B a soldier). The beetles walk the path with `follow`, and the bees `pursue` them. |
| Last Seen | The thief (you), the witnesses that tell the police the color of the coat, the radio to the nearest officer, and the officers that search and chase. |
| Living Land | Grazers and hunters eat, have young with changed genes, and die. The keys change the food, the rain, the rocks and the animals. The land is smaller than in the game (140 × 80, 60 animals at most). |
| Long Flight | The deck of rules of the flock, the cards that add a rule or change the birds, the hawks, and the lands with more rocks and hawks. B puts the last rule first. |
| Night Fold | You are a sheepdog: bring the sheep into the fold before the night, when the wolves take the sheep that are outside. |
| Quiet Herd | The fear of each deer as rules and a state, the wave of fear from deer to deer, the alarm, and the guards that hunt the fox (you). |
| Rock Patrol | The ship with a rule `Engine` that reads the keys and an autopilot of library rules, the queen and her drones with `leader` on the relation `guards`, and steps for the shots, the shield, the wreck and the hive. |
| Sky Gallery | Balloon drones over a fair that dodge the sight: point the phone (or the mouse) to aim, tap to fire, and tap with two fingers or turn the phone face down and up to load. |
| Spin Well | A lantern on the rim of a well: a finger in a circle around the well, or a turn of the phone, moves it, and a finger that holds (or Space) shoots down the lane at the beetles and the bats. |
| Swarm Table | A pinball table: a ball with a simpler physics (a rule `slope` and a contact with each wall near it), the flippers at a press of a half of the field, the plunger at a pull, a nudge at a shake (a tilt after three), and three swarms of wasps that wander, scatter from the ball and build their nests again. |
| Swoop Wing | Wings of swifts fly in along curved paths to a formation, then dive at your ship behind their leader. A wing with no leader scatters. |
| Tag Yard | The tag goes in the data of the children, the rules of a child change with its role, and B starts a round of the other mode (Classic or Freeze). |

### The chapters of the tutorial

`tutorial/` has the chapters of the tutorial
([`docs/tutorial.md`](../docs/tutorial.md)): one script in Elixir for
each chapter, `NN_title.exs`, that starts with the line `# Penguin
Trek, chapter N: Title.`. `BoidsExamples.Tutorial` reads them when the
app compiles, `/examples/tutorial-N/fork` gives the script of a chapter
as JSON, and the playground lists the chapters. `test/tutorial_test.exs`
starts each chapter, and checks what its part of the tutorial tells. It
also checks that each block of code of the page is a part of a chapter.

The last chapter is a Mix project of its own (`tutorial/penguin_trek`),
with its tests. The app does not compile it, and `mix test` here does
not run its tests: CI runs them in a job of their own.

### Add the fork of a game

1. Write `fork.erl` in the folder of the game: the expressions of a
   script, with comments, and a map as the last value (the spec above).
   Take the core of the game: its world, its kinds, its rules, its
   decisions as funs, and a small step fun for each part of its logic.
   Use the keys and the shapes of the game: a shape that the page of
   the game draws goes into `priv/assets/shapes.js`, and the page of the
   game takes it from there. A game that uses `sense.js` gives the same
   inputs in the key `sense`. In the code that runs for each neighbor,
   use small funs and `maps:get/2` (`Map.get/2` in Elixir): see
   [Measurements](#measurements).
2. Write `fork.exs`: the same script in Elixir. `mix format` formats it.
3. Compile: `use BoidsExamples.Game` finds the two files. The button
   Fork shows on the page of the game and on its card, and the
   playground lists the fork.
4. Run it: `BOIDS_FORKS=code mix run --no-halt`, then the button Fork.
   `test/fork_test.exs` starts each fork in the two languages, and
   checks that its boids move and that no boid stops.

### Measurements

On a computer (`BOIDS_TICK=50`, the JIT of the BEAM), with the fork
and the game of Hedge Run:

| What | The compiled game | The fork in Erlang | The fork in Elixir |
|---|---|---|---|
| A rule that is a function: the force of the mouse, for each call | 0.4 to 0.7 µs, 28 reductions | 56 to 59 µs, 9,500 reductions | 63 to 74 µs, 10,700 reductions |
| A step of the tracker (sense, decide, rules, act) | 700 reductions | 8,500 reductions | 10,200 reductions |
| A step of the game (each tick) | | 41,000 reductions | 43,000 reductions |

- A rule that is a function is about 100 to 140 times slower in the
  restricted evaluation, and a step of a boid 12 to 15 times (a step
  has the rules of the library too, which are compiled). `erl_eval`
  interprets each expression, and the allowlist checks each call and
  each operator. The budget of a step (200,000 reductions) is about 20
  times the step of a cat of the fork.
- The first fork of Hedge Run made the marks of the seeds again at each
  tick: 278,000 reductions for a step of the game. It makes them now
  only when the mouse eats: 41,000. In a fork, do a work again only when
  its data changes.
- A step of the game of Swoop Wing (11 boids, each step reads all the
  boids several times) takes about 180,000 reductions, and of Night Fold
  (15 boids) 39,000 to 43,000. The budget is 2,000,000.
- Hill Fort, with 2 squads (7 boids): a step of the game takes about
  108,000 reductions in Erlang and 144,000 in Elixir (about 180,000 when
  a squad comes or a wall breaks, and the fields are made again). A tank
  of the enemy is the busiest boid: 24,000 reductions for a step in
  Erlang, 28,000 in Elixir. A tank thinks (its mode and the point of its
  turret: the sight lines to your tank, to its leader and to the keep)
  at one step of 3 only: at each step, it took 68,000.
- An edit of a weight changes the boids: the warden of Hedge Run, with
  `follow` 4.0, walks 12 to 13 units on its loop in 1.5 seconds; with
  `follow` 0.0, it does not move (`test/fork_test.exs` checks it in the
  two languages, and a check in Chromium measured 12.3 and 0.0).
- A link of Share for the fork of Hedge Run in Elixir has about 5,800
  characters.

The other forks (the reductions change with the load of the machine,
thus the numbers are approximate):

| Game | A step of the game (Erlang, Elixir) | The busiest boid (Erlang, Elixir) | The script (Erlang, Elixir) | An edit of a weight |
|---|---|---|---|---|
| Ant Trail (40 ants) | 104,000, 107,000; about 190,000 more at the fade of the scent, one time each second | An ant: 29,000, 32,000 | 15,572, 12,391 bytes | `ToFood` 3.0 to 0.0: the mean distance of 6 ants to the food after 0.8 s is 1.4 to 1.6, and 5.4 to 10.4 |
| Ark Arena | 143,000, 152,000 | A goat: 35,000, 50,000 | 19,096, 17,860 bytes | `pursue` of a grunt 3.0 to 0.0: 4 grunts come 10.0 nearer to the rover in 1.5 s, and 0.03 |
| Bloom Guard | 357,000 to 366,000 (about 880,000 in a crowded wave) | The cloud: 17,000 | 19,453, 17,668 bytes | `seek` of a locust 3.0 to 0.0: a swarm goes about 36 in 3 s, and 10.5 to 14 |
| Caterpillar Drop | 27,000 to 133,000; 70,000 to 121,000 | A drop: 25,000, 27,000 | 15,474, 14,148 bytes | `leader` 10.0 to 0.0: the head to the second segment, 2.6 to 3.7, and 20.8 to 26.4 |
| Crab Crossing | 65,000 to 70,000 | A crab of the computer: 44,000, 45,000 | 9,800, 8,978 bytes | `Legs` 1.0 to 0.0: a crab of the computer goes 9.9 to 10.2 in 1.5 s, and 0.0 |
| Deep Reef | 27,000 | The predator: 19,000, 21,000 | 9,005, 7,570 bytes | `evade` 3.2 to 0.0: the spread of a school 1 s after the predator comes into it, 4.6 to 4.8, and 1.8 to 1.9 |
| Duckling Line | 57,000, 66,000 | A duckling: 21,000, 26,000 | 14,962, 12,571 bytes | `leader` 2.0 to 0.0: a duckling of the line moves 6.7 to 7.0 in 2 s, and 0.0 |
| Exit Plan | 87,000, 97,000 while the people go out | A person: 35,000 | 16,501, 13,442 bytes | The rule of the doors 2.0 to 0.0: 9 to 13 people safe 7 s after the alarm, and 0 |
| Firefly Field | 77,000, 98,000 | A firefly: 18,000, 22,000 | 13,996, 11,487 bytes | `Lantern` 1.6 to 0.0: the swarm is 12.4 to 13.2 from the lantern 6 s after it moves, and 29.9 to 40.5 |
| Flock Lab | 21,000 to 39,000; 25,000 to 59,000 (200,000 to 360,000 when a level starts) | The dog: 5,600, 6,200 | 18,797, 17,762 bytes | The flag 3 to 0: the sheep walk 13.3 in 2 s, and 0.0 |
| Flock Wall | 134,000, 126,000 at most | The ball: 78,000 | 19,902, 19,086 bytes | `arrive` of a bird 3.0 to 0.0: the birds are 3.0 to 3.3 from the middle of the wall after 2.5 s, and 35.5 to 36.4 |
| Hill Fort (2 squads) | 108,000, 144,000 | A tank of the enemy: 24,000, 28,000 | 19,495, 19,287 bytes | `flow` 3.0 to 0.0: the leader goes about 12 in 2 s, and 2.0 |
| Hive Guard | 36,000, 41,000 (117,000 with 12 bees at wave 8) | A bee: 14,000 to 20,000 | 12,135, 9,562 bytes | `follow` 2.0 to 0.0: a beetle is 0.45 from the path, and 17 |
| Last Seen | 44,000, 57,000 (about 850,000 when a level starts) | An officer: 24,000 | 19,129, 18,155 bytes | `Legs` 1.0 to 0.0: the thief walks about 5 in 1.5 s, and less than 0.5 |
| Living Land | 94,000 (145,000 at most) | An animal: 16,000 | 16,392, 13,332 bytes | The gene of food 1.5 to 0.0: a grazer eats the food 5 away, and does not move to it |
| Long Flight | 34,000 to 40,000; 54,000 | A hawk: 2,600, 3,700 | 14,647, 12,670 bytes | `flow` 1.0 to 0.0: the mean speed to the exit, 7.1, and 5.0 |
| Quiet Herd | 29,000, 31,000 | A deer: 22,000 to 29,000; 32,000 to 33,000 | 15,294, 13,072 bytes | `Legs` 1.0 to 0.0: the fox walks about 7 in 1.5 s, and about 0 |
| Rock Patrol | 103,000 to 300,000; 147,000 to 309,000 (with fights) | The ship: 43,000, 38,000 | 16,564, 15,607 bytes | `Engine` 1.0 to 0.0: the ship goes 27 to 28 in 1.5 s with up, and 0.0 |
| Sky Gallery | 175,000 to 190,000 (390,000 to 490,000 in round 4, with about 45 boids) | A leader: 54,000, 36,000 | 19,708, 19,101 bytes | `flee` of a drone 3.0 to 0.0: a drone goes 2.7 farther from a shot that misses in 0.4 s, and 0.0 |
| Spin Well | 245,000, 258,000 | A bat: 25,000; the lantern: 29,000 | 19,834, 19,341 bytes | `follow` of a leader 3.0 to 0.0: the leader climbs 6.0 up its lane in 1.5 s, and 0.0 |
| Swarm Table (40 boids) | 380,000 to 510,000; 260,000 to 415,000 | The ball: 47,000 to 94,000 | 19,862, 18,880 bytes | The rule `slope` 1.0 to 0.0: the ball falls 24.5 in 1 s, and 0.0 |
| Tag Yard | 36,000 to 39,000; 48,000 to 49,000 | A child: 19,000 to 20,000; 26,000 to 27,000 | 19,085, 15,027 bytes | `Escape` 2.0 to 0.0: 4 runners go 9.8 to 10.2 away from "it" in 1.5 s, and −0.8 to 3.4 |

- The steps of all the forks are far under the budgets. A new boid
  costs about 21,000 reductions: when a level of Last Seen starts, its
  step of the game takes about 850,000. A fork that adds many boids in
  one step can go over the budget of a step of the game (2,000,000).
- The cost of code in the restricted evaluation is not the cost of
  compiled code. A pattern of a map costs about 500 reductions for each
  key, and the access `map.key` in Elixir about 550, but `maps:get/2` and
  `Map.get/2` about 100. A call in a fun costs more when the fun has
  more variables. With small funs and `maps:get/2` in the code for each
  neighbor, a step of a child of Tag Yard went from 58,000 reductions
  to 19,000.
- A script has 20,000 bytes at most. The scripts of Ark Arena, Bloom
  Guard, Flock Wall, Hill Fort, Last Seen, Sky Gallery, Spin Well, Swarm
  Table and Tag Yard (in Erlang, and some in Elixir) have more than
  19,000 bytes: an addition to them can need a shorter part.

The VM in WebAssembly has no JIT: there, each number of time is larger,
but the reductions are the same.

## Notebooks

A notebook is a page of text with cells of code, and one live world
beside the text. The reader runs a cell, changes it, and runs it again:
the world changes while it moves. The notebooks are the 12 chapters of
the tutorial (`/notebooks/penguin-trek-1` to
`/notebooks/penguin-trek-12`). The list of the examples (`/examples`)
links to each notebook. The notebook of chapter 12 makes modules and
processes (`gen_boid`, a `GenServer`): it runs only in the VM of the
browser (free cells, below).

A notebook is a Markdown file of [`notebooks/`](notebooks): its name
gives its address (`penguin_trek_1.md` is `/notebooks/penguin-trek-1`).
`BoidsExamples.Notebook` reads the files when the app compiles. Each
block of Elixir or Erlang code at the top of the file is a cell
(`BoidsExamples.Markdown`, with `cells: true`), and a notebook has one
language. The file starts with a comment that tells how the page draws
the world:

```markdown
<!-- notebook: {"language": "elixir", "ground": "snow",
     "kinds": [{"name": "penguins", "shape": "penguin", "color": "ink", "size": 2.5}]} -->

# The title

The first paragraph is the summary of the notebook in the list.
```

| Key | Default | What |
|---|---|---|
| `language` | `"elixir"` | The language of the cells: `"elixir"` or `"erlang"`. |
| `ground` | `"none"` | The ground of the world, as in the spec of a fork. |
| `kinds` | | How the page draws the boids, as in the spec of a fork. A boid has the kind of its group, else the first kind. |
| `draw` | `{}` | The color of the blocked cells of each grid, as in the spec of a fork: `{"sea": "none"}` does not draw the grid `sea`. |
| `keys` | `false` | `true`: the page shows the arrows when the world starts. A rule of a boid gets the arrows that are down in `Seen`, as in a fork: `Map.get(seen, :keys, [])` (on a computer, `Seen` has no keys). |

**A cell.** A cell runs as the code of a fork (the allowlist, and the
budget of 5 seconds and 32 MB), in the process of the socket of the
page. A cell gets the variables of the nearest cell above it that ran
with no error, and the value of its last line shows below it, after the
text that the cell wrote (`IO.puts/1`, `IO.inspect/1,2`,
`io:format/1,2`: the first 64 KB). When a cell runs, the variables
that it changes also go to the cells below it that ran: the last run
wins, as in a shell, and a change of a cell does not run the cells
below it again (they can add a boid, for example). The cells below it
that use a changed variable say "A value above changed": run them
again to use the new value. **Run** on a cell first runs the cells
above it that did not run, or that changed after they ran (their note
says "Changed").

**The changes of the reader.** The reader can change each cell, and add
a cell below each cell (**Add a cell**). The changes stay in the
browser (`localStorage`, with the key `boids-notebook:SLUG`), so a
reload keeps them. A changed cell of the file has the button
**Original**, which puts back its code, and a cell of the reader has
the button **Remove**. **Remove all my changes**, at the end of the
text, removes all of them. When the file changes the code of a cell,
the change of the reader to that cell goes.

**Free cells.** In the VM of the browser of the visitor (GitHub Pages,
`BEAM_HOST=browser`), a cell has no allowlist: it can use all of Erlang
and Elixir (a module, a process, a message, a struct, `require`), with
the same budget, and the world of the page as above (a process that
the cell starts calls the world directly, as the code of a module of
the cell does: with no budget of a boid). That VM is the
visitor's own: it has no file and no secret of the visitor, and no TCP.
The code of a notebook comes only from its file and from the reader: a
notebook has no link that gives code (Share of the playground gives
code, so the playground keeps the allowlist). A cell with all of the VM
can change the pages that the VM serves, on the address of the site: so
a notebook must not get a link that gives code without the allowlist,
and the page tells the reader to run only code that they trust.

On a computer (`BOIDS_FORKS=code`), the cells keep the allowlist: the
socket of the notebook does not check the origin of the page, so any
page that the browser opens can send a cell to it. The text of a call
that the allowlist refuses tells that the notebook in the browser can
do it.

- `:boids.start_world/1` starts the world of the page, with `bounds:
  {{0, 0}, {Width, Height}}` (each from 40 to 400) and `wrap`. It gives
  `{:ok, World}`. A second call stops the world before it.
- `Notebook.game(World, Game, Steps)` starts the game of the world, as
  the keys `game` and `step` of a fork. `Steps` is a fun
  `fun(Tick, Game) -> Game`, or a list of 16 funs at most. At each tick,
  each step gets the game and gives it back; the page shows its
  `readings`, `message`, `marks` and `zones`, and the boids see it in
  `Seen`. A second call stops the game before it, with no error. A
  step with an error stops the game, and the page shows the error.
  `Notebook` is a part of the page only: on a computer, a game is a
  process of your own (chapter 12 of the tutorial).
- The other functions of the library for a world work as in a fork, on
  the world of the page only. `:boids.boid/2` gives all the options of a
  boid.
- `Mix.install([{:boids, "~> 0.1"}])` does nothing: the page has the
  library. The same first cell gets the library on a computer, so a
  notebook is also a complete script for `iex` or Livebook. A cell that
  uses the parts that only a fork has (`decide` and `act` with the
  budgets of a fork) runs only on the site.
- **Reset** stops the world, and clears the variables of the cells.

**Where it runs.** The cells run only where code forks run: in the
browser of the visitor (GitHub Pages), and on a computer with
`BOIDS_FORKS=code`. On Workers, the page shows the cells as text, with
a link to the same page on GitHub Pages.

**The protocol.** The page opens the socket of the scene `notebook`,
and sends `{"cell": {"notebook": SLUG, "index": N, "code": TEXT,
"order": [N, ...]}}`. `index` is the number of the cell: the cells of
the file are 0, 1, 2, ..., and a cell of the reader gets the next free
number. `order` is the numbers of all the cells, from the top (at most
200). The reply is `{"cell": {"index": N, "ok": true, "value": TEXT,
"output": TEXT, "stale": [N, ...]}}`, or `"ok": false` with `"errors"`
(each with its line) and `"output"`. `stale` is the cells below that
ran and use a changed variable (or a variable of a stale cell). Before
the reply of a cell that started a world, the socket sends the header
of the scene (`start`), and then its moments. `{"reset": true}` stops
the world.

**The page.** The page draws the world as the playground does
(`priv/assets/scene.js`): the boids, the rocks, the zones and the marks
of the game, and the grids that the cells set (`Boids.grids()`, the
same layer as the playground).

**Add a notebook.** Write the file in `notebooks/`, with the comment at
its top. `test/notebook_test.exs` runs each cell of the notebooks of
Penguin Trek, and checks what the text tells (the arrows, the leader
and its group, the rocks, the map, the seals, the storm, the chicks,
the bodies and the skuas, the turn of the reader of each chapter, and
the modules of chapter 12 in the VM of the browser): add a test like
it for a new notebook. The check of the pages on a phone opens each
notebook in the list of the examples.

## The settings

| Variable | Default | On Workers | What |
|---|---|---|---|
| `PORT` | `4000` | | The port of the server. |
| `BOIDS_TICK` | `50` | `100` | The milliseconds between two steps of a boid, and between two moments for the page. |
| `BOIDS_SCENES` | `8` | `4` | The scenes at one time. A visitor above this limit waits in a line (see [The limit of the scenes](#the-limit-of-the-scenes)). |
| `BOIDS_MAX` | `120` | `80` | The boids of a scene of the playground, and of a fork. |
| `BOIDS_FORKS` | `code` in a browser, else `off` | `off` | `code`: code forks run here (see [Code forks](#code-forks)). |

The VM in WebAssembly has one processor and no JIT, so the values on
Workers are lower. In `workerd` on a computer, four scenes with 231
boids at one time kept 10 moments in a second, and the VM used 42 MB.
These numbers are not from Cloudflare: measure there before you raise
the limits.

## The styles

The CSS of the site is `priv/assets/site.css`. Tailwind CSS 4 makes it
from [`assets/css/site.css`](assets/css/site.css), with
[tailwind.com](https://github.com/sntran/tailwind.com) (the dependency
`tailwind` in `mix.exs`, and the profile `site` in
[`config/config.exs`](config/config.exs)). The CSS is not in git: make
it before you start the site.

```sh
mix assets.build    # with --optimize: for the tests, the phone check and a computer
mix assets.deploy   # with --minify: for a release
```

`mix test` runs `mix assets.build` first. The build of beam.com
(`npm run build`, and `beam.com --target wasm32` for GitHub Pages) runs
`mix assets.deploy` after `mix compile`, so `app.com` has the CSS.

**A NIF or a file.** tailwind.com is a NIF when the `beam.com` of the
build has it (a build of BEAM.com with `nifs+=tailwind`). Else
`mix assets.build` downloads the file `tailwind.com` (about 23 MB) of the
release v0.6.1 of tailwind.com into `_build/ENV/lib/tailwind/priv`, one
time for each Mix environment. beam.com 0.1.0-rc.8 (the version in
`package.json`) has no NIF of tailwind.com, so its build downloads the
file.

**The optimizer.** `assets/css/site.css` uses new CSS: `@function`,
`@mixin` with `@apply --name`, `sibling-index()` and `pow()`. The
optimizer of tailwind.com lowers them for the browsers of today, but
only with `--optimize` or `--minify`. So use `mix assets.build` or
`mix assets.deploy`. With `mix tailwind site --watch` and no
`--optimize`, the CSS keeps `@mixin`, and a browser does not apply it.

**The parts of `assets/css/site.css`:**

1. **The tokens** (`@theme`, in `@layer theme`): the colors, the fonts,
   the scale of the text, the spacing, a radius and the weights of the
   fonts. Each color has one place: its value in `@theme`, and its value
   for the dark mode in `@layer base`. The canvas (`scene.js`,
   `words.js`) and the scripts of the games read the same variables
   (`--color-warm`). Flock Lab has a gold of its own (the class
   `flock-lab` of its `<html>`).
2. **The functions.** `--step(n)` gives the size of a step of the scale
   of the text. `--transparent(color, part)` gives a color that is
   transparent in part (the band and the keys on a field, on a phone).
3. **The components**: CSS mixins.
4. **`@layer base`**: a small reset, and the defaults of the elements
   (the body, the headings, the links, the buttons, the code, the
   tables).
5. **`@layer components`**: the classes that apply the mixins, and the
   styles that no utility class gives: the field and the parts that
   `scene.js` makes, the classes that `words.js` adds, the order of the
   parts on a phone, and the parts that the script of Flock Lab makes.

**The scale of the text.** The sizes of the text are the steps of a
modular scale, and only these: `--step(n)` is 15 px (the text of the
body) times 1.2, n times. The ratio 1.2 gives the steps that are nearest
to the sizes of the site before the scale, and it is good on a phone
too (the title is 31 px). Each step has its line height. The optimizer
gives each step as a number: the CSS has no variable for the sizes of
the text.

| Utility | Step | Size | Use |
|---|---|---|---|
| `text-xs` | −2 | 10.4 px | the readings in the bar of a phone |
| `text-sm` | −1 | 12.5 px | the labels, the buttons, the badges |
| `text-md` | 0 | 15 px | the text of the body, the notes, the legends |
| `text-lg` | 1 | 18 px | the lead of a page, the headings `h2`, the values of the readings |
| `text-xl` | 2 | 21.6 px | the headings `h2` of the documentation |
| `text-2xl` | 3 | 25.9 px | the stars of Duckling Line |
| `text-3xl` | 4 | 31.1 px | the title `h1` |

The code is one step smaller than the text around it:
`--step(-1, 1em)`. A text that a game draws on its canvas does not use
the scale.

**The font of the code.** The code of a page (Elixir, Erlang and shell)
uses [FIFO Code](https://mkfifo.com/blog/2026-10-06-fonts-and-colors)
(OFL), from mkfifo.com. Its files are in
[`priv/assets/fonts/`](priv/assets/fonts), with the license (`OFL.txt`):
the site has the font, so a page does not ask another site for it (in
CI, that site once gave the font with no header for CORS, and the
browser refused it). The font colors the code by itself, also while
the reader types in a cell: each language is a stylistic set (`ss01`
Elixir, `ss02` Erlang, `ss08` shell), and the colors are its two
palettes (`font-palette: light`, and `dark` in the dark mode). So the
site has no script for the colors of the code. The rules of the font
see one line at a time. The classes `elixir`, `erlang` and `sh` of a
`code`, a `pre` or a `textarea` choose the set.

**The components** (mixins, and the classes or elements that apply
them). One list of selectors applies each mixin, one time. The other
rules have only the differences:

| Mixin | Applied by | What it is |
|---|---|---|
| `--button` | `button`, `select` | a button: hover, focus, pressed, disabled. Its colors are custom properties (`--button-fill`, `--button-text`, `--button-edge`, `--button-hover`): `.main`, a pressed button and the blocks of Flock Lab change them |
| `--badge` | `.source`, `.tag`, `.rating` | a small label in a frame: LIVE, the tag of a game, the rating of a level |
| `--frame` | `.field`, `.notice`, `pre`, `textarea`, the code in a text of `/docs` | a frame with a ground |
| `--card` | `.card`, `.panel`, the result of Flock Lab | a part of a page in a border; the cards of `/examples` and `/docs` (`BoidsExamples.Card`: the title is the link, and its `::after` covers the card, so the card has one link and one focus ring) |
| `--page`, `--nav` | `.page` (and its `nav` and `footer`) | the column of a page, the navigation |
| `--strip` | `.strip` (with `.readings` and `.controls`) | the strip below a field |
| `--legend` | `.legend` | the colors of a field: a dot, a dart (`i.dart`) or a box (`i.box`) |
| `--notes` | `.notes` | the notes at the end of a page of a game |
| `--choices` | `.choices` | buttons with a name and a text (Ant Trail, Hive Guard) |
| `--prose` | `.doc` | the typography of the HTML of the Markdown |

The grids of cards (`/examples`, `/docs`) use `sibling-index()`: each
card comes into the page 40 ms after the card before it, with no motion
when the reader asks for less motion. A grid has one column on a phone,
two on a tablet and three on a computer
(`grid-cols-[repeat(auto-fill,minmax(18rem,1fr))]`); `/docs` has two on
a computer, in the column of the text.

**Add a style:**

- In a page, use the classes of the components, and utility classes for
  the layout of the page: `class="panel data-[state=done]:border-gold"`.
  A page has no `<style>` and no attribute `style` (a test checks this).
- A color: add it to `@theme`, and its dark value to `@layer base`. Then
  use `bg-NAME` and `text-NAME`, and `var(--color-NAME)` in a script.
- A size of a text: use a step (`text-sm` to `text-3xl`), not a size of
  your own.
- A part that repeats on many pages: a mixin in "The components", and a
  class that applies it in `@layer components`.
- A class that a script adds: a variant on the parent in the page
  (`[&>.on]:text-gold`), or a rule in `@layer components`. Do not give
  it the name of a utility class (`block`, `ring`, `hidden`): the
  utility class then applies too.

**Keep the CSS small.** The CSS has only what the site uses. These rules
keep it so, and `test/styles_test.exs` checks the last one:

- Tailwind CSS reads only the files of `@source` (`source(none)`: not
  the other files of the folder). A word of a text or of a script that is
  also the name of a utility class (`ring`, `hidden`, `table`) goes in
  `@source not inline(...)`.
- The CSS has no preflight and no default theme of Tailwind CSS. The
  reset in `@layer base` has only what the pages need. A new element
  (`img`, `hr`, `input`) can need a line there.
- A color that the canvas reads is in `@theme static`: the CSS has it
  also when no class uses it. The other tokens are in `@theme`: the CSS
  has each one only when the CSS uses it. The scale of the text, the
  spacing, the radius and the weights of the fonts are in
  `@theme inline`: a utility has the value, not a variable.
- Apply a mixin one time, to one list of selectors. Put only the
  differences in the other rules.
- Write the size of a text in a rule of the CSS as `font-size: --step(n)`,
  not in the shorthand `font`: the optimizer computes `pow()` only in a
  declaration with no `var()`.
- For a shadow, `tabular-nums` and a transition, use an arbitrary
  property (`[box-shadow:0_0_8px_#ffe27a]`): these utility classes add
  many custom properties `--tw-*` with their `@property` rules.
- Each class of the built CSS is in a page, in the HTML that `lib/` or a
  game makes, or in a script. Remove a rule that no page uses.
- Measure: `mix assets.deploy`, then
  `gzip -9c priv/assets/site.css | wc -c`.

## Tests

```sh
cd examples
mix test
```

The tests of the site check the addresses and the old addresses, the
navigation of each page, the pages of the documentation and each of
their links (`test/docs_test.exs`), the base path of each page, the
scenes (`test/scenes_test.exs`), the demo of each row of the table of
the rules, the pointer as their target, the hawk and the blocks, and
the hawk that follows the cursor (`test/rules_test.exs`), the code
forks: the allowlist in Erlang and in Elixir, the budgets, the setting,
and the fork of each game in the two languages (`test/fork_test.exs`),
and the CSS:
no mixin and no function left after the optimizer, the steps of the
scale of the text, no class that no page uses, and no `<style>` in a
page (`test/styles_test.exs`).

The tests of the games and of the forks wait for the boids in real
time: all the tests take more than 20 minutes on one runner of CI. CI
runs them in 3 parts, each on a runner of its own. To run one part:

```sh
MIX_TEST_PARTITION=1 mix test --partitions 3
```
