import UIKit
import Metal
import InkCore

final class InkTileCache {
    private struct TileKey: Hashable {
        var x: Int
        var y: Int
    }

    private struct Tile {
        var texture: MTLTexture
        var stencil: MTLTexture
        var rect: CGRect
    }

    private let device: MTLDevice
    private let renderer: InkMetalRenderer
    private let brushLibrary: BrushLibrary
    private let tileSize: CGFloat = 256
    private let scale: CGFloat

    private var tiles: [TileKey: Tile] = [:]
    private var strokes: [InkStroke] = []
    private var meshes: [UUID: StrokeMesh] = [:]
    private var pageSize: CGSize = .zero
    private var signature = ""
    private var needsRebuild = true

    init(
        device: MTLDevice,
        renderer: InkMetalRenderer,
        brushLibrary: BrushLibrary,
        scale: CGFloat = UIScreen.main.scale
    ) {
        self.device = device
        self.renderer = renderer
        self.brushLibrary = brushLibrary
        self.scale = scale
    }

    func update(strokes: [InkStroke], pageSize: CGSize) {
        let newSignature = strokes
            .map { "\($0.id.uuidString):\($0.points.count)" }
            .joined(separator: "|")
        let pageChanged = pageSize != self.pageSize
        if newSignature == signature, !pageChanged {
            self.strokes = strokes
            return
        }

        self.strokes = strokes
        self.pageSize = pageSize
        signature = newSignature
        needsRebuild = true

        let ids = Set(strokes.map(\.id))
        meshes = meshes.filter { ids.contains($0.key) }
    }

    func invalidate() {
        needsRebuild = true
    }

    var tileCount: Int { tiles.count }
    var tileRects: [CGRect] { tiles.values.map(\.rect) }

    func render(commandBuffer: MTLCommandBuffer, descriptor: MTLRenderPassDescriptor) {
        guard pageSize.width > 0, pageSize.height > 0 else { return }
        if needsRebuild {
            rebuild(commandBuffer: commandBuffer)
        }

        let tileDraws = tiles.values.map { tile in
            (texture: tile.texture, rect: tile.rect)
        }
        renderer.renderTiles(
            tiles: tileDraws,
            pageSize: SIMD2<Float>(Float(pageSize.width), Float(pageSize.height)),
            descriptor: descriptor,
            commandBuffer: commandBuffer
        )
    }

    private func rebuild(commandBuffer: MTLCommandBuffer) {
        let columns = max(1, Int(ceil(pageSize.width / tileSize)))
        let rows = max(1, Int(ceil(pageSize.height / tileSize)))
        var rebuilt: [TileKey: Tile] = [:]

        for row in 0..<rows {
            for column in 0..<columns {
                let rect = CGRect(
                    x: CGFloat(column) * tileSize,
                    y: CGFloat(row) * tileSize,
                    width: min(tileSize, pageSize.width - CGFloat(column) * tileSize),
                    height: min(tileSize, pageSize.height - CGFloat(row) * tileSize)
                )
                guard rect.width > 0, rect.height > 0 else { continue }

                let key = TileKey(x: column, y: row)
                let pixelWidth = max(1, Int((rect.width * scale).rounded()))
                let pixelHeight = max(1, Int((rect.height * scale).rounded()))
                guard let texture = makeTexture(
                    format: .bgra8Unorm,
                    width: pixelWidth,
                    height: pixelHeight,
                    usage: [.renderTarget, .shaderRead]
                ), let stencil = makeTexture(
                    format: .stencil8,
                    width: pixelWidth,
                    height: pixelHeight,
                    usage: [.renderTarget]
                ) else {
                    continue
                }

                let pass = MTLRenderPassDescriptor()
                pass.colorAttachments[0].texture = texture
                pass.colorAttachments[0].loadAction = .clear
                pass.colorAttachments[0].storeAction = .store
                pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
                pass.stencilAttachment.texture = stencil
                pass.stencilAttachment.loadAction = .clear
                pass.stencilAttachment.storeAction = .dontCare
                pass.stencilAttachment.clearStencil = 0

                let expanded = rect.insetBy(dx: -2, dy: -2)
                let drawableStrokes = strokes.compactMap { stroke -> MetalStroke? in
                    guard let mesh = mesh(for: stroke),
                          meshBounds(mesh).intersects(expanded) else {
                        return nil
                    }
                    let configuration = brushLibrary.configuration(for: stroke.brushID)
                    return MetalStroke(
                        mesh: mesh,
                        color: SIMD4<Float>(
                            stroke.color.red,
                            stroke.color.green,
                            stroke.color.blue,
                            configuration.opacity
                        ),
                        mode: configuration.grain > 0 ? 1 : 0,
                        grain: configuration.grain
                    )
                }

                renderer.render(
                    strokes: drawableStrokes,
                    pageSize: SIMD2<Float>(Float(rect.width), Float(rect.height)),
                    pageOrigin: SIMD2<Float>(Float(rect.minX), Float(rect.minY)),
                    descriptor: pass,
                    commandBuffer: commandBuffer
                )

                rebuilt[key] = Tile(texture: texture, stencil: stencil, rect: rect)
            }
        }

        tiles = rebuilt
        needsRebuild = false
    }

    private func mesh(for stroke: InkStroke) -> StrokeMesh? {
        if let cached = meshes[stroke.id] {
            return cached
        }
        let configuration = brushLibrary.configuration(for: stroke.brushID)
        let samples = BrushEngine.samples(for: stroke, configuration: configuration)
        guard !samples.isEmpty else { return nil }
        let mesh = StrokeMeshBuilder.build(samples: samples)
        meshes[stroke.id] = mesh
        return mesh
    }

    private func meshBounds(_ mesh: StrokeMesh) -> CGRect {
        CGRect(
            x: CGFloat(mesh.bounds.minX),
            y: CGFloat(mesh.bounds.minY),
            width: CGFloat(mesh.bounds.maxX - mesh.bounds.minX),
            height: CGFloat(mesh.bounds.maxY - mesh.bounds.minY)
        )
    }

    private func makeTexture(
        format: MTLPixelFormat,
        width: Int,
        height: Int,
        usage: MTLTextureUsage
    ) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = usage
        descriptor.storageMode = .private
        return device.makeTexture(descriptor: descriptor)
    }
}
