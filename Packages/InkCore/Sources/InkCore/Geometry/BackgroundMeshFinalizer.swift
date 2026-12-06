import Foundation

/// Finalizes a completed stroke mesh off the main thread. Only the latest
/// generation may deliver a result; cancellation drops pending jobs.
public final class BackgroundMeshFinalizer {
    public typealias Completion = (StrokeMesh) -> Void

    private let queue: DispatchQueue
    private let lock = NSLock()
    private var generation = 0

    public init(
        queue: DispatchQueue = DispatchQueue(
            label: "com.luokun.ink.mesh.finalize",
            qos: .userInitiated
        )
    ) {
        self.queue = queue
    }

    @discardableResult
    public func finalize(
        samples: [BrushSample],
        capSegments: Int = 8,
        joinSegments: Int = 6,
        completion: @escaping Completion
    ) -> Int {
        lock.lock()
        generation += 1
        let requestedGeneration = generation
        lock.unlock()

        queue.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let currentGeneration = self.generation
            self.lock.unlock()
            guard currentGeneration == requestedGeneration else { return }

            let mesh = StrokeMeshBuilder.build(
                samples: samples,
                capSegments: capSegments,
                joinSegments: joinSegments
            )

            self.lock.lock()
            let stillCurrent = self.generation == requestedGeneration
            self.lock.unlock()
            guard stillCurrent else { return }

            DispatchQueue.main.async {
                completion(mesh)
            }
        }

        return requestedGeneration
    }

    public func cancel() {
        lock.lock()
        generation += 1
        lock.unlock()
    }
}
