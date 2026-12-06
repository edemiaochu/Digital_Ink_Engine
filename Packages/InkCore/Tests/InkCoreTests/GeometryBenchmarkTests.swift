import XCTest
import simd
@testable import InkCore

final class GeometryBenchmarkTests: XCTestCase {
    func testTenThousandPointBuildTime() {
        let samples = (0..<10_000).map { index in
            BrushSample(
                position: SIMD2<Float>(Float(index) * 0.5, sin(Float(index) * 0.01) * 3),
                width: 3,
                alpha: 1,
                speed: 0,
                pressure: 0.5
            )
        }

        let start = CFAbsoluteTimeGetCurrent()
        let mesh = StrokeMeshBuilder.build(samples: samples)
        let milliseconds = (CFAbsoluteTimeGetCurrent() - start) * 1000
        print("GEOMETRY_10K_MS=\(milliseconds)")

        XCTAssertFalse(mesh.vertices.isEmpty)
        XCTAssertTrue(mesh.vertices.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite })
    }
}
