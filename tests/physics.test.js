const { test } = require("node:test");
const assert = require("node:assert/strict");
const { defaults, attraction, analog, advance } = require("../simulator/physics.js");
const { generate, HAZARD_HIT_SCALE, MARBLE_RADIUS } = require("../simulator/level.js");

const origin = { x: 0, y: 0 };
const hazard = { ...origin, radius: 30 };
const arena = { hazards: [hazard], walls: [] };
const contact = hazard.radius * HAZARD_HIT_SCALE + MARBLE_RADIUS;
const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-10, a + " != " + b);

test("pull is zero outside the field and rises smoothly to 6% at contact", () => {
  const at = x => attraction({ x, y: 0 }, arena, defaults);
  assert.deepEqual(at(0), origin);
  assert.deepEqual(at(defaults.reach), origin);
  assert.deepEqual(at(defaults.reach + 1), origin);
  near(at(contact).x, -0.06);
  near(at((contact + defaults.reach) / 2).x, -0.015);
  near(at(-contact).x, 0.06);
  near(at(-contact).y, 0);
  assert.deepEqual(attraction({ x: 50, y: 0 }, arena, { ...defaults, pull: 0 }), origin);
});

test("walls block horizontal, vertical, and diagonal pull, including corners", () => {
  const wall = { x: 20, y: 20, width: 24, height: 24 };
  const force = (from, to) => attraction(from, { walls: [wall], hazards: [{ ...to, radius: 28 }] }, defaults);
  assert.deepEqual(force({ x: 0, y: 30 }, { x: 75, y: 30 }), origin);
  assert.deepEqual(force({ x: 30, y: 70 }, { x: 30, y: 0 }), origin);
  assert.deepEqual(force(origin, { x: 60, y: 60 }), origin);
  assert.deepEqual(force({ x: 0, y: 40 }, { x: 40, y: 0 }), origin);
  assert.ok(force({ x: 0, y: 39 }, { x: 39, y: 0 }).x > 0);
});

test("overlapping fields are capped and opposite pulls cancel", () => {
  const ball = { x: 40, y: 0 };
  const pair = { walls: [], hazards: [hazard, hazard] };
  near(attraction(ball, pair, defaults).x, -0.06);
  pair.hazards[1] = { ...hazard, x: 80 };
  assert.deepEqual(attraction(ball, pair, defaults), origin);
});

test("no default pull on spawns, checkpoints, or exits for 150 layouts", () => {
  for (let i = 0; i < 150; i++) {
    const level = generate("TEST" + i);
    for (const point of [level.spawn, ...level.uplinks, level.exit]) {
      assert.deepEqual(attraction(point, level, defaults), origin);
    }
  }
});

test("radial dead zone suppresses drift, preserves full input, and rescales continuously", () => {
  for (const limit of [0.55, 1]) {
    const settings = { ...defaults, deadZone: 20 };
    const input = (x, y = 0) => analog({ x: x * limit, y: y * limit }, limit, settings);
    assert.deepEqual(input(0.1, 0.1), origin);
    near(input(0.2).x, 0);
    near(input(-0.6).x, -0.5 * limit);
    near(input(1).x, limit);
    near(analog({ x: limit, y: 0 }, limit, { ...settings, sensitivity: 50 }).x, 0.5 * limit);
  }
});

test("acceleration and drag affect steering without scaling the vortex setting", () => {
  const run = (acceleration, damping) => {
    const ball = { ...origin, vx: 0, vy: 0 };
    advance(ball, { x: 1, y: 0 }, { x: 0, y: -0.06 }, { ...defaults, acceleration, damping }, 1 / 60);
    return ball;
  };
  near(run(100, 100).vx, 760 * 0.985 / 60);
  near(run(200, 0).vx, 2 * 760 / 60);
  near(run(200, 0).vy, run(25, 0).vy);
});
