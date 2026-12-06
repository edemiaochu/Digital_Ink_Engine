import Foundation
import Metal
import simd

public struct MetalStroke {
    public var mesh: StrokeMesh
    public var color: SIMD4<Float>

    public init(mesh: StrokeMesh, color: SIMD4<Float>) {
        self.mesh = mesh
        self.color = color
    }
}

public enum InkMetalRendererError: Error {
    case missingFunctions
    case pipeline(Error)
}

public final class InkMetalRenderer {
    private let device: MTLDevice
    private let pipeline: MTLRenderPipelineState

    public init(device: MTLDevice, library: MTLLibrary) throws {
        self.device = device

        guard let vertexFunction = library.makeFunction(name: "ink_vertex"),
              let fragmentFunction = library.makeFunction(name: "ink_fragment") else {
            throw InkMetalRendererError.missingFunctions
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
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

            encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&page, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
            encoder.setFragmentBytes(&color, length: MemoryLayout<SIMD4<Float>>.size, index: 0)
            encoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: stroke.mesh.indices.count,
                indexType: .uint32,
                indexBuffer: indexBuffer,
                indexBufferOffset: 0
            )
        }

        encoder.endEncoding()
    }
}
