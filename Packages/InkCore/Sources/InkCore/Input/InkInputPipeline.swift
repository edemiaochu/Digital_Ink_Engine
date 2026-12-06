import Foundation

/// Converts raw UIKit events into an ordered, deduplicated stream and keeps
/// counters used by the stage-1 diagnostics log.
public final class InkInputPipeline {
    public struct Diagnostics: Codable, Equatable {
        public var totalSamples: Int = 0
        public var acceptedSamples: Int = 0
        public var duplicateSamples: Int = 0
        public var outOfOrderSamples: Int = 0
        public var predictedSamples: Int = 0
        public var coalescedBatches: Int = 0
        public var maxBatchSize: Int = 0
        public var sampleGapCount: Int = 0
        public var maxSampleGap: TimeInterval = 0
        public var lastTimestamp: TimeInterval = 0

        public init() {}
    }

    public private(set) var diagnostics = Diagnostics()
    public let gapThreshold: TimeInterval

    private var lastAcceptedTimestamp: TimeInterval?
    private var previousInputTimestamp: TimeInterval?

    public init(gapThreshold: TimeInterval = 0.05) {
        self.gapThreshold = gapThreshold
    }

    /// Reset continuity tracking at the start of each stroke so gaps between
    /// strokes are not reported as dropped samples.
    public func beginStroke() {
        lastAcceptedTimestamp = nil
        previousInputTimestamp = nil
    }

    @discardableResult
    public func append(_ events: [RawSampleEvent]) -> [InkInputPoint] {
        guard !events.isEmpty else { return [] }

        diagnostics.totalSamples += events.count
        if events.count > 1 {
            diagnostics.coalescedBatches += 1
            diagnostics.maxBatchSize = max(diagnostics.maxBatchSize, events.count)
        }

        for event in events {
            if event.isPredicted {
                diagnostics.predictedSamples += 1
            }
            if let previousInputTimestamp, event.point.timestamp < previousInputTimestamp {
                diagnostics.outOfOrderSamples += 1
            }
            previousInputTimestamp = event.point.timestamp
        }

        let sorted = events.enumerated().sorted { lhs, rhs in
            if lhs.element.point.timestamp == rhs.element.point.timestamp {
                return lhs.offset < rhs.offset
            }
            return lhs.element.point.timestamp < rhs.element.point.timestamp
        }.map(\.element)

        var accepted: [InkInputPoint] = []
        for event in sorted where !event.isPredicted {
            let point = event.point

            if let lastAcceptedTimestamp {
                if point.timestamp <= lastAcceptedTimestamp + 0.000_001 {
                    diagnostics.duplicateSamples += 1
                    continue
                }
                let gap = point.timestamp - lastAcceptedTimestamp
                if gap > gapThreshold {
                    diagnostics.sampleGapCount += 1
                    diagnostics.maxSampleGap = max(diagnostics.maxSampleGap, gap)
                }
            }

            accepted.append(point)
            lastAcceptedTimestamp = point.timestamp
            diagnostics.lastTimestamp = point.timestamp
        }

        diagnostics.acceptedSamples += accepted.count
        return accepted
    }
}
