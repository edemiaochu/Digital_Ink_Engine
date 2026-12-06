import XCTest
import Metal
import UIKit
import InkCore

final class MetalCGSnapshotTests: XCTestCase {
    func testMetalAndCGBoundsMatch() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal device available")
        }
        guard let library = device.makeDefaultLibrary() else {
            throw XCTSkip("Host Metal library unavailable")
        }
        let renderer = try InkMetalRenderer(device: device, library: library)

        let size = 128
        var stroke = InkStroke(brushID: "pen", color: .black, width: 3)
        for index in 0..<30 {
            let x = 12 + Float(index) * 3.6
            stroke.append(InkPoint(
                x: x,
                y: 64 + sin(Float(index) * 0.2) * 8,
                timestamp: Double(index) / 120.0,
                pressure: 0.6,
                altitude: 1.2,
                azimuth: 0
            ))
        }
        stroke.finalize()

        let metalPixels = try renderMetal(
            stroke: stroke,
            size: size,
            device: device,
            renderer: renderer
        )
        let cgPixels = try renderCG(stroke: stroke, size: size)

        let metalBounds = darkBounds(metalPixels, width: size, height: size, bytesPerRow: size * 4)
        let cgBounds = darkBounds(cgPixels, width: size, height: size, bytesPerRow: size * 4)

        XCTAssertNotNil(metalBounds, "Metal output should contain ink")
        XCTAssertNotNil(cgBounds, "CG output should contain ink")
        let metal = try XCTUnwrap(metalBounds)
        let cg = try XCTUnwrap(cgBounds)

        XCTAssertEqual(metal.minX, cg.minX, accuracy: 2)
        XCTAssertEqual(metal.maxX, cg.maxX, accuracy: 2)
        XCTAssertEqual(metal.minY, cg.minY, accuracy: 2)
        XCTAssertEqual(metal.maxY, cg.maxY, accuracy: 2)
    }

    private func renderMetal(
        stroke: InkStroke,
        size: Int,
        device: MTLDevice,
        renderer: InkMetalRenderer
    ) throws -> [UInt8] {
        let configuration = BrushLibrary.standard.configuration(for: stroke.brushID)
        let samples = BrushEngine.samples(for: stroke, configuration: configuration)
        let mesh = StrokeMeshBuilder.build(samples: samples)

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: size,
            height: size,
            mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        let texture = try XCTUnwrap(device.makeTexture(descriptor: descriptor))

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1)

        let stencilDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .stencil8,
            width: size,
            height: size,
            mipmapped: false
        )
        stencilDescriptor.usage = [.renderTarget]
        stencilDescriptor.storageMode = .private
        pass.stencilAttachment.texture = try XCTUnwrap(device.makeTexture(descriptor: stencilDescriptor))
        pass.stencilAttachment.loadAction = .clear
        pass.stencilAttachment.storeAction = .dontCare
        pass.stencilAttachment.clearStencil = 0

        let queue = try XCTUnwrap(device.makeCommandQueue())
        let commandBuffer = try XCTUnwrap(queue.makeCommandBuffer())
        renderer.render(
            strokes: [MetalStroke(mesh: mesh, color: SIMD4<Float>(0, 0, 0, 1))],
            pageSize: SIMD2<Float>(Float(size), Float(size)),
            descriptor: pass,
            commandBuffer: commandBuffer
        )

        let bytesPerRow = size * 4
        let readback = try XCTUnwrap(device.makeBuffer(length: bytesPerRow * size, options: .storageModeShared))
        let blit = try XCTUnwrap(commandBuffer.makeBlitCommandEncoder())
        blit.copy(
            from: texture,
            sourceSlice: 0,
            sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: size, height: size, depth: 1),
            to: readback,
            destinationOffset: 0,
            destinationBytesPerRow: bytesPerRow,
            destinationBytesPerImage: bytesPerRow * size
        )
        blit.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let pointer = readback.contents().bindMemory(to: UInt8.self, capacity: bytesPerRow * size)
        return Array(UnsafeBufferPointer(start: pointer, count: bytesPerRow * size))
    }

    private func renderCG(stroke: InkStroke, size: Int) throws -> [UInt8] {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format)
        let image = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size, height: size))
            InkCGRenderer.draw(
                strokes: [stroke],
                activeStroke: nil,
                brushLibrary: BrushLibrary.standard,
                in: context.cgContext,
                transform: PageTransform()
            )
        }
        let cgImage = try XCTUnwrap(image.cgImage)
        let data = try XCTUnwrap(cgImage.dataProvider?.data)
        let pointer = try XCTUnwrap(CFDataGetBytePtr(data))
        return Array(UnsafeBufferPointer(start: pointer, count: cgImage.bytesPerRow * cgImage.height))
    }

    private func darkBounds(
        _ pixels: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> CGRect? {
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1

        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * 4
                let blue = pixels[offset]
                let green = pixels[offset + 1]
                let red = pixels[offset + 2]
                if red < 200 || green < 200 || blue < 200 {
                    minX = min(minX, x)
                    maxX = max(maxX, x)
                    minY = min(minY, y)
                    maxY = max(maxY, y)
                }
            }
        }

        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}
