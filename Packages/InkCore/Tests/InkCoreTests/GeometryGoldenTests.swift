import XCTest
import simd
@testable import InkCore

final class GeometryGoldenTests: XCTestCase {
    func testStraightLineMeshCounts() {
        let samples = (0..<5).map { index in
            BrushSample(
                position: SIMD2<Float>(Float(index) * 10, 0),
                width: 4,
                alpha: 1,
                speed: 0,
                pressure: 0.5
            )
        }

        let mesh = StrokeMeshBuilder.build(samples: samples)
        XCTAssertEqual(mesh.vertices.count, 30)
        XCTAssertEqual(mesh.indices.count, 72)
        XCTAssertEqual(mesh.bounds.minX, -2, accuracy: 0.01)
        XCTAssertEqual(mesh.bounds.maxX, 42, accuracy: 0.01)
        XCTAssertEqual(mesh.bounds.minY, -2, accuracy: 0.01)
        XCTAssertEqual(mesh.bounds.maxY, 2, accuracy: 0.01)
    }

    func testSharpTurnMeshCounts() {
        let samples = [
            BrushSample(position: SIMD2<Float>(0, 0), width: 4, alpha: 1, speed: 0, pressure: 0.5),
            BrushSample(position: SIMD2<Float>(10, 0), width: 4, alpha: 1, speed: 0, pressure: 0.5),
            BrushSample(position: SIMD2<Float>(10, 10), width: 4, alpha: 1, speed: 0, pressure: 0.5)
        ]

        let mesh = StrokeMeshBuilder.build(samples: samples)
        XCTAssertEqual(mesh.vertices.count, 34)
        XCTAssertEqual(mesh.indices.count, 78)
        XCTAssertEqual(mesh.bounds.minX, -2, accuracy: 0.5)
        XCTAssertEqual(mesh.bounds.maxX, 12, accuracy: 0.5)
        XCTAssertEqual(mesh.bounds.minY, -2, accuracy: 0.5)
        XCTAssertEqual(mesh.bounds.maxY, 12, accuracy: 0.5)
    }
}
