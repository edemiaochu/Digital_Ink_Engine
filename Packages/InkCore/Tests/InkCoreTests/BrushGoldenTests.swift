import XCTest
@testable import InkCore

final class BrushGoldenTests: XCTestCase {
    func testPenWidthGolden() {
        let configuration = BrushLibrary.standard.configuration(for: "pen")
        var stroke = InkStroke(brushID: "pen", color: .black, width: configuration.baseWidth)

        for index in 0..<50 {
            let fraction = Float(index) / 49
            stroke.append(InkPoint(
                x: Float(index) * 2,
                y: 0,
                timestamp: Double(index) / 120.0,
                pressure: 0.2 + 0.6 * fraction,
                altitude: 1.2,
                azimuth: 0
            ))
        }
        stroke.finalize()

        let samples = BrushEngine.samples(for: stroke, configuration: configuration)
        XCTAssertEqual(samples.count, 50)

        let signature = samples.map {
            "\(Int((Double($0.width) * 100).rounded()))"
        }.joined(separator: ",")

        let hash = fnv1a(signature)
        print("BRUSH_GOLDEN_HASH=\(hash)")
        XCTAssertEqual(hash, "a62b99ebcb4ad1e8")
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
