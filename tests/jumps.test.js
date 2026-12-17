const { test } = require("node:test");
const assert = require("node:assert/strict");
const { createBall, defaults, jump, railHeight, step } = require("../simulator/physics.js");
const { MARBLE_RADIUS } = require("../simulator/level.js");

const neutral = { x: 0, y: 0 };
const open = { walls: [], hazards: [] };
const rail = { walls: [{ x: 400, y: 200, width: 24, height: 200 }], hazards: [] };
function simulate(ball, frames, level = open, input = neutral) {
  const tilt = { ...neutral };
  let force;
  for (let i = 0; i < frames; i++) force = step(ball, tilt, input, level, defaults, 1 / 120, false);
  return force;
}

test("one impulse per landing, with a predictable apex and airtime", () => {
  const ball = createBall({ x: 300, y: 300 });
  assert.ok(jump(ball));
  simulate(ball, 27);
  assert.ok(ball.z > 80 && ball.z < 86);
  const speed = ball.vz;
  assert.equal(jump(ball), false);
  assert.equal(ball.vz, speed);
  simulate(ball, 27);
  assert.ok(!ball.grounded);
  simulate(ball, 2);
  assert.ok(ball.grounded);
  assert.equal(ball.z, 0);
  assert.equal(ball.vz, 0);
  assert.ok(jump(ball));
});

test("a rolling marble hits a rail, a jumping marble clears it with momentum", () => {
  const ball = createBall({ x: 320, y: 300 });
  ball.vx = 400;
  const rolling = { ...ball };
  simulate(rolling, 32, rail);
  assert.ok(rolling.x <= 400 - MARBLE_RADIUS && rolling.vx < 0);
  jump(ball);
  simulate(ball, 27, rail);
  assert.ok(ball.x > 400 && ball.x < 424 && ball.z > railHeight);
  simulate(ball, 30, rail);
  assert.ok(ball.x > 424 + MARBLE_RADIUS && ball.grounded && ball.z === 0);
});

test("a marble can land on a rail, roll off, and fall to the deck", () => {
  const ball = createBall({ x: 412, y: 300 });
  ball.z = 70;
  ball.grounded = false;
  simulate(ball, 22, rail);
  assert.equal(ball.z, railHeight);
  assert.ok(ball.grounded);
  ball.vx = 300;
  simulate(ball, 12, rail);
  assert.ok(!ball.grounded && ball.z < railHeight);
  simulate(ball, 24, rail);
  assert.ok(ball.grounded && ball.z === 0);
});

test("flight clears the pull field and the outer rim contains the jump", () => {
  const ball = createBall({ x: 125, y: 300 });
  const pit = { walls: [], hazards: [{ x: 175, y: 300, radius: 30 }] };
  assert.ok(simulate(ball, 1, pit).x > 0);
  jump(ball);
  assert.deepEqual(simulate(ball, 20, pit), neutral);
  ball.vx = -550;
  simulate(ball, 17);
  assert.ok(ball.x >= 45 + MARBLE_RADIUS && ball.vx > 0 && ball.z > railHeight);
});

test("debug jump strength changes launch speed without changing default play", () => {
  const ball = createBall({ x: 300, y: 300 });
  const other = { ...ball };
  jump(other, { ...defaults, jumpStrength: 50 });
  jump(ball);
  assert.equal(ball.vz, other.vz * 2);
  assert.equal(defaults.jumpStrength, 100);
});
