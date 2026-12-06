import Foundation

struct CanvasMetrics {
    var fps: Double
    var frameIntervalP95: Double
    var frameIntervalMax: Double
    var droppedFrames: Int
    var totalSamples: Int
    var coalescedBatches: Int
    var sampleGapCount: Int
    var completedStrokes: Int
    var lastEventMillis: Double
    var eventP95Millis: Double
    var sampleRate: Double
    var isRecording: Bool
    var isReplaying: Bool
    var zoom: Double
    var tileLOD: Double
    var tileCount: Int
    var tileMemoryMB: Double
    var metalEnabled: Bool
    var renderScale: Double
}
