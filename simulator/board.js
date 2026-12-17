// Board axes are X right, Y up, Z toward the player. All units are maze points.
class NeonBoard {
  constructor(canvas) {
    this.gl = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
    this.gl.shadowMap.enabled = true;
    this.gl.shadowMap.type = THREE.PCFSoftShadowMap;
    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(31, 4 / 3, 5, 5000);
    this.scene.add(new THREE.HemisphereLight(0xafcfff, 0x884dff, 1.65));
    const key = new THREE.DirectionalLight(0xf4feff, 2.8);
    key.position.set(-420, 920, -400);
    Object.assign(key.shadow.camera, { left: -740, right: 740, top: 740, bottom: -740, near: 50, far: 2100 });
    key.shadow.mapSize.set(1024, 1024);
    key.shadow.normalBias = 1;
    key.castShadow = true;
    this.scene.add(key);
    const rim = new THREE.DirectionalLight(0xb955ff, 2.3);
    rim.position.set(0.7, 0.3, 0.4);
    this.scene.add(rim);
    this.target = new THREE.Vector3();
    this.up = new THREE.Vector3(0, 1, 0);
    this.intro = 1;
    this.resize();
  }

  resize() {
    const { clientWidth, clientHeight } = this.gl.domElement;
    if (!clientWidth || !clientHeight) return;
    this.gl.setPixelRatio(Math.min(devicePixelRatio, 2));
    this.gl.setSize(clientWidth, clientHeight, false);
    this.camera.aspect = clientWidth / clientHeight;
    this.camera.updateProjectionMatrix();
  }

  // Dispose textures too: shuffling repeatedly must not retain the previous decks.
  clear() {
    if (!this.board) return;
    const resources = new Set();
    this.board.traverse(node => {
      if (node.geometry) resources.add(node.geometry);
      if (node.material) {
        resources.add(node.material);
        if (node.material.map) resources.add(node.material.map);
      }
    });
    resources.forEach(resource => resource.dispose());
    this.scene.remove(this.board);
  }

