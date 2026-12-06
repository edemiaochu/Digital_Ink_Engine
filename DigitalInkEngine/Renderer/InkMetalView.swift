import UIKit
import MetalKit
import InkCore

final class InkMetalView: MTKView, MTKViewDelegate {
    private let brushLibrary: BrushLibrary
    private let renderer: InkMetalRenderer
    private let commandQueue: MTLCommandQueue
    private let tileCache: InkTileCache
    private let activeVertexBuffer: InkDynamicBuffer
    private let activeIndexBuffer: InkDynamicBuffer
    private let predictedVertexBuffer: InkDynamicBuffer
    private let predictedIndexBuffer: InkDynamicBuffer

    private var completed: [InkStroke] = []
    private var active: InkStroke?
    private var predicted: InkStroke?
    var pageTransform = PageTransform()
    private var pageSize: SIMD2<Float> = .zero
    private var lastActiveMesh: StrokeMesh?
    private var lastActiveStrokeID: UUID?
    private var lastPredictedMesh: StrokeMesh?

    init?(frame: CGRect, brushLibrary: BrushLibrary) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let library = device.makeDefaultLibrary(),
              let commandQueue = device.makeCommandQueue(),
              let renderer = try? InkMetalRenderer(device: device, library: library) else {
            return nil
        }

        self.brushLibrary = brushLibrary
        self.commandQueue = commandQueue
        self.renderer = renderer
        self.tileCache = InkTileCache(
            device: device,
            renderer: renderer,
            brushLibrary: brushLibrary
        )
        self.activeVertexBuffer = InkDynamicBuffer(device: device)
        self.activeIndexBuffer = InkDynamicBuffer(device: device)
        self.predictedVertexBuffer = InkDynamicBuffer(device: device)
        self.predictedIndexBuffer = InkDynamicBuffer(device: device)

        super.init(frame: frame, device: device)

        delegate = self
        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .stencil8
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        isOpaque = false
        backgroundColor = .clear
        layer.isOpaque = false
        enableSetNeedsDisplay = true
        isPaused = true
        preferredFramesPerSecond = 120
        autoResizeDrawable = false
        framebufferOnly = true
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(completed: [InkStroke], active: InkStroke?, predicted: InkStroke?) {
        self.completed = completed
        self.active = active
        self.predicted = predicted

        tileCache.update(strokes: completed, pageSize: bounds.size)
        setNeedsDisplay()
    }

    func invalidateCache() {
        tileCache.invalidate()
        lastActiveMesh = nil
        lastPredictedMesh = nil
        lastActiveStrokeID = nil
        setNeedsDisplay()
    }

    var tileLOD: CGFloat { tileCache.currentLOD }
    var visibleTileCount: Int { tileCache.visibleTileCount }
    var tileMemoryBytes: Int { tileCache.estimatedTileBytes }

    override func layoutSubviews() {
        super.layoutSubviews()
        pageSize = SIMD2<Float>(Float(bounds.width), Float(bounds.height))
        let displayScale = window?.screen.scale ?? traitCollection.displayScale
        if displayScale > 0 {
            if contentScaleFactor != displayScale {
                contentScaleFactor = displayScale
            }
            let supersample: CGFloat = 2
            let renderScale = displayScale * supersample
            let targetSize = CGSize(
                width: bounds.width * renderScale,
                height: bounds.height * renderScale
            )
            if drawableSize != targetSize {
                drawableSize = targetSize
            }
            tileCache.setScreenScale(renderScale)
        }
        tileCache.update(strokes: completed, pageSize: bounds.size)
        setNeedsDisplay()
    }

    var renderScale: CGFloat {
        bounds.width > 0 ? drawableSize.width / bounds.width : 0
    }

    func draw(in view: MTKView) {
        guard pageSize.x > 0, pageSize.y > 0,
              let descriptor = currentRenderPassDescriptor,
              let drawable = currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }

        descriptor.stencilAttachment.loadAction = .clear
        descriptor.stencilAttachment.storeAction = .dontCare
        descriptor.stencilAttachment.clearStencil = 0

        let useDirectCompleted = pageTransform.scale >= 4 || completed.count <= 100
        if useDirectCompleted {
            descriptor.colorAttachments[0].loadAction = .clear
            descriptor.colorAttachments[0].storeAction = .store
            descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            let directCompleted = directCompletedStrokes()
            renderer.render(
                strokes: directCompleted,
                pageSize: pageSize,
                pageTransform: pageTransform,
                descriptor: descriptor,
                commandBuffer: commandBuffer
            )
        } else {
            tileCache.render(commandBuffer: commandBuffer, descriptor: descriptor, transform: pageTransform)
        }

        var bufferDraws: [MetalBufferDraw] = []

