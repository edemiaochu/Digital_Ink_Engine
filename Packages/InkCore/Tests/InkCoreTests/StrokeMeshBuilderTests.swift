import XCTest
import simd
@testable import InkCore

final class StrokeMeshBuilderTests: XCTestCase {
    func testStraightLineMesh() {
        let samples = makeLine()
        let mesh = StrokeMeshBuilder.build(samples: samples)

        XCTAssertFalse(mesh.vertices.isEmpty)
        XCTAssertFalse(mesh.indices.isEmpty)
        XCTAssertEqual(mesh.indices.count % 3, 0)
        XCTAssertTrue(mesh.vertices.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite })

        XCTAssertLessThanOrEqual(mesh.bounds.minX, -1.9)
        XCTAssertGreaterThanOrEqual(mesh.bounds.maxX, 41.9)
        XCTAssertLessThanOrEqual(mesh.bounds.minY, -1.9)
        XCTAssertGreaterThanOrEqual(mesh.bounds.maxY, 1.9)
    }

    func testSingleSampleBuildsDot() {
        let sample = BrushSample(
            position: SIMD2<Float>(5, 5),
            width: 6,
            alpha: 1,
            speed: 0,
            pressure: 0.5
        )
        let mesh = StrokeMeshBuilder.build(samples: [sample])

        XCTAssertGreaterThan(mesh.vertices.count, 3)
        XCTAssertEqual(mesh.indices.count % 3, 0)
        XCTAssertEqual(mesh.bounds.minX, 2, accuracy: 0.5)
        XCTAssertEqual(mesh.bounds.maxX, 8, accuracy: 0.5)
    }

    func testDuplicateSamplesDoNotProduceNaN() {
        let sample = BrushSample(position: SIMD2<Float>(1, 1), width: 4, alpha: 1, speed: 0, pressure: 0.5)
        let mesh = StrokeMeshBuilder.build(samples: [sample, sample, sample])

        XCTAssertFalse(mesh.vertices.isEmpty)
        XCTAssertTrue(mesh.vertices.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite })
    }

    func testSharpTurnIsFinite() {
        let samples = [
            sample(0, 0),
            sample(10, 0),
            sample(10, 10),
            sample(0, 10)
        ]
        let mesh = StrokeMeshBuilder.build(samples: samples)

        XCTAssertFalse(mesh.vertices.isEmpty)
        XCTAssertTrue(mesh.vertices.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite })
        XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.vertices.count })
    }

    func testMeshBuildIsDeterministic() {
        let samples = makeLine()
        let first = StrokeMeshBuilder.build(samples: samples)
        let second = StrokeMeshBuilder.build(samples: samples)
        XCTAssertEqual(first, second)
    }

    func testVertexCarriesBrushAttributes() throws {
        let first = BrushSample(
            position: SIMD2<Float>(0, 0),
            width: 6,
            alpha: 0.8,
            speed: 0,
            pressure: 0.7,
            altitude: 0.8,
            azimuth: 0.4
        )
        let second = BrushSample(
            position: SIMD2<Float>(10, 0),
            width: 4,
            alpha: 0.8,
            speed: 0,
            pressure: 0.3,
            altitude: 0.5,
            azimuth: 0.2
        )
        let mesh = StrokeMeshBuilder.build(samples: [first, second])
        let left = try XCTUnwrap(mesh.vertices.first)

        XCTAssertEqual(left.pressure, 0.7, accuracy: 0.001)
        XCTAssertEqual(left.altitude, 0.8, accuracy: 0.001)
        XCTAssertEqual(left.azimuth, 0.4, accuracy: 0.001)
        XCTAssertEqual(StrokeVertexLayout.pressureOffset, 20)
        XCTAssertEqual(StrokeVertexLayout.altitudeOffset, 24)
        XCTAssertEqual(StrokeVertexLayout.azimuthOffset, 28)
    }

    private func makeLine() -> [BrushSample] {
        (0..<5).map { sample(Float($0) * 10, 0) }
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