  load(level) {
    this.clear();
    const T = THREE;
    const board = this.board = new T.Group();
    this.scene.add(board);
    const metal = color => new T.MeshPhongMaterial({ color, specular: 0x465d91, shininess: 45 });
    const lit = color => new T.MeshBasicMaterial({ color });
    const navy = metal(0x172751), steel = metal(0x364b78), dark = metal(0x080e24);
    const cyan = lit(0x34edff), violet = lit(0xa579ff), white = lit(0xccffff);
    const mesh = (parent, geometry, material, x, y, z) => {
      const node = new T.Mesh(geometry, material);
      node.position.set(x, y, z);
      parent.add(node);
      return node;
    };
    const cube = new T.BoxGeometry();
    const box = (x, y, z, width, height, depth, material) => {
      const node = mesh(board, cube, material, x, y, z);
      node.scale.set(width, height, depth);
      return node;
    };
    const texture = canvas => {
      const map = new T.CanvasTexture(canvas);
      map.colorSpace = T.SRGBColorSpace;
      map.anisotropy = Math.min(4, this.gl.capabilities.getMaxAnisotropy());
      return map;
    };
    const plane = new T.PlaneGeometry();
    const decal = (parent, sprite, height, width = sprite.radius * 2, additive = false) => {
      const material = new T.MeshBasicMaterial({
        map: texture(sprite.image), transparent: true, depthWrite: false,
        blending: additive ? T.AdditiveBlending : T.NormalBlending
      });
      const node = mesh(parent, plane, material, 0, height, 0);
      node.rotation.x = -Math.PI / 2;
      node.scale.set(width, width, 1);
      node.renderOrder = height;
      return node;
    };
    const groupAt = point => {
      const group = new T.Group();
      group.position.set(point.x - 512, 0, point.y - 384);
      board.add(group);
      return group;
    };
    // Floating chassis, luminous edge gaskets, a satin hex deck and inset rails.
    box(0, -29, 0, 1006, 26, 750, dark);
    box(0, -18, 0, 1016, 4, 760, violet);
    box(0, -9, 0, 1024, 16, 768, navy);
    const deck = mesh(board, plane, new T.MeshPhongMaterial({
      map: texture(NeonArt.floor(level)), specular: 0x060919, shininess: 42
    }), 0, 0, 0);
    deck.rotation.x = -Math.PI / 2;
    deck.scale.set(1024, 768, 1);
    deck.receiveShadow = true;
    const rail = (x, z, width, depth, outer = false) => {
      const h = outer ? 24 : NeonPhysics.railHeight;
      const horizontal = width > depth;
      const layer = (y, thickness, inset, material) =>
        box(x, y, z, width - inset, thickness, depth - inset, material);
      layer(3, 6, 0, dark);
      layer(7, 2, 1, outer ? violet : cyan);
      layer(h / 2 + 2, h - 10, 0, navy).castShadow = true;
      layer(h - 1.5, 3, 2, steel);
      layer(h + 0.2, 0.6, 7, dark);
      const strip = (y, breadth, material) =>
        box(x, y, z, horizontal ? width - 12 : breadth, 1.2, horizontal ? breadth : depth - 12, material);
      strip(h + 1, 8, outer ? violet : cyan);
      strip(h + 1.7, 3, white);
    };
    for (const side of [-1, 1]) {
      rail(0, side * 350, 956, 22, true);
      rail(side * 478, 0, 22, 722, true);
      for (let i = -10; i <= 10; i++) {
        box(i * 40, 2, side * 373, i % 5 === 0 ? 18 : 5, 2, 4, i % 5 === 0 ? cyan : steel);
      }
      for (const x of [-495, 495]) {
        box(x, 5, side * 366, 28, 12, 28, steel);
        box(x, 12, side * 366, 14, 2, 14, violet);
      }
    }
    level.walls.forEach(wall => rail(wall.x + wall.width / 2 - 512, wall.y + wall.height / 2 - 384, wall.width, wall.height));

    const glow = (group, color, width) => decal(group, NeonArt.glow(color), 0.65, width, true);
    const text = (group, title, width, y) => {
      const canvas = document.createElement("canvas");
      canvas.width = canvas.height = 128;
      const ctx = canvas.getContext("2d");
      ctx.font = "900 " + (title.length > 1 ? 43 : 92) + "px monospace";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      ctx.fillStyle = "white";
      ctx.fillText(title, 64, 68);
      return decal(group, { image: canvas }, y, width);
    };
    this.pads = level.uplinks.map((point, i) => {
      const group = groupAt(point);
      glow(group, NeonArt.AMBER, 142);
      const base = mesh(group, new T.CylinderGeometry(24, 27, 9, 6), metal(0xd17212), 0, 5, 0);
      base.rotation.y = Math.PI / 6;
      base.castShadow = true;
      decal(group, NeonArt.uplinkPad(25, NeonArt.AMBER), 10);
      text(group, "ABC"[i], 32, 10.5);
      const ring = decal(group, NeonArt.segmentedRing(32, NeonArt.AMBER, 3, 3), 12);
      return { group, ring };
    });
    const danger = lit(0xff2468);
    this.pits = level.hazards.map(hazard => {
      const group = groupAt(hazard), radius = hazard.radius;
      const aura = glow(group, NeonArt.MAGENTA, radius * 5);
      mesh(group, new T.CylinderGeometry(radius, radius + 3, 4, 40), dark, 0, 2, 0);
      const vortex = decal(group, NeonArt.vortex(radius, NeonArt.MAGENTA, 5), 4.5);
      const teeth = decal(group, NeonArt.sawRing(radius, NeonArt.MAGENTA), 6);
      const lip = mesh(group, new T.TorusGeometry(radius - 5, 1.8, 8, 48), danger, 0, 6, 0);
      lip.rotation.x = Math.PI / 2;
      const range = decal(group, NeonArt.segmentedRing(100, NeonArt.MAGENTA, 56, 1.4), 1.2);
      return { aura, vortex, teeth, range };
    });
    const portal = groupAt(level.exit);
    glow(portal, NeonArt.CYAN, 168);
    mesh(portal, new T.CylinderGeometry(36, 40, 5, 48), navy, 0, 3, 0);
    this.portal = decal(portal, NeonArt.vortex(34, NeonArt.CYAN, 7), 6);
    this.lock = decal(portal, NeonArt.lock, 8);
    this.exitText = text(portal, "EXIT", 56, 8);
    this.exitRing = decal(portal, NeonArt.segmentedRing(40, NeonArt.CYAN, 8, 5), 10);
    decal(groupAt(level.spawn), NeonArt.segmentedRing(29, NeonArt.CYAN, 4, 2.5), 1);

    // Local normal gives the rolling inlay. Reflections remain in view space.
    this.marble = mesh(board, new T.SphereGeometry(17, 48, 32), new T.ShaderMaterial({
      vertexShader: `
        varying vec3 localN, viewN;
        void main() {
          localN = normal;
          viewN = normalMatrix * normal;
          gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.);
        }`,
      fragmentShader: `
        varying vec3 localN, viewN;
        void main() {
          vec3 n=normalize(viewN), p=abs(normalize(localN));
          vec3 ray=reflect(vec3(0.,0.,-1.), n);
          float bands=1.-smoothstep(.055,.1,min(p.x,p.y));
          float pink=1.-smoothstep(.07,.14,p.z);
          float sky=smoothstep(-.12,.29,ray.y);
          vec3 color=mix(vec3(.055,.09,.27),vec3(.86,.94,1.),sky);
          color+=vec3(.25,.07,.43)*exp(-18.*pow(abs(ray.y+.5),2.));
          color=mix(color,vec3(.01,.83,1.),bands);
          color=mix(color,vec3(1.,.06,.54),pink);
          color+=vec3(.35,.9,1.)*pow(1.-max(n.z,0.),2.);
          color+=vec3(1.)*pow(max(0.,dot(n,normalize(vec3(-.4,.45,.82)))),38.);
          color+=vec3(.55)*smoothstep(.94,1.,ray.y);
          gl_FragColor=vec4(color,1.);
        }`
    }), 0, 17, 0);
    this.marble.castShadow = true;
    this.shadow = decal(board, NeonArt.shadow, 1.5, 54);
    this.spill = glow(board, NeonArt.CYAN, 106);
    this.light = new T.PointLight(0x3eefff, 5400, 150);
    board.add(this.light);
    this.palette = { cyan: 0x5cffff, magenta: 0xff308e, amber: 0xffbb33 };
    this.waves = [];
    // Reuse one GPU buffer for moving sparks and the flight trail.
    this.positions = new T.BufferAttribute(new Float32Array(512 * 3), 3);
    this.colors = new T.BufferAttribute(new Float32Array(512 * 3), 3);
    const particles = new T.BufferGeometry();
    particles.setAttribute("position", this.positions);
    particles.setAttribute("color", this.colors);
    this.points = new T.Points(particles, new T.PointsMaterial({
      map: texture(NeonArt.glow([255, 255, 255]).image), vertexColors: true,
      size: 46, blending: T.AdditiveBlending, transparent: true, depthWrite: false
    }));
    this.points.frustumCulled = false;
    board.add(this.points);
  }

