import Foundation
import Metal
import simd

public struct MetalStroke {
    public var mesh: StrokeMesh
    public var color: SIMD4<Float>
    public var mode: Int32
    public var grain: Float

    public init(
        mesh: StrokeMesh,
        color: SIMD4<Float>,
        mode: Int32 = 0,
        grain: Float = 0
    ) {
        self.mesh = mesh
        self.color = color
        self.mode = mode
        self.grain = grain
    }
}

public enum InkMetalRendererError: Error {
    case missingFunctions
    case pipeline(Error)
}

public final class InkMetalRenderer {
    private let device: MTLDevice
    private let pipeline: MTLRenderPipelineState
    private let stencilState: MTLDepthStencilState

    public init(device: MTLDevice, library: MTLLibrary) throws {
        self.device = device

        guard let vertexFunction = library.makeFunction(name: "ink_vertex"),
              let fragmentFunction = library.makeFunction(name: "ink_fragment") else {
            throw InkMetalRendererError.missingFunctions
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.stencilAttachmentPixelFormat = .stencil8
        let attachment = descriptor.colorAttachments[0]
        attachment?.pixelFormat = .bgra8Unorm
        attachment?.isBlendingEnabled = true
        attachment?.sourceRGBBlendFactor = .sourceAlpha
        attachment?.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment?.sourceAlphaBlendFactor = .one
        attachment?.destinationAlphaBlendFactor = .oneMinusSourceAlpha

        do {
            pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw InkMetalRendererError.pipeline(error)
        }

        let stencilDescriptor = MTLDepthStencilDescriptor()
        let stencil = MTLStencilDescriptor()
        stencil.stencilCompareFunction = .notEqual
        stencil.stencilFailureOperation = .keep
        stencil.depthFailureOperation = .keep
        stencil.depthStencilPassOperation = .replace
        stencil.writeMask = 0xFF
        stencilDescriptor.frontFaceStencil = stencil
        stencilDescriptor.backFaceStencil = stencil
        guard let stencilState = device.makeDepthStencilState(descriptor: stencilDescriptor) else {
            throw InkMetalRendererError.missingFunctions
        }
        self.stencilState = stencilState
    }

    public func render(
        strokes: [MetalStroke],
        pageSize: SIMD2<Float>,
        descriptor: MTLRenderPassDescriptor,
        commandBuffer: MTLCommandBuffer
    ) {
        guard pageSize.x > 0, pageSize.y > 0,
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }

        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(stencilState)

        var reference: UInt32 = 1
        for stroke in strokes {
            guard !stroke.mesh.vertices.isEmpty, !stroke.mesh.indices.isEmpty else { continue }

            let vertexLength = MemoryLayout<StrokeVertex>.stride * stroke.mesh.vertices.count
            let indexLength = MemoryLayout<UInt32>.size * stroke.mesh.indices.count
            guard let vertexBuffer = device.makeBuffer(
                bytes: stroke.mesh.vertices,
                length: vertexLength,
                options: .storageModeShared
            ), let indexBuffer = device.makeBuffer(
                bytes: stroke.mesh.indices,
                length: indexLength,
                options: .storageModeShared
            ) else {
                continue
            }

            var page = pageSize
            var color = stroke.color
            var mode = stroke.mode
            var grain = stroke.grain

            encoder.setStencilReferenceValue(reference)
            encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&page, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
            encoder.setFragmentBytes(&color, length: MemoryLayout<SIMD4<Float>>.size, index: 0)
            encoder.setFragmentBytes(&mode, length: MemoryLayout<Int32>.size, index: 1)
            encoder.setFragmentBytes(&grain, length: MemoryLayout<Float>.size, index: 2)
            encoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: stroke.mesh.indices.count,
                indexType: .uint32,
                indexBuffer: indexBuffer,
                indexBufferOffset: 0
            )

            reference = reference == 255 ? 1 : reference + 1
        }

        encoder.endEncoding()
    }
}
