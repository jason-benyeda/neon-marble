import SceneKit
import SwiftUI

@MainActor
final class GameScene {
    let world = SCNScene()
    let camera = SCNNode()
    private let board = SCNNode()
    private let marble = SCNNode()
    private var shadow = SCNNode()
    private var halo = SCNNode()
    private var lock = SCNNode()
    private var exitSign = SCNNode()
    private var pads = [SCNNode]()
    private var rotors = [(SCNNode, Float)]()
    private var level: Level
    private let motion: MotionController
    private unowned let events: GameViewModel
    private var ball: RollingBall
    private var spawn: CGPoint
    private var timeRemaining = 75.0
    private var score = 0
    private var lives = 3
    private var collected = Set<Int>()
    private var cooldown = 0.0
    private var hudTime = 0.0
    private var lastTime: TimeInterval?
    private var clock: Float = 0
    private var intro: Float = 1
    private var target = SIMD3<Float>.zero
    var pointerTilt: CGVector?
    var isPaused = false { didSet { lastTime = nil } }
    var playing: Bool { events.phase == .playing && !isPaused }
    var canDrag: Bool { playing && !motion.isStreaming }

    init(level: Level, motion: MotionController, events: GameViewModel) {
        self.level = level
        self.motion = motion
        self.events = events
        spawn = level.spawn
        ball = RollingBall(position: spawn)
        camera.camera = SCNCamera()
        camera.camera?.projectionDirection = .vertical
        camera.camera?.fieldOfView = 31
        camera.camera?.zNear = 5
        camera.camera?.zFar = 5000
        world.rootNode.addChildNode(camera)
        world.rootNode.addChildNode(board)
        light(.ambient, color: UIColor(red: 0.72, green: 0.78, blue: 1, alpha: 1), intensity: 530)
        light(.directional, color: .white, intensity: 950, position: SCNVector3(-420, 920, -400))
        light(.directional, color: ArenaArt.violet, intensity: 820, position: SCNVector3(700, 300, 400))
        buildMarble()
        load(level)
    }

    func load(_ layout: Level) {
        level = layout
        board.childNodes.forEach { $0.removeFromParentNode() }
        pads.removeAll()
        rotors.removeAll()
        buildArena()
        reset()
        intro = 1
        target = .zero
        render(0)
    }

    private func reset() {
        releasePointer()
        lastTime = nil
        timeRemaining = 75
        score = 0
        lives = 3
        cooldown = 0
        hudTime = 0
        spawn = level.spawn
        ball = RollingBall(position: spawn)
        marble.simdOrientation = simd_quatf(angle: 0.7, axis: SIMD3(0, 0, 1))
        collected.removeAll()
        pads.forEach { $0.isHidden = false }
        lock.isHidden = false
        exitSign.isHidden = true
    }

    func startNewRun() {
        reset()
        isPaused = false
    }

    func resetMarbleVelocity() {
        ball.velocity = .zero
        ball.tilt = .zero
        releasePointer()
    }

    func releasePointer() { pointerTilt = nil }

    func jump() {
        guard playing, ball.grounded else { return }
        pulse(at: ball.position, height: ball.height, color: ArenaArt.cyan)
        ball.jump(strength: events.physics.jumpStrength)
    }

    func frame(_ time: TimeInterval) {
        guard !isPaused else { return }
        let dt = min(max(time - (lastTime ?? time), 0), 0.05)
        lastTime = time
        clock += Float(dt)
        if playing && dt > 0 { update(dt) }
        render(Float(dt))
    }

    private func publish(final: Bool = false) {
        hudTime = 0
        events.update(timeRemaining: timeRemaining, score: score + (final ? 0 : Int(timeRemaining) * 10),
                      lives: lives, checkpoints: collected.count)
    }

    private func finish(_ won: Bool) {
        if won { score += Int(timeRemaining) * 100 }
        publish(final: true)
        events.finish(won: won)
    }

