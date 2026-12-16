// Match the tuning units and falloff in NeonMarble/Physics.swift.
const NeonPhysics = (() => {
  "use strict";

  const defaults = Object.freeze({
    acceleration: 100, sensitivity: 100, deadZone: 0,
    damping: 100, bounce: 15, pull: 6, reach: 105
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

  function advance(ball, input, force, settings, dt) {
    const steering = settings.acceleration / 100;
    const drag = 0.985 ** (dt * 60 * settings.damping / 100);
    ball.vx = (ball.vx + (input.x * steering + force.x) * baseAcceleration * dt) * drag;
    ball.vy = (ball.vy + (input.y * steering + force.y) * baseAcceleration * dt) * drag;
    ball.x += ball.vx * dt;
    ball.y += ball.vy * dt;
  }

  return { defaults, analog, attraction, advance };
})();

if (typeof module !== "undefined") module.exports = NeonPhysics;
