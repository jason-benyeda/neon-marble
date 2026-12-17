import UIKit

/// Procedurally drawn artwork for the arena. Everything is rendered once into
/// textures, so the scene needs no image assets and no per-frame vector drawing.
enum ArenaArt {
    static let cyan = UIColor(red: 0.20, green: 0.92, blue: 1.00, alpha: 1)
    static let magenta = UIColor(red: 1.00, green: 0.13, blue: 0.56, alpha: 1)
    static let amber = UIColor(red: 1.00, green: 0.80, blue: 0.30, alpha: 1)
    static let violet = UIColor(red: 0.45, green: 0.30, blue: 1.00, alpha: 1)

    // MARK: - Arena

    /// The floor: hex plating, circuit traces, and the walls' shadows and light spill.
    /// `walls` and `route` are in scene coordinates (y up). The route runs from spawn to exit.
    static func floor(size: CGSize, walls: [CGRect], route: [CGPoint]) -> UIImage {
        texture(size, opaque: true) { context in
            let bounds = CGRect(origin: .zero, size: size)
            let route = route.map { CGPoint(x: $0.x, y: size.height - $0.y) }
            context.setFillColor(UIColor(red: 0.012, green: 0.016, blue: 0.05, alpha: 1).cgColor)
            context.fill(bounds)
            radial(context, center: CGPoint(x: size.width * 0.5, y: size.height * 0.5), radius: 620, stops: [
                (0, UIColor(red: 0.07, green: 0.10, blue: 0.24, alpha: 1)),
                (1, UIColor(red: 0.012, green: 0.016, blue: 0.05, alpha: 1))
            ])
            // Color zones guide the eye from the spawn to the exit.
            radial(context, center: route[0], radius: 330, stops: [
                (0, violet.withAlphaComponent(0.22)), (1, violet.withAlphaComponent(0))
            ])
            radial(context, center: route[route.count - 1], radius: 360, stops: [
                (0, cyan.withAlphaComponent(0.20)), (1, cyan.withAlphaComponent(0))
            ])

            context.saveGState()
            context.clip(to: bounds.insetBy(dx: 33, dy: 33))
            drawHexPlating(context, size: size)
            drawCircuits(context, route: route)
            context.restoreGState()

            for wall in walls.map({ flipped($0, in: size) }) {
                let shape = UIBezierPath(roundedRect: wall, cornerRadius: 10).cgPath
                context.saveGState()
                context.setShadow(offset: .zero, blur: 42, color: cyan.withAlphaComponent(0.46).cgColor)
                context.setFillColor(UIColor.black.cgColor)
                context.addPath(shape)
                context.fillPath()
                context.setShadow(offset: CGSize(width: 6, height: 10), blur: 13, color: UIColor.black.cgColor)
                context.addPath(shape)
                context.fillPath()
                context.restoreGState()
            }
        }
    }

    private static func drawHexPlating(_ context: CGContext, size: CGSize) {
        let radius: CGFloat = 30
        let stepX = radius * 1.5
        let stepY = radius * CGFloat(3).squareRoot()
        for column in 0...Int(size.width / stepX) + 1 {
            for row in 0...Int(size.height / stepY) + 1 {
                let center = CGPoint(
                    x: CGFloat(column) * stepX,
                    y: CGFloat(row) * stepY + (column.isMultiple(of: 2) ? 0 : stepY / 2)
                )
                let path = hexagon(center: center, radius: radius - 1.5)
                // Cheap fixed hash, so the plating looks varied but never changes.
                let hash = (column * 73 + row * 151 + column * row * 37) % 29
                let shade: UIColor = switch hash {
                case 0: cyan.withAlphaComponent(0.045)
                case 1: violet.withAlphaComponent(0.08)
                default: UIColor(white: 1, alpha: CGFloat(hash % 5) * 0.006)
                }
                context.setFillColor(shade.cgColor)
                context.addPath(path.cgPath)
                context.fillPath()
                context.setStrokeColor(UIColor(red: 0.4, green: 0.65, blue: 1, alpha: 0.11).cgColor)
                context.setLineWidth(1)
                context.addPath(path.cgPath)
                context.strokePath()
            }
        }
    }

