// The check of the gestures and the motion (priv/assets/sense.js) in
// Chromium, with fake sensors and many fingers at one time:
//
//     node sense_check.js [ADDRESS]
//     npm run sense -- [ADDRESS]      (at the root of the repository)
//
// ADDRESS is the address of the site (http://localhost:4000 by default).
// The demo page of the check is in this file: the browser of the check
// gets it at ADDRESS/sense-check, and the site does not have it. It has a
// scene of the playground, and records the values and the events of
// `scene.sense`. The check opens it:
//
// - on a computer, with the mouse, the keys, the wheel and a fake
//   controller;
// - on a phone in portrait (the world turned), with touch (many fingers
//   at one time, with Input.dispatchTouchEvent of CDP) and the fake
//   sensors of `window.__sense`: the permission of iOS (yes and no), no
//   sensors, the tilt, the heading, the aim, a shake and face down;
// - on a phone in portrait with `turn: "down"`;
// - on a phone with the virtual sensors of Chromium (CDP), on the page
//   and in a frame of the same origin, as on GitHub Pages.
//
// It fails when an input does not change its value or give its event as
// it must, when the page sends more than one message for each moment, or
// when a page has an error. The exit status is 1 when a check fails.
"use strict";
const { chromium } = require("playwright");

const base = (process.argv[2] || "http://localhost:4000").replace(/\/$/, "");
const computer = { viewport: { width: 1280, height: 800 } };
const phone = { viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true };
const wait = (ms) => new Promise((done) => setTimeout(done, ms));
const fails = [];
let passed = 0;

function check(what, good, detail) {
  if (good) { passed++; return; }
  fails.push(`${what}${detail === undefined ? "" : ": " + JSON.stringify(detail)}`);
}
const near = (a, b, within) => Math.abs(a - b) <= within;

// The demo page: a scene of the playground with the inputs of `?use=`.
const demo = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>The check of the gestures and the motion</title>
<link rel="stylesheet" href="/assets/site.css">
</head>
<body>
<div class="page">
  <div class="field">
    <canvas id="field" width="1600" height="900" role="img" aria-label="A field for the check"></canvas>
    <span class="source" id="source">Connecting</span>
  </div>
  <p id="help"></p>
  <div class="readings" id="readings"></div>
</div>
<script src="/assets/scene.js"></script>
<script>
  var params = new URLSearchParams(location.search);
  var use = {};
  (params.get("use") || "").split(",").filter(Boolean).forEach(function (name) { use[name] = "check " + name; });
  if (use.tap) { use.tap = ["check tap", "check burst"]; }
  if (use.sticks) { use.sticks = ["move", "aim"]; }
  // The inputs of ?quiet= have no part in the line of the controls.
  (params.get("quiet") || "").split(",").filter(Boolean).forEach(function (name) { use[name] = false; });
  window.got = [];
  var on = {};
  ["tap", "hold", "press", "drag", "flick", "pinch", "twist", "spin", "pull", "shake", "face", "motion", "calibrate"].forEach(function (name) {
    on[name] = function (data) {
      window.got.push([name, JSON.parse(JSON.stringify(data))]);
      if (name === "tap") { scene.sense.post({tap: data.count}); }
    };
  });
  var turn = params.get("turn");
  var scene = Boids.scene({
    name: "playground", canvas: document.getElementById("field"),
    source: document.getElementById("source"), readings: document.getElementById("readings"),
    turn: turn === "down" ? "down" : undefined,
    onOpen: function () {
      scene.send({scene: {box: [160, 90], wrap: true, kinds: [{name: "dots", count: 3, speed: [2, 4], shape: "dot", size: 1, rules: [["wander", 1]]}]}});
    },
    sense: {
      use: use, on: on,
      // ?motion=off: a game with no motion of the phone.
      motion: params.get("motion") === "off" ? false : undefined,
      help: params.get("help") === "field" ? undefined : document.getElementById("help"),
      send: function (sense) { return {t: [Math.round(sense.tilt.x * 100) / 100, Math.round(sense.tilt.y * 100) / 100]}; }
    }
  });
</script>
</body>
</html>`;

// A context of the browser that gets the demo page at ADDRESS/sense-check,
// and, with a frame, the page with a frame at ADDRESS/sense-frame.
async function context(browser, options, init) {
  const ctx = await browser.newContext(options);
  await ctx.route(/\/sense-check(\?.*)?$/, (route) => route.fulfill({ contentType: "text/html", body: demo }));
  await ctx.route(/\/sense-frame(\?.*)?$/, (route) => {
    const query = new URL(route.request().url()).search;
    // The frame of the start page of beam.com (GitHub Pages): the same
    // origin, and the same attribute allow.
    route.fulfill({
      contentType: "text/html",
      body: `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Frame</title></head>