    private func update(_ dt: TimeInterval) {
        timeRemaining = max(0, timeRemaining - dt)
        guard timeRemaining > 0 else { finish(false); return }
        hudTime += dt
        cooldown = max(0, cooldown - dt)
        let settings = events.physics
        let input = settings.analog(motion.isStreaming ? motion.tilt : pointerTilt ?? .zero)
        let speed = hypot(hypot(ball.velocity.dx, ball.velocity.dy), ball.verticalSpeed)
        let steps = max(1, Int(ceil(dt * 120)), Int(ceil((speed + 120) * dt / (Level.marbleRadius * 0.6))))
        let wasGrounded = ball.grounded
        for _ in 0..<steps {
            ball.step(dt / CGFloat(steps), input: input, level: level, settings: settings, immune: cooldown > 0)
            guard ball.height <= 8 else { continue }
            if cooldown <= 0 && level.hazards.contains(where: { touching($0.position, $0.radius * Level.hazardHitScale) }) {
                lives -= 1
                timeRemaining = max(0, timeRemaining - 3)
                score = max(0, score - 100)
                if lives == 0 || timeRemaining == 0 { finish(false); return }
                pulse(at: ball.position, color: ArenaArt.magenta)
                ball = RollingBall(position: spawn)
                cooldown = 1
                events.showMessage("SIGNAL DISRUPTED")
                publish()
                return
            }
            for (i, point) in level.uplinks.enumerated() where !collected.contains(i) && touching(point, 20) {
                collected.insert(i)
                spawn = point
                score += 500
                pads[i].isHidden = true
                pulse(at: point, color: ArenaArt.amber)
                let unlocked = collected.count == pads.count
                lock.isHidden = unlocked
                exitSign.isHidden = !unlocked
                events.showMessage(unlocked ? "EXIT UNLOCKED" : "UPLINK SYNCED")
                publish()
            }
            if collected.count == pads.count && touching(level.exit, 35) { finish(true); return }
        }
        if !wasGrounded && ball.grounded { pulse(at: ball.position, height: ball.height, color: ArenaArt.cyan) }
        if hudTime >= 0.08 { publish() }
    }

    private func touching(_ point: CGPoint, _ radius: CGFloat) -> Bool {
        hypot(point.x - ball.position.x, point.y - ball.position.y) <= Level.marbleRadius + radius
    }

    // Level coordinates are y-up. SceneKit uses Y for elevation and Z toward the camera.
    private func location(_ point: CGPoint, _ height: CGFloat) -> SCNVector3 {
        SCNVector3(Float(point.x - 512), Float(height), Float(384 - point.y))
    }

    private func render(_ dt: Float) {
        let tx = Float(ball.tilt.dx), ty = Float(ball.tilt.dy)
        let normal = sqrt(max(0, 1 - tx * tx - ty * ty))
        board.simdOrientation = simd_quatf(from: SIMD3(-tx, normal, ty), to: SIMD3(0, 1, 0))
        marble.position = location(ball.position, ball.height + Level.marbleRadius)
        let speed = hypot(ball.velocity.dx, ball.velocity.dy)
        if speed > 0 && playing {
            let axis = SIMD3<Float>(Float(-ball.velocity.dy / speed), 0, Float(-ball.velocity.dx / speed))
            marble.simdOrientation = simd_quatf(angle: Float(speed / Level.marbleRadius) * dt, axis: axis) * marble.simdOrientation
        }
        shadow.position = location(ball.position, 1.5)
        shadow.opacity = 1 / (1 + ball.height / 52)
        halo.position = location(ball.position, 0.65)
        halo.opacity = 0.6 / (1 + ball.height / 38)
        // Spin around the deck normal after laying the artwork flat.
        let flat = simd_quatf(angle: -.pi / 2, axis: SIMD3(1, 0, 0))
        for (node, speed) in rotors {
            node.simdOrientation = simd_quatf(angle: clock * speed, axis: SIMD3(0, 1, 0)) * flat
        }

        intro = events.phase == .ready ? 1 : intro * exp(-dt * 4)
        let focus = SIMD3<Float>(marble.position.x * 0.075, 0, marble.position.z * 0.09 + 32)
        target += (board.simdOrientation.act(focus) * (1 - intro) - target) * (1 - exp(-dt * 7))
        let yaw = intro * (0.13 + 0.065 * sin(clock * 0.45))
        let pitch = 0.48 + 0.22 * intro
        let distance = 1650 + intro * 220
        let direction = SIMD3<Float>(sin(yaw) * sin(pitch), cos(pitch), cos(yaw) * sin(pitch))
        camera.simdPosition = target + direction * distance
        camera.look(at: SCNVector3(target))
    }
}

private extension GameScene {
    func light(_ type: SCNLight.LightType, color: UIColor, intensity: CGFloat, position: SCNVector3 = SCNVector3Zero) {
        let lamp = SCNLight()
        lamp.type = type
        lamp.color = color
        lamp.intensity = intensity
        let node = SCNNode()
        node.light = lamp
        node.position = position
        if type == .directional { node.look(at: SCNVector3Zero) }
        world.rootNode.addChildNode(node)
    }

