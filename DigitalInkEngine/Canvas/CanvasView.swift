import UIKit
import InkCore

final class CanvasView: UIView {
    private let pipeline = InkInputPipeline()
    private let pageTransform = PageTransform()

    private var completedStrokes: [InkStroke] = []
    private var activeStroke: InkStroke?
    private let activeLayer = CAShapeLayer()

    // Static layers: completed strokes and the grid are rasterized once and
    // only the active stroke is redrawn per frame.
    private var completedImage: UIImage?
    private var gridImage: UIImage?
    private var cachedSize: CGSize = .zero

    // Lightweight frame pacing diagnostics used before the stage-1B HUD exists.
    private var displayLink: CADisplayLink?
    private var lastFrameTimestamp: CFTimeInterval = 0
    private var frameIntervals: [Double] = []
    private var lastDiagnosticsWrite: TimeInterval = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .white
        isOpaque = true
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityIdentifier = "canvasView"
        accessibilityLabel = "Canvas"
        accessibilityTraits = .allowsDirectInteraction

        activeLayer.fillColor = nil
        activeLayer.strokeColor = UIColor.black.cgColor
        activeLayer.lineWidth = 3
        activeLayer.lineCap = .round
        activeLayer.lineJoin = .round
        activeLayer.contentsScale = UIScreen.main.scale
        layer.addSublayer(activeLayer)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleEnterBackground),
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
        displayLink?.invalidate()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            startDisplayLink()
        } else {
            stopDisplayLink()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        activeLayer.frame = bounds
        if bounds.size != cachedSize {
            cachedSize = bounds.size
            gridImage = nil
            completedImage = nil
            setNeedsDisplay()
        }
        updateActiveLayer()
    }

    override func draw(_ rect: CGRect) {
        if gridImage == nil {
            gridImage = makeGridImage()
        }
        gridImage?.draw(at: bounds.origin)

        if completedImage == nil {
            completedImage = makeCompletedImage(adding: nil)
        }
        completedImage?.draw(at: bounds.origin)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = inkTouch(from: touches) else { return }
        let points = consume(touch: touch, event: event)
        guard let first = points.first else { return }

        var stroke = InkStroke()
        stroke.append(makeInkPoint(from: first))
        for point in points.dropFirst() {
            stroke.append(makeInkPoint(from: point))
        }
        activeStroke = stroke
        updateActiveLayer()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = inkTouch(from: touches) else { return }
        let points = consume(touch: touch, event: event)
        guard !points.isEmpty else { return }

        if activeStroke == nil {
            activeStroke = InkStroke()
        }
        for point in points {
            activeStroke?.append(makeInkPoint(from: point))
        }
        updateActiveLayer()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = inkTouch(from: touches) else { return }
        let points = consume(touch: touch, event: event)
        for point in points {
            activeStroke?.append(makeInkPoint(from: point))
        }

        if var stroke = activeStroke, !stroke.points.isEmpty {
            stroke.finalize()
            completedStrokes.append(stroke)
            appendToCompletedImage(stroke)
        }
        activeStroke = nil
        updateActiveLayer()
        setNeedsDisplay()
        writeDiagnostics(force: true)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        activeStroke = nil
        updateActiveLayer()
        writeDiagnostics(force: true)
    }

    override func touchesEstimatedPropertiesUpdated(_ touches: Set<UITouch>) {
        for touch in touches {
            guard let index = touch.estimationUpdateIndex?.intValue else { continue }
            let replacement = makeInkPoint(touch: touch)
            updatePoint(withEstimationIndex: index, to: replacement)
        }
        updateActiveLayer()
    }

    @objc private func handleEnterBackground() {
        writeDiagnostics(force: true)
        saveSnapshot()
    }

    @discardableResult
    func saveSnapshot() -> URL? {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = window?.screen.scale ?? UIScreen.main.scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)

        let image = renderer.image { context in
            if let gridImage {
                gridImage.draw(at: bounds.origin)
            } else {
                UIColor.white.setFill()
                context.fill(bounds)
            }
            completedImage?.draw(at: bounds.origin)
            InkCGRenderer.draw(
                strokes: [],
                activeStroke: activeStroke,
                in: context.cgContext,
                transform: pageTransform
            )
        }

        guard let data = image.pngData() else { return nil }
        let url = documents.appendingPathComponent("canvas-snapshot.png")
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            return nil
        }

        if let lastStroke = completedStrokes.last,
           let strokeData = try? JSONEncoder().encode(lastStroke) {
            try? strokeData.write(
                to: documents.appendingPathComponent("last-stroke.json"),
                options: .atomic
            )
        }
        return url
    }

    private func inkTouch(from touches: Set<UITouch>) -> UITouch? {
        touches.first(where: { $0.type == .pencil })
    }

    private func consume(touch: UITouch, event: UIEvent?) -> [InkInputPoint] {
        let coalesced = event?.coalescedTouches(for: touch) ?? [touch]
        let events = coalesced.enumerated().map { index, sample in
            RawSampleEvent(
                point: makeInkPoint(touch: sample),
                isCoalesced: coalesced.count > 1 && index > 0,
                isPredicted: false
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
        // Estimated-property updates correct pressure/tilt/azimuth, not the
        // sampled location. Preserve x/y/timestamp so the stroke does not drift.
        if let active = activeStroke,
           let pointIndex = active.points.firstIndex(where: { $0.estimationUpdateIndex == index }) {
            activeStroke?.points[pointIndex].pressure = replacement.force
            activeStroke?.points[pointIndex].altitude = replacement.altitudeAngle
            activeStroke?.points[pointIndex].azimuth = replacement.azimuthAngle
            return
        }

        for strokeIndex in completedStrokes.indices {
            if let pointIndex = completedStrokes[strokeIndex].points.firstIndex(where: { $0.estimationUpdateIndex == index }) {
                completedStrokes[strokeIndex].points[pointIndex].pressure = replacement.force
                completedStrokes[strokeIndex].points[pointIndex].altitude = replacement.altitudeAngle
                completedStrokes[strokeIndex].points[pointIndex].azimuth = replacement.azimuthAngle
                return
            }
        }
    }

    private func updateActiveLayer() {
        guard let stroke = activeStroke, !stroke.points.isEmpty else {
            activeLayer.path = nil
            return
        }

        let rendered = InkCGRenderer.makeStrokePath(for: stroke, transform: pageTransform)
        activeLayer.path = rendered.path
        activeLayer.lineWidth = CGFloat(stroke.width * pageTransform.scale)

        if rendered.isDot {
            activeLayer.fillColor = stroke.color.uiColor.cgColor
            activeLayer.strokeColor = UIColor.clear.cgColor
        } else {
            activeLayer.fillColor = nil
            activeLayer.strokeColor = stroke.color.uiColor.cgColor
        }
    }

    private func appendToCompletedImage(_ stroke: InkStroke) {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = window?.screen.scale ?? UIScreen.main.scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)

        completedImage = renderer.image { context in
            completedImage?.draw(at: bounds.origin)
            InkCGRenderer.draw(
                strokes: [stroke],
                activeStroke: nil,
                in: context.cgContext,
                transform: pageTransform
            )
        }
    }

    private func makeCompletedImage(adding stroke: InkStroke?) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = window?.screen.scale ?? UIScreen.main.scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)

        return renderer.image { context in
            InkCGRenderer.draw(
                strokes: completedStrokes,
                activeStroke: stroke,
                in: context.cgContext,
                transform: pageTransform
            )
        }
    }

    private func makeGridImage() -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = window?.screen.scale ?? UIScreen.main.scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)

        return renderer.image { context in
            UIColor.white.setFill()
            context.fill(bounds)

            let cgContext = context.cgContext
            cgContext.setStrokeColor(UIColor.systemGray5.cgColor)
            cgContext.setLineWidth(0.5 / (window?.screen.scale ?? 2))

            let spacing: CGFloat = 32
            var x: CGFloat = 0
            while x <= bounds.width {
                cgContext.move(to: CGPoint(x: x, y: 0))
                cgContext.addLine(to: CGPoint(x: x, y: bounds.height))
                x += spacing
            }

            var y: CGFloat = 0
            while y <= bounds.height {
                cgContext.move(to: CGPoint(x: 0, y: y))
                cgContext.addLine(to: CGPoint(x: bounds.width, y: y))
                y += spacing
            }

            cgContext.strokePath()
        }
    }

    private func startDisplayLink() {
        stopDisplayLink()
        let link = CADisplayLink(target: self, selector: #selector(frameTick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastFrameTimestamp = 0
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        lastFrameTimestamp = 0
    }

    @objc private func frameTick(_ link: CADisplayLink) {
        defer { lastFrameTimestamp = link.timestamp }
        guard lastFrameTimestamp > 0 else { return }
        let interval = link.timestamp - lastFrameTimestamp
        guard interval > 0, interval < 1 else { return }
        frameIntervals.append(interval)
        if frameIntervals.count > 180 {
            frameIntervals.removeFirst(frameIntervals.count - 180)
        }
    }

    private func writeDiagnostics(force: Bool) {
        let now = CACurrentMediaTime()
        guard force || now - lastDiagnosticsWrite > 1.0 else { return }
        lastDiagnosticsWrite = now
        InputDiagnosticsWriter.write(
            pipeline: pipeline,
            completedStrokes: completedStrokes,
            activeStroke: activeStroke,
            frameIntervals: frameIntervals
        )
    }
}
