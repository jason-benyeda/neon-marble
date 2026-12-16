import simd
import SpriteKit
import UIKit

@MainActor
final class GameScene: SKScene, SKPhysicsContactDelegate {
    private enum Category {
        static let ball: UInt32 = 1 << 0
        static let wall: UInt32 = 1 << 1
        static let hazard: UInt32 = 1 << 2
        static let goal: UInt32 = 1 << 3
        static let checkpoint: UInt32 = 1 << 4
    }

    private unowned let motion: MotionController
    private unowned let events: GameViewModel
    private var wallBodies: [SKPhysicsBody] = []
    private var ball: SKNode!
    private var marble: SKSpriteNode!
    private var trail: SKEmitterNode!
    private let marbleRotation = SKUniform(name: "u_rotation", matrixFloat3x3: matrix_identity_float3x3)
    private var marbleOrientation = simd_quatf(angle: 0.6, axis: simd_normalize(simd_float3(1, 0.6, 0.2)))
    private var lastMarblePosition = CGPoint.zero
    private var goal: SKNode!
    private var goalLabel: SKLabelNode!
    private let goalLock = SKSpriteNode(texture: ArenaArt.lock)
    private var checkpointNodes: [SKNode] = []
    private var level: Level
    private var collectedCheckpoints: Set<String> = []
    private var spawnPoint: CGPoint
    private var timeRemaining: TimeInterval = 75
    private var score = 0
    private var lives = 3
    private var lastUpdateTime: TimeInterval?
    private var pointerTilt = CGVector.zero
    private var isUsingPointer = false
    private var hazardCooldown = 0.0
    private var needsRespawn = false
    private var hudAccumulator = 0.0

