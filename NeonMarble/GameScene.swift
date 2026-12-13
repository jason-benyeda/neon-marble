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
    private var ball: SKShapeNode!
    private var goal: SKShapeNode!
    private var checkpointNodes: [SKShapeNode] = []
    private var collectedCheckpoints: Set<String> = []
    private var spawnPoint = CGPoint(x: 110, y: 105)
    private var timeRemaining: TimeInterval = 75
    private var score = 0
    private var lives = 3
    private var lastUpdateTime: TimeInterval?
    private var pointerTilt = CGVector.zero
    private var isUsingPointer = false
    private var hazardCooldown = 0.0
    private var hudAccumulator = 0.0

    init(size: CGSize, motion: MotionController, events: GameViewModel) {
        self.motion = motion
        self.events = events
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = UIColor(red: 0.008, green: 0.012, blue: 0.04, alpha: 1)
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self
        buildArena()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func startNewRun() {
        timeRemaining = 75
        score = 0
        lives = 3
        lastUpdateTime = nil
        hazardCooldown = 0
        collectedCheckpoints.removeAll()
        spawnPoint = CGPoint(x: 110, y: 105)
        checkpointNodes.forEach { node in
            node.removeAllActions()
            node.setScale(1)
            node.alpha = 0.72
            node.physicsBody?.categoryBitMask = Category.checkpoint
            node.run(.repeatForever(.sequence([
                .fadeAlpha(to: 1, duration: 0.7),
                .fadeAlpha(to: 0.45, duration: 0.7)
            ])))
        }
        goal.removeAllActions()
        goal.setScale(1)
        goal.alpha = 0.45
        goal.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 4)))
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

        let input = isUsingPointer ? pointerTilt : motion.tilt
        let strength = 1250.0
        physicsWorld.gravity = CGVector(dx: input.dx * strength, dy: -input.dy * strength)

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
        pointerTilt = .zero
        isUsingPointer = false
    }

    private func setPointerTilt(from touches: Set<UITouch>) {
        guard let location = touches.first?.location(in: self), events.phase == .playing else { return }
        isUsingPointer = true
        pointerTilt = CGVector(
            dx: max(-0.55, min(0.55, (location.x - size.width / 2) / (size.width / 2))),
            dy: max(-0.55, min(0.55, (size.height / 2 - location.y) / (size.height / 2)))
        )
    }

    private func buildArena() {
        removeAllChildren()

        buildGrid()
        addBoundary()

        addWall(x: 270, y: 185, width: 28, height: 278)
        addWall(x: 500, y: 350, width: 460, height: 28)
        addWall(x: 770, y: 565, width: 28, height: 260)
        addWall(x: 145, y: 455, width: 190, height: 24)
        addWall(x: 530, y: 610, width: 300, height: 24)

        addHazard(at: CGPoint(x: 370, y: 155), radius: 34)
        addHazard(at: CGPoint(x: 620, y: 480), radius: 31)
        addHazard(at: CGPoint(x: 875, y: 600), radius: 36)
        addHazard(at: CGPoint(x: 430, y: 570), radius: 24)

        addCheckpoint(at: CGPoint(x: 360, y: 405), identifier: "A")
        addCheckpoint(at: CGPoint(x: 685, y: 430), identifier: "B")
        addCheckpoint(at: CGPoint(x: 855, y: 680), identifier: "C")
        addGoal()
        addBall()

        let startLabel = SKLabelNode(fontNamed: "Menlo-Bold")
        startLabel.text = "SPAWN"
        startLabel.fontSize = 11
        startLabel.fontColor = .cyan.withAlphaComponent(0.6)
        startLabel.position = CGPoint(x: 110, y: 66)
        addChild(startLabel)
    }

    private func buildGrid() {
        let grid = SKNode()
        grid.zPosition = -10

        for x in stride(from: 40.0, through: 984.0, by: 40) {
            let line = SKShapeNode(rectOf: CGSize(width: 1, height: 688))
            line.position = CGPoint(x: x, y: 384)
            line.fillColor = UIColor.cyan.withAlphaComponent(0.04)
            line.strokeColor = .clear
            grid.addChild(line)
        }

        for y in stride(from: 40.0, through: 728.0, by: 40) {
            let line = SKShapeNode(rectOf: CGSize(width: 944, height: 1))
            line.position = CGPoint(x: 512, y: y)
            line.fillColor = UIColor.magenta.withAlphaComponent(0.04)
            line.strokeColor = .clear
            grid.addChild(line)
        }

        addChild(grid)
    }

    private func addBoundary() {
        addWall(x: 512, y: 34, width: 960, height: 22)
        addWall(x: 512, y: 734, width: 960, height: 22)
        addWall(x: 34, y: 384, width: 22, height: 720)
        addWall(x: 990, y: 384, width: 22, height: 720)
    }

    private func addWall(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        let wall = SKShapeNode(rectOf: CGSize(width: width, height: height), cornerRadius: 4)
        wall.position = CGPoint(x: x, y: y)
        wall.fillColor = UIColor(red: 0.02, green: 0.06, blue: 0.12, alpha: 1)
        wall.strokeColor = .cyan
        wall.lineWidth = 2
        wall.glowWidth = 5
        wall.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: width, height: height))
        wall.physicsBody?.isDynamic = false
        wall.physicsBody?.categoryBitMask = Category.wall
        wall.physicsBody?.restitution = 0.18
        wall.physicsBody?.friction = 0.32
        addChild(wall)
    }

    private func addBall() {
        ball = SKShapeNode(circleOfRadius: 18)
        ball.position = spawnPoint
        ball.zPosition = 20
        ball.fillColor = .white
        ball.strokeColor = .cyan
        ball.lineWidth = 2
        ball.glowWidth = 8
        ball.physicsBody = SKPhysicsBody(circleOfRadius: 17)
        ball.physicsBody?.categoryBitMask = Category.ball
        ball.physicsBody?.contactTestBitMask = Category.hazard | Category.goal | Category.checkpoint
        ball.physicsBody?.collisionBitMask = Category.wall
        ball.physicsBody?.mass = 0.8
        ball.physicsBody?.restitution = 0.15
        ball.physicsBody?.linearDamping = 0.65
        ball.physicsBody?.angularDamping = 0.45
        ball.physicsBody?.allowsRotation = true
        addChild(ball)

        let core = SKShapeNode(circleOfRadius: 8)
        core.fillColor = .magenta
        core.strokeColor = .clear
        core.glowWidth = 6
        ball.addChild(core)
    }

    private func addHazard(at point: CGPoint, radius: CGFloat) {
        let hazard = SKShapeNode(circleOfRadius: radius)
        hazard.position = point
        hazard.zPosition = 5
        hazard.fillColor = UIColor.magenta.withAlphaComponent(0.22)
        hazard.strokeColor = .magenta
        hazard.lineWidth = 3
        hazard.glowWidth = 8
        hazard.physicsBody = SKPhysicsBody(circleOfRadius: radius * 0.72)
        hazard.physicsBody?.isDynamic = false
        hazard.physicsBody?.categoryBitMask = Category.hazard
        addChild(hazard)

        let pulse = SKAction.sequence([
            .group([.scale(to: 1.12, duration: 0.55), .fadeAlpha(to: 0.45, duration: 0.55)]),
            .group([.scale(to: 0.92, duration: 0.55), .fadeAlpha(to: 0.95, duration: 0.55)])
        ])
        hazard.run(.repeatForever(pulse))
    }

    private func addCheckpoint(at point: CGPoint, identifier: String) {
        let ring = SKShapeNode(circleOfRadius: 22)
        ring.position = point
        ring.name = identifier
        ring.zPosition = 3
        ring.fillColor = UIColor.yellow.withAlphaComponent(0.08)
        ring.strokeColor = .yellow
        ring.lineWidth = 2
        ring.glowWidth = 5
        ring.alpha = 0.72
        ring.physicsBody = SKPhysicsBody(circleOfRadius: 20)
        ring.physicsBody?.isDynamic = false
        ring.physicsBody?.categoryBitMask = Category.checkpoint
        addChild(ring)
        checkpointNodes.append(ring)
        ring.run(.repeatForever(.sequence([.fadeAlpha(to: 1, duration: 0.7), .fadeAlpha(to: 0.45, duration: 0.7)])))
    }

    private func addGoal() {
        goal = SKShapeNode(circleOfRadius: 42)
        goal.position = CGPoint(x: 928, y: 678)
        goal.zPosition = 4
        goal.fillColor = UIColor.cyan.withAlphaComponent(0.04)
        goal.strokeColor = .cyan
        goal.lineWidth = 4
        goal.glowWidth = 10
        goal.alpha = 0.45
        goal.physicsBody = SKPhysicsBody(circleOfRadius: 35)
        goal.physicsBody?.isDynamic = false
        goal.physicsBody?.categoryBitMask = Category.goal
        addChild(goal)
        goal.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 4)))

        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = "EXIT"
        label.fontSize = 11
        label.fontColor = .cyan
        label.verticalAlignmentMode = .center
        goal.addChild(label)
    }

    private func collect(_ node: SKNode?) {
        guard let name = node?.name, !collectedCheckpoints.contains(name) else { return }
        collectedCheckpoints.insert(name)
        spawnPoint = node?.position ?? spawnPoint
        score += 500
        node?.physicsBody?.categoryBitMask = 0
        node?.removeAllActions()
        node?.run(.group([.scale(to: 1.6, duration: 0.2), .fadeOut(withDuration: 0.2)]))
        events.showMessage("UPLINK \(name) SYNCED")

        if collectedCheckpoints.count == checkpointNodes.count {
            goal.alpha = 1
            goal.run(.repeatForever(.sequence([
                .group([.scale(to: 1.1, duration: 0.45), .fadeAlpha(to: 0.75, duration: 0.45)]),
                .group([.scale(to: 1, duration: 0.45), .fadeAlpha(to: 1, duration: 0.45)])
            ])))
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

        events.showMessage("IMPACT // RESETTING")
        resetMarble()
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
        ball.removeAllActions()
        ball.position = spawnPoint
        resetMarbleVelocity()
    }
}
