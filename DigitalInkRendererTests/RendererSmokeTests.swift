import XCTest
import Metal
import InkCore

final class RendererSmokeTests: XCTestCase {
    func testInlineMSLRendersTriangle() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal device available on this host")
        }

        let source = """
        #include <metal_stdlib>
        using namespace metal;

        struct VertexOut {
            float4 position [[position]];
        };

        vertex VertexOut vertex_main(uint vertexID [[vertex_id]]) {
            float2 positions[3] = {
                float2(-0.5, -0.5),
                float2(0.5, -0.5),
                float2(0.0, 0.5)
            };
            VertexOut out;
            out.position = float4(positions[vertexID], 0.0, 1.0);
            return out;
        }

        fragment float4 fragment_main() {
            return float4(1.0, 0.0, 0.0, 1.0);
        }
        """

        let options = MTLCompileOptions()
        options.languageVersion = .version2_4
        let library = try device.makeLibrary(source: source, options: options)

        guard let vertexFunction = library.makeFunction(name: "vertex_main"),
              let fragmentFunction = library.makeFunction(name: "fragment_main") else {
            XCTFail("Missing shader functions")
            return
        }

        let pipelineDescriptor = MTLRenderPipelineDescriptor()
        pipelineDescriptor.vertexFunction = vertexFunction
        pipelineDescriptor.fragmentFunction = fragmentFunction
        pipelineDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        let pipeline = try device.makeRenderPipelineState(descriptor: pipelineDescriptor)

        let width = 64
        let height = 64
        let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        textureDescriptor.usage = [.renderTarget, .shaderRead]
        textureDescriptor.storageMode = .private
        guard let texture = device.makeTexture(descriptor: textureDescriptor) else {
            XCTFail("Failed to create texture")
            return
        }

        let queue = device.makeCommandQueue()
        let commandBuffer = queue?.makeCommandBuffer()

        let passDescriptor = MTLRenderPassDescriptor()
        passDescriptor.colorAttachments[0].texture = texture
        passDescriptor.colorAttachments[0].loadAction = .clear
        passDescriptor.colorAttachments[0].storeAction = .store
        passDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)

        guard let encoder = commandBuffer?.makeRenderCommandEncoder(descriptor: passDescriptor) else {
            XCTFail("Failed to create render encoder")
            return
        }
        encoder.setRenderPipelineState(pipeline)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()

        let bytesPerRow = width * 4
        guard let readback = device.makeBuffer(length: bytesPerRow * height, options: .storageModeShared) else {
            XCTFail("Failed to create readback buffer")
            return
        }

        if let blit = commandBuffer?.makeBlitCommandEncoder() {
            blit.copy(
                from: texture,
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
        }

        commandBuffer?.commit()
        commandBuffer?.waitUntilCompleted()

        let pixels = readback.contents().bindMemory(to: UInt8.self, capacity: bytesPerRow * height)
        let center = (height / 2) * bytesPerRow + (width / 2) * 4
        let blue = pixels[center]
        let green = pixels[center + 1]
        let red = pixels[center + 2]
        let alpha = pixels[center + 3]

        XCTAssertGreaterThan(red, 200, "Center pixel should be red, got BGRA=(\(blue),\(green),\(red),\(alpha))")
        XCTAssertLessThan(green, 60, "Center pixel should not be green")
        XCTAssertLessThan(blue, 60, "Center pixel should not be blue")
    }

    func testHostShaderRendersStrokeMesh() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal device available on this host")
        }
        guard let library = device.makeDefaultLibrary() else {
            throw XCTSkip("Host app default Metal library is unavailable")
        }
        let renderer = try InkMetalRenderer(device: device, library: library)

        let samples = [
            BrushSample(position: SIMD2<Float>(12, 64), width: 8, alpha: 1, speed: 0, pressure: 0.5),
            BrushSample(position: SIMD2<Float>(116, 64), width: 8, alpha: 1, speed: 0, pressure: 0.5)
        ]
        let mesh = StrokeMeshBuilder.build(samples: samples)

        let width = 128
        let height = 128
        let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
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
            width: width,
            height: height,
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
            strokes: [MetalStroke(mesh: mesh, color: SIMD4<Float>(1, 0, 0, 1))],
            pageSize: SIMD2<Float>(Float(width), Float(height)),
            descriptor: pass,
            commandBuffer: commandBuffer
        )

        let bytesPerRow = width * 4
        let readback = try XCTUnwrap(device.makeBuffer(length: bytesPerRow * height, options: .storageModeShared))
        if let blit = commandBuffer.makeBlitCommandEncoder() {
            blit.copy(
                from: texture,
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
        }
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let pixels = readback.contents().bindMemory(to: UInt8.self, capacity: bytesPerRow * height)
        let center = (height / 2) * bytesPerRow + (width / 2) * 4
        let blue = pixels[center]
        let green = pixels[center + 1]
        let red = pixels[center + 2]

        XCTAssertGreaterThan(red, 180, "Stroke center should be red, got BGRA=(\(blue),\(green),\(red))")
        XCTAssertLessThan(green, 80)
        XCTAssertLessThan(blue, 80)
    }
}
