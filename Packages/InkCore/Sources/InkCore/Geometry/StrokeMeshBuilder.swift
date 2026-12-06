import Foundation
import simd

public final class StrokeMeshBuilder {
    private let lock = NSLock()
    private let capSegments: Int
    private let joinSegments: Int
    private let joinThreshold: Float

    private var samples: [BrushSample] = []
    private var vertices: [StrokeVertex] = []
    private var indices: [UInt32] = []
    private var pairIndices: [Int] = []
    private var cumulativeLength: Float = 0
    private var finalized = false

    public init(capSegments: Int = 8, joinSegments: Int = 6, joinThreshold: Float = 0.2) {
        self.capSegments = max(2, capSegments)
        self.joinSegments = max(2, joinSegments)
        self.joinThreshold = joinThreshold
    }

    public func append(_ newSamples: [BrushSample]) {
        lock.lock()
        defer { lock.unlock() }
        guard !finalized else { return }
        appendLocked(newSamples)
    }

    @discardableResult
    public func finalize() -> StrokeMesh {
        lock.lock()
        defer { lock.unlock() }
        guard !finalized else { return snapshotLocked() }
        finalized = true

        if samples.count == 1 {
            buildDotLocked()
        } else if samples.count >= 2 {
            addCapsLocked()
        }

        return snapshotLocked()
    }

    public func snapshot() -> StrokeMesh {
        lock.lock()
        defer { lock.unlock() }
        return snapshotLocked()
    }

    public struct BufferStats: Equatable {
        public var sampleCount: Int
        public var vertexCount: Int
        public var indexCount: Int
        public var vertexCapacity: Int
        public var indexCapacity: Int
    }

    public func bufferStats() -> BufferStats {
        lock.lock()
        defer { lock.unlock() }
        return BufferStats(
            sampleCount: samples.count,
            vertexCount: vertices.count,
            indexCount: indices.count,
            vertexCapacity: vertices.capacity,
            indexCapacity: indices.capacity
        )
    }

    public func reserveCapacity(sampleCount: Int) {
        lock.lock()
        defer { lock.unlock() }
        guard sampleCount > 0 else { return }
        samples.reserveCapacity(sampleCount)
        pairIndices.reserveCapacity(sampleCount)
        vertices.reserveCapacity(sampleCount * 2 + 256)
        indices.reserveCapacity(sampleCount * 6 + 512)
    }

    public static func build(
        samples: [BrushSample],
        capSegments: Int = 8,
        joinSegments: Int = 6
    ) -> StrokeMesh {
        let builder = StrokeMeshBuilder(capSegments: capSegments, joinSegments: joinSegments)
        builder.append(samples)
        return builder.finalize()
    }

    private func appendLocked(_ newSamples: [BrushSample]) {
        for sample in newSamples {
            if let last = samples.last {
                let dx = sample.position.x - last.position.x
                let dy = sample.position.y - last.position.y
                if dx * dx + dy * dy < 0.0001, sample.width == last.width {
                    continue
                }
                cumulativeLength += (dx * dx + dy * dy).squareRoot()
            }
            samples.append(sample)
            addSampleLocked(at: samples.count - 1)
        }
    }

    private func addSampleLocked(at index: Int) {
        let sample = samples[index]
        let pairIndex = vertices.count
        pairIndices.append(pairIndex)

        vertices.append(StrokeVertex(
            position: sample.position,
            uv: SIMD2<Float>(0, cumulativeLength),
            width: sample.width,
            pressure: sample.pressure,
            altitude: sample.altitude,
            azimuth: sample.azimuth
        ))
        vertices.append(StrokeVertex(
            position: sample.position,
            uv: SIMD2<Float>(1, cumulativeLength),
            width: sample.width,
            pressure: sample.pressure,
            altitude: sample.altitude,
            azimuth: sample.azimuth
        ))

        updateNormalLocked(at: index)
        if index > 0 {
            updateNormalLocked(at: index - 1)
            addSegmentLocked(from: index - 1, to: index)
        }
        if index > 1 {
            addJoinLocked(at: index - 1)
        }
    }

    private func updateNormalLocked(at index: Int) {
        guard index >= 0, index < samples.count, pairIndices.indices.contains(index) else { return }
        let previous = samples[max(0, index - 1)].position
        let next = samples[min(samples.count - 1, index + 1)].position
        var tangent = next - previous
        let length = simd_length(tangent)
        if length < 0.0001 {
            tangent = SIMD2<Float>(1, 0)
        } else {
            tangent /= length
        }
        let normal = SIMD2<Float>(-tangent.y, tangent.x)
        let half = samples[index].width / 2
        let base = pairIndices[index]
        vertices[base].position = samples[index].position + normal * half
        vertices[base + 1].position = samples[index].position - normal * half
    }

    private func addSegmentLocked(from left: Int, to right: Int) {
        let leftPair = UInt32(pairIndices[left])
        let rightPair = UInt32(pairIndices[right])
        indices.append(contentsOf: [
            leftPair, leftPair + 1, rightPair,
            leftPair + 1, rightPair + 1, rightPair
        ])
    }

