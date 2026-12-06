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
        var displayRect: CGRect
        var renderRect: CGRect
        var uvRect: CGRect
    }

    private let device: MTLDevice
    private let renderer: InkMetalRenderer
    private let brushLibrary: BrushLibrary
    private let baseTileSize: CGFloat = 256
    private let guardInset: CGFloat = 1
    private var screenScale: CGFloat
    private var currentTileSize: CGFloat {
        if currentLOD >= 16 { return 64 }
        if currentLOD >= 8 { return 128 }
        return baseTileSize
    }

    private var tiles: [TileKey: Tile] = [:]
    private var strokes: [InkStroke] = []
    private var strokeBounds: [UUID: CGRect] = [:]
    private var meshes: [UUID: StrokeMesh] = [:]
    private var pageSize: CGSize = .zero
    private var signature = ""
    private var dirtyTiles: Set<TileKey> = []
    private var needsFullRebuild = true
    private var lastRebuiltTileKeys: Set<TileKey> = []
    private(set) var lastRebuildMilliseconds: Double = 0
    private(set) var currentLOD: CGFloat
    private(set) var didDowngradeForMemory = false
    private let memoryBudget = 256 * 1024 * 1024

    init(
        device: MTLDevice,
        renderer: InkMetalRenderer,
        brushLibrary: BrushLibrary,
        scale: CGFloat = UIScreen.main.scale
    ) {
        self.device = device
        self.renderer = renderer
        self.brushLibrary = brushLibrary
        self.screenScale = scale
        self.currentLOD = scale
    }

    func setScreenScale(_ scale: CGFloat) {
        guard scale > 0, scale != screenScale else { return }
        screenScale = scale
        currentLOD = scale
        tiles.removeAll()
        dirtyTiles.removeAll()
        needsFullRebuild = true
    }

    var estimatedTileBytes: Int {
        tiles.values.reduce(0) { total, tile in
            total
                + tile.texture.width * tile.texture.height * 4
                + tile.stencil.width * tile.stencil.height
        }
    }

    var visibleTileCount: Int { tiles.count }

    func update(strokes: [InkStroke], pageSize: CGSize) {
        let newSignature = strokes
            .map { "\($0.id.uuidString):\($0.points.count)" }
            .joined(separator: "|")
        let pageChanged = pageSize != self.pageSize
        if newSignature == signature, !pageChanged {
            self.strokes = strokes
            return
        }

        let oldStrokes = Dictionary(uniqueKeysWithValues: self.strokes.map { ($0.id, $0) })
        let oldBounds = strokeBounds
        self.strokes = strokes
        self.pageSize = pageSize
        signature = newSignature

        if pageChanged {
            tiles.removeAll()
            strokeBounds.removeAll()
            meshes.removeAll()
            dirtyTiles.removeAll()
            needsFullRebuild = true
            return
        }

        let newIDs = Set(strokes.map(\.id))
        for (id, bounds) in oldBounds where !newIDs.contains(id) {
            invalidate(bounds)
            strokeBounds[id] = nil
            meshes[id] = nil
        }

        for stroke in strokes {
            let previous = oldStrokes[stroke.id]
            let changed = previous == nil || previous?.points.count != stroke.points.count
            guard changed, let mesh = mesh(for: stroke) else { continue }
            let bounds = meshBounds(mesh)
            strokeBounds[stroke.id] = bounds
            invalidate(bounds)
        }
    }

    func invalidate() {
        needsFullRebuild = true
        dirtyTiles.removeAll()
    }

    var tileCount: Int { tiles.count }
    var tileRects: [CGRect] { tiles.values.map(\.displayRect) }
    var lastRebuiltTileCount: Int { lastRebuiltTileKeys.count }

    func render(
        commandBuffer: MTLCommandBuffer,
        descriptor: MTLRenderPassDescriptor,
        transform: PageTransform
    ) {
        guard pageSize.width > 0, pageSize.height > 0 else { return }

        let desiredLOD = lodScale(for: transform.scale)
        if desiredLOD != currentLOD {
            currentLOD = desiredLOD
            tiles.removeAll()
            dirtyTiles.removeAll()
            needsFullRebuild = true
        }

        let visible = visibleGrid(transform: transform)
        let visibleKeys = Set(visible.keys)
        tiles = tiles.filter { visibleKeys.contains($0.key) }

        while estimatedBytes(for: visibleKeys) > memoryBudget, currentLOD > 1 {
            currentLOD /= 2
            didDowngradeForMemory = true
            tiles.removeAll()
            dirtyTiles.removeAll()
            needsFullRebuild = true
        }

        if needsFullRebuild {
            dirtyTiles = visibleKeys
            needsFullRebuild = false
        } else {
            dirtyTiles = dirtyTiles.intersection(visibleKeys)
        }

        if !dirtyTiles.isEmpty {
            rebuild(commandBuffer: commandBuffer, grid: visible)
        }

        let tileDraws = tiles.values.map { tile in
            (texture: tile.texture, rect: tile.displayRect, uvRect: tile.uvRect)
        }
        let useNearestSampling = false
        renderer.renderTiles(
            tiles: tileDraws,
            pageSize: SIMD2<Float>(Float(pageSize.width), Float(pageSize.height)),
            pageTransform: transform,
            useNearestSampling: useNearestSampling,
            descriptor: descriptor,
            commandBuffer: commandBuffer
        )
    }

    private func rebuild(commandBuffer: MTLCommandBuffer, grid: [TileKey: CGRect]) {
        let start = CFAbsoluteTimeGetCurrent()
        var rebuilt: Set<TileKey> = []

        for key in dirtyTiles {
            guard let displayRect = grid[key] else { continue }
            let tile: Tile
            if let existing = tiles[key] {
                tile = existing
            } else if let created = makeTile(displayRect: displayRect, key: key) {
                tile = created
                tiles[key] = created
            } else {
                continue
            }

            renderTile(tile, commandBuffer: commandBuffer)
            rebuilt.insert(key)
        }

        lastRebuiltTileKeys = rebuilt
        lastRebuildMilliseconds = (CFAbsoluteTimeGetCurrent() - start) * 1000
        dirtyTiles.removeAll()
    }

    private func renderTile(_ tile: Tile, commandBuffer: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = tile.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.stencilAttachment.texture = tile.stencil
        pass.stencilAttachment.loadAction = .clear
        pass.stencilAttachment.storeAction = .dontCare
        pass.stencilAttachment.clearStencil = 0

        let expanded = tile.renderRect.insetBy(dx: -2, dy: -2)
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
            pageSize: SIMD2<Float>(Float(tile.renderRect.width), Float(tile.renderRect.height)),
            pageOrigin: SIMD2<Float>(Float(tile.renderRect.minX), Float(tile.renderRect.minY)),
            descriptor: pass,
            commandBuffer: commandBuffer
        )
    }

    private func lodScale(for zoom: Float) -> CGFloat {
        let desired = CGFloat(zoom) * screenScale
        let clamped = min(16, max(1, desired))
        var lod: CGFloat = 1
        while lod < clamped {
            lod *= 2
        }
        return lod
    }

    private func visibleGrid(transform: PageTransform) -> [TileKey: CGRect] {
        let viewSize = pageSize
        let viewWidth = Float(viewSize.width)
        let viewHeight = Float(viewSize.height)
        let p0 = transform.pagePoint(fromView: SIMD2<Float>(0, 0))
        let p1 = transform.pagePoint(fromView: SIMD2<Float>(viewWidth, viewHeight))

        let pageRect = CGRect(
            x: CGFloat(min(p0.x, p1.x)),
            y: CGFloat(min(p0.y, p1.y)),
            width: CGFloat(abs(p1.x - p0.x)),
            height: CGFloat(abs(p1.y - p0.y))
        )
        let expanded = pageRect.insetBy(dx: -currentTileSize, dy: -currentTileSize)
        return makeGrid().filter { $0.value.intersects(expanded) }
    }

    private func estimatedBytes(for keys: Set<TileKey>) -> Int {
        let pixelSize = Int((currentTileSize * currentLOD).rounded())
        return keys.count * pixelSize * pixelSize * 5
    }

    private func makeGrid() -> [TileKey: CGRect] {
        let columns = max(1, Int(ceil(pageSize.width / currentTileSize)))
        let rows = max(1, Int(ceil(pageSize.height / currentTileSize)))
        var grid: [TileKey: CGRect] = [:]

        for row in 0..<rows {
            for column in 0..<columns {
                let rect = CGRect(
                    x: CGFloat(column) * currentTileSize,
                    y: CGFloat(row) * currentTileSize,
                    width: min(currentTileSize, pageSize.width - CGFloat(column) * currentTileSize),
                    height: min(currentTileSize, pageSize.height - CGFloat(row) * currentTileSize)
                )
                guard rect.width > 0, rect.height > 0 else { continue }
                grid[TileKey(x: column, y: row)] = rect
            }
        }
        return grid
    }

    private func makeTile(displayRect: CGRect, key: TileKey) -> Tile? {
        let pageRect = CGRect(origin: .zero, size: pageSize)
        let renderRect = displayRect
            .insetBy(dx: -guardInset, dy: -guardInset)
            .intersection(pageRect)
        guard renderRect.width > 0, renderRect.height > 0 else { return nil }

        let pixelWidth = max(1, Int((renderRect.width * currentLOD).rounded()))
        let pixelHeight = max(1, Int((renderRect.height * currentLOD).rounded()))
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
            return nil
        }

        let uvRect = CGRect(
            x: (displayRect.minX - renderRect.minX) / renderRect.width,
            y: (displayRect.minY - renderRect.minY) / renderRect.height,
            width: displayRect.width / renderRect.width,
            height: displayRect.height / renderRect.height
        )

        return Tile(
            texture: texture,
            stencil: stencil,
            displayRect: displayRect,
            renderRect: renderRect,
            uvRect: uvRect
        )
    }

    private func invalidate(_ bounds: CGRect) {
        let grid = makeGrid()
        let expanded = bounds.insetBy(dx: -2, dy: -2)
        for (key, rect) in grid where rect.intersects(expanded) {
            dirtyTiles.insert(key)
        }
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
