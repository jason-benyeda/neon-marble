import CoreGraphics
import Foundation

/// Match simulator/physics.js. Percentages refer to the original steering and damping.
struct Physics: Codable {
    var acceleration: CGFloat = 100
    var sensitivity: CGFloat = 100
    var deadZone: CGFloat = 0
    var damping: CGFloat = 100
    var bounce: CGFloat = 15
    var pull: CGFloat = 6
    var reach: CGFloat = 105

    static let inputLimit: CGFloat = 0.55
    static let steeringStrength: CGFloat = 9

    func analog(_ input: CGVector) -> CGVector {
        let length = hypot(input.dx, input.dy)
        let neutral = deadZone / 100
        let limit = Self.inputLimit
        guard length > limit * neutral else { return .zero }
        let scale = (1 - limit * neutral / length) / (1 - neutral) * sensitivity / 100
        func axis(_ value: CGFloat) -> CGFloat { min(limit, max(-limit, value * scale)) }
        return CGVector(dx: axis(input.dx), dy: axis(input.dy))
    }

    /// Test the segment against the two box axes and its own normal.
    private func blocked(from: CGPoint, to: CGPoint, by walls: [CGRect]) -> Bool {
        let dx = to.x - from.x
        let dy = to.y - from.y
        return walls.contains { wall in
            let x = from.x + to.x - 2 * wall.midX
            let y = from.y + to.y - 2 * wall.midY
            return abs(x) <= wall.width + abs(dx)
                && abs(y) <= wall.height + abs(dy)
                && abs(x * dy - y * dx) <= wall.width * abs(dy) + wall.height * abs(dx)
        }
    }

    /// Fraction of full steering acceleration, in scene coordinates (positive y up).
    func attraction(at position: CGPoint, in level: Level) -> CGVector {
        guard pull > 0 else { return .zero }
        var force = CGVector.zero
        for hazard in level.hazards {
            let dx = hazard.position.x - position.x
            let dy = hazard.position.y - position.y
            let distance = hypot(dx, dy)
            guard distance > 0, distance < reach,
                  !blocked(from: position, to: hazard.position, by: level.walls) else { continue }
            let contact = hazard.radius * Level.hazardHitScale + Level.marbleRadius
            let proximity = min(1, (reach - distance) / (reach - contact))
            force.dx += dx / distance * proximity * proximity
            force.dy += dy / distance * proximity * proximity
        }
        let scale = pull / 100 / max(1, hypot(force.dx, force.dy))
        return CGVector(dx: force.dx * scale, dy: force.dy * scale)
    }

    #if DEBUG
    private static let key = "debugPhysics.v1"

    static func saved() -> Physics {
        guard let data = UserDefaults.standard.data(forKey: key),
              let settings = try? JSONDecoder().decode(Physics.self, from: data) else { return Physics() }
        return settings
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
    #endif
}
