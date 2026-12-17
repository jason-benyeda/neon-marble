// Match the tuning units and falloff in NeonMarble/Physics.swift.
const NeonPhysics = (() => {
  "use strict";

  const defaults = Object.freeze({
    acceleration: 100, sensitivity: 100, deadZone: 0,
    damping: 100, bounce: 15, jumpStrength: 100, pull: 6, reach: 105
  });
  const baseAcceleration = 760;
  const { HAZARD_HIT_SCALE, MARBLE_RADIUS } = typeof module !== "undefined"
    ? require("./level.js") : NeonLevel;

  // Remove the neutral disk and rescale the remaining travel without a jump.
  // Preserve the original per-axis cap, including diagonal travel at full input.
  function analog(input, limit, settings) {
    const length = Math.hypot(input.x, input.y);
    const dead = settings.deadZone / 100;
    if (length <= limit * dead) return { x: 0, y: 0 };
    const scale = (1 - limit * dead / length) / (1 - dead) * settings.sensitivity / 100;
    const axis = value => Math.min(limit, Math.max(-limit, value * scale));
    return { x: axis(input.x), y: axis(input.y) };
  }

  // Separating axes for a segment and an axis-aligned wall: x, y and the
  // segment normal. A wall between the two centers shields the marble.
  function blocked(from, to, walls) {
    const dx = to.x - from.x;
    const dy = to.y - from.y;
    return walls.some(wall => {
      const x = from.x + to.x - 2 * wall.x - wall.width;
      const y = from.y + to.y - 2 * wall.y - wall.height;
      return Math.abs(x) <= wall.width + Math.abs(dx) &&
        Math.abs(y) <= wall.height + Math.abs(dy) &&
        Math.abs(x * dy - y * dx) <= wall.width * Math.abs(dy) + wall.height * Math.abs(dx);
    });
  }

  // Return a fraction of base acceleration, independent of steering settings.
  function attraction(ball, level, settings) {
    const force = { x: 0, y: 0 };
    if (!settings.pull) return force;
    for (const hazard of level.hazards) {
      const dx = hazard.x - ball.x;
      const dy = hazard.y - ball.y;
      const distance = Math.hypot(dx, dy);
      if (!distance || distance >= settings.reach || blocked(ball, hazard, level.walls)) continue;
      const contact = hazard.radius * HAZARD_HIT_SCALE + MARBLE_RADIUS;
      const proximity = Math.min(1, (settings.reach - distance) / (settings.reach - contact));
      force.x += dx / distance * proximity ** 2;
      force.y += dy / distance * proximity ** 2;
    }
    // Don't let overlapping fields exceed the selected strength.
    const scale = settings.pull / 100 / Math.max(1, Math.hypot(force.x, force.y));
    return { x: force.x * scale, y: force.y * scale };
  }

  function advance(ball, input, force, settings, dt, steering = settings.acceleration / 100) {
    const drag = ball.grounded === false ? 1 : 0.985 ** (dt * 60 * settings.damping / 100);
    ball.vx = (ball.vx + (input.x * steering + force.x) * baseAcceleration * dt) * drag;
    ball.vy = (ball.vy + (input.y * steering + force.y) * baseAcceleration * dt) * drag;
    ball.x += ball.vx * dt;
    ball.y += ball.vy * dt;
  }

  // Board-local x/y follow the maze, z is clearance below the sphere.
  const railHeight = 32;
  const gravity = 3200;
  const jumpSpeed = 740;

  function createBall(point) {
    return { x: point.x, y: point.y, z: 0, vx: 0, vy: 0, vz: 0, grounded: true };
  }

  function jump(ball, settings = defaults) {
    if (!ball.grounded) return false;
    ball.vz = jumpSpeed * settings.jumpStrength / 100;
    ball.grounded = false;
    return true;
  }

  // Sphere vs box. The contact normal can point up, sideways or out of a bevel.
  function collide(ball, wall, bounce) {
    if (ball.z >= railHeight) return;
    const dx = ball.x - Math.max(wall.x, Math.min(wall.x + wall.width, ball.x));
    const dy = ball.y - Math.max(wall.y, Math.min(wall.y + wall.height, ball.y));
    const dz = Math.max(0, ball.z + MARBLE_RADIUS - railHeight);
    const distance = Math.hypot(dx, dy, dz);
    if (distance >= MARBLE_RADIUS || !distance) return;
    const nx = dx / distance, ny = dy / distance, nz = dz / distance;
    const overlap = MARBLE_RADIUS - distance;
    ball.x += nx * overlap;
    ball.y += ny * overlap;
    ball.z += nz * overlap;
    const impact = Math.min(0, ball.vx * nx + ball.vy * ny + ball.vz * nz);
    const impulse = impact * (1 + bounce * (1 - nz));
    ball.vx -= impulse * nx;
    ball.vy -= impulse * ny;
    ball.vz -= impulse * nz;
    if (nz > 0.98 && ball.vz <= 1) ball.grounded = true;
  }

  // The board's local gravity components determine both its rotation and acceleration.
  function step(ball, tilt, input, level, settings, dt, immune) {
    const response = 1 - Math.exp(-dt * 14);
    const slope = baseAcceleration / gravity * settings.acceleration / 100;
    tilt.x += (input.x * slope - tilt.x) * response;
    tilt.y += (input.y * slope - tilt.y) * response;
    const normal = Math.sqrt(Math.max(0, 1 - tilt.x ** 2 - tilt.y ** 2));
    const force = immune || ball.z > 8 ? { x: 0, y: 0 } : attraction(ball, level, settings);
    advance(ball, tilt, force, settings, dt, gravity / baseAcceleration);
    ball.vz -= normal * gravity * dt;
    ball.z += ball.vz * dt;
    ball.grounded = ball.z <= 0;
    if (ball.grounded) ball.z = ball.vz = 0;

    const bounce = settings.bounce / 100;
    for (const wall of level.walls) collide(ball, wall, bounce);
    // The outer rim contains the marble even at the apex of a jump.
    const rim = 45 + MARBLE_RADIUS;
    if (ball.x < rim) { ball.x = rim; ball.vx = Math.abs(ball.vx) * bounce; }
    if (ball.x > 1024 - rim) { ball.x = 1024 - rim; ball.vx = -Math.abs(ball.vx) * bounce; }
    if (ball.y < rim) { ball.y = rim; ball.vy = Math.abs(ball.vy) * bounce; }
    if (ball.y > 768 - rim) { ball.y = 768 - rim; ball.vy = -Math.abs(ball.vy) * bounce; }
    return force;
  }

  return { defaults, analog, attraction, advance, createBall, jump, step, railHeight };
})();

if (typeof module !== "undefined") module.exports = NeonPhysics;
