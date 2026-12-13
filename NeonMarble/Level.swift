import CoreGraphics

/// An arena layout. The same seed always produces the same layout.
///
/// Changing anything in this file that affects the order or range of random draws
/// changes what every existing seed looks like, so players would lose saved layouts.
struct Level {
    struct Hazard {
        let position: CGPoint
        let radius: CGFloat
    }

    static let size = CGSize(width: 1024, height: 768)
    static let marbleRadius: CGFloat = 17
    /// The part of a hazard's radius that actually hurts.
    static let hazardHitScale: CGFloat = 0.72

    let seed: String
    let spawn: CGPoint
    let exit: CGPoint
    /// Uplinks A, B and C, ordered from nearest to the spawn to farthest.
    let uplinks: [CGPoint]
    let walls: [CGRect]
    let hazards: [Hazard]

    init(seed: String) {
        var random = SeededRandom(text: seed)
        for _ in 0..<200 {
            if let level = Level(seed: seed, random: &random, withHazards: true), level.isSolvable {
                self = level
                return
            }
        }
        // The walls never seal off a cell, so a layout without hazards is always solvable.
        while true {
            if let level = Level(seed: seed, random: &random, withHazards: false) {
                self = level
                return
            }
        }
    }

    // MARK: - Seeds

    static let maximumSeedLength = 8

    /// Six characters, leaving out ones that are easy to misread (0/O, 1/I/L).
    static func randomSeed() -> String {
        String((0..<6).map { _ in "ABCDEFGHJKMNPQRSTUVWXYZ23456789".randomElement()! })
    }

    /// Accepts any letters and digits, so words work as seeds too. Returns nil if none remain.
    static func normalizedSeed(_ text: String) -> String? {
        let allowed = text.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return allowed.isEmpty ? nil : String(allowed.prefix(maximumSeedLength))
    }

    // MARK: - Generation

    private static let columns = 6
    private static let rows = 4
    private static let interior = CGRect(x: 45, y: 45, width: 934, height: 678)
    private static let cellWidth = interior.width / CGFloat(columns)
    private static let cellHeight = interior.height / CGFloat(rows)
    private static let wallThickness: CGFloat = 24

