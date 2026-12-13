(() => {
  "use strict";

  const canvas = document.querySelector("#arena");
  const ctx = canvas.getContext("2d");
  const overlay = document.querySelector("#overlay");
  const primaryButton = document.querySelector("#primaryButton");
  const secondaryButton = document.querySelector("#secondaryButton");
  const pauseButton = document.querySelector("#pauseButton");
  const motionButton = document.querySelector("#motionButton");
  const calibrateButton = document.querySelector("#calibrateButton");
  const timeEl = document.querySelector("#time");
  const scoreEl = document.querySelector("#score");
  const uplinksEl = document.querySelector("#uplinks");
  const livesEl = document.querySelector("#lives");
  const messageEl = document.querySelector("#message");

  const WIDTH = 1024;
  const HEIGHT = 768;
  const BALL_RADIUS = 18;
  const walls = [
    { x: 512, y: 34, w: 960, h: 22 },
    { x: 512, y: 734, w: 960, h: 22 },
    { x: 34, y: 384, w: 22, h: 720 },
    { x: 990, y: 384, w: 22, h: 720 },
    { x: 270, y: 185, w: 28, h: 278 },
    { x: 500, y: 350, w: 460, h: 28 },
    { x: 770, y: 565, w: 28, h: 260 },
    { x: 145, y: 455, w: 190, h: 24 },
    { x: 530, y: 610, w: 300, h: 24 }
  ];
  const hazards = [
    { x: 370, y: 155, r: 34 },
    { x: 620, y: 480, r: 31 },
    { x: 875, y: 600, r: 36 },
    { x: 430, y: 570, r: 24 }
  ];
  const checkpoints = [
    { x: 360, y: 405, name: "A", collected: false },
    { x: 685, y: 430, name: "B", collected: false },
    { x: 855, y: 680, name: "C", collected: false }
  ];
  const goal = { x: 928, y: 678, r: 42 };
  const keys = new Set();

  let phase = "ready";
  let ball = { x: 110, y: 105, vx: 0, vy: 0 };
  let spawn = { x: 110, y: 105 };
  let timeRemaining = 75;
  let score = 0;
  let lives = 3;
  let hazardCooldown = 0;
  let lastTime = 0;
  let pointerInput = { x: 0, y: 0 };
  let pointerActive = false;
  let gyroInput = { x: 0, y: 0 };
  let gyroNeutral = null;
  let gyroActive = false;
  let goalPulse = 0;
  let messageTimer = 0;

  function resizeCanvas() {
    const rect = canvas.getBoundingClientRect();
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = Math.round(rect.width * dpr);
    canvas.height = Math.round(rect.height * dpr);
  }

  function canvasPoint(clientX, clientY) {
    const rect = canvas.getBoundingClientRect();
    return {
      x: (clientX - rect.left) / rect.width * WIDTH,
      y: (clientY - rect.top) / rect.height * HEIGHT
    };
  }

  function setMessage(text, duration = 1.8) {
    messageEl.textContent = text;
    messageTimer = duration;
  }

  function resetRun() {
    phase = "playing";
    timeRemaining = 75;
    score = 0;
    lives = 3;
    hazardCooldown = 0;
    spawn = { x: 110, y: 105 };
    ball = { x: spawn.x, y: spawn.y, vx: 0, vy: 0 };
    checkpoints.forEach(checkpoint => { checkpoint.collected = false; });
    pointerActive = false;
    pointerInput = { x: 0, y: 0 };
    overlay.classList.add("hidden");
    setMessage("LINK ESTABLISHED");
    updateHud();
  }

  function showOverlay(kind) {
    const logo = document.querySelector(".logo");
    const copy = document.querySelector("#overlayCopy");
    overlay.classList.remove("hidden");
    secondaryButton.hidden = kind !== "paused";

    if (kind === "ready") {
      logo.innerHTML = "<span>NEON</span><strong>MARBLE</strong>";
      copy.textContent = "Tilt, drag, or use arrow keys. Sync all uplinks and reach the exit.";
      primaryButton.textContent = "JACK IN";
    } else if (kind === "paused") {
      logo.innerHTML = "<strong>PAUSED</strong>";
      copy.textContent = "The arena is holding its position.";
      primaryButton.textContent = "RESUME";
    } else {
      const won = kind === "won";
      logo.innerHTML = won ? "<strong>SECTOR CLEAR</strong>" : "<strong>RUN TERMINATED</strong>";
      copy.textContent = won ? `Score ${score}` : "The clock expired or your lives ran out.";
      primaryButton.textContent = "RUN AGAIN";
    }
  }

  function updateHud() {
    const collected = checkpoints.filter(checkpoint => checkpoint.collected).length;
    timeEl.textContent = timeRemaining.toFixed(1).padStart(5, "0");
    scoreEl.textContent = String(score);
    uplinksEl.textContent = `${collected}/3`;
    livesEl.textContent = "◆".repeat(lives).padEnd(3, "◇");
  }

  function finish(won) {
    phase = won ? "won" : "lost";
    setMessage(won ? "SECTOR CLEARED" : "SIGNAL LOST");
    updateHud();
    showOverlay(phase);
  }

  function hitWall(wall) {
    const closestX = Math.max(wall.x - wall.w / 2, Math.min(ball.x, wall.x + wall.w / 2));
    const closestY = Math.max(wall.y - wall.h / 2, Math.min(ball.y, wall.y + wall.h / 2));
    let dx = ball.x - closestX;
    let dy = ball.y - closestY;
    const distanceSquared = dx * dx + dy * dy;
    if (distanceSquared >= BALL_RADIUS * BALL_RADIUS) return;

    if (distanceSquared === 0) {
      const left = Math.abs(ball.x - (wall.x - wall.w / 2));
      const right = Math.abs(ball.x - (wall.x + wall.w / 2));
      const top = Math.abs(ball.y - (wall.y - wall.h / 2));
      const bottom = Math.abs(ball.y - (wall.y + wall.h / 2));
      const minimum = Math.min(left, right, top, bottom);
      if (minimum === left) { dx = -1; dy = 0; }
      else if (minimum === right) { dx = 1; dy = 0; }
      else if (minimum === top) { dx = 0; dy = -1; }
      else { dx = 0; dy = 1; }
    }

    const distance = Math.sqrt(dx * dx + dy * dy) || 1;
    const nx = dx / distance;
    const ny = dy / distance;
    ball.x = closestX + nx * (BALL_RADIUS + 0.5);
    ball.y = closestY + ny * (BALL_RADIUS + 0.5);

    const velocityAlongNormal = ball.vx * nx + ball.vy * ny;
    if (velocityAlongNormal < 0) {
      ball.vx -= 1.15 * velocityAlongNormal * nx;
      ball.vy -= 1.15 * velocityAlongNormal * ny;
    }
  }

  function collectCheckpoint(checkpoint) {
    if (checkpoint.collected) return;
    checkpoint.collected = true;
    spawn = { x: checkpoint.x, y: checkpoint.y };
    score += 500;
    setMessage(`UPLINK ${checkpoint.name} SYNCED`);
  }

  function hitHazard(hazard) {
    if (hazardCooldown > 0) return;
    hazardCooldown = 1;
    lives -= 1;
    timeRemaining = Math.max(0, timeRemaining - 3);
    score = Math.max(0, score - 100);
    setMessage("IMPACT // RESETTING");
    ball = { x: spawn.x, y: spawn.y, vx: 0, vy: 0 };
    updateHud();
    if (lives <= 0) finish(false);
  }

  function getInput() {
    if (gyroActive) return gyroInput;
    if (pointerActive) return pointerInput;

    let x = 0;
    let y = 0;
    if (keys.has("ArrowLeft") || keys.has("KeyA")) x -= 1;
    if (keys.has("ArrowRight") || keys.has("KeyD")) x += 1;
    if (keys.has("ArrowUp") || keys.has("KeyW")) y -= 1;
    if (keys.has("ArrowDown") || keys.has("KeyS")) y += 1;
    const length = Math.hypot(x, y);
    return length ? { x: x / length, y: y / length } : { x: 0, y: 0 };
  }

  function update(delta) {
    if (phase !== "playing") return;

    timeRemaining -= delta;
    hazardCooldown = Math.max(0, hazardCooldown - delta);
    messageTimer = Math.max(0, messageTimer - delta);
    if (messageTimer === 0) setMessage(checkpoints.every(checkpoint => checkpoint.collected) ? "EXIT UNLOCKED" : "UPLINK ACTIVE", 0);

    if (timeRemaining <= 0) {
      timeRemaining = 0;
      updateHud();
      finish(false);
      return;
    }

    const input = getInput();
    const acceleration = 760;
    ball.vx += input.x * acceleration * delta;
    ball.vy += input.y * acceleration * delta;

    ball.vx *= Math.pow(0.985, delta * 60);
    ball.vy *= Math.pow(0.985, delta * 60);
    ball.x += ball.vx * delta;
    ball.y += ball.vy * delta;

    walls.forEach(hitWall);

    hazards.forEach(hazard => {
      if (Math.hypot(ball.x - hazard.x, ball.y - hazard.y) < hazard.r + BALL_RADIUS) {
        hitHazard(hazard);
      }
    });

    if (phase !== "playing") return;

    checkpoints.forEach(checkpoint => {
      if (!checkpoint.collected && Math.hypot(ball.x - checkpoint.x, ball.y - checkpoint.y) < 22 + BALL_RADIUS) {
        collectCheckpoint(checkpoint);
      }
    });

    const allCollected = checkpoints.every(checkpoint => checkpoint.collected);
    if (allCollected && Math.hypot(ball.x - goal.x, ball.y - goal.y) < goal.r + BALL_RADIUS) {
      score += Math.ceil(timeRemaining) * 100;
      updateHud();
      finish(true);
      return;
    }

    updateHud();
  }

  function roundRect(context, x, y, w, h, radius) {
    context.beginPath();
    context.roundRect(x, y, w, h, radius);
  }

  function draw() {
    const rect = canvas.getBoundingClientRect();
    ctx.setTransform(canvas.width / WIDTH, 0, 0, canvas.height / HEIGHT, 0, 0);
    ctx.clearRect(0, 0, WIDTH, HEIGHT);

    ctx.fillStyle = "#02050f";
    ctx.fillRect(0, 0, WIDTH, HEIGHT);

    ctx.save();
    ctx.strokeStyle = "rgba(0, 235, 255, 0.055)";
    ctx.lineWidth = 1;
    for (let x = 40; x < WIDTH; x += 40) {
      ctx.beginPath();
      ctx.moveTo(x, 40);
      ctx.lineTo(x, 728);
      ctx.stroke();
    }
    for (let y = 40; y < HEIGHT; y += 40) {
      ctx.beginPath();
      ctx.moveTo(40, y);
      ctx.lineTo(984, y);
      ctx.stroke();
    }
    ctx.restore();

    walls.forEach(wall => {
      ctx.save();
      ctx.shadowColor = "#00eaff";
      ctx.shadowBlur = 5;
      ctx.fillStyle = "#09101f";
      ctx.strokeStyle = "#21daf0";
      ctx.lineWidth = 2;
      roundRect(ctx, wall.x - wall.w / 2, wall.y - wall.h / 2, wall.w, wall.h, 4);
      ctx.fill();
      ctx.stroke();
      ctx.restore();
    });

    hazards.forEach((hazard, index) => {
      const pulse = 1 + Math.sin(performance.now() / 500 + index) * 0.04;
      ctx.save();
      ctx.translate(hazard.x, hazard.y);
      ctx.scale(pulse, pulse);
      ctx.shadowColor = "#ff169f";
      ctx.shadowBlur = 12;
      ctx.fillStyle = "rgba(255, 22, 159, 0.18)";
      ctx.strokeStyle = "#ff169f";
      ctx.lineWidth = 3;
      ctx.beginPath();
      ctx.arc(0, 0, hazard.r, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      ctx.restore();
    });

    checkpoints.forEach(checkpoint => {
      ctx.save();
      ctx.globalAlpha = checkpoint.collected ? 0.12 : 0.8 + Math.sin(performance.now() / 500) * 0.15;
      ctx.shadowColor = "#ffe45c";
      ctx.shadowBlur = checkpoint.collected ? 0 : 8;
      ctx.fillStyle = "rgba(255, 228, 92, 0.08)";
      ctx.strokeStyle = "#ffe45c";
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(checkpoint.x, checkpoint.y, 22, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      ctx.fillStyle = "#ffe45c";
      ctx.font = "bold 12px Menlo, monospace";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      ctx.fillText(checkpoint.collected ? "✓" : checkpoint.name, checkpoint.x, checkpoint.y);
      ctx.restore();
    });

    const allCollected = checkpoints.every(checkpoint => checkpoint.collected);
    goalPulse += allCollected ? 0.035 : 0.008;
    ctx.save();
    ctx.translate(goal.x, goal.y);
    ctx.rotate(goalPulse);
    ctx.globalAlpha = allCollected ? 1 : 0.45;
    ctx.shadowColor = "#00eaff";
    ctx.shadowBlur = allCollected ? 18 : 8;
    ctx.fillStyle = "rgba(0, 234, 255, 0.05)";
    ctx.strokeStyle = "#00eaff";
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.arc(0, 0, goal.r, 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();
    ctx.rotate(-goalPulse);
    ctx.fillStyle = "#00eaff";
    ctx.font = "bold 11px Menlo, monospace";
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.fillText("EXIT", 0, 0);
    ctx.restore();

    ctx.save();
    ctx.shadowColor = "#00eaff";
    ctx.shadowBlur = 16;
    ctx.fillStyle = "#f5ffff";
    ctx.strokeStyle = "#00eaff";
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(ball.x, ball.y, BALL_RADIUS, 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();
    ctx.shadowColor = "#ff169f";
    ctx.shadowBlur = 10;
    ctx.fillStyle = "#ff169f";
    ctx.beginPath();
    ctx.arc(ball.x, ball.y, 8, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }

  function frame(timestamp) {
    const delta = lastTime ? Math.min((timestamp - lastTime) / 1000, 0.033) : 0;
    lastTime = timestamp;
    update(delta);
    draw();
    requestAnimationFrame(frame);
  }

  primaryButton.addEventListener("click", () => {
    if (phase === "paused") {
      phase = "playing";
      overlay.classList.add("hidden");
      setMessage("LINK RESTORED");
    } else {
      resetRun();
    }
  });

  secondaryButton.addEventListener("click", resetRun);
  pauseButton.addEventListener("click", () => {
    if (phase !== "playing") return;
    phase = "paused";
    showOverlay("paused");
  });

  calibrateButton.addEventListener("click", () => {
    if (gyroActive) gyroNeutral = null;
    pointerActive = false;
    pointerInput = { x: 0, y: 0 };
    ball.vx = 0;
    ball.vy = 0;
    setMessage("NEUTRAL POSITION SET");
  });

  window.addEventListener("keydown", event => {
    if (["ArrowLeft", "ArrowRight", "ArrowUp", "ArrowDown", "KeyA", "KeyD", "KeyW", "KeyS"].includes(event.code)) {
      event.preventDefault();
    }
    keys.add(event.code);
  });
  window.addEventListener("keyup", event => keys.delete(event.code));

  canvas.addEventListener("pointerdown", event => {
    if (phase !== "playing" || gyroActive) return;
    pointerActive = true;
    canvas.setPointerCapture(event.pointerId);
  });
  canvas.addEventListener("pointermove", event => {
    if (!pointerActive || gyroActive) return;
    const point = canvasPoint(event.clientX, event.clientY);
    pointerInput = {
      x: Math.max(-0.55, Math.min(0.55, (point.x - WIDTH / 2) / (WIDTH / 2))),
      y: Math.max(-0.55, Math.min(0.55, (point.y - HEIGHT / 2) / (HEIGHT / 2)))
    };
  });
  canvas.addEventListener("pointerup", () => {
    pointerActive = false;
    pointerInput = { x: 0, y: 0 };
  });
  canvas.addEventListener("pointercancel", () => {
    pointerActive = false;
    pointerInput = { x: 0, y: 0 };
  });

  function handleOrientation(event) {
    if (event.gamma == null || event.beta == null) return;
    if (gyroNeutral == null) gyroNeutral = { beta: event.beta, gamma: event.gamma };
    const beta = event.beta - gyroNeutral.beta;
    const gamma = event.gamma - gyroNeutral.gamma;
    const angle = screen.orientation && typeof screen.orientation.angle === "number"
      ? screen.orientation.angle
      : (window.orientation || 0);
    let x = gamma / 25;
    let y = beta / 25;
    if (angle === 90) { x = beta / 25; y = -gamma / 25; }
    if (angle === -90 || angle === 270) { x = -beta / 25; y = gamma / 25; }
    gyroInput = {
      x: Math.max(-1, Math.min(1, x)),
      y: Math.max(-1, Math.min(1, y))
    };
  }

  async function enableMotion() {
    try {
      if (typeof DeviceOrientationEvent !== "undefined" &&
          typeof DeviceOrientationEvent.requestPermission === "function") {
        const permission = await DeviceOrientationEvent.requestPermission();
        if (permission !== "granted") throw new Error("Motion permission denied");
      }
      window.addEventListener("deviceorientation", handleOrientation);
      gyroNeutral = null;
      gyroActive = true;
      motionButton.textContent = "GYRO";
      setMessage("TILT ONLINE");
    } catch (error) {
      gyroActive = false;
      setMessage("GYRO UNAVAILABLE");
    }
  }

  if (typeof DeviceOrientationEvent !== "undefined") {
    motionButton.style.display = "block";
  }
  motionButton.addEventListener("click", enableMotion);

  window.addEventListener("resize", resizeCanvas);
  resizeCanvas();
  showOverlay("ready");
  updateHud();
  requestAnimationFrame(frame);
})();
