import XCTest
import simd
@testable import InkCore

final class BufferLayoutTests: XCTestCase {
    func testVertexLayoutOffsets() {
        XCTAssertEqual(StrokeVertexLayout.positionOffset, 0)
        XCTAssertGreaterThan(StrokeVertexLayout.uvOffset, StrokeVertexLayout.positionOffset)
        XCTAssertGreaterThan(StrokeVertexLayout.widthOffset, StrokeVertexLayout.uvOffset)
        XCTAssertGreaterThan(StrokeVertexLayout.pressureOffset, StrokeVertexLayout.widthOffset)
        XCTAssertGreaterThan(StrokeVertexLayout.altitudeOffset, StrokeVertexLayout.pressureOffset)
        XCTAssertGreaterThan(StrokeVertexLayout.azimuthOffset, StrokeVertexLayout.altitudeOffset)
        XCTAssertLessThanOrEqual(StrokeVertexLayout.azimuthOffset + MemoryLayout<Float>.size, StrokeVertexLayout.stride)
        XCTAssertLessThanOrEqual(StrokeVertexLayout.widthOffset + MemoryLayout<Float>.size, StrokeVertexLayout.stride)
        XCTAssertEqual(StrokeVertexLayout.indexSize, 4)
    }

    func testReserveCapacityAvoidsGrowth() {
        let builder = StrokeMeshBuilder()
        builder.reserveCapacity(sampleCount: 1_000)
        let before = builder.bufferStats()
        XCTAssertGreaterThanOrEqual(before.vertexCapacity, 2_000)
        XCTAssertGreaterThanOrEqual(before.indexCapacity, 6_000)

        for index in 0..<1_000 {
            builder.append([
                BrushSample(
                    position: SIMD2<Float>(Float(index), 0),
                    width: 3,
                    alpha: 1,
                    speed: 0,
                    pressure: 0.5
                )
            ])
        }

        let after = builder.bufferStats()
        XCTAssertEqual(after.sampleCount, 1_000)
        XCTAssertGreaterThanOrEqual(after.vertexCapacity, before.vertexCapacity)
        XCTAssertGreaterThanOrEqual(after.indexCapacity, before.indexCapacity)
    }
}
