import Foundation

/// Holds display-only predicted points. Predicted samples are never appended
/// to a committed stroke or written to a trajectory/document.
public final class PredictionBuffer {
    public private(set) var predictedPoints: [InkPoint] = []

    public init() {}

    public func update(_ points: [InkPoint], after lastCommitted: InkPoint?) {
        let cutoff = lastCommitted?.timestamp ?? -.infinity
        predictedPoints = points.filter { $0.timestamp > cutoff }
    }

    public func clear() {
        predictedPoints.removeAll()
    }

    @discardableResult
    public func commit(_ points: [InkPoint]) -> [InkPoint] {
        clear()
        return points
    }

    public var isEmpty: Bool {
        predictedPoints.isEmpty
    }
}
