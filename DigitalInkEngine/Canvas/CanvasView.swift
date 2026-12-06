import UIKit
import InkCore
import simd

final class CanvasView: UIView, UIGestureRecognizerDelegate {
    private let pipeline = InkInputPipeline()
    private var viewport = Viewport()
    private var pageTransform: PageTransform { viewport.transform }

    private var completedStrokes: [InkStroke] = []
    private var activeStroke: InkStroke?
    private let activeLayer = CAShapeLayer()
    private let predictedLayer = CAShapeLayer()
    private let predictionBuffer = PredictionBuffer()
    private var metalView: InkMetalView?
    private var useMetal = true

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
    private var droppedFrames = 0

    private var isRecording = false
    private var recordedStrokes: [InkStroke] = []
    private(set) var lastTrajectory: TrajectoryRecord?
    private var replayGeneration = 0
    private var replayWorkItems: [DispatchWorkItem] = []
    private var isReplaying = false
    private var pendingActiveStrokeClear = false
    private var recentSampleTimestamps: [TimeInterval] = []
    private var eventDurations: [Double] = []

    private var smoothingEnabled: Bool = {
        if let value = UserDefaults.standard.object(forKey: "ink.filterEnabled.v2") {
            if let bool = value as? Bool {
                return bool
            }
            if let string = value as? String {
                return !(string == "NO" || string == "false" || string == "0")
            }
        }
        return true
    }()

    private var fittingEnabled: Bool = {
        if let value = UserDefaults.standard.object(forKey: "ink.fittingEnabled") as? Bool {
            return value
        }
        return true
    }()

    private var predictionEnabled: Bool = {
        if let value = UserDefaults.standard.object(forKey: "ink.predictionEnabled") as? Bool {
            return value
        }
        return true
    }()

    private var filterMinCutoff: Double = {
        if let value = UserDefaults.standard.object(forKey: "ink.filterMinCutoff") as? NSNumber {
            return value.doubleValue
        }
        return 2.0
    }()

    private var filterBeta: Double = {
        if let value = UserDefaults.standard.object(forKey: "ink.filterBeta") as? NSNumber {
            return value.doubleValue
        }
        return 0.02
    }()

    private lazy var smoothingPipeline = makeSmoothingPipeline()

    private let brushLibrary = BrushLibrary.standard
    private var selectedBrushID: String = {
        UserDefaults.standard.string(forKey: "ink.selectedBrushID") ?? "pen"
    }()
    private var brushWidthScale: Float = {
        if let value = UserDefaults.standard.object(forKey: "ink.brushWidthScale") as? NSNumber {
            return value.floatValue
        }
        return 1
    }()
    private var inkColor: InkColor = {
        let defaults = UserDefaults.standard
        guard let red = defaults.object(forKey: "ink.brushRed") as? NSNumber,
              let green = defaults.object(forKey: "ink.brushGreen") as? NSNumber,
              let blue = defaults.object(forKey: "ink.brushBlue") as? NSNumber else {
            return .black
        }
        return InkColor(
            red: red.floatValue,
            green: green.floatValue,
            blue: blue.floatValue,
            alpha: 1
        )
    }()

    var isCurrentlyRecording: Bool { isRecording }
    var isSmoothingEnabled: Bool { smoothingEnabled }
    var isFittingEnabled: Bool { fittingEnabled }
    var isPredictionEnabled: Bool { predictionEnabled }
    var isMetalEnabled: Bool { useMetal }
    var isMetalAvailable: Bool { metalView != nil }
    var currentBrushID: String { selectedBrushID }
    var currentBrushColor: InkColor { inkColor }
    var currentBrushWidthScale: Float { brushWidthScale }
    var availableBrushes: [BrushConfiguration] { brushLibrary.presets }
    var filterSettings: (minCutoff: Double, beta: Double) {
        (filterMinCutoff, filterBeta)
    }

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

        predictedLayer.fillColor = nil
        predictedLayer.strokeColor = UIColor.black.cgColor
        predictedLayer.lineWidth = 3
        predictedLayer.lineCap = .round
        predictedLayer.lineJoin = .round
        predictedLayer.contentsScale = UIScreen.main.scale
        layer.addSublayer(predictedLayer)

