import XCTest
@testable import InkCore

final class TrajectoryTests: XCTestCase {
    private func makeRecord() -> TrajectoryRecord {
        var first = InkStroke(brushID: "pen", color: .black, width: 3)
        first.append(InkPoint(x: 0, y: 0, timestamp: 10, pressure: 0.5, altitude: 1, azimuth: 0))
        first.append(InkPoint(x: 10, y: 0, timestamp: 10.1, pressure: 0.5, altitude: 1, azimuth: 0))
        first.finalize()

        var second = InkStroke(brushID: "pen", color: .black, width: 3)
        second.append(InkPoint(x: 20, y: 20, timestamp: 11, pressure: 0.5, altitude: 1, azimuth: 0))
        second.finalize()

        return TrajectoryRecord(
            deviceModel: "Test iPad",
            pageWidth: 100,
            pageHeight: 100,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            strokes: [first, second]
        )
    }

    func testCodecRoundTrip() throws {
        let record = makeRecord()
        let data = try TrajectoryCodec.encode(record)
        let decoded = try TrajectoryCodec.decode(data)

        XCTAssertEqual(decoded, record)
    }

    func testUnsupportedVersionIsRejected() throws {
        let record = makeRecord()
        var data = try TrajectoryCodec.encode(record)
        data = Data(String(data: data, encoding: .utf8)!.replacingOccurrences(of: "\"version\" : 1", with: "\"version\" : 9").utf8)

        XCTAssertThrowsError(try TrajectoryCodec.decode(data)) { error in
            XCTAssertEqual(error as? TrajectoryError, .unsupportedVersion(9))
        }
    }

    func testRealTimeStepsPreserveTiming() throws {
        let steps = try TrajectoryReplayer(record: makeRecord()).steps(mode: .realTime)

        XCTAssertEqual(steps.count, 3)
        XCTAssertEqual(steps[0].at, 0, accuracy: 0.0001)
        XCTAssertEqual(steps[1].at, 0.1, accuracy: 0.0001)
        XCTAssertEqual(steps[2].at, 1.0, accuracy: 0.0001)
        XCTAssertTrue(steps[0].isFirstInStroke)
        XCTAssertTrue(steps[2].isFirstInStroke)
        XCTAssertTrue(steps[2].isLastInStroke)
    }

    func testReplayPreservesEveryPointExactly() throws {
        let record = makeRecord()
        let steps = try TrajectoryReplayer(record: record).steps(mode: .realTime)
        let replayed = steps.map(\.point)
        let original = record.strokes.flatMap(\.points)

        XCTAssertEqual(replayed, original)
    }

    func testFixedStepMode() throws {
        let steps = try TrajectoryReplayer(record: makeRecord()).steps(mode: .fixedStep(0.02))

        XCTAssertEqual(steps.count, 3)
        XCTAssertEqual(steps[0].at, 0, accuracy: 0.0001)
        XCTAssertEqual(steps[1].at, 0.02, accuracy: 0.0001)
        XCTAssertEqual(steps[2].at, 0.04, accuracy: 0.0001)
    }
}