    /// Decorative traces linking the spawn, uplinks, and exit in order.
    private static func drawCircuits(_ context: CGContext, route: [CGPoint]) {
        let traces = zip(route, route.dropFirst()).enumerated().map { index, ends -> (UIColor, [CGPoint]) in
            let (start, end) = ends
            // Run straight along the longer axis, then finish on a diagonal.
            let dx = end.x - start.x
            let dy = end.y - start.y
            let diagonal = min(abs(dx), abs(dy))
            let bend = abs(dx) > abs(dy)
                ? CGPoint(x: end.x - (dx < 0 ? -diagonal : diagonal), y: start.y)
                : CGPoint(x: start.x, y: end.y - (dy < 0 ? -diagonal : diagonal))
            return (index.isMultiple(of: 2) ? violet : cyan, [start, bend, end])
        }
        for (color, points) in traces {
            for lane in 0..<3 {
                let shift = CGFloat(lane) * 7
                context.saveGState()
                context.translateBy(x: shift, y: shift)
                context.setStrokeColor(color.withAlphaComponent(0.15 - CGFloat(lane) * 0.04).cgColor)
                context.setLineWidth(1.5)
                context.addLines(between: points)
                context.strokePath()
                context.setFillColor(color.withAlphaComponent(0.5).cgColor)
                for end in [points[0], points[points.count - 1]] {
                    context.fillEllipse(in: CGRect(x: end.x - 3, y: end.y - 3, width: 6, height: 6))
                }
                context.restoreGState()
            }
        }
    }

    // MARK: - Objects

    /// A soft white light; tint it with the decal material.
    static let glow: UIImage = texture(CGSize(width: 128, height: 128)) { context in
        radial(context, center: CGPoint(x: 64, y: 64), radius: 64, stops: [
            (0, UIColor(white: 1, alpha: 1)),
            (0.25, UIColor(white: 1, alpha: 0.5)),
            (0.6, UIColor(white: 1, alpha: 0.12)),
            (1, UIColor(white: 1, alpha: 0))
        ])
    }

    static let shockwave: UIImage = texture(CGSize(width: 128, height: 128)) { context in
        radial(context, center: CGPoint(x: 64, y: 64), radius: 64, stops: [
            (0, UIColor(white: 1, alpha: 0)),
            (0.7, UIColor(white: 1, alpha: 0.05)),
            (0.9, UIColor(white: 1, alpha: 0.9)),
            (1, UIColor(white: 1, alpha: 0))
        ])
    }

    /// Spiral arms, used by both the hazards and the exit portal.
    static func vortex(radius: CGFloat, color: UIColor, arms: Int) -> UIImage {
        centered(radius: radius) { context in
            radial(context, center: .zero, radius: radius, stops: [
                (0, .black), (0.3, UIColor(red: 0.05, green: 0.01, blue: 0.15, alpha: 1)),
                (0.58, color.withAlphaComponent(0.52)), (1, UIColor(red: 0.04, green: 0.01, blue: 0.13, alpha: 1))
            ])
            context.scaleBy(x: radius, y: radius)
            context.setFillColor(color.lighter(0.42).cgColor)
            for _ in 0..<arms {
                context.rotate(by: .pi * 2 / CGFloat(arms))
                context.move(to: CGPoint(x: 0.28, y: 0))
                context.addCurve(to: CGPoint(x: -0.71, y: -0.58),
                                 control1: CGPoint(x: 0.28, y: -0.41), control2: CGPoint(x: -0.23, y: -0.78))
                context.addCurve(to: CGPoint(x: 0.28, y: 0),
                                 control1: CGPoint(x: -0.18, y: -0.96), control2: CGPoint(x: 0.59, y: -0.51))
                context.fillPath()
            }
            context.setStrokeColor(color.lighter(0.7).cgColor)
            context.setLineWidth(0.065)
            context.strokeEllipse(in: CGRect(x: -0.28, y: -0.28, width: 0.56, height: 0.56))
        }
    }

    /// A serrated ring that marks hazards as dangerous by shape as well as color.
    static func sawRing(radius: CGFloat, color: UIColor) -> UIImage {
        centered(radius: radius + 10) { context in
            let teeth = 10
            let path = UIBezierPath()
            for tooth in 0..<teeth {
                let start = CGFloat(tooth) / CGFloat(teeth) * .pi * 2
                let next = CGFloat(tooth + 1) / CGFloat(teeth) * .pi * 2
                let tip = CGPoint(x: cos(start) * (radius + 6), y: sin(start) * (radius + 6))
                tooth == 0 ? path.move(to: tip) : path.addLine(to: tip)
                path.addLine(to: CGPoint(x: cos(next) * (radius - 3), y: sin(next) * (radius - 3)))
            }
            path.close()
            path.append(UIBezierPath(arcCenter: .zero, radius: radius - 6, startAngle: 0, endAngle: .pi * 2, clockwise: true))
            path.usesEvenOddFillRule = true
            context.setShadow(offset: .zero, blur: 10, color: color.cgColor)
            context.setFillColor(color.lighter(0.15).cgColor)
            context.addPath(path.cgPath)
            context.fillPath(using: .evenOdd)
            context.saveGState()
            path.addClip()
            radial(context, center: .zero, radius: radius + 6, stops: [
                ((radius - 6) / (radius + 6), color.lighter(0.6)),
                ((radius - 1) / (radius + 6), color), (1, color.lighter(0.3))
            ])
            context.restoreGState()
            context.setShadow(offset: .zero, blur: 0, color: nil)
            context.setStrokeColor(color.lighter(0.8).cgColor)
            context.setLineWidth(1.3)
            context.addPath(path.cgPath)
            context.strokePath()
        }
    }