    func material(_ color: UIColor, lit: Bool = false) -> SCNMaterial {
        let surface = SCNMaterial()
        surface.lightingModel = lit ? .constant : .phong
        surface.diffuse.contents = color
        if !lit {
            surface.specular.contents = UIColor(white: 0.4, alpha: 1)
            surface.shininess = 0.55
        }
        return surface
    }

    func buildMarble() {
        let body = SCNSphere(radius: Level.marbleRadius)
        body.segmentCount = 48
        let chrome = material(UIColor(red: 0.45, green: 0.65, blue: 0.86, alpha: 1))
        chrome.specular.contents = UIColor.white
        chrome.shininess = 0.32
        chrome.fresnelExponent = 1.2
        body.firstMaterial = chrome
        marble.geometry = body
        for (i, color) in [ArenaArt.cyan, ArenaArt.magenta].enumerated() {
            let band = SCNTorus(ringRadius: 16.2, pipeRadius: 1.6)
            band.firstMaterial = material(color, lit: true)
            let node = SCNNode(geometry: band)
            node.eulerAngles.x = Float(i) * .pi / 2
            marble.addChildNode(node)
        }
    }

    @discardableResult
    func decal(_ image: UIImage, at point: CGPoint, height: CGFloat, width: CGFloat,
               tint: UIColor? = nil, parent: SCNNode? = nil) -> SCNNode {
        let plane = SCNPlane(width: width, height: width * image.size.height / image.size.width)
        let surface = SCNMaterial()
        surface.lightingModel = .constant
        surface.diffuse.contents = image
        surface.diffuse.mipFilter = .linear
        surface.writesToDepthBuffer = height == 0
        if let tint {
            surface.multiply.contents = tint
            surface.blendMode = .add
        }
        plane.firstMaterial = surface
        let node = SCNNode(geometry: plane)
        node.position = location(point, height)
        node.eulerAngles.x = -.pi / 2
        node.renderingOrder = Int(height * 10)
        (parent ?? board).addChildNode(node)
        return node
    }

    func pulse(at point: CGPoint, height: CGFloat = 0, color: UIColor) {
        let node = decal(ArenaArt.shockwave, at: point, height: height + 2, width: 54, tint: color)
        node.runAction(.sequence([.group([.scale(to: 3, duration: 0.35), .fadeOut(duration: 0.35)]),
                                   .removeFromParentNode()]))
    }

