import Foundation
import Metal
import CoreGraphics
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

public struct MetalBufferDraw {
    public var vertexBuffer: MTLBuffer
    public var indexBuffer: MTLBuffer
    public var indexCount: Int
    public var color: SIMD4<Float>
    public var mode: Int32
    public var grain: Float

    public init(
        vertexBuffer: MTLBuffer,
        indexBuffer: MTLBuffer,
        indexCount: Int,
        color: SIMD4<Float>,
        mode: Int32,
        grain: Float
    ) {
        self.vertexBuffer = vertexBuffer
        self.indexBuffer = indexBuffer
        self.indexCount = indexCount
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
    private let tilePipeline: MTLRenderPipelineState
    private let tileStencilState: MTLDepthStencilState
    private let tileSampler: MTLSamplerState
    private let nearestTileSampler: MTLSamplerState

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

        guard let tileVertex = library.makeFunction(name: "tile_vertex"),
              let tileFragment = library.makeFunction(name: "tile_fragment") else {
            throw InkMetalRendererError.missingFunctions
        }

        let tileDescriptor = MTLRenderPipelineDescriptor()
        tileDescriptor.vertexFunction = tileVertex
        tileDescriptor.fragmentFunction = tileFragment
        tileDescriptor.stencilAttachmentPixelFormat = .stencil8
        let tileAttachment = tileDescriptor.colorAttachments[0]
        tileAttachment?.pixelFormat = .bgra8Unorm
        tileAttachment?.isBlendingEnabled = true
        tileAttachment?.sourceRGBBlendFactor = .sourceAlpha
        tileAttachment?.destinationRGBBlendFactor = .oneMinusSourceAlpha
        tileAttachment?.sourceAlphaBlendFactor = .one
        tileAttachment?.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        do {
            tilePipeline = try device.makeRenderPipelineState(descriptor: tileDescriptor)
        } catch {
            throw InkMetalRendererError.pipeline(error)
        }

        let tileStencilDescriptor = MTLDepthStencilDescriptor()
        let tileStencil = MTLStencilDescriptor()
        tileStencil.stencilCompareFunction = .always
        tileStencil.writeMask = 0
        tileStencilDescriptor.frontFaceStencil = tileStencil
        tileStencilDescriptor.backFaceStencil = tileStencil
        guard let tileStencilState = device.makeDepthStencilState(descriptor: tileStencilDescriptor) else {
            throw InkMetalRendererError.missingFunctions
        }
        self.tileStencilState = tileStencilState

        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.sAddressMode = .clampToEdge
        samplerDescriptor.tAddressMode = .clampToEdge
        guard let tileSampler = device.makeSamplerState(descriptor: samplerDescriptor) else {
            throw InkMetalRendererError.missingFunctions
        }
        self.tileSampler = tileSampler

        let nearestDescriptor = MTLSamplerDescriptor()
        nearestDescriptor.minFilter = .nearest
        nearestDescriptor.magFilter = .nearest
        nearestDescriptor.sAddressMode = .clampToEdge
        nearestDescriptor.tAddressMode = .clampToEdge
        guard let nearestTileSampler = device.makeSamplerState(descriptor: nearestDescriptor) else {
            throw InkMetalRendererError.missingFunctions
        }
        self.nearestTileSampler = nearestTileSampler
    }

