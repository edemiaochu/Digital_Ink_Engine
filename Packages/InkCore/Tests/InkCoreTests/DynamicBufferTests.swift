import XCTest
import Metal
import simd
@testable import InkCore

final class DynamicBufferTests: XCTestCase {
    func testCapacityGrowthAndContentPreservation() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal device available")
        }
        let buffer = InkDynamicBuffer(device: device)
        var first: [UInt8] = [1, 2, 3, 4]
        let wrote = first.withUnsafeBytes { bytes in
            buffer.upload(bytes.baseAddress!, length: bytes.count)
        }
        XCTAssertEqual(wrote, 4)
        XCTAssertGreaterThanOrEqual(buffer.capacity, 4)
        XCTAssertEqual(buffer.lastUploadedBytes, 4)

        let originalCapacity = buffer.capacity
        var large = [UInt8](repeating: 9, count: 4096)
        large.withUnsafeBytes { bytes in
            buffer.upload(bytes.baseAddress!, length: bytes.count)
        }
        XCTAssertGreaterThan(buffer.capacity, originalCapacity)
        XCTAssertEqual(buffer.lastUploadedBytes, 4096)
    }

    func testUploadAtOffsetOnlyReportsChangedBytes() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal device available")
        }
        let buffer = InkDynamicBuffer(device: device)
        var data: [UInt8] = [1, 2, 3, 4, 5, 6]
        data.withUnsafeBytes { bytes in
            buffer.upload(bytes.baseAddress!, length: bytes.count)
        }
        let offsetData: [UInt8] = [42]
        offsetData.withUnsafeBytes { bytes in
            buffer.upload(bytes.baseAddress!, length: bytes.count, at: 3)
        }
        XCTAssertEqual(buffer.lastUploadedBytes, 1)
        let contents = buffer.buffer!.contents().bindMemory(to: UInt8.self, capacity: 6)
        XCTAssertEqual(contents[3], 42)
    }

    func testMeshDiffFindsFirstChangedElement() {
        let old = [
            StrokeVertex(position: SIMD2<Float>(0, 0), uv: .zero, width: 2),
            StrokeVertex(position: SIMD2<Float>(1, 0), uv: .zero, width: 2)
        ]
        var new = old
        new[1].width = 4
        XCTAssertEqual(MeshDiff.firstVertexDifference(old, new), 1)
        XCTAssertEqual(MeshDiff.firstIndexDifference([0, 1, 2], [0, 9, 2]), 1)
        XCTAssertEqual(MeshDiff.firstIndexDifference([0, 1], [0, 1, 2]), 2)
    }
}
