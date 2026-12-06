// The check of the site on a phone: each page at 390 x 844 (a phone in
// portrait), with touch, in Chromium.
//
//     node phone.js [ADDRESS] [DIRECTORY]
//     npm run phone -- [ADDRESS] [DIRECTORY]      (at the root of the repository)
//
// ADDRESS is the address of the site (http://localhost:4000 by default),
// and DIRECTORY gets a picture of each page (phone/ next to this file by
// default). The pages are the home page (the README), the list of the
// documentation and each page in it, the list of the examples, the
// playground, each game in the list, and each notebook in the list. The
// check fails when:
//
// - a page has an error, or a sideways scroll;
// - a page of the documentation, or a notebook, has no title;
// - a field does not get the moments of its scene;
// - a field, its bar of readings, its keys or the tools of its page are
//   not on the screen at one time;
// - a game does not show all its world, turned, with 3.5 pixels or more
//   for one unit (a field of 16 by 9 on all the width has 2.4);
// - a point of the screen and a point of the world do not agree, for a
//   boid (`scene.toWorld`);
// - an arrow of the keys does not move the animal the way of the arrow
//   on the screen (Quiet Herd and Night Fold);
// - a tap does not give the point of the world under the finger (Hive
//   Guard and Firefly Field);
// - on the home page, the words do not get the moments of their scene, a
//   tap moves no word, the words do not come back to their places, a tap
//   on a row of the table of the rules does not play the rule of the row,
//   the words of the row seek, flee do not come near a finger that moves
//   on the row, or the sections far from the screen have boids.
//
// A page that did not load gets one more try: that is not an error of the
// site. The exit status is 1 when a check fails.
"use strict";
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const base = (process.argv[2] || "http://localhost:4000").replace(/\/$/, "");
const out = process.argv[3] || path.join(__dirname, "phone");
const phone = { viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true };
// The pixels of the screen for one unit of the world, at least, in a game.
const nearer = 3.5;
// The pages at one time. The site has a limit of the scenes at one time.
const together = 3;
// The direction of the world for each arrow of the screen, by the turn.
const arrows = {
  "1": { up: "right", right: "down", left: "up", down: "left" },
  "-1": { up: "left", left: "down", down: "right", right: "up" }
};

const wait = (ms) => new Promise((done) => setTimeout(done, ms));

// Wait until the site answers: a server that starts can need some time.
async function ready() {
  for (let i = 0; i < 90; i++) {
    try {
      const response = await fetch(base + "/");
      if (response.ok) { return; }
    } catch (e) {
      // No answer yet.
    }
    await wait(2000);
  }
  throw new Error(`no answer from ${base} in 3 minutes`);
}

// The facts of the page that the checks need.
function facts() {
  const field = document.querySelector(".field");
  const scene = window.Boids.scenes[0];
  const box = field.getBoundingClientRect();
  const bottom = (element) => element.getBoundingClientRect().bottom;
  const shown = (element) => !element.hidden && element.offsetHeight > 0;
  const tools = Array.prototype.filter.call(document.querySelectorAll('[data-phone="tools"]'), shown);
  const keys = Array.prototype.filter.call(field.querySelectorAll(".thumbs button"), shown);
  let far = 0;
  // Each boid: the point of the world under its point of the screen.
  scene.where().forEach((boid) => {
    const back = scene.toWorld({ clientX: boid.left, clientY: boid.top });
    far = Math.max(far, Math.abs(back[0] - boid.x), Math.abs(back[1] - boid.y));
  });
  return {
    height: window.innerHeight,
    sideways: document.documentElement.scrollWidth > window.innerWidth,
    view: scene.view(),
    boids: scene.where().length,
    far: far,
    lowest: Math.max(bottom(field), ...tools.map(bottom)),
    keys: keys.length,
    outside: keys.filter((key) => {
      const r = key.getBoundingClientRect();
      return r.left < box.left - 1 || r.right > box.right + 1 || r.top < box.top - 1 || r.bottom > box.bottom + 1;
    }).length
  };
}

