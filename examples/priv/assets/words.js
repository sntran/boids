// The home page (the README): all its text, but the navigation, the
// tables and the blocks of code, is the boids of the scene "words"
// (lib/boids_examples/scenes/words.ex), and a hawk hunts them.
//
// - Each part of the page with `data-flock` is a section, with a kind:
//   "title" (a group), "prose" (a group for each sentence) or "note" (a
//   group). Each word flies on its own path: the groups do not fly as
//   groups. The page puts each
//   word in a span (class "w"), so the text stays text, with its font and
//   its color.
// - After the fonts, the page measures the place of each word, and sends
//   the places as the definition of the scene. One unit of the world is
//   8 pixels of the page, and y goes down, as on the page. The box of the
//   world is the width of the window and the height of the page: the hawk
//   flies also in the margins at the sides of the page. "page" is the x
//   of the sides of the page in the box: the words stay in the page. On a resize
//   that changes the places, the page sends them again (a new scene).
// - Only the sections on the screen, or near it, have boids: the page
//   sends {"sections": [N], "view": [TOP, BOTTOM]} when they change.
// - scene.js gives the boids between two moments at each frame of the
//   screen (the option `show`), and the page moves each span with a CSS
//   transform. A word that flies tilts with its direction (20 degrees at
//   most). A word at its place, or with no boid, shows exactly at its
//   place. The relations show only in how the words fly: no line joins
//   two words, so the text that flies stays easy to read.
// - A click or a tap on the text, not on a link or a button, sends
//   {"scare": [X, Y]}: the words near that point fly.
// - The table of the rules (data-flock="rules") stays still, but each of
//   its rows acts out its rule: the words of the description of the row
//   are boids for some seconds (lib/boids_examples/scenes/rules.ex). The
//   names of the rules (the first cell) stay still. The rows on the screen
//   take turns, and a tap on a row sends {"demo": GROUP}: its demo starts
//   at once. The page draws what a rule needs (`x.demo` of the moments)
//   with thin lines under the words: the target, the obstacle, the path,
//   the box, the walls and the goal. A label under the table tells it.
// - In a row whose rule has a target (the header has their groups in
//   `aims`), the pointer is the target: {"aim": [GROUP, X, Y]} at most
//   once for each moment while the mouse moves on the row or a finger
//   moves on it, and again each second while it stays. A click, or a
//   finger that goes up, sends the point with "away": true (the words
//   flee or evade), and the finger then {"aim": null}, as the mouse that
//   leaves the row. A short tap keeps the point for 1.5 seconds first.
// - The hawk does not fly in the blocks: the definition has the
//   rectangle of each block of code and of the table of the rules.
// - The mouse that moves on the page or in its margins, out of the
//   blocks, sends {"cursor": [X, Y]} at most once for each moment: the
//   hawk follows it. The hawk is a canvas of the body, not of the page,
//   so it shows in the margins too. In a block, or out of the window: {"cursor": null}, and the hawk
//   flies on its own again (also after 3 seconds with no move). On a
//   phone, a tap (the scare) sends the hawk to its point.
// - With no scene, the words are at their places: the page is a normal
//   page. When all the scenes of the site are in use, the page does not
//   wait in the line of the server: it asks again each 30 seconds, while
//   it wants a scene. The button "Still text" stops the scene, and the page keeps
//   that choice; with no choice, a reader who asks for reduced motion
//   gets still text.
(function () {
  "use strict";

  var UNIT = 8;               // pixels of the page for one unit of the world
  var SNAP = 2;               // pixels: a word nearer to its place shows at its place
  var TILT = 20;              // degrees, at most
  var field = document.querySelector("[data-words]");
  if (!field || !window.Boids) { return; }
  var source = document.getElementById("source");
  var button = document.getElementById("still");
  var hawk = document.querySelector("canvas.hawk");
  var blocks = Array.prototype.slice.call(field.querySelectorAll("[data-flock]"));
  var words = [];             // {span, group, kind, section, x, y, w, h, shown, away}: the place in units
  var rows = [];              // the rows of the table of the rules: {group, names, tr, rect}
  var box = null;             // [width, height] in units: the window, and the page
  var page = [0, 0];          // the x of the left and the right side of the page, in units
  var definition = null;      // the words and the box, as JSON
  var scene = null;
  var running = false;        // the page wants the moments of a scene
  var waiting = false;        // a new definition went to the server, and its scene did not start yet
  var visible = {};           // the sections on the screen or near it
  var still = false;
  var height = 0;             // the height of the box of the scene that runs
  var stop = null;
  var frame = 0;
  var hunts = false;          // the hawk hunts
  var retry = null;           // the next ask, when the site had no free scene

  // --- The words ---------------------------------------------------------

  function word(text, part) {
    var span = document.createElement("span");
    span.className = "w";
    span.textContent = text;
    words.push({ span: span, group: part.group, kind: part.kind, section: part.section });
    part.used = true;
    return span;
  }

  // Put each word of an element in a span. An element with no space in it
  // (a code, a link of one word) is one word, with the signs that touch
  // it (a parenthesis before it, a comma after it), so that a line does
  // not break between them. A sentence of prose ends a group.
  function split(element, part) {
    Array.prototype.slice.call(element.childNodes).forEach(function (node) {
      var last = words[words.length - 1];
      if (node.nodeType === 1 && /\s/.test(node.textContent.trim())) {
        split(node, part);
      } else if (node.nodeType === 1 && last && last.span === node.previousSibling) {
        last.span.appendChild(node);
      } else if (node.nodeType === 1) {
        var span = word("", part);
        element.replaceChild(span, node);
        span.appendChild(node);
      } else if (node.nodeType === 3) {
        var parts = document.createDocumentFragment();
        node.textContent.split(/(\s+)/).forEach(function (text, index) {
          var last = words[words.length - 1];
          if (text === "") { return; }
          if (/^\s+$/.test(text)) {
            parts.appendChild(document.createTextNode(text));
          } else if (index === 0 && last && last.span === node.previousSibling) {
            last.span.appendChild(document.createTextNode(text));
          } else {
            parts.appendChild(word(text, part));
            if (part.kind === "prose" && /[.!?]$/.test(text)) { part.group++; part.used = false; }
          }
        });
        element.replaceChild(parts, node);
      }
    });
  }

  var groups = 0;
  blocks.forEach(function (block, section) {
    var kind = block.getAttribute("data-flock");
    if (kind === "rules") {
      // Each row of the table of the rules is a group. The words of its
      // description are boids; the names of the rules in its first cell
      // stay still.
      Array.prototype.forEach.call(block.querySelectorAll("tbody tr"), function (tr) {
        var part = { kind: "rule", section: section, group: groups, used: false };
        Array.prototype.slice.call(tr.cells, 1).forEach(function (cell) { split(cell, part); });
        if (!part.used) { return; }
        var names = Array.prototype.map.call(tr.cells[0].querySelectorAll("code"), function (code) { return code.textContent.trim(); });
        tr.setAttribute("data-row", groups);
        rows.push({ group: groups, names: names, tr: tr });
        groups++;
      });
      // The label under the table shows while the page has a scene.
      var hint = document.createElement("p");
      hint.className = "hint";
      hint.textContent = "Tap a row to see its rule. Point at a row with a target: the pointer is the target.";
      block.parentNode.insertBefore(hint, block.nextSibling);
      return;
    }
    var part = { kind: kind, section: section, group: groups, used: false };
    split(block, part);
    groups = part.used ? part.group + 1 : part.group;
  });

  // The place of each word, in units of the world: its center and its
  // size. The x of the world starts at the left side of the window.
  function measure() {
    var round = function (n) { return Math.round(n / UNIT * 100) / 100; };
    var origin = field.getBoundingClientRect();
    box = [round(document.documentElement.clientWidth), round(field.clientHeight)];
    page = [round(origin.left), round(origin.left + field.clientWidth)];
    words.forEach(function (one) {
      var left = 0, top = 0;
      for (var e = one.span; e && e !== field; e = e.offsetParent) { left += e.offsetLeft; top += e.offsetTop; }
      one.x = round(origin.left + left + one.span.offsetWidth / 2);
      one.y = round(top + one.span.offsetHeight / 2);
      one.w = Math.max(round(one.span.offsetWidth), 0.1);
      one.h = Math.max(round(one.span.offsetHeight), 0.1);
    });
    // The rectangle of each row of the table of the rules, from the left of
    // its description: the names of the rules stay still, and the words of
    // a demo do not fly over them.
    rows.forEach(function (row) {
      var r = row.tr.getBoundingClientRect();
      var left = row.tr.cells[row.tr.cells.length - 1].getBoundingClientRect().left;
      row.rect = [round(left), round(r.top - origin.top), round(r.right), round(r.bottom - origin.top)];
    });
    // The blocks where the hawk does not fly: each block of code, and the
    // table of the rules.
    var rects = closed.map(function (element) {
      var r = element.getBoundingClientRect();
      return [round(r.left), round(r.top - origin.top), round(r.right), round(r.bottom - origin.top)];
    });
    var next = JSON.stringify({
      box: box,
      page: page,
      words: words.map(function (one) { return [one.x, one.y, one.w, one.h, one.group, one.kind, one.section]; }),
      rules: rows.map(function (row) { return [row.group, row.names, row.rect]; }),
      blocks: rects
    });
    var changed = next !== definition;
    definition = next;
    return changed;
  }

  function place(one, transform) {
    if (one.shown !== transform) { one.span.style.transform = transform; one.shown = transform; }
    one.away = transform !== "";
  }

  // All the words go to their places, in a short time.
  function settle() {
    field.classList.add("settle");
    words.forEach(function (one) { place(one, ""); });
    hawk.hidden = true;
    demo(null);
    setTimeout(function () { field.classList.remove("settle"); }, 700);
  }

  // A word of a row whose demo stopped before its end goes to its place in
  // a short time.
  function glide(one) {
    one.span.classList.add("glide");
    place(one, "");
    setTimeout(function () { one.span.classList.remove("glide"); }, 450);
  }

  // --- The moments of the scene ----------------------------------------

  // A direction as a tilt of a text: from -90 to 90 degrees, so that a
  // word is never upside down.
  function tilt(angle) {
    var degrees = angle * 180 / Math.PI;
    while (degrees > 90) { degrees -= 180; }
    while (degrees < -90) { degrees += 180; }
    return Math.max(-TILT, Math.min(TILT, degrees));
  }

  function show(list, scale, now) {
    if (!running || waiting) { return; }
    frame++;
    list.forEach(function (boid) {
      var x = boid.x / scale, y = height - boid.y / scale;
      if (boid.kind.name === "words") {
        var one = words[boid.size];
        if (!one) { return; }
        one.frame = frame;
        // The word stays in the page.
        x = Math.max(page[0] + one.w / 2, Math.min(page[1] - one.w / 2, x));
        y = Math.max(one.h / 2, Math.min(box[1] - one.h / 2, y));
        var dx = (x - one.x) * UNIT, dy = (y - one.y) * UNIT;
        var far = Math.sqrt(dx * dx + dy * dy);
        if (far < SNAP) { place(one, ""); return; }
        // Near its place, the word becomes level.
        var turn = tilt(boid.angle) * Math.min(1, far / (3 * UNIT));
        place(one, "translate(" + dx.toFixed(1) + "px, " + dy.toFixed(1) + "px) rotate(" + turn.toFixed(1) + "deg)");
      } else if (boid.kind.name === "hawk") {
        hunts = boid.size === 1;
        drawHawk(x * UNIT, y * UNIT, boid.angle, hunts, now);
      } else if (boid.kind.name === "mark") {
        marked = frame;
        mark.setAttribute("transform", "translate(" + x.toFixed(2) + " " + y.toFixed(2) + ")");
      }
    });
    mark.style.display = marked === frame ? "" : "none";
    // A word with no boid (its section stopped, or the demo of its row) is
    // at its place.
    words.forEach(function (one) {
      if (one.frame !== frame && one.away) { if (one.kind === "rule") { glide(one); } else { place(one, ""); } }
    });
  }

  // --- The demo of a row of the table of the rules -----------------------

  var SVG = "http://www.w3.org/2000/svg";
  function shape(name, attributes, parent) {
    var element = document.createElementNS(SVG, name);
    Object.keys(attributes).forEach(function (key) { element.setAttribute(key, attributes[key]); });
    (parent || stage).appendChild(element);
    return element;
  }
  // The drawings of a demo, in units of the world, under the words.
  var stage = document.createElementNS(SVG, "svg");
  stage.setAttribute("class", "stage");
  stage.setAttribute("aria-hidden", "true");
  stage.style.display = "none";
  field.appendChild(stage);
  var props = shape("g", {});
  // The target that moves (a boid): a dot, or the target at the pointer
  // (a ring, or the obstacle of avoid).
  var mark = shape("g", {});
  var markOne = shape("circle", {}, mark);
  var markTwo = shape("circle", { "class": "point", r: 0.3 }, mark);
  var marked = -1;

  function markLook(now) {
    var pointer = now && now.aim;
    markOne.setAttribute("class", pointer ? (now.rule === "avoid" ? "obstacle" : "target") : "mark");
    markOne.setAttribute("r", pointer ? (now.rule === "avoid" ? now.radius : 1.1) : 0.55);
    markTwo.style.display = pointer && now.rule !== "avoid" ? "" : "none";
  }
  var playing = null;         // the demo of the moments: {row, rule, stage, ...}
  var drawn = "";             // the drawings of that demo, as JSON

  function demo(now) {
    var key = now ? JSON.stringify(now) : "";
    playing = now;
    if (key === drawn) { return; }
    drawn = key;
    markLook(now);
    while (props.firstChild) { props.removeChild(props.firstChild); }
    if (!now || !now.stage) { stage.style.display = "none"; return; }
    var s = now.stage;
    stage.setAttribute("viewBox", [s[0], s[1], s[2] - s[0], s[3] - s[1]].join(" "));
    stage.style.left = ((s[0] - page[0]) * UNIT) + "px";
    stage.style.top = (s[1] * UNIT) + "px";
    stage.style.width = ((s[2] - s[0]) * UNIT) + "px";
    stage.style.height = ((s[3] - s[1]) * UNIT) + "px";
    stage.style.display = "";
    var rect = function (r, name) { shape("rect", { "class": name, x: r[0], y: r[1], width: r[2] - r[0], height: r[3] - r[1] }, props); };
    var ring = function (p) {
      shape("circle", { "class": "target", cx: p[0], cy: p[1], r: 1.1 }, props);
      shape("circle", { "class": "point", cx: p[0], cy: p[1], r: 0.3 }, props);
    };
    // The stage: the part of the page where the words of the row move.
    rect(s, "ground");
    if (now.box) { rect(now.box, "box"); }
    (now.walls || []).forEach(function (wall) { rect(wall, "wall"); });
    if (now.path) { shape("polygon", { "class": "path", points: now.path.map(function (p) { return p.join(","); }).join(" ") }, props); }
    if (now.obstacle) { shape("circle", { "class": "obstacle", cx: now.obstacle[0], cy: now.obstacle[1], r: now.obstacle[2] }, props); }
    if (now.target) { ring(now.target); }
    if (now.goal) { ring(now.goal); }
  }

  // The hawk: a bird with the color warm of the site, in a small canvas
  // that moves over the text and the margins of the page. x is from the
  // left side of the window, y from the top of the page. All the canvas
  // stays in the window and in the height of the page: at a side, the
  // hawk is as near to its point as its size lets it.
  var ink = hawk.getContext("2d");
  function drawHawk(x, y, angle, hunts, now) {
    var style = getComputedStyle(document.documentElement);
    var color = function (name) { return style.getPropertyValue(name).trim(); };
    var half = hawk.offsetWidth / 2 || 32;
    var s = 44 * hawk.width / 128;
    x = Math.max(half, Math.min(document.documentElement.clientWidth - half, x)) + window.scrollX;
    y = Math.max(half, Math.min(field.clientHeight - half, y)) + field.offsetTop;
    hawk.hidden = false;
    hawk.style.transform = "translate(" + (x - half).toFixed(1) + "px, " + (y - half).toFixed(1) + "px)";
    ink.setTransform(1, 0, 0, 1, 0, 0);
    ink.clearRect(0, 0, hawk.width, hawk.height);
    ink.translate(hawk.width / 2, hawk.height / 2);
    ink.rotate(angle);
    // The wings beat fast in a hunt, and slowly at rest.
    var flap = hunts ? 0.55 + 0.45 * Math.sin(now * 0.02) : 0.8 + 0.08 * Math.sin(now * 0.004);
    ink.fillStyle = color("--color-warm");
    ink.globalAlpha = 0.9;
    [-1, 1].forEach(function (side) {
      ink.beginPath();
      ink.moveTo(s * 0.25, 0);
      ink.quadraticCurveTo(-s * 0.05, side * s * 1.1 * flap, -s * 0.45, side * s * 0.95 * flap);
      ink.quadraticCurveTo(-s * 0.2, side * s * 0.25, -s * 0.15, 0);
      ink.fill();
    });
    ink.globalAlpha = 1;
    ink.beginPath();
    ink.ellipse(0, 0, s * 0.62, s * 0.2, 0, 0, 2 * Math.PI);
    ink.fill();
    ink.lineWidth = 1.5;
    ink.strokeStyle = color("--color-edge");
    ink.stroke();
    ink.beginPath();
    ink.moveTo(-s * 0.5, 0); ink.lineTo(-s * 0.95, s * 0.22); ink.lineTo(-s * 0.85, 0); ink.lineTo(-s * 0.95, -s * 0.22);
    ink.closePath();
    ink.fill();
    ink.beginPath();
    ink.moveTo(s * 0.6, -s * 0.07); ink.lineTo(s * 0.85, 0); ink.lineTo(s * 0.6, s * 0.07);
    ink.fillStyle = color("--color-gold");
    ink.fill();
  }

  // --- The sections on the screen --------------------------------------

  // The sections on the screen or near it, and the part of the page on
  // the screen, in units.
  function view() {
    var top = -field.getBoundingClientRect().top;
    var units = function (n) { return Math.round(Math.max(0, Math.min(box[1], n / UNIT)) * 10) / 10; };
    var from = units(top);
    return {
      sections: Object.keys(visible).map(Number).sort(function (a, b) { return a - b; }),
      view: [from, Math.max(units(top + window.innerHeight), from + 1)]
    };
  }

  var told = null;
  var later = null;
  // Tell the scene the sections and the view, at most each 250 ms.
  function tell() {
    if (later || !running || !box) { return; }
    later = setTimeout(function () {
      later = null;
      if (!running) { return; }
      var now = view();
      var same = told && told.sections.join() === now.sections.join() && Math.abs(told.view[0] - now.view[0]) < 4;
      if (!same && scene.send(now)) { told = now; }
    }, 250);
  }

  // --- The scene ---------------------------------------------------------

  function note(text) { source.textContent = text; }

  // The definition of a new scene: the words, and the sections and the
  // view of now.
  function ask() {
    var now = view();
    var message = JSON.parse(definition);
    message.sections = now.sections;
    message.view = now.view;
    if (scene.send({ scene: message })) { told = now; }
  }

  function begin() {
    running = true;
    field.classList.add("live");
    if (!scene) {
      scene = Boids.scene({
        name: "words",
        show: show,
        source: source,
        // A new connection gets the definition again.
        onOpen: function () { if (running) { ask(); } },
        onStart: function (header) {
          height = header.box[1];
          waiting = false;
          aims = {};
          (header.aims || []).forEach(function (group) { aims[group] = true; });
          rows.forEach(function (row) { row.tr.toggleAttribute("data-aim", !!aims[row.group]); });
        },
        onMore: function (more) {
          if (!running || waiting) { return; }
          demo(more.demo || null);
          tellPointer(performance.now());
        },
        onError: function (text) {
          source.title = text;
          if (!running) { note("Still"); return; }
          // No free scene: the words stay at their places, and the page
          // asks again later. It does not wait in the line of the server.
          clearTimeout(retry);
          retry = setTimeout(function () { if (running) { ask(); } }, 30000);
        }
      });
    } else {
      ask();
    }
  }

  // The server stops the scene, and starts no other one.
  function end() {
    running = false;
    aim = null;
    cursor = null;
    follows = false;
    field.classList.remove("live");
    clearTimeout(retry);
    if (scene) { scene.send({ scene: null }); }
    note("Still");
    settle();
  }

  // The page wants a scene while a section is on the screen, and the
  // reader did not ask for still text.
  function update() {
    var want = definition !== null && Object.keys(visible).length > 0 && !still;
    clearTimeout(stop);
    if (want && !running) { begin(); } else if (want) { tell(); }
    // A page that has no section on the screen for a short time keeps its scene.
    if (!want && running) { stop = setTimeout(end, still ? 0 : 1500); }
  }

  function remember(on) {
    try { localStorage.setItem("boids-still", on ? "1" : "0"); } catch (e) { /* No storage: the choice is for this page only. */ }
  }

  function saved() {
    try { return localStorage.getItem("boids-still"); } catch (e) { return null; }
  }

  var calm = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  still = saved() === null ? calm : saved() === "1";
  button.setAttribute("aria-pressed", still ? "true" : "false");
  button.parentNode.hidden = false;
  button.addEventListener("click", function () {
    still = !still;
    button.setAttribute("aria-pressed", still ? "true" : "false");
    remember(still);
    update();
  });

  // --- The pointer as the target of a row ----------------------------------

  var aims = {};              // the groups of the rows whose target can be the pointer
  var aim = null;             // the pointer on such a row: {group, point, fresh, sent, down}
  var finger = null;          // the id of a finger on such a row
  var lift = null;            // the timer of a short tap
  var lastTouch = 0;          // the time when the last finger went up

  // The point of an event, in units of the world: x from the left side of
  // the window, y from the top of the page.
  function units(event) {
    var rect = field.getBoundingClientRect();
    return [Math.round(event.clientX / UNIT * 10) / 10, Math.round((event.clientY - rect.top) / UNIT * 10) / 10];
  }

  // The group of the row with a target under a point of the screen, or null.
  // The page reads the rectangles of the rows: a word that flies can be
  // over another row.
  function aimRow(x, y) {
    for (var i = 0; i < rows.length; i++) {
      if (!aims[rows[i].group]) { continue; }
      var r = rows[i].tr.getBoundingClientRect();
      if (x >= r.left && x <= r.right && y >= r.top && y <= r.bottom) { return rows[i].group; }
    }
    return null;
  }

  function aimAt(group, point) {
    if (aim && aim.group === group) { aim.point = point; aim.fresh = true; return; }
    aim = { group: group, point: point, fresh: true, sent: 0, down: performance.now() };
  }

  // The pointer leaves the row. With away (a click, a finger that goes
  // up), the words do the second rule from the point first.
  function aimEnd(away) {
    if (!aim) { return; }
    if (away) { scene.send({ aim: [aim.group, aim.point[0], aim.point[1]], away: true }); }
    scene.send({ aim: null });
    aim = null;
  }

  // The cursor for the hawk: a point that the page did not send yet, and
  // true while the hawk follows the cursor.
  var cursor = null;
  var follows = false;
  var closed = Array.prototype.slice.call(field.querySelectorAll('.doc pre, [data-flock="rules"]'));

  // True when a point of the screen is in a block of code or in the table
  // of the rules.
  function inBlock(x, y) {
    return closed.some(function (element) {
      var r = element.getBoundingClientRect();
      return x >= r.left && x <= r.right && y >= r.top && y <= r.bottom;
    });
  }

  function cursorEnd() {
    if (follows) { scene.send({ cursor: null }); }
    follows = false;
    cursor = null;
  }

  // At each moment of the scene: the new point of the pointer, or the same
  // point again each second while the pointer stays on the row, and the
  // new point of the cursor.
  function tellPointer(now) {
    if (aim && (aim.fresh || now - aim.sent > 1000) && scene.send({ aim: [aim.group, aim.point[0], aim.point[1]] })) {
      aim.fresh = false;
      aim.sent = now;
    }
    if (cursor && scene.send({ cursor: cursor })) { cursor = null; }
  }

  // The mouse: on a row with a target, its point is the target. On the
  // page or in its margins, out of the blocks, the hawk follows it.
  document.addEventListener("pointermove", function (event) {
    if (!running || event.pointerType === "touch") { return; }
    var group = aimRow(event.clientX, event.clientY);
    if (group !== null) { aimAt(group, units(event)); } else { aimEnd(false); }
    var r = field.getBoundingClientRect();
    var onPage = event.clientX >= 0 && event.clientX <= document.documentElement.clientWidth && event.clientY >= r.top && event.clientY <= r.bottom;
    if (onPage && !inBlock(event.clientX, event.clientY)) { cursor = units(event); follows = true; } else { cursorEnd(); }
  });
  // The mouse leaves the window.
  document.addEventListener("pointerout", function (event) {
    if (!event.relatedTarget && event.pointerType !== "touch") { aimEnd(false); cursorEnd(); }
  });

  // A finger on a row with a target: its point is the target while it
  // moves. A move up or down scrolls the page (touch-action: pan-y), and
  // the target goes. The finger goes up: the words do the second rule.
  field.addEventListener("pointerdown", function (event) {
    if (!running || event.pointerType !== "touch") { return; }
    var group = aimRow(event.clientX, event.clientY);
    if (group === null) { return; }
    clearTimeout(lift);
    finger = event.pointerId;
    aimAt(group, units(event));
  });
  field.addEventListener("pointermove", function (event) {
    if (event.pointerId === finger && aim) { aim.point = units(event); aim.fresh = true; }
  });
  field.addEventListener("pointerup", function (event) {
    if (event.pointerId !== finger || !aim) { return; }
    finger = null;
    lastTouch = performance.now();
    aim.point = units(event);
    // A short tap: the point stays the target for 1.5 seconds first.
    lift = setTimeout(function () { aimEnd(true); }, Math.max(0, 1500 - (performance.now() - aim.down)));
  });
  field.addEventListener("pointercancel", function (event) {
    if (event.pointerId !== finger) { return; }
    finger = null;
    lastTouch = performance.now();
    aimEnd(false);
  });

  // A click or a tap on the text scares the words near it. A link, a
  // button, the navigation or a selection of text is not a scare. The
  // page does not stop the scroll of a touch.
  field.addEventListener("click", function (event) {
    if (!running || event.target.closest("a, button, input, textarea, select, nav")) { return; }
    var selection = window.getSelection && window.getSelection();
    if (selection && !selection.isCollapsed) { return; }
    // A row of the table of the rules acts out its rule. In a row with a
    // target, a click sends the point with away; a finger is above.
    var row = event.target.closest("tr[data-row]");
    if (row && row.hasAttribute("data-aim")) {
      if (event.pointerType !== "touch" && performance.now() - lastTouch > 800) {
        var at = units(event);
        scene.send({ aim: [Number(row.getAttribute("data-row")), at[0], at[1]], away: true });
      }
      return;
    }
    if (row) { scene.send({ demo: Number(row.getAttribute("data-row")) }); return; }
    // A block of code, and the head of the table, have no words that fly.
    if (event.target.closest('.doc pre, [data-flock="rules"] thead')) { return; }
    var rect = field.getBoundingClientRect();
    var x = event.clientX - rect.left, y = event.clientY - rect.top;
    if (scene.send({ scare: units(event) })) {
      var ring = document.createElement("span");
      ring.className = "tap";
      ring.style.left = x + "px";
      ring.style.top = y + "px";
      field.appendChild(ring);
      setTimeout(function () { field.removeChild(ring); }, 1000);
    }
  });

  // A section near the screen (a quarter of the screen above or below it)
  // has boids.
  if (window.IntersectionObserver) {
    var watch = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        var section = blocks.indexOf(entry.target);
        if (entry.isIntersecting) { visible[section] = true; } else { delete visible[section]; }
      });
      update();
    }, { rootMargin: "25% 0px" });
    blocks.forEach(function (block) { watch.observe(block); });
  } else {
    blocks.forEach(function (block, section) { visible[section] = true; });
  }
  window.addEventListener("scroll", tell, { passive: true });

  var again = null;
  window.addEventListener("resize", function () {
    clearTimeout(again);
    again = setTimeout(function () {
      if (measure() && running) {
        // The moments of the scene before are for the places before.
        waiting = true;
        words.forEach(function (one) { place(one, ""); });
        ask();
      }
    }, 300);
  });

  (document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve()).then(function () {
    measure();
    update();
  });

  // The facts of the page, for the check of the site on a phone.
  Boids.words = {
    facts: function () {
      return {
        running: running,
        words: words.length,
        groups: groups,
        sections: blocks.length,
        boids: words.filter(function (one) { return one.frame === frame; }).length,
        // The sections with boids.
        moving: blocks.map(function (block, section) {
          return words.some(function (one) { return one.section === section && one.frame === frame; });
        }),
        // The words of the text that are not at their places.
        away: words.filter(function (one) { return one.away && one.kind !== "rule"; }).length,
        hunts: hunts,
        rows: rows.length,
        // The demo of a row: its group and its rule, the words of the table
        // with a boid, and those that are not at their places.
        demo: playing ? { row: playing.row, rule: playing.rule } : null,
        actors: words.filter(function (one) { return one.kind === "rule" && one.frame === frame; }).length,
        moved: words.filter(function (one) { return one.kind === "rule" && one.away; }).length
      };
    }
  };
})();
