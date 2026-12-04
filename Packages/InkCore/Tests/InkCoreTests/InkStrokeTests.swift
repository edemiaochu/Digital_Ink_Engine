import XCTest
@testable import InkCore

final class InkStrokeTests: XCTestCase {
    func testAppendAndFinalize() {
        var stroke = InkStroke(brushID: "pen", color: .black, width: 4)
        stroke.append(InkPoint(x: 0, y: 0, timestamp: 1, pressure: 0.5, altitude: 1, azimuth: 0))
        stroke.append(InkPoint(x: 10, y: 10, timestamp: 1.1, pressure: 0.6, altitude: 1, azimuth: 0))

        XCTAssertEqual(stroke.points.count, 2)

        stroke.finalize()
        stroke.append(InkPoint(x: 20, y: 20, timestamp: 1.2, pressure: 0.7, altitude: 1, azimuth: 0))

        XCTAssertEqual(stroke.points.count, 2)
        XCTAssertTrue(stroke.isFinalized)
    }

    func testBoundingBoxIncludesStrokeWidth() throws {
        var stroke = InkStroke(width: 10)
        stroke.append(InkPoint(x: 0, y: 0, timestamp: 0, pressure: 0, altitude: 0, azimuth: 0))
        stroke.append(InkPoint(x: 20, y: 10, timestamp: 1, pressure: 0, altitude: 0, azimuth: 0))

        let box = try XCTUnwrap(stroke.boundingBox)
        XCTAssertEqual(box.minX, -5, accuracy: 0.0001)
        XCTAssertEqual(box.minY, -5, accuracy: 0.0001)
        XCTAssertEqual(box.width, 30, accuracy: 0.0001)
        XCTAssertEqual(box.height, 20, accuracy: 0.0001)
    }
}
