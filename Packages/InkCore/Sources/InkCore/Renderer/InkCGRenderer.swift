import CoreGraphics
import UIKit

/// Minimal Core Graphics renderer used by the P0 prototype. It draws a
/// constant-width centerline with round caps and joins. Pressure-driven width
/// and the Metal path arrive in later stages.
public enum InkCGRenderer {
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

        let viewPoints = stroke.points.map {
            let page = SIMD2<Float>($0.x, $0.y)
            let view = transform.viewPoint(fromPage: page)
            return CGPoint(x: CGFloat(view.x), y: CGFloat(view.y))
        }

        context.setStrokeColor(stroke.color.uiColor.cgColor)
        context.setLineWidth(CGFloat(stroke.width * transform.scale))

        if viewPoints.count == 1, let point = viewPoints.first {
            let radius = CGFloat(stroke.width * transform.scale) / 2
            context.setFillColor(stroke.color.uiColor.cgColor)
            context.fillEllipse(in: CGRect(
                x: point.x - radius,
                y: point.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
            return
        }

        context.beginPath()
        context.move(to: viewPoints[0])
        for point in viewPoints.dropFirst() {
            context.addLine(to: point)
        }
        context.strokePath()
    }
}
