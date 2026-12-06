import XCTest
@testable import InkCore

final class ReplayGoldenTests: XCTestCase {
    func testGoldenFilteredFittedTrajectoryIsStable() {
        let points = makeTrajectory()
        let filtered = InkSmoothingPipeline(enabled: true).process(points)
        let fitted = CatmullRomFitter.fit(points: filtered, spacing: 1)

        let signature = fitted.map {
            "\(Int((Double($0.x) * 100).rounded())),\(Int((Double($0.y) * 100).rounded()))"
        }.joined(separator: ";")

        let hash = fnv1a(signature)
        print("GOLDEN_HASH=\(hash)")
        XCTAssertEqual(hash, "7f8a3b47ba9ff524")

        let second = CatmullRomFitter.fit(
            points: InkSmoothingPipeline(enabled: true).process(points),
            spacing: 1
        )
        XCTAssertEqual(fitted.count, second.count)
        XCTAssertEqual(fitted, second)
    }

    private func makeTrajectory() -> [InkPoint] {
        (0..<120).map { index in
            InkPoint(
                x: Float(index) * 1.5,
                y: Float(sin(Double(index) * 0.15) * 8),
                timestamp: Double(index) / 120.0,
                pressure: Float(0.5 + 0.1 * sin(Double(index) * 0.2)),
                altitude: 1,
                azimuth: 0
            )
        }
    }

    private func fnv1a(_ string: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }
}
