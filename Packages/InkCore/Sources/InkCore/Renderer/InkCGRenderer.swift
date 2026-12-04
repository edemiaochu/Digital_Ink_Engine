import CoreGraphics
import UIKit

/// Minimal Core Graphics renderer used by the P0 prototype. It draws a
/// constant-width centerline with round caps and joins. Pressure-driven width
/// and the Metal path arrive in later stages.
public enum InkCGRenderer {
    public static func makePath(for stroke: InkStroke, transform: PageTransform) -> CGPath {
        let path = CGMutablePath()
        let viewPoints = stroke.points.map { point -> CGPoint in
            let view = transform.viewPoint(fromPage: SIMD2<Float>(point.x, point.y))
            return CGPoint(x: CGFloat(view.x), y: CGFloat(view.y))
        }

        guard let first = viewPoints.first else { return path }
        if viewPoints.count == 1 {
            let radius = CGFloat(stroke.width * transform.scale) / 2
            path.addEllipse(in: CGRect(
                x: first.x - radius,
                y: first.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
            return path
        }

        path.move(to: first)
        for point in viewPoints.dropFirst() {
            path.addLine(to: point)
        }
        return path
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

        let path = makePath(for: stroke, transform: transform)
        if stroke.points.count == 1 {
            context.setFillColor(stroke.color.uiColor.cgColor)
            context.addPath(path)
            context.fillPath()
            return
        }

        context.setStrokeColor(stroke.color.uiColor.cgColor)
        context.setLineWidth(CGFloat(stroke.width * transform.scale))
        context.addPath(path)
        context.strokePath()
    }
}
