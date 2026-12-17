const NeonArt = (() => {
  "use strict";

  const SCALE = 2;
  const CYAN = [51, 235, 255];
  const MAGENTA = [255, 33, 143];
  const AMBER = [255, 204, 77];
  const VIOLET = [115, 77, 255];
  const TAU = Math.PI * 2;

  const rgba = (color, alpha = 1) => `rgba(${color.map(Math.round).join(",")},${alpha})`;
  const lighter = (color, amount) => color.map(channel => channel + (255 - channel) * amount);

  function makeCanvas(width, height, draw) {
    const canvas = document.createElement("canvas");
    canvas.width = Math.ceil(width * SCALE);
    canvas.height = Math.ceil(height * SCALE);
    const ctx = canvas.getContext("2d");
    ctx.scale(SCALE, SCALE);
    draw(ctx);
    return canvas;
  }

  // A square sprite with the origin at its center.
  function makeSprite(radius, draw) {
    const image = makeCanvas(radius * 2, radius * 2, ctx => {
      ctx.translate(radius, radius);
      draw(ctx);
    });
    return { image, radius };
  }

  // Canvas shadows ignore the current transform, so scale them to match the drawing.
  function setShadow(ctx, color, blur, x = 0, y = 0) {
    ctx.shadowColor = color;
    ctx.shadowBlur = blur * SCALE;
    ctx.shadowOffsetX = x * SCALE;
    ctx.shadowOffsetY = y * SCALE;
  }

  function radial(ctx, x, y, radius, stops) {
    const gradient = ctx.createRadialGradient(x, y, 0, x, y, radius);
    stops.forEach(([position, color]) => gradient.addColorStop(position, color));
    ctx.fillStyle = gradient;
    ctx.beginPath();
    ctx.arc(x, y, radius, 0, TAU);
    ctx.fill();
  }

  function hexagon(ctx, x, y, radius) {
    ctx.beginPath();
    for (let corner = 0; corner < 6; corner += 1) {
      const angle = corner * Math.PI / 3;
      ctx.lineTo(x + Math.cos(angle) * radius, y + Math.sin(angle) * radius);
    }
    ctx.closePath();
  }

  // MARK: Arena

  const { width: WIDTH, height: HEIGHT } = NeonLevel.SIZE;
  const FRAME = { x: 23, y: 23, width: 978, height: 722 };
  const THICKNESS = 22;

  function framePath(ctx) {
    ctx.beginPath();
    ctx.roundRect(FRAME.x, FRAME.y, FRAME.width, FRAME.height, 12);
    ctx.roundRect(
      FRAME.x + THICKNESS, FRAME.y + THICKNESS, FRAME.width - THICKNESS * 2, FRAME.height - THICKNESS * 2, 5
    );
  }

  function panelPath(ctx, wall) {
    ctx.beginPath();
    ctx.roundRect(wall.x, wall.y, wall.width, wall.height, 7);
  }

  // The hex deck and baked light spill form the floor texture beneath the 3D rails.
  const floor = level => makeCanvas(WIDTH, HEIGHT, ctx => drawFloor(ctx, level));

  function drawFloor(ctx, level) {
    ctx.fillStyle = "#03040d";
    ctx.fillRect(0, 0, WIDTH, HEIGHT);
    radial(ctx, WIDTH / 2, HEIGHT / 2, 620, [[0, "rgb(22,20,61)"], [1, "rgb(3,4,13)"]]);
    // Color zones guide the eye from the spawn to the exit.
    radial(ctx, level.spawn.x, level.spawn.y, 330, [[0, rgba(VIOLET, 0.22)], [1, rgba(VIOLET, 0)]]);
    radial(ctx, level.exit.x, level.exit.y, 360, [[0, rgba(CYAN, 0.2)], [1, rgba(CYAN, 0)]]);

    ctx.save();
    ctx.beginPath();
    ctx.roundRect(33, 33, WIDTH - 66, HEIGHT - 66, 8);
    ctx.clip();
    drawHexPlating(ctx);
    drawCircuits(ctx, [level.spawn, ...level.uplinks, level.exit]);

    ctx.restore();
    const shadowed = [[CYAN, 0.46, 42, 0, 0], [[0, 0, 0], 1, 13, 6, 10]];
    ctx.fillStyle = "#000";
    const castShadows = fill => shadowed.forEach(([color, alpha, blur, x, y]) => {
      ctx.save();
      setShadow(ctx, rgba(color, alpha), blur, x, y);
      fill();
      ctx.restore();
    });
    level.walls.forEach(wall => castShadows(() => { panelPath(ctx, wall); ctx.fill(); }));
    castShadows(() => { framePath(ctx); ctx.fill("evenodd"); });
  }

  function drawHexPlating(ctx) {
    const radius = 30;
    const stepX = radius * 1.5;
    const stepY = radius * Math.sqrt(3);
    ctx.lineWidth = 1;
    ctx.strokeStyle = "rgba(102,166,255,0.11)";
    for (let column = 0; column <= WIDTH / stepX + 1; column += 1) {
      for (let row = 0; row <= HEIGHT / stepY + 1; row += 1) {
        // Cheap fixed hash, so the plating looks varied but never changes.
        const hash = (column * 73 + row * 151 + column * row * 37) % 29;
        ctx.fillStyle = hash === 0 ? rgba(CYAN, 0.045)
          : hash === 1 ? rgba(VIOLET, 0.08)
          : `rgba(255,255,255,${(hash % 5) * 0.006})`;
        hexagon(ctx, column * stepX, row * stepY + (column % 2 ? stepY / 2 : 0), radius - 1.5);
        ctx.fill();
        ctx.stroke();
      }
    }
  }

  // Decorative traces linking the spawn, uplinks, and exit in order.
  function drawCircuits(ctx, route) {
    for (let index = 0; index < route.length - 1; index += 1) {
      const start = route[index];
      const end = route[index + 1];
      // Run straight along the longer axis, then finish on a diagonal.
      const dx = end.x - start.x;
      const dy = end.y - start.y;
      const diagonal = Math.min(Math.abs(dx), Math.abs(dy));
      const bend = Math.abs(dx) > Math.abs(dy)
        ? { x: end.x - Math.sign(dx) * diagonal, y: start.y }
        : { x: start.x, y: end.y - Math.sign(dy) * diagonal };
      const color = index % 2 ? CYAN : VIOLET;
      for (let lane = 0; lane < 3; lane += 1) {
        ctx.save();
        ctx.translate(lane * 7, lane * 7);
        ctx.strokeStyle = rgba(color, 0.15 - lane * 0.04);
        ctx.lineWidth = 1.5;
        ctx.beginPath();
        [start, bend, end].forEach(point => ctx.lineTo(point.x, point.y));
        ctx.stroke();
        ctx.fillStyle = rgba(color, 0.5);
        [start, end].forEach(point => {
          ctx.beginPath();
          ctx.arc(point.x, point.y, 3, 0, TAU);
          ctx.fill();
        });
        ctx.restore();
      }
    }
  }

  const glow = color => makeSprite(64, ctx => {
    radial(ctx, 0, 0, 64, [
      [0, rgba(color, 1)], [0.25, rgba(color, 0.5)], [0.6, rgba(color, 0.12)], [1, rgba(color, 0)]
    ]);
  });

  const shockwave = color => makeSprite(64, ctx => {
    radial(ctx, 0, 0, 64, [
      [0, rgba(color, 0)], [0.7, rgba(color, 0.05)], [0.9, rgba(color, 0.9)], [1, rgba(color, 0)]
    ]);
  });

  const vortex = (radius, color, arms) => makeSprite(radius, ctx => {
    // Tapered ribbons around a dark center, with a bright leading edge.
    radial(ctx, 0, 0, radius, [
      [0, "#030218"], [0.3, "#0c0325"], [0.58, rgba(color, 0.52)], [1, "#0a0321"]
    ]);
    ctx.scale(radius, radius);
    for (let arm = 0; arm < arms; arm++) {
      ctx.rotate(TAU / arms);
      ctx.beginPath();
      ctx.moveTo(0.28, 0);
      ctx.bezierCurveTo(0.28, -0.41, -0.23, -0.78, -0.71, -0.58);
      ctx.bezierCurveTo(-0.18, -0.96, 0.59, -0.51, 0.28, 0);
      ctx.fillStyle = rgba(lighter(color, 0.42));
      ctx.fill();
    }
    ctx.strokeStyle = rgba(lighter(color, 0.7));
    ctx.lineWidth = 0.065;
    ctx.beginPath();
    ctx.arc(0, 0, 0.28, 0, TAU);
    ctx.stroke();
  });

  // A serrated ring that marks hazards as dangerous by shape as well as color.
  const sawRing = (radius, color) => makeSprite(radius + 14, ctx => {
    const teeth = 10;
    ctx.beginPath();
    for (let tooth = 0; tooth < teeth; tooth += 1) {
      const start = tooth / teeth * TAU;
      const next = (tooth + 1) / teeth * TAU;
      ctx.lineTo(Math.cos(start) * (radius + 6), Math.sin(start) * (radius + 6));
      ctx.lineTo(Math.cos(next) * (radius - 3), Math.sin(next) * (radius - 3));
    }
    ctx.closePath();
    ctx.moveTo(radius - 6, 0);
    ctx.arc(0, 0, radius - 6, 0, TAU);
    setShadow(ctx, rgba(color), 8);
    const edge = ctx.createRadialGradient(0, 0, radius - 6, 0, 0, radius + 6);
    edge.addColorStop(0, "#ff99bb");
    edge.addColorStop(0.38, "#ff156c");
    edge.addColorStop(1, "#ff669b");
    ctx.fillStyle = edge;
    ctx.fill("evenodd");
    ctx.lineWidth = 1.3;
    ctx.strokeStyle = "#ffd1e2";
    ctx.stroke();
  });

  const segmentedRing = (radius, color, segments, width) => makeSprite(radius + 12, ctx => {
    const slice = TAU / segments;
    setShadow(ctx, rgba(color), 8);
    ctx.strokeStyle = rgba(lighter(color, 0.25));
    ctx.lineWidth = width;
    for (let segment = 0; segment < segments; segment += 1) {
      ctx.beginPath();
      ctx.arc(0, 0, radius, segment * slice, (segment + 0.68) * slice);
      ctx.stroke();
    }
  });

  const uplinkPad = (radius, color) => makeSprite(radius + 12, ctx => {
    ctx.save();
    setShadow(ctx, rgba(color), 10);
    const gold = ctx.createLinearGradient(0, -radius, 0, radius);
    gold.addColorStop(0, "#fffbc6");
    gold.addColorStop(0.55, "#ffad14");
    gold.addColorStop(1, "#ff7300");
    ctx.fillStyle = gold;
    hexagon(ctx, 0, 0, radius);
    ctx.fill();
    ctx.restore();
    ctx.fillStyle = "#3b180a";
    hexagon(ctx, 0, 0, radius - 5);
    ctx.fill();
    ctx.strokeStyle = "#fff2b6";
    ctx.lineWidth = 1.6;
    hexagon(ctx, 0, 0, radius);
    ctx.stroke();
  });

  const lock = makeSprite(22, ctx => {
    ctx.fillStyle = "#091631";
    ctx.beginPath();
    ctx.arc(0, 0, 21, 0, TAU);
    ctx.fill();
    ctx.strokeStyle = ctx.fillStyle = "#acf9ff";
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.arc(0, -4, 7, Math.PI, TAU);
    ctx.stroke();
    ctx.beginPath();
    ctx.roundRect(-11, -4, 22, 15, 3);
    ctx.fill();
    ctx.fillStyle = "#071128";
    ctx.fillRect(-2, 0, 4, 7);
  });

  const shadow = makeSprite(29, ctx => {
    radial(ctx, 0, 0, 29, [[0, "#000"], [0.58, "#010218e0"], [1, "#0000"]]);
  });

  // A simplified overhead map of a layout.
  function drawMap(canvas, level) {
    const ctx = canvas.getContext("2d");
    ctx.scale(canvas.width / WIDTH, canvas.height / HEIGHT);
    ctx.fillStyle = "#0a0d24";
    ctx.fillRect(0, 0, WIDTH, HEIGHT);
    ctx.fillStyle = rgba(CYAN);
    level.walls.forEach(wall => ctx.fillRect(wall.x, wall.y, wall.width, wall.height));
    const dot = (point, radius, color) => {
      ctx.fillStyle = color;
      ctx.beginPath();
      ctx.arc(point.x, point.y, radius, 0, TAU);
      ctx.fill();
    };
    level.hazards.forEach(hazard => dot(hazard, hazard.radius, rgba(MAGENTA)));
    level.uplinks.forEach(uplink => dot(uplink, 26, rgba(AMBER)));
    dot(level.spawn, 24, "#fff");
    ctx.strokeStyle = rgba(CYAN);
    ctx.lineWidth = 12;
    ctx.beginPath();
    ctx.arc(level.exit.x, level.exit.y, 36, 0, TAU);
    ctx.stroke();
  }

  return {
    CYAN, MAGENTA, AMBER, floor, glow, shockwave, vortex, sawRing, segmentedRing, uplinkPad, lock, shadow, drawMap
  };
})();