        if let active, let mesh = buildMesh(for: active) {
            if lastActiveStrokeID != active.id {
                lastActiveMesh = nil
                lastActiveStrokeID = active.id
            }
            uploadVertices(mesh.vertices, from: lastActiveMesh, to: activeVertexBuffer)
            uploadIndices(mesh.indices, from: lastActiveMesh, to: activeIndexBuffer)
            lastActiveMesh = mesh

            if let vertexBuffer = activeVertexBuffer.buffer,
               let indexBuffer = activeIndexBuffer.buffer {
                bufferDraws.append(MetalBufferDraw(
                    vertexBuffer: vertexBuffer,
                    indexBuffer: indexBuffer,
                    indexCount: mesh.indices.count,
                    color: color(for: active),
                    mode: mode(for: active),
                    grain: grain(for: active)
                ))
            }
        } else {
            lastActiveMesh = nil
            lastActiveStrokeID = nil
        }

        if let predicted, let mesh = buildMesh(for: predicted) {
            uploadVertices(mesh.vertices, from: lastPredictedMesh, to: predictedVertexBuffer)
            uploadIndices(mesh.indices, from: lastPredictedMesh, to: predictedIndexBuffer)
            lastPredictedMesh = mesh

            if let vertexBuffer = predictedVertexBuffer.buffer,
               let indexBuffer = predictedIndexBuffer.buffer {
                bufferDraws.append(MetalBufferDraw(
                    vertexBuffer: vertexBuffer,
                    indexBuffer: indexBuffer,
                    indexCount: mesh.indices.count,
                    color: color(for: predicted),
                    mode: mode(for: predicted),
                    grain: grain(for: predicted)
                ))
            }
        } else {
            lastPredictedMesh = nil
        }

        if !bufferDraws.isEmpty {
            descriptor.colorAttachments[0].loadAction = .load
            descriptor.stencilAttachment.loadAction = .clear
            descriptor.stencilAttachment.storeAction = .dontCare
            descriptor.stencilAttachment.clearStencil = 0
            renderer.renderBufferDraws(
                bufferDraws,
                pageSize: pageSize,
                pageTransform: pageTransform,
                descriptor: descriptor,
                commandBuffer: commandBuffer
            )
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        setNeedsDisplay()
    }

    private func buildMesh(for stroke: InkStroke) -> StrokeMesh? {
        let configuration = brushLibrary.configuration(for: stroke.brushID)
        let samples = BrushEngine.samples(for: stroke, configuration: configuration)
        guard !samples.isEmpty else { return nil }
        return StrokeMeshBuilder.build(samples: samples)
    }

    private func directCompletedStrokes() -> [MetalStroke] {
        let viewRect = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(pageSize.x),
            height: CGFloat(pageSize.y)
        )
        return completed.compactMap { stroke -> MetalStroke? in
            guard let mesh = buildMesh(for: stroke) else { return nil }
            let bounds = mesh.bounds
            let viewMin = pageTransform.viewPoint(
                fromPage: SIMD2<Float>(bounds.minX, bounds.minY)
            )
            let viewMax = pageTransform.viewPoint(
                fromPage: SIMD2<Float>(bounds.maxX, bounds.maxY)
            )
            let viewBounds = CGRect(
                x: CGFloat(min(viewMin.x, viewMax.x)),
                y: CGFloat(min(viewMin.y, viewMax.y)),
                width: CGFloat(abs(viewMax.x - viewMin.x)),
                height: CGFloat(abs(viewMax.y - viewMin.y))
            )
            guard viewBounds.intersects(viewRect) else { return nil }
            return MetalStroke(
                mesh: mesh,
                color: color(for: stroke),
                mode: mode(for: stroke),
                grain: grain(for: stroke)
            )
        }
    }

    private func uploadVertices(
        _ vertices: [StrokeVertex],
        from previous: StrokeMesh?,
        to buffer: InkDynamicBuffer
    ) {
        let offset = MeshDiff.firstVertexDifference(previous?.vertices ?? [], vertices)
        guard offset < vertices.count else { return }
        let stride = MemoryLayout<StrokeVertex>.stride
        vertices.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            buffer.upload(
                base.advanced(by: offset * stride),
                length: bytes.count - offset * stride,
                at: offset * stride
            )
        }
    }

    private func uploadIndices(
        _ indices: [UInt32],
        from previous: StrokeMesh?,
        to buffer: InkDynamicBuffer
    ) {
        let offset = MeshDiff.firstIndexDifference(previous?.indices ?? [], indices)
        guard offset < indices.count else { return }
        let stride = MemoryLayout<UInt32>.size
        indices.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            buffer.upload(
                base.advanced(by: offset * stride),
                length: bytes.count - offset * stride,
                at: offset * stride
            )
        }
    }

    private func color(for stroke: InkStroke) -> SIMD4<Float> {
        let configuration = brushLibrary.configuration(for: stroke.brushID)
        return SIMD4<Float>(
            stroke.color.red,
            stroke.color.green,
            stroke.color.blue,
            configuration.opacity
        )
    }

    private func mode(for stroke: InkStroke) -> Int32 {
        let configuration = brushLibrary.configuration(for: stroke.brushID)
        return configuration.grain > 0 ? 1 : 0
    }

    private func grain(for stroke: InkStroke) -> Float {
        brushLibrary.configuration(for: stroke.brushID).grain
    }
}
