import XCTest
@testable import InkCore

final class FilterComparisonTests: XCTestCase {
    func testDisabledPipelineReturnsRawPoints() {
        let points = makeNoisyLine()
        let output = InkSmoothingPipeline(enabled: false).process(points)
        XCTAssertEqual(output, points)
    }

    func testFilterReducesJitterAndKeepsShape() {
        let points = makeNoisyLine()
        let filtered = InkSmoothingPipeline(enabled: true).process(points)

        XCTAssertEqual(filtered.count, points.count)
        XCTAssertLessThan(jitter(filtered.map { Double($0.y) }), jitter(points.map { Double($0.y) }))

        let maxDeviation = zip(filtered, points)
            .map { abs(Double($1.y - $0.y)) }
            .max() ?? 0
        XCTAssertLessThan(maxDeviation, 3, "Filter should not move the line by more than 3 pt")
    }

    func testFittedLineIsSmootherAndEndpointsPreserved() {
        let points = makeNoisyLine()
        let fitted = CatmullRomFitter.fit(points: points, spacing: 1)

        XCTAssertEqual(fitted.first?.x, points.first?.x)
        XCTAssertEqual(fitted.first?.y, points.first?.y)
        XCTAssertEqual(fitted.last?.x, points.last?.x)
        XCTAssertEqual(fitted.last?.y, points.last?.y)
        XCTAssertLessThan(jitter(fitted.map { Double($0.y) }), jitter(points.map { Double($0.y) }))
    }

    private func makeNoisyLine() -> [InkPoint] {
        (0..<120).map { index in
            let noise = index.isMultiple(of: 2) ? Float(1.2) : Float(-1.2)
            return InkPoint(
                x: Float(index) * 2,
                y: noise,
                timestamp: Double(index) / 120.0,
                pressure: 0.5,
                altitude: 1,
                azimuth: 0
            )
        }
    }

    private func jitter(_ values: [Double]) -> Double {
        guard values.count > 2 else { return 0 }
        var total = 0.0
        for index in 1..<(values.count - 1) {
            total += abs(values[index + 1] - 2 * values[index] + values[index - 1])
        }
        return total / Double(values.count - 2)
    }
}
