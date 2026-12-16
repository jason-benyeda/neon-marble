import SpriteKit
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
    static func floor(size: CGSize, walls: [CGRect], route: [CGPoint]) -> SKTexture {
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

    /// The frame and inner walls as raised, beveled panels with an embedded light tube.
    static func walls(size: CGSize, frame: CGRect, thickness: CGFloat, inner: [CGRect]) -> SKTexture {
        texture(size) { context in
            let outer = flipped(frame, in: size)
            let opening = outer.insetBy(dx: thickness, dy: thickness)
            let framePath = UIBezierPath(roundedRect: outer, cornerRadius: 12)
            framePath.append(UIBezierPath(roundedRect: opening, cornerRadius: 5))
            framePath.usesEvenOddFillRule = true
            drawPanel(context, path: framePath, bounds: outer)
            drawTube(context, path: UIBezierPath(
                roundedRect: outer.insetBy(dx: thickness / 2, dy: thickness / 2), cornerRadius: 8
            ))

            drawTrim(context, size: size)
            let panels = inner.map { flipped($0, in: size) }
            let outlines = panels.map { UIBezierPath(roundedRect: $0, cornerRadius: 7) }
            for (wall, outline) in zip(panels, outlines) {
                fillPanel(context, path: outline, bounds: wall)
            }
            // Bevel the combined outline, so walls that meet look like one piece.
            if let first = outlines.first {
                let combined = outlines.dropFirst().reduce(first.cgPath) { $0.union($1.cgPath) }
                bevelPanel(context, path: UIBezierPath(cgPath: combined))
            }
            for wall in panels {
                let line = UIBezierPath()
                if wall.width > wall.height {
                    line.move(to: CGPoint(x: wall.minX + 14, y: wall.midY))
                    line.addLine(to: CGPoint(x: wall.maxX - 14, y: wall.midY))
                } else {
                    line.move(to: CGPoint(x: wall.midX, y: wall.minY + 14))
                    line.addLine(to: CGPoint(x: wall.midX, y: wall.maxY - 14))
                }
                drawTube(context, path: line)
            }
        }
    }

    private static func drawTrim(_ context: CGContext, size: CGSize) {
        for x: CGFloat in [1, -1] {
            for y: CGFloat in [1, -1] {
                context.saveGState()
                context.translateBy(x: x < 0 ? size.width : 0, y: y < 0 ? size.height : 0)
                context.scaleBy(x: x, y: y)
                context.setStrokeColor(violet.lighter(0.35).cgColor)
                context.setLineWidth(4)
                context.setShadow(offset: .zero, blur: 10, color: violet.cgColor)
                context.addLines(between: [
                    CGPoint(x: 16, y: 96), CGPoint(x: 16, y: 34),
                    CGPoint(x: 34, y: 16), CGPoint(x: 96, y: 16)
                ])
                context.strokePath()
                context.restoreGState()
            }
        }
        context.setFillColor(UIColor(red: 0.45, green: 0.53, blue: 0.75, alpha: 1).cgColor)
        for i in -20...20 {
            let length: CGFloat = i.isMultiple(of: 5) ? 7 : 3
            for y in [18 - length, size.height - 18] {
                context.fill(CGRect(x: size.width / 2 + CGFloat(i * 18), y: y, width: 2, height: length))
            }
        }
    }

    private static func drawPanel(_ context: CGContext, path: UIBezierPath, bounds: CGRect) {
        fillPanel(context, path: path, bounds: bounds)
        bevelPanel(context, path: path)
    }

    private static func fillPanel(_ context: CGContext, path: UIBezierPath, bounds: CGRect) {
        context.saveGState()
        path.addClip()
        let gradient = makeGradient([
            (0, UIColor(red: 0.38, green: 0.49, blue: 0.73, alpha: 1)),
            (0.18, UIColor(red: 0.20, green: 0.29, blue: 0.53, alpha: 1)),
            (0.48, UIColor(red: 0.06, green: 0.08, blue: 0.20, alpha: 1)),
            (0.78, UIColor(red: 0.15, green: 0.24, blue: 0.45, alpha: 1)),
            (1, UIColor(red: 0.03, green: 0.04, blue: 0.11, alpha: 1))
        ])
        let vertical = bounds.height > bounds.width
        context.drawLinearGradient(
            gradient, start: bounds.origin,
            end: CGPoint(x: vertical ? bounds.maxX : bounds.minX, y: vertical ? bounds.minY : bounds.maxY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        context.restoreGState()
    }

    /// A lit edge toward the top left and a dark one toward the bottom right.
    private static func bevelPanel(_ context: CGContext, path: UIBezierPath) {
        context.saveGState()
        path.addClip()
        for (offset, color) in [
            (CGFloat(1.5), UIColor(red: 0.62, green: 0.85, blue: 1, alpha: 0.75)),
            (CGFloat(-1.5), UIColor(white: 0, alpha: 0.65))
        ] {
            context.saveGState()
            context.translateBy(x: offset, y: offset)
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(2)
            context.addPath(path.cgPath)
            context.strokePath()
            context.restoreGState()
        }
        context.restoreGState()
    }

    private static func drawTube(_ context: CGContext, path: UIBezierPath) {
        context.saveGState()
        context.setLineCap(.round)
        context.setStrokeColor(UIColor(red: 0.01, green: 0.02, blue: 0.06, alpha: 1).cgColor)
        context.setLineWidth(11)
        context.addPath(path.cgPath)
        context.strokePath()
        context.setStrokeColor(UIColor(red: 0.05, green: 0.36, blue: 0.85, alpha: 1).cgColor)
        context.setLineWidth(7)
        context.addPath(path.cgPath)
        context.strokePath()
        context.setShadow(offset: .zero, blur: 16, color: cyan.cgColor)
        context.setStrokeColor(cyan.cgColor)
        context.setLineWidth(4.5)
        context.addPath(path.cgPath)
        context.strokePath()
        context.setStrokeColor(UIColor(white: 1, alpha: 0.9).cgColor)
        context.setLineWidth(2)
        context.addPath(path.cgPath)
        context.strokePath()
        context.restoreGState()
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

    /// A soft white light; tint it with `color` and `colorBlendFactor`.
    static let glow: SKTexture = texture(CGSize(width: 128, height: 128)) { context in
        radial(context, center: CGPoint(x: 64, y: 64), radius: 64, stops: [
            (0, UIColor(white: 1, alpha: 1)),
            (0.25, UIColor(white: 1, alpha: 0.5)),
            (0.6, UIColor(white: 1, alpha: 0.12)),
            (1, UIColor(white: 1, alpha: 0))
        ])
    }

    static let shockwave: SKTexture = texture(CGSize(width: 128, height: 128)) { context in
        radial(context, center: CGPoint(x: 64, y: 64), radius: 64, stops: [
            (0, UIColor(white: 1, alpha: 0)),
            (0.7, UIColor(white: 1, alpha: 0.05)),
            (0.9, UIColor(white: 1, alpha: 0.9)),
            (1, UIColor(white: 1, alpha: 0))
        ])
    }

    /// Spiral arms, used by both the hazards and the exit portal.
    static func vortex(radius: CGFloat, color: UIColor, arms: Int) -> SKTexture {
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
    static func sawRing(radius: CGFloat, color: UIColor) -> SKTexture {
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
    static func segmentedRing(radius: CGFloat, color: UIColor, segments: Int, width: CGFloat) -> SKTexture {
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

    static func uplinkPad(radius: CGFloat, color: UIColor) -> SKTexture {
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

    // MARK: - Marble

    /// Shades a flat sprite as a polished sphere. `u_rotation` maps view space to
    /// the marble's own space, so the inlaid bands visibly roll.
    static func marbleShader(rotation: SKUniform) -> SKShader {
        let shader = SKShader(source: """
        void main() {
            vec2 p = v_tex_coord * 2.0 - 1.0;
            float r = length(p);
            vec3 n = vec3(p, sqrt(max(0.0, 1.0 - r * r)));
            vec3 q = u_rotation * n;

            float bandA = min(abs(q.x), abs(q.y));
            float bandB = abs(q.z);
            float lineA = 1.0 - smoothstep(0.05, 0.12, bandA);
            float lineB = 1.0 - smoothstep(0.08, 0.16, bandB);

            vec3 light = normalize(vec3(-0.45, 0.6, 0.75));
            float diffuse = max(dot(n, light), 0.0);
            float rim = smoothstep(0.76, 1.0, r);
            float reflection = 1.0 - smoothstep(0.02, 0.13, abs(2.0 * n.y * n.z - 0.78));
            float shine = pow(max(dot(n, normalize(light + vec3(0.0, 0.0, 1.0))), 0.0), 60.0);

            vec3 color = mix(vec3(0.04, 0.06, 0.24), vec3(0.98, 1.0, 1.0), diffuse);
            color = mix(color, vec3(0.0, 0.72, 1.0) * (0.5 + diffuse), lineA);
            color = mix(color, vec3(1.0, 0.06, 0.58) * (0.65 + 0.6 * diffuse), lineB);
            color += vec3(0.78, 0.94, 1.0) * rim + vec3(shine + 0.35 * reflection);

            float edge = 1.0 - smoothstep(0.965, 1.0, r);
            gl_FragColor = vec4(clamp(color, 0.0, 1.0) * edge, edge) * v_color_mix.a;
        }
        """)
        shader.uniforms = [rotation]
        return shader
    }

    // MARK: - Drawing helpers

    static let blank: SKTexture = texture(CGSize(width: 8, height: 8)) { context in
        context.setFillColor(UIColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
    }

    private static func texture(_ size: CGSize, opaque: Bool = false, draw: (CGContext) -> Void) -> SKTexture {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = opaque
        let image = UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }
        return SKTexture(image: image)
    }

    private static func centered(radius: CGFloat, draw: (CGContext) -> Void) -> SKTexture {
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
