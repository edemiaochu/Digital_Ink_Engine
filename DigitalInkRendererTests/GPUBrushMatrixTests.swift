import XCTest
import Metal
import InkCore

final class GPUBrushMatrixTests: XCTestCase {
    private let size = 128

    func testFiveBrushesRenderDistinctlyWithMetalOnly() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal device available")
        }
        guard let library = device.makeDefaultLibrary() else {
            throw XCTSkip("Host Metal library unavailable")
        }
        let renderer = try InkMetalRenderer(device: device, library: library)

        var results: [String: Stats] = [:]
        for configuration in BrushLibrary.standard.presets {
            let stats = try render(
                configuration: configuration,
                device: device,
                renderer: renderer
            )
            results[configuration.id] = stats
            XCTAssertGreaterThan(stats.inkPixels, 0, "\(configuration.id) should render ink")
        }

        let pen = try XCTUnwrap(results["pen"])
        let ballpoint = try XCTUnwrap(results["ballpoint"])
        let pencil = try XCTUnwrap(results["pencil"])
        let highlighter = try XCTUnwrap(results["highlighter"])
        let brush = try XCTUnwrap(results["brush"])

        XCTAssertLessThan(highlighter.averageDarkness, pen.averageDarkness * 0.75)
        XCTAssertGreaterThan(pencil.darknessVariance, pen.darknessVariance)
        XCTAssertGreaterThan(brush.inkPixels, ballpoint.inkPixels)
    }

    private struct Stats {
        var inkPixels: Int
        var averageDarkness: Double
        var darknessVariance: Double
    }

    private func render(
        configuration: BrushConfiguration,
        device: MTLDevice,
        renderer: InkMetalRenderer
    ) throws -> Stats {
        var stroke = InkStroke(
            brushID: configuration.id,
            color: .black,
            width: configuration.baseWidth
        )
        for index in 0..<24 {
            let fraction = Float(index) / 23
            stroke.append(InkPoint(
                x: 20 + fraction * 88,
                y: 64 + sin(fraction * Float.pi) * 6,
                timestamp: Double(index) / 120.0,
                pressure: 0.7,
                altitude: 1.2,
                azimuth: 0
            ))
        }
        stroke.finalize()

        let samples = BrushEngine.samples(for: stroke, configuration: configuration)
        let mesh = StrokeMeshBuilder.build(samples: samples)
        let mode: Int32 = configuration.grain > 0 ? 1 : 0
        let color = SIMD4<Float>(0, 0, 0, configuration.opacity)

        let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: size,
            height: size,
            mipmapped: false
        )
        textureDescriptor.usage = [.renderTarget, .shaderRead]
        textureDescriptor.storageMode = .private
        let texture = try XCTUnwrap(device.makeTexture(descriptor: textureDescriptor))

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
            strokes: [MetalStroke(mesh: mesh, color: color, mode: mode, grain: configuration.grain)],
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

        let pixels = readback.contents().bindMemory(to: UInt8.self, capacity: bytesPerRow * size)
        var darkness: [Double] = []
        for y in 0..<size {
            for x in 0..<size {
                let offset = y * bytesPerRow + x * 4
                let blue = Double(pixels[offset]) / 255
                let green = Double(pixels[offset + 1]) / 255
                let red = Double(pixels[offset + 2]) / 255
                let luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue
                let dark = max(0, 1 - luminance)
                if dark > 0.05 {
                    darkness.append(dark)
                }
            }
        }

        let mean = darkness.reduce(0, +) / Double(max(1, darkness.count))
        let variance = darkness.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(max(1, darkness.count))
        return Stats(
            inkPixels: darkness.count,
            averageDarkness: mean,
            darknessVariance: variance
        )
    }
}
