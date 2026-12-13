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

            drawHexPlating(context, size: size)
            drawCircuits(context, route: route)

            for wall in walls.map({ flipped($0, in: size) }) {
                let shape = UIBezierPath(roundedRect: wall, cornerRadius: 10).cgPath
                context.saveGState()
                context.setShadow(offset: .zero, blur: 70, color: cyan.withAlphaComponent(0.55).cgColor)
                context.setFillColor(UIColor.black.cgColor)
                context.addPath(shape)
                context.fillPath()
                context.setShadow(offset: CGSize(width: 14, height: 18), blur: 24, color: UIColor.black.cgColor)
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

    private static func drawPanel(_ context: CGContext, path: UIBezierPath, bounds: CGRect) {
        fillPanel(context, path: path, bounds: bounds)
        bevelPanel(context, path: path)
    }

    private static func fillPanel(_ context: CGContext, path: UIBezierPath, bounds: CGRect) {
        context.saveGState()
        path.addClip()
        let gradient = makeGradient([
            (0, UIColor(red: 0.27, green: 0.36, blue: 0.54, alpha: 1)),
            (0.5, UIColor(red: 0.13, green: 0.18, blue: 0.32, alpha: 1)),
            (1, UIColor(red: 0.07, green: 0.09, blue: 0.20, alpha: 1))
        ])
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: bounds.minX, y: bounds.minY),
            end: CGPoint(x: bounds.minX + min(bounds.width, 300), y: bounds.maxY),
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
        context.setLineWidth(8)
        context.addPath(path.cgPath)
        context.strokePath()
        context.setShadow(offset: .zero, blur: 16, color: cyan.cgColor)
        context.setStrokeColor(cyan.cgColor)
        context.setLineWidth(3.5)
        context.addPath(path.cgPath)
        context.strokePath()
        context.setStrokeColor(UIColor(white: 1, alpha: 0.9).cgColor)
        context.setLineWidth(1.3)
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
                case 0: cyan.withAlphaComponent(0.10)
                case 1: violet.withAlphaComponent(0.16)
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
                context.setStrokeColor(color.withAlphaComponent(0.30 - CGFloat(lane) * 0.07).cgColor)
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
                (0, .black),
                (0.35, color.withAlphaComponent(0.35)),
                (1, color.withAlphaComponent(0.08))
            ])
            context.setLineCap(.round)
            context.setShadow(offset: .zero, blur: 8, color: color.cgColor)
            for arm in 0..<arms {
                let start = CGFloat(arm) / CGFloat(arms) * .pi * 2
                var previous: CGPoint?
                for step in 0...26 {
                    let progress = CGFloat(step) / 26
                    let distance = radius * (0.22 + progress * 0.7)
                    let angle = start + progress * 2.5
                    let point = CGPoint(x: cos(angle) * distance, y: sin(angle) * distance)
                    if let previous {
                        context.setStrokeColor(color.lighter(0.65 * (1 - progress)).withAlphaComponent(1 - progress * 0.85).cgColor)
                        context.setLineWidth(1 + (1 - progress) * 2.5)
                        context.move(to: previous)
                        context.addLine(to: point)
                        context.strokePath()
                    }
                    previous = point
                }
            }
        }
    }

    /// A serrated ring that marks hazards as dangerous by shape as well as color.
    static func sawRing(radius: CGFloat, color: UIColor) -> SKTexture {
        centered(radius: radius + 10) { context in
            let teeth = 12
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
            radial(context, center: .zero, radius: radius, stops: [
                (0, color.withAlphaComponent(0.5)), (1, color.withAlphaComponent(0.06))
            ])
            context.restoreGState()
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(2.5)
            context.addPath(path)
            context.strokePath()
        }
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
            float rim = pow(1.0 - n.z, 2.5);
            float shine = pow(max(dot(n, normalize(light + vec3(0.0, 0.0, 1.0))), 0.0), 60.0);

            vec3 color = mix(vec3(0.20, 0.27, 0.42), vec3(0.90, 0.96, 1.0), diffuse);
            color = mix(color, vec3(0.0, 0.55, 0.80) * (0.5 + diffuse), lineA);
            color = mix(color, vec3(1.0, 0.10, 0.52) * (0.65 + 0.6 * diffuse), lineB);
            color += vec3(0.15, 0.80, 1.0) * rim * 0.8 + vec3(shine);

            float edge = 1.0 - smoothstep(0.93, 1.0, r);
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
