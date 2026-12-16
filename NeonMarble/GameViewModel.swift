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
    @Published private(set) var seed = Level.randomSeed()
    /// Saved seeds, newest first.
    @Published private(set) var favorites = UserDefaults.standard.stringArray(forKey: "favoriteSeeds") ?? []

    #if DEBUG
    @Published var physics = Physics.saved() {
        didSet {
            physics.save()
            scene.applyMaterial()
        }
    }
    #else
    let physics = Physics()
    #endif

    let motion = MotionController()
    lazy var scene: GameScene = {
        GameScene(level: Level(seed: seed), motion: motion, events: self)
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
        scene.releasePointer()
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

    /// Plays the current layout again from the beginning.
    func restart() {
        scene.isPaused = false
        start()
    }

    /// Starts a run on a new random layout.
    func startNewLayout() {
        play(seed: Level.randomSeed())
    }

    /// Swaps in a new random layout without starting it.
    func shuffleLayout() {
        load(seed: Level.randomSeed())
        prepare()
    }

    /// Starts a run on a saved layout.
    func play(seed: String) {
        load(seed: seed)
        start()
    }

    func toggleFavorite(_ seed: String) {
        if favorites.contains(seed) {
            favorites.removeAll { $0 == seed }
        } else {
            favorites.insert(seed, at: 0)
        }
        UserDefaults.standard.set(favorites, forKey: "favoriteSeeds")
    }

    /// Loads the layout for a seed the player typed, ready to start.
    func enterSeed(_ text: String) {
        guard let seed = Level.normalizedSeed(text) else { return }
        load(seed: seed)
        prepare()
    }

    private func load(seed: String) {
        self.seed = seed
        scene.isPaused = false
        scene.load(Level(seed: seed))
    }

    private func prepare() {
        phase = .ready
        message = "LAYOUT LOADED"
        timeRemaining = 75
        score = 0
        lives = 3
        checkpoints = 0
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
