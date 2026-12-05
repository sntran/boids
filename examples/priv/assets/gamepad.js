// The controllers of the games of the site: the Gamepad API
// (`navigator.getGamepads()` and the event `gamepadconnected`). A
// controller that the computer or the phone paired (with Bluetooth or a
// cable) works with no other step. scene.js loads this file for a scene
// with keys or with the option `sense`.
//
// A controller gives the keys of the game: the option `keys` of
// `Boids.scene` (`scene.keys`). So each game with keys gets the
// controllers with no change of the game:
//
// - The d-pad and the left stick are the arrows: the four arrows of the
//   pad (`pad: true`), or an action with the code of an arrow key or of
//   W, A, S or D (ArrowUp or KeyW for up, and so on).
// - A, B, X and Y are the other actions, in their order. An action with
//   the code of Shift (to run) is not one of them: the shoulder buttons
//   and the triggers give it. With no other action, A gives it too.
// - The shoulder buttons and the triggers give the action with Shift, or
//   else the action of A.
// - Start gives the button of the page that the scene copies to the field
//   of a phone (the list `mirror`): "Next", "Play again". A gives it too
//   in a game with no action.
// - The first controller is player 1, and the second is player 2: an
//   action with `player: 2` is for the second controller. In a game with
//   no action for player 2, each controller is player 1.
//
// The arrows of the pad are directions of the screen, so on a phone the
// scene turns them to directions of the world, as for a touch.
//
// For a scene with the option `sense` (sense.js), the two sticks of the
// first controller are the two sticks of the game (`scene.sense.sticks`),
// the right stick turns the heading (a full circle of the stick is a full
// turn), and the left stick moves the aim.
(function () {
  "use strict";
  // The buttons of the standard map of a controller.
  var BUTTONS = { a: 0, b: 1, x: 2, y: 3, lb: 4, rb: 5, lt: 6, rt: 7, start: 9, up: 12, down: 13, left: 14, right: 15 };
  // A stick that is farther than this from its middle is an arrow.
  var DEAD = 0.5;
  var ARROWS = { up: ["ArrowUp", "KeyW"], down: ["ArrowDown", "KeyS"], left: ["ArrowLeft", "KeyA"], right: ["ArrowRight", "KeyD"] };
  var SHIFT = ["ShiftLeft", "ShiftRight"];

  function has(action, codes) { return (action.codes || []).some(function (code) { return codes.indexOf(code) >= 0; }); }

  // True while an element shows in the page: no part of the page that
  // holds it is hidden.
  function inPage(element) {
    for (var e = element; e && e !== document.body; e = e.parentNode) { if (e.hidden) { return false; } }
    return !!element;
  }

  // What an action does: a key that the controller holds, or a message at
  // each press.
  function target(action) {
    if (!action) { return null; }
    return action.key ? { hold: action.key } : { send: action.send };
  }

  // The button of the page for the end of a level, while it shows.
  function mirror(keys) {
    return {
      click: function () {
        (keys.mirror || []).some(function (entry) {
          var button = entry instanceof Element ? entry : entry.button;
          var when = entry instanceof Element ? null : entry.when;
          if (inPage(button) && !button.disabled && (!when || when())) { button.click(); return true; }
          return false;
        });
      }
    };
  }

  // The controls of one player in a game: what each part of a controller
  // gives.
  function controls(keys, player) {
    var all = keys.actions || [];
    var mine = all.filter(function (action) { return (action.player || 1) === player; });
    if (mine.length === 0 && player > 1) { return controls(keys, 1); }
    var map = {};
    Object.keys(ARROWS).forEach(function (name) {
      var action = mine.filter(function (one) { return has(one, ARROWS[name]); })[0];
      map[name] = keys.pad && player === 1 ? { hold: "pad-" + name } : target(action);
    });
    var shift = mine.filter(function (one) { return has(one, SHIFT); })[0];
    var others = mine.filter(function (one) {
      return one !== shift && !Object.keys(ARROWS).some(function (name) { return has(one, ARROWS[name]); });
    });
    if (others.length === 0 && shift) { others = [shift]; }
    ["a", "b", "x", "y"].forEach(function (name, n) { map[name] = target(others[n]); });
    map.lb = map.rb = map.lt = map.rt = target(shift || others[0]);
    map.start = mirror(keys);
    if (!map.a) { map.a = map.start; }
    return map;
  }

  // The parts of a controller that are down now.
  function pressed(pad) {
    var down = {};
    var button = function (n) { var b = pad.buttons[n]; return !!b && (b.pressed || b.value > 0.5); };
    Object.keys(BUTTONS).forEach(function (name) { down[name] = button(BUTTONS[name]); });
    var x = pad.axes[0] || 0, y = pad.axes[1] || 0;
    if (x < -DEAD) { down.left = true; }
    if (x > DEAD) { down.right = true; }
    if (y < -DEAD) { down.up = true; }
    if (y > DEAD) { down.down = true; }
    return down;
  }

  // A small note on the field: "Controller 1 connected". The notes of
  // some seconds are in one note.
  var note = null, timer = null, lines = [];
  function tell(text) {
    var field = document.querySelector(".field");
    if (!field) { return; }
    if (!note) { note = document.createElement("span"); note.className = "gamepad"; note.setAttribute("role", "status"); }
    if (lines.indexOf(text) < 0) { lines.push(text); }
    note.textContent = lines.join(". ");
    field.appendChild(note);
    clearTimeout(timer);
    timer = setTimeout(function () { lines = []; if (note.parentNode) { note.parentNode.removeChild(note); } }, 3000);
  }

  function list() {
    try {
      return Array.prototype.filter.call(navigator.getGamepads ? navigator.getGamepads() : [], function (pad) { return pad && pad.connected !== false; });
    } catch (error) {
      // A frame of another site with no permission for the controllers.
      return [];
    }
  }

  // The parts that were down before and the player, for each controller
  // (by its index), and the controllers that the page knows.
  var before = {}, known = {};

  function apply(scene, control, down) {
    if (!control) { return; }
    if (control.hold) { scene.hold(control.hold, down); }
    else if (down && control.send) { scene.send(control.send); }
    else if (down && control.click) { control.click(); }
  }

  // The parts of a controller that change: the scenes get their keys.
  function change(scenes, player, down, was) {
    scenes.forEach(function (scene) {
      var map = controls(scene.keys, player);
      Object.keys(map).forEach(function (name) {
        if (!!down[name] !== !!was[name]) { apply(scene, map[name], !!down[name]); }
      });
    });
  }

  function poll() {
    requestAnimationFrame(poll);
    var scenes = (window.Boids && window.Boids.scenes || []).filter(function (scene) { return scene.keys; });
    var pads = list().sort(function (a, b) { return a.index - b.index; });
    // The sticks of the first controller, for the gestures of a scene.
    var first = pads[0];
    (window.Boids && window.Boids.scenes || []).forEach(function (scene) {
      if (!scene.sense || !scene.sense.fromPad) { return; }
      scene.sense.fromPad(first ? [first.axes[0] || 0, first.axes[1] || 0] : null, first ? [first.axes[2] || 0, first.axes[3] || 0] : null);
    });
    var now = {};
    pads.forEach(function (pad, n) {
      var player = n + 1, was = before[pad.index] || { down: {} };
      if (!known[pad.index]) { known[pad.index] = true; tell("Controller " + player + " connected"); }
      now[pad.index] = { down: pressed(pad), player: player };
      // A controller that has another place in the list now: its keys of
      // the other player go up first.
      if (was.player && was.player !== player) { change(scenes, was.player, {}, was.down); was = { down: {} }; }
      change(scenes, player, now[pad.index].down, was.down);
    });
    // A controller that is gone: its keys go up.
    Object.keys(before).forEach(function (index) {
      if (now[index]) { return; }
      change(scenes, before[index].player, {}, before[index].down);
      delete known[index];
      tell("Controller " + before[index].player + " disconnected");
    });
    before = now;
  }

  window.addEventListener("gamepadconnected", function (event) {
    var pads = list().sort(function (a, b) { return a.index - b.index; });
    var n = pads.map(function (pad) { return pad.index; }).indexOf(event.gamepad.index);
    known[event.gamepad.index] = true;
    tell("Controller " + (n >= 0 ? n + 1 : pads.length + 1) + " connected");
  });

  window.BoidsPads = { controls: controls, pressed: pressed };
  requestAnimationFrame(poll);
})();