    func buildArena() {
        let center = CGPoint(x: 512, y: 384)
        let navy = material(UIColor(red: 0.09, green: 0.15, blue: 0.32, alpha: 1))
        let steel = material(UIColor(red: 0.21, green: 0.30, blue: 0.47, alpha: 1))
        let cyan = material(ArenaArt.cyan, lit: true)
        let violet = material(ArenaArt.violet, lit: true)
        func box(_ point: CGPoint, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ surface: SCNMaterial) {
            let shape = SCNBox(width: w, height: h, length: d, chamferRadius: min(3, h / 3))
            shape.chamferSegmentCount = 2
            shape.firstMaterial = surface
            let node = SCNNode(geometry: shape)
            node.position = location(point, y)
            board.addChildNode(node)
        }
        box(center, -29, 1006, 26, 750, navy)
        box(center, -18, 1016, 4, 760, violet)
        box(center, -9, 1024, 16, 768, steel)
        let deck = ArenaArt.floor(size: Level.size, walls: level.walls, route: [level.spawn] + level.uplinks + [level.exit])
        decal(deck, at: center, height: 0, width: 1024)
        func rail(_ point: CGPoint, _ w: CGFloat, _ d: CGFloat, outer: Bool = false) {
            let h = outer ? 24 : RollingBall.railHeight
            box(point, h / 2, w, h, d, navy)
            box(point, h - 2, w - 1, 4, d - 1, steel)
            box(point, h + 1, w > d ? w - 10 : 7, 2, w > d ? 7 : d - 10, outer ? violet : cyan)
        }
        for side: CGFloat in [-1, 1] {
            rail(CGPoint(x: 512, y: 384 + side * 350), 956, 22, outer: true)
            rail(CGPoint(x: 512 + side * 478, y: 384), 22, 722, outer: true)
            for i in -10...10 {
                box(CGPoint(x: 512 + CGFloat(i * 40), y: 384 + side * 373), 2,
                    i % 5 == 0 ? 18 : 5, 2, 4, i % 5 == 0 ? cyan : steel)
            }
        }
        for wall in level.walls { rail(CGPoint(x: wall.midX, y: wall.midY), wall.width, wall.height) }
        for (i, point) in level.uplinks.enumerated() {
            let pad = SCNNode()
            board.addChildNode(pad)
            pads.append(pad)
            decal(ArenaArt.glow, at: point, height: 0.5, width: 130, tint: ArenaArt.amber, parent: pad).opacity = 0.65
            decal(ArenaArt.uplinkPad(radius: 26, color: ArenaArt.amber), at: point, height: 2, width: 72, parent: pad)
            decal(ArenaArt.label(["A", "B", "C"][i]), at: point, height: 3, width: 46, parent: pad)
            let ring = ArenaArt.segmentedRing(radius: 32, color: ArenaArt.amber, segments: 3, width: 2)
            rotors.append((decal(ring, at: point, height: 12, width: 84, parent: pad), 1))
        }
        for hazard in level.hazards {
            let p = hazard.position, r = hazard.radius
            let ink = ArenaArt.magenta
            decal(ArenaArt.glow, at: p, height: 0.5, width: r * 4, tint: ink).opacity = 0.65
            let spiral = ArenaArt.vortex(radius: r, color: ink, arms: 4)
            let teeth = ArenaArt.sawRing(radius: r, color: ink)
            rotors.append((decal(spiral, at: p, height: 1, width: spiral.size.width), 3.5))
            rotors.append((decal(teeth, at: p, height: 2, width: teeth.size.width), -1.1))
        }
        let exit = level.exit
        decal(ArenaArt.glow, at: exit, height: 0.5, width: 160, tint: ArenaArt.cyan)
        let portal = ArenaArt.vortex(radius: 35, color: ArenaArt.cyan, arms: 5)
        let gate = ArenaArt.segmentedRing(radius: 36, color: ArenaArt.cyan, segments: 6, width: 3)
        rotors.append((decal(portal, at: exit, height: 1, width: portal.size.width), 2))
        rotors.append((decal(gate, at: exit, height: 2, width: gate.size.width), -1))
        lock = decal(ArenaArt.lock, at: exit, height: 3, width: 44)
        exitSign = decal(ArenaArt.label("EXIT"), at: exit, height: 4, width: 64)
        shadow = decal(ArenaArt.shadow, at: spawn, height: 1.5, width: 58)
        halo = decal(ArenaArt.glow, at: spawn, height: 0.65, width: 100, tint: ArenaArt.cyan)
        board.addChildNode(marble)
    }
}

struct BoardView: UIViewRepresentable {
    let game: GameScene

    func makeUIView(context: Context) -> BoardSurface {
        let view = BoardSurface(frame: .zero)
        view.game = game
        view.scene = game.world
        view.pointOfView = game.camera
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling2X
        view.isMultipleTouchEnabled = true
        view.isPlaying = true
        return view
    }

    func updateUIView(_ view: BoardSurface, context: Context) {
        view.isPlaying = !game.isPaused
    }
}

final class BoardSurface: SCNView {
    weak var game: GameScene?
    private var link: CADisplayLink?
    private var contacts = [UITouch: (point: CGPoint, time: TimeInterval)]()
    private var driver: UITouch?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        let display = CADisplayLink(target: self, selector: #selector(tick))
        display.preferredFramesPerSecond = 60
        display.add(to: .main, forMode: .common)
        link = display
    }

    @objc private func tick(_ display: CADisplayLink) {
        game?.frame(display.timestamp)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard game?.playing == true else { return }
        for touch in touches { contacts[touch] = (touch.location(in: self), touch.timestamp) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let point = touch.location(in: self)
            if let start = contacts[touch], hypot(point.x - start.point.x, point.y - start.point.y) > 8 {
                contacts[touch] = nil
                if driver == nil && game?.canDrag == true { driver = touch }
            }
            if touch == driver && game?.canDrag == true {
                let limit = Physics.inputLimit
                game?.pointerTilt = CGVector(dx: max(-limit, min(limit, point.x / bounds.midX - 1)),
                                             dy: max(-limit, min(limit, point.y / bounds.midY - 1)))
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if let start = contacts[touch] {
                let end = touch.location(in: self)
                if touch.timestamp - start.time < 0.35 && hypot(end.x - start.point.x, end.y - start.point.y) <= 8 { game?.jump() }
            }
        }
        clear(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        clear(touches)
    }

    private func clear(_ touches: Set<UITouch>) {
        for touch in touches {
            contacts[touch] = nil
            if driver == touch {
                driver = nil
                game?.releasePointer()
            }
        }
    }
}