    /// A ring broken into segments.
    static func segmentedRing(radius: CGFloat, color: UIColor, segments: Int, width: CGFloat) -> UIImage {
        centered(radius: radius + 10) { context in
            context.setShadow(offset: .zero, blur: 9, color: color.cgColor)
            context.setStrokeColor(color.lighter(0.25).cgColor)
            context.setLineWidth(width)
            let slice = CGFloat.pi * 2 / CGFloat(segments)
            for segment in 0..<segments {
                let start = CGFloat(segment) * slice
                context.addArc(center: .zero, radius: radius, startAngle: start, endAngle: start + slice * 0.68, clockwise: false)
                context.strokePath()
            }
        }
    }

    static func uplinkPad(radius: CGFloat, color: UIColor) -> UIImage {
        centered(radius: radius + 10) { context in
            let path = hexagon(center: .zero, radius: radius).cgPath
            context.saveGState()
            context.setShadow(offset: .zero, blur: 14, color: color.cgColor)
            context.setFillColor(UIColor(red: 0.14, green: 0.10, blue: 0.05, alpha: 1).cgColor)
            context.addPath(path)
            context.fillPath()
            context.restoreGState()
            context.saveGState()
            context.addPath(path)
            context.clip()
            let gold = makeGradient([(0, color.lighter(0.72)), (0.55, color), (1, .orange)])
            context.drawLinearGradient(gold, start: CGPoint(x: 0, y: -radius),
                                       end: CGPoint(x: 0, y: radius), options: [])
            context.restoreGState()
            context.setFillColor(UIColor(red: 0.23, green: 0.09, blue: 0.04, alpha: 1).cgColor)
            context.addPath(hexagon(center: .zero, radius: radius - 5).cgPath)
            context.fillPath()
            context.setStrokeColor(color.lighter(0.65).cgColor)
            context.setLineWidth(1.6)
            context.addPath(path)
            context.strokePath()
        }
    }

    static let lock = centered(radius: 22) { context in
        let dark = UIColor(red: 0.035, green: 0.086, blue: 0.19, alpha: 1).cgColor
        context.setFillColor(dark)
        context.fillEllipse(in: CGRect(x: -21, y: -21, width: 42, height: 42))
        context.setStrokeColor(cyan.lighter(0.6).cgColor)
        context.setLineWidth(4)
        context.addArc(center: CGPoint(x: 0, y: -4), radius: 7, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
        context.strokePath()
        context.setFillColor(cyan.lighter(0.6).cgColor)
        context.addPath(UIBezierPath(roundedRect: CGRect(x: -11, y: -4, width: 22, height: 15), cornerRadius: 3).cgPath)
        context.fillPath()
        context.setFillColor(dark)
        context.fill(CGRect(x: -2, y: 0, width: 4, height: 7))
    }

    static let shadow = centered(radius: 29) { context in
        radial(context, center: .zero, radius: 29, stops: [
            (0, .black), (0.58, UIColor.black.withAlphaComponent(0.88)), (1, .clear)
        ])
    }

    static func label(_ text: String) -> UIImage {
        centered(radius: 32) { _ in
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: text.count == 1 ? 33 : 24, weight: .black),
                .foregroundColor: UIColor.white
            ]
            let size = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2), withAttributes: attrs)
        }
    }

    private static func texture(_ size: CGSize, opaque: Bool = false, draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = opaque
        let image = UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }
        return image
    }

    private static func centered(radius: CGFloat, draw: (CGContext) -> Void) -> UIImage {
        texture(CGSize(width: radius * 2, height: radius * 2)) { context in
            context.translateBy(x: radius, y: radius)
            draw(context)
        }
    }

    private static func flipped(_ rect: CGRect, in size: CGSize) -> CGRect {
        CGRect(x: rect.minX, y: size.height - rect.maxY, width: rect.width, height: rect.height)
    }

    private static func hexagon(center: CGPoint, radius: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        for corner in 0..<6 {
            let angle = CGFloat(corner) * .pi / 3
            let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            corner == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.close()
        return path
    }

    private static func makeGradient(_ stops: [(CGFloat, UIColor)]) -> CGGradient {
        CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: stops.map { $0.1.cgColor } as CFArray,
            locations: stops.map { $0.0 }
        )!
    }

    private static func radial(_ context: CGContext, center: CGPoint, radius: CGFloat, stops: [(CGFloat, UIColor)]) {
        context.drawRadialGradient(
            makeGradient(stops), startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: []
        )
    }
}

private extension UIColor {
    /// Mixes the color toward white.
    func lighter(_ amount: CGFloat) -> UIColor {
        var (red, green, blue, alpha) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return UIColor(
            red: red + (1 - red) * amount,
            green: green + (1 - green) * amount,
            blue: blue + (1 - blue) * amount,
            alpha: alpha
        )
    }
}