    init(level: Level, motion: MotionController, events: GameViewModel) {
        self.level = level
        spawnPoint = level.spawn
        self.motion = motion
        self.events = events
        super.init(size: Level.size)
        scaleMode = .aspectFit
        anchorPoint = .zero
        backgroundColor = UIColor(red: 0.008, green: 0.012, blue: 0.04, alpha: 1)
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self
        buildArena()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func load(_ level: Level) {
        self.level = level
        spawnPoint = level.spawn
        collectedCheckpoints.removeAll()
        buildArena()
    }

    func startNewRun() {
        timeRemaining = 75
        score = 0
        lives = 3
        lastUpdateTime = nil
        hazardCooldown = 0
        collectedCheckpoints.removeAll()
        spawnPoint = level.spawn
        checkpointNodes.forEach { node in
            node.removeAllActions()
            node.setScale(1)
            node.alpha = 1
            node.physicsBody?.categoryBitMask = Category.checkpoint
        }
        setGoalUnlocked(false)
        resetMarble()
        events.update(timeRemaining: timeRemaining, score: score, lives: lives, checkpoints: 0)
    }

    func resetMarbleVelocity() {
        ball.physicsBody?.velocity = .zero
        ball.physicsBody?.angularVelocity = 0
    }

    override func update(_ currentTime: TimeInterval) {
        guard !isPaused, events.phase == .playing else {
            lastUpdateTime = nil
            return
        }

        let delta = min(lastUpdateTime.map { currentTime - $0 } ?? 0, 0.05)
        lastUpdateTime = currentTime
        timeRemaining -= delta
        hazardCooldown = max(0, hazardCooldown - delta)
        hudAccumulator += delta

        let settings = events.physics
        let input = settings.analog(isUsingPointer ? pointerTilt : motion.tilt)
        let pull = hazardCooldown > 0 ? CGVector.zero : settings.attraction(at: ball.position, in: level)
        let steering = Physics.steeringStrength * settings.acceleration / 100
        let fullTilt = Physics.steeringStrength * Physics.inputLimit
        physicsWorld.gravity = CGVector(
            dx: input.dx * steering + pull.dx * fullTilt,
            dy: -input.dy * steering + pull.dy * fullTilt
        )

        if timeRemaining <= 0 {
            timeRemaining = 0
            events.update(timeRemaining: 0, score: score, lives: lives, checkpoints: collectedCheckpoints.count)
            events.finish(won: false)
            return
        }

        if hudAccumulator > 0.08 {
            hudAccumulator = 0
            events.update(
                timeRemaining: timeRemaining,
                score: score + Int(timeRemaining) * 10,
                lives: lives,
                checkpoints: collectedCheckpoints.count
            )
        }
    }

    override func didSimulatePhysics() {
        if needsRespawn {
            resetMarble()
        }

        // The shader does the rolling, so cancel the body's own flat spin.
        marble.zRotation = -ball.zRotation

        let dx = Float(ball.position.x - lastMarblePosition.x)
        let dy = Float(ball.position.y - lastMarblePosition.y)
        lastMarblePosition = ball.position
        let distance = (dx * dx + dy * dy).squareRoot()

        // A jump this large is a respawn, not a roll.
        if distance > 0.01, distance < 100 {
            let roll = simd_quatf(angle: distance / 18, axis: simd_float3(-dy, dx, 0) / distance)
            marbleOrientation = simd_normalize(roll * marbleOrientation)
        }
        marbleRotation.matrixFloat3x3Value = simd_float3x3(marbleOrientation.inverse)

        let velocity = ball.physicsBody?.velocity ?? .zero
        trail.particleBirthRate = min(90, hypot(velocity.dx, velocity.dy) * 0.3)
    }

    func didBegin(_ contact: SKPhysicsContact) {
        let categories = contact.bodyA.categoryBitMask | contact.bodyB.categoryBitMask

        if categories == (Category.ball | Category.hazard) {
            hitHazard()
        } else if categories == (Category.ball | Category.checkpoint) {
            let checkpoint = contact.bodyA.categoryBitMask == Category.checkpoint
                ? contact.bodyA.node
                : contact.bodyB.node
            collect(checkpoint)
        } else if categories == (Category.ball | Category.goal) {
            attemptGoal()
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !motion.isStreaming else { return }
        setPointerTilt(from: touches)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !motion.isStreaming else { return }
        setPointerTilt(from: touches)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        releasePointer()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        releasePointer()
    }

    func releasePointer() {
        pointerTilt = .zero
        isUsingPointer = false
    }

    private func setPointerTilt(from touches: Set<UITouch>) {
        guard let location = touches.first?.location(in: self), events.phase == .playing else { return }
        isUsingPointer = true
        let limit = Physics.inputLimit
        pointerTilt = CGVector(
            dx: max(-limit, min(limit, (location.x - size.width / 2) / (size.width / 2))),
            dy: max(-limit, min(limit, (size.height / 2 - location.y) / (size.height / 2)))
        )
    }

    private func buildArena() {
        physicsWorld.gravity = .zero
        wallBodies.removeAll()
        removeAllChildren()
        checkpointNodes.removeAll()
        needsRespawn = false

        let boundary = [
            CGRect(centerX: 512, centerY: 34, width: 960, height: 22),
            CGRect(centerX: 512, centerY: 734, width: 960, height: 22),
            CGRect(centerX: 34, centerY: 384, width: 22, height: 720),
            CGRect(centerX: 990, centerY: 384, width: 22, height: 720)
        ]
        (level.walls + boundary).forEach(addWallBody)

        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let floor = SKSpriteNode(texture: ArenaArt.floor(
            size: size,
            walls: level.walls + boundary,
            route: [level.spawn] + level.uplinks + [level.exit]
        ), size: size)
        floor.position = center
        floor.zPosition = -10
        addChild(floor)

        let walls = SKSpriteNode(
            texture: ArenaArt.walls(
                size: size,
                frame: CGRect(x: 23, y: 23, width: 978, height: 722),
                thickness: 22,
                inner: level.walls
            ),
            size: size
        )
        walls.position = center
        walls.zPosition = 10
        addChild(walls)

        for hazard in level.hazards {
            addHazard(at: hazard.position, radius: hazard.radius)
        }
        for (position, identifier) in zip(level.uplinks, ["A", "B", "C"]) {
            addCheckpoint(at: position, identifier: identifier)
        }
        addGoal()
        addBall()

        let spawnRing = SKSpriteNode(texture: ArenaArt.segmentedRing(
            radius: 29, color: ArenaArt.cyan, segments: 4, width: 2.5
        ))
        spawnRing.position = level.spawn
        spawnRing.alpha = 0.72
        addChild(spawnRing)
    }

    private func addWallBody(_ rect: CGRect) {
        let wall = SKNode()
        wall.position = CGPoint(x: rect.midX, y: rect.midY)
        wall.physicsBody = SKPhysicsBody(rectangleOf: rect.size)
        wall.physicsBody?.isDynamic = false
        wall.physicsBody?.categoryBitMask = Category.wall
        if let body = wall.physicsBody { wallBodies.append(body) }
        wall.physicsBody?.friction = 0.32
        addChild(wall)
    }

    func applyMaterial() {
        let settings = events.physics
        ball.physicsBody?.linearDamping = 0.65 * settings.damping / 100
        ball.physicsBody?.restitution = settings.bounce / 100
        for wall in wallBodies { wall.restitution = 0.18 * settings.bounce / 15 }
    }

    private func addBall() {
        ball = SKNode()
        ball.position = spawnPoint
        ball.zPosition = 20
        ball.physicsBody = SKPhysicsBody(circleOfRadius: Level.marbleRadius)
        ball.physicsBody?.categoryBitMask = Category.ball
        ball.physicsBody?.contactTestBitMask = Category.hazard | Category.goal | Category.checkpoint
        ball.physicsBody?.collisionBitMask = Category.wall
        ball.physicsBody?.mass = 0.8
        applyMaterial()
        ball.physicsBody?.angularDamping = 0.45
        ball.physicsBody?.allowsRotation = true
        ball.physicsBody?.usesPreciseCollisionDetection = true
        addChild(ball)
        lastMarblePosition = spawnPoint

        marble = SKSpriteNode(texture: ArenaArt.blank, size: CGSize(width: 38, height: 38))
        marble.shader = ArenaArt.marbleShader(rotation: marbleRotation)
        marble.zPosition = 2
        ball.addChild(marble)

        ball.addChild(makeGlow(color: ArenaArt.cyan, radius: 65, alpha: 0.8))
        let shadow = SKSpriteNode(texture: ArenaArt.shadow)
        shadow.position = CGPoint(x: 3, y: -6)
        shadow.zPosition = -1
        marble.addChild(shadow)

        trail = SKEmitterNode()
        trail.particleTexture = ArenaArt.glow
        trail.particleBirthRate = 0
        trail.particleLifetime = 0.5
        trail.particleSize = CGSize(width: 30, height: 30)
        trail.particleScaleSpeed = -1.6
        trail.particleAlpha = 0.4
        trail.particleAlphaSpeed = -0.8
        trail.particleColor = ArenaArt.cyan
        trail.particleColorBlendFactor = 1
        trail.particleBlendMode = .add
        trail.targetNode = self
        ball.addChild(trail)
    }

    private func addHazard(at point: CGPoint, radius: CGFloat) {
        let hazard = SKNode()
        hazard.position = point
        hazard.zPosition = 5
        hazard.physicsBody = SKPhysicsBody(circleOfRadius: radius * Level.hazardHitScale)
        hazard.physicsBody?.isDynamic = false
        hazard.physicsBody?.categoryBitMask = Category.hazard
        addChild(hazard)

        let glow = makeGlow(color: ArenaArt.magenta, radius: radius * 2.3, alpha: 0.6)
        glow.run(.repeatForever(.sequence([
            .fadeAlpha(to: 0.3, duration: 0.55),
            .fadeAlpha(to: 0.7, duration: 0.55)
        ])))
        hazard.addChild(glow)

        let vortex = SKSpriteNode(texture: ArenaArt.vortex(radius: radius - 4, color: ArenaArt.magenta, arms: 5))
        vortex.zPosition = 1
        vortex.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 1.8)))
        hazard.addChild(vortex)

