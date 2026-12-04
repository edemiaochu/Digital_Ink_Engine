import XCTest
@testable import InkCore

final class InputPipelineTests: XCTestCase {
    private func event(_ timestamp: TimeInterval, predicted: Bool = false) -> RawSampleEvent {
        RawSampleEvent(
            point: InkInputPoint(
                position: SIMD2<Float>(Float(timestamp * 100), 0),
                timestamp: timestamp,
                force: 0.5,
                altitudeAngle: 1.0,
                azimuthAngle: 0.0
            ),
            isCoalesced: false,
            isPredicted: predicted
        )
    }

    func testCoalescedBatchCounting() {
        let pipeline = InkInputPipeline()
        let accepted = pipeline.append([event(1.0), event(1.01), event(1.02)])

        XCTAssertEqual(accepted.count, 3)
        XCTAssertEqual(pipeline.diagnostics.coalescedBatches, 1)
        XCTAssertEqual(pipeline.diagnostics.maxBatchSize, 3)
        XCTAssertEqual(pipeline.diagnostics.acceptedSamples, 3)
    }

    func testDuplicateTimestampsAreDropped() {
        let pipeline = InkInputPipeline()
        let accepted = pipeline.append([event(1.0), event(1.0)])

        XCTAssertEqual(accepted.count, 1)
        XCTAssertEqual(pipeline.diagnostics.duplicateSamples, 1)
    }

    func testOutOfOrderSamplesAreSortedAndCounted() {
        let pipeline = InkInputPipeline()
        let accepted = pipeline.append([event(2.0), event(1.0), event(3.0)])

        XCTAssertEqual(accepted.map(\.timestamp), [1.0, 2.0, 3.0])
        XCTAssertEqual(pipeline.diagnostics.outOfOrderSamples, 1)
    }

    func testGapCounting() {
        let pipeline = InkInputPipeline(gapThreshold: 0.05)
        _ = pipeline.append([event(1.0)])
        _ = pipeline.append([event(1.06)])

        XCTAssertEqual(pipeline.diagnostics.sampleGapCount, 1)
        XCTAssertEqual(pipeline.diagnostics.maxSampleGap, 0.06, accuracy: 0.0001)
    }

    func testPredictedSamplesDoNotReachCommittedPath() {
        let pipeline = InkInputPipeline()
        let accepted = pipeline.append([event(1.0), event(1.01, predicted: true)])

        XCTAssertEqual(accepted.count, 1)
        XCTAssertEqual(pipeline.diagnostics.predictedSamples, 1)
    }
}
