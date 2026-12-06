import Foundation
import InkCore

struct InputDiagnosticsSnapshot: Codable {
    var updatedAt: String
    var totalSamples: Int
    var acceptedSamples: Int
    var duplicateSamples: Int
    var outOfOrderSamples: Int
    var predictedSamples: Int
    var coalescedBatches: Int
    var maxBatchSize: Int
    var sampleGapCount: Int
    var maxSampleGap: Double
    var lastTimestamp: Double
    var completedStrokes: Int
    var activePoints: Int
    var lastStrokePoints: Int
    var lastStrokeForceMin: Float?
    var lastStrokeForceMax: Float?
    var lastStrokeAltitudeMin: Float?
    var lastStrokeAltitudeMax: Float?
    var lastStrokeAzimuthMin: Float?
    var lastStrokeAzimuthMax: Float?
    var frameSamples: Int
    var frameIntervalP95: Double?
    var frameIntervalMax: Double?
    var fps: Double
    var droppedFrames: Int
    var lastEventMillis: Double
    var eventP95Millis: Double
    var sampleRate: Double
    var isRecording: Bool
    var isReplaying: Bool
}

enum InputDiagnosticsWriter {
    static func write(
        pipeline: InkInputPipeline,
        completedStrokes: [InkStroke],
        activeStroke: InkStroke?,
        frameIntervals: [Double],
        metrics: CanvasMetrics
    ) {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }

        let diagnostics = pipeline.diagnostics
        let lastStroke = completedStrokes.last
        let pressures = lastStroke?.points.map(\.pressure) ?? []
        let altitudes = lastStroke?.points.map(\.altitude) ?? []
        let azimuths = lastStroke?.points.map(\.azimuth) ?? []
        let sortedFrames = frameIntervals.sorted()
        let p95Index = sortedFrames.isEmpty ? 0 : Int(Double(sortedFrames.count - 1) * 0.95)

        let snapshot = InputDiagnosticsSnapshot(
            updatedAt: ISO8601DateFormatter().string(from: Date()),
            totalSamples: diagnostics.totalSamples,
            acceptedSamples: diagnostics.acceptedSamples,
            duplicateSamples: diagnostics.duplicateSamples,
            outOfOrderSamples: diagnostics.outOfOrderSamples,
            predictedSamples: diagnostics.predictedSamples,
            coalescedBatches: diagnostics.coalescedBatches,
            maxBatchSize: diagnostics.maxBatchSize,
            sampleGapCount: diagnostics.sampleGapCount,
            maxSampleGap: diagnostics.maxSampleGap,
            lastTimestamp: diagnostics.lastTimestamp,
            completedStrokes: completedStrokes.count,
            activePoints: activeStroke?.points.count ?? 0,
            lastStrokePoints: lastStroke?.points.count ?? 0,
            lastStrokeForceMin: pressures.min(),
            lastStrokeForceMax: pressures.max(),
            lastStrokeAltitudeMin: altitudes.min(),
            lastStrokeAltitudeMax: altitudes.max(),
            lastStrokeAzimuthMin: azimuths.min(),
            lastStrokeAzimuthMax: azimuths.max(),
            frameSamples: frameIntervals.count,
            frameIntervalP95: sortedFrames.isEmpty ? nil : sortedFrames[p95Index],
            frameIntervalMax: sortedFrames.last,
            fps: metrics.fps,
            droppedFrames: metrics.droppedFrames,
            lastEventMillis: metrics.lastEventMillis,
            eventP95Millis: metrics.eventP95Millis,
            sampleRate: metrics.sampleRate,
            isRecording: metrics.isRecording,
            isReplaying: metrics.isReplaying
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(
            to: documents.appendingPathComponent("input-diagnostics.json"),
            options: .atomic
        )
    }
}