<body><iframe id="app" title="The app" allow="clipboard-read; clipboard-write; fullscreen" src="/sense-check${query}" width="390" height="844"></iframe></body></html>`
    });
  });
  if (init) { await ctx.addInitScript(init); }
  return ctx;
}

// Open the demo page, and wait for the scene and the sense. `before`
// gets the page before it opens the address.
async function open(ctx, query, frame, before) {
  const page = await ctx.newPage();
  if (before) { await before(page); }
  const errors = [];
  page.on("pageerror", (error) => errors.push(String(error)));
  const sent = [], moments = [];
  page.on("websocket", (ws) => {
    ws.on("framesent", (f) => { if (typeof f.payload === "string" && /"(t|tap)":/.test(f.payload)) { sent.push([Date.now(), f.payload]); } });
    ws.on("framereceived", (f) => { if (typeof f.payload === "string" && f.payload.startsWith('{"m"')) { moments.push(Date.now()); } });
  });
  await page.goto(`${base}/${frame ? "sense-frame" : "sense-check"}?${query}`);
  const target = frame ? page.frames().find((f) => f.url().includes("/sense-check")) : page;
  await target.waitForFunction(() => window.Boids && window.Boids.scenes[0] && window.Boids.scenes[0].sense.ready && window.Boids.scenes[0].view().box, null, { timeout: 15000 });
  const box = await target.locator("canvas").boundingBox();
  return { page, target, errors, sent, moments, box };
}

const sense = (t) => t.evaluate(() => JSON.parse(JSON.stringify(window.Boids.scenes[0].sense)));
const got = (t, name) => t.evaluate((n) => window.got.filter((e) => e[0] === n).map((e) => e[1]), name);
const clear = (t) => t.evaluate(() => { window.got = []; });
const toWorld = (t, x, y) => t.evaluate((p) => window.Boids.scenes[0].toWorld({ clientX: p[0], clientY: p[1] }), [x, y]);

// Wait until a function of the page is true, or note a failure.
async function until(t, what, fn, arg, ms) {
  try {
    await t.waitForFunction(fn, arg, { timeout: ms || 3000 });
    passed++;
    return true;
  } catch (error) {
    fails.push(`${what}: ${JSON.stringify(await sense(t).catch(() => null))}`);
    return false;
  }
}
const holds = (t, what, expression, ms) =>
  until(t, what, (e) => new Function("s", `return ${e};`)(window.Boids.scenes[0].sense), expression, ms);

// Fingers on the screen, with Input.dispatchTouchEvent: each point is
// [x, y], and its place in the list is its id.
async function fingers(cdp, type, points) {
  await cdp.send("Input.dispatchTouchEvent", { type, touchPoints: points.map((p, id) => ({ x: p[0], y: p[1], id })) });
}
// A path of one finger, or of more fingers at one time: `paths` has a
// function of t (from 0 to 1) for each finger.
async function gesture(cdp, paths, steps, ms) {
  const at = (t) => paths.map((path) => path(t));
  await fingers(cdp, "touchStart", at(0));
  for (let i = 1; i <= steps; i++) { await wait(ms / steps); await fingers(cdp, "touchMove", at(i / steps)); }
  return async (pause) => { if (pause) { await wait(pause); } await fingers(cdp, "touchEnd", []); };
}
const line = (x0, y0, x1, y1) => (t) => [x0 + (x1 - x0) * t, y0 + (y1 - y0) * t];

// --- On a computer -------------------------------------------------------

async function onComputer(browser) {
  // A fake controller: navigator.getGamepads gives window.__pads.
  const ctx = await context(browser, computer, () => {
    window.__pads = [];
    navigator.getGamepads = () => window.__pads;
  });

  // The motion: the mouse and the keys.
  let p = await open(ctx, "use=tilt,heading,aim,shake,face");
  let t = p.target, b = p.box;
  const cx = b.x + b.width / 2, cy = b.y + b.height / 2;
  await holds(t, "computer: no motion sensors gives the state none", "s.motion === 'none'", 4000);
  check("computer: the event motion tells none", (await got(t, "motion")).some((m) => m.state === "none"));
  const help = await t.locator("#help").textContent();
  check("computer: the line of the controls", help.includes("The arrows or the mouse: check tilt") && help.includes("N (hold it longer for a hard shake): check shake") &&
    help.includes("Hold F: check face") && help.includes("The wheel or Q and E: check heading") && help.includes("The mouse: check aim"), help);
  await p.page.mouse.move(cx, cy);
  await p.page.keyboard.down("ArrowRight");
  await holds(t, "computer: the key right tilts to +x, from the keys", "s.tilt.x > 0.95 && Math.abs(s.tilt.y) < 0.05 && s.tilt.from === 'keys'");
  await p.page.keyboard.up("ArrowRight");
  await p.page.keyboard.down("ArrowUp");
  await holds(t, "computer: the key up tilts to +y", "s.tilt.y > 0.95 && Math.abs(s.tilt.x) < 0.05");
  await p.page.keyboard.up("ArrowUp");
  await holds(t, "computer: no key gives no tilt", "Math.abs(s.tilt.x) < 0.02 && Math.abs(s.tilt.y) < 0.02");
  await p.page.mouse.move(b.x + b.width * 0.9, cy, { steps: 4 });
  await holds(t, "computer: the mouse at the side tilts to +x, from the mouse", "Math.abs(s.tilt.x - 0.8) < 0.03 && Math.abs(s.tilt.y) < 0.03 && s.tilt.from === 'mouse'");
  await p.page.mouse.move(cx, b.y + b.height * 0.05, { steps: 4 });
  await holds(t, "computer: the mouse at the top tilts to +y", "Math.abs(s.tilt.y - 0.9) < 0.03 && Math.abs(s.tilt.x) < 0.03");
  // A game with the tilt and no sticks: the left stick of a controller
  // gives the tilt, in place of the mouse.
  await t.evaluate(() => { window.__pads = [{ index: 0, connected: true, axes: [1, 0, 0, 0], buttons: [] }]; });
  await holds(t, "computer: the left stick of a controller tilts to +x, from the stick", "s.tilt.x > 0.97 && Math.abs(s.tilt.y) < 0.03 && s.tilt.from === 'stick'");
  await t.evaluate(() => { window.__pads = []; });
  await holds(t, "computer: the stick at rest gives no tilt", "Math.abs(s.tilt.x) < 0.02 && Math.abs(s.tilt.y) < 0.02 && s.tilt.from === 'stick'");
  // The aim: the point under the mouse.
  await p.page.mouse.move(b.x + b.width * 0.25, b.y + b.height * 0.25, { steps: 4 });
  await holds(t, "computer: the aim is the point under the mouse", "Math.abs(s.aim[0] - 40) < 1 && Math.abs(s.aim[1] - 67.5) < 1");
  // The left stick of a controller moves the aim from there, as a cursor.
  await t.evaluate(() => { window.__pads = [{ index: 0, connected: true, axes: [1, 0, 0, 0], buttons: [] }]; });
  await holds(t, "computer: the left stick of a controller moves the aim", "s.aim[0] > 60 && Math.abs(s.aim[1] - 67.5) < 1");
  await t.evaluate(() => { window.__pads = []; });
  // The heading: the wheel (15 degrees for 100), and Q.
  let h0 = (await sense(t)).heading;
  await p.page.mouse.move(cx, cy);
  await p.page.mouse.wheel(0, -200);
  await holds(t, "computer: the wheel turns the heading", `Math.abs(s.heading - ${h0} - ${30 * Math.PI / 180}) < 0.01`);
  h0 = (await sense(t)).heading;
  await p.page.keyboard.down("KeyQ");
  await wait(500);
  await p.page.keyboard.up("KeyQ");
  const h1 = (await sense(t)).heading;
  check("computer: Q turns the heading counter-clockwise, half a turn in a second", near(h1 - h0, Math.PI / 2, 0.35), h1 - h0);
  check("computer: the wheel does not scroll the page", (await p.page.evaluate(() => window.scrollY)) === 0);
  // A shake: N, and N held for longer.
  await clear(t);
  await p.page.keyboard.press("KeyN");
  await p.page.keyboard.down("KeyN");
  await wait(700);
  await p.page.keyboard.up("KeyN");
  const shakes = await got(t, "shake");
  check("computer: N gives a shake, and a longer N a hard shake", shakes.length === 2 && shakes[0].strength < 0.5 && shakes[1].strength === 1, shakes);
  // Face down while F is held.
  await p.page.keyboard.down("KeyF");
  await holds(t, "computer: F held is face down", "s.face === 'down'");
  await p.page.keyboard.up("KeyF");
  await holds(t, "computer: F up is face up", "s.face === 'up'");
  const faces = await got(t, "face");
  check("computer: the events face", faces.length === 2 && faces[0].down === true && faces[1].down === false, faces);
  // The messages: at most one for each moment, while the mouse moves.
  await wait(300);
  const from = Date.now();
  for (let i = 0; i < 40; i++) { await p.page.mouse.move(b.x + b.width * (0.2 + 0.015 * i), cy); await wait(25); }
  await wait(200);
  const sent = p.sent.filter((s) => s[0] >= from).length, moments = p.moments.filter((m) => m >= from).length;
  check("computer: at most one message for each moment", sent > 3 && sent <= moments + 1, { sent, moments });
  check("computer: no error on the page of the motion", p.errors.length === 0, p.errors);
  await p.page.close();

  // The gestures with the mouse and the keys.
  p = await open(ctx, "use=tap,hold,press,drag,flick,pinch,twist,spin,pull");
  t = p.target; b = p.box;
  const m = p.page.mouse, k = p.page.keyboard;
  const x = b.x + b.width / 2, y = b.y + b.height / 2;
  check("computer: the field does not scroll the page with a touch", (await t.evaluate(() => getComputedStyle(document.querySelector("canvas")).touchAction)) === "none");
  // A click is a tap, a right click a tap of two fingers.
  await clear(t);
  await m.click(b.x + b.width * 0.25, b.y + b.height * 0.5);
  await m.click(b.x + b.width * 0.75, b.y + b.height * 0.5, { button: "right" });
  await wait(200);
  let taps = await got(t, "tap");
  const want = await toWorld(t, b.x + b.width * 0.25, b.y + b.height * 0.5);
  check("computer: a click is a tap at its point, a right click a tap of two", taps.length === 2 && taps[0].count === 1 && taps[0].side === "left" &&
    near(taps[0].point[0], want[0], 0.2) && near(taps[0].point[1], want[1], 0.2) && taps[1].count === 2 && taps[1].side === "right", taps);
  check("computer: the page sends the tap with the next moment", p.sent.some((s) => s[1].includes('"tap":2')), p.sent.slice(-3));
  // A long press.
  await clear(t);
  await m.move(x, y); await m.down(); await wait(700); await m.up();
  check("computer: a press of 0.7 s is a long press, and not a tap", (await got(t, "hold")).length === 1 && (await got(t, "tap")).length === 0);
  // A press of each side: the mouse, and the keys Z and /.
  await clear(t);
  await m.move(b.x + 20, y); await m.down(); await m.up();
  await k.press("KeyZ"); await k.press("/");
  const presses = await got(t, "press");
  check("computer: the presses of each side", presses.length === 6 && presses[0].down && presses[0].side === "left" && !presses[1].down &&
    presses[2].side === "left" && presses[2].id === "key" && presses[4].side === "right", presses);
  // A slow drag, and no flick.
  await clear(t);
  await m.move(x - 100, y); await m.down();
  await m.move(x + 100, y, { steps: 10 }); await wait(250); await m.up();
  const drags = await got(t, "drag");
  const unit = (await t.evaluate(() => window.Boids.scenes[0].view().unit));
  const dx = drags.reduce((sum, d) => sum + d.change[0], 0), dy = drags.reduce((sum, d) => sum + d.change[1], 0);
  check("computer: a drag gives its way in units of the world", drags[0].phase === "start" && drags[drags.length - 1].phase === "end" && near(dx, 200 / unit, 0.5) && near(dy, 0, 0.3), { dx, dy, want: 200 / unit });
  check("computer: a slow drag is no flick", (await got(t, "flick")).length === 0);
  // A flick: a fast drag to +x.
  await clear(t);
  await m.move(x - 100, y); await m.down(); await m.move(x + 100, y, { steps: 5 }); await m.up();
  const flicks = await got(t, "flick");
  check("computer: a fast drag is a flick to +x", flicks.length === 1 && flicks[0].velocity[0] > 50 && Math.abs(flicks[0].velocity[1]) < flicks[0].velocity[0] / 5, flicks);
  // A pull down on the screen, and Space held for one second.
  await clear(t);
  await m.move(x, y - 60); await m.down(); await m.move(x, y + 60, { steps: 6 }); await wait(150); await m.up();
  let pulls = await got(t, "pull");
  let end = pulls[pulls.length - 1];
  const strength = Math.min(1, 120 / (0.35 * Math.min(b.width, b.height)));
  check("computer: a pull gives its strength and its way at the release", end.phase === "end" && near(end.strength, strength, 0.03) && end.vector[1] < 0 && near(end.vector[0], 0, 0.3), { end, strength });
  await clear(t);
  await k.down("Space"); await wait(1100); await k.up("Space");
  pulls = await got(t, "pull");
  end = pulls[pulls.length - 1];
  check("computer: Space held for one second is a pull of the strength 1", pulls[0].phase === "start" && end.phase === "end" && end.strength === 1 && end.vector[1] < 0, end);
  // A circle of the mouse around the middle of the field: one turn.
  await clear(t);
  const r = b.height * 0.35, before = (await sense(t)).spin;
  await m.move(x + r, y); await m.down();
  for (let i = 1; i <= 36; i++) { const a = i / 36 * 2 * Math.PI; await m.move(x + r * Math.cos(a), y - r * Math.sin(a)); }
  await m.up();
  const spun = (await sense(t)).spin - before;
  check("computer: a drag across the middle spins nothing", near(before, 0, 0.01), before);
  check("computer: a drag in a circle counter-clockwise spins one turn", near(spun, 2 * Math.PI, 0.2), spun);
  // A pinch: Ctrl and the wheel, and the keys - and +. A twist: Shift and the wheel.
  await clear(t);
  await m.move(x, y);
  await k.down("Control"); await m.wheel(0, -100); await k.up("Control");
  await k.press("Equal"); await k.press("Minus");
  await k.down("Shift"); await m.wheel(0, -100); await k.up("Shift");
  await wait(100);
  const pinches = await got(t, "pinch"), twists = await got(t, "twist");
  check("computer: Ctrl and the wheel, + and - are pinches", pinches.length === 3 && pinches[0].change > 1.2 && near(pinches[1].change, 1.1, 0.001) && near(pinches[2].change, 1 / 1.1, 0.001), pinches);
  check("computer: Shift and the wheel is a twist counter-clockwise", twists.length === 1 && near(twists[0].change, 15 * Math.PI / 180, 0.001), twists);
  check("computer: Ctrl and the wheel do not zoom the page", (await p.page.evaluate(() => window.visualViewport.scale)) === 1);
  check("computer: no error on the page of the gestures", p.errors.length === 0, p.errors);
  await p.page.close();

  // An input with false gives its events, and has no part in the line.
  p = await open(ctx, "use=hold,press&quiet=press");
  t = p.target; b = p.box;
  const quiet = await t.locator("#help").textContent();
  check("computer: an input with false has no part in the line of the controls", quiet === "Click and hold: check hold.", quiet);
  await clear(t);
  await p.page.mouse.click(b.x + b.width / 2, b.y + b.height / 2);
  check("computer: an input with false gives its events", (await got(t, "press")).length === 2);
  await p.page.close();

  // A game with the tilt, a tap and a pinch, and no motion (Bloom Guard):
  // Shift and a click is a tap of two, and the wheel alone is a pinch.
  p = await open(ctx, "use=tilt,tap,pinch&motion=off");
  t = p.target; b = p.box;
  await holds(t, "computer: a game with no motion has the state off", "s.motion === 'off'");
  const help3 = await t.locator("#help").textContent();
  check("computer: the line of a game with a pinch and no heading", help3.includes("The arrows or the mouse: check tilt") &&
    help3.includes("Right click, or Shift and a click: check burst") && help3.includes("The wheel, or - and +: check pinch"), help3);
  await clear(t);
  await p.page.mouse.move(b.x + b.width / 2, b.y + b.height / 2);
  await p.page.keyboard.down("Shift");
  await p.page.mouse.click(b.x + b.width / 2, b.y + b.height / 2);
  await p.page.keyboard.up("Shift");
  await p.page.mouse.wheel(0, -100);
  await wait(150);
  const shiftTaps = await got(t, "tap"), wheelPinches = await got(t, "pinch");
  check("computer: Shift and a click is a tap of two", shiftTaps.length === 1 && shiftTaps[0].count === 2, shiftTaps);
  check("computer: the wheel alone is a pinch in a game with no heading", wheelPinches.length === 1 && wheelPinches[0].change > 1.2, wheelPinches);
  check("computer: the wheel of the pinch does not scroll the page", (await p.page.evaluate(() => window.scrollY)) === 0);
  await p.page.keyboard.down("ArrowLeft");
  await holds(t, "computer: with no motion, the key left tilts to -x", "s.tilt.x < -0.95 && s.tilt.from === 'keys'");
  await p.page.keyboard.up("ArrowLeft");
  check("computer: no error on the page with no motion", p.errors.length === 0, p.errors);
  await p.page.close();

  // The sticks: the keys, the mouse and a controller.
  p = await open(ctx, "use=sticks,heading");
  t = p.target; b = p.box;
  const help2 = await t.locator("#help").textContent();
  check("computer: the line of the sticks", help2.includes("W, A, S and D: move") && help2.includes("The arrows or the mouse button: aim"), help2);
  await p.page.keyboard.down("KeyW");
  await holds(t, "computer: W is the left stick to +y", "Math.abs(s.sticks.left.y - 1) < 0.01 && s.sticks.left.down");
  await p.page.keyboard.down("KeyD");
  await holds(t, "computer: W and D are the left stick to +x and +y", "Math.abs(s.sticks.left.x - Math.SQRT1_2) < 0.01 && Math.abs(s.sticks.left.y - Math.SQRT1_2) < 0.01");
  await p.page.keyboard.up("KeyW"); await p.page.keyboard.up("KeyD");
  await p.page.keyboard.down("ArrowLeft");
  await holds(t, "computer: the key left is the right stick to -x", "Math.abs(s.sticks.right.x + 1) < 0.01 && s.sticks.left.x === 0");
  await p.page.keyboard.up("ArrowLeft");
  await p.page.mouse.move(b.x + b.width * 0.9, b.y + b.height / 2);
  await p.page.mouse.down();
  await holds(t, "computer: the mouse button aims the right stick from the middle", "Math.abs(s.sticks.right.x - 1) < 0.01 && Math.abs(s.sticks.right.y) < 0.01 && s.sticks.right.down");
  await p.page.mouse.up();
  await holds(t, "computer: no button and no key: the sticks are at rest", "s.sticks.right.x === 0 && !s.sticks.right.down && !s.sticks.left.down");
  // A controller: its left stick up and its right stick to the right.
  await t.evaluate(() => { window.__pads = [{ index: 0, connected: true, axes: [0, -1, 1, 0], buttons: [] }]; });
  await holds(t, "computer: the sticks of a controller are the two sticks", "Math.abs(s.sticks.left.y - 1) < 0.01 && Math.abs(s.sticks.right.x - 1) < 0.01");
  h0 = (await sense(t)).heading;
  for (let i = 1; i <= 8; i++) {
    const a = i / 8 * Math.PI / 2;
    await t.evaluate((v) => { window.__pads[0].axes = [0, 0, Math.cos(v), -Math.sin(v)]; }, a);
    await wait(50);
  }
  const h2 = (await sense(t)).heading;
  check("computer: a quarter circle of the right stick turns the heading a quarter turn", near(h2 - h0, Math.PI / 2, 0.05), h2 - h0);
  await t.evaluate(() => { window.__pads = []; });
  await holds(t, "computer: no controller: the sticks are at rest", "s.sticks.left.y === 0 && s.sticks.right.x === 0");
  check("computer: no error on the page of the sticks", p.errors.length === 0, p.errors);
  await p.page.close();
  await ctx.close();
}

// --- On a phone ----------------------------------------------------------

async function onPhone(browser) {
  // iOS: a tap asks for the motion, and the person says yes.
  let ctx = await context(browser, phone, () => { window.__sense = { permission: "granted" }; });
  let p = await open(ctx, "use=tilt,heading,shake,face");
  let t = p.target, b = p.box;
  check("phone: the world is turned", (await t.evaluate(() => window.Boids.scenes[0].view().turn)) === 1);
  await holds(t, "phone (iOS): the motion waits for a tap", "s.motion === 'ask'");
  check("phone (iOS): one button asks for the motion", (await t.locator(".sense-start").count()) === 1 && (await t.locator(".sense-start").textContent()) === "Tap to start the motion");
  await t.locator(".sense-start").tap();
  await holds(t, "phone (iOS): after the yes, the motion waits for its readings", "s.motion === 'wait'");
  check("phone (iOS): the button goes", (await t.locator(".sense-start").count()) === 0);
  await t.evaluate(() => window.__sense.pose(0, 45, 0));
  await holds(t, "phone: a reading starts the motion", "s.motion === 'on'");
  const help = await t.locator("#help").textContent();
  check("phone: the line of the controls", help.includes("Tilt the phone: check tilt") && help.includes("Shake the phone: check shake") &&
    help.includes("Turn the phone face down: check face") && help.includes("Turn the phone flat on a table: check heading"), help);
  // The tilt, from raw readings: the right side down (gamma), then the top up (beta).
  await t.evaluate(() => window.__sense.pose(0, 45, 20));
  await holds(t, "phone: the right side down tilts to the right of the screen: -y of the turned world", "s.tilt.y < -0.45 && s.tilt.y > -0.65 && Math.abs(s.tilt.x) < 0.05");
  await t.evaluate(() => window.__sense.pose(0, 65, 0));
  await holds(t, "phone: the top up tilts to the bottom of the screen: -x of the turned world", "Math.abs(s.tilt.x + 0.8) < 0.03 && Math.abs(s.tilt.y) < 0.03");
  await t.evaluate(() => window.__sense.tilt(1, 0));
  await holds(t, "phone: __sense.tilt(1, 0) tilts to the right of the screen, from the motion", "s.tilt.y < -0.97 && Math.abs(s.tilt.x) < 0.03 && s.tilt.from === 'motion'");
  await t.evaluate(() => window.__sense.tilt(0, -1));
  await holds(t, "phone: __sense.tilt(0, -1) tilts to the top of the screen: +x of the turned world", "s.tilt.x > 0.97 && Math.abs(s.tilt.y) < 0.03");
  // The filter: a reading that shakes by 1 degree changes the tilt by little.
  await t.evaluate(() => window.__sense.tilt(0, 0));
  await wait(600);
  const shaken = await t.evaluate(async () => {
    const values = [];
    for (let i = 0; i < 40; i++) {
      window.__sense.pose(0, 45 + (i % 2 ? 1 : -1), 0);
      await new Promise((done) => requestAnimationFrame(done));
      values.push(window.Boids.scenes[0].sense.tilt.x);
    }
    return Math.max(...values.slice(20)) - Math.min(...values.slice(20));
  });
  check("phone: the filter: readings that shake by 2 degrees (0.08 of the tilt) change the tilt by less than 0.03", shaken < 0.03, shaken);
  // The heading: the phone turns 30 degrees counter-clockwise.
  await t.evaluate(() => window.__sense.pose(0, 0, 0));
  await wait(400);
  let h0 = (await sense(t)).heading;
  await t.evaluate(() => window.__sense.turn(30));
  await holds(t, "phone: the phone turns 30 degrees, and the heading too", `Math.abs(s.heading - ${h0} - ${Math.PI / 6}) < 0.01`);
  await t.evaluate(() => window.__sense.turn(-60));
  await holds(t, "phone: the phone turns back 60 degrees", `Math.abs(s.heading - ${h0} + ${Math.PI / 6}) < 0.01`);
  // A shake, and face down.
  await clear(t);
  await t.evaluate(() => window.__sense.shake(0.8));
  await wait(600);
  await t.evaluate(() => window.__sense.shake(0.3));
  await wait(600);
  const shakes = await got(t, "shake");
  check("phone: a shake has its strength, and a small motion is no shake", shakes.length === 1 && near(shakes[0].strength, 0.8, 0.02), shakes);
  await t.evaluate(() => window.__sense.face("down"));
  await holds(t, "phone: face down", "s.face === 'down'");
  await t.evaluate(() => window.__sense.face("up"));
  await holds(t, "phone: face up", "s.face === 'up'");
  check("phone: the events face", JSON.stringify(await got(t, "face")) === '[{"down":true},{"down":false}]', await got(t, "face"));
  check("phone: no error on the page of the motion", p.errors.length === 0, p.errors);
  await p.page.close();

  // The aim of a light gun: a calibration, then the phone points.
  p = await open(ctx, "use=aim,tap&help=field");
  t = p.target; b = p.box;
  await t.locator(".sense-start").tap();
  await t.evaluate(() => window.__sense.pose(0, 90, 0));
  await holds(t, "phone: the aim asks for a calibration", "s.motion === 'on' && !document.querySelector('.sense-note').hidden && document.querySelector('.sense-note').textContent === 'Hold the phone at the middle, and tap'");
  const cdp = await ctx.newCDPSession(p.page);
  await clear(t);
  await (await gesture(cdp, [line(b.x + b.width / 2, b.y + b.height / 2, b.x + b.width / 2, b.y + b.height / 2)], 1, 30))();
  await holds(t, "phone: the tap is a calibration: the aim is at the middle", "Math.abs(s.aim[0] - 80) < 0.5 && Math.abs(s.aim[1] - 45) < 0.5 && document.querySelector('.sense-note').hidden");
  check("phone: the tap of the calibration is no tap of the game", (await got(t, "calibrate")).length === 1 && (await got(t, "tap")).length === 0);
  const span = 50 * b.width / b.height;
  await t.evaluate(() => window.__sense.pose(10, 90, 0));
  const y1 = (1 - (0.5 - 10 / span)) * 90;
  await holds(t, "phone: the phone turns 10 degrees to the left: the aim goes to the left of the screen (+y of the turned world)", `Math.abs(s.aim[1] - ${y1}) < 1.5 && Math.abs(s.aim[0] - 80) < 1.5`);
  await t.evaluate(() => window.__sense.pose(0, 100, 0));
  await holds(t, "phone: the phone points 10 degrees up: the aim goes up the screen (+x of the turned world)", `Math.abs(s.aim[0] - ${(1 - (0.5 - 10 / 50)) * 160}) < 1.5 && Math.abs(s.aim[1] - 45) < 1.5`);
  await clear(t);
  await (await gesture(cdp, [line(b.x + 50, b.y + 50, b.x + 50, b.y + 50)], 1, 30))();
  await wait(100);
  check("phone: after the calibration, a tap is a tap of the game", (await got(t, "tap")).length === 1);
  check("phone: no error on the page of the aim", p.errors.length === 0, p.errors);
  await p.page.close();
  await ctx.close();

  // iOS: the person says no.
  ctx = await context(browser, phone, () => { window.__sense = { permission: "denied" }; });
  p = await open(ctx, "use=tilt,tap");
  t = p.target;
  await t.locator(".sense-start").tap();
  await holds(t, "phone (iOS): no from the person gives the state denied", "s.motion === 'denied'");
  check("phone (iOS): the page gets the event motion denied", (await got(t, "motion")).some((m) => m.state === "denied"));
  const help2 = await t.locator("#help").textContent();
  check("phone (iOS): after a no, the line has no motion", !help2.includes("Tilt") && help2.includes("Tap: check tap"), help2);
  await p.page.close();
  await ctx.close();

  // iOS, and a game with no motion: no button, no reading, no tilt.
  ctx = await context(browser, phone, () => { window.__sense = { permission: "granted" }; });
  p = await open(ctx, "use=tilt,tap&motion=off");
  t = p.target;
  await holds(t, "phone: a game with no motion has the state off", "s.motion === 'off'");
  check("phone: a game with no motion shows no button for the motion", (await t.locator(".sense-start").count()) === 0);
  await t.evaluate(() => window.__sense.tilt(1, 0));
  await wait(300);
  const still = await sense(t);
  check("phone: a game with no motion gets no tilt from the phone", still.motion === "off" && still.tilt.x === 0 && still.tilt.y === 0, still.tilt);
  const help4 = await t.locator("#help").textContent();
  check("phone: the line of a game with no motion has no tilt", !help4.includes("Tilt") && help4.includes("Tap: check tap"), help4);
  await p.page.close();
  await ctx.close();

  // A browser with no motion sensors.
  ctx = await context(browser, phone, () => { window.__sense = { sensors: false }; });
  p = await open(ctx, "use=tilt,shake");
  t = p.target;
  await holds(t, "phone: no sensors gives the state none", "s.motion === 'none'");
  check("phone: no sensors: no button", (await t.locator(".sense-start").count()) === 0);
  await p.page.close();
  await ctx.close();

  // The gestures, with many fingers at one time.
  ctx = await context(browser, phone, () => { window.__sense = {}; });
  p = await open(ctx, "use=tap,hold,press,drag,flick,pinch,twist,spin,pull&help=field");
  t = p.target; b = p.box;
  const c2 = await ctx.newCDPSession(p.page);
  const x = b.x + b.width / 2, y = b.y + b.height / 2;
  const unit = await t.evaluate(() => window.Boids.scenes[0].view().unit);
  check("phone: the note on the field has the line of the controls", (await t.locator(".sense-note").textContent()).startsWith("Tap: check tap. Tap with two fingers: check burst. Touch and hold"));
  // A tap of one finger, and of two fingers.
  await clear(t);
  await (await gesture(c2, [line(x - 80, y + 100, x - 80, y + 100)], 1, 30))();
  await (await gesture(c2, [line(x - 60, y, x - 60, y), line(x + 60, y, x + 60, y)], 1, 30))();
  await wait(100);
  const taps = await got(t, "tap"), want = await toWorld(t, x - 80, y + 100);
  check("phone: a tap of one finger at its point of the turned world, and a tap of two fingers", taps.length === 2 && taps[0].count === 1 &&
    near(taps[0].point[0], want[0], 0.2) && near(taps[0].point[1], want[1], 0.2) && taps[0].side === "left" && taps[1].count === 2, { taps, want });
  // A long press.
  await clear(t);
  await (await gesture(c2, [line(x, y, x, y)], 1, 30))(700);
  check("phone: a long press", (await got(t, "hold")).length === 1 && (await got(t, "tap")).length === 0);
  // A drag up the screen: +x of the turned world.
  await clear(t);
  await (await gesture(c2, [line(x, y + 100, x, y - 100)], 10, 300))(200);
  const drags = await got(t, "drag");
  const dx = drags.reduce((sum, d) => sum + d.change[0], 0), dy = drags.reduce((sum, d) => sum + d.change[1], 0);
  check("phone: a drag up the screen goes to +x of the turned world", near(dx, 200 / unit, 0.5) && near(dy, 0, 0.3), { dx, dy, want: 200 / unit });
  check("phone: the drag does not scroll the page", (await p.page.evaluate(() => window.scrollY)) === 0);
  // A flick to the right of the screen: -y of the turned world.
  await clear(t);
  await (await gesture(c2, [line(x - 100, y, x + 100, y)], 5, 50))();
  const flicks = await got(t, "flick");
  check("phone: a flick to the right of the screen goes to -y of the turned world", flicks.length === 1 && flicks[0].velocity[1] < -50 &&
    Math.abs(flicks[0].velocity[0]) < -flicks[0].velocity[1] / 5, flicks);
  // A pinch: two fingers from 100 to 200 pixels apart.
  await clear(t);
  await (await gesture(c2, [line(x - 50, y, x - 100, y), line(x + 50, y, x + 100, y)], 10, 200))();
  const pinches = await got(t, "pinch");
  const product = pinches.reduce((all, one) => all * one.change, 1);
  check("phone: a pinch from 100 to 200 pixels has the scale 2", pinches[0].phase === "start" && pinches[pinches.length - 1].phase === "end" &&
    near(pinches[pinches.length - 1].scale, 2, 0.01) && near(product, 2, 0.01), pinches.slice(-2));
  // A twist: two fingers turn a quarter turn counter-clockwise.
  await clear(t);
  const arc = (from) => (s) => [x + 60 * Math.cos(from + s * Math.PI / 2), y - 60 * Math.sin(from + s * Math.PI / 2)];
  await (await gesture(c2, [arc(Math.PI), arc(0)], 12, 240))();
  const twists = await got(t, "twist");
  check("phone: two fingers turn a quarter turn counter-clockwise", near(twists[twists.length - 1].angle, Math.PI / 2, 0.02), twists.slice(-1));
  // A finger that circles the middle of the field: one turn.
  await clear(t);
  const before = (await sense(t)).spin;
  await (await gesture(c2, [(s) => [x + 120 * Math.cos(s * 2 * Math.PI), y - 120 * Math.sin(s * 2 * Math.PI)]], 36, 500))();
  const spun = (await sense(t)).spin - before;
  check("phone: a finger that circles the middle counter-clockwise spins one turn", near(spun, 2 * Math.PI, 0.1), spun);
  // The same circle while a second finger touches the field: the spin
  // follows the first finger.
  const before2 = (await sense(t)).spin;
  await (await gesture(c2, [(s) => [x + 120 * Math.cos(s * 2 * Math.PI), y - 120 * Math.sin(s * 2 * Math.PI)], () => [b.x + 30, b.y + b.height - 30]], 36, 500))();
  const spun2 = (await sense(t)).spin - before2;
  check("phone: the spin follows the first finger while a second finger touches the field", near(spun2, 2 * Math.PI, 0.1), spun2);
  // A pull down the screen and a release.
  await clear(t);
  await (await gesture(c2, [line(x, y - 60, x, y + 60)], 8, 200))(100);
  const pulls = await got(t, "pull"), end = pulls[pulls.length - 1];
  check("phone: a pull down the screen goes to -x of the turned world, with its strength", end.phase === "end" &&
    near(end.strength, Math.min(1, 120 / (0.35 * b.width)), 0.03) && end.vector[0] < 0 && near(end.vector[1], 0, 0.3), end);
  // A press of each side, at one time.
  await clear(t);
  await (await gesture(c2, [line(b.x + 40, y, b.x + 40, y), line(b.x + b.width - 40, y, b.x + b.width - 40, y)], 1, 30))(100);
  const presses = await got(t, "press");
  check("phone: two fingers press the two sides", presses.filter((e) => e.down).map((e) => e.side).join() === "left,right" && presses.filter((e) => !e.down).length === 2, presses);
  check("phone: no error on the page of the gestures", p.errors.length === 0, p.errors);
  await p.page.close();

  // The two sticks, with two thumbs at one time.
  p = await open(ctx, "use=sticks");
  t = p.target; b = p.box;
  const c3 = await ctx.newCDPSession(p.page);
  const left = [b.x + b.width * 0.25, b.y + b.height * 0.7], right = [b.x + b.width * 0.75, b.y + b.height * 0.7];
  const release = await gesture(c3, [line(left[0], left[1], left[0], left[1] - 70), line(right[0], right[1], right[0] + 70, right[1])], 6, 150);
  await holds(t, "phone: the left thumb up is the left stick to +x of the turned world", "Math.abs(s.sticks.left.x - 1) < 0.01 && Math.abs(s.sticks.left.y) < 0.01 && s.sticks.left.down");
  await holds(t, "phone: the right thumb to the right is the right stick to -y of the turned world", "Math.abs(s.sticks.right.y + 1) < 0.01 && Math.abs(s.sticks.right.x) < 0.01 && s.sticks.right.down");
  check("phone: a ring shows under each thumb", (await t.locator(".sense-stick:not([hidden])").count()) === 2);
  if (process.env.SENSE_PICTURE) { await p.page.screenshot({ path: process.env.SENSE_PICTURE }); }
  await release();
  await holds(t, "phone: the thumbs up: the sticks are at rest", "!s.sticks.left.down && !s.sticks.right.down && s.sticks.left.x === 0 && s.sticks.right.y === 0");
  check("phone: no error on the page of the sticks", p.errors.length === 0, p.errors);
  await p.page.close();

  // The world with its +x down on the screen (turn: "down").
  p = await open(ctx, "use=tilt,sticks&turn=down");
  t = p.target; b = p.box;
  const c4 = await ctx.newCDPSession(p.page);
  check("phone (down): the world is turned the other way", (await t.evaluate(() => window.Boids.scenes[0].view().turn)) === -1);
  await t.evaluate(() => window.__sense.pose(0, 45, 0));
  await t.evaluate(() => window.__sense.tilt(1, 0));
  await holds(t, "phone (down): a tilt to the right of the screen is +y of the world", "s.tilt.y > 0.97 && Math.abs(s.tilt.x) < 0.03");
  await t.evaluate(() => window.__sense.tilt(0, 0));
  const release2 = await gesture(c4, [line(b.x + b.width * 0.25, b.y + b.height * 0.7, b.x + b.width * 0.25, b.y + b.height * 0.7 - 70)], 6, 150);
  await holds(t, "phone (down): the left thumb up is the left stick to -x of the world", "Math.abs(s.sticks.left.x + 1) < 0.01 && Math.abs(s.sticks.left.y) < 0.01");
  await release2();
  check("phone (down): no error", p.errors.length === 0, p.errors);
  await p.page.close();
  await ctx.close();
}

// --- The virtual sensors of Chromium -------------------------------------

// The rotation of the angles of the event deviceorientation, as a
// quaternion (Z-X'-Y'').
function quaternion(alpha, beta, gamma) {
  const h = (a) => a * Math.PI / 360;
  const [ca, sa, cb, sb, cg, sg] = [Math.cos(h(alpha)), Math.sin(h(alpha)), Math.cos(h(beta)), Math.sin(h(beta)), Math.cos(h(gamma)), Math.sin(h(gamma))];
  return {
    w: ca * cb * cg - sa * sb * sg,
    x: ca * sb * cg - sa * cb * sg,
    y: ca * cb * sg + sa * sb * cg,
    z: ca * sb * sg + sa * cb * cg
  };
}

async function onSensors(browser, frame) {
  const where = frame ? "in a frame of the same origin" : "on the page";
  const ctx = await context(browser, phone);
  await ctx.grantPermissions(["accelerometer", "gyroscope", "magnetometer"], { origin: base });
  let cdp = null;
  const read = (type, reading) => cdp.send("Emulation.setSensorOverrideReadings", { type, reading });
  const orient = (a, b, g) => read("relative-orientation", { quaternion: quaternion(a, b, g) });
  const accelerate = (x) => Promise.all([read("linear-acceleration", { xyz: { x, y: 0, z: 0 } }), read("accelerometer", { xyz: { x, y: 0, z: 9.81 } })]);
  // The virtual sensors are on before the page opens.
  const p = await open(ctx, "use=tilt,heading,shake", frame, async (page) => {
    cdp = await ctx.newCDPSession(page);
    for (const type of ["relative-orientation", "accelerometer", "linear-acceleration", "gyroscope"]) {
      await cdp.send("Emulation.setSensorOverrideEnabled", { enabled: true, type });
    }
    await orient(0, 45, 0);
    await accelerate(0);
    await read("gyroscope", { xyz: { x: 0, y: 0, z: 0 } });
  });
  const t = p.target;
  const policy = await t.evaluate(() => ["accelerometer", "gyroscope", "magnetometer"].map((name) => document.featurePolicy ? document.featurePolicy.allowsFeature(name) : null));
  check(`sensors ${where}: the permission policy allows accelerometer, gyroscope and magnetometer`, policy.every((one) => one === true), policy);
  await holds(t, `sensors ${where}: the readings of Chromium start the motion`, "s.motion === 'on'", 4000);
  await orient(0, 45, 20);
  await holds(t, `sensors ${where}: the right side down tilts to -y of the turned world`, "s.tilt.y < -0.45 && Math.abs(s.tilt.x) < 0.05");
  const h0 = (await sense(t)).heading;
  await orient(30, 45, 20);
  await holds(t, `sensors ${where}: a turn of 30 degrees turns the heading`, `Math.abs(s.heading - ${h0} - ${Math.PI / 6}) < 0.02`);
  await clear(t);
  await accelerate(24);
  await wait(250);
  await accelerate(0);
  await wait(500);
  const shakes = await got(t, "shake");
  check(`sensors ${where}: an acceleration of 24 m/s² is a shake of the strength 0.8`, shakes.length === 1 && near(shakes[0].strength, 0.8, 0.02), shakes);
  check(`sensors ${where}: no error`, p.errors.length === 0, p.errors);
  await ctx.close();
}

(async () => {
  // The browser gets the demo page from this file and not from the site,
  // so its check of the local network blocks the socket to the site: the
  // check is off.
  const browser = await chromium.launch({ args: ["--disable-features=LocalNetworkAccessChecks"] });
  try {
    await onComputer(browser);
    await onPhone(browser);
    await onSensors(browser, false);
    await onSensors(browser, true);
  } catch (error) {
    fails.push(`the check stopped: ${error.stack || error}`);
  }
  await browser.close();
  console.log(`${passed} checks passed.`);
  if (fails.length) {
    console.log(`${fails.length} checks failed:`);
    fails.forEach((fail) => console.log(`- ${fail}`));
    process.exit(1);
  }
})();
