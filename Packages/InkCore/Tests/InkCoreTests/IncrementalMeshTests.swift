import XCTest
import simd
@testable import InkCore

final class IncrementalMeshTests: XCTestCase {
    func testIncrementalMatchesFullRebuild() {
        let samples = makeSamples()
        let full = StrokeMeshBuilder.build(samples: samples)

        let incrementalBuilder = StrokeMeshBuilder()
        for sample in samples {
            incrementalBuilder.append([sample])
        }
        let incremental = incrementalBuilder.finalize()

        XCTAssertEqual(incremental.vertices, full.vertices)
        XCTAssertEqual(incremental.indices, full.indices)
        XCTAssertEqual(incremental.bounds, full.bounds)
    }

    func testOldSnapshotIsNotMutated() {
        let builder = StrokeMeshBuilder()
        builder.append([sample(0, 0), sample(10, 0)])
        let first = builder.snapshot()

        builder.append([sample(20, 0)])
        let final = builder.finalize()

        XCTAssertLessThan(first.vertices.count, final.vertices.count)
        XCTAssertLessThan(first.indices.count, final.indices.count)
    }

    func testAppendAfterFinalizeIsIgnored() {
        let builder = StrokeMeshBuilder()
        builder.append([sample(0, 0), sample(10, 0)])
        let finalized = builder.finalize()
        builder.append([sample(20, 0)])
        let after = builder.snapshot()

        XCTAssertEqual(finalized, after)
    }

    func testTenThousandPointStrokeDoesNotCrash() {
        let samples = (0..<10_000).map { index in
            BrushSample(
                position: SIMD2<Float>(Float(index) * 0.5, sin(Float(index) * 0.01) * 3),
                width: 3,
                alpha: 1,
                speed: 0,
                pressure: 0.5
            )
        }

        let start = Date()
        let mesh = StrokeMeshBuilder.build(samples: samples)
        let elapsed = Date().timeIntervalSince(start)
        print("MESH_10K_SECONDS=\(elapsed)")

        XCTAssertFalse(mesh.vertices.isEmpty)
        XCTAssertEqual(mesh.indices.count % 3, 0)
        XCTAssertTrue(mesh.vertices.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite })
        XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.vertices.count })
    }

    func testConcurrentSnapshotsWhileAppending() {
        let builder = StrokeMeshBuilder()
        let queue = DispatchQueue(label: "ink.mesh.append")

        queue.async {
            for index in 0..<200 {
                builder.append([self.sample(Float(index), 0)])
            }
            _ = builder.finalize()
        }

        for _ in 0..<200 {
            _ = builder.snapshot()
        }

        queue.sync {}
        let mesh = builder.snapshot()
        XCTAssertFalse(mesh.vertices.isEmpty)
    }

    private func makeSamples() -> [BrushSample] {
        (0..<40).map { index in
            let x = Float(index) * 2
            let y = sin(Float(index) * 0.2) * 8
            return BrushSample(
                position: SIMD2<Float>(x, y),
                width: 3,
                alpha: 1,
                speed: 0,
                pressure: 0.5
            )
        }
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
