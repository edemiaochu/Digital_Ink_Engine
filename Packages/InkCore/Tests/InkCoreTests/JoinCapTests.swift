import XCTest
import simd
@testable import InkCore

final class JoinCapTests: XCTestCase {
    func testRoundCapsExtendBeyondEndpoints() {
        let samples = [
            sample(0, 0),
            sample(20, 0)
        ]
        let mesh = StrokeMeshBuilder.build(samples: samples)

        XCTAssertEqual(mesh.bounds.minX, -2, accuracy: 0.1)
        XCTAssertEqual(mesh.bounds.maxX, 22, accuracy: 0.1)
    }

    func testSharpTurnAddsJoinGeometry() {
        let straight = StrokeMeshBuilder.build(samples: [sample(0, 0), sample(10, 0), sample(20, 0)])
        let turn = StrokeMeshBuilder.build(samples: [sample(0, 0), sample(10, 0), sample(10, 10)])

        XCTAssertGreaterThan(turn.vertices.count, straight.vertices.count)
    }

    func testVerySharpTurnHasValidIndices() {
        let samples = [
            sample(0, 0),
            sample(10, 0),
            sample(9.8, 0.2),
            sample(9.8, 10)
        ]
        let mesh = StrokeMeshBuilder.build(samples: samples)

        XCTAssertFalse(mesh.vertices.isEmpty)
        XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.vertices.count })
        XCTAssertTrue(mesh.vertices.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite })
    }

    private func sample(_ x: Float, _ y: Float) -> BrushSample {
        BrushSample(
            position: SIMD2<Float>(x, y),
            width: 4,
            alpha: 1,
            speed: 0,
            pressure: 0.5
        )
    }
}