        let persistedMetal = UserDefaults.standard.object(forKey: "ink.metalEnabled") as? Bool
        useMetal = persistedMetal ?? true
        if let metal = InkMetalView(frame: bounds, brushLibrary: brushLibrary) {
            metal.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            metal.isHidden = !useMetal
            addSubview(metal)
            metalView = metal
        } else {
            useMetal = false
        }
        activeLayer.isHidden = useMetal
        predictedLayer.isHidden = useMetal

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.minimumNumberOfTouches = 2
        pinch.delegate = self
        pan.delegate = self
        addGestureRecognizer(pinch)
        addGestureRecognizer(pan)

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
        withDisabledLayerActions {
            activeLayer.frame = bounds
            predictedLayer.frame = bounds
        }
        if bounds.size != cachedSize {
            cachedSize = bounds.size
            gridImage = nil
            completedImage = nil
            setNeedsDisplay()
        }
        viewport.clamp(pageSize: bounds.size, viewSize: bounds.size)
        metalView?.pageTransform = pageTransform
        updateActiveLayer()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        if gridImage == nil {
            gridImage = makeGridImage()
        }
        context.saveGState()
        context.translateBy(
            x: CGFloat(pageTransform.translation.x),
            y: CGFloat(pageTransform.translation.y)
        )
        context.scaleBy(
            x: CGFloat(pageTransform.scale),
            y: CGFloat(pageTransform.scale)
        )
        gridImage?.draw(at: .zero)
        context.restoreGState()

        if !useMetal {
            if completedImage == nil {
                completedImage = makeCompletedImage(adding: nil)
            }
            context.saveGState()
            context.translateBy(
                x: CGFloat(pageTransform.translation.x),
                y: CGFloat(pageTransform.translation.y)
            )
            context.scaleBy(
                x: CGFloat(pageTransform.scale),
                y: CGFloat(pageTransform.scale)
            )
            completedImage?.draw(at: .zero)
            context.restoreGState()
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = inkTouch(from: touches) else { return }
        if isReplaying {
            clearCanvas()
        }
        pendingActiveStrokeClear = false
        clearPrediction()
        let eventStart = CACurrentMediaTime()
        pipeline.beginStroke()
        let points = consume(touch: touch, event: event)
        guard let first = points.first else { return }

        var stroke = makeStrokeMetadata()
        stroke.append(makeInkPoint(from: first))
        for point in points.dropFirst() {
            stroke.append(makeInkPoint(from: point))
        }
        activeStroke = stroke
        updateActiveLayer()
        noteEvent(eventStart)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = inkTouch(from: touches) else { return }
        let eventStart = CACurrentMediaTime()
        let points = consume(touch: touch, event: event)
        guard !points.isEmpty else { return }

        if activeStroke == nil {
            activeStroke = makeStrokeMetadata()
        }
        for point in points {
            activeStroke?.append(makeInkPoint(from: point))
        }
        updateActiveLayer()
        updatePrediction(touch: touch, event: event)
        noteEvent(eventStart)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = inkTouch(from: touches) else { return }
        let eventStart = CACurrentMediaTime()
        clearPrediction()
        let points = consume(touch: touch, event: event)
        for point in points {
            activeStroke?.append(makeInkPoint(from: point))
        }

        if var stroke = activeStroke, !stroke.points.isEmpty {
            stroke.finalize()
            completedStrokes.append(stroke)
            appendToCompletedImage(stroke)
            if isRecording {
                recordedStrokes.append(stroke)
            }
        }
        updateActiveLayer()
        pendingActiveStrokeClear = true
        setNeedsDisplay()
        noteEvent(eventStart)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        clearPrediction()
        pendingActiveStrokeClear = false
        activeStroke = nil
        updateActiveLayer()
        writeDiagnostics(force: true)
    }

    override func touchesEstimatedPropertiesUpdated(_ touches: Set<UITouch>) {
        clearPrediction()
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

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        let anchor = gesture.location(in: self)
        viewport.zoom(
            by: Float(gesture.scale),
            around: SIMD2<Float>(Float(anchor.x), Float(anchor.y)),
            pageSize: bounds.size,
            viewSize: bounds.size
        )
        gesture.scale = 1
        applyViewportChange()
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let delta = gesture.translation(in: self)
        viewport.pan(
            by: SIMD2<Float>(Float(delta.x), Float(delta.y)),
            pageSize: bounds.size,
            viewSize: bounds.size
        )
        gesture.setTranslation(.zero, in: self)
        applyViewportChange()
    }