// A finger that stays on an element for some time.
async function hold(page, cdp, selector, ms) {
  const b = await page.locator(selector).boundingBox();
  await cdp.send("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [{ x: b.x + b.width / 2, y: b.y + b.height / 2 }] });
  await wait(ms);
  await cdp.send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] });
}

const where = (page, kind) => page.evaluate((name) => window.Boids.scenes[0].where(name), kind);

// Each arrow moves the animal of the person the way of the arrow on the
// screen, and the server gets the direction of the world.
function moves(kind) {
  return async (page, sent, fails, turn) => {
    const cdp = await page.context().newCDPSession(page);
    for (const key of ["up", "right", "left", "down"]) {
      const a = (await where(page, kind))[0];
      const count = sent.length;
      await hold(page, cdp, `.field .pad [data-key="${key}"]`, 1000);
      await wait(150);
      const b = (await where(page, kind))[0];
      const dx = b.left - a.left, dy = b.top - a.top;
      const good = { up: dy < -5 && -dy > 2 * Math.abs(dx), down: dy > 5 && dy > 2 * Math.abs(dx), left: dx < -5 && -dx > 2 * Math.abs(dy), right: dx > 5 && dx > 2 * Math.abs(dy) }[key];
      if (!good) { fails.push(`the arrow ${key} moves the ${kind} ${dx.toFixed(0)} px to the right and ${dy.toFixed(0)} px down`); }
      const want = `{"keys":["${arrows[String(turn)][key]}"]}`;
      if (!sent.slice(count).includes(want)) { fails.push(`the arrow ${key} sends ${sent.slice(count)[0]}, not ${want}`); }
    }
  };
}

// A tap on the field sends the point of the world under the finger. The
// point comes from the geometry of the turned world, not from the scene.
function taps(key, box, kind) {
  return async (page, sent, fails, turn) => {
    const canvas = await page.locator(".field canvas").boundingBox();
    for (const [fx, fy] of [[0.3, 0.55], [0.72, 0.3]]) {
      const point = { x: canvas.x + canvas.width * fx, y: canvas.y + canvas.height * fy };
      const want = turn === 1 ? [(1 - fy) * box[0], (1 - fx) * box[1]] : [fy * box[0], fx * box[1]];
      const count = sent.length;
      await page.touchscreen.tap(point.x, point.y);
      await wait(900);
      const frame = sent.slice(count).find((text) => text.includes(`"${key}"`));
      const got = frame ? JSON.parse(frame)[key] : null;
      if (!got || Math.abs(got[0] - want[0]) > 0.4 || Math.abs(got[1] - want[1]) > 0.4) {
        fails.push(`a tap at ${fx}, ${fy} of the field sends ${frame}, not the point ${want.map((v) => v.toFixed(1))}`);
      }
      // The new boid shows under the finger.
      if (kind) {
        const best = (await where(page, kind)).map((b) => Math.hypot(b.left - point.x, b.top - point.y)).sort((a, b) => a - b)[0];
        if (!(best < 12)) { fails.push(`after a tap, the nearest of the ${kind} is ${best === undefined ? "not there" : best.toFixed(0) + " px from the finger"}`); }
      }
    }
  };
}

