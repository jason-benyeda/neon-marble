// The panel and its saved settings are opt-in. Regular play never reads them.
function createTuner(settings, { pause, resume, restart }) {
  const storageKey = "neon-marble-debug-v1";
  const panel = document.querySelector("#tuner");
  const toggle = document.querySelector("#tuneButton");
  const compact = matchMedia("(max-width: 1079px), (max-height: 519px), (orientation: portrait)");
  const fields = [
    ["acceleration", "Acceleration", 25, 200, 5],
    ["sensitivity", "Sensitivity", 25, 250, 5],
    ["deadZone", "Dead zone", 0, 40, 1],
    ["damping", "Rolling resistance", 0, 200, 5],
    ["bounce", "Wall bounce", 0, 80, 1],
    ["jumpStrength", "Jump strength", 50, 150, 5],
    ["pull", "Vortex pull", 0, 40, 1],
    ["reach", "Pull radius", 55, 200, 5, " pt"]
  ];

  let saved;
  try { saved = JSON.parse(localStorage.getItem(storageKey)); } catch { /* Session only. */ }
  function save() {
    try { localStorage.setItem(storageKey, JSON.stringify(settings)); }
    catch { panel.querySelector("footer").textContent = "Settings last for this session only."; }
  }

  const sections = panel.querySelectorAll(".sliders");
  const refresh = fields.map(([key, title, min, max, step, unit = "%"], index) => {
    const label = document.createElement("label");
    const value = document.createElement("span");
    const slider = document.createElement("input");
    Object.assign(slider, { type: "range", min, max, step, name: key });
    slider.setAttribute("aria-label", title);
    label.append(title, value, slider);
    sections[index < 3 ? 0 : index < 6 ? 1 : 2].append(label);
    const render = () => {
      slider.value = settings[key];
      value.textContent = slider.value + unit;
      slider.setAttribute("aria-valuetext", value.textContent);
      slider.style.setProperty("--fill", ((slider.valueAsNumber - min) / (max - min) * 100) + "%");
    };
    if (Number.isFinite(saved?.[key])) {
      slider.value = saved[key]; // The browser clamps and snaps to step.
      settings[key] = slider.valueAsNumber;
    }
    slider.addEventListener("input", () => {
      settings[key] = slider.valueAsNumber;
      render();
      save();
    });
    // Click/drag should hand the arrow keys back to the game. Tab focus keeps keyboard sliders usable.
    slider.addEventListener("pointerup", () => slider.blur());
    render();
    return render;
  });

  let wasPlaying = false;
  function open() {
    if (compact.matches) {
      wasPlaying = pause();
      panel.showModal();
      panel.scrollTop = 0;
    } else {
      panel.show();
      document.body.classList.add("docked");
    }
    toggle.hidden = true;
  }

  function close() {
    panel.close();
    document.body.classList.remove("docked");
    toggle.hidden = false;
    if (wasPlaying) resume();
    wasPlaying = false;
  }

  toggle.hidden = false;
  toggle.addEventListener("click", open);
  panel.querySelector("#closeTuner").addEventListener("click", close);
  panel.addEventListener("cancel", event => { event.preventDefault(); close(); });
  panel.querySelector("#resetTuning").addEventListener("click", () => {
    Object.assign(settings, NeonPhysics.defaults);
    refresh.forEach(render => render());
    save();
  });
  panel.querySelector("#retrySeed").addEventListener("click", () => {
    wasPlaying = false;
    if (compact.matches) close();
    restart();
  });
  compact.addEventListener("change", () => {
    if (panel.open) close();
    if (!compact.matches) open();
  });
  if (!compact.matches) open();

  const speed = panel.querySelector("#speed");
  const pull = panel.querySelector("#force");
  const zones = panel.querySelector("#zones");
  let lastSample = -Infinity;
  return {
    get showZones() { return zones.checked; },
    sample(time, ball, force) {
      if (!panel.open || time - lastSample < 100) return;
      lastSample = time;
      speed.textContent = Math.round(Math.hypot(ball.vx, ball.vy));
      pull.textContent = (100 * Math.hypot(force.x, force.y)).toFixed(1) + "%";
    }
  };
}
