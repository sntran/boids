// The shapes of the boids of some games, for the option `shapes` of
// Boids.scene (scene.js): the page of a game and the playground, which
// draws the fork of a game with the shapes of the game. Each shape is
// draw(ctx, boid, size, c, now, view): the canvas is at the point of the
// boid and not turned, boid.angle is its direction, and boid.size is the
// size of the boid in the moment (a number that the game gives).
(function () {
  function circle(ctx, x, y, r) { ctx.beginPath(); ctx.arc(x, y, Math.max(r, 0.1), 0, 2 * Math.PI); }

  function oval(ctx, x, y, rx, ry) { ctx.beginPath(); ctx.ellipse(x, y, Math.max(rx, 0.1), Math.max(ry, 0.1), 0, 0, 2 * Math.PI); }

  // Hedge Run: the colors of the cats, in the order of their numbers.
  var catColors = ["warm", "plum", "gold", "cool"];

  // Hedge Run: the mouse and the cats. A cat that runs from the mouse,
  // or that goes to its den, has a kind of its own (in the fork of the
  // game, the kinds afraid and home).
  var hedgeRun = {
    mouse: function (ctx, boid, size, c, now) {
      var s = size * 0.95, wag = Math.sin(now * 0.012 + boid.number) * s * 0.25;
      ctx.rotate(-boid.angle);
      ctx.fillStyle = c.shade;
      oval(ctx, s * 0.1, s * 0.12, s * 0.62, s * 0.4); ctx.fill();
      ctx.strokeStyle = c.fur;
      ctx.lineWidth = Math.max(1.2, s * 0.08);
      ctx.beginPath(); ctx.moveTo(-s * 0.5, 0); ctx.quadraticCurveTo(-s * 0.95, wag, -s * 1.35, -wag * 0.4); ctx.stroke();
      ctx.lineWidth = 1.2;
      ctx.strokeStyle = c.edge;
      ctx.fillStyle = c.fur;
      oval(ctx, -s * 0.05, 0, s * 0.55, s * 0.36); ctx.fill(); ctx.stroke();
      oval(ctx, s * 0.42, 0, s * 0.3, s * 0.24); ctx.fill(); ctx.stroke();
      [-1, 1].forEach(function (side) {
        ctx.fillStyle = c.fur;
        circle(ctx, s * 0.28, side * s * 0.25, s * 0.15); ctx.fill(); ctx.stroke();
        ctx.fillStyle = c.wool;
        circle(ctx, s * 0.28, side * s * 0.25, s * 0.08); ctx.fill();
        ctx.fillStyle = c.edge;
        circle(ctx, s * 0.52, side * s * 0.1, s * 0.045); ctx.fill();
      });
      ctx.fillStyle = c.warm;
      circle(ctx, s * 0.73, 0, s * 0.06); ctx.fill();
    },
    cat: function (ctx, boid, size, c, now, view) {
      var s = size * 0.9, kind = boid.kind;
      var afraid = kind.name === "a cat that runs from the mouse" || kind.name === "afraid";
      var home = kind.name === "a cat that goes to its den" || kind.name === "home";
      var fill = c[kind.color] || c.rock;
      var swish = Math.sin(now * (afraid ? 0.03 : 0.008) + boid.number) * 0.6;
      ctx.save();
      if (home) { ctx.globalAlpha = 0.45; }
      ctx.rotate(-boid.angle);
      ctx.fillStyle = c.shade;
      oval(ctx, s * 0.1, s * 0.14, s * 0.7, s * 0.42); ctx.fill();
      // The tail.
      ctx.strokeStyle = fill;
      ctx.lineCap = "round";
      ctx.lineWidth = s * 0.16;
      ctx.beginPath(); ctx.moveTo(-s * 0.5, 0); ctx.quadraticCurveTo(-s * 0.95, s * swish, -s * 1.25, s * swish * 0.4); ctx.stroke();
      ctx.lineCap = "butt";
      // The body, and the fur up on a cat that is afraid.
      ctx.fillStyle = fill;
      ctx.strokeStyle = c.edge;
      ctx.lineWidth = 1.3;
      if (afraid) {
        ctx.beginPath();
        for (var k = 0; k < 18; k++) {
          var a = k * Math.PI / 9, r = k % 2 === 0 ? 1.18 : 0.92;
          ctx.lineTo(Math.cos(a) * s * 0.62 * r, Math.sin(a) * s * 0.38 * r);
        }
        ctx.closePath();
      } else {
        oval(ctx, 0, 0, s * 0.62, s * 0.38);
      }
      ctx.fill(); ctx.stroke();
      // Stripes on the back.
      ctx.strokeStyle = c.edge;
      ctx.lineWidth = Math.max(1, s * 0.06);
      [-0.25, 0, 0.25].forEach(function (x) {
        ctx.beginPath(); ctx.moveTo(x * s, -s * 0.3); ctx.quadraticCurveTo(x * s - s * 0.08, 0, x * s, s * 0.3); ctx.stroke();
      });
      // The head and its ears.
      ctx.fillStyle = fill;
      ctx.lineWidth = 1.3;
      [-1, 1].forEach(function (side) {
        ctx.beginPath();
        ctx.moveTo(s * 0.5, side * s * 0.1); ctx.lineTo(s * 0.62, side * s * 0.42); ctx.lineTo(s * 0.8, side * s * 0.16);
        ctx.closePath(); ctx.fill(); ctx.stroke();
      });
      circle(ctx, s * 0.66, 0, s * 0.27); ctx.fill(); ctx.stroke();
      ctx.fillStyle = afraid ? c.wool : c.gold;
      [-1, 1].forEach(function (side) { circle(ctx, s * 0.8, side * s * 0.1, s * 0.055); ctx.fill(); });
      // A cat that is afraid, or that goes to its den, has a collar in its own color.
      if ((afraid || home) && boid.size >= 1) {
        ctx.fillStyle = c[catColors[boid.size - 1]] || c.ink;
        circle(ctx, s * 0.42, 0, s * 0.13); ctx.fill();
      }
      ctx.restore();
      // A cat that chases the mouse.
      if (boid.size === 1 && !afraid && !home) {
        view.upright(0, 0, function () {
          ctx.font = "700 " + Math.round(s * 0.9) + "px sans-serif";
          ctx.textAlign = "center";
          ctx.textBaseline = "middle";
          ctx.lineWidth = 3;
          ctx.strokeStyle = c.panel;
          ctx.strokeText("!", 0, -s * 1.05);
          ctx.fillStyle = fill;
          ctx.fillText("!", 0, -s * 1.05);
        });
      }
    }
  };

  // The ship, with its nose to the sky. Its size is 0 for a wreck, which
  // the page does not show, and 2 while it is safe: it blinks, in a ring.
  function drawSkiff(ctx, boid, s, c, now) {
    if (boid.size <= 0) { return; }
    var safe = boid.size === 2;
    if (safe && Math.floor(now / 120) % 2 === 1) { ctx.globalAlpha = 0.35; }
    ctx.rotate(-boid.angle);
    var f = 0.8 + 0.2 * Math.sin(now * 0.04);
    ctx.fillStyle = c.gold;
    ctx.beginPath(); ctx.moveTo(-s * 0.45, s * 0.22); ctx.lineTo(-s * (0.9 + 0.25 * f), 0); ctx.lineTo(-s * 0.45, -s * 0.22); ctx.fill();
    ctx.beginPath();
    ctx.moveTo(s, 0); ctx.lineTo(s * 0.1, s * 0.3); ctx.lineTo(-s * 0.45, s); ctx.lineTo(-s * 0.62, s * 0.92);
    ctx.lineTo(-s * 0.5, 0); ctx.lineTo(-s * 0.62, -s * 0.92); ctx.lineTo(-s * 0.45, -s); ctx.lineTo(s * 0.1, -s * 0.3);
    ctx.closePath();
    ctx.fillStyle = c.warm; ctx.fill();
    ctx.lineWidth = Math.max(1, s * 0.06); ctx.strokeStyle = c.edge; ctx.stroke();
    ctx.fillStyle = c.wool;
    ctx.beginPath(); ctx.ellipse(s * 0.25, 0, s * 0.28, s * 0.11, 0, 0, 2 * Math.PI); ctx.fill();
    ctx.globalAlpha = 1;
    if (safe) {
      ctx.strokeStyle = c.wool; ctx.lineWidth = Math.max(1.5, s * 0.07); ctx.setLineDash([s * 0.3, s * 0.3]);
      ctx.beginPath(); ctx.arc(0, 0, s * 1.5, 0, 2 * Math.PI); ctx.stroke(); ctx.setLineDash([]);
    }
  }

  // A swift: long curved wings and a forked tail. Its size is its mode:
  // 0 in the formation (the wings beat), 1 in a dive (the wings are
  // swept back), 2 in a scatter (the wings beat fast). A leader is gold,
  // with a crest and a glow.
  function drawSwift(ctx, boid, s, c, now) {
    var leader = boid.kind.name === "leaders";
    var p = (boid.number % 97) / 97 * 2 * Math.PI;
    var beat = boid.size === 1 ? 0.3 : (boid.size === 2 ? 0.6 + 0.4 * Math.sin(now * 0.05 + p) : 0.72 + 0.28 * Math.sin(now * 0.014 + p));
    var sweep = boid.size === 1 ? 0.8 : 0.35;
    if (leader) {
      var g = ctx.createRadialGradient(0, 0, 0, 0, 0, s * 1.8);
      g.addColorStop(0, "rgba(240, 192, 74, 0.35)"); g.addColorStop(1, "rgba(240, 192, 74, 0)");
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(0, 0, s * 1.8, 0, 2 * Math.PI); ctx.fill();
    }
    ctx.rotate(-boid.angle);
    ctx.fillStyle = leader ? c.gold : c.wool;
    ctx.strokeStyle = c.edge; ctx.lineWidth = Math.max(1, s * 0.05);
    [-1, 1].forEach(function (side) {
      var tipX = -s * (0.35 + sweep), tipY = side * s * (0.35 + 0.95 * beat);
      ctx.beginPath();
      ctx.moveTo(s * 0.25, side * s * 0.08);
      ctx.quadraticCurveTo(s * 0.1, tipY * 0.95, tipX, tipY);
      ctx.quadraticCurveTo(-s * 0.12, side * s * 0.35 * beat, -s * 0.3, side * s * 0.06);
      ctx.closePath(); ctx.fill(); ctx.stroke();
    });
    ctx.beginPath(); ctx.ellipse(0, 0, s * 0.5, s * 0.15, 0, 0, 2 * Math.PI); ctx.fill(); ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(-s * 0.4, 0); ctx.lineTo(-s * 0.95, s * 0.22); ctx.lineTo(-s * 0.7, 0); ctx.lineTo(-s * 0.95, -s * 0.22);
    ctx.closePath(); ctx.fill();
    if (leader) {
      ctx.fillStyle = c.warm;
      ctx.beginPath(); ctx.moveTo(s * 0.42, 0); ctx.lineTo(s * 0.12, s * 0.2); ctx.lineTo(s * 0.2, 0); ctx.lineTo(s * 0.12, -s * 0.2); ctx.closePath(); ctx.fill();
    }
  }

  // A quill: a sharp feather, with its point to its way.
  function drawQuill(ctx, boid, s, c) {
    ctx.rotate(-boid.angle);
    ctx.fillStyle = c.plum; ctx.globalAlpha = 0.8;
    ctx.beginPath();
    ctx.moveTo(s * 0.7, 0); ctx.quadraticCurveTo(-s * 0.2, s * 0.45, -s * 1.1, s * 0.14);
    ctx.lineTo(-s * 1.1, -s * 0.14); ctx.quadraticCurveTo(-s * 0.2, -s * 0.45, s * 0.7, 0);
    ctx.fill();
    ctx.globalAlpha = 1; ctx.strokeStyle = c.wool; ctx.lineWidth = Math.max(1, s * 0.08);
    ctx.beginPath(); ctx.moveTo(s, 0); ctx.lineTo(-s * 1.3, 0); ctx.stroke();
  }

  Boids.shapes = {
    mouse: hedgeRun.mouse, cat: hedgeRun.cat,
    skiff: drawSkiff, swift: drawSwift, quill: drawQuill
  };

  // The shapes of the other games. Each game has a line below: put the
  // block of the game just after its line, and add its shapes with
  // Object.assign(Boids.shapes, {...}). A block of its own for each game
  // keeps the changes of two games apart.

  // Rock Patrol
  // The ship, and a piece of a ship that blew up. The size of the ship is
  // its shield (3 parts, or 0 for a wreck, which is not shown), with 4
  // more while the ship is safe, and 8 more while its engine pushes.
  // boid.hit is the time of the last hit, if the page gives it.
  (function () {
    // The hull of the ship, with its nose at +x.
    function hull(ctx, s) {
      ctx.beginPath();
      ctx.moveTo(s, 0); ctx.lineTo(-s * 0.8, s * 0.6); ctx.lineTo(-s * 0.4, 0); ctx.lineTo(-s * 0.8, -s * 0.6);
      ctx.closePath();
    }

    function crack(ctx, s, points, color) {
      ctx.strokeStyle = color; ctx.lineWidth = Math.max(1.5, s * 0.09); ctx.lineJoin = "round";
      ctx.beginPath();
      points.forEach(function (p, i) { ctx[i ? "lineTo" : "moveTo"](p[0] * s, p[1] * s); });
      ctx.stroke();
    }

    // The ship. An arc around it shows each part of the shield. Each lost
    // part shows more damage: first a darker hull, a burn and a crack;
    // then a dark wing, a second crack and a fire. While the ship is safe,
    // it blinks, and after a hit it flashes first. A flame shows while
    // the engine pushes.
    function ship(ctx, boid, s, c, now) {
      var shield = boid.size & 3, safe = (boid.size & 4) !== 0, thrust = (boid.size & 8) !== 0;
      if (shield <= 0) { return; }
      var lost = 3 - shield, dark = "rgba(26, 12, 6, 0.85)";
      var since = now - (typeof boid.hit === "number" ? boid.hit : -1e9);
      if (safe && since > 300 && Math.floor(now / 125) % 2 === 1) { ctx.globalAlpha = 0.3; }
      ctx.strokeStyle = "rgba(190, 228, 255, 0.6)"; ctx.lineWidth = Math.max(1.5, s * 0.12);
      for (var k = 0; k < shield; k++) {
        ctx.beginPath(); ctx.arc(0, 0, s * 1.6, k * 2 * Math.PI / 3 + 0.3, (k + 1) * 2 * Math.PI / 3 - 0.3); ctx.stroke();
      }
      ctx.rotate(-boid.angle);
      var f = 0.75 + 0.25 * Math.sin(now * 0.037) + 0.15 * Math.sin(now * 0.113);
      if (thrust) {
        ctx.fillStyle = c.gold;
        ctx.beginPath(); ctx.moveTo(-s * 0.45, s * 0.25); ctx.lineTo(-s * (1.1 + 0.3 * f), 0); ctx.lineTo(-s * 0.45, -s * 0.25); ctx.fill();
      }
      if (lost >= 2) {
        // A fire from the dark wing, which trails behind the ship.
        ctx.fillStyle = "#ff7a22";
        ctx.beginPath(); ctx.ellipse(-s * (0.75 + 0.2 * f), s * 0.36, s * (0.45 + 0.15 * f), s * 0.15 * f, 0, 0, 2 * Math.PI); ctx.fill();
        ctx.fillStyle = "#ffe08a";
        ctx.beginPath(); ctx.ellipse(-s * 0.62, s * 0.34, s * 0.22 * f, s * 0.08 * f, 0, 0, 2 * Math.PI); ctx.fill();
      }
      hull(ctx, s);
      ctx.fillStyle = c.warm; ctx.fill();
      if (lost >= 1) {
        ctx.fillStyle = "rgba(26, 12, 6, " + 0.18 * lost + ")"; ctx.fill();
        ctx.fillStyle = "rgba(26, 12, 6, 0.5)";
        ctx.beginPath(); ctx.ellipse(-s * 0.4, -s * 0.3, s * 0.26, s * 0.15, -0.6, 0, 2 * Math.PI); ctx.fill();
        crack(ctx, s, [[0.3, -0.04], [0.05, -0.18], [-0.12, -0.14], [-0.5, -0.42]], dark);
      }
      if (lost >= 2) {
        ctx.save(); hull(ctx, s); ctx.clip();
        ctx.fillStyle = dark;
        ctx.beginPath(); ctx.moveTo(0.1 * s, 0.05 * s); ctx.lineTo(-s, s * 0.8); ctx.lineTo(-s, 0); ctx.closePath(); ctx.fill();
        ctx.restore();
        crack(ctx, s, [[0.6, 0.02], [0.35, 0.14], [0.15, 0.08], [-0.05, 0.3]], dark);
      }
      // The flash of a hit.
      if (since >= 0 && since < 240) { hull(ctx, s); ctx.fillStyle = "rgba(255, 255, 255, " + (1 - since / 240) + ")"; ctx.fill(); }
    }

    // A piece of the ship: a shard of the hull that turns. It is hot at
    // first, and it fades at the end of its life (its size: the tenths of
    // its life that are left).
    function piece(ctx, boid, s, c, now) {
      var left = Math.max(0, Math.min(1, boid.size / 10)), n = boid.number;
      var r = s * (0.7 + (n % 5) * 0.15);
      ctx.globalAlpha = Math.min(1, left * 3);
      if (left > 0.5) {
        var g = ctx.createRadialGradient(0, 0, 0, 0, 0, r * 2.2);
        g.addColorStop(0, "rgba(255, 170, 70, " + (left - 0.5) * 1.6 + ")"); g.addColorStop(1, "rgba(255, 120, 40, 0)");
        ctx.fillStyle = g; ctx.beginPath(); ctx.arc(0, 0, r * 2.2, 0, 2 * Math.PI); ctx.fill();
      }
      ctx.rotate(n % 7 + now * 0.003 * (n % 2 ? 1 : -1) * (1 + n % 3));
      ctx.beginPath();
      ctx.moveTo(r, 0); ctx.lineTo(-r * 0.6, r * (0.45 + (n % 3) * 0.15)); ctx.lineTo(-r * (0.3 + (n % 4) * 0.15), -r * 0.6);
      ctx.closePath();
      ctx.fillStyle = c.warm; ctx.fill();
      ctx.lineWidth = Math.max(1.2, r * 0.16); ctx.strokeStyle = left > 0.5 ? "#ffd36b" : "rgba(26, 12, 6, 0.8)"; ctx.stroke();
    }

    Object.assign(Boids.shapes, {ship: ship, piece: piece});
  })();

  // Caterpillar Drop
  Object.assign(Boids.shapes, {
    // The gardener, from above: a straw hat, the shoulders and a watering
    // can that points the way of the drops. The size of the boid is 1 while
    // the gardener is safe after a bite: it blinks.
    gardener: function (ctx, boid, s, c, now) {
      if (boid.size > 0 && Math.floor(now / 150) % 2 === 1) { ctx.globalAlpha = 0.35; }
      ctx.rotate(-boid.angle);
      ctx.fillStyle = c.shade;
      ctx.beginPath(); ctx.ellipse(s * 0.15, s * 0.2, s * 0.8, s * 1.0, 0, 0, 2 * Math.PI); ctx.fill();
      // The can and its spout.
      ctx.fillStyle = c.rock; ctx.strokeStyle = c.edge; ctx.lineWidth = 1.2;
      ctx.beginPath(); ctx.rect(s * 0.2, s * 0.3, s * 0.55, s * 0.45); ctx.fill(); ctx.stroke();
      ctx.lineWidth = Math.max(1.5, s * 0.12); ctx.strokeStyle = c.rock;
      ctx.beginPath(); ctx.moveTo(s * 0.7, s * 0.45); ctx.lineTo(s * 1.25, s * 0.2); ctx.stroke();
      // The shoulders and the arms.
      ctx.fillStyle = c.warm; ctx.strokeStyle = c.edge; ctx.lineWidth = 1.2;
      ctx.beginPath(); ctx.ellipse(-s * 0.1, 0, s * 0.42, s * 0.82, 0, 0, 2 * Math.PI); ctx.fill(); ctx.stroke();
      // The straw hat.
      ctx.fillStyle = c.gold;
      ctx.beginPath(); ctx.arc(-s * 0.05, 0, s * 0.62, 0, 2 * Math.PI); ctx.fill(); ctx.stroke();
      ctx.fillStyle = c.fur; ctx.globalAlpha *= 0.5;
      ctx.beginPath(); ctx.arc(-s * 0.05, 0, s * 0.36, 0, 2 * Math.PI); ctx.fill();
    },

    // A segment of a caterpillar, from above: a round body with short legs
    // that move. A head has eyes and two feelers.
    caterpillar: function (ctx, boid, s, c, now) {
      var head = boid.kind.name === "heads", r = s * (head ? 1.08 : 0.98);
      var step = Math.sin(now * 0.02 + boid.number) * r * 0.25;
      ctx.rotate(-boid.angle);
      ctx.strokeStyle = c.edge; ctx.lineWidth = Math.max(1.2, r * 0.14);
      ctx.beginPath();
      ctx.moveTo(step, -r * 0.7); ctx.lineTo(step, -r * 1.15);
      ctx.moveTo(-step, r * 0.7); ctx.lineTo(-step, r * 1.15);
      ctx.stroke();
      ctx.fillStyle = c[boid.kind.color]; ctx.lineWidth = 1.2;
      ctx.beginPath(); ctx.arc(0, 0, r, 0, 2 * Math.PI); ctx.fill(); ctx.stroke();
      ctx.fillStyle = "rgba(255,255,255,0.22)";
      ctx.beginPath(); ctx.ellipse(-r * 0.15, -r * 0.3, r * 0.5, r * 0.28, 0, 0, 2 * Math.PI); ctx.fill();
      if (!head) {
        ctx.fillStyle = c.gold;
        ctx.beginPath(); ctx.arc(0, 0, r * 0.22, 0, 2 * Math.PI); ctx.fill();
        return;
      }
      ctx.strokeStyle = c.ink; ctx.lineWidth = Math.max(1, r * 0.1);
      ctx.beginPath();
      ctx.moveTo(r * 0.6, -r * 0.35); ctx.quadraticCurveTo(r * 1.3, -r * 0.5, r * 1.45, -r * 0.95);
      ctx.moveTo(r * 0.6, r * 0.35); ctx.quadraticCurveTo(r * 1.3, r * 0.5, r * 1.45, r * 0.95);
      ctx.stroke();
      [-1, 1].forEach(function (side) {
        ctx.fillStyle = c.wool;
        ctx.beginPath(); ctx.arc(r * 0.45, side * r * 0.38, r * 0.26, 0, 2 * Math.PI); ctx.fill();
        ctx.fillStyle = c.ink;
        ctx.beginPath(); ctx.arc(r * 0.55, side * r * 0.38, r * 0.13, 0, 2 * Math.PI); ctx.fill();
      });
    },

    // A drop of water: round at the front, thin at the back.
    drop: function (ctx, boid, s, c) {
      ctx.rotate(-boid.angle);
      ctx.beginPath();
      ctx.moveTo(-s * 2.2, 0);
      ctx.quadraticCurveTo(-s * 0.2, -s * 1.1, s * 0.6, -s * 0.6);
      ctx.arc(s * 0.2, 0, s * 0.72, -Math.PI / 2.4, Math.PI / 2.4);
      ctx.quadraticCurveTo(-s * 0.2, s * 1.1, -s * 2.2, 0);
      ctx.fillStyle = c.cool; ctx.fill();
      ctx.fillStyle = c.water;
      ctx.beginPath(); ctx.arc(s * 0.35, -s * 0.25, s * 0.22, 0, 2 * Math.PI); ctx.fill();
    }
  });

  // Crab Crossing
  Object.assign(Boids.shapes, {
    // The crab: drawn from above, with its claws to the rocks (+x of the
    // world). Its number shows over it, upright. Your crab has a ring.
    crab: function (ctx, boid, s, c, now, view) {
      var fill = c[boid.kind.color] || c.ink;
      var walk = Math.sin(now * 0.018 + boid.number) * s * 0.18;
      ctx.fillStyle = c.shade;
      ctx.beginPath(); ctx.ellipse(s * 0.12, s * 0.18, s * 0.9, s * 1.15, 0, 0, 2 * Math.PI); ctx.fill();
      // Three legs at each side.
      ctx.strokeStyle = c.edge; ctx.lineWidth = Math.max(1.5, s * 0.13); ctx.lineCap = "round";
      ctx.beginPath();
      [-1, 1].forEach(function (side) {
        for (var k = 0; k < 3; k++) {
          var x = -s * 0.35 + k * s * 0.28, swing = (k % 2 ? walk : -walk);
          ctx.moveTo(x, side * s * 0.55);
          ctx.lineTo(x - s * 0.15 + swing, side * s * 0.95);
          ctx.lineTo(x - s * 0.3 + swing, side * s * 1.15);
        }
      });
      ctx.stroke();
      // The arms and the claws, to the front.
      ctx.lineWidth = Math.max(1.5, s * 0.16);
      ctx.beginPath();
      [-1, 1].forEach(function (side) { ctx.moveTo(s * 0.35, side * s * 0.4); ctx.lineTo(s * 0.8, side * s * 0.6); });
      ctx.stroke();
      ctx.lineCap = "butt";
      [-1, 1].forEach(function (side) {
        var open = 0.35 + 0.15 * Math.sin(now * 0.006 + boid.number + side);
        ctx.beginPath();
        ctx.moveTo(s * 0.8, side * s * 0.6);
        ctx.arc(s * 0.95, side * s * 0.6, s * 0.3, side * open, side * open + side * (2 * Math.PI - 2 * open), side < 0);
        ctx.closePath();
        ctx.fillStyle = fill; ctx.fill();
        ctx.lineWidth = 1.2; ctx.strokeStyle = c.edge; ctx.stroke();
      });
      // The shell, and the eyes on their stalks.
      ctx.beginPath(); ctx.ellipse(0, 0, s * 0.62, s * 0.8, 0, 0, 2 * Math.PI);
      ctx.fillStyle = fill; ctx.fill();
      ctx.lineWidth = 1.4; ctx.strokeStyle = c.edge; ctx.stroke();
      ctx.fillStyle = "rgba(255,255,255,0.22)";
      ctx.beginPath(); ctx.ellipse(-s * 0.1, -s * 0.25, s * 0.25, s * 0.35, 0, 0, 2 * Math.PI); ctx.fill();
      ctx.fillStyle = c.ink;
      [-1, 1].forEach(function (side) {
        ctx.beginPath(); ctx.arc(s * 0.62, side * s * 0.22, s * 0.12, 0, 2 * Math.PI); ctx.fill();
      });
      if (boid.kind.name === "you") {
        ctx.strokeStyle = fill; ctx.lineWidth = 2; ctx.setLineDash([5, 5]);
        ctx.beginPath(); ctx.arc(0, 0, s * 1.7, 0, 2 * Math.PI); ctx.stroke();
        ctx.setLineDash([]);
      }
      view.upright(0, 0, function () {
        ctx.font = "700 " + Math.round(s * 0.95) + "px sans-serif";
        ctx.textAlign = "center"; ctx.textBaseline = "middle";
        ctx.lineWidth = 3; ctx.strokeStyle = c.panel; ctx.strokeText(String(boid.size), 0, -s * 1.75);
        ctx.fillStyle = c.ink; ctx.fillText(String(boid.size), 0, -s * 1.75);
      });
    }
  });

  // Hill Fort
  // The tanks and the shells. A kind with a name that starts with
  // "player" is a tank of a player, a kind with "wreck" in its name is a
  // wreck, and each other kind of a tank is the enemy. A tank of a player
  // turns as a whole; a tank of the enemy turns its turret (boid.angle),
  // and its hull follows its way on the screen. The size of a tank of a
  // player is its armor, and 4 more while it is safe: a ring that blinks.
  // The size of a tank of the enemy is 1 for a leader (a flag), 2 for a
  // leader that took a hit (and smoke), and 0 for another tank.
  var STEEL = "#33364d";
  // The hulls of the tanks of the enemy, by the number of the boid. A
  // hull that is not drawn for half a second goes.
  var hulls = {}, swept = 0;

  function hullOf(boid, now) {
    if (now - swept > 1000) {
      Object.keys(hulls).forEach(function (n) { if (now - hulls[n].seen > 500) { delete hulls[n]; } });
      swept = now;
    }
    var h = hulls[boid.number];
    if (!h) { h = hulls[boid.number] = { x: boid.x, y: boid.y, angle: boid.angle }; }
    h.seen = now;
    var dx = boid.x - h.x, dy = boid.y - h.y;
    if (dx * dx + dy * dy > 4) {
      var want = Math.atan2(-dy, dx), d = want - h.angle;
      d = Math.atan2(Math.sin(d), Math.cos(d));
      h.angle += d * 0.35; h.x = boid.x; h.y = boid.y;
    }
    return h.angle;
  }

  Object.assign(Boids.shapes, {
    tank: function (ctx, boid, size, c, now) {
      var s = size * 0.85, kind = boid.kind, wreck = /wreck/.test(kind.name), enemy = !wreck && !/^player/.test(kind.name);
      var fill = c[kind.color] || c.ink;
      var hull = enemy ? hullOf(boid, now) : boid.angle;
      ctx.save();
      ctx.rotate(-hull);
      ctx.fillStyle = c.shade; ctx.fillRect(-s * 0.85, -s * 0.7, s * 1.9, s * 1.55);
      // The tracks, with marks that move.
      var run = (now * 0.02) % (s * 0.3);
      [-1, 1].forEach(function (side) {
        ctx.fillStyle = wreck ? c.edge : STEEL;
        ctx.fillRect(-s * 0.95, side * s * 0.62 - s * 0.2, s * 1.9, s * 0.4);
        ctx.strokeStyle = c.rock; ctx.lineWidth = 1;
        for (var m = -s * 0.95 + run; m < s * 0.95; m += s * 0.3) {
          ctx.beginPath(); ctx.moveTo(m, side * s * 0.62 - s * 0.18); ctx.lineTo(m, side * s * 0.62 + s * 0.18); ctx.stroke();
        }
      });
      ctx.fillStyle = wreck ? c.rock : fill;
      ctx.fillRect(-s * 0.8, -s * 0.46, s * 1.6, s * 0.92);
      ctx.strokeStyle = c.edge; ctx.lineWidth = 1.5; ctx.strokeRect(-s * 0.8, -s * 0.46, s * 1.6, s * 0.92);
      ctx.fillStyle = "rgba(255,255,255,0.18)"; ctx.fillRect(-s * 0.8, -s * 0.46, s * 1.6, s * 0.16);
      ctx.restore();
      if (wreck) {
        // Smoke from a wreck.
        for (var p = 0; p < 3; p++) {
          var t = ((now / 1200) + p / 3) % 1;
          ctx.fillStyle = "rgba(60, 60, 70, " + (0.45 * (1 - t)) + ")";
          circle(ctx, Math.sin(p * 2 + now * 0.002) * s * 0.3, -t * s * 2.2, s * (0.3 + 0.4 * t)); ctx.fill();
        }
        return;
      }
      ctx.save();
      ctx.rotate(-boid.angle);
      ctx.fillStyle = STEEL; ctx.fillRect(s * 0.15, -s * 0.11, s * 1.15, s * 0.22);
      ctx.fillStyle = fill; circle(ctx, 0, 0, s * 0.42); ctx.fill();
      ctx.strokeStyle = c.edge; ctx.lineWidth = 1.5; ctx.stroke();
      ctx.fillStyle = "rgba(22, 24, 43, 0.25)"; circle(ctx, -s * 0.08, 0, s * 0.2); ctx.fill();
      // The leader of a squad has a flag at the back of its turret.
      if (enemy && boid.size > 0) {
        var flap = Math.sin(now * 0.012 + boid.number) * s * 0.12;
        ctx.strokeStyle = c.ink; ctx.lineWidth = 1.5;
        ctx.beginPath(); ctx.moveTo(-s * 0.3, 0); ctx.lineTo(-s * 0.95, 0); ctx.stroke();
        ctx.fillStyle = c.wool; ctx.beginPath(); ctx.moveTo(-s * 0.95, 0); ctx.lineTo(-s * 1.35, s * 0.32 + flap); ctx.lineTo(-s * 0.75, s * 0.28); ctx.closePath(); ctx.fill();
        ctx.strokeStyle = c.edge; ctx.lineWidth = 1; ctx.stroke();
      }
      ctx.restore();
      // A leader that took a hit, and a tank of a player with one part of
      // its armor, smoke.
      if ((enemy && boid.size === 2) || (!enemy && boid.size % 4 === 1)) {
        for (var q = 0; q < 2; q++) {
          var u = ((now / 900) + q / 2) % 1;
          ctx.fillStyle = "rgba(70, 70, 80, " + (0.4 * (1 - u)) + ")";
          circle(ctx, -s * 0.2, -u * s * 1.8, s * (0.2 + 0.3 * u)); ctx.fill();
        }
      }
      // A new tank of a player is safe for some time: a ring that blinks.
      if (!enemy && boid.size >= 4 && Math.floor(now / 160) % 2 === 0) {
        ctx.strokeStyle = fill; ctx.lineWidth = 2; ctx.setLineDash([5, 5]);
        circle(ctx, 0, 0, s * 1.45); ctx.stroke(); ctx.setLineDash([]);
      }
    },

    // A shell: a hot core, and a short trail behind it.
    shell: function (ctx, boid, size, c) {
      var fill = c[boid.kind.color] || c.ink;
      ctx.rotate(-boid.angle);
      var g = ctx.createLinearGradient(-size * 4, 0, 0, 0);
      g.addColorStop(0, "rgba(255, 255, 255, 0)"); g.addColorStop(1, fill);
      ctx.fillStyle = g; ctx.fillRect(-size * 4, -size * 0.35, size * 4, size * 0.7);
      ctx.fillStyle = fill; circle(ctx, 0, 0, size * 0.6); ctx.fill();
      ctx.fillStyle = "#fff6d0"; circle(ctx, size * 0.1, 0, size * 0.3); ctx.fill();
    }
  });

  // Ark Arena
  // The rover, its sight, the hordes, the goats and the shockwaves. The
  // size of the rover is its hull (the pips on its deck), and 10 more
  // while it is safe after a hit (it blinks). boid.most is the most hits
  // that the hull takes (3 if the page does not give it). The hull turns
  // to the way of the rover on the screen, and the turret to the aim
  // (boid.angle). The size of a splitter is its size, 1 to 3. The size of
  // a shockwave is its radius now, in the units of the size of its kind.
  (function () {
    // The hulls of the rovers, by the number of the boid: the direction of
    // the last move. A hull that is not drawn for half a second goes.
    var bodies = {}, swept = 0;

    function bodyOf(boid, now) {
      if (now - swept > 1000) {
        Object.keys(bodies).forEach(function (n) { if (now - bodies[n].seen > 500) { delete bodies[n]; } });
        swept = now;
      }
      var body = bodies[boid.number];
      if (!body) { body = bodies[boid.number] = {x: boid.x, y: boid.y, angle: 0}; }
      body.seen = now;
      var dx = boid.x - body.x, dy = boid.y - body.y;
      if (dx * dx + dy * dy > 0.25) { body.angle = Math.atan2(dy, dx); }
      body.x = boid.x; body.y = boid.y;
      return body.angle;
    }

    // The pixels of one unit of the world for the size of a kind: a phone
    // in portrait draws the boids larger (the boost of the scene).
    function boost() {
      var scene = window.Boids.scenes && window.Boids.scenes[0];
      return (scene && scene.view().boost) || 1;
    }

    // The rover: a hull on two tracks, in the direction of its move, and a
    // turret with a barrel, in the direction of the aim. The pips on the
    // deck are the hits that the hull can take. It blinks while it is safe.
    function rover(ctx, boid, s, c, now) {
      var angle = bodyOf(boid, now), safe = boid.size >= 10, left = boid.size % 10, most = boid.most || 3;
      if (safe && Math.floor(now / 110) % 2 === 1) { ctx.globalAlpha = 0.35; }
      ctx.save();
      ctx.rotate(angle);
      ctx.fillStyle = c.edge;
      [-1, 1].forEach(function (side) {
        ctx.beginPath(); ctx.roundRect ? ctx.roundRect(-s * 0.95, side * s * 0.62 - s * 0.2, s * 1.9, s * 0.4, s * 0.15) : ctx.rect(-s * 0.95, side * s * 0.62 - s * 0.2, s * 1.9, s * 0.4); ctx.fill();
      });
      ctx.fillStyle = c.cool;
      ctx.beginPath(); ctx.ellipse(0, 0, s * 0.9, s * 0.62, 0, 0, 2 * Math.PI); ctx.fill();
      ctx.lineWidth = Math.max(1, s * 0.08); ctx.strokeStyle = c.panel; ctx.stroke();
      for (var k = 0; k < most; k++) {
        ctx.fillStyle = k < left ? c.panel : c.edge;
        ctx.beginPath(); ctx.arc(-s * 0.55, (k - (most - 1) / 2) * s * 0.32, s * 0.1, 0, 2 * Math.PI); ctx.fill();
      }
      ctx.restore();
      ctx.rotate(-boid.angle);
      ctx.strokeStyle = c.ink; ctx.lineWidth = s * 0.26; ctx.lineCap = "round";
      ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(s * 1.25, 0); ctx.stroke();
      ctx.lineCap = "butt";
      ctx.fillStyle = c.ink;
      ctx.beginPath(); ctx.arc(0, 0, s * 0.34, 0, 2 * Math.PI); ctx.fill();
    }

    // The sight: a ring with four ticks.
    function sight(ctx, boid, s, c) {
      ctx.strokeStyle = c.cool; ctx.globalAlpha = 0.7; ctx.lineWidth = Math.max(1.2, s * 0.12);
      ctx.beginPath(); ctx.arc(0, 0, s * 0.7, 0, 2 * Math.PI); ctx.stroke();
      ctx.beginPath();
      [[1, 0], [-1, 0], [0, 1], [0, -1]].forEach(function (d) { ctx.moveTo(d[0] * s * 0.45, d[1] * s * 0.45); ctx.lineTo(d[0] * s, d[1] * s); });
      ctx.stroke();
    }

    // A grunt: a blob with spikes that move, and two eyes to its way.
    function grunt(ctx, boid, s, c, now) {
      var n = boid.number, spikes = 9;
      ctx.rotate(-boid.angle);
      ctx.beginPath();
      for (var k = 0; k <= 2 * spikes; k++) {
        var a = k * Math.PI / spikes, r = (k % 2 ? 0.72 : 1) * s * (1 + 0.06 * Math.sin(now * 0.012 + n + k));
        ctx.lineTo(Math.cos(a) * r, Math.sin(a) * r);
      }
      ctx.fillStyle = c.warm; ctx.fill();
      ctx.fillStyle = c.panel;
      [-1, 1].forEach(function (side) { ctx.beginPath(); ctx.arc(s * 0.35, side * s * 0.25, s * 0.16, 0, 2 * Math.PI); ctx.fill(); });
    }

    // A runner: a thin body with a streak behind it, and legs that run.
    function runner(ctx, boid, s, c, now) {
      var swing = Math.sin(now * 0.03 + boid.number) * s * 0.45;
      ctx.rotate(-boid.angle);
      ctx.strokeStyle = c.plum; ctx.lineWidth = Math.max(1, s * 0.12); ctx.lineCap = "round";
      ctx.beginPath();
      ctx.moveTo(s * 0.1, 0); ctx.lineTo(s * 0.1 + swing, s * 0.7);
      ctx.moveTo(s * 0.1, 0); ctx.lineTo(s * 0.1 - swing, -s * 0.7);
      ctx.stroke();
      ctx.globalAlpha = 0.35;
      ctx.beginPath(); ctx.moveTo(-s * 0.6, 0); ctx.lineTo(-s * 1.6, 0); ctx.stroke();
      ctx.globalAlpha = 1; ctx.lineCap = "butt";
      ctx.fillStyle = c.plum;
      ctx.beginPath(); ctx.moveTo(s * 1.05, 0); ctx.lineTo(-s * 0.7, s * 0.38); ctx.lineTo(-s * 0.45, 0); ctx.lineTo(-s * 0.7, -s * 0.38); ctx.closePath(); ctx.fill();
    }

    // A splitter: a blob of jelly, larger for a larger size, with one core
    // for each part of its size.
    function splitter(ctx, boid, s, c, now) {
      var size = Math.max(1, boid.size), r = s * (0.6 + 0.5 * size), n = boid.number;
      ctx.beginPath();
      for (var k = 0; k <= 24; k++) {
        var a = k * Math.PI / 12, w = 1 + 0.07 * Math.sin(now * 0.006 + n + a * 3);
        ctx.lineTo(Math.cos(a) * r * w, Math.sin(a) * r * w);
      }
      ctx.fillStyle = c.leaf; ctx.globalAlpha = 0.8; ctx.fill();
      ctx.globalAlpha = 1; ctx.lineWidth = Math.max(1, s * 0.12); ctx.strokeStyle = c.leaf; ctx.stroke();
      ctx.fillStyle = c.panel;
      for (var j = 0; j < size; j++) {
        var b = j * 2 * Math.PI / size + now * 0.001, d = size > 1 ? r * 0.4 : 0;
        ctx.beginPath(); ctx.arc(Math.cos(b) * d, Math.sin(b) * d, s * 0.28, 0, 2 * Math.PI); ctx.fill();
      }
    }

    // A goat: a woolly body, a head with two horns, and legs that trot.
    function goat(ctx, boid, s, c, now) {
      var trot = Math.sin(now * 0.02 + boid.number) * s * 0.2;
      ctx.fillStyle = c.shade;
      ctx.beginPath(); ctx.ellipse(s * 0.1, s * 0.15, s * 0.9, s * 0.6, 0, 0, 2 * Math.PI); ctx.fill();
      ctx.rotate(-boid.angle);
      ctx.strokeStyle = c.fur; ctx.lineWidth = Math.max(1, s * 0.13); ctx.lineCap = "round";
      ctx.beginPath();
      [[0.35, 1], [-0.4, -1]].forEach(function (leg) {
        ctx.moveTo(leg[0] * s, -s * 0.3); ctx.lineTo(leg[0] * s + leg[1] * trot, -s * 0.62);
        ctx.moveTo(leg[0] * s, s * 0.3); ctx.lineTo(leg[0] * s - leg[1] * trot, s * 0.62);
      });
      ctx.stroke();
      ctx.fillStyle = c.wool;
      ctx.beginPath(); ctx.ellipse(-s * 0.05, 0, s * 0.72, s * 0.45, 0, 0, 2 * Math.PI); ctx.fill();
      ctx.lineWidth = Math.max(1, s * 0.07); ctx.strokeStyle = c.fur; ctx.stroke();
      ctx.fillStyle = c.fur;
      ctx.beginPath(); ctx.ellipse(s * 0.78, 0, s * 0.3, s * 0.22, 0, 0, 2 * Math.PI); ctx.fill();
      ctx.strokeStyle = c.ink; ctx.lineWidth = Math.max(1, s * 0.08);
      ctx.beginPath(); ctx.moveTo(s * 0.7, -s * 0.12); ctx.quadraticCurveTo(s * 0.45, -s * 0.3, s * 0.4, -s * 0.12);
      ctx.moveTo(s * 0.7, s * 0.12); ctx.quadraticCurveTo(s * 0.45, s * 0.3, s * 0.4, s * 0.12); ctx.stroke();
      ctx.lineCap = "butt";
    }

    // A shockwave: a ring with the radius of the moment, that fades at its
    // largest. unit is the pixels of one unit of the world.
    function shockwave(ctx, boid, s, c) {
      var unit = s / boost() / boid.kind.size, r = boid.size * boid.kind.size * unit;
      if (r <= 0) { return; }
      var g = ctx.createRadialGradient(0, 0, r * 0.6, 0, 0, r);
      g.addColorStop(0, "rgba(255, 255, 255, 0)"); g.addColorStop(1, "rgba(255, 255, 255, 0.25)");
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(0, 0, r, 0, 2 * Math.PI); ctx.fill();
      ctx.strokeStyle = c.cool; ctx.lineWidth = Math.max(2, unit * 0.9);
      ctx.beginPath(); ctx.arc(0, 0, r, 0, 2 * Math.PI); ctx.stroke();
    }

    Object.assign(Boids.shapes, {rover: rover, rover_sight: sight, grunt: grunt, runner: runner, splitter: splitter, goat: goat, shockwave: shockwave});
  })();

  // Spin Well
  // The lantern, the beetles and the bats. The size of the lantern is 0
  // when its flames are out, 1, 2 while it is safe (it blinks), and 3 in a
  // dive; it looks with its glass to the middle of the well (boid.angle).
  // The kind "leaders" is a beetle with a gold shell. The size of a beetle
  // or a bat is 1 at the rim: a glow shows that it comes to the lantern.
  (function () {
    function lantern(ctx, boid, s, c, now) {
      var out = boid.size === 0, flicker = 0.85 + 0.15 * Math.sin(now * 0.03);
      if (boid.size === 2 && Math.floor(now / 120) % 2 === 1) { ctx.globalAlpha = 0.35; }
      if (!out) {
        var g = ctx.createRadialGradient(0, 0, 0, 0, 0, s * 2.6 * flicker);
        g.addColorStop(0, "rgba(255, 214, 120, 0.6)"); g.addColorStop(1, "rgba(255, 214, 120, 0)");
        ctx.fillStyle = g; ctx.beginPath(); ctx.arc(0, 0, s * 2.6 * flicker, 0, 2 * Math.PI); ctx.fill();
      }
      ctx.rotate(-boid.angle);
      // The cap, the four posts and the glass.
      ctx.fillStyle = out ? c.rock : c.fur; ctx.strokeStyle = c.edge; ctx.lineWidth = Math.max(1, s * 0.07);
      ctx.beginPath(); ctx.rect(-s * 0.75, -s * 0.75, s * 1.5, s * 1.5); ctx.fill(); ctx.stroke();
      ctx.fillStyle = out ? c.shade : "#fff1c2";
      ctx.beginPath(); ctx.arc(0, 0, s * 0.55, 0, 2 * Math.PI); ctx.fill();
      ctx.fillStyle = out ? c.edge : c.gold;
      [[-1, -1], [1, -1], [1, 1], [-1, 1]].forEach(function (q) { ctx.beginPath(); ctx.arc(q[0] * s * 0.62, q[1] * s * 0.62, s * 0.18, 0, 2 * Math.PI); ctx.fill(); });
      // The flame, and the handle at the back.
      if (!out) {
        ctx.fillStyle = c.warm; ctx.beginPath(); ctx.ellipse(s * 0.05, 0, s * 0.3 * flicker, s * 0.18, 0, 0, 2 * Math.PI); ctx.fill();
        ctx.fillStyle = c.gold; ctx.beginPath(); ctx.ellipse(s * 0.1, 0, s * 0.15 * flicker, s * 0.09, 0, 0, 2 * Math.PI); ctx.fill();
      }
      ctx.strokeStyle = out ? c.edge : c.fur; ctx.lineWidth = Math.max(1, s * 0.12);
      ctx.beginPath(); ctx.arc(-s * 0.75, 0, s * 0.45, Math.PI * 0.5, Math.PI * 1.5); ctx.stroke();
      ctx.globalAlpha = 1;
    }

    // A glow under a creature at the rim: it comes to the lantern.
    function danger(ctx, s, c, now) {
      var pulse = 0.6 + 0.4 * Math.sin(now * 0.012);
      ctx.globalAlpha = 0.5 * pulse; ctx.strokeStyle = c.warm; ctx.lineWidth = Math.max(1.5, s * 0.18);
      ctx.beginPath(); ctx.arc(0, 0, s * 1.35, 0, 2 * Math.PI); ctx.stroke();
      ctx.globalAlpha = 1;
    }

    // A beetle, seen from above, with its head to its way: six legs, a
    // shell of two halves and two feelers. A leader has a gold shell with a
    // mark.
    function crawler(ctx, boid, s, c, now) {
      var leader = boid.kind.name === "leaders", p = (boid.number % 89) / 89 * 2 * Math.PI;
      if (boid.size === 1) { danger(ctx, s, c, now); }
      ctx.rotate(-boid.angle);
      var step = Math.sin(now * 0.03 + p) * s * 0.16, shell = leader ? c.gold : c.leaf;
      ctx.strokeStyle = c.wool; ctx.globalAlpha = 0.75; ctx.lineWidth = Math.max(1, s * 0.08);
      ctx.beginPath();
      [-0.35, 0, 0.35].forEach(function (x, n) {
        var swing = (n % 2 === 0 ? 1 : -1) * step;
        ctx.moveTo(x * s, -s * 0.3); ctx.lineTo(x * s + swing, -s * 0.78);
        ctx.moveTo(x * s, s * 0.3); ctx.lineTo(x * s - swing, s * 0.78);
      });
      ctx.moveTo(s * 0.7, -s * 0.1); ctx.lineTo(s * 1.05, -s * 0.38);
      ctx.moveTo(s * 0.7, s * 0.1); ctx.lineTo(s * 1.05, s * 0.38);
      ctx.stroke(); ctx.globalAlpha = 1;
      ctx.fillStyle = c.ink; ctx.beginPath(); ctx.ellipse(s * 0.62, 0, s * 0.2, s * 0.22, 0, 0, 2 * Math.PI); ctx.fill();
      ctx.fillStyle = shell; ctx.strokeStyle = c.edge; ctx.lineWidth = Math.max(1, s * 0.06);
      ctx.beginPath(); ctx.ellipse(-s * 0.08, 0, s * 0.62, s * 0.46, 0, 0, 2 * Math.PI); ctx.fill(); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(s * 0.45, 0); ctx.lineTo(-s * 0.7, 0); ctx.stroke();
      ctx.fillStyle = "rgba(255, 255, 255, 0.3)";
      ctx.beginPath(); ctx.ellipse(0, -s * 0.22, s * 0.25, s * 0.08, -0.2, 0, 2 * Math.PI); ctx.fill();
      if (leader) {
        ctx.fillStyle = c.warm;
        ctx.beginPath(); ctx.moveTo(s * 0.32, 0); ctx.lineTo(s * 0.05, s * 0.18); ctx.lineTo(-s * 0.2, 0); ctx.lineTo(s * 0.05, -s * 0.18); ctx.closePath(); ctx.fill();
      }
    }

    // A bat, seen from above, with its head to its way: two wings that
    // beat, with a pale edge so that it shows in the dark of the well.
    function bat(ctx, boid, s, c, now) {
      var p = (boid.number % 97) / 97 * 2 * Math.PI, beat = 0.55 + 0.45 * Math.sin(now * 0.035 + p);
      if (boid.size === 1) { danger(ctx, s, c, now); }
      ctx.rotate(-boid.angle);
      ctx.fillStyle = c.plum; ctx.strokeStyle = c.wool; ctx.lineWidth = Math.max(1, s * 0.06);
      [-1, 1].forEach(function (side) {
        var span = side * s * (0.45 + 0.85 * beat);
        ctx.beginPath();
        ctx.moveTo(s * 0.2, side * s * 0.12);
        ctx.quadraticCurveTo(s * 0.5, span * 0.7, s * 0.05, span);
        ctx.quadraticCurveTo(-s * 0.05, span * 0.72, -s * 0.22, span * 0.82);
        ctx.quadraticCurveTo(-s * 0.25, span * 0.5, -s * 0.48, span * 0.5);
        ctx.quadraticCurveTo(-s * 0.35, span * 0.25, -s * 0.3, side * s * 0.1);
        ctx.closePath(); ctx.fill(); ctx.stroke();
      });
      ctx.beginPath(); ctx.ellipse(0, 0, s * 0.42, s * 0.2, 0, 0, 2 * Math.PI); ctx.fill(); ctx.stroke();
      [-1, 1].forEach(function (side) {
        ctx.beginPath(); ctx.moveTo(s * 0.3, side * s * 0.05); ctx.lineTo(s * 0.62, side * s * 0.18); ctx.lineTo(s * 0.38, side * s * 0.16); ctx.closePath(); ctx.fill();
      });
    }

    Object.assign(Boids.shapes, {lantern: lantern, crawler: crawler, bat: bat});
  })();

  // Sky Gallery
  // The balloon drones, seen from above. The size of a drone is its mode:
  // 0 in its flock, 1 when it scatters (a ring), 2 when it goes back to
  // its leader, 3 when it is lost (gray), 4 when it leaves. The size of a
  // leader is 1 while it calls its flock. The size of a decoy is its life,
  // from 10 to 0. The shape gunsight is the sight of the fork of the game.
  (function () {
    // The four rotors of a drone, with blades that turn. The canvas is
    // turned to the way of the drone.
    function rotors(ctx, s, c, now, spin) {
      ctx.lineWidth = Math.max(1, s * 0.08);
      for (var k = 0; k < 4; k++) {
        var a = Math.PI / 4 + k * Math.PI / 2, x = Math.cos(a) * s * 1.05, y = Math.sin(a) * s * 1.05;
        ctx.strokeStyle = c.edge;
        ctx.beginPath(); ctx.moveTo(Math.cos(a) * s * 0.5, Math.sin(a) * s * 0.5); ctx.lineTo(x, y); ctx.stroke();
        ctx.globalAlpha = 0.35; ctx.fillStyle = c.wool;
        ctx.beginPath(); ctx.arc(x, y, s * 0.36, 0, 2 * Math.PI); ctx.fill();
        ctx.globalAlpha = 1;
        var b = now * spin + k;
        ctx.beginPath(); ctx.moveTo(x - Math.cos(b) * s * 0.34, y - Math.sin(b) * s * 0.34); ctx.lineTo(x + Math.cos(b) * s * 0.34, y + Math.sin(b) * s * 0.34); ctx.stroke();
      }
    }

    // A balloon: a round body with a light spot.
    function balloon(ctx, s, fill, c) {
      ctx.fillStyle = fill;
      ctx.beginPath(); ctx.arc(0, 0, s * 0.72, 0, 2 * Math.PI); ctx.fill();
      ctx.strokeStyle = c.edge; ctx.lineWidth = Math.max(1, s * 0.07); ctx.stroke();
      ctx.fillStyle = "rgba(255, 255, 255, 0.35)";
      ctx.beginPath(); ctx.ellipse(-s * 0.24, -s * 0.26, s * 0.24, s * 0.14, -0.6, 0, 2 * Math.PI); ctx.fill();
    }

    function drone(ctx, boid, s, c, now) {
      var lost = boid.size === 3;
      if (lost) { ctx.globalAlpha = 0.75; }
      ctx.save(); ctx.rotate(-boid.angle);
      rotors(ctx, s, c, now, boid.size === 1 ? 0.09 : 0.05);
      ctx.restore();
      balloon(ctx, s, lost ? c.rock : c.cool, c);
      ctx.save(); ctx.rotate(-boid.angle);
      ctx.fillStyle = c.wool; ctx.beginPath(); ctx.arc(s * 0.52, 0, s * 0.11, 0, 2 * Math.PI); ctx.fill();
      ctx.restore();
      ctx.globalAlpha = 1;
      if (boid.size === 1) {
        ctx.strokeStyle = c.warm; ctx.lineWidth = Math.max(1.5, s * 0.08); ctx.setLineDash([s * 0.2, s * 0.2]);
        ctx.beginPath(); ctx.arc(0, 0, s * 1.25, 0, 2 * Math.PI); ctx.stroke(); ctx.setLineDash([]);
      }
    }

    // A leader: larger, gold, with a lamp. While it calls, rings go out
    // from it, and its lamp blinks.
    function leadDrone(ctx, boid, s, c, now) {
      var calling = boid.size === 1;
      if (calling) {
        ctx.strokeStyle = c.gold; ctx.lineWidth = Math.max(1.5, s * 0.08);
        for (var k = 0; k < 2; k++) {
          var t = (now / 900 + k / 2) % 1;
          ctx.globalAlpha = 1 - t;
          ctx.beginPath(); ctx.arc(0, 0, s * (0.8 + 2.4 * t), 0, 2 * Math.PI); ctx.stroke();
        }
        ctx.globalAlpha = 1;
      }
      ctx.save(); ctx.rotate(-boid.angle);
      rotors(ctx, s, c, now, 0.05);
      ctx.restore();
      balloon(ctx, s, c.gold, c);
      var on = !calling || Math.floor(now / 200) % 2 === 0;
      ctx.fillStyle = on ? c.warm : c.edge;
      ctx.beginPath(); ctx.arc(0, 0, s * 0.17, 0, 2 * Math.PI); ctx.fill();
    }

    // A racer of a bonus flock: small and long, with a trail.
    function racer(ctx, boid, s, c, now) {
      ctx.rotate(-boid.angle);
      var trail = ctx.createLinearGradient(-s * 3.2, 0, 0, 0);
      trail.addColorStop(0, "rgba(255, 255, 255, 0)"); trail.addColorStop(1, c.leaf);
      ctx.globalAlpha = 0.5; ctx.fillStyle = trail;
      ctx.beginPath(); ctx.moveTo(0, -s * 0.4); ctx.lineTo(-s * 3.2, 0); ctx.lineTo(0, s * 0.4); ctx.fill();
      ctx.globalAlpha = 1;
      rotors(ctx, s * 0.85, c, now, 0.12);
      ctx.fillStyle = c.leaf;
      ctx.beginPath(); ctx.ellipse(0, 0, s * 0.8, s * 0.45, 0, 0, 2 * Math.PI); ctx.fill();
      ctx.strokeStyle = c.edge; ctx.lineWidth = Math.max(1, s * 0.06); ctx.stroke();
      ctx.fillStyle = c.gold;
      ctx.beginPath();
      for (var k = 0; k < 10; k++) {
        var r = k % 2 ? s * 0.12 : s * 0.3, a = k * Math.PI / 5;
        ctx.lineTo(Math.cos(a) * r, Math.sin(a) * r);
      }
      ctx.closePath(); ctx.fill();
    }

    // A decoy: a balloon with stripes and a ribbon, and no rotors. It
    // fades at the end of its life.
    function decoy(ctx, boid, s, c, now) {
      ctx.globalAlpha = 0.35 + 0.65 * Math.max(0, Math.min(1, boid.size / 10));
      ctx.save(); ctx.rotate(-boid.angle);
      ctx.strokeStyle = c.plum; ctx.lineWidth = Math.max(1, s * 0.07);
      ctx.beginPath(); ctx.moveTo(-s * 0.75, 0);
      for (var k = 1; k <= 8; k++) { ctx.lineTo(-s * (0.75 + k * 0.22), Math.sin(now * 0.012 + k * 0.9) * s * 0.18); }
      ctx.stroke();
      ctx.restore();
      ctx.save();
      ctx.beginPath(); ctx.arc(0, 0, s * 0.75, 0, 2 * Math.PI); ctx.fillStyle = c.plum; ctx.fill(); ctx.clip();
      ctx.fillStyle = c.wool;
      for (var i = -3; i <= 3; i += 2) { ctx.fillRect(i * s * 0.18 - s * 0.07, -s, s * 0.14, 2 * s); }
      ctx.restore();
      ctx.strokeStyle = c.edge; ctx.lineWidth = Math.max(1, s * 0.06);
      ctx.beginPath(); ctx.arc(0, 0, s * 0.75, 0, 2 * Math.PI); ctx.stroke();
      ctx.globalAlpha = 1;
    }

    // The sight of the gun: a ring with the radius of the reach of a shot
    // (the size of the kind), four ticks, and the shots that are left
    // (boid.size) under it. With no shot left, the ring has dashes and
    // the label "Load". A size of 7 or more is the sight out of a round.
    function gunsight(ctx, boid, s, c, now, view) {
      var left = boid.size, empty = left === 0, w = Math.max(1, s * 0.12);
      ctx.strokeStyle = c.warm; ctx.lineWidth = Math.max(2, s * 0.1);
      if (empty) { ctx.setLineDash([s * 0.2, s * 0.17]); }
      ctx.beginPath(); ctx.arc(0, 0, s, 0, 2 * Math.PI); ctx.stroke(); ctx.setLineDash([]);
      ctx.beginPath();
      [[1, 0], [-1, 0], [0, 1], [0, -1]].forEach(function (d) { ctx.moveTo(d[0] * s * 0.45, d[1] * s * 0.45); ctx.lineTo(d[0] * s * 1.5, d[1] * s * 1.5); });
      ctx.stroke();
      ctx.fillStyle = c.warm; ctx.beginPath(); ctx.arc(0, 0, Math.max(2, s * 0.08), 0, 2 * Math.PI); ctx.fill();
      view.upright(0, 0, function () {
        if (empty) {
          ctx.font = "600 " + Math.round(s * 0.8) + "px sans-serif"; ctx.textAlign = "center"; ctx.textBaseline = "middle";
          ctx.lineWidth = 4; ctx.strokeStyle = "rgba(7, 12, 19, 0.75)"; ctx.strokeText("Load", 0, -s * 1.9);
          ctx.fillStyle = c.warm; ctx.fillText("Load", 0, -s * 1.9);
        }
        for (var k = 0; k < left && left < 7; k++) {
          var bx = (k - (left - 1) / 2) * w * 2.2;
          ctx.fillStyle = c.gold; ctx.fillRect(bx - w / 2, s * 1.65, w, w * 2.4);
          ctx.strokeStyle = c.edge; ctx.lineWidth = 1; ctx.strokeRect(bx - w / 2, s * 1.65, w, w * 2.4);
        }
      });
    }

    Object.assign(Boids.shapes, {drone: drone, lead_drone: leadDrone, racer: racer, decoy: decoy, gunsight: gunsight});
  })();

  // Bloom Guard
  // The rain cloud, the showers and the locusts. The page draws the cloud
  // over all the other boids, with a size that is the rain in the cloud
  // (10 for a full cloud). A shower has its radius now as its size
  // (negative for a large shower), and a kind with the color plum is
  // also a large shower. A shower of the kind downpour or flood is at its
  // full size. The color of a locust is the color of its kind, and a
  // locust of the kind scared beats its wings faster.
  (function () {
    // The puffs of the cloud: x, y and radius, as parts of its size.
    var PUFFS = [[-0.62, 0.12, 0.4], [-0.25, -0.22, 0.5], [0.25, -0.18, 0.5], [0.66, 0.08, 0.38], [0.2, 0.25, 0.46], [-0.25, 0.28, 0.42]];

    // A number from 0 to 1 for a seed.
    function seeded(n) { var x = Math.sin(n * 12.9898) * 43758.5453; return x - Math.floor(x); }

    // The pixels of the screen for one unit of the world, with no growth
    // of the animals on a phone.
    function unit(size, boid) {
      var scene = Boids.scenes[0];
      return size / boid.kind.size / ((scene && scene.view().boost) || 1);
    }

    // The cloud: puffs with an outline, a dark bottom, and a gray tint
    // that is darker with more rain in the cloud. It is drawn on a canvas
    // of its own, and that canvas goes on the field with a part of its
    // light: the locusts under the cloud show.
    var puffs = null, puffsKey = "";
    function cloudImage(s, c, rain) {
      var key = Math.round(s) + "|" + c.wool + "|" + c.rock + "|" + c.edge + "|" + Math.round(rain * 10);
      if (key === puffsKey) { return puffs; }
      puffsKey = key;
      puffs = puffs || document.createElement("canvas");
      puffs.width = puffs.height = Math.ceil(s * 2.4);
      var g = puffs.getContext("2d"), o = s * 1.2;
      g.clearRect(0, 0, puffs.width, puffs.height);
      g.strokeStyle = c.edge; g.lineWidth = Math.max(2, s * 0.06);
      PUFFS.forEach(function (q) { g.beginPath(); g.arc(o + q[0] * s, o + q[1] * s, q[2] * s, 0, 2 * Math.PI); g.stroke(); });
      g.fillStyle = c.rock;
      PUFFS.forEach(function (q) { g.beginPath(); g.arc(o + q[0] * s, o + q[1] * s, q[2] * s, 0, 2 * Math.PI); g.fill(); });
      g.fillStyle = c.wool;
      PUFFS.forEach(function (q) { g.beginPath(); g.arc(o + q[0] * s - s * 0.05, o + q[1] * s - s * 0.08, q[2] * s * 0.9, 0, 2 * Math.PI); g.fill(); });
      g.globalCompositeOperation = "source-atop";
      g.fillStyle = c.rock; g.globalAlpha = 0.05 + 0.3 * rain;
      g.fillRect(0, 0, puffs.width, puffs.height);
      return puffs;
    }

    function raincloud(ctx, boid, size, c, now) {
      var u = unit(size, boid), rain = Math.max(0, Math.min(boid.size / 10, 1));
      var image = cloudImage(size * 13 / 12, c, rain), bob = Math.sin(now * 0.002) * u * 0.25;
      ctx.globalAlpha = 0.78;
      ctx.drawImage(image, -image.width / 2, -image.height / 2 + bob);
      ctx.globalAlpha = 1;
      // The point at the middle of the cloud, where the rain falls.
      ctx.fillStyle = c.cool; circle(ctx, 0, 0, Math.max(2, u * 0.35)); ctx.fill();
    }

    // A shower: a disk of rain, with lines of rain that fall in it. Its
    // rim is a line of dashes while it grows, and a full line at its full
    // size.
    function shower(ctx, boid, size, c, now) {
      var u = unit(size, boid), r = Math.abs(boid.size) * u, name = boid.kind.name;
      var full = name === "downpour" || name === "flood", tint = boid.size < 0 || boid.kind.color === "plum" ? c.plum : c.cool;
      if (r < u * 0.3) { return; }
      ctx.fillStyle = tint; ctx.globalAlpha = full ? 0.2 : 0.09;
      circle(ctx, 0, 0, r); ctx.fill();
      ctx.globalAlpha = full ? 0.8 : 0.55; ctx.strokeStyle = tint; ctx.lineWidth = u * (full ? 0.4 : 0.25);
      if (!full) { ctx.setLineDash([u * 1.1, u * 0.8]); }
      circle(ctx, 0, 0, r); ctx.stroke();
      ctx.setLineDash([]);
      ctx.save();
      circle(ctx, 0, 0, r); ctx.clip();
      ctx.strokeStyle = c.cool; ctx.lineWidth = Math.max(1, u * 0.16); ctx.lineCap = "round"; ctx.globalAlpha = full ? 0.75 : 0.5;
      ctx.beginPath();
      var count = Math.round(Math.abs(boid.size) * 3), fall = 2 * r + 3 * u;
      for (var i = 0; i < count; i++) {
        var seed = i * 7.31 + boid.number, x = (seeded(seed) * 2 - 1) * r, y = -r - 1.5 * u + ((now / 520 + seeded(seed + 1.7)) % 1) * fall;
        ctx.moveTo(x, y); ctx.lineTo(x - u * 0.25, y + u * 1.3);
      }
      ctx.stroke();
      ctx.restore();
      ctx.globalAlpha = 1;
    }

    // A locust with its head to its way: long hind legs, a body of three
    // parts, and wings that beat (faster in a flight from the rain).
    function locust(ctx, boid, s, c, now) {
      var name = boid.kind.name, fill = c[boid.kind.color] || c.leaf, p = (boid.number % 97) / 97 * 2 * Math.PI;
      ctx.fillStyle = c.shade; ctx.beginPath(); ctx.ellipse(s * 0.12, s * 0.22, s * 0.75, s * 0.28, -boid.angle, 0, 2 * Math.PI); ctx.fill();
      ctx.rotate(-boid.angle);
      ctx.strokeStyle = c.edge; ctx.lineWidth = Math.max(1, s * 0.07); ctx.lineCap = "round";
      [-1, 1].forEach(function (side) {
        ctx.beginPath(); ctx.moveTo(s * 0.05, side * s * 0.12); ctx.lineTo(-s * 0.22, side * s * 0.4); ctx.lineTo(-s * 0.8, side * s * 0.2); ctx.stroke();
        ctx.beginPath(); ctx.moveTo(s * 0.25, side * s * 0.1); ctx.lineTo(s * 0.42, side * s * 0.28); ctx.stroke();
        ctx.beginPath(); ctx.moveTo(s * 0.6, side * s * 0.05); ctx.lineTo(s * 0.92, side * s * 0.24); ctx.stroke();
      });
      var beat = 0.55 + 0.45 * Math.sin(now * (name === "scared" ? 0.09 : 0.05) + p);
      ctx.fillStyle = c.wool; ctx.globalAlpha = 0.55;
      [-1, 1].forEach(function (side) {
        ctx.beginPath(); ctx.ellipse(-s * 0.15, side * s * 0.32 * beat, s * 0.5, s * 0.16, side * (0.35 + 0.3 * beat), 0, 2 * Math.PI); ctx.fill();
      });
      ctx.globalAlpha = 1;
      ctx.fillStyle = fill;
      ctx.beginPath(); ctx.ellipse(-s * 0.3, 0, s * 0.52, s * 0.16, 0, 0, 2 * Math.PI); ctx.fill(); ctx.stroke();
      ctx.beginPath(); ctx.ellipse(s * 0.2, 0, s * 0.22, s * 0.18, 0, 0, 2 * Math.PI); ctx.fill(); ctx.stroke();
      circle(ctx, s * 0.5, 0, s * 0.14); ctx.fill(); ctx.stroke();
      ctx.fillStyle = c.ink;
      circle(ctx, s * 0.55, -s * 0.08, s * 0.045); ctx.fill();
      circle(ctx, s * 0.55, s * 0.08, s * 0.045); ctx.fill();
    }

    Object.assign(Boids.shapes, {raincloud: raincloud, shower: shower, locust: locust});
  })();

  // Flock Wall
  // The paddle (a bough), the ball (a seed) and the birds of the wall
  // (starlings). The paddle has a half width of 10 and a half thickness
  // of 1, and the ball a radius of 1.2. The size of the paddle is 1 while
  // it holds the ball. The size of the ball is its spin (negative for the
  // kind curl). The size of a bird is its mode: 0 in its place, 1 on its
  // way back, 2 in a scatter, 3 when it flies away. A bird of the kind
  // hurt has one hit, and a bird of the kind away flies away.
  (function () {
    var HALF = 10, THICK = 1, RADIUS = 1.2;
    // The last points of the ball, for its trail.
    var trail = [];

    function clamp(value, low, high) { return Math.max(low, Math.min(high, value)); }

    // The pixels of the screen for one unit of the world, with no growth
    // of the animals on a phone: the paddle and the ball have their true
    // sizes.
    function unit(size, boid) {
      var scene = Boids.scenes[0];
      return size / boid.kind.size / ((scene && scene.view().boost) || 1);
    }

    // The ball: a round gold seed with a light side. With spin, a ring of
    // marks turns around it.
    function seedBody(ctx, x, y, r, c, now, spin) {
      var g = ctx.createRadialGradient(x - r * 0.35, y - r * 0.35, r * 0.1, x, y, r);
      g.addColorStop(0, c.wool); g.addColorStop(0.45, c.gold); g.addColorStop(1, c.fur);
      ctx.fillStyle = g;
      ctx.beginPath(); ctx.arc(x, y, r, 0, 2 * Math.PI); ctx.fill();
      ctx.lineWidth = Math.max(1, r * 0.12); ctx.strokeStyle = c.edge; ctx.stroke();
      if (Math.abs(spin) >= 0.2) {
        var a = -now * 0.008 * spin;
        ctx.strokeStyle = c.warm; ctx.lineWidth = Math.max(1.5, r * 0.22);
        for (var k = 0; k < 3; k++) {
          ctx.beginPath(); ctx.arc(x, y, r * 1.6, a + k * 2.09, a + k * 2.09 + 1.1); ctx.stroke();
        }
      }
    }

    // The paddle: a bough with leaves at its ends, and the ball on it
    // before a launch.
    function bough(ctx, boid, s, c, now) {
      var u = unit(s, boid), half = HALF * u, thick = THICK * u;
      ctx.fillStyle = c.shade;
      ctx.beginPath(); ctx.ellipse(u * 0.4, thick * 1.6, half, thick * 0.7, 0, 0, 2 * Math.PI); ctx.fill();
      [-1, 1].forEach(function (side) {
        ctx.save(); ctx.translate(side * half * 0.92, -thick * 0.3); ctx.scale(side, 1);
        ctx.fillStyle = c.leaf;
        ctx.beginPath(); ctx.moveTo(0, 0); ctx.quadraticCurveTo(u * 1.4, -u * 1.8, u * 2.6, -u * 1.1); ctx.quadraticCurveTo(u * 1.4, -u * 0.1, 0, 0); ctx.fill();
        ctx.beginPath(); ctx.moveTo(0, 0); ctx.quadraticCurveTo(u * 1.2, u * 1.3, u * 2.2, u * 1.2); ctx.quadraticCurveTo(u * 1.1, u * 0.2, 0, 0); ctx.fill();
        ctx.restore();
      });
      ctx.beginPath();
      if (ctx.roundRect) { ctx.roundRect(-half, -thick, 2 * half, 2 * thick, thick); } else { ctx.rect(-half, -thick, 2 * half, 2 * thick); }
      ctx.fillStyle = c.fur; ctx.fill();
      ctx.lineWidth = Math.max(1, u * 0.18); ctx.strokeStyle = c.edge; ctx.stroke();
      ctx.strokeStyle = c.wool; ctx.globalAlpha = 0.35; ctx.lineWidth = Math.max(1, u * 0.2);
      ctx.beginPath(); ctx.moveTo(-half * 0.85, -thick * 0.45); ctx.lineTo(half * 0.85, -thick * 0.45); ctx.stroke();
      ctx.globalAlpha = 1;
      ctx.fillStyle = c.edge;
      [-0.45, 0.2, 0.6].forEach(function (k) { ctx.beginPath(); ctx.ellipse(half * k, thick * 0.2, u * 0.45, u * 0.28, 0, 0, 2 * Math.PI); ctx.fill(); });
      if (boid.size === 1) {
        var r = RADIUS * u, bob = Math.sin(now * 0.006) * u * 0.15;
        seedBody(ctx, 0, -thick - r - bob, r, c, now, 0);
      }
    }

    // The ball, with a trail in the pixels of the world.
    function seed(ctx, boid, s, c, now) {
      var u = unit(s, boid), r = RADIUS * u * 1.1, spin = boid.kind.name === "curl" ? -boid.size : boid.size;
      var last = trail[trail.length - 1];
      if (!last || last.number !== boid.number || Math.abs(last.x - boid.x) + Math.abs(last.y - boid.y) > 300) { trail = []; }
      trail.push({x: boid.x, y: boid.y, number: boid.number, spin: spin});
      if (trail.length > 14) { trail.shift(); }
      ctx.save();
      ctx.translate(-boid.x, -boid.y);
      for (var i = 1; i < trail.length; i++) {
        var k = i / trail.length;
        ctx.globalAlpha = 0.45 * k;
        ctx.strokeStyle = Math.abs(trail[i].spin) >= 0.2 ? c.warm : c.gold;
        ctx.lineWidth = r * 1.4 * k;
        ctx.lineCap = "round";
        ctx.beginPath(); ctx.moveTo(trail[i - 1].x, trail[i - 1].y); ctx.lineTo(trail[i].x, trail[i].y); ctx.stroke();
      }
      ctx.restore();
      ctx.globalAlpha = 1;
      seedBody(ctx, 0, 0, r, c, now, spin);
    }

    // A bird of the wall: a plump starling seen from the side, with its
    // head to its way. The wings beat slowly in its place, and fast in a
    // flight. A bird with one hit has ruffled feathers.
    function starling(ctx, boid, s, c, now) {
      var mode = boid.size, kind = boid.kind.name;
      var p = (boid.number % 97) / 97 * 2 * Math.PI;
      var rate = mode === 0 ? 0.012 : (mode === 1 ? 0.025 : 0.045);
      var beat = Math.sin(now * rate + p);
      var fill = kind === "hurt" ? c.warm : (kind === "away" ? c.rock : c.cool);
      // The head goes to the way of the bird, and the back stays up: a bird
      // that flies to -x is a mirror, not upside down.
      var angle = boid.angle, ahead = Math.cos(angle) >= 0;
      var pitch = ahead ? angle : Math.PI - angle;
      pitch = Math.atan2(Math.sin(pitch), Math.cos(pitch));
      pitch = clamp(pitch, -0.9, 0.9);
      ctx.scale(ahead ? 1 : -1, 1);
      ctx.rotate(-pitch);
      if (kind === "away") { ctx.globalAlpha = 0.75; }
      ctx.lineWidth = Math.max(1, s * 0.05); ctx.strokeStyle = c.edge;
      // The tail.
      ctx.fillStyle = fill;
      ctx.beginPath(); ctx.moveTo(-s * 0.45, -s * 0.05); ctx.lineTo(-s * 1.0, -s * 0.28); ctx.lineTo(-s * 0.92, s * 0.14); ctx.closePath(); ctx.fill(); ctx.stroke();
      // The body and the head.
      ctx.beginPath(); ctx.ellipse(0, 0, s * 0.62, s * 0.44, 0, 0, 2 * Math.PI); ctx.fill(); ctx.stroke();
      ctx.beginPath(); ctx.arc(s * 0.52, -s * 0.2, s * 0.3, 0, 2 * Math.PI); ctx.fill(); ctx.stroke();
      // The breast.
      ctx.fillStyle = c.wool; ctx.globalAlpha = kind === "away" ? 0.5 : 0.85;
      ctx.beginPath(); ctx.ellipse(s * 0.12, s * 0.17, s * 0.4, s * 0.2, 0.15, 0, 2 * Math.PI); ctx.fill();
      ctx.globalAlpha = kind === "away" ? 0.75 : 1;
      // The beak and the eye.
      ctx.fillStyle = c.gold;
      ctx.beginPath(); ctx.moveTo(s * 0.78, -s * 0.27); ctx.lineTo(s * 1.08, -s * 0.18); ctx.lineTo(s * 0.78, -s * 0.1); ctx.closePath(); ctx.fill();
      ctx.fillStyle = c.wool; ctx.beginPath(); ctx.arc(s * 0.6, -s * 0.27, s * 0.08, 0, 2 * Math.PI); ctx.fill();
      ctx.fillStyle = c.ink; ctx.beginPath(); ctx.arc(s * 0.62, -s * 0.27, s * 0.045, 0, 2 * Math.PI); ctx.fill();
      // The wing beats: up and down from the back.
      var reach = mode === 0 ? 0.35 : 0.75;
      var tipY = -s * 0.15 - beat * s * reach;
      ctx.fillStyle = fill; ctx.globalAlpha = kind === "away" ? 0.75 : 1;
      ctx.beginPath();
      ctx.moveTo(s * 0.25, -s * 0.18);
      ctx.quadraticCurveTo(-s * 0.05, tipY - s * 0.15, -s * 0.62, tipY);
      ctx.quadraticCurveTo(-s * 0.3, -s * 0.02, s * 0.1, s * 0.02);
      ctx.closePath(); ctx.fill(); ctx.stroke();
      ctx.fillStyle = c.edge; ctx.globalAlpha = 0.35;
      ctx.beginPath(); ctx.moveTo(s * 0.15, -s * 0.1); ctx.quadraticCurveTo(-s * 0.1, tipY * 0.6, -s * 0.5, tipY * 0.9); ctx.lineTo(-s * 0.2, -s * 0.02); ctx.closePath(); ctx.fill();
      ctx.globalAlpha = 1;
      if (kind === "hurt") {
        // Ruffled feathers.
        ctx.strokeStyle = c.wool; ctx.lineWidth = Math.max(1, s * 0.07); ctx.lineCap = "round";
        [[-0.1, -0.42, -0.2, -0.68], [0.12, -0.44, 0.1, -0.7], [-0.3, -0.34, -0.48, -0.55]].forEach(function (f) {
          ctx.beginPath(); ctx.moveTo(s * f[0], s * f[1]); ctx.lineTo(s * f[2], s * f[3]); ctx.stroke();
        });
      }
    }

    Object.assign(Boids.shapes, {bough: bough, seed: seed, starling: starling});
  })();

  // Swarm Table
  // The ball, the flippers, the plunger and the wasps. The ball has a
  // radius of 1.6, and its size is 0 when it is gone (it is not shown). A
  // flipper is 13 long, with a radius of 1.3, and boid.angle is its angle
  // from its pivot. The plunger goes from the left side of the field to
  // its knob, and its size is the pull, in tenths. The size of a wasp is
  // its mode: 0 at home, 1 in a scatter (the wings beat fast), 2 when it
  // builds the nest.
  (function () {
    var RADIUS = 1.6, LENGTH = 13, R = 1.3;

    // The pixels of the screen for one unit of the world, with no growth
    // on a phone: the ball, the flippers and the plunger have their true
    // sizes.
    function unit(size, boid) {
      var scene = Boids.scenes[0];
      return size / boid.kind.size / ((scene && scene.view().boost) || 1);
    }

    // The ball: a ball of steel with a light side.
    function ball(ctx, boid, s, c) {
      if (boid.size <= 0) { return; }
      var r = RADIUS * unit(s, boid);
      ctx.fillStyle = c.shade; circle(ctx, r * 0.25, r * 0.35, r); ctx.fill();
      var g = ctx.createRadialGradient(-r * 0.35, -r * 0.35, r * 0.1, 0, 0, r);
      g.addColorStop(0, c.wool); g.addColorStop(1, c.rock);
      ctx.fillStyle = g; circle(ctx, 0, 0, r); ctx.fill();
      ctx.strokeStyle = c.edge; ctx.lineWidth = Math.max(1, r * 0.1); ctx.stroke();
    }

    // A flipper: from its pivot to its tip, thinner at the tip.
    function flipper(ctx, boid, s, c) {
      var u = unit(s, boid), length = LENGTH * u, base = (R + 0.3) * u, tip = (R - 0.3) * u;
      ctx.rotate(-boid.angle);
      ctx.beginPath();
      ctx.arc(0, 0, base, Math.PI / 2, 3 * Math.PI / 2);
      ctx.lineTo(length, -tip);
      ctx.arc(length, 0, tip, -Math.PI / 2, Math.PI / 2);
      ctx.closePath();
      ctx.fillStyle = c.warm; ctx.fill();
      ctx.strokeStyle = c.wool; ctx.lineWidth = Math.max(1, u * 0.25); ctx.stroke();
      ctx.fillStyle = c.wool; circle(ctx, 0, 0, base * 0.4); ctx.fill();
    }

    // The plunger: a knob under the ball, and its spring down to the edge
    // of the field (boid.x is the distance to it).
    function plunger(ctx, boid, s, c) {
      var u = unit(s, boid), down = boid.x, half = 2.6 * u;
      ctx.strokeStyle = c.rock; ctx.lineWidth = Math.max(1, u * 0.35);
      ctx.beginPath(); ctx.moveTo(-u, 0);
      for (var k = 1; k <= 8; k++) { ctx.lineTo(-u - (down - u) * k / 8, (k % 2 ? 1 : -1) * half * 0.7); }
      ctx.stroke();
      ctx.fillStyle = boid.size > 0 ? c.warm : c.wool;
      ctx.fillRect(-u, -half, u, 2 * half);
    }

    // A wasp: a striped body, a thin waist and two wings.
    function wasp(ctx, boid, s, c, now) {
      var p = (boid.number % 97) / 97 * 2 * Math.PI;
      var beat = Math.sin(now * (boid.size === 1 ? 0.09 : 0.045) + p);
      ctx.rotate(-boid.angle);
      ctx.fillStyle = c.wool; ctx.globalAlpha = 0.55;
      [-1, 1].forEach(function (side) {
        ctx.beginPath(); ctx.ellipse(0, side * s * (0.42 + 0.12 * beat), s * 0.6, s * 0.2, side * (0.45 + 0.3 * beat), 0, 2 * Math.PI); ctx.fill();
      });
      ctx.globalAlpha = 1;
      if (boid.size === 1) { ctx.fillStyle = c.warm; ctx.globalAlpha = 0.35; circle(ctx, 0, 0, s * 1.3); ctx.fill(); ctx.globalAlpha = 1; }
      ctx.fillStyle = c.gold;
      ctx.beginPath(); ctx.ellipse(-s * 0.55, 0, s * 0.55, s * 0.3, 0, 0, 2 * Math.PI); ctx.fill();
      ctx.strokeStyle = c.night; ctx.lineWidth = Math.max(1, s * 0.13);
      [-0.35, -0.65, -0.92].forEach(function (k) { ctx.beginPath(); ctx.moveTo(s * k, -s * 0.27); ctx.lineTo(s * k, s * 0.27); ctx.stroke(); });
      ctx.fillStyle = c.gold; ctx.beginPath(); ctx.ellipse(s * 0.15, 0, s * 0.24, s * 0.19, 0, 0, 2 * Math.PI); ctx.fill();
      ctx.fillStyle = c.night; circle(ctx, s * 0.48, 0, s * 0.16); ctx.fill();
    }

    Object.assign(Boids.shapes, {ball: ball, flipper: flipper, plunger: plunger, wasp: wasp});
  })();
})();