// The home page: its words are the boids (words.js). The words get the
// moments, a tap on a word scares the words near it, and they come back
// to their places. A tap on a row of the table of the rules plays its
// rule: the words of the row move, and come back to their places. A
// finger that moves on the row seek, flee is the target of its words.
// The result is the note of the page.
async function words(page, count, sent, fails) {
  try {
    await page.waitForFunction(() => document.getElementById("source").textContent === "Live", null, { timeout: 30000 });
  } catch (e) {
    fails.push("the words have no scene");
    return "";
  }
  const facts = () => page.evaluate(() => window.Boids.words.facts());
  const sideways = () => page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth);
  const until = async (test, ms) => {
    for (const end = Date.now() + ms; Date.now() < end; await wait(100)) { if (test(await facts())) { return true; } }
    return false;
  };
  const before = count();
  await wait(1000);
  const moments = count() - before;
  if (moments < 5) { fails.push(`the words get ${moments} moments in a second`); }
  const f = await facts();
  if (f.words < 1 || f.words !== await page.evaluate(() => document.querySelectorAll("[data-words] .w").length)) { fails.push(`${f.words} words`); }
  // The hawk hunts some seconds after the start, then it rests for longer:
  // the tap comes in the rest, when all the words are at their places.
  if (!await until((one) => one.hunts, 15000) || !await until((one) => !one.hunts && one.away === 0, 40000)) {
    fails.push("the hawk does not hunt and rest, or the words are not all at their places");
  }
  const word = await page.locator(".lead .w").nth(10).boundingBox();
  const field = await page.locator("[data-words]").boundingBox();
  const at = sent.length;
  await page.touchscreen.tap(word.x + word.width / 2, word.y + word.height / 2);
  await wait(600);
  const scared = (await facts()).away;
  if (scared === 0) { fails.push("a tap on a word moves no word"); }
  const frame = sent.slice(at).find((text) => text.includes('"scare"'));
  const point = frame ? JSON.parse(frame).scare : null;
  // x is from the left side of the window, y from the top of the page.
  const want = [(word.x + word.width / 2) / 8, (word.y + word.height / 2 - field.y) / 8];
  if (!point || Math.abs(point[0] - want[0]) > 0.5 || Math.abs(point[1] - want[1]) > 0.5) {
    fails.push(`a tap sends ${frame}, not the point ${want.map((v) => v.toFixed(1))}`);
  }
  if (await sideways()) { fails.push("sideways scroll while the words fly"); }
  if (!await until((one) => one.away === 0, 15000)) { fails.push("the words do not come back to their places in 15 s"); }
  // Only the sections on the screen, or near it, have boids: at the end of
  // the page, the footer and not the headline.
  const top = (await facts()).moving;
  await page.evaluate(() => window.scrollTo(0, document.documentElement.scrollHeight));
  const end = await until((one) => one.moving[0] === false && one.moving[one.moving.length - 1] === true, 5000);
  if (!top[0] || !end) { fails.push("the sections with boids do not follow the screen"); }
  const bottom = (await facts()).moving.filter((on) => on).length;
  // A tap on the third row of the table of the rules.
  const row = page.locator("tr[data-row]").nth(2);
  await row.evaluate((element) => element.scrollIntoView({ block: "center" }));
  await wait(1500);
  const group = Number(await row.getAttribute("data-row"));
  const rule = (await row.locator("code").first().textContent()).trim();
  const box = await row.boundingBox();
  await page.touchscreen.tap(box.x + 20, box.y + box.height / 2);
  let moved = 0;
  if (!await until((one) => one.demo && one.demo.row === group && (moved = Math.max(moved, one.moved)) > 0, 3000)) {
    fails.push(`a tap on the row ${rule} plays no demo`);
  }
  if (await sideways()) { fails.push("sideways scroll while a row plays its rule"); }
  if (!await until((one) => one.actors === 0 && one.moved === 0, 12000)) {
    fails.push(`the words of the row ${rule} do not come back to their places in 12 s`);
  }
  // A finger moves along the row seek, flee, and stays: the words come to it.
  const seek = page.locator("tr[data-aim]").first();
  await seek.evaluate((element) => element.scrollIntoView({ block: "center" }));
  await wait(1000);
  const target = await seek.boundingBox();
  const seekRow = await seek.getAttribute("data-row");
  const toFinger = (x, y) => page.evaluate(([group, x, y]) => {
    const spans = Array.from(document.querySelectorAll(`tr[data-row="${group}"] .w`));
    return spans.reduce((sum, span) => { const b = span.getBoundingClientRect(); return sum + Math.hypot(b.left + b.width / 2 - x, b.top + b.height / 2 - y); }, 0) / spans.length;
  }, [seekRow, x, y]);
  const fy = target.y + target.height / 2;
  const cdp = await page.context().newCDPSession(page);
  const fingerAt = (x) => cdp.send("Input.dispatchTouchEvent", { type: x === null ? "touchEnd" : "touchMove", touchPoints: x === null ? [] : [{ x, y: fy }] });
  const x0 = target.x + target.width * 0.3, x1 = target.x + target.width * 0.7;
  const far = await toFinger(x1, fy);
  await cdp.send("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [{ x: x0, y: fy }] });
  for (let i = 1; i <= 15; i++) { await wait(100); await fingerAt(x0 + (x1 - x0) * i / 15); }
  await wait(1500);
  const near = await toFinger(x1, fy);
  await fingerAt(null);
  if (!(near < far / 2 && near < 40)) {
    fails.push(`the words of the row seek, flee come from ${far.toFixed(0)} px to ${near.toFixed(0)} px of the finger`);
  }
  return `${f.words} words in ${f.groups} groups, ${moments} moments in a second, ${scared} fly from a tap, ` +
    `${moved} words of the row ${rule} play its rule, the words of seek come from ${far.toFixed(0)} px to ${near.toFixed(0)} px of a finger, ` +
    `${top.filter((on) => on).length} sections of ${top.length} with boids at the top, ${bottom} at the end`;
}

