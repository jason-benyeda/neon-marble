(() => {
  "use strict";

  const $ = selector => document.querySelector(selector);
  const canvas = $("#arena");
  const ctx = canvas.getContext("2d");
  const overlay = $("#overlay");
  const tuning = { ...NeonPhysics.defaults };
  const debug = new URLSearchParams(location.search).get("debug") === "1";
  const noPull = { x: 0, y: 0 };
  let pull = noPull;
  let tuner;

  const { width: WIDTH, height: HEIGHT } = NeonLevel.SIZE;
  const BALL_RADIUS = NeonLevel.MARBLE_RADIUS;
  const UPLINK_RADIUS = 20;
  const EXIT_RADIUS = 35;
  const RUN_TIME = 75;
  const LOW_TIME = 15;
  const FAVORITES_KEY = "neon-marble-favorites";
  const TAU = Math.PI * 2;

  const boundary = [
    { x: 32, y: 23, width: 960, height: 22 },
    { x: 32, y: 723, width: 960, height: 22 },
    { x: 23, y: 24, width: 22, height: 720 },
    { x: 979, y: 24, width: 22, height: 720 }
  ];
  const keys = new Set();

  // Layout
  let level;
  let walls = [];
  let hazards = [];
  let checkpoints = [];
  let arenaImage;

  // Run
  let phase = "ready";
  let ball = { x: 0, y: 0, vx: 0, vy: 0 };
  let spawn = { x: 0, y: 0 };
  let timeRemaining = RUN_TIME;
  let score = 0;
  let lives = 3;
  let hazardCooldown = 0;
  let messageTimer = 0;

  // Input
  let pointerInput = { x: 0, y: 0 };
  let pointerActive = false;
  let gyroInput = { x: 0, y: 0 };
  let gyroNeutral = null;
  let gyroActive = false;
  let gyroTimeout = null;

  // Drawing
  let lastTime = 0;
  let clock = 0;
  let trail = [];
  let sparks = [];
  let waves = [];
  const marble = new NeonArt.Marble();
  const art = {
    cyanGlow: NeonArt.glow(NeonArt.CYAN),
    magentaGlow: NeonArt.glow(NeonArt.MAGENTA),
    amberGlow: NeonArt.glow(NeonArt.AMBER),
    cyanWave: NeonArt.shockwave(NeonArt.CYAN),
    magentaWave: NeonArt.shockwave(NeonArt.MAGENTA),
    amberWave: NeonArt.shockwave(NeonArt.AMBER),
    spawnRing: NeonArt.segmentedRing(29, NeonArt.CYAN, 4, 2.5),
    pad: NeonArt.uplinkPad(24, NeonArt.AMBER),
    padRing: NeonArt.segmentedRing(30, NeonArt.AMBER, 3, 2),
    exitVortex: NeonArt.vortex(34, NeonArt.CYAN, 7),
    exitRing: NeonArt.segmentedRing(39, NeonArt.CYAN, 8, 4)
  };

  // MARK: Layouts and favorites

  function loadLevel(seed) {
    level = NeonLevel.generate(seed);
    walls = [...level.walls, ...boundary];
    checkpoints = level.uplinks.map((point, index) => ({ ...point, name: "ABC"[index], collected: false, fade: 0 }));
    hazards = level.hazards.map(hazard => ({
      ...hazard,
      vortex: NeonArt.vortex(hazard.radius - 4, NeonArt.MAGENTA, 5),
      saw: NeonArt.sawRing(hazard.radius, NeonArt.MAGENTA)
    }));
    arenaImage = NeonArt.arena(level);
    resetState();
  }

  function resetState() {
    timeRemaining = RUN_TIME;
    score = 0;
    lives = 3;
    hazardCooldown = 0;
    spawn = { ...level.spawn };
    checkpoints.forEach(checkpoint => { checkpoint.collected = false; checkpoint.fade = 0; });
    pointerActive = false;
    pointerInput = { x: 0, y: 0 };
    trail = [];
    sparks = [];
    waves = [];
    respawn();
    updateHud();
  }

  function readFavorites() {
    try {
      const saved = JSON.parse(localStorage.getItem(FAVORITES_KEY));
      return Array.isArray(saved) ? saved.filter(seed => NeonLevel.normalizedSeed(String(seed)) === seed) : [];
    } catch {
      return [];
    }
  }

  let favorites = readFavorites(); // Newest first.

  function toggleFavorite(seed) {
    favorites = favorites.includes(seed) ? favorites.filter(saved => saved !== seed) : [seed, ...favorites];
    try {
      localStorage.setItem(FAVORITES_KEY, JSON.stringify(favorites));
    } catch {
      setMessage("FAVORITES NOT SAVED");
    }
  }

  function updateStar(button, seed) {
    const isFavorite = favorites.includes(seed);
    button.textContent = isFavorite ? "★" : "☆";
    button.classList.toggle("is-favorite", isFavorite);
    button.setAttribute("aria-label", isFavorite ? `Remove ${seed} from favorites` : `Add ${seed} to favorites`);
  }

  function buildFavorites() {
    const list = $("#favoritesList");
    // Built on opening, so a layout unstarred by mistake stays here to be starred again.
    list.replaceChildren(...favorites.map(seed => {
      const card = document.createElement("div");
      card.className = "favorite";

      const play = document.createElement("button");
      play.type = "button";
      play.className = "favorite-map";
      play.setAttribute("aria-label", `Play layout ${seed}`);
      const map = document.createElement("canvas");
      map.width = 328;
      map.height = 246;
      NeonArt.drawMap(map, NeonLevel.generate(seed));
      play.append(map);
      play.addEventListener("click", () => {
        loadLevel(seed);
        startRun();
      });

      const name = document.createElement("strong");
      name.textContent = seed;
      const star = document.createElement("button");
      star.type = "button";
      star.className = "star";
      updateStar(star, seed);
      star.addEventListener("click", () => {
        toggleFavorite(seed);
        updateStar(star, seed);
      });

      card.append(play, name, star);
      return card;
    }));
    list.hidden = !favorites.length;
    $("#favoritesEmpty").hidden = favorites.length > 0;
  }

  // MARK: Interface

  function setMessage(text, duration = 1.8) {
    $("#message").textContent = text;
    messageTimer = duration;
  }

  function showPanel(id) {
    $(".game-shell").classList.toggle("ready", phase === "ready" && id === "#menuPanel");
    if (debug) document.body.append($("#tuneButton"));
    overlay.classList.remove("hidden");
    $(".column-left").inert = $(".column-right").inert = true;
    ["#menuPanel", "#seedPanel", "#favoritesPanel"].forEach(panel => { $(panel).hidden = panel !== id; });
  }

  function hideMenu() {
    if (debug) $(".column-left .controls").prepend($("#tuneButton"));
    overlay.classList.add("hidden");
    $(".column-left").inert = $(".column-right").inert = false;
  }

  // Shows the menu for the current phase.
  function showMenu() {
    const title = $("#title");
    const finished = phase === "won" || phase === "lost";
    title.className = `title ${phase}`;
    if (phase === "ready") {
      title.textContent = "Neon Marble";
    } else {
      title.textContent = { paused: "PAUSED", won: "SECTOR CLEAR", lost: "RUN TERMINATED" }[phase];
    }
    $("#copy").textContent = phase === "ready"
      ? "Sync all three uplinks and reach the exit.\nSteer with arrow keys, WASD, or drag."
      : finished ? `Score ${score}` : "";
    $("#copy").hidden = phase === "paused";

    $("#menuSeed").textContent = level.seed;
    updateStar($("#favoriteButton"), level.seed);

    $("#primaryButton").textContent = phase === "ready" ? "JACK IN" : phase === "paused" ? "RESUME" : "NEW LAYOUT";
    $("#shuffleButton").hidden = phase !== "ready";
    $("#restartButton").hidden = phase === "ready";
    $("#restartButton").textContent = phase === "paused" ? "REBOOT" : "REPLAY THIS ONE";
    $("#newLayoutButton").hidden = phase !== "paused";
    $("#enterSeedButton").hidden = phase === "paused";
    $("#favoritesButton").hidden = phase === "paused";
    showPanel("#menuPanel");
  }

  function updateHud() {
    const collected = checkpoints.filter(checkpoint => checkpoint.collected).length;
    const pips = (filled, total, on, off) => on.repeat(filled) + off.repeat(total - filled);
    $("#time").textContent = timeRemaining.toFixed(1);
    $("#timeBar").style.transform = `scaleX(${timeRemaining / RUN_TIME})`;
    $("#timeBlock").classList.toggle("low", timeRemaining <= LOW_TIME);
    $("#score").textContent = String(score);
    $("#seed").textContent = level.seed;
    $("#uplinks").textContent = pips(collected, 3, "⬢", "⬡");
    $("#uplinks").setAttribute("aria-label", `${collected} of 3`);
    $("#lives").textContent = pips(lives, 3, "◆", "◇");
    $("#lives").setAttribute("aria-label", String(lives));
  }

  // MARK: Run

  function startRun() {
    resetState();
    phase = "playing";
    $(".game-shell").classList.remove("ready");
    hideMenu();
    document.activeElement?.blur();
    setMessage("LINK ESTABLISHED");
  }

  function showReady(message) {
    phase = "ready";
    setMessage(message);
    showMenu();
  }

  function pause() {
    if (phase !== "playing") return;
    keys.clear();
    releasePointer();
    phase = "paused";
    showMenu();
  }

  function finish(won) {
    phase = won ? "won" : "lost";
    setMessage(won ? "SECTOR CLEARED" : "SIGNAL LOST");
    updateHud();
    showMenu();
  }

  function respawn() {
    pull = noPull;
    ball = { x: spawn.x, y: spawn.y, vx: 0, vy: 0 };
  }

  function hitWall(wall) {
    const closestX = Math.max(wall.x, Math.min(ball.x, wall.x + wall.width));
    const closestY = Math.max(wall.y, Math.min(ball.y, wall.y + wall.height));
    let dx = ball.x - closestX;
    let dy = ball.y - closestY;
    const distanceSquared = dx * dx + dy * dy;
    if (distanceSquared >= BALL_RADIUS * BALL_RADIUS) return;

    let push = BALL_RADIUS - Math.sqrt(distanceSquared);
    if (distanceSquared === 0) {
      // The center is inside the wall: leave by the nearest side.
      const sides = [
        [ball.x - wall.x, -1, 0],
        [wall.x + wall.width - ball.x, 1, 0],
        [ball.y - wall.y, 0, -1],
        [wall.y + wall.height - ball.y, 0, 1]
      ];
      const [depth, sideX, sideY] = sides.reduce((best, side) => (side[0] < best[0] ? side : best));
      dx = sideX;
      dy = sideY;
      push = depth + BALL_RADIUS;
    }

    const distance = Math.hypot(dx, dy);
    const nx = dx / distance;
    const ny = dy / distance;
    ball.x += nx * push;
    ball.y += ny * push;

    const velocityAlongNormal = ball.vx * nx + ball.vy * ny;
    if (velocityAlongNormal < 0) {
      ball.vx -= (1 + tuning.bounce / 100) * velocityAlongNormal * nx;
      ball.vy -= (1 + tuning.bounce / 100) * velocityAlongNormal * ny;
    }
  }

  const touches = (target, radius) => Math.hypot(ball.x - target.x, ball.y - target.y) < radius + BALL_RADIUS;
  const allCollected = () => checkpoints.every(checkpoint => checkpoint.collected);

  function collectCheckpoint(checkpoint) {
    checkpoint.collected = true;
    spawn = { x: checkpoint.x, y: checkpoint.y };
    score += 500;
    burst(checkpoint, "amber");
    if (allCollected()) {
      burst(level.exit, "cyan");
      setMessage("EXIT UNLOCKED");
    } else {
      setMessage(`UPLINK ${checkpoint.name} SYNCED`);
    }
  }

  function hitHazard() {
    if (hazardCooldown > 0) return;
    hazardCooldown = 1;
    lives -= 1;
    timeRemaining = Math.max(0, timeRemaining - 3);
    score = Math.max(0, score - 100);
    setMessage("IMPACT // RESETTING");
    burst(ball, "magenta");
    if (lives <= 0) {
      finish(false);
    } else {
      respawn();
    }
  }

  function getInput() {
    if (gyroActive) return NeonPhysics.analog(gyroInput, 1, tuning);
    if (pointerActive) return NeonPhysics.analog(pointerInput, 0.55, tuning);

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
    if (messageTimer === 0) setMessage(allCollected() ? "EXIT UNLOCKED" : "UPLINK ACTIVE", 0);

    if (timeRemaining <= 0) {
      timeRemaining = 0;
      finish(false);
      return;
    }

    const input = getInput();
    const previous = { x: ball.x, y: ball.y };
    // Bound travel between collision checks even with high acceleration and no drag.
    const speed = Math.hypot(ball.vx, ball.vy);
    const steps = Math.max(1, Math.ceil((speed + 100) * delta / BALL_RADIUS));
    for (let i = 0; i < steps; i++) {
      pull = hazardCooldown > 0 ? noPull : NeonPhysics.attraction(ball, level, tuning);
      NeonPhysics.advance(ball, input, pull, tuning, delta / steps);
      walls.forEach(hitWall);
      if (hazardCooldown <= 0 && hazards.some(h => touches(h, h.radius * NeonLevel.HAZARD_HIT_SCALE))) {
        hitHazard();
        updateHud();
        return;
      }
      checkpoints.forEach(checkpoint => {
        if (!checkpoint.collected && touches(checkpoint, UPLINK_RADIUS)) collectCheckpoint(checkpoint);
      });
      if (allCollected() && touches(level.exit, EXIT_RADIUS)) {
        score += Math.ceil(timeRemaining) * 100;
        finish(true);
        return;
      }
    }

    marble.roll(ball.x - previous.x, ball.y - previous.y);
    if (Math.hypot(ball.vx, ball.vy) > 40) trail.push({ x: ball.x, y: ball.y, life: 1 });

    updateHud();
  }

  // MARK: Drawing

  function burst(point, color) {
    waves.push({ x: point.x, y: point.y, color, age: 0 });
    for (let index = 0; index < 45; index += 1) {
      const angle = Math.random() * TAU;
      const speed = 130 + Math.random() * 160;
      sparks.push({ x: point.x, y: point.y, vx: Math.cos(angle) * speed, vy: Math.sin(angle) * speed, color, life: 1 });
    }
  }

  function updateEffects(delta) {
    if (phase === "paused") return;
    clock += delta;
    trail.forEach(dot => { dot.life -= delta / 0.45; });
    trail = trail.filter(dot => dot.life > 0);
    sparks.forEach(spark => {
      spark.x += spark.vx * delta;
      spark.y += spark.vy * delta;
      spark.life -= delta / 0.6;
    });
    sparks = sparks.filter(spark => spark.life > 0);
    waves.forEach(wave => { wave.age += delta / 0.45; });
    waves = waves.filter(wave => wave.age < 1);
    checkpoints.forEach(checkpoint => {
      if (checkpoint.collected) checkpoint.fade = Math.min(1, checkpoint.fade + delta / 0.2);
    });
  }

  function drawSprite(sprite, x, y, { rotation = 0, alpha = 1, radius = sprite.radius, add = false } = {}) {
    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(rotation);
    ctx.globalAlpha = Math.max(0, alpha);
    if (add) ctx.globalCompositeOperation = "lighter";
    ctx.drawImage(sprite.image, -radius, -radius, radius * 2, radius * 2);
    ctx.restore();
  }

  function drawLabel(text, x, y, size, alpha = 1, color = "#fff") {
    ctx.save();
    ctx.globalAlpha = alpha;
    ctx.fillStyle = color;
    ctx.font = `bold ${size}px Menlo, Consolas, monospace`;
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.fillText(text, x, y);
    ctx.restore();
  }

  function draw() {
    ctx.setTransform(canvas.width / WIDTH, 0, 0, canvas.height / HEIGHT, 0, 0);
    ctx.drawImage(arenaImage, 0, 0, WIDTH, HEIGHT);
    drawSprite(art.spawnRing, level.spawn.x, level.spawn.y, { alpha: 0.72 });

    if (tuner?.showZones && tuning.pull > 0) {
      ctx.save();
      ctx.strokeStyle = "#ff71b799";
      ctx.lineWidth = 2;
      ctx.setLineDash([6, 6]);
      for (const hazard of hazards) {
        ctx.beginPath();
        ctx.arc(hazard.x, hazard.y, tuning.reach, 0, TAU);
        ctx.stroke();
      }
      ctx.restore();
    }

    const pulse = period => 0.5 + 0.5 * Math.sin(clock * TAU / period);

    checkpoints.forEach(checkpoint => {
      if (checkpoint.fade >= 1) return;
      const alpha = 1 - checkpoint.fade;
      const grow = 1 + checkpoint.fade * 0.6;
      const { x, y } = checkpoint;
      drawSprite(art.amberGlow, x, y, { radius: 60, alpha: alpha * (0.25 + 0.35 * pulse(1.4)), add: true });
      drawSprite(art.pad, x, y, { radius: art.pad.radius * grow, alpha });
      drawSprite(art.padRing, x, y, { radius: art.padRing.radius * grow, alpha, rotation: -clock * TAU / 6 });
      drawLabel(checkpoint.name, x, y + 1, 20, alpha);
    });

    const unlocked = allCollected();
    const exitAlpha = unlocked ? 1 : 0.62;
    const exitScale = unlocked ? 1 + 0.1 * pulse(0.9) : 1;
    const { x: exitX, y: exitY } = level.exit;
    drawSprite(art.cyanGlow, exitX, exitY, { radius: 90 * exitScale, alpha: exitAlpha * 0.6, add: true });
    drawSprite(art.exitVortex, exitX, exitY, {
      radius: art.exitVortex.radius * exitScale, alpha: exitAlpha, rotation: -clock * TAU / 3
    });
    drawSprite(art.exitRing, exitX, exitY, {
      radius: art.exitRing.radius * exitScale, alpha: exitAlpha, rotation: clock * TAU / 8
    });
    if (unlocked) drawLabel("EXIT", exitX, exitY + 1, 16);
    else drawSprite(NeonArt.lock, exitX, exitY);

    hazards.forEach((hazard, index) => {
      const { x, y, radius } = hazard;
      const strength = 0.3 + 0.4 * (0.5 + 0.5 * Math.sin(clock * TAU / 1.1 + index));
      drawSprite(art.magentaGlow, x, y, { radius: radius * 2.3, alpha: strength, add: true });
      drawSprite(hazard.vortex, x, y, { rotation: -clock * TAU / 1.8 });
      drawSprite(hazard.saw, x, y, { rotation: clock * TAU / 5 });
    });

    waves.forEach(wave => {
      drawSprite(art[`${wave.color}Wave`], wave.x, wave.y, { radius: 20 + 80 * wave.age, alpha: 1 - wave.age, add: true });
    });
    trail.forEach(dot => {
      drawSprite(art.cyanGlow, dot.x, dot.y, { radius: 4 + 12 * dot.life, alpha: dot.life * 0.3, add: true });
    });
    sparks.forEach(spark => {
      drawSprite(art[`${spark.color}Glow`], spark.x, spark.y, { radius: 7, alpha: spark.life, add: true });
    });

    drawSprite(art.cyanGlow, ball.x, ball.y, { radius: 65, alpha: 0.8, add: true });
    drawSprite(NeonArt.shadow, ball.x + 3, ball.y + 6);
    ctx.drawImage(marble.canvas, ball.x - 19, ball.y - 19, 38, 38);
  }

  function resizeCanvas() {
    const rect = canvas.getBoundingClientRect();
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = Math.max(1, Math.round(rect.width * dpr));
    canvas.height = Math.max(1, Math.round(rect.height * dpr));
  }

  function frame(timestamp) {
    const delta = lastTime ? Math.min((timestamp - lastTime) / 1000, 0.033) : 0;
    lastTime = timestamp;
    update(delta);
    tuner?.sample(timestamp, ball, pull);
    updateEffects(delta);
    draw();
    requestAnimationFrame(frame);
  }

  // MARK: Controls

  function resume() {
    if (phase !== "paused") return;
    phase = "playing";
    hideMenu();
    document.activeElement?.blur();
    setMessage("LINK RESTORED");
  }

  $("#primaryButton").addEventListener("click", () => {
    if (phase === "paused") return resume();
    if (phase !== "ready") loadLevel(NeonLevel.randomSeed());
    startRun();
  });
  $("#restartButton").addEventListener("click", startRun);
  $("#newLayoutButton").addEventListener("click", () => {
    loadLevel(NeonLevel.randomSeed());
    startRun();
  });
  $("#shuffleButton").addEventListener("click", () => {
    loadLevel(NeonLevel.randomSeed());
    showReady("LAYOUT LOADED");
  });
  $("#favoriteButton").addEventListener("click", event => {
    toggleFavorite(level.seed);
    updateStar(event.currentTarget, level.seed);
  });
  $("#favoritesButton").addEventListener("click", () => {
    buildFavorites();
    showPanel("#favoritesPanel");
  });
  $("#favoritesClose").addEventListener("click", showMenu);
  $("#enterSeedButton").addEventListener("click", () => {
    $("#seedInput").value = "";
    showPanel("#seedPanel");
    $("#seedInput").focus();
  });
  $("#seedCancel").addEventListener("click", showMenu);
  $("#seedPanel").addEventListener("submit", event => {
    event.preventDefault();
    const seed = NeonLevel.normalizedSeed($("#seedInput").value);
    if (!seed) return;
    $("#seedInput").blur();
    loadLevel(seed);
    showReady("LAYOUT LOADED");
  });

  $("#pauseButton").addEventListener("click", pause);
  $("#calibrateButton").addEventListener("click", () => {
    if (phase !== "playing") return;
    if (gyroActive) gyroNeutral = null;
    pointerActive = false;
    pointerInput = { x: 0, y: 0 };
    ball.vx = 0;
    ball.vy = 0;
    setMessage("NEUTRAL POSITION SET");
  });

  const steeringKeys = ["ArrowLeft", "ArrowRight", "ArrowUp", "ArrowDown", "KeyA", "KeyD", "KeyW", "KeyS"];
  window.addEventListener("keydown", event => {
    // Leave typing and browser shortcuts alone.
    if (phase !== "playing" || event.metaKey || event.ctrlKey || event.altKey) return;
    if (!steeringKeys.includes(event.code)) return;
    if (event.target instanceof HTMLInputElement && event.target.type === "range") {
      if (event.code.startsWith("Arrow")) return;
      event.target.blur();
    }
    event.preventDefault();
    keys.add(event.code);
  });
  window.addEventListener("keyup", event => keys.delete(event.code));
  // Keys released while the window is in the background never send keyup.
  window.addEventListener("blur", () => keys.clear());

  function steerToward(event) {
    const rect = canvas.getBoundingClientRect();
    const clamp = value => Math.max(-0.55, Math.min(0.55, value));
    pointerInput = {
      x: clamp((event.clientX - rect.left) / rect.width * 2 - 1),
      y: clamp((event.clientY - rect.top) / rect.height * 2 - 1)
    };
  }
  function releasePointer() {
    pointerActive = false;
    pointerInput = { x: 0, y: 0 };
  }
  canvas.addEventListener("pointerdown", event => {
    if (phase !== "playing" || gyroActive) return;
    pointerActive = true;
    canvas.setPointerCapture(event.pointerId);
    steerToward(event);
  });
  canvas.addEventListener("pointermove", event => {
    if (pointerActive && !gyroActive) steerToward(event);
  });
  canvas.addEventListener("pointerup", releasePointer);
  canvas.addEventListener("pointercancel", releasePointer);

  function handleOrientation(event) {
    if (event.gamma == null || event.beta == null) return;
    if (!gyroActive) {
      // Only take over from the other controls once real readings arrive.
      clearTimeout(gyroTimeout);
      gyroActive = true;
      setMessage("TILT ONLINE");
    }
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

  function disableMotion(message) {
    clearTimeout(gyroTimeout);
    window.removeEventListener("deviceorientation", handleOrientation);
    gyroActive = false;
    gyroInput = { x: 0, y: 0 };
    setMessage(message);
  }

  async function toggleMotion() {
    if (gyroActive) {
      disableMotion("GYRO OFF");
      return;
    }
    try {
      if (typeof DeviceOrientationEvent.requestPermission === "function") {
        const permission = await DeviceOrientationEvent.requestPermission();
        if (permission !== "granted") throw new Error("Motion permission denied");
      }
      gyroNeutral = null;
      setMessage("FINDING GYRO");
      window.addEventListener("deviceorientation", handleOrientation);
      clearTimeout(gyroTimeout);
      gyroTimeout = setTimeout(() => disableMotion("GYRO UNAVAILABLE"), 1000);
    } catch {
      disableMotion("GYRO UNAVAILABLE");
    }
  }
  $("#motionButton").hidden = typeof DeviceOrientationEvent === "undefined";
  $("#motionButton").addEventListener("click", toggleMotion);

  new ResizeObserver(() => {
    resizeCanvas();
    draw();
  }).observe(canvas);

  if (debug) {
    tuner = createTuner(tuning, {
      pause: () => {
        if (phase !== "playing") return false;
        pause();
        return true;
      },
      resume,
      restart: startRun
    });
  }
  loadLevel(NeonLevel.randomSeed());
  resizeCanvas();
  showMenu();
  requestAnimationFrame(frame);
})();
