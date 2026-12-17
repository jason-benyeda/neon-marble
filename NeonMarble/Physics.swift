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
    // Older saved debug profiles predate jumping.
    private var jumpPercent: CGFloat?
    var jumpStrength: CGFloat {
        get { jumpPercent ?? 100 }
        set { jumpPercent = newValue }
    }

    static let inputLimit: CGFloat = 0.55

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

/// Position and tilt use Level's y-up plane. Height measures clearance below the sphere.
struct RollingBall {
    static let railHeight: CGFloat = 32
    static let gravity: CGFloat = 3200
    var position: CGPoint
    var velocity = CGVector.zero
    var tilt = CGVector.zero
    var height: CGFloat = 0
    var verticalSpeed: CGFloat = 0
    var grounded = true

    mutating func jump(strength: CGFloat = 100) {
        guard grounded else { return }
        grounded = false
        verticalSpeed = 740 * strength / 100
    }

    mutating func step(_ dt: CGFloat, input: CGVector, level: Level, settings: Physics, immune: Bool) {
        let response = 1 - exp(-14 * dt)
        let slope = 760 / Self.gravity * settings.acceleration / (100 * Physics.inputLimit)
        tilt.dx += (input.dx * slope - tilt.dx) * response
        tilt.dy += (-input.dy * slope - tilt.dy) * response
        let normal = sqrt(max(0, 1 - tilt.dx * tilt.dx - tilt.dy * tilt.dy))
        let pull = immune || height > 8 ? .zero : settings.attraction(at: position, in: level)
        let drag = grounded ? pow(CGFloat(0.985), dt * 60 * settings.damping / 100) : 1
        velocity.dx = (velocity.dx + (tilt.dx * Self.gravity + pull.dx * 760) * dt) * drag
        velocity.dy = (velocity.dy + (tilt.dy * Self.gravity + pull.dy * 760) * dt) * drag
        position.x += velocity.dx * dt
        position.y += velocity.dy * dt
        verticalSpeed -= normal * Self.gravity * dt
        height += verticalSpeed * dt
        grounded = height <= 0
        if grounded { height = 0; verticalSpeed = 0 }

        let bounce = settings.bounce / 100
        if height < Self.railHeight {
            for wall in level.walls { collide(wall, bounce: bounce) }
        }
        let rim = 45 + Level.marbleRadius
        let right = Level.size.width - rim
        let top = Level.size.height - rim
        if position.x < rim { position.x = rim; velocity.dx = abs(velocity.dx) * bounce }
        if position.y < rim { position.y = rim; velocity.dy = abs(velocity.dy) * bounce }
        if position.x > right { position.x = right; velocity.dx = -abs(velocity.dx) * bounce }
        if position.y > top { position.y = top; velocity.dy = -abs(velocity.dy) * bounce }
    }

    // Resolve the sphere against the nearest point of a rail, including its top and edges.
    private mutating func collide(_ wall: CGRect, bounce: CGFloat) {
        let dx = position.x - min(max(position.x, wall.minX), wall.maxX)
        let dy = position.y - min(max(position.y, wall.minY), wall.maxY)
        let dz = max(0, height + Level.marbleRadius - Self.railHeight)
        let distance = sqrt(dx * dx + dy * dy + dz * dz)
        guard distance > 0, distance < Level.marbleRadius else { return }
        let nx = dx / distance, ny = dy / distance, nz = dz / distance
        let overlap = Level.marbleRadius - distance
        position.x += nx * overlap
        position.y += ny * overlap
        height += nz * overlap
        let impact = min(0, velocity.dx * nx + velocity.dy * ny + verticalSpeed * nz)
        let impulse = impact * (1 + bounce * (1 - nz))
        velocity.dx -= impulse * nx
        velocity.dy -= impulse * ny
        verticalSpeed -= impulse * nz
        if nz > 0.98 && verticalSpeed <= 1 { grounded = true }
    }
}
