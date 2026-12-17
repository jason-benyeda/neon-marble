import Foundation
let settings = Physics()
for seed in 0..<150 {
    let level = Level(seed: "TEST\(seed)")
    var ball = RollingBall(position: level.spawn)
    ball.jump()
    for i in 1...56 {
        ball.step(1.0 / 120, input: .zero, level: level, settings: settings, immune: false)
        if i == 27 {
            precondition(ball.height > 80 && ball.height < 86 && !ball.grounded)
            let speed = ball.verticalSpeed
            ball.jump()
            precondition(ball.verticalSpeed == speed)
        }
    }
    precondition(ball.height == 0 && ball.grounded && ball.position == level.spawn)
    if let wall = level.walls.first {
        ball.position = CGPoint(x: wall.midX, y: wall.midY)
        ball.height = 65
        ball.grounded = false
        for _ in 0..<30 {
            ball.step(1.0 / 120, input: .zero, level: level, settings: settings, immune: true)
        }
        precondition(ball.grounded && ball.height == RollingBall.railHeight)
    }
}
print("Swift jump and rail checks passed for 150 seeds.")