  effects({ sparks, trail, waves }) {
    let count = 0;
    const tint = new THREE.Color();
    const particle = (p, y, color, alpha) => {
      if (count >= this.positions.count) return;
      tint.set(color).multiplyScalar(alpha);
      this.positions.setXYZ(count, p.x - 512, y, p.y - 384);
      this.colors.setXYZ(count++, tint.r, tint.g, tint.b);
    };
    for (const p of trail) particle(p, p.z + 12, this.palette.cyan, p.life * 0.38);
    for (const p of sparks) particle(p, 6 + p.life * (1 - p.life) * 128, this.palette[p.color], p.life);
    this.positions.needsUpdate = this.colors.needsUpdate = true;
    this.points.geometry.setDrawRange(0, count);
    while (this.waves.length < waves.length) {
      const ring = new THREE.Mesh(new THREE.RingGeometry(0.94, 1, 64),
        new THREE.MeshBasicMaterial({ transparent: true, depthWrite: false }));
      ring.rotation.x = -Math.PI / 2;
      this.waves.push(ring);
      this.board.add(ring);
    }
    this.waves.forEach((ring, index) => {
      const wave = waves[index];
      ring.visible = !!wave;
      if (!wave) return;
      ring.position.set(wave.x - 512, 2 + (wave.z || 0), wave.y - 384);
      ring.scale.setScalar(16 + wave.age * 75);
      ring.material.color.set(this.palette[wave.color]);
      ring.material.opacity = 1 - wave.age;
    });
  }