    private func addJoinLocked(at index: Int) {
        guard index > 0, index < samples.count - 1 else { return }
        let previous = samples[index - 1].position
        let current = samples[index].position
        let next = samples[index + 1].position
        let incoming = current - previous
        let outgoing = next - current
        let lengthIn = simd_length(incoming)
        let lengthOut = simd_length(outgoing)
        guard lengthIn > 0.0001, lengthOut > 0.0001 else { return }

        let cross = incoming.x * outgoing.y - incoming.y * outgoing.x
        let dot = simd_dot(incoming / lengthIn, outgoing / lengthOut)
        let angle = abs(atan2(cross, dot))
        guard angle > joinThreshold else { return }

        let radius = samples[index].width / 2
        let centerIndex = UInt32(vertices.count)
        vertices.append(StrokeVertex(
            position: current,
            uv: SIMD2<Float>(0.5, 0.5),
            width: samples[index].width,
            pressure: samples[index].pressure,
            altitude: samples[index].altitude,
            azimuth: samples[index].azimuth
        ))

        let startAngle = atan2(incoming.y, incoming.x) + Float.pi / 2
        let sweep = cross >= 0 ? angle : -angle
        let segments = joinSegments
        var previousIndex = centerIndex + 1
        for step in 0...segments {
            let fraction = Float(step) / Float(segments)
            let theta = startAngle + sweep * fraction
            let position = current + SIMD2<Float>(cos(theta), sin(theta)) * radius
            let vertexIndex = UInt32(vertices.count)
            vertices.append(StrokeVertex(
                position: position,
                uv: SIMD2<Float>(0.5 + 0.5 * cos(theta), 0.5 + 0.5 * sin(theta)),
                width: samples[index].width,
                pressure: samples[index].pressure,
                altitude: samples[index].altitude,
                azimuth: samples[index].azimuth
            ))
            if step > 0 {
                indices.append(contentsOf: [centerIndex, previousIndex, vertexIndex])
            }
            previousIndex = vertexIndex
        }
    }

    private func addCapsLocked() {
        guard let first = samples.first, let last = samples.last, samples.count >= 2 else { return }
        let startDirection = samples[1].position - first.position
        let endDirection = last.position - samples[samples.count - 2].position
        addCapLocked(
            center: first.position,
            radius: first.width / 2,
            direction: startDirection,
            backward: true,
            pressure: first.pressure,
            altitude: first.altitude,
            azimuth: first.azimuth
        )
        addCapLocked(
            center: last.position,
            radius: last.width / 2,
            direction: endDirection,
            backward: false,
            pressure: last.pressure,
            altitude: last.altitude,
            azimuth: last.azimuth
        )
    }

    private func addCapLocked(
        center: SIMD2<Float>,
        radius: Float,
        direction: SIMD2<Float>,
        backward: Bool,
        pressure: Float,
        altitude: Float,
        azimuth: Float
    ) {
        let length = simd_length(direction)
        guard length > 0.0001, radius > 0.01 else { return }
        let baseAngle = atan2(direction.y, direction.x)
        let startAngle = backward ? baseAngle + Float.pi / 2 : baseAngle - Float.pi / 2
        let endAngle = backward ? baseAngle + Float.pi * 1.5 : baseAngle + Float.pi / 2

        let centerIndex = UInt32(vertices.count)
        vertices.append(StrokeVertex(
            position: center,
            uv: SIMD2<Float>(0.5, 0.5),
            width: radius * 2,
            pressure: pressure,
            altitude: altitude,
            azimuth: azimuth
        ))

        let segments = capSegments
        var previousIndex = centerIndex + 1
        for step in 0...segments {
            let fraction = Float(step) / Float(segments)
            let theta = startAngle + (endAngle - startAngle) * fraction
            let position = center + SIMD2<Float>(cos(theta), sin(theta)) * radius
            let vertexIndex = UInt32(vertices.count)
            vertices.append(StrokeVertex(
                position: position,
                uv: SIMD2<Float>(0.5 + 0.5 * cos(theta), 0.5 + 0.5 * sin(theta)),
                width: radius * 2,
                pressure: pressure,
                altitude: altitude,
                azimuth: azimuth
            ))
            if step > 0 {
                indices.append(contentsOf: [centerIndex, previousIndex, vertexIndex])
            }
            previousIndex = vertexIndex
        }
    }

    private func buildDotLocked() {
        guard let sample = samples.first else { return }
        vertices.removeAll()
        indices.removeAll()
        let radius = max(0.1, sample.width / 2)
        let centerIndex = UInt32(vertices.count)
        vertices.append(StrokeVertex(
            position: sample.position,
            uv: SIMD2<Float>(0.5, 0.5),
            width: sample.width,
            pressure: sample.pressure,
            altitude: sample.altitude,
            azimuth: sample.azimuth
        ))

        let segments = capSegments * 2
        var previousIndex = centerIndex + 1
        for step in 0...segments {
            let theta = Float(step) / Float(segments) * Float.pi * 2
            let position = sample.position + SIMD2<Float>(cos(theta), sin(theta)) * radius
            let vertexIndex = UInt32(vertices.count)
            vertices.append(StrokeVertex(
                position: position,
                uv: SIMD2<Float>(0.5 + 0.5 * cos(theta), 0.5 + 0.5 * sin(theta)),
                width: sample.width,
                pressure: sample.pressure,
                altitude: sample.altitude,
                azimuth: sample.azimuth
            ))
            if step > 0 {
                indices.append(contentsOf: [centerIndex, previousIndex, vertexIndex])
            }
            previousIndex = vertexIndex
        }
    }

    private func snapshotLocked() -> StrokeMesh {
        StrokeMesh(vertices: vertices, indices: indices)
    }
}