    private init?(seed: String, random: inout SeededRandom, withHazards: Bool) {
        let columns = Self.columns
        let rows = Self.rows
        let cellCount = columns * rows

        // Carve a maze that reaches every cell, then knock out walls to open it up.
        // closedRight[c] is the wall between cell c and the cell to its right; closedUp, above it.
        var closedRight = (0..<cellCount).map { $0 % columns < columns - 1 }
        var closedUp = (0..<cellCount).map { $0 / columns < rows - 1 }

        func neighbors(of cell: Int) -> [Int] {
            var result: [Int] = []
            if cell % columns > 0 { result.append(cell - 1) }
            if cell % columns < columns - 1 { result.append(cell + 1) }
            if cell / columns > 0 { result.append(cell - columns) }
            if cell / columns < rows - 1 { result.append(cell + columns) }
            return result
        }

        var visited = [Bool](repeating: false, count: cellCount)
        var stack = [random.int(in: 0...(cellCount - 1))]
        visited[stack[0]] = true
        while let cell = stack.last {
            let options = neighbors(of: cell).filter { !visited[$0] }
            guard !options.isEmpty else {
                stack.removeLast()
                continue
            }
            let next = options[random.int(in: 0...(options.count - 1))]
            if abs(next - cell) == 1 {
                closedRight[min(cell, next)] = false
            } else {
                closedUp[min(cell, next)] = false
            }
            visited[next] = true
            stack.append(next)
        }

        var remaining = (0..<cellCount).filter { closedRight[$0] }.map { (cell: $0, isRight: true) }
            + (0..<cellCount).filter { closedUp[$0] }.map { (cell: $0, isRight: false) }
        random.shuffle(&remaining)
        for wall in remaining.dropFirst(random.int(in: 8...11)) {
            if wall.isRight {
                closedRight[wall.cell] = false
            } else {
                closedUp[wall.cell] = false
            }
        }

        // Spawn in a corner, with the exit in the cell that is the longest walk away.
        let spawnCell = [0, columns - 1, cellCount - columns, cellCount - 1][random.int(in: 0...3)]
        var distances = [Int](repeating: -1, count: cellCount)
        distances[spawnCell] = 0
        var queue = [spawnCell]
        var head = 0
        while head < queue.count {
            let cell = queue[head]
            head += 1
            for next in neighbors(of: cell) where distances[next] < 0 {
                let isClosed = abs(next - cell) == 1 ? closedRight[min(cell, next)] : closedUp[min(cell, next)]
                if !isClosed {
                    distances[next] = distances[cell] + 1
                    queue.append(next)
                }
            }
        }
        let exitCell = (0..<cellCount).reduce(spawnCell) { distances[$1] > distances[$0] ? $1 : $0 }

        // Spread the uplinks out, so they never share a neighborhood.
        var cells = (0..<cellCount).filter { $0 != spawnCell && $0 != exitCell }
        random.shuffle(&cells)
        var uplinkCells: [Int] = []
        for cell in cells where uplinkCells.count < 3 {
            let isClear = ([spawnCell, exitCell] + uplinkCells).allSatisfy {
                abs($0 % columns - cell % columns) + abs($0 / columns - cell / columns) >= 2
            }
            if isClear { uplinkCells.append(cell) }
        }
        guard uplinkCells.count == 3 else { return nil }
        uplinkCells.sort { (distances[$0], $0) < (distances[$1], $1) }

        func center(of cell: Int) -> CGPoint {
            CGPoint(
                x: Self.interior.minX + (CGFloat(cell % columns) + 0.5) * Self.cellWidth,
                y: Self.interior.minY + (CGFloat(cell / columns) + 0.5) * Self.cellHeight
            )
        }

        self.seed = seed
        spawn = center(of: spawnCell)
        exit = center(of: exitCell)
        var uplinks: [CGPoint] = []
        for cell in uplinkCells {
            let point = center(of: cell)
            let dx = random.int(in: -20...20)
            let dy = random.int(in: -20...20)
            uplinks.append(CGPoint(x: point.x + CGFloat(dx), y: point.y + CGFloat(dy)))
        }
        self.uplinks = uplinks
        let walls = Self.mergedWalls(closedRight: closedRight, closedUp: closedUp)
        self.walls = walls

        var hazards: [Hazard] = []
        if withHazards {
            let target = random.int(in: 4...6)
            let keepClear = [spawn, exit] + uplinks
            for cell in cells where hazards.count < target && !uplinkCells.contains(cell) {
                let point = center(of: cell)
                let dx = random.int(in: -30...30)
                let dy = random.int(in: -34...34)
                let radius = CGFloat(random.int(in: 24...35))
                let position = CGPoint(x: point.x + CGFloat(dx), y: point.y + CGFloat(dy))
                if keepClear.allSatisfy({ Self.distance($0, position) >= 110 }),
                   walls.allSatisfy({ Self.distance(position, to: $0) >= radius + 8 }) {
                    hazards.append(Hazard(position: position, radius: radius))
                }
            }
            guard hazards.count >= 3 else { return nil }
        }
        self.hazards = hazards
    }