  render(state) {
    const { ball, tilt, phase, clock, delta, checkpoints, range, unlocked } = state;
    const x = ball.x - 512, z = ball.y - 384;
    const dt = phase === "paused" ? 0 : delta;
    this.board.quaternion.setFromUnitVectors(
      new THREE.Vector3(-tilt.x, Math.sqrt(Math.max(0, 1 - tilt.x ** 2 - tilt.y ** 2)), -tilt.y), this.up
    );
    this.marble.position.set(x, ball.z + 17, z);
    const speed = Math.hypot(ball.vx, ball.vy);
    if (speed > 0 && phase === "playing") {
      this.marble.rotateOnWorldAxis(new THREE.Vector3(ball.vy / speed, 0, -ball.vx / speed), speed * dt / 17);
    }
    this.light.position.set(x, ball.z + 36, z);
    this.shadow.position.set(x, 1.5, z);
    this.shadow.material.opacity = 1 / (1 + ball.z / 52);
    this.spill.position.set(x, 0.65, z);
    this.spill.material.opacity = 0.5 / (1 + ball.z / 38);
    this.pads.forEach(({ group, ring }, i) => {
      group.visible = !checkpoints[i].collected;
      ring.rotation.z = clock;
      ring.position.y = 14 + 3 * Math.sin(3 * clock + i);
    });
    this.pits.forEach((pit, i) => {
      pit.aura.material.opacity = 0.52 + 0.21 * Math.sin(clock * 4 + i);
      pit.vortex.rotation.z = clock * 3.5;
      pit.teeth.rotation.z = -clock * 1.1;
      pit.range.visible = range > 0;
      pit.range.scale.setScalar(range * 2.24);
    });
    this.lock.visible = !unlocked;
    this.exitText.visible = unlocked;
    this.portal.rotation.z = 2 * clock;
    this.exitRing.rotation.z = -clock;
    this.exitRing.material.opacity = unlocked ? 1 : 0.45;
    this.portal.material.opacity = unlocked ? 1 : 0.32;
    this.effects(state);

    // Orbit slightly during preview, then follow the ball without rotating the controls.
    this.intro = phase === "ready" ? 1 : this.intro * Math.exp(-dt * 4);
    const intro = this.intro;
    const focus = new THREE.Vector3(x * 0.075, 0, z * 0.09 + 32).applyQuaternion(this.board.quaternion);
    this.target.lerp(focus.multiplyScalar(1 - intro), 1 - Math.exp(-dt * 7));
    if (phase === "ready") this.target.set(0, 0, 0);
    const yaw = intro * (0.13 + 0.065 * Math.sin(clock * 0.45));
    const pitch = 0.48 + 0.22 * intro;
    const distance = 1650 + intro * 220;
    this.camera.position.set(Math.sin(yaw) * Math.sin(pitch), Math.cos(pitch), Math.cos(yaw) * Math.sin(pitch))
      .multiplyScalar(distance).add(this.target);
    this.camera.lookAt(this.target);
    this.gl.render(this.scene, this.camera);
  }
}
