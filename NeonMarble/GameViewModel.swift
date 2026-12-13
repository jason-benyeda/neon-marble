import Combine
import Foundation
import SpriteKit

enum GamePhase: Equatable {
    case ready
    case playing
    case paused
    case won
    case lost
}

@MainActor
final class GameViewModel: ObservableObject {
    @Published private(set) var phase: GamePhase = .ready
    @Published private(set) var timeRemaining = 75.0
    @Published private(set) var score = 0
    @Published private(set) var lives = 3
    @Published private(set) var checkpoints = 0
    @Published private(set) var totalCheckpoints = 3
    @Published private(set) var message = "TILT TO ENTER"

    let motion = MotionController()
    lazy var scene: GameScene = {
        GameScene(size: CGSize(width: 1024, height: 768), motion: motion, events: self)
    }()

    func start() {
        phase = .playing
        message = "LINK ESTABLISHED"
        timeRemaining = 75
        score = 0
        lives = 3
        checkpoints = 0
        motion.start()
        scene.startNewRun()
    }

    func pause() {
        guard phase == .playing else { return }
        phase = .paused
        scene.isPaused = true
        motion.stop()
    }

    func resume() {
        guard phase == .paused else { return }
        phase = .playing
        scene.isPaused = false
        motion.start()
    }

    func calibrate() {
        guard phase == .playing else { return }
        motion.calibrate()
        scene.resetMarbleVelocity()
        message = "NEUTRAL POSITION SET"
    }

    func restart() {
        scene.isPaused = false
        start()
    }

    func update(timeRemaining: TimeInterval, score: Int, lives: Int, checkpoints: Int) {
        self.timeRemaining = timeRemaining
        self.score = score
        self.lives = lives
        self.checkpoints = checkpoints
    }

    func showMessage(_ text: String) {
        message = text
    }

    func finish(won: Bool) {
        phase = won ? .won : .lost
        message = won ? "SECTOR CLEARED" : "SIGNAL LOST"
        motion.stop()
        scene.isPaused = true
    }
}
