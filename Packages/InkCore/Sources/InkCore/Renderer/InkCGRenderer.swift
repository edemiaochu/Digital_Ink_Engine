import CoreGraphics
import UIKit

public struct RenderedStrokePath {
    public let path: CGPath
    public let isDot: Bool

    public init(path: CGPath, isDot: Bool) {
        self.path = path
        self.isDot = isDot
    }
}

/// Minimal Core Graphics renderer used by the P0 prototype. It draws a
/// constant-width centerline with round caps and joins. Pressure-driven width
/// and the Metal path arrive in later stages.
public enum InkCGRenderer {
    public static func makeStrokePath(for stroke: InkStroke, transform: PageTransform) -> RenderedStrokePath {
        let path = CGMutablePath()
        let viewPoints = stroke.points.map { point -> CGPoint in
            let view = transform.viewPoint(fromPage: SIMD2<Float>(point.x, point.y))
            return CGPoint(x: CGFloat(view.x), y: CGFloat(view.y))
        }

        guard let first = viewPoints.first else {
            return RenderedStrokePath(path: path, isDot: false)
        }

        // Slow Pencil movement can produce many sub-pixel samples. Stroking a
        // dense polyline produces overlapping antialiased edges (visible as a
        // ring on the inside of tight arcs), so simplify for rendering while
        // keeping the raw samples intact.
        var simplified: [CGPoint] = [first]
        let minimumDistanceSquared: CGFloat = 0.75 * 0.75
        for point in viewPoints.dropFirst() {
            guard let last = simplified.last else { continue }
            let dx = point.x - last.x
            let dy = point.y - last.y
            if dx * dx + dy * dy >= minimumDistanceSquared {
                simplified.append(point)
            }
        }
        guard let simplifiedFirst = simplified.first else {
            return RenderedStrokePath(path: path, isDot: false)
        }
        if simplified.count == 1 {
            let radius = CGFloat(stroke.width * transform.scale) / 2
            path.addEllipse(in: CGRect(
                x: simplifiedFirst.x - radius,
                y: simplifiedFirst.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
            return RenderedStrokePath(path: path, isDot: true)
        }

        if let last = viewPoints.last, let simplifiedLast = simplified.last,
           last.x != simplifiedLast.x || last.y != simplifiedLast.y {
            let dx = last.x - simplifiedLast.x
            let dy = last.y - simplifiedLast.y
            if dx * dx + dy * dy >= 0.0001 {
                simplified.append(last)
            }
        }

        // Draw each segment as its own round-capped subpath. A single stroked
        // polyline can self-intersect on the inside of sharp/fast turns and
        // leave a ring-shaped hole; opaque round caps cover the joins instead.
        for index in 1..<simplified.count {
            path.move(to: simplified[index - 1])
            path.addLine(to: simplified[index])
        }
        return RenderedStrokePath(path: path, isDot: false)
    }

    public static func makePath(for stroke: InkStroke, transform: PageTransform) -> CGPath {
        makeStrokePath(for: stroke, transform: transform).path
    }

    public static func draw(
        strokes: [InkStroke],
        activeStroke: InkStroke?,
        in context: CGContext,
        transform: PageTransform
    ) {
        context.saveGState()
        context.setLineCap(.round)
        context.setLineJoin(.round)

        for stroke in strokes {
            draw(stroke: stroke, in: context, transform: transform)
        }
        if let activeStroke {
            draw(stroke: activeStroke, in: context, transform: transform)
        }

        context.restoreGState()
    }

    private static func draw(stroke: InkStroke, in context: CGContext, transform: PageTransform) {
        guard !stroke.points.isEmpty else { return }

        let rendered = makeStrokePath(for: stroke, transform: transform)
        if rendered.isDot {
            context.setFillColor(stroke.color.uiColor.cgColor)
            context.addPath(rendered.path)
            context.fillPath()
            return
        }

        context.setStrokeColor(stroke.color.uiColor.cgColor)
        context.setLineWidth(CGFloat(stroke.width * transform.scale))
        context.addPath(rendered.path)
        context.strokePath()
    }
}
