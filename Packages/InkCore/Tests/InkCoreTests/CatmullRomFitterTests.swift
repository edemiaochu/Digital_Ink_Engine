import XCTest
@testable import InkCore

final class CatmullRomFitterTests: XCTestCase {
    func testStraightLineKeepsEndpointsAndSpacing() throws {
        let points = [
            InkPoint(x: 0, y: 0, timestamp: 0, pressure: 0.2, altitude: 1, azimuth: 0),
            InkPoint(x: 10, y: 0, timestamp: 0.01, pressure: 0.4, altitude: 1, azimuth: 0),
            InkPoint(x: 20, y: 0, timestamp: 0.02, pressure: 0.6, altitude: 1, azimuth: 0)
        ]

        let fitted = CatmullRomFitter.fit(points: points, spacing: 1)
        let first = try XCTUnwrap(fitted.first)
        let last = try XCTUnwrap(fitted.last)

        XCTAssertEqual(first.x, 0, accuracy: 0.001)
        XCTAssertEqual(first.y, 0, accuracy: 0.001)
        XCTAssertEqual(last.x, 20, accuracy: 0.001)
        XCTAssertEqual(last.y, 0, accuracy: 0.001)
        XCTAssertGreaterThan(fitted.count, 20)
        for point in fitted {
            XCTAssertEqual(point.y, 0, accuracy: 0.001)
            XCTAssertTrue(point.x.isFinite)
        }
        for (a, b) in zip(fitted, fitted.dropFirst()) {
            let distance = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
            XCTAssertLessThanOrEqual(distance, 1.1)
        }
    }

    func testQuarterCircleStaysNearRadius() {
        let points = stride(from: 0.0, through: Double.pi / 2, by: Double.pi / 12).map { angle in
            InkPoint(
                x: Float(cos(angle) * 50),
                y: Float(sin(angle) * 50),
                timestamp: angle,
                pressure: 0.5,
                altitude: 1,
                azimuth: 0
            )
        }

        let fitted = CatmullRomFitter.fit(points: points, spacing: 1)
        for point in fitted {
            let radius = (Double(point.x * point.x + point.y * point.y)).squareRoot()
            XCTAssertEqual(radius, 50, accuracy: 1.0)
            XCTAssertTrue(point.x.isFinite && point.y.isFinite)
        }
    }

    func testDuplicatesDoNotProduceNaN() {
        let points = [
            InkPoint(x: 0, y: 0, timestamp: 0, pressure: 0, altitude: 0, azimuth: 0),
            InkPoint(x: 0, y: 0, timestamp: 0.01, pressure: 0, altitude: 0, azimuth: 0),
            InkPoint(x: 0, y: 0, timestamp: 0.02, pressure: 0, altitude: 0, azimuth: 0)
        ]

        let fitted = CatmullRomFitter.fit(points: points, spacing: 1)
        XCTAssertFalse(fitted.isEmpty)
        XCTAssertFalse(fitted.contains { !$0.x.isFinite || !$0.y.isFinite })
    }

    func testPressureIsInterpolated() {
        let points = [
            InkPoint(x: 0, y: 0, timestamp: 0, pressure: 0, altitude: 1, azimuth: 0),
            InkPoint(x: 10, y: 0, timestamp: 0.01, pressure: 1, altitude: 1, azimuth: 0),
            InkPoint(x: 20, y: 0, timestamp: 0.02, pressure: 0, altitude: 1, azimuth: 0)
        ]

        let fitted = CatmullRomFitter.fit(points: points, spacing: 1)
        XCTAssertTrue(fitted.allSatisfy { $0.pressure >= 0 && $0.pressure <= 1 })
        XCTAssertTrue(fitted.contains { $0.pressure > 0.3 && $0.pressure < 0.7 })
    }
}
