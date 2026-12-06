import XCTest
@testable import InkCore

final class PredictionBufferTests: XCTestCase {
    private func point(_ timestamp: Double, x: Float = 0) -> InkPoint {
        InkPoint(x: x, y: 0, timestamp: timestamp, pressure: 0.5, altitude: 1, azimuth: 0)
    }

    func testPredictedPointsAreSeparateFromCommitted() {
        let buffer = PredictionBuffer()
        buffer.update([point(1.1), point(1.2)], after: point(1.0))
        XCTAssertEqual(buffer.predictedPoints.count, 2)

        let committed = buffer.commit([point(1.1)])
        XCTAssertEqual(committed.count, 1)
        XCTAssertTrue(buffer.isEmpty)
    }

    func testPointsAtOrBeforeLastCommittedAreDiscarded() {
        let buffer = PredictionBuffer()
        buffer.update([point(0.9), point(1.0), point(1.1)], after: point(1.0))
        XCTAssertEqual(buffer.predictedPoints.map(\.timestamp), [1.1])
    }

    func testClearRemovesPredictedPoints() {
        let buffer = PredictionBuffer()
        buffer.update([point(1.1)], after: point(1.0))
        buffer.clear()
        XCTAssertTrue(buffer.isEmpty)
    }
}
