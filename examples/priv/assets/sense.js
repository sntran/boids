// The gestures and the motion of the person, for the games of the site
// (examples/README.md, "Gestures and motion"). scene.js loads this file
// for a scene with the option `sense`, and the page gets the values and
// the events in the directions of the world:
//
//   var scene = Boids.scene({name: "flock-wall", canvas: el("field"), sense: {
//     use: {tilt: "move the paddle", flick: "spin the ball"},
//     on: {flick: function (flick) { scene.sense.post({spin: flick.velocity}); }},
//     send: function (sense) { return {paddle: Math.round(sense.tilt.x * 100) / 100}; }
//   }});
//
// - `use`: the inputs of the game, and what each one does. The layer
//   writes the line of the controls for the device from them. An input
//   with `false` gives its events, and has no part in the line.
// - `on`: a function for each event (tap, hold, press, drag, flick, pinch,
//   twist, spin, pull, shake, face, motion, calibrate).
// - `send(sense)`: at each moment of the scene, the values for the server,
//   or null. `scene.sense.post(part)` adds a part to the same message.
//   The page sends at most one message for each moment.
// - `help`: an element for the line of the controls. With no element,
//   the line shows on the field for some seconds.
// - `codes`: other keys of the keyboard for an input.
// - `spin: {center}`: the point of the world that a finger circles
//   (default: the middle of the world), or a function that gives it.
// - `sticks: {from}`: the point of the world from which the mouse aims
//   the right stick (default: the middle of the world), or a function.
// - `motion: false`: the game uses no motion of the phone. The tilt then
//   comes only from the keys, the mouse and a controller, and the page
//   asks for no permission.
//
// The values (`scene.sense`): `tilt` {x, y} from -1 to 1 (and `from`,
// the input that moved it last: "motion", "mouse", "keys" or "stick"),
// `heading` (in
// radians, counter-clockwise, with no limit), `aim` [x, y], `face` ("up"
// or "down"), `spin` (in radians, with no limit), `sticks.left` and
// `sticks.right` {x, y, down}, `pointer` [x, y], `motion` (the state of
// the motion), and `device` ("phone" or "computer").
//
// A check of a browser can give fake sensors: with an object
// `window.__sense` before this file loads (`addInitScript` of
// Playwright), this file adds `__sense.pose(alpha, beta, gamma)`,
// `__sense.tilt(x, y)`, `__sense.turn(degrees)`, `__sense.shake(strength)`
// and `__sense.face("down")`. `__sense.permission` ("granted" or
// "denied") makes the motion ask as on iOS, and `__sense.sensors: false`
// is a browser with no motion sensors.
(function () {
  "use strict";
  var TAU = 2 * Math.PI, DEG = Math.PI / 180;

  // The inputs from the motion of the phone, and the inputs from gestures.
  var MOTION = ["tilt", "heading", "aim", "shake", "face"];
  var GESTURES = ["tap", "hold", "press", "drag", "flick", "pinch", "twist", "spin", "pull", "sticks"];
  // The events that each page gets.
  var ALWAYS = { motion: true, calibrate: true };

  // The limits, in pixels of the screen, milliseconds and degrees.
  var SLOP = 10;        // a finger that moves less than this did not move
  var TAP = 300;        // a tap is shorter than this
  var HOLD = 500;       // a long press
  var FLICK = 0.5;      // pixels in one millisecond at the release: a flick
  var TILT = 25;        // the degrees of a full tilt (1)
  var SPAN = 50;        // the degrees of the aim along the long side of the field
  var SHAKE = 12;       // m/s² with no gravity: a shake
  var HARD = 30;        // m/s²: a shake of the strength 1
  var STICK = 0.12;     // the radius of a stick, as a part of the short side of the field
  var DEAD = 0.15;      // a stick nearer than this to its middle is at rest
  var PULL = 0.35;      // a pull of this part of the short side of the field has the strength 1
  var WAIT = 2000;      // with no reading of the motion in this time, the browser has no sensors
  var CURSOR = 0.7;     // the left stick of a controller moves the aim this part of the width of the world in a second

  // The keys of a computer for each input. A game can change them with the
  // option `codes`.
  var CODES = {
    tilt: { left: ["ArrowLeft"], right: ["ArrowRight"], up: ["ArrowUp"], down: ["ArrowDown"] },
    heading: { left: ["KeyQ"], right: ["KeyE"] },
    shake: ["KeyN"],
    face: ["KeyF"],
    pinch: { "in": ["Minus"], out: ["Equal"] },
    pull: ["Space"],
    press: { left: ["KeyZ", "ShiftLeft"], right: ["Slash", "ShiftRight"] },
    sticks: {
      left: { up: ["KeyW"], left: ["KeyA"], down: ["KeyS"], right: ["KeyD"] },
      right: { up: ["ArrowUp"], left: ["ArrowLeft"], down: ["ArrowDown"], right: ["ArrowRight"] }
    }
  };

  // The ways of each input on a phone and on a computer, for the line of
  // the controls. {name} is the names of the keys of an input.
  var WAYS = {
    tilt: ["Tilt the phone", "{tilt} or the mouse"],
    heading: ["Turn the phone flat on a table", "The wheel or {heading}"],
    aim: ["Point the phone", "The mouse"],
    shake: ["Shake the phone", "{shake} (hold it longer for a hard shake)"],
    face: ["Turn the phone face down", "Hold {face}"],
    tap: [["Tap", "Tap with two fingers"], ["Click", "Right click, or Shift and a click"]],
    hold: ["Touch and hold", "Click and hold"],
    press: ["Touch a side of the field", "The mouse, or {press}"],
    drag: ["Drag", "Drag"],
    flick: ["Flick", "Drag fast and let go"],
    pinch: ["Pinch", "Ctrl and the wheel, or {pinch}"],
    twist: ["Turn two fingers", "Shift and the wheel"],
    spin: ["Move a finger in a circle", "Drag in a circle"],
    pull: ["Pull back and let go", "Hold {pull} and let go, or drag"],
    sticks: [["Left thumb", "Right thumb"], ["{sticks.left}", "{sticks.right} or the mouse button"]]
  };

  var NAMES = { Minus: "-", Equal: "+", Slash: "/", Space: "Space", ShiftLeft: "Left Shift", ShiftRight: "Right Shift" };

  function clamp(value, low, high) { return Math.max(low, Math.min(high, value)); }
  // An angle from -π to π.
  function wrap(angle) { return angle - TAU * Math.floor((angle + Math.PI) / TAU); }
  function length(x, y) { return Math.sqrt(x * x + y * y); }

  // A filter for a value that shakes (the One Euro filter of Casiez,
  // Roussel and Vogel): a small change when the value is slow, and a
  // short delay when it is fast. `slow` is the cutoff in hertz, `fast`
  // adds to it for each unit of speed.
  function filter(slow, fast) {
    var value = null, speed = 0;
    function part(cutoff, dt) { return 1 / (1 + 1 / (TAU * cutoff * dt)); }
    var self = function (raw, dt) {
      if (value === null) { value = raw; return value; }
      if (!(dt > 0)) { return value; }
      speed += part(1, dt) * ((raw - value) / dt - speed);
      value += part(slow + fast * Math.abs(speed), dt) * (raw - value);
      return value;
    };
    self.reset = function () { value = null; speed = 0; };
    return self;
  }

  // The name of a key for a person: KeyN is N.
  function keyName(code) {
    if (NAMES[code]) { return NAMES[code]; }
    var m = /^(Key|Digit)(.)$/.exec(code);
    if (m) { return m[2]; }
    return code.replace(/^Arrow/, "").replace(/([a-z])([A-Z])/g, "$1 $2");
  }

  // The names of the keys of an input: "N", "Z or Left Shift", "the
  // arrows", "W, A, S and D".
  function keyNames(codes) {
    if (Array.isArray(codes)) { return codes.map(keyName).join(" or "); }
    var parts = Object.keys(codes).map(function (part) { return codes[part][0]; });
    if (parts.every(function (code) { return /^Arrow/.test(code); }) && parts.length === 4) { return "the arrows"; }
    var names = parts.map(keyName);
    if (names.length < 2) { return names.join(""); }
    return names.slice(0, -1).join(", ") + " and " + names[names.length - 1];
  }

  // The rotation of the phone in the frame of the Earth, from the angles
  // of the event deviceorientation (Z-X'-Y'').
  function rotation(alpha, beta, gamma) {
    var a = alpha * DEG, b = beta * DEG, g = gamma * DEG;
    var ca = Math.cos(a), sa = Math.sin(a), cb = Math.cos(b), sb = Math.sin(b), cg = Math.cos(g), sg = Math.sin(g);
    return [
      [ca * cg - sa * sb * sg, -cb * sa, ca * sg + cg * sa * sb],
      [cg * sa + ca * sb * sg, ca * cb, sa * sg - ca * cg * sb],
      [-cb * sg, sb, cb * cg]
    ];
  }

  // The angle of the screen: 90 when the phone is in landscape with its
  // top at the left.
  function screenAngle() {
    var angle = screen.orientation && typeof screen.orientation.angle === "number" ? screen.orientation.angle : (window.orientation || 0);
    return angle * DEG;
  }

  function attach(scene, canvas, options) {
    var state = scene.sense;
    var field = canvas.closest(".field") || canvas.parentNode;
    var use = {}, purposes = {};
    if (Array.isArray(options.use)) { options.use.forEach(function (name) { use[name] = true; }); }
    else { Object.keys(options.use || {}).forEach(function (name) { use[name] = true; purposes[name] = options.use[name]; }); }
    var on = options.on || {};
    var codes = {};
    Object.keys(CODES).forEach(function (name) { codes[name] = (options.codes && options.codes[name]) || CODES[name]; });
    // `motion: false`: the tilt of a game comes from the keys, the mouse
    // and a controller only.
    var usesMotion = options.motion !== false && MOTION.some(function (name) { return use[name]; });
    var usesGestures = GESTURES.some(function (name) { return use[name]; });
    var fake = window.__sense && typeof window.__sense === "object" ? window.__sense : null;

    function emit(name, data) {
      if (!(use[name] || ALWAYS[name]) || !on[name]) { return; }
      try { on[name](data); } catch (error) { setTimeout(function () { throw error; }); }
    }

    // --- The view: the screen and the world ----------------------------

    function view() { return scene.view(); }
    // A vector of the screen (to the right, down) as a vector of the world
    // (x, and y up). On a phone in portrait the world is turned.
    function toWorldVector(dx, dy, turn) {
      return turn === 1 ? [-dy, -dx] : (turn === -1 ? [dy, dx] : [dx, -dy]);
    }
    // An angle of the screen (counter-clockwise, 0 to the right) as an
    // angle of the world.
    function toWorldAngle(angle, turn) { return wrap(angle - turn * Math.PI / 2); }
    function point(clientX, clientY) { return scene.toWorld({ clientX: clientX, clientY: clientY }); }
    function middle() {
      var box = view().box;
      return box ? [box[0] / 2, box[1] / 2] : null;
    }
    function shortSide() {
      var rect = canvas.getBoundingClientRect();
      return Math.max(1, Math.min(rect.width, rect.height));
    }
    function side(clientX) {
      var rect = canvas.getBoundingClientRect();
      return clientX - rect.left < rect.width / 2 ? "left" : "right";
    }
    function given(option, fallback) {
      var value = typeof option === "function" ? option() : option;
      return value || fallback;
    }

    // --- The note on the field, and the line of the controls -----------

    var note = document.createElement("div");
    note.className = "sense-note";
    note.setAttribute("role", "status");
    note.hidden = true;
    field.appendChild(note);
    var noteTimer = null, calibrating = false;
    function tell(text, ms) {
      if (calibrating) { return; }
      note.textContent = text;
      note.hidden = !text;
      clearTimeout(noteTimer);
      if (ms) { noteTimer = setTimeout(function () { if (!calibrating) { note.hidden = true; } }, ms); }
    }

    function ways(name, phone) {
      var way = WAYS[name][phone ? 0 : 1];
      // In a game with no heading, the wheel alone is a pinch too.
      if (name === "pinch" && !phone && !use.heading) { way = "The wheel, or {pinch}"; }
      var fill = function (text) {
        return text.replace(/\{([\w.]+)\}/g, function (all, key) {
          var path = key.split("."), value = codes[path[0]];
          if (path[1]) { value = value[path[1]]; }
          return keyNames(value);
        });
      };
      return Array.isArray(way) ? way.map(fill) : fill(way);
    }

    // The line of the controls for the device now: "Tilt the phone: move
    // the paddle. Flick: spin the ball."
    function help() {
      var phone = state.device === "phone";
      var parts = [];
      Object.keys(use).forEach(function (name) {
        if (!WAYS[name] || purposes[name] === false) { return; }
        if (phone && MOTION.indexOf(name) >= 0 && (state.motion === "denied" || state.motion === "none" || state.motion === "off")) { return; }
        var way = ways(name, phone), purpose = purposes[name];
        if (Array.isArray(way)) {
          var what = Array.isArray(purpose) ? purpose : [purpose];
          // A tap: the second way only for a game that says what it does.
          way.forEach(function (one, n) {
            if (n === 0 || what[n] || name === "sticks") { parts.push(what[n] ? one + ": " + what[n] : one); }
          });
        } else {
          parts.push(purpose ? way + ": " + purpose : way);
        }
      });
      return parts.map(function (part) { return part.charAt(0).toUpperCase() + part.slice(1); }).join(". ") + (parts.length ? "." : "");
    }

    var shown = "";
    function showHelp() {
      var text = help();
      if (text === shown) { return; }
      shown = text;
      if (options.help) { options.help.textContent = text; } else { tell(text, 6000); }
    }

    function setDevice(device) {
      if (state.device === device) { return; }
      state.device = device;
      showHelp();
    }

    // --- The motion ------------------------------------------------------

    var pose = null;          // the last reading: {alpha, beta, gamma, matrix, pitch}
    var neutral = null;       // the pitch of the tilt 0, in degrees
    var aimFrom = null;       // the rotation of the phone at the middle of the field
    var lastAlpha = null;
    var gyro = 0;             // the heading of the gyroscope, with no limit
    var faceDown = false;
    var raw = { tx: 0, ty: 0, fx: 0.5, fy: 0.5 };
    var smooth = { tx: filter(1.5, 0.3), ty: filter(1.5, 0.3), fx: filter(1, 1), fy: filter(1, 1), heading: filter(1.5, 0.5) };
    var noneTimer = null;
    var gravity = null;       // the gravity, for a device with no acceleration of its own
    var shakeWindow = null, quietUntil = 0;
    // The input that moved the tilt last ("motion", "mouse", "keys" or
    // "stick"), and the raw tilt of the motion when another input took
    // the tilt: the motion takes it back when the phone moves 0.1 of a
    // full tilt from there.
    var tiltFrom = null, motionFrom = null;
    function tiltBy(name) {
      if (tiltFrom === name) { return; }
      tiltFrom = name;
      motionFrom = [raw.tx, raw.ty];
    }

    function setMotion(value) {
      if (state.motion === value) { return; }
      state.motion = value;
      if (value === "on") { clearTimeout(noneTimer); }
      if (value === "on" && use.aim && !aimFrom) {
        calibrating = true;
        note.textContent = "Hold the phone at the middle, and tap";
        note.hidden = false;
      }
      shown = "";
      showHelp();
      emit("motion", { state: value });
    }

    // The orientation of the phone, in the frame of the screen: its tilt
    // (roll and pitch, in degrees) and the way that it points.
    function onOrientation(event) {
      if (event.beta === null || event.beta === undefined || event.gamma === null || event.gamma === undefined) { return; }
      var alpha = event.alpha === null || event.alpha === undefined ? 0 : event.alpha;
      var matrix = rotation(alpha, event.beta, event.gamma);
      var up = matrix[2];
      var angle = screenAngle(), c = Math.cos(angle), s = Math.sin(angle);
      var ux = c * up[0] - s * up[1], uy = s * up[0] + c * up[1], uz = up[2];
      var roll = Math.asin(clamp(-ux, -1, 1)) / DEG;
      var pitch = Math.atan2(uy, uz) / DEG;
      pose = { alpha: alpha, beta: event.beta, gamma: event.gamma, matrix: matrix, pitch: pitch };
      setMotion("on");
      if (neutral === null) { neutral = pitch; }
      raw.tx = clamp(roll / TILT, -1, 1);
      raw.ty = clamp((((pitch - neutral) % 360) + 540) % 360 - 180, -TILT, TILT) / TILT;
      if (tiltFrom !== "motion" && (!motionFrom || Math.abs(raw.tx - motionFrom[0]) > 0.1 || Math.abs(raw.ty - motionFrom[1]) > 0.1)) { tiltFrom = "motion"; }
      if (lastAlpha !== null) { gyro += wrap((alpha - lastAlpha) * DEG); }
      lastAlpha = alpha;
      // Face down: the screen looks at the floor. The two limits keep the
      // state from a quick change at one angle.
      var down = faceDown ? uz < -0.2 : uz < -0.6;
      if (down !== faceDown) { faceDown = down; updateFace(); }
      if (aimFrom) {
        // The back of the phone (-z), in the frame of the phone at the
        // middle of the field.
        var a = aimFrom, m = matrix;
        var v = [0, 1, 2].map(function (i) { return -(a[0][i] * m[0][2] + a[1][i] * m[1][2] + a[2][i] * m[2][2]); });
        var vx = c * v[0] - s * v[1], vy = s * v[0] + c * v[1];
        var span = spans();
        raw.fx = clamp(0.5 + Math.atan2(vx, -v[2]) / DEG / span[0], 0, 1);
        raw.fy = clamp(0.5 - Math.atan2(vy, -v[2]) / DEG / span[1], 0, 1);
        aimSource = "motion";
      }
    }

    // The degrees of the aim along the width and the height of the field.
    function spans() {
      var rect = canvas.getBoundingClientRect();
      var long = Math.max(rect.width, rect.height, 1);
      return [SPAN * rect.width / long, SPAN * rect.height / long];
    }

    function onMotion(event) {
      var a = event.acceleration, x, y, z;
      if (a && a.x !== null && a.x !== undefined) { x = a.x; y = a.y || 0; z = a.z || 0; }
      else {
        var g = event.accelerationIncludingGravity;
        if (!g || g.x === null || g.x === undefined) { return; }
        // A device with no acceleration of its own: remove the gravity
        // (a filter that keeps the slow part).
        if (!gravity) { gravity = [g.x, g.y || 0, g.z || 0]; }
        gravity = [0.8 * gravity[0] + 0.2 * g.x, 0.8 * gravity[1] + 0.2 * (g.y || 0), 0.8 * gravity[2] + 0.2 * (g.z || 0)];
        x = g.x - gravity[0]; y = (g.y || 0) - gravity[1]; z = (g.z || 0) - gravity[2];
      }
      setMotion("on");
      var size = Math.sqrt(x * x + y * y + z * z), now = performance.now();
      if (shakeWindow) { shakeWindow.peak = Math.max(shakeWindow.peak, size); }
      else if (size >= SHAKE && now >= quietUntil) { shakeWindow = { at: now, peak: size }; }
      endShake(now);
    }

    // A shake ends 150 ms after its start, with the largest acceleration
    // of that time. The next shake can start 350 ms later.
    function endShake(now) {
      if (!shakeWindow || now - shakeWindow.at < 150) { return; }
      var strength = Math.round(clamp(shakeWindow.peak / HARD, 0, 1) * 100) / 100;
      shakeWindow = null;
      quietUntil = now + 350;
      emit("shake", { strength: strength });
    }

    function listen() {
      window.addEventListener("deviceorientation", onOrientation);
      window.addEventListener("devicemotion", onMotion);
      if (!fake) {
        noneTimer = setTimeout(function () { if (state.motion === "wait") { setMotion("none"); } }, WAIT);
      }
    }

    // The permission of the motion. On iOS a tap of the person must ask:
    // DeviceOrientationEvent.requestPermission() rejects a call with no
    // tap. Another browser answers at once, or has no such function.
    function permission(kind, tap) {
      if (fake && fake.permission) {
        return tap ? Promise.resolve(fake.permission) : Promise.reject(new Error("NotAllowedError"));
      }
      var type = window[kind];
      if (!type || typeof type.requestPermission !== "function") { return Promise.resolve("granted"); }
      try { return Promise.resolve(type.requestPermission()); } catch (error) { return Promise.reject(error); }
    }

    var start = null;         // the button "Tap to start the motion"
    function button() {
      if (start) { return; }
      start = document.createElement("button");
      start.type = "button";
      start.className = "main sense-start";
      start.textContent = "Tap to start the motion";
      start.addEventListener("click", function () { ask(); });
      field.appendChild(start);
    }

    var asked = false;
    // Ask for the motion from a tap of the person (the button, or a button
    // of the page). The answer comes one time.
    function ask() {
      if (asked || state.motion !== "ask") { return; }
      asked = true;
      // Both calls in the same tap: the second one has the tap too.
      Promise.all([permission("DeviceOrientationEvent", true), permission("DeviceMotionEvent", true)]).then(function (answers) {
        if (start) { start.parentNode.removeChild(start); start = null; }
        if (answers.every(function (answer) { return answer === "granted"; })) { setMotion("wait"); listen(); }
        else { setMotion("denied"); }
      }, function () {
        if (start) { start.parentNode.removeChild(start); start = null; }
        setMotion("denied");
      });
    }

    function startMotion() {
      if (!usesMotion) { state.motion = "off"; return; }
      if (fake && fake.sensors === false) { setMotion("none"); return; }
      if (!fake && !window.DeviceOrientationEvent && !window.DeviceMotionEvent) { setMotion("none"); return; }
      // A first call with no tap: iOS rejects it while it has no answer of
      // the person, and gives "granted" or "denied" when it has one.
      permission("DeviceOrientationEvent", false).then(function (answer) {
        if (answer === "denied") { setMotion("denied"); } else { listen(); }
      }, function () {
        setMotion("ask");
        button();
      });
    }

    // The pose of the phone now is the middle: the tilt 0, and the aim at
    // the middle of the field.
    function calibrate() {
      if (!pose) { return; }
      neutral = pose.pitch;
      aimFrom = pose.matrix;
      raw.tx = clamp(raw.tx, -1, 1);
      raw.ty = 0;
      raw.fx = 0.5; raw.fy = 0.5;
      smooth.fx.reset(); smooth.fy.reset();
      aimSource = "motion";
      if (calibrating) { calibrating = false; note.hidden = true; }
      emit("calibrate", {});
    }

    // --- The keys of a computer ------------------------------------------

    var held = {};            // "input.part" -> the time of the press
    var bindings = {};        // code -> ["input.part"]
    function bind(name, value, path) {
      if (Array.isArray(value)) {
        value.forEach(function (code) { (bindings[code] = bindings[code] || []).push(path); });
      } else {
        Object.keys(value).forEach(function (part) { bind(name, value[part], path + "." + part); });
      }
    }
    Object.keys(codes).forEach(function (name) { if (use[name]) { bind(name, codes[name], name); } });

    function isDown(path) { return !!held[path]; }
    // A direction of the screen from four keys: [right, down].
    function keyVector(path) {
      var x = (isDown(path + ".right") ? 1 : 0) - (isDown(path + ".left") ? 1 : 0);
      var y = (isDown(path + ".down") ? 1 : 0) - (isDown(path + ".up") ? 1 : 0);
      var size = length(x, y);
      return size > 1 ? [x / size, y / size] : [x, y];
    }

    function keyDown(path, now) {
      var parts = path.split(".");
      held[path] = now;
      if (parts[0] === "tilt") { mouseTilt = [0, 0]; tiltBy("keys"); }
      if (parts[0] === "pull") { emit("pull", { phase: "start", strength: 0, vector: [0, 0], point: null }); }
      if (parts[0] === "press") { emit("press", { down: true, side: parts[1], point: null, id: "key" }); }
      if (parts[0] === "face") { updateFace(); }
      if (parts[0] === "pinch") {
        var change = parts[1] === "out" ? 1.1 : 1 / 1.1;
        emit("pinch", { phase: "move", scale: change, change: change, point: middle() });
      }
    }

    function keyUp(path, now) {
      var parts = path.split("."), since = held[path];
      delete held[path];
      if (parts[0] === "shake") {
        emit("shake", { strength: Math.round((0.4 + 0.6 * clamp((now - since) / 600, 0, 1)) * 100) / 100 });
      }
      if (parts[0] === "pull") { emit("pull", keyPull(since, now, "end")); }
      if (parts[0] === "press") { emit("press", { down: false, side: parts[1], point: null, id: "key" }); }
      if (parts[0] === "face") { updateFace(); }
    }

    // A pull of the key: its strength grows for one second.
    function keyPull(since, now, phase) {
      var strength = clamp((now - since) / 1000, 0, 1);
      var turn = view().turn, unit = view().unit || 1;
      var v = toWorldVector(0, strength * PULL * shortSide(), turn);
      return { phase: phase, strength: Math.round(strength * 100) / 100, vector: [v[0] / unit, v[1] / unit], point: null };
    }

    function typing(event) { return event.target && event.target.closest && event.target.closest("textarea, input, select"); }

    window.addEventListener("keydown", function (event) {
      var paths = bindings[event.code];
      if (!paths || typing(event)) { return; }
      event.preventDefault();
      setDevice("computer");
      if (event.repeat) { return; }
      var now = performance.now();
      paths.forEach(function (path) { if (!held[path]) { keyDown(path, now); } });
    });
    window.addEventListener("keyup", function (event) {
      var paths = bindings[event.code];
      if (!paths) { return; }
      var now = performance.now();
      paths.forEach(function (path) { if (held[path]) { keyUp(path, now); } });
    });
    // A window that loses the focus gets no keyup: the keys go up.
    window.addEventListener("blur", function () {
      var now = performance.now();
      Object.keys(held).forEach(function (path) { keyUp(path, now); });
    });

    function updateFace() {
      var value = faceDown || isDown("face") ? "down" : "up";
      if (value === state.face) { return; }
      state.face = value;
      emit("face", { down: value === "down" });
    }

    // --- The gestures ----------------------------------------------------

    var fingers = {};         // by pointerId
    var gesture = null;       // from the first finger down to the last finger up
    var mouseTilt = [0, 0];   // the tilt of the mouse, on the screen
    var aimSource = null;     // "motion", "mouse" or "pad": the last source of the aim
    var mouseAim = null;
    var padAim = null;        // the aim that the left stick of a controller moves
    var mouseStick = null;    // the mouse button that holds the right stick: [clientX, clientY]
    var sticks = { left: null, right: null };   // the finger of each stick
    var rings = {};
    var spinAt = null;        // the last angle of the finger around the point of the spin
    var spinner = null;       // the finger of the spin: the first finger of a gesture

    function count() { return Object.keys(fingers).length; }
    function weight() {
      return Object.keys(fingers).reduce(function (sum, id) { return sum + fingers[id].weight; }, 0);
    }
    function firstFinger() {
      var ids = Object.keys(fingers);
      return ids.length ? fingers[ids[0]] : null;
    }

    // A vector of the screen in pixels as a vector of the world in units.
    function worldUnits(dx, dy) {
      var v = view(), w = toWorldVector(dx, dy, v.turn), unit = v.unit || 1;
      return [w[0] / unit, w[1] / unit];
    }

    function two() {
      var ids = Object.keys(fingers), a = fingers[ids[0]], b = fingers[ids[1]];
      return { distance: Math.max(1, length(b.x - a.x, b.y - a.y)), angle: Math.atan2(-(b.y - a.y), b.x - a.x), x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 };
    }

    function spinCenter() { return given(options.spin && options.spin.center, middle()); }

    // The angle of a point of the world around the point of the spin, or
    // null near that point.
    function spinAngle(at) {
      var center = spinCenter(), box = view().box;
      if (!at || !center || !box) { return null; }
      var dx = at[0] - center[0], dy = at[1] - center[1];
      if (length(dx, dy) < 0.08 * Math.min(box[0], box[1])) { return null; }
      return Math.atan2(dy, dx);
    }

    // A finger near the point of the spin turns nothing: the next angle
    // far from it starts again.
    function spinTo(at) {
      var angle = spinAngle(at);
      if (angle === null) { spinAt = null; return; }
      if (spinAt !== null) {
        var change = wrap(angle - spinAt);
        state.spin += change;
        emit("spin", { angle: state.spin, change: change });
      }
      spinAt = angle;
    }

    function pullOf(finger, phase) {
      var dx = finger.x - finger.x0, dy = finger.y - finger.y0;
      return {
        phase: phase,
        strength: Math.round(clamp(length(dx, dy) / (PULL * shortSide()), 0, 1) * 100) / 100,
        vector: worldUnits(dx, dy),
        point: point(finger.x, finger.y)
      };
    }

    // The velocity of a finger in its last 100 ms, in pixels in one ms.
    function velocity(finger) {
      var trail = finger.trail, last = trail[trail.length - 1], first = last;
      for (var i = trail.length - 1; i >= 0 && last[0] - trail[i][0] <= 100; i--) { first = trail[i]; }
      var dt = last[0] - first[0];
      if (dt <= 0 || performance.now() - last[0] > 100) { return [0, 0]; }
      return [(last[1] - first[1]) / dt, (last[2] - first[2]) / dt];
    }

    // The vector of a stick: from the place where its finger went down,
    // with the length 1 at its radius.
    function stickVector(finger) {
      var radius = Math.max(40, STICK * shortSide());
      var dx = (finger.x - finger.x0) / radius, dy = (finger.y - finger.y0) / radius;
      var size = length(dx, dy);
      if (size > 1) { dx /= size; dy /= size; }
      return size < DEAD ? [0, 0] : [dx, dy];
    }

    function ring(name, finger) {
      if (!use.sticks) { return; }
      var element = rings[name];
      if (!finger) { if (element) { element.hidden = true; } return; }
      if (!element) {
        element = rings[name] = document.createElement("div");
        element.className = "sense-stick";
        element.appendChild(document.createElement("i"));
        field.appendChild(element);
      }
      var box = field.getBoundingClientRect(), left = box.left + field.clientLeft, top = box.top + field.clientTop, radius = Math.max(40, STICK * shortSide()), v = stickVector(finger);
      element.hidden = false;
      element.style.left = (finger.x0 - left) + "px";
      element.style.top = (finger.y0 - top) + "px";
      element.style.width = element.style.height = 2 * radius + "px";
      element.firstChild.style.transform = "translate(" + v[0] * radius + "px, " + v[1] * radius + "px)";
    }

    function mousePlace(event) {
      var rect = canvas.getBoundingClientRect();
      mouseTilt = [
        clamp((event.clientX - rect.left - rect.width / 2) / (rect.width / 2), -1, 1),
        clamp((event.clientY - rect.top - rect.height / 2) / (rect.height / 2), -1, 1)
      ];
      if (use.tilt) { tiltBy("mouse"); }
      if (use.aim) { mouseAim = point(event.clientX, event.clientY); aimSource = "mouse"; }
    }

    function down(event) {
      var now = performance.now();
      var touch = event.pointerType !== "mouse";
      setDevice(touch ? "phone" : "computer");
      if (usesGestures) { event.preventDefault(); }
      try { canvas.setPointerCapture(event.pointerId); } catch (error) { /* the pointer is gone */ }
      var finger = fingers[event.pointerId] = {
        // A right click, or Shift and a click, is a tap of two fingers.
        id: event.pointerId, touch: touch, weight: !touch && (event.button === 2 || event.shiftKey) ? 2 : 1,
        x0: event.clientX, y0: event.clientY, x: event.clientX, y: event.clientY, t0: now,
        side: side(event.clientX), moved: false, trail: [[now, event.clientX, event.clientY]]
      };
      state.pointer = point(event.clientX, event.clientY);
      if (!touch) { mousePlace(event); }
      if (!gesture) {
        gesture = { at: now, count: 0, moved: false, held: false, multi: false, drag: false, pull: false, first: finger };
        gesture.timer = setTimeout(function () {
          if (gesture && count() === 1 && !gesture.moved && !gesture.multi) {
            gesture.held = true;
            var one = firstFinger();
            emit("hold", { point: point(one.x, one.y), side: one.side });
          }
        }, HOLD);
      }
      gesture.count = Math.max(gesture.count, weight());
      emit("press", { down: true, side: finger.side, point: state.pointer, id: finger.id });
      // Each side of the field has a stick, for the first finger there.
      if (touch && !sticks[finger.side]) { sticks[finger.side] = finger; ring(finger.side, finger); }
      if (!touch && event.button === 0 && use.sticks) { mouseStick = [event.clientX, event.clientY]; }
      if (count() === 2) {
        // Two fingers: a pinch and a twist. A drag of one finger stops.
        endOne(false);
        gesture.multi = true;
        var now2 = two();
        gesture.two = { distance: now2.distance, angle: now2.angle, scale: 1, turned: 0, last: now2 };
        emit("pinch", { phase: "start", scale: 1, change: 1, point: point(now2.x, now2.y) });
        emit("twist", { phase: "start", angle: 0, change: 0 });
      } else if (count() === 1) {
        spinner = finger;
        spinAt = null;
        spinTo(state.pointer);
      }
    }

    function move(event) {
      var finger = fingers[event.pointerId];
      if (event.pointerType === "mouse") {
        mousePlace(event);
        state.pointer = point(event.clientX, event.clientY);
        if (mouseStick) { mouseStick = [event.clientX, event.clientY]; }
      }
      if (!finger) { return; }
      var now = performance.now();
      finger.x = event.clientX; finger.y = event.clientY;
      finger.trail.push([now, finger.x, finger.y]);
      while (finger.trail.length > 2 && now - finger.trail[0][0] > 200) { finger.trail.shift(); }
      state.pointer = point(finger.x, finger.y);
      if (!finger.moved && length(finger.x - finger.x0, finger.y - finger.y0) > SLOP) { finger.moved = true; gesture.moved = true; }
      if (sticks[finger.side] === finger) { ring(finger.side, finger); }
      // The spin follows its finger, also while other fingers touch the
      // field: a second finger can fire while the first one turns.
      if (finger === spinner) { spinTo(state.pointer); }
      if (gesture.two && count() === 2) {
        var now2 = two(), last = gesture.two.last;
        var change = now2.distance / last.distance, turned = wrap(now2.angle - last.angle);
        gesture.two.scale = now2.distance / gesture.two.distance;
        gesture.two.turned += turned;
        gesture.two.last = now2;
        emit("pinch", { phase: "move", scale: gesture.two.scale, change: change, point: point(now2.x, now2.y) });
        emit("twist", { phase: "move", angle: gesture.two.turned, change: turned });
        return;
      }
      if (gesture.multi || count() !== 1) { return; }
      if (!finger.moved) { return; }
      var previous = finger.trail.length > 1 ? finger.trail[finger.trail.length - 2] : [now, finger.x0, finger.y0];
      emit("drag", {
        phase: gesture.drag ? "move" : "start", point: state.pointer, start: point(finger.x0, finger.y0),
        change: worldUnits(finger.x - (gesture.drag ? previous[1] : finger.x0), finger.y - (gesture.drag ? previous[2] : finger.y0))
      });
      emit("pull", pullOf(finger, gesture.pull ? "move" : "start"));
      gesture.drag = gesture.pull = true;
    }

    // The end of a gesture of one finger: a drag, a pull, and a flick.
    function endOne(flick) {
      var finger = firstFinger();
      if (!gesture || !finger) { return; }
      if (gesture.drag) {
        emit("drag", { phase: "end", point: point(finger.x, finger.y), start: point(finger.x0, finger.y0), change: [0, 0] });
        if (flick) {
          var v = velocity(finger), speed = length(v[0], v[1]);
          if (speed >= FLICK) {
            var w = worldUnits(v[0] * 1000, v[1] * 1000);
            emit("flick", { velocity: w, speed: length(w[0], w[1]), point: point(finger.x, finger.y) });
          }
        }
      }
      if (gesture.pull) { emit("pull", flick ? pullOf(finger, "end") : { phase: "end", strength: 0, vector: [0, 0], point: null }); }
      gesture.drag = gesture.pull = false;
    }

    function up(event) {
      var finger = fingers[event.pointerId];
      if (event.pointerType === "mouse") { mouseStick = null; }
      if (!finger) { return; }
      var cancel = event.type === "pointercancel";
      if (count() === 1) { endOne(!cancel); }
      if (gesture.two) {
        emit("pinch", { phase: "end", scale: gesture.two.scale, change: 1, point: point(gesture.two.last.x, gesture.two.last.y) });
        emit("twist", { phase: "end", angle: gesture.two.turned, change: 0 });
        gesture.two = null;
      }
      delete fingers[event.pointerId];
      if (finger === spinner) { spinner = null; }
      emit("press", { down: false, side: finger.side, point: point(finger.x, finger.y), id: finger.id });
      if (sticks[finger.side] === finger) { sticks[finger.side] = null; ring(finger.side, null); }
      if (count() > 0) { return; }
      clearTimeout(gesture.timer);
      var quick = performance.now() - gesture.at < TAP;
      var tap = !cancel && !gesture.moved && !gesture.held && quick;
      var first = { count: gesture.count, point: point(gesture.first.x0, gesture.first.y0), side: gesture.first.side };
      gesture = null;
      if (!tap) { return; }
      // The tap after the start of the motion puts the aim at the middle.
      if (calibrating && pose) { calibrate(); return; }
      emit("tap", first);
    }

    if (usesGestures || use.tilt || use.aim) {
      canvas.addEventListener("pointerdown", down);
      canvas.addEventListener("pointermove", move);
      canvas.addEventListener("pointerup", up);
      canvas.addEventListener("pointercancel", up);
    }
    if (usesGestures) {
      // The field does not scroll the page, does not zoom, and opens no menu.
      canvas.style.touchAction = "none";
      canvas.style.userSelect = canvas.style.webkitUserSelect = "none";
      canvas.style.webkitTouchCallout = "none";
      canvas.addEventListener("contextmenu", function (event) { event.preventDefault(); });
      canvas.addEventListener("touchmove", function (event) { event.preventDefault(); }, { passive: false });
      canvas.addEventListener("gesturestart", function (event) { event.preventDefault(); });
    }
    // The wheel: the heading, a pinch with Ctrl, a twist with Shift.
    if (use.heading || use.pinch || use.twist) {
      canvas.addEventListener("wheel", function (event) {
        var delta = event.deltaY || event.deltaX;
        if (event.deltaMode === 1) { delta *= 33; }
        if (!delta) { return; }
        var kind = event.ctrlKey ? "pinch" : (event.shiftKey ? "twist" : "heading");
        // In a game with a pinch and no heading, the wheel alone is a pinch.
        if (kind === "heading" && !use.heading && use.pinch) { kind = "pinch"; }
        if (!use[kind]) { return; }
        event.preventDefault();
        setDevice("computer");
        if (kind === "pinch") {
          var change = Math.exp(-delta / 500);
          emit("pinch", { phase: "move", scale: change, change: change, point: point(event.clientX, event.clientY) });
        } else {
          // 15 degrees for one step of the wheel (100), counter-clockwise up.
          var angle = -delta / 100 * 15 * DEG;
          if (kind === "twist") { emit("twist", { phase: "move", angle: angle, change: angle }); } else { manual += angle; }
        }
      }, { passive: false });
    }

    // --- The controllers (gamepad.js) ------------------------------------

    var pad = { left: [0, 0], right: [0, 0], angle: null };
    // gamepad.js gives the two sticks of the first controller, as the axes
    // of the Gamepad API (x to the right, y down).
    state.fromPad = function (left, right) {
      var dead = function (v) { var size = length(v[0], v[1]); return size < DEAD ? [0, 0] : (size > 1 ? [v[0] / size, v[1] / size] : v); };
      pad.left = dead(left || [0, 0]);
      pad.right = dead(right || [0, 0]);
      // In a game with no sticks, the left stick gives the tilt.
      if (use.tilt && !use.sticks && (pad.left[0] !== 0 || pad.left[1] !== 0)) {
        if (tiltFrom !== "stick") { mouseTilt = [0, 0]; }
        tiltBy("stick");
      }
      // The right stick turns the heading: a full circle of the stick is a
      // full turn.
      if (use.heading) {
        if (length(pad.right[0], pad.right[1]) > 0.5) {
          var angle = toWorldAngle(Math.atan2(-pad.right[1], pad.right[0]), view().turn);
          if (pad.angle !== null) { manual += wrap(angle - pad.angle); }
          pad.angle = angle;
        } else {
          pad.angle = null;
        }
      }
    };

    // --- The values at each frame ----------------------------------------

    var manual = 0;           // the heading of the wheel, the keys and the controller
    var last = performance.now();

    // A stick: a finger on its side, its keys and a controller (directions
    // of the screen), and for the right stick the mouse button (from the
    // point `from` of the world to the mouse).
    function stick(name, keys, v) {
      var finger = sticks[name], x = keys[0] + pad[name][0], y = keys[1] + pad[name][1];
      if (finger) { var f = stickVector(finger); x += f[0]; y += f[1]; }
      var world = toWorldVector(x, y, v.turn);
      if (name === "right" && mouseStick) {
        var at = point(mouseStick[0], mouseStick[1]), from = given(options.sticks && options.sticks.from, middle());
        var dx = at && from ? at[0] - from[0] : 0, dy = at && from ? at[1] - from[1] : 0, far = length(dx, dy);
        if (far > 0) { world = [world[0] + dx / far, world[1] + dy / far]; }
      }
      var size = length(world[0], world[1]);
      if (size > 1) { world = [world[0] / size, world[1] / size]; }
      var target = state.sticks[name];
      target.x = world[0] || 0;
      target.y = world[1] || 0;
      target.down = !!finger || size > 0 || (name === "right" && !!mouseStick);
    }

    function frame(now) {
      requestAnimationFrame(frame);
      var dt = Math.min(0.1, Math.max(0, (now - last) / 1000));
      last = now;
      var v = view();
      endShake(performance.now());
      // The tilt: the motion (with the filter), the keys, the mouse, and
      // the left stick of a controller in a game with no sticks.
      var keys = keyVector("tilt");
      var thumb = use.sticks ? [0, 0] : pad.left;
      var tx = clamp(smooth.tx(raw.tx, dt) + keys[0] + (use.tilt ? mouseTilt[0] : 0) + thumb[0], -1, 1);
      var ty = clamp(smooth.ty(raw.ty, dt) + keys[1] + (use.tilt ? mouseTilt[1] : 0) + thumb[1], -1, 1);
      var tilt = toWorldVector(tx, ty, v.turn);
      state.tilt.x = clamp(tilt[0], -1, 1) || 0;
      state.tilt.y = clamp(tilt[1], -1, 1) || 0;
      state.tilt.from = tiltFrom || (state.device === "phone" ? "motion" : "mouse");
      // The heading: the gyroscope (with the filter), the wheel, Q and E
      // (half a turn in a second), and the right stick of a controller.
      manual += ((isDown("heading.left") ? 1 : 0) - (isDown("heading.right") ? 1 : 0)) * Math.PI * dt;
      state.heading = smooth.heading(gyro, dt) + manual;
      // The aim: the motion after the calibration, the mouse, or the left
      // stick of a controller. The stick moves the aim as a cursor, from
      // where it is; a phone that points (after the calibration) keeps
      // the aim.
      var fx = smooth.fx(raw.fx, dt), fy = smooth.fy(raw.fy, dt);
      if (use.aim && !aimFrom && v.box && (pad.left[0] || pad.left[1])) {
        var from = state.aim || middle(), cursor = toWorldVector(pad.left[0], pad.left[1], v.turn), far = CURSOR * v.box[0] * dt;
        padAim = [clamp(from[0] + cursor[0] * far, 0, v.box[0]), clamp(from[1] + cursor[1] * far, 0, v.box[1])];
        aimSource = "pad";
      }
      if (aimSource === "motion" && aimFrom) {
        var rect = canvas.getBoundingClientRect();
        state.aim = point(rect.left + fx * rect.width, rect.top + fy * rect.height);
      } else if (aimSource === "mouse" && mouseAim) {
        state.aim = mouseAim;
      } else if (aimSource === "pad" && padAim) {
        state.aim = padAim;
      } else if (!state.aim) {
        state.aim = middle();
      }
      // The sticks: a finger on each side, the keys, the mouse and a
      // controller.
      if (use.sticks) {
        stick("left", keyVector("sticks.left"), v);
        stick("right", keyVector("sticks.right"), v);
      }
      // A pull of a key.
      if (isDown("pull")) { emit("pull", keyPull(held.pull, performance.now(), "move")); }
    }

    // --- Messages to the server ------------------------------------------

    var parts = null, lastSent = null;
    // A part of the next message: a later part with the same key replaces
    // the earlier one.
    state.post = function (part) {
      parts = parts || {};
      Object.keys(part).forEach(function (key) { parts[key] = part[key]; });
    };
    scene.onMoment(function () {
      var values = null;
      try { values = options.send ? options.send(state) : null; } catch (error) { setTimeout(function () { throw error; }); }
      var text = values ? JSON.stringify(values) : null;
      // A value that did not change goes to the server one time.
      var message = {};
      if (values && text !== lastSent) { Object.keys(values).forEach(function (key) { message[key] = values[key]; }); }
      if (parts) { Object.keys(parts).forEach(function (key) { message[key] = parts[key]; }); }
      if (Object.keys(message).length === 0) { return; }
      if (scene.send(message)) { lastSent = text; parts = null; }
    });

    // --- Start -----------------------------------------------------------

    state.calibrate = calibrate;
    state.ask = ask;
    state.help = help;
    state.device = window.matchMedia && window.matchMedia("(hover: none) and (pointer: coarse)").matches ? "phone" : "computer";
    state.ready = true;

    if (fake) { fakes(fake); }
    startMotion();
    showHelp();
    requestAnimationFrame(frame);
    return state;

    // --- Fake sensors, for the checks of a browser -----------------------

    function fakes(sense) {
      var now = { alpha: 0, beta: 45, gamma: 0 };
      function orient(alpha, beta, gamma) {
        now = { alpha: alpha, beta: beta, gamma: gamma };
        var init = { alpha: alpha, beta: beta, gamma: gamma, absolute: false };
        var event;
        try { event = new DeviceOrientationEvent("deviceorientation", init); } catch (error) {
          event = new Event("deviceorientation");
          Object.keys(init).forEach(function (key) { event[key] = init[key]; });
        }
        window.dispatchEvent(event);
      }
      function accelerate(x, y, z) {
        var init = { acceleration: { x: x, y: y, z: z }, accelerationIncludingGravity: { x: x, y: y, z: z + 9.81 }, rotationRate: { alpha: 0, beta: 0, gamma: 0 }, interval: 16 };
        var event;
        try { event = new DeviceMotionEvent("devicemotion", init); } catch (error) {
          event = new Event("devicemotion");
          Object.keys(init).forEach(function (key) { event[key] = init[key]; });
        }
        window.dispatchEvent(event);
      }
      // A reading of the orientation, in degrees.
      sense.pose = orient;
      // The pose for a tilt of the screen (x to the right, y down, from -1
      // to 1) from the pose of the calibration.
      sense.tilt = function (x, y) {
        if (neutral === null) { orient(now.alpha, now.beta, now.gamma); }
        var r = clamp(x, -1, 1) * TILT * DEG, p = (neutral + clamp(y, -1, 1) * TILT) * DEG;
        var sx = -Math.sin(r), sy = Math.cos(r) * Math.sin(p), sz = Math.cos(r) * Math.cos(p);
        var angle = screenAngle(), c = Math.cos(angle), s = Math.sin(angle);
        var ux = c * sx + s * sy, uy = -s * sx + c * sy;
        orient(now.alpha, Math.asin(clamp(uy, -1, 1)) / DEG, Math.atan2(-ux, sz) / DEG);
      };
      // Turn the phone counter-clockwise (seen from above), in degrees.
      sense.turn = function (degrees) { orient(((now.alpha + degrees) % 360 + 360) % 360, now.beta, now.gamma); };
      // A shake: readings of the motion with a peak of strength × 30 m/s².
      sense.shake = function (strength) {
        var peak = clamp(strength, 0, 1) * HARD;
        [0.5, 1, -0.8, 0.3, 0].forEach(function (part, n) { setTimeout(function () { accelerate(peak * part, 0, 0); }, n * 20); });
      };
      // The phone face down, or face up again.
      var before = null;
      sense.face = function (which) {
        if (which === "down") { before = now; orient(now.alpha, 180, 0); }
        else { var back = before || { alpha: now.alpha, beta: 45, gamma: 0 }; orient(back.alpha, back.beta, back.gamma); }
      };
    }
  }

  window.BoidsSense = { attach: attach, codes: CODES };
})();