const plays = {
  "/examples/quiet-herd": moves("fox"),
  "/examples/night-fold": moves("dog"),
  "/examples/hive-guard": taps("place", [160, 90], "scouts"),
  "/examples/firefly-field": taps("lantern", [160, 90])
};

async function check(browser, route, name) {
  const context = await browser.newContext(phone);
  const page = await context.newPage();
  const errors = [];
  const sent = [];
  const fails = [];
  let note = "";
  let loaded = true;
  page.on("pageerror", (error) => errors.push(String(error)));
  // An error of the console that comes from the site, not from a font of another host.
  page.on("console", (message) => {
    if (message.type() === "error" && String(message.location().url || base).startsWith(base)) { errors.push(message.text()); }
  });
  let moments = 0;
  page.on("websocket", (socket) => {
    socket.on("framesent", (frame) => sent.push(String(frame.payload)));
    socket.on("framereceived", (frame) => { if (String(frame.payload).startsWith('{"m":')) { moments++; } });
  });

  try {
    const response = await page.goto(base + route, { waitUntil: "domcontentloaded", timeout: 30000 });
    if (!response || response.status() !== 200) { loaded = false; fails.push(`status ${response && response.status()}`); }
    // A notebook has no world before its cells run.
    if (loaded && !route.startsWith("/notebooks/") && await page.evaluate(() => !!document.querySelector(".field canvas"))) {
      try {
        await page.waitForFunction(() => (document.getElementById("source") || {}).textContent === "Live", null, { timeout: 30000 });
      } catch (e) {
        loaded = false;
        fails.push("the field is not live");
      }
    }
  } catch (error) {
    loaded = false;
    fails.push(String(error.message || error).split("\n")[0]);
  }

  if (loaded && route.startsWith("/notebooks/")) {
    // A notebook: a page of text, with its world at the top of the screen.
    // Its cells do not run here (BOIDS_FORKS is not code), so its field
    // stays empty.
    if (await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth)) { fails.push("sideways scroll"); }
    note = await page.evaluate(() => (document.querySelector(".doc h1") || {}).textContent || "");
    if (!note) { fails.push("no title"); }
    const view = await page.evaluate(() => document.querySelector(".notebook .view").getBoundingClientRect().height / window.innerHeight);
    if (view > 0.5) { fails.push(`the world takes ${Math.round(view * 100)} % of the screen`); }
    await page.screenshot({ path: path.join(out, `${name}.png`) });
  } else if (loaded && await page.evaluate(() => !!document.querySelector(".field canvas"))) {
    await page.evaluate(() => document.querySelector(".field").scrollIntoView({ block: "start" }));
    await wait(2000);
    const f = await page.evaluate(facts);
    const game = route.startsWith("/examples/") && route !== "/examples/playground";
    note = `turn ${f.view.turn}${f.view.crop ? ", a part of the world" : ""}, ${f.view.unit.toFixed(2)} px for one unit, ${f.keys} keys`;
    if (!f.view.phone) { fails.push("no phone layout"); }
    if (f.sideways) { fails.push("sideways scroll"); }
    if (f.lowest > f.height + 1) { fails.push(`the field and its tools end at ${Math.round(f.lowest)} px, below the screen`); }
    if (f.outside > 0) { fails.push(`${f.outside} keys are not on the field`); }
    if (game && f.view.turn === 0) { fails.push("the world is not turned"); }
    if (game && f.view.unit < nearer) { fails.push(`${f.view.unit.toFixed(2)} px for one unit of the world`); }
    if (f.boids === 0) { fails.push("no boid on the field"); }
    if (f.far > 0.25) { fails.push(`a point of the screen is ${f.far.toFixed(2)} units from its point of the world`); }
    await page.screenshot({ path: path.join(out, `${name}.png`) });
    if (plays[route]) { await plays[route](page, sent, fails, f.view.turn); }
  } else if (loaded && await page.evaluate(() => !!document.querySelector("[data-words]"))) {
    note = await words(page, () => moments, sent, fails);
    if (await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth)) { fails.push("sideways scroll"); }
    await page.evaluate(() => window.scrollTo(0, 0));
    await wait(1000);
    await page.screenshot({ path: path.join(out, `${name}.png`) });
  } else if (loaded) {
    if (await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth)) { fails.push("sideways scroll"); }
    if (route.startsWith("/docs")) {
      const title = await page.evaluate(() => (document.querySelector(".doc h1") || {}).textContent || "");
      if (!title) { fails.push("no title"); }
      note = title;
    }
    await page.screenshot({ path: path.join(out, `${name}.png`) });
  }

  if (errors.length > 0) { fails.push(`errors: ${errors.slice(0, 2).join(" | ")}`); }
  await context.close();
  return { fails, note, loaded };
}