        let saw = SKSpriteNode(texture: ArenaArt.sawRing(radius: radius, color: ArenaArt.magenta))
        saw.zPosition = 2
        saw.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 5)))
        hazard.addChild(saw)
    }

    private func addCheckpoint(at point: CGPoint, identifier: String) {
        let uplink = SKNode()
        uplink.position = point
        uplink.name = identifier
        uplink.zPosition = 3
        uplink.physicsBody = SKPhysicsBody(circleOfRadius: 20)
        uplink.physicsBody?.isDynamic = false
        uplink.physicsBody?.categoryBitMask = Category.checkpoint
        addChild(uplink)
        checkpointNodes.append(uplink)

        let glow = makeGlow(color: ArenaArt.amber, radius: 60, alpha: 0.5)
        glow.run(.repeatForever(.sequence([
            .fadeAlpha(to: 0.6, duration: 0.7),
            .fadeAlpha(to: 0.25, duration: 0.7)
        ])))
        uplink.addChild(glow)

        let pad = SKSpriteNode(texture: ArenaArt.uplinkPad(radius: 24, color: ArenaArt.amber))
        pad.zPosition = 1
        uplink.addChild(pad)

        let ring = SKSpriteNode(
            texture: ArenaArt.segmentedRing(radius: 30, color: ArenaArt.amber, segments: 3, width: 2)
        )
        ring.zPosition = 1
        ring.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 6)))
        uplink.addChild(ring)

        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = identifier
        label.fontSize = 20
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.zPosition = 2
        uplink.addChild(label)
    }

    private func addGoal() {
        goal = SKNode()
        goal.position = level.exit
        goal.zPosition = 4
        goal.physicsBody = SKPhysicsBody(circleOfRadius: 35)
        goal.physicsBody?.isDynamic = false
        goal.physicsBody?.categoryBitMask = Category.goal
        addChild(goal)

        goal.addChild(makeGlow(color: ArenaArt.cyan, radius: 90, alpha: 0.6))

        let vortex = SKSpriteNode(texture: ArenaArt.vortex(radius: 34, color: ArenaArt.cyan, arms: 7))
        vortex.zPosition = 1
        vortex.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 3)))
        goal.addChild(vortex)

        let ring = SKSpriteNode(
            texture: ArenaArt.segmentedRing(radius: 39, color: ArenaArt.cyan, segments: 8, width: 4)
        )
        ring.zPosition = 2
        ring.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 8)))
        goal.addChild(ring)

        goalLock.removeFromParent()
        goalLock.zPosition = 3
        goal.addChild(goalLock)
        goalLabel = SKLabelNode(fontNamed: "Menlo-Bold")
        goalLabel.fontSize = 16
        goalLabel.fontColor = .white
        goalLabel.verticalAlignmentMode = .center
        goalLabel.zPosition = 3
        goal.addChild(goalLabel)
        setGoalUnlocked(false)
    }

    private func setGoalUnlocked(_ unlocked: Bool) {
        goal.removeAllActions()
        goal.setScale(1)
        goal.alpha = unlocked ? 1 : 0.62
        goalLock.isHidden = unlocked
        goalLabel.text = unlocked ? "EXIT" : nil
        guard unlocked else { return }
        goal.run(.repeatForever(.sequence([
            .scale(to: 1.1, duration: 0.45),
            .scale(to: 1, duration: 0.45)
        ])))
    }

    private func makeGlow(color: UIColor, radius: CGFloat, alpha: CGFloat) -> SKSpriteNode {
        let glow = SKSpriteNode(texture: ArenaArt.glow, size: CGSize(width: radius * 2, height: radius * 2))
        glow.color = color
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.alpha = alpha
        return glow
    }

    /// A shockwave and a spray of sparks.
    private func burst(at point: CGPoint, color: UIColor) {
        let wave = SKSpriteNode(texture: ArenaArt.shockwave, size: CGSize(width: 40, height: 40))
        wave.position = point
        wave.zPosition = 15
        wave.color = color
        wave.colorBlendFactor = 1
        wave.blendMode = .add
        addChild(wave)
        wave.run(.sequence([
            .group([.scale(to: 5, duration: 0.45), .fadeOut(withDuration: 0.45)]),
            .removeFromParent()
        ]))

        let sparks = SKEmitterNode()
        sparks.position = point
        sparks.zPosition = 16
        sparks.particleTexture = ArenaArt.glow
        sparks.particleBirthRate = 900
        sparks.numParticlesToEmit = 45
        sparks.particleLifetime = 0.6
        sparks.particleSize = CGSize(width: 14, height: 14)
        sparks.particleSpeed = 210
        sparks.particleSpeedRange = 160
        sparks.emissionAngleRange = .pi * 2
        sparks.particleAlphaSpeed = -1.6
        sparks.particleColor = color
        sparks.particleColorBlendFactor = 1
        sparks.particleBlendMode = .add
        addChild(sparks)
        sparks.run(.sequence([.wait(forDuration: 1), .removeFromParent()]))
    }

    private func collect(_ node: SKNode?) {
        guard let name = node?.name, !collectedCheckpoints.contains(name) else { return }
        collectedCheckpoints.insert(name)
        spawnPoint = node?.position ?? spawnPoint
        score += 500
        node?.physicsBody?.categoryBitMask = 0
        node?.removeAllActions()
        node?.run(.group([.scale(to: 1.6, duration: 0.2), .fadeOut(withDuration: 0.2)]))
        burst(at: spawnPoint, color: ArenaArt.amber)
        events.showMessage("UPLINK \(name) SYNCED")

        if collectedCheckpoints.count == checkpointNodes.count {
            setGoalUnlocked(true)
            burst(at: goal.position, color: ArenaArt.cyan)
            events.showMessage("EXIT UNLOCKED")
        }
    }

    private func hitHazard() {
        guard hazardCooldown == 0, events.phase == .playing else { return }
        hazardCooldown = 1
        lives -= 1
        timeRemaining = max(0, timeRemaining - 3)
        score = max(0, score - 100)
        events.update(
            timeRemaining: timeRemaining,
            score: score,
            lives: lives,
            checkpoints: collectedCheckpoints.count
        )

        if lives <= 0 {
            events.finish(won: false)
            return
        }

        burst(at: ball.position, color: ArenaArt.magenta)
        events.showMessage("IMPACT // RESETTING")
        // SpriteKit discards position changes made during a contact callback.
        needsRespawn = true
    }

    private func attemptGoal() {
        guard collectedCheckpoints.count == checkpointNodes.count else {
            events.showMessage("SYNC \(checkpointNodes.count - collectedCheckpoints.count) UPLINK(S)")
            return
        }

        score += Int(timeRemaining) * 100
        events.update(
            timeRemaining: timeRemaining,
            score: score,
            lives: lives,
            checkpoints: collectedCheckpoints.count
        )
        events.finish(won: true)
    }

    private func resetMarble() {
        needsRespawn = false
        ball.removeAllActions()
        ball.position = spawnPoint
        resetMarbleVelocity()
    }
}

private extension CGRect {
    init(centerX: CGFloat, centerY: CGFloat, width: CGFloat, height: CGFloat) {
        self.init(x: centerX - width / 2, y: centerY - height / 2, width: width, height: height)
    }
}
