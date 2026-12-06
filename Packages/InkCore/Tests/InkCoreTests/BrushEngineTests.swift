import XCTest
@testable import InkCore

final class BrushEngineTests: XCTestCase {
    func testLibraryHasFivePresets() {
        XCTAssertEqual(BrushLibrary.standard.presets.count, 5)
        XCTAssertEqual(Set(BrushLibrary.standard.presets.map(\.id)), ["ballpoint", "pen", "pencil", "highlighter", "brush"])
    }

    func testPressureCurvesStayInRange() {
        for curve in [PressureCurve.linear, .gamma(0.7), .gamma(1.4), .easeInOut] {
            for pressure in stride(from: Float(-0.2), through: 1.2, by: 0.1) {
                let value = curve.value(for: pressure)
                XCTAssertGreaterThanOrEqual(value, 0)
                XCTAssertLessThanOrEqual(value, 1)
            }
        }
    }

    func testPenPressureIncreasesWidth() {
        let configuration = BrushLibrary.standard.configuration(for: "pen")
        let low = BrushEngine.samples(
            for: stroke(pressure: 0.1),
            configuration: configuration
        )
        let high = BrushEngine.samples(
            for: stroke(pressure: 0.9),
            configuration: configuration
        )

        XCTAssertLessThan(low[0].width, high[0].width)
    }

    func testHighlighterIsWiderThanPen() {
        let penConfiguration = BrushLibrary.standard.configuration(for: "pen")
        let highlighterConfiguration = BrushLibrary.standard.configuration(for: "highlighter")
        let pen = BrushEngine.samples(
            for: stroke(pressure: 0.8, width: penConfiguration.baseWidth),
            configuration: penConfiguration
        )
        let highlighter = BrushEngine.samples(
            for: stroke(pressure: 0.8, width: highlighterConfiguration.baseWidth),
            configuration: highlighterConfiguration
        )

        XCTAssertGreaterThan(highlighter[0].width, pen[0].width)
        XCTAssertLessThan(highlighter[0].alpha, pen[0].alpha)
    }

    func testVelocityReducesPenWidth() {
        let configuration = BrushLibrary.standard.configuration(for: "pen")
        let slow = BrushEngine.samples(for: stroke(pressure: 0.7, timestep: 0.1), configuration: configuration)
        let fast = BrushEngine.samples(for: stroke(pressure: 0.7, timestep: 0.005), configuration: configuration)

        XCTAssertLessThan(fast[2].width, slow[2].width)
    }

    func testTiltIncreasesBrushWidth() {
        let configuration = BrushLibrary.standard.configuration(for: "brush")
        let vertical = BrushEngine.samples(for: stroke(pressure: 0.7, altitude: 1.5), configuration: configuration)
        let tilted = BrushEngine.samples(for: stroke(pressure: 0.7, altitude: 0.3), configuration: configuration)

        XCTAssertGreaterThan(tilted[0].width, vertical[0].width)
    }

    func testConfigurationRoundTrip() throws {
        let configuration = BrushLibrary.standard.configuration(for: "pencil")
        let data = try JSONEncoder().encode(configuration)
        let decoded = try JSONDecoder().decode(BrushConfiguration.self, from: data)
        XCTAssertEqual(decoded, configuration)
    }

    private func stroke(
        pressure: Float,
        width: Float = 3,
        timestep: Double = 0.01,
        altitude: Float = 1.2
    ) -> InkStroke {
        var stroke = InkStroke(brushID: "pen", color: .black, width: width)
        for index in 0..<5 {
            stroke.append(InkPoint(
                x: Float(index) * 10,
                y: 0,
                timestamp: Double(index) * timestep,
                pressure: pressure,
                altitude: altitude,
                azimuth: 0
            ))
        }
        stroke.finalize()
        return stroke
    }
}
