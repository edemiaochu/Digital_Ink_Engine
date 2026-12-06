import XCTest
import simd
@testable import InkCore

final class BackgroundFinalizeTests: XCTestCase {
    private func samples(count: Int = 200) -> [BrushSample] {
        (0..<count).map { index in
            BrushSample(
                position: SIMD2<Float>(Float(index), 0),
                width: 3,
                alpha: 1,
                speed: 0,
                pressure: 0.5
            )
        }
    }

    func testFinalizesAndDeliversOnMain() {
        let finalizer = BackgroundMeshFinalizer()
        let expectation = expectation(description: "mesh finalized")

        finalizer.finalize(samples: samples()) { mesh in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertFalse(mesh.vertices.isEmpty)
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 2)
    }

    func testCancelPreventsCompletion() {
        let queue = DispatchQueue(label: "ink.mesh.test")
        queue.suspend()
        let finalizer = BackgroundMeshFinalizer(queue: queue)
        var completed = false

        finalizer.finalize(samples: samples()) { _ in
            completed = true
        }
        finalizer.cancel()
        queue.resume()

        let inverted = expectation(description: "no completion")
        inverted.isInverted = true
        wait(for: [inverted], timeout: 0.3)
        XCTAssertFalse(completed)
    }

    func testLatestGenerationWins() {
        let queue = DispatchQueue(label: "ink.mesh.test")
        queue.suspend()
        let finalizer = BackgroundMeshFinalizer(queue: queue)
        var completions = 0

        finalizer.finalize(samples: samples()) { _ in
            completions += 1
        }
        finalizer.finalize(samples: samples()) { _ in
            completions += 1
        }
        queue.resume()

        let method = expectation(description: "latest completed")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            method.fulfill()
        }
        wait(for: [method], timeout: 1)
        XCTAssertEqual(completions, 1)
    }
}
