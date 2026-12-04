import UIKit
import InkCore

final class CanvasView: UIView {
    private let pipeline = InkInputPipeline()
    private let pageTransform = PageTransform()

    private var completedStrokes: [InkStroke] = []
    private var activeStroke: InkStroke?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .white
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityIdentifier = "canvasView"
        accessibilityLabel = "Canvas"
        accessibilityTraits = .allowsDirectInteraction

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(writeDiagnostics),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard let context = UIGraphicsGetCurrentContext() else { return }

        drawGrid(in: context)
        InkCGRenderer.draw(
            strokes: completedStrokes,
            activeStroke: activeStroke,
            in: context,
            transform: pageTransform
        )
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first(where: { $0.type == .pencil }) else { return }
        let points = consume(touch: touch, event: event, isPredicted: false)
        guard let first = points.first else { return }

        var stroke = InkStroke()
        stroke.append(makeInkPoint(from: first))
        for point in points.dropFirst() {
            stroke.append(makeInkPoint(from: point))
        }
        activeStroke = stroke
        setNeedsDisplay()
        writeDiagnostics()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first(where: { $0.type == .pencil }) else { return }
        let points = consume(touch: touch, event: event, isPredicted: false)
        guard !points.isEmpty else { return }

        if activeStroke == nil {
            activeStroke = InkStroke()
        }
        for point in points {
            activeStroke?.append(makeInkPoint(from: point))
        }
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first(where: { $0.type == .pencil }) else { return }
        let points = consume(touch: touch, event: event, isPredicted: false)
        for point in points {
            activeStroke?.append(makeInkPoint(from: point))
        }

        if var stroke = activeStroke, !stroke.points.isEmpty {
            stroke.finalize()
            completedStrokes.append(stroke)
        }
        activeStroke = nil
        setNeedsDisplay()
        writeDiagnostics()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        activeStroke = nil
        setNeedsDisplay()
        writeDiagnostics()
    }

    override func touchesEstimatedPropertiesUpdated(_ touches: Set<UITouch>) {
        for touch in touches {
            guard let index = touch.estimationUpdateIndex?.intValue else { continue }
            let replacement = makeInkPoint(touch: touch)
            updatePoint(withEstimationIndex: index, to: replacement)
        }
        setNeedsDisplay()
        writeDiagnostics()
    }

    @objc private func writeDiagnostics() {
        InputDiagnosticsWriter.write(
            pipeline: pipeline,
            completedStrokes: completedStrokes,
            activeStroke: activeStroke
        )
    }

    private func consume(touch: UITouch, event: UIEvent?, isPredicted: Bool) -> [InkInputPoint] {
        let coalesced = event?.coalescedTouches(for: touch) ?? [touch]
        let events = coalesced.enumerated().map { index, sample in
            RawSampleEvent(
                point: makeInkPoint(touch: sample),
                isCoalesced: coalesced.count > 1 && index > 0,
                isPredicted: isPredicted
            )
        }
        return pipeline.append(events)
    }

    private func makeInkPoint(from input: InkInputPoint) -> InkPoint {
        InkPoint(
            x: input.position.x,
            y: input.position.y,
            timestamp: input.timestamp,
            pressure: input.force,
            altitude: input.altitudeAngle,
            azimuth: input.azimuthAngle,
            estimationUpdateIndex: input.estimationUpdateIndex
        )
    }

    private func makeInkPoint(touch: UITouch) -> InkInputPoint {
        let location = touch.preciseLocation(in: self)
        let page = pageTransform.pagePoint(
            fromView: SIMD2<Float>(Float(location.x), Float(location.y))
        )
        return InkInputPoint(
            position: page,
            timestamp: touch.timestamp,
            force: Float(touch.force),
            altitudeAngle: Float(touch.altitudeAngle),
            azimuthAngle: Float(touch.azimuthAngle(in: self)),
            estimatedProperties: touch.estimatedProperties,
            estimationUpdateIndex: touch.estimationUpdateIndex?.intValue
        )
    }

    private func updatePoint(withEstimationIndex index: Int, to replacement: InkInputPoint) {
        let updated = InkPoint(
            x: replacement.position.x,
            y: replacement.position.y,
            timestamp: replacement.timestamp,
            pressure: replacement.force,
            altitude: replacement.altitudeAngle,
            azimuth: replacement.azimuthAngle,
            estimationUpdateIndex: index
        )

        if let active = activeStroke,
           let pointIndex = active.points.firstIndex(where: { $0.estimationUpdateIndex == index }) {
            activeStroke?.points[pointIndex] = updated
            return
        }

        for strokeIndex in completedStrokes.indices {
            if let pointIndex = completedStrokes[strokeIndex].points.firstIndex(where: { $0.estimationUpdateIndex == index }) {
                completedStrokes[strokeIndex].points[pointIndex] = updated
                return
            }
        }
    }

    private func drawGrid(in context: CGContext) {
        let spacing: CGFloat = 32
        context.saveGState()
        context.setStrokeColor(UIColor.systemGray5.cgColor)
        context.setLineWidth(0.5 / (window?.screen.scale ?? 2))

        var x: CGFloat = 0
        while x <= bounds.width {
            context.move(to: CGPoint(x: x, y: 0))
            context.addLine(to: CGPoint(x: x, y: bounds.height))
            x += spacing
        }

        var y: CGFloat = 0
        while y <= bounds.height {
            context.move(to: CGPoint(x: 0, y: y))
            context.addLine(to: CGPoint(x: bounds.width, y: y))
            y += spacing
        }

        context.strokePath()
        context.restoreGState()
    }
}