    public func render(
        strokes: [MetalStroke],
        pageSize: SIMD2<Float>,
        pageOrigin: SIMD2<Float> = .zero,
        pageTransform: PageTransform = PageTransform(),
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
            var origin = pageOrigin
            var scale = SIMD2<Float>(pageTransform.scale, pageTransform.scale)
            var translation = pageTransform.translation
            var color = stroke.color
            var mode = stroke.mode
            var grain = stroke.grain

            encoder.setStencilReferenceValue(reference)
            encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&page, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
            encoder.setVertexBytes(&origin, length: MemoryLayout<SIMD2<Float>>.size, index: 2)
            encoder.setVertexBytes(&scale, length: MemoryLayout<SIMD2<Float>>.size, index: 3)
            encoder.setVertexBytes(&translation, length: MemoryLayout<SIMD2<Float>>.size, index: 4)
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

    public func renderBufferDraws(
        _ draws: [MetalBufferDraw],
        pageSize: SIMD2<Float>,
        pageTransform: PageTransform,
        descriptor: MTLRenderPassDescriptor,
        commandBuffer: MTLCommandBuffer
    ) {
        guard !draws.isEmpty,
              pageSize.x > 0, pageSize.y > 0,
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }

        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(stencilState)

        var page = pageSize
        var origin = SIMD2<Float>(0, 0)
        var scale = SIMD2<Float>(pageTransform.scale, pageTransform.scale)
        var translation = pageTransform.translation
        var reference: UInt32 = 1

        for draw in draws where draw.indexCount > 0 {
            var color = draw.color
            var mode = draw.mode
            var grain = draw.grain

            encoder.setStencilReferenceValue(reference)
            encoder.setVertexBuffer(draw.vertexBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&page, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
            encoder.setVertexBytes(&origin, length: MemoryLayout<SIMD2<Float>>.size, index: 2)
            encoder.setVertexBytes(&scale, length: MemoryLayout<SIMD2<Float>>.size, index: 3)
            encoder.setVertexBytes(&translation, length: MemoryLayout<SIMD2<Float>>.size, index: 4)
            encoder.setFragmentBytes(&color, length: MemoryLayout<SIMD4<Float>>.size, index: 0)
            encoder.setFragmentBytes(&mode, length: MemoryLayout<Int32>.size, index: 1)
            encoder.setFragmentBytes(&grain, length: MemoryLayout<Float>.size, index: 2)
            encoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: draw.indexCount,
                indexType: .uint32,
                indexBuffer: draw.indexBuffer,
                indexBufferOffset: 0
            )

            reference = reference == 255 ? 1 : reference + 1
        }

        encoder.endEncoding()
    }

    public func renderTiles(
        tiles: [(texture: MTLTexture, rect: CGRect, uvRect: CGRect)],
        pageSize: SIMD2<Float>,
        pageTransform: PageTransform,
        useNearestSampling: Bool = false,
        descriptor: MTLRenderPassDescriptor,
        commandBuffer: MTLCommandBuffer
    ) {        guard pageSize.x > 0, pageSize.y > 0 else { return }

        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        descriptor.stencilAttachment.loadAction = .clear
        descriptor.stencilAttachment.storeAction = .dontCare
        descriptor.stencilAttachment.clearStencil = 0

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }
        encoder.setRenderPipelineState(tilePipeline)
        encoder.setDepthStencilState(tileStencilState)
        encoder.setFragmentSamplerState(useNearestSampling ? nearestTileSampler : tileSampler, index: 0)

        for tile in tiles {
            let viewMinX = tile.rect.minX * CGFloat(pageTransform.scale) + CGFloat(pageTransform.translation.x)
            let viewMinY = tile.rect.minY * CGFloat(pageTransform.scale) + CGFloat(pageTransform.translation.y)
            let viewMaxX = tile.rect.maxX * CGFloat(pageTransform.scale) + CGFloat(pageTransform.translation.x)
            let viewMaxY = tile.rect.maxY * CGFloat(pageTransform.scale) + CGFloat(pageTransform.translation.y)

            let x0 = Float(viewMinX / CGFloat(pageSize.x)) * 2 - 1
            let x1 = Float(viewMaxX / CGFloat(pageSize.x)) * 2 - 1
            let y0 = 1 - Float(viewMinY / CGFloat(pageSize.y)) * 2
            let y1 = 1 - Float(viewMaxY / CGFloat(pageSize.y)) * 2

            let u0 = Float(tile.uvRect.minX)
            let u1 = Float(tile.uvRect.maxX)
            let v0 = Float(tile.uvRect.minY)
            let v1 = Float(tile.uvRect.maxY)

            let vertices = [
                TileVertex(position: SIMD2<Float>(x0, y0), uv: SIMD2<Float>(u0, v0)),
                TileVertex(position: SIMD2<Float>(x1, y0), uv: SIMD2<Float>(u1, v0)),
                TileVertex(position: SIMD2<Float>(x0, y1), uv: SIMD2<Float>(u0, v1)),
                TileVertex(position: SIMD2<Float>(x1, y1), uv: SIMD2<Float>(u1, v1))
            ]
            vertices.withUnsafeBytes { bytes in
                if let base = bytes.baseAddress {
                    encoder.setVertexBytes(base, length: bytes.count, index: 0)
                }
            }
            encoder.setFragmentTexture(tile.texture, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }

        encoder.endEncoding()
    }
}

private struct TileVertex {
    var position: SIMD2<Float>
    var uv: SIMD2<Float>
}
