(() => {
  "use strict";

  const $ = selector => document.querySelector(selector);
  const canvas = $("#arena");
  const board = new NeonBoard(canvas);
  const tilt = { x: 0, y: 0 };
  const overlay = $("#overlay");
  const tuning = { ...NeonPhysics.defaults };
  const debug = new URLSearchParams(location.search).get("debug") === "1";
  const noPull = { x: 0, y: 0 };
  let pull = noPull;
  let tuner;

  const BALL_RADIUS = NeonLevel.MARBLE_RADIUS;
  const UPLINK_RADIUS = 20;
  const EXIT_RADIUS = 35;
  const RUN_TIME = 75;
  const LOW_TIME = 15;
  const FAVORITES_KEY = "neon-marble-favorites";
  const TAU = Math.PI * 2;

  const keys = new Set();

  // Layout
  let level;
  let hazards = [];
  let checkpoints = [];

  // Run
  let phase = "ready";
  let ball;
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
  // MARK: Layouts and favorites

  function loadLevel(seed) {
    level = NeonLevel.generate(seed);

    checkpoints = level.uplinks.map((point, index) => ({ ...point, name: "ABC"[index], collected: false }));
    hazards = level.hazards;
    board.load(level);
    resetState();
  }

  function resetState() {
    timeRemaining = RUN_TIME;
    score = 0;
    lives = 3;
    hazardCooldown = 0;
    spawn = { ...level.spawn };
    checkpoints.forEach(checkpoint => { checkpoint.collected = false; });
    releasePointer();
    keys.clear();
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
      ? "Sync three uplinks. Reach the exit.\nTilt, drag, or use WASD / arrows to roll.\nTap or press Space to jump."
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
    tilt.x = tilt.y = 0;
    ball = NeonPhysics.createBall(spawn);
    trail = [];
  }

  function jump() {
    if (phase !== "playing" || !NeonPhysics.jump(ball, tuning)) return;
    waves.push({ ...ball, color: "cyan", age: 0 });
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
    const wasGrounded = ball.grounded;
    // Bound travel between collision checks even with high acceleration and no drag.
    const speed = Math.hypot(ball.vx, ball.vy, ball.vz);
    const steps = Math.max(1, Math.ceil(delta * 120), Math.ceil((speed + 120) * delta / (BALL_RADIUS * 0.6)));
    for (let i = 0; i < steps; i++) {
      pull = NeonPhysics.step(ball, tilt, input, level, tuning, delta / steps, hazardCooldown > 0);
      if (ball.z > 8) continue;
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

    if (!wasGrounded && ball.grounded) waves.push({ ...ball, color: "cyan", age: 0 });
    if (Math.hypot(ball.vx, ball.vy) > 40) trail.push({ x: ball.x, y: ball.y, z: ball.z, life: 1 });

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
  }

  function draw(delta = 0) {
    board.render({
      ball, tilt, checkpoints, clock, delta, phase, waves, sparks, trail,
      range: tuner?.showZones && tuning.pull ? tuning.reach : 0,
      unlocked: allCollected()
    });
  }

  function resizeCanvas() {
    board.resize();
  }

  function frame(timestamp) {
    const delta = lastTime ? Math.min((timestamp - lastTime) / 1000, 0.033) : 0;
    lastTime = timestamp;
    update(delta);
    tuner?.sample(timestamp, ball, pull);
    updateEffects(delta);
    draw(delta);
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
    releasePointer();
    tilt.x = tilt.y = 0;
    ball.vx = 0;
    ball.vy = 0;
    setMessage("NEUTRAL POSITION SET");
  });

  // Mouse clicks should return Space to the game. Tab navigation still operates controls.
  document.addEventListener("click", event => {
    if (phase === "playing" && event.detail) event.target.closest("button")?.blur();
  });
  const steeringKeys = ["ArrowLeft", "ArrowRight", "ArrowUp", "ArrowDown", "KeyA", "KeyD", "KeyW", "KeyS"];
  window.addEventListener("keydown", event => {
    // Leave typing and browser shortcuts alone.
    if (phase !== "playing" || event.metaKey || event.ctrlKey || event.altKey) return;
    if (event.code === "Space") {
      if (event.target.closest?.("button, input, textarea, [contenteditable]")) return;
      event.preventDefault();
      if (!event.repeat) jump();
      return;
    }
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
  window.addEventListener("blur", () => { keys.clear(); releasePointer(); });

  function steerToward(event) {
    const rect = canvas.getBoundingClientRect();
    const clamp = value => Math.max(-0.55, Math.min(0.55, value));
    pointerInput = {
      x: clamp((event.clientX - rect.left) / rect.width * 2 - 1),
      y: clamp((event.clientY - rect.top) / rect.height * 2 - 1)
    };
  }
  // A second finger can jump while the first keeps steering.
  const contacts = new Map();
  let driver = null;
  function releasePointer() {
    contacts.clear();
    driver = null;
    pointerActive = false;
    pointerInput = { x: 0, y: 0 };
  }
  const playArea = $(".game-shell");
  playArea.addEventListener("pointerdown", event => {
    if (phase !== "playing" || event.button !== 0 || event.target.closest("button, input, #overlay")) return;
    document.activeElement?.blur();
    playArea.setPointerCapture(event.pointerId);
    contacts.set(event.pointerId, { x: event.clientX, y: event.clientY, time: event.timeStamp, moved: false });
  });
  function trackPointer(event) {
    const start = contacts.get(event.pointerId);
    if (!start) return;
    if (Math.hypot(event.clientX - start.x, event.clientY - start.y) > 8) start.moved = true;
    if (start.moved && driver === null && !gyroActive) driver = event.pointerId;
    if (driver === event.pointerId && !gyroActive) {
      pointerActive = true;
      steerToward(event);
    }
  }
  function endPointer(event) {
    const start = contacts.get(event.pointerId);
    if (!start) return;
    if (event.type === "pointerup") {
      trackPointer(event);
      if (!start.moved && event.timeStamp - start.time < 350) jump();
    }
    contacts.delete(event.pointerId);
    if (driver === event.pointerId) {
      driver = null;
      pointerActive = false;
    }
  }
  playArea.addEventListener("pointermove", trackPointer);
  playArea.addEventListener("pointerup", endPointer);
  playArea.addEventListener("pointercancel", endPointer);
  playArea.addEventListener("lostpointercapture", endPointer);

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