(async () => {
  const start = Date.now();
  fs.mkdirSync(out, { recursive: true });
  await ready();
  const browser = await chromium.launch(process.env.CHROMIUM ? { executablePath: process.env.CHROMIUM } : {});
  // The pages of the documentation and the games: the links of their lists.
  const links = async (route, prefix) => {
    const list = await browser.newPage();
    await list.goto(base + route, { waitUntil: "domcontentloaded" });
    const found = await list.evaluate((start) => Array.from(new Set(Array.prototype.map.call(
      document.querySelectorAll(`main a, .doc a, ul a`), (a) => a.getAttribute("href")).filter((href) => href.startsWith(start)))), prefix);
    await list.close();
    return found;
  };
  const docs = await links("/docs", "/docs/");
  // The playground, and the link of a card to the fork of a game in the
  // playground, are not games.
  const games = (await links("/examples", "/examples/")).filter((route) => !route.startsWith("/examples/playground"));
  const notebooks = await links("/examples", "/notebooks/");

  const routes = [["/", "home"], ["/docs", "docs"]]
    .concat(docs.map((route) => [route, "docs-" + route.replace("/docs/", "")]))
    .concat([["/examples", "examples"], ["/examples/playground", "playground"]])
    .concat(games.map((route) => [route, route.replace("/examples/", "")]))
    .concat(notebooks.map((route) => [route, "notebook-" + route.replace("/notebooks/", "")]));
  const results = [];
  let next = 0;
  await Promise.all(Array.from({ length: together }, async () => {
    while (next < routes.length) {
      const index = next++;
      const [route, name] = routes[index];
      let result;
      try {
        result = await check(browser, route, name);
        // One more try for a page that did not load.
        if (!result.loaded) { result = await check(browser, route, name); result.note += " (second try)"; }
      } catch (error) {
        result = { note: "", fails: [String(error.message || error).split("\n")[0]] };
      }
      results[index] = result;
    }
  }));
  await browser.close();

  let failed = 0;
  routes.forEach(([route], index) => {
    const result = results[index];
    const ok = result.fails.length === 0;
    if (!ok) { failed++; }
    console.log(`${ok ? "ok  " : "FAIL"} ${route} ${result.note}${ok ? "" : " - " + result.fails.join("; ")}`);
  });
  console.log(`${routes.length - failed} of ${routes.length} pages are good on a phone, in ${Math.round((Date.now() - start) / 1000)} s. The pictures are in ${out}/.`);
  process.exit(failed === 0 ? 0 : 1);
})().catch((error) => { console.error(error); process.exit(1); });
