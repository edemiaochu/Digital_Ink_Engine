import XCTest
@testable import InkCore

final class OneEuroFilterTests: XCTestCase {
    func testStepResponseSmoothsAndConverges() {
        let filter = OneEuroFilter(parameters: OneEuroFilterParameters(minCutoff: 1, beta: 0.007))
        var outputs: [Double] = []

        for index in 0..<240 {
            let timestamp = Double(index) / 120.0
            let value = index < 10 ? 0.0 : 100.0
            outputs.append(filter.filter(value, timestamp: timestamp))
        }

        XCTAssertLessThan(outputs[10], 100, "Filtered output should lag a step")
        XCTAssertGreaterThan(outputs[20], outputs[10])
        XCTAssertGreaterThan(outputs.last ?? 0, 90, "Filter should converge to the new value")
        XCTAssertFalse(outputs.contains { !$0.isFinite })
    }

    func testNoiseIsReduced() {
        let filter = OneEuroFilter(parameters: OneEuroFilterParameters(minCutoff: 2, beta: 0.007))
        var raw: [Double] = []
        var filtered: [Double] = []

        for index in 0..<240 {
            let timestamp = Double(index) / 120.0
            let value = sin(Double(index) * 0.05) * 20 + (index.isMultiple(of: 2) ? 1.5 : -1.5)
            raw.append(value)
            filtered.append(filter.filter(value, timestamp: timestamp))
        }

        XCTAssertLessThan(jitter(filtered), jitter(raw))
    }

    func testPressureChannelIsSmoothed() {
        let pipeline = InkSmoothingPipeline(enabled: true)
        let points = (0..<120).map { index in
            InkPoint(
                x: Float(index),
                y: 0,
                timestamp: Double(index) / 120.0,
                pressure: index.isMultiple(of: 2) ? 0.9 : 0.1,
                altitude: 1,
                azimuth: 0
            )
        }

        let filtered = pipeline.process(points)
        let rawJitter = jitter(points.map { Double($0.pressure) })
        let filteredJitter = jitter(filtered.map { Double($0.pressure) })
        XCTAssertLessThan(filteredJitter, rawJitter)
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