    private func applyViewportChange() {
        completedImage = nil
        metalView?.pageTransform = pageTransform
        updateActiveLayer()
        updateMetalIfNeeded()
        setNeedsDisplay()
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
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
                context.cgContext.saveGState()
                context.cgContext.translateBy(
                    x: CGFloat(pageTransform.translation.x),
                    y: CGFloat(pageTransform.translation.y)
                )
                context.cgContext.scaleBy(
                    x: CGFloat(pageTransform.scale),
                    y: CGFloat(pageTransform.scale)
                )
                gridImage.draw(at: .zero)
                context.cgContext.restoreGState()
            } else {
                UIColor.white.setFill()
                context.fill(bounds)
            }
            let completedDisplay = completedStrokes.map { displayStroke(for: $0) }
            InkCGRenderer.draw(
                strokes: completedDisplay,
                activeStroke: activeStroke.map { displayStroke(for: $0) },
                brushLibrary: brushLibrary,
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
        let accepted = pipeline.append(events)
        if !accepted.isEmpty {
            recentSampleTimestamps.append(contentsOf: accepted.map(\.timestamp))
            if recentSampleTimestamps.count > 512 {
                recentSampleTimestamps.removeFirst(recentSampleTimestamps.count - 512)
            }
        }
        return accepted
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
            force: Float(touch.force / max(touch.maximumPossibleForce, 0.0001)),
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

    private func makeSmoothingPipeline() -> InkSmoothingPipeline {
        InkSmoothingPipeline(
            enabled: smoothingEnabled,
            parameters: OneEuroFilterParameters(minCutoff: filterMinCutoff, beta: filterBeta)
        )
    }

    private func displayStroke(for stroke: InkStroke) -> InkStroke {
        guard smoothingEnabled else { return stroke }
        var display = stroke
        let filtered = smoothingPipeline.process(stroke.points)
        if fittingEnabled && shouldApplyCurveFitting(filtered) {
            display.points = CatmullRomFitter.fit(points: filtered, spacing: 1.0)
        } else {
            display.points = filtered
        }
        return display
    }

    /// Preserve short strokes and sharp turns (Chinese strokes, hooks) by
    /// skipping Catmull-Rom where it would visibly round a corner.
    private func shouldApplyCurveFitting(_ points: [InkPoint]) -> Bool {
        guard points.count >= 4 else { return false }

        var maximumTurnDegrees = 0.0
        for index in 1..<(points.count - 1) {
            let previous = points[index - 1]
            let current = points[index]
            let next = points[index + 1]

            let v1 = SIMD2<Double>(Double(current.x - previous.x), Double(current.y - previous.y))
            let v2 = SIMD2<Double>(Double(next.x - current.x), Double(next.y - current.y))
            let length1 = simd_length(v1)
            let length2 = simd_length(v2)
            guard length1 > 0.001, length2 > 0.001 else { continue }

            let cosine = max(-1, min(1, simd_dot(v1, v2) / (length1 * length2)))
            let degrees = acos(cosine) * 180.0 / Double.pi
            maximumTurnDegrees = max(maximumTurnDegrees, degrees)
        }

        return maximumTurnDegrees < 35
    }

    private func updatePrediction(touch: UITouch, event: UIEvent?) {
        guard predictionEnabled else {
            clearPrediction()
            return
        }
        guard let predictedTouches = event?.predictedTouches(for: touch),
              !predictedTouches.isEmpty,
              let rawStroke = activeStroke,
              let lastCommitted = rawStroke.points.last else {
            clearPrediction()
            return
        }

        let predictedPoints = predictedTouches.map { predictedTouch in
            makeInkPoint(from: makeInkPoint(touch: predictedTouch))
        }
        predictionBuffer.update(predictedPoints, after: lastCommitted)

        guard !predictionBuffer.predictedPoints.isEmpty else {
            clearPrediction()
            return
        }

        if useMetal {
            updateMetalIfNeeded()
            return
        }

        var predictedStroke = InkStroke(
            brushID: rawStroke.brushID,
            color: rawStroke.color,
            width: rawStroke.width
        )
        predictedStroke.append(lastCommitted)
        predictedStroke.points.append(contentsOf: predictionBuffer.predictedPoints)

        let display = displayStroke(for: predictedStroke)
        let configuration = brushLibrary.configuration(for: display.brushID)
        let samples = BrushEngine.samples(for: display, configuration: configuration)
        let path = InkCGRenderer.makeBrushPath(samples: samples, transform: pageTransform)
        withDisabledLayerActions {
            predictedLayer.path = path
            predictedLayer.fillColor = display.color.uiColor.withAlphaComponent(CGFloat(configuration.opacity)).cgColor
            predictedLayer.strokeColor = nil
        }
    }

    private func clearPrediction() {
        predictionBuffer.clear()
        withDisabledLayerActions {
            predictedLayer.path = nil
        }
        if useMetal {
            updateMetalIfNeeded()
        }
    }

    private func withDisabledLayerActions(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }

    private func updateActiveLayer() {
        guard let rawStroke = activeStroke, !rawStroke.points.isEmpty else {
            withDisabledLayerActions {
                activeLayer.path = nil
            }
            if useMetal {
                updateMetalIfNeeded()
            }
            return
        }

        if useMetal {
            updateMetalIfNeeded()
            return
        }

        let stroke = displayStroke(for: rawStroke)
        let configuration = brushLibrary.configuration(for: stroke.brushID)
        let samples = BrushEngine.samples(for: stroke, configuration: configuration)
        let path = InkCGRenderer.makeBrushPath(samples: samples, transform: pageTransform)
        withDisabledLayerActions {
            activeLayer.path = path
            activeLayer.fillColor = stroke.color.uiColor.withAlphaComponent(CGFloat(configuration.opacity)).cgColor
            activeLayer.strokeColor = nil
        }
    }

    private func appendToCompletedImage(_ stroke: InkStroke) {
        guard !useMetal else { return }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = window?.screen.scale ?? UIScreen.main.scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)
        let display = displayStroke(for: stroke)

        completedImage = renderer.image { context in
            completedImage?.draw(at: bounds.origin)
            InkCGRenderer.draw(
                strokes: [display],
                activeStroke: nil,
                brushLibrary: brushLibrary,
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
        let displayStrokes = completedStrokes.map { displayStroke(for: $0) }
        let displayActive = stroke.map { displayStroke(for: $0) }

        return renderer.image { context in
            InkCGRenderer.draw(
                strokes: displayStrokes,
                activeStroke: displayActive,
                brushLibrary: brushLibrary,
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

        let refreshRate = Double(max(60, UIScreen.main.maximumFramesPerSecond))
        if interval > 1.5 / refreshRate {
            droppedFrames += 1
        }

        if pendingActiveStrokeClear {
            pendingActiveStrokeClear = false
            activeStroke = nil
            updateActiveLayer()
            writeDiagnostics(force: true)
        }
    }

    private func noteEvent(_ start: CFTimeInterval) {
        let milliseconds = (CACurrentMediaTime() - start) * 1000
        eventDurations.append(milliseconds)
        if eventDurations.count > 120 {
            eventDurations.removeFirst(eventDurations.count - 120)
        }
    }

    func metrics() -> CanvasMetrics {
        let sortedFrames = frameIntervals.sorted()
        let frameP95 = sortedFrames.isEmpty
            ? 0
            : sortedFrames[Int(Double(sortedFrames.count - 1) * 0.95)]
        let meanFrame = frameIntervals.isEmpty
            ? 0
            : frameIntervals.reduce(0, +) / Double(frameIntervals.count)
        let fps = meanFrame > 0 ? 1 / meanFrame : 0

        let sortedEvents = eventDurations.sorted()
        let eventP95 = sortedEvents.isEmpty
            ? 0
            : sortedEvents[Int(Double(sortedEvents.count - 1) * 0.95)]

        let diagnostics = pipeline.diagnostics
        let now = diagnostics.lastTimestamp
        let recentSamples = recentSampleTimestamps.filter { now - $0 <= 1.0 }
        let sampleRate = Double(recentSamples.count)

        return CanvasMetrics(
            fps: fps,
            frameIntervalP95: frameP95,
            frameIntervalMax: sortedFrames.last ?? 0,
            droppedFrames: droppedFrames,
            totalSamples: diagnostics.totalSamples,
            coalescedBatches: diagnostics.coalescedBatches,
            sampleGapCount: diagnostics.sampleGapCount,
            completedStrokes: completedStrokes.count,
            lastEventMillis: eventDurations.last ?? 0,
            eventP95Millis: eventP95,
            sampleRate: sampleRate,
            isRecording: isRecording,
            isReplaying: isReplaying
        )
    }

    func startRecording() {
        isRecording = true
        recordedStrokes.removeAll()
        lastTrajectory = nil
        writeDiagnostics(force: true)
    }

    @discardableResult
    func stopRecording() -> URL? {
        guard isRecording else { return nil }
        isRecording = false
        defer { writeDiagnostics(force: true) }
        guard !recordedStrokes.isEmpty else { return nil }

        let record = TrajectoryRecord(
            deviceModel: "\(UIDevice.current.model) \(UIDevice.current.systemVersion)",
            pageWidth: Float(bounds.width),
            pageHeight: Float(bounds.height),
            strokes: recordedStrokes
        )
        lastTrajectory = record

        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
              let data = try? TrajectoryCodec.encode(record) else {
            return nil
        }
        let url = documents.appendingPathComponent("trajectory-latest.json")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    func loadLatestTrajectory() -> TrajectoryRecord? {
        if let lastTrajectory {
            return lastTrajectory
        }
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        let url = documents.appendingPathComponent("trajectory-latest.json")
        guard let data = try? Data(contentsOf: url),
              let record = try? TrajectoryCodec.decode(data) else {
            return nil
        }
        lastTrajectory = record
        return record
    }

    func replayLatest(mode: TrajectoryReplayMode = .realTime) {
        guard let record = loadLatestTrajectory() else { return }
        replay(record, mode: mode)
    }

    func replay(_ record: TrajectoryRecord, mode: TrajectoryReplayMode = .realTime) {
        clearCanvas()
        guard let steps = try? TrajectoryReplayer(record: record).steps(mode: mode) else { return }
        let sourceStrokes = record.strokes.filter { !$0.points.isEmpty }
        guard !sourceStrokes.isEmpty else { return }

        replayGeneration += 1
        let generation = replayGeneration
        isReplaying = true

        for step in steps {
            let item = DispatchWorkItem { [weak self] in
                guard let self, self.replayGeneration == generation else { return }
                guard step.strokeIndex < sourceStrokes.count else { return }
                let source = sourceStrokes[step.strokeIndex]

                if step.isFirstInStroke {
                    var stroke = InkStroke(
                        brushID: source.brushID,
                        color: source.color,
                        width: source.width
                    )
                    stroke.append(step.point)
                    self.activeStroke = stroke
                } else {
                    self.activeStroke?.append(step.point)
                }
                self.updateActiveLayer()

                if step.isLastInStroke, var stroke = self.activeStroke {
                    stroke.finalize()
                    self.completedStrokes.append(stroke)
                    self.appendToCompletedImage(stroke)
                    self.activeStroke = nil
                    self.updateActiveLayer()
                    self.setNeedsDisplay()
                }
            }
            replayWorkItems.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + step.at, execute: item)
        }

        if let last = steps.last {
            let endItem = DispatchWorkItem { [weak self] in
                guard let self, self.replayGeneration == generation else { return }
                self.isReplaying = false
                self.writeDiagnostics(force: true)
            }
            replayWorkItems.append(endItem)
            DispatchQueue.main.asyncAfter(deadline: .now() + last.at + 0.05, execute: endItem)
        }
    }

    private func updateMetalIfNeeded() {
        guard useMetal, let metalView else { return }
        let completedDisplay = completedStrokes.map { displayStroke(for: $0) }
        let activeDisplay = activeStroke.map { displayStroke(for: $0) }
        metalView.update(
            completed: completedDisplay,
            active: activeDisplay,
            predicted: currentPredictedDisplayStroke()
        )
    }

    private func currentPredictedDisplayStroke() -> InkStroke? {
        guard let rawStroke = activeStroke,
              let lastCommitted = rawStroke.points.last,
              !predictionBuffer.predictedPoints.isEmpty else {
            return nil
        }
        var stroke = InkStroke(
            brushID: rawStroke.brushID,
            color: rawStroke.color,
            width: rawStroke.width
        )
        stroke.id = rawStroke.id
        stroke.append(lastCommitted)
        stroke.points.append(contentsOf: predictionBuffer.predictedPoints)
        return displayStroke(for: stroke)
    }

    func toggleMetal() {
        guard let metalView else { return }
        useMetal.toggle()
        UserDefaults.standard.set(useMetal, forKey: "ink.metalEnabled")
        metalView.isHidden = !useMetal
        activeLayer.isHidden = useMetal
        predictedLayer.isHidden = useMetal

        if useMetal {
            metalView.invalidateCache()
            updateMetalIfNeeded()
        } else {
            completedImage = nil
            updateActiveLayer()
        }
        setNeedsDisplay()
    }

    func toggleSmoothing() {
        smoothingEnabled.toggle()
        UserDefaults.standard.set(smoothingEnabled, forKey: "ink.filterEnabled.v2")
        smoothingPipeline = makeSmoothingPipeline()
        if useMetal {
            metalView?.invalidateCache()
        } else {
            completedImage = makeCompletedImage(adding: nil)
        }
        clearPrediction()
        updateActiveLayer()
        setNeedsDisplay()
        writeDiagnostics(force: true)
    }

    func selectBrush(id: String) {
        guard brushLibrary.presets.contains(where: { $0.id == id }) else { return }
        selectedBrushID = id
        UserDefaults.standard.set(id, forKey: "ink.selectedBrushID")
        clearPrediction()
        updateActiveLayer()
    }

    func setBrushColor(_ color: InkColor) {
        inkColor = color
        let defaults = UserDefaults.standard
        defaults.set(color.red, forKey: "ink.brushRed")
        defaults.set(color.green, forKey: "ink.brushGreen")
        defaults.set(color.blue, forKey: "ink.brushBlue")
        clearPrediction()
        updateActiveLayer()
    }

    func setBrushWidthScale(_ scale: Float) {
        brushWidthScale = min(3, max(0.25, scale))
        UserDefaults.standard.set(brushWidthScale, forKey: "ink.brushWidthScale")
        clearPrediction()
        updateActiveLayer()
    }

    private func makeStrokeMetadata() -> InkStroke {
        let configuration = brushLibrary.configuration(for: selectedBrushID)
        return InkStroke(
            brushID: selectedBrushID,
            color: inkColor,
            width: configuration.baseWidth * brushWidthScale
        )
    }

    func setPredictionEnabled(_ enabled: Bool) {
        predictionEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "ink.predictionEnabled")
        if !enabled {
            clearPrediction()
        }
    }

    func updateFilterSettings(minCutoff: Double, beta: Double, fittingEnabled: Bool) {
        filterMinCutoff = min(5, max(0.5, minCutoff))
        filterBeta = min(0.1, max(0, beta))
        self.fittingEnabled = fittingEnabled

        UserDefaults.standard.set(filterMinCutoff, forKey: "ink.filterMinCutoff")
        UserDefaults.standard.set(filterBeta, forKey: "ink.filterBeta")
        UserDefaults.standard.set(fittingEnabled, forKey: "ink.fittingEnabled")

        smoothingPipeline = makeSmoothingPipeline()
        if useMetal {
            metalView?.invalidateCache()
        } else {
            completedImage = makeCompletedImage(adding: nil)
        }
        clearPrediction()
        updateActiveLayer()
        setNeedsDisplay()
        writeDiagnostics(force: true)
    }

    func clearCanvas() {
        replayGeneration += 1
        replayWorkItems.forEach { $0.cancel() }
        replayWorkItems.removeAll()
        isReplaying = false
        pendingActiveStrokeClear = false
        clearPrediction()
        completedStrokes.removeAll()
        activeStroke = nil
        completedImage = nil
        metalView?.invalidateCache()
        updateActiveLayer()
        setNeedsDisplay()
    }

    private func writeDiagnostics(force: Bool) {
        let now = CACurrentMediaTime()
        guard force || now - lastDiagnosticsWrite > 1.0 else { return }
        lastDiagnosticsWrite = now
        InputDiagnosticsWriter.write(
            pipeline: pipeline,
            completedStrokes: completedStrokes,
            activeStroke: activeStroke,
            frameIntervals: frameIntervals,
            metrics: metrics()
        )
    }
}
