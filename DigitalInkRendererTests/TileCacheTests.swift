import XCTest
import Metal
import UIKit
@testable import DigitalInkEngine
import InkCore

final class TileCacheTests: XCTestCase {
    func testTileGridAndComposite() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal device available")
        }
        guard let library = device.makeDefaultLibrary() else {
            throw XCTSkip("Host Metal library unavailable")
        }

        let renderer = try InkMetalRenderer(device: device, library: library)
        let cache = InkTileCache(
            device: device,
            renderer: renderer,
            brushLibrary: .standard,
            scale: 1
        )

        let pageSize = CGSize(width: 600, height: 600)
        let first = stroke(from: CGPoint(x: 20, y: 20), to: CGPoint(x: 300, y: 300))
        let second = stroke(from: CGPoint(x: 320, y: 80), to: CGPoint(x: 560, y: 420))
        cache.update(strokes: [first], pageSize: pageSize)

        let firstPixels = try render(cache: cache, device: device, size: pageSize)
        XCTAssertEqual(cache.tileCount, 9)
        XCTAssertEqual(cache.lastRebuiltTileCount, 9)
        let firstInk = inkPixelCount(firstPixels)
        XCTAssertGreaterThan(firstInk, 0, "Composite should contain ink")

        cache.update(strokes: [first, second], pageSize: pageSize)
        let secondPixels = try render(cache: cache, device: device, size: pageSize)
        XCTAssertEqual(cache.tileCount, 9)
        XCTAssertGreaterThan(inkPixelCount(secondPixels), firstInk)
        XCTAssertGreaterThan(cache.lastRebuiltTileCount, 0)
        XCTAssertLessThan(cache.lastRebuiltTileCount, 9, "Only tiles intersecting the new stroke should rebuild")
        XCTAssertLessThan(cache.lastRebuildMilliseconds, 200)

        cache.update(strokes: [first], pageSize: pageSize)
        _ = try render(cache: cache, device: device, size: pageSize)
        XCTAssertGreaterThan(cache.lastRebuiltTileCount, 0)
        XCTAssertLessThan(cache.lastRebuiltTileCount, 9, "Removing a stroke should only rebuild its tiles")

        for rect in cache.tileRects {
            XCTAssertTrue(rect.intersects(CGRect(origin: .zero, size: pageSize)))
        }
    }

    private func stroke(from start: CGPoint, to end: CGPoint) -> InkStroke {
        var stroke = InkStroke(brushID: "pen", color: .black, width: 6)
        for index in 0..<20 {
            let fraction = Float(index) / 19
            stroke.append(InkPoint(
                x: Float(start.x) + (Float(end.x) - Float(start.x)) * fraction,
                y: Float(start.y) + (Float(end.y) - Float(start.y)) * fraction,
                timestamp: Double(index) / 120.0,
                pressure: 0.7,
                altitude: 1.2,
                azimuth: 0
            ))
        }
        stroke.finalize()
        return stroke
    }

    private func inkPixelCount(_ pixels: [UInt8]) -> Int {
        var count = 0
        var index = 0
        while index + 3 < pixels.count {
            if pixels[index + 3] > 0 {
                count += 1
            }
            index += 4
        }
        return count
    }

    func testTileLODDowngradesToFitMemoryBudget() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal device available")
        }
        guard let library = device.makeDefaultLibrary() else {
            throw XCTSkip("Host Metal library unavailable")
        }

        let renderer = try InkMetalRenderer(device: device, library: library)
        let cache = InkTileCache(
            device: device,
            renderer: renderer,
            brushLibrary: .standard,
            scale: 2
        )
        let pageSize = CGSize(width: 1200, height: 1200)
        let stroke = stroke(
            from: CGPoint(x: 560, y: 560),
            to: CGPoint(x: 640, y: 640)
        )
        cache.update(strokes: [stroke], pageSize: pageSize)

        let transform = PageTransform(scale: 4, translation: SIMD2<Float>(-1800, -1800))
        _ = try render(cache: cache, device: device, size: pageSize, transform: transform)

        XCTAssertEqual(cache.currentLOD, 8)
        XCTAssertLessThanOrEqual(cache.estimatedTileBytes, 256 * 1024 * 1024)
        XCTAssertGreaterThan(cache.visibleTileCount, 0)
    }

    func testEightTimesZoomUsesLOD16WithinBudget() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal device available")
        }
        guard let library = device.makeDefaultLibrary() else {
            throw XCTSkip("Host Metal library unavailable")
        }

        let renderer = try InkMetalRenderer(device: device, library: library)
        let cache = InkTileCache(
            device: device,
            renderer: renderer,
            brushLibrary: .standard,
            scale: 2
        )
        let pageSize = CGSize(width: 1200, height: 1200)
        let stroke = stroke(
            from: CGPoint(x: 560, y: 560),
            to: CGPoint(x: 640, y: 640)
        )
        cache.update(strokes: [stroke], pageSize: pageSize)

        let transform = PageTransform(scale: 8, translation: SIMD2<Float>(-4200, -4200))
        _ = try render(cache: cache, device: device, size: pageSize, transform: transform)

        XCTAssertEqual(cache.currentLOD, 16)
        XCTAssertLessThanOrEqual(cache.estimatedTileBytes, 256 * 1024 * 1024)
        XCTAssertGreaterThan(cache.visibleTileCount, 0)
    }

    private func render(
        cache: InkTileCache,
        device: MTLDevice,
        size: CGSize,
        transform: PageTransform = PageTransform()
    ) throws -> [UInt8] {
        let width = Int(size.width)
        let height = Int(size.height)
        let colorDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        colorDescriptor.usage = [.renderTarget, .shaderRead]
        colorDescriptor.storageMode = .private
        let colorTexture = try XCTUnwrap(device.makeTexture(descriptor: colorDescriptor))

        let stencilDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .stencil8,
            width: width,
            height: height,
            mipmapped: false
        )
        stencilDescriptor.usage = [.renderTarget]
        stencilDescriptor.storageMode = .private
        let stencilTexture = try XCTUnwrap(device.makeTexture(descriptor: stencilDescriptor))

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = colorTexture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1)
        pass.stencilAttachment.texture = stencilTexture
        pass.stencilAttachment.loadAction = .clear
        pass.stencilAttachment.storeAction = .dontCare
        pass.stencilAttachment.clearStencil = 0

        let queue = try XCTUnwrap(device.makeCommandQueue())
        let commandBuffer = try XCTUnwrap(queue.makeCommandBuffer())
        cache.render(commandBuffer: commandBuffer, descriptor: pass, transform: transform)

        let bytesPerRow = width * 4
        let readback = try XCTUnwrap(device.makeBuffer(length: bytesPerRow * height, options: .storageModeShared))
        let blit = try XCTUnwrap(commandBuffer.makeBlitCommandEncoder())
        blit.copy(
            from: colorTexture,
            sourceSlice: 0,
            sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: width, height: height, depth: 1),
            to: readback,
            destinationOffset: 0,
            destinationBytesPerRow: bytesPerRow,
            destinationBytesPerImage: bytesPerRow * height
        )
        blit.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let pointer = readback.contents().bindMemory(to: UInt8.self, capacity: bytesPerRow * height)
        return Array(UnsafeBufferPointer(start: pointer, count: bytesPerRow * height))
    }
}
