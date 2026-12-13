// Procedurally drawn artwork, matching NeonMarble/ArenaArt.swift. Each piece is rendered
// once to an offscreen canvas; only the marble is shaded per frame.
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

  // The whole static arena: floor, shadows, and walls.
  function arena(level) {
    return makeCanvas(WIDTH, HEIGHT, ctx => {
      drawFloor(ctx, level);
      ctx.drawImage(wallLayer(level), 0, 0, WIDTH, HEIGHT);
    });
  }

  function drawFloor(ctx, level) {
    ctx.fillStyle = "#03040d";
    ctx.fillRect(0, 0, WIDTH, HEIGHT);
    radial(ctx, WIDTH / 2, HEIGHT / 2, 620, [[0, "rgb(18,26,61)"], [1, "rgb(3,4,13)"]]);
    // Color zones guide the eye from the spawn to the exit.
    radial(ctx, level.spawn.x, level.spawn.y, 330, [[0, rgba(VIOLET, 0.22)], [1, rgba(VIOLET, 0)]]);
    radial(ctx, level.exit.x, level.exit.y, 360, [[0, rgba(CYAN, 0.2)], [1, rgba(CYAN, 0)]]);

    drawHexPlating(ctx);
    drawCircuits(ctx, [level.spawn, ...level.uplinks, level.exit]);

    const shadowed = [[CYAN, 0.55, 70, 0, 0], [[0, 0, 0], 1, 24, 14, 18]];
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
        ctx.fillStyle = hash === 0 ? rgba(CYAN, 0.1)
          : hash === 1 ? rgba(VIOLET, 0.16)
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
        ctx.strokeStyle = rgba(color, 0.3 - lane * 0.07);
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

  function wallLayer(level) {
    return makeCanvas(WIDTH, HEIGHT, ctx => {
      const drawPanels = (paths, boundsList) => {
        paths.forEach(([path, rule], index) => {
          const bounds = boundsList[index];
          const gradient = ctx.createLinearGradient(
            bounds.x, bounds.y, bounds.x + Math.min(bounds.width, 300), bounds.y + bounds.height
          );
          gradient.addColorStop(0, "rgb(69,92,138)");
          gradient.addColorStop(0.5, "rgb(33,46,82)");
          gradient.addColorStop(1, "rgb(18,23,51)");
          ctx.fillStyle = gradient;
          path(ctx);
          ctx.fill(rule);
        });
        // Bevel the combined outline, so walls that meet look like one piece.
        [["rgba(158,217,255,0.75)", 2], ["rgba(0,0,0,0.65)", -2]].forEach(([color, offset]) => {
          ctx.drawImage(edgeLayer(paths, color, offset), 0, 0, WIDTH, HEIGHT);
        });
      };

      drawPanels([[framePath, "evenodd"]], [FRAME]);
      drawTube(ctx, () => {
        const inset = THICKNESS / 2;
        ctx.roundRect(FRAME.x + inset, FRAME.y + inset, FRAME.width - THICKNESS, FRAME.height - THICKNESS, 8);
      });

      drawPanels(level.walls.map(wall => [target => panelPath(target, wall), "nonzero"]), level.walls);
      level.walls.forEach(wall => drawTube(ctx, () => {
        if (wall.width > wall.height) {
          const y = wall.y + wall.height / 2;
          ctx.moveTo(wall.x + 14, y);
          ctx.lineTo(wall.x + wall.width - 14, y);
        } else {
          const x = wall.x + wall.width / 2;
          ctx.moveTo(x, wall.y + 14);
          ctx.lineTo(x, wall.y + wall.height - 14);
        }
      }));
    });
  }

  // The sliver of a shape that a shifted copy of itself doesn't cover.
  function edgeLayer(paths, color, offset) {
    return makeCanvas(WIDTH, HEIGHT, ctx => {
      const fillAll = () => paths.forEach(([path, rule]) => { path(ctx); ctx.fill(rule); });
      ctx.fillStyle = "#000";
      fillAll();
      ctx.globalCompositeOperation = "source-in";
      ctx.fillStyle = color;
      ctx.fillRect(0, 0, WIDTH, HEIGHT);
      ctx.globalCompositeOperation = "destination-out";
      ctx.fillStyle = "#000";
      ctx.translate(offset, offset);
      fillAll();
    });
  }

  function drawTube(ctx, path) {
    ctx.save();
    ctx.lineCap = "round";
    const stroke = (color, width) => {
      ctx.strokeStyle = color;
      ctx.lineWidth = width;
      ctx.beginPath();
      path();
      ctx.stroke();
    };
    stroke("rgb(3,5,15)", 8);
    setShadow(ctx, rgba(CYAN), 16);
    stroke(rgba(CYAN), 3.5);
    setShadow(ctx, "transparent", 0);
    stroke("rgba(255,255,255,0.9)", 1.3);
    ctx.restore();
  }

  // MARK: Sprites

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
    radial(ctx, 0, 0, radius, [[0, "#000"], [0.35, rgba(color, 0.35)], [1, rgba(color, 0.08)]]);
    ctx.lineCap = "round";
    setShadow(ctx, rgba(color), 4);
    for (let arm = 0; arm < arms; arm += 1) {
      let previous = null;
      for (let step = 0; step <= 26; step += 1) {
        const progress = step / 26;
        const length = radius * (0.22 + progress * 0.7);
        // Arms trail clockwise on screen, as they do in the app.
        const angle = arm / arms * TAU + progress * 2.5;
        const point = [Math.cos(angle) * length, Math.sin(angle) * length];
        if (previous) {
          ctx.strokeStyle = rgba(lighter(color, 0.65 * (1 - progress)), 1 - progress * 0.85);
          ctx.lineWidth = 1 + (1 - progress) * 2.5;
          ctx.beginPath();
          ctx.moveTo(...previous);
          ctx.lineTo(...point);
          ctx.stroke();
        }
        previous = point;
      }
    }
  });

  // A serrated ring that marks hazards as dangerous by shape as well as color.
  const sawRing = (radius, color) => makeSprite(radius + 14, ctx => {
    const teeth = 12;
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
    ctx.fillStyle = rgba(lighter(color, 0.15));
    ctx.fill("evenodd");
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
    ctx.fillStyle = "rgb(36,26,13)";
    hexagon(ctx, 0, 0, radius);
    ctx.fill();
    ctx.restore();
    ctx.save();
    ctx.clip();
    radial(ctx, 0, 0, radius, [[0, rgba(color, 0.5)], [1, rgba(color, 0.06)]]);
    ctx.restore();
    ctx.strokeStyle = rgba(color);
    ctx.lineWidth = 2.5;
    hexagon(ctx, 0, 0, radius);
    ctx.stroke();
  });

  // MARK: Marble

  // A polished sphere shaded per pixel, so its inlaid bands visibly roll.
  class Marble {
    constructor() {
      this.size = 96;
      this.canvas = document.createElement("canvas");
      this.canvas.width = this.size;
      this.canvas.height = this.size;
      this.ctx = this.canvas.getContext("2d");
      this.pixels = this.ctx.createImageData(this.size, this.size);
      this.orientation = [0.955, 0.25, 0.15, 0.05]; // quaternion: w, x, y, z
      this.roll(0, 0.001);
    }

    // Rolls by a distance in canvas units (y down).
    roll(dx, dy) {
      const length = Math.hypot(dx, dy);
      if (!length) return;
      const half = length / 18 / 2;
      const sin = Math.sin(half) / length;
      const [aw, ax, ay] = [Math.cos(half), dy * sin, dx * sin];
      const [bw, bx, by, bz] = this.orientation;
      const product = [
        aw * bw - ax * bx - ay * by,
        aw * bx + ax * bw + ay * bz,
        aw * by + ay * bw - ax * bz,
        aw * bz + ax * by - ay * bx
      ];
      const norm = Math.hypot(...product);
      this.orientation = product.map(value => value / norm);
      this.shade();
    }

    shade() {
      const [w, x, y, z] = this.orientation;
      // Transposed, to go from view space to the marble's own space.
      const m = [
        1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y),
        2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x),
        2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y)
      ];
      const smooth = (low, high, value) => {
        const t = Math.min(1, Math.max(0, (value - low) / (high - low)));
        return t * t * (3 - 2 * t);
      };
      const light = [-0.424, 0.566, 0.707];
      const halfway = [-0.23, 0.306, 0.924];
      const { size, pixels } = this;
      for (let row = 0; row < size; row += 1) {
        for (let column = 0; column < size; column += 1) {
          const index = (row * size + column) * 4;
          const nx = (column + 0.5) / size * 2 - 1;
          const ny = 1 - (row + 0.5) / size * 2;
          const radius = Math.hypot(nx, ny);
          if (radius >= 1) {
            pixels.data[index + 3] = 0;
            continue;
          }
          const nz = Math.sqrt(1 - radius * radius);
          const qx = Math.abs(m[0] * nx + m[1] * ny + m[2] * nz);
          const qy = Math.abs(m[3] * nx + m[4] * ny + m[5] * nz);
          const qz = Math.abs(m[6] * nx + m[7] * ny + m[8] * nz);
          const cyanLine = 1 - smooth(0.05, 0.12, Math.min(qx, qy));
          const pinkLine = 1 - smooth(0.08, 0.16, qz);
          const diffuse = Math.max(0, nx * light[0] + ny * light[1] + nz * light[2]);
          const rim = Math.pow(1 - nz, 2.5) * 0.8;
          const shine = Math.pow(Math.max(0, nx * halfway[0] + ny * halfway[1] + nz * halfway[2]), 60);
          const channel = (dark, bright, cyan, pink, edge) => {
            let value = dark + (bright - dark) * diffuse;
            value += (cyan * (0.5 + diffuse) - value) * cyanLine;
            value += (pink * (0.65 + 0.6 * diffuse) - value) * pinkLine;
            return (value + edge * rim + shine) * 255;
          };
          pixels.data[index] = channel(0.2, 0.9, 0, 1, 0.15);
          pixels.data[index + 1] = channel(0.27, 0.96, 0.55, 0.1, 0.8);
          pixels.data[index + 2] = channel(0.42, 1, 0.8, 0.52, 1);
          pixels.data[index + 3] = (1 - smooth(0.93, 1, radius)) * 255;
        }
      }
      this.ctx.putImageData(pixels, 0, 0);
    }
  }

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
    CYAN, MAGENTA, AMBER, arena, glow, shockwave, vortex, sawRing, segmentedRing, uplinkPad, Marble, drawMap
  };
})();