    /// Joins neighboring wall segments into single long walls.
    private static func mergedWalls(closedRight: [Bool], closedUp: [Bool]) -> [CGRect] {
        let half = wallThickness / 2
        var walls: [CGRect] = []

        // Ends reach half a thickness further so corners meet, but stop at the frame.
        func span(_ start: Int, _ end: Int, origin: CGFloat, step: CGFloat, count: Int) -> (CGFloat, CGFloat) {
            (
                origin + CGFloat(start) * step - (start == 0 ? 0 : half),
                origin + CGFloat(end) * step + (end == count ? 0 : half)
            )
        }

        for column in 0..<(columns - 1) {
            var start: Int?
            for row in 0...rows {
                let isClosed = row < rows && closedRight[row * columns + column]
                if isClosed {
                    start = start ?? row
                } else if let first = start {
                    let (low, high) = span(first, row, origin: interior.minY, step: cellHeight, count: rows)
                    let x = interior.minX + CGFloat(column + 1) * cellWidth
                    walls.append(CGRect(x: x - half, y: low, width: wallThickness, height: high - low))
                    start = nil
                }
            }
        }
        for row in 0..<(rows - 1) {
            var start: Int?
            for column in 0...columns {
                let isClosed = column < columns && closedUp[row * columns + column]
                if isClosed {
                    start = start ?? column
                } else if let first = start {
                    let (low, high) = span(first, column, origin: interior.minX, step: cellWidth, count: columns)
                    let y = interior.minY + CGFloat(row + 1) * cellHeight
                    walls.append(CGRect(x: low, y: y - half, width: high - low, height: wallThickness))
                    start = nil
                }
            }
        }
        return walls
    }

    // MARK: - Solvability

    /// Floods outward from the spawn and checks that the marble can reach everything
    /// with room to spare around walls and hazards.
    private var isSolvable: Bool {
        let step: CGFloat = 10
        let area = Self.interior
        let columns = Int(area.width / step)
        let rows = Int(area.height / step)
        let clearance = Self.marbleRadius + 7

        func isOpen(_ column: Int, _ row: Int) -> Bool {
            let point = CGPoint(x: area.minX + CGFloat(column) * step, y: area.minY + CGFloat(row) * step)
            return area.insetBy(dx: clearance, dy: clearance).contains(point)
                && walls.allSatisfy { Self.distance(point, to: $0) >= clearance }
                && hazards.allSatisfy {
                    Self.distance(point, $0.position) >= $0.radius * Self.hazardHitScale + clearance
                }
        }
        func index(of point: CGPoint) -> Int {
            let column = Int(((point.x - area.minX) / step).rounded())
            let row = Int(((point.y - area.minY) / step).rounded())
            return row * columns + column
        }

        var reached = [Bool](repeating: false, count: columns * rows)
        var stack = [index(of: spawn)]
        reached[stack[0]] = true
        while let cell = stack.popLast() {
            let column = cell % columns
            let row = cell / columns
            for (nextColumn, nextRow) in [(column - 1, row), (column + 1, row), (column, row - 1), (column, row + 1)] {
                guard (0..<columns).contains(nextColumn), (0..<rows).contains(nextRow) else { continue }
                let next = nextRow * columns + nextColumn
                if !reached[next], isOpen(nextColumn, nextRow) {
                    reached[next] = true
                    stack.append(next)
                }
            }
        }
        return (uplinks + [exit]).allSatisfy { reached[index(of: $0)] }
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = a.x - b.x
        let dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }

    private static func distance(_ point: CGPoint, to rect: CGRect) -> CGFloat {
        distance(point, CGPoint(
            x: min(max(point.x, rect.minX), rect.maxX),
            y: min(max(point.y, rect.minY), rect.maxY)
        ))
    }
}

/// SplitMix64 seeded from text. Swift's own hashing and shuffling aren't guaranteed to
/// give the same results between launches or releases, so seeds can't rely on them.
private struct SeededRandom {
    private var state: UInt64

    init(text: String) {
        // FNV-1a
        state = text.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01b3 }
    }

    private mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var value = state
        value = (value ^ (value >> 30)) &* 0xbf58_476d_1ce4_e5b9
        value = (value ^ (value >> 27)) &* 0x94d0_49bb_1331_11eb
        return value ^ (value >> 31)
    }

    mutating func int(in range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.count))
    }

    mutating func shuffle<Element>(_ items: inout [Element]) {
        guard items.count > 1 else { return }
        for index in stride(from: items.count - 1, through: 1, by: -1) {
            items.swapAt(index, int(in: 0...index))
        }
    }
}
