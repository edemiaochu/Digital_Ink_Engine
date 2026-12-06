import UIKit
import MetalKit
import InkCore

final class InkMetalView: MTKView, MTKViewDelegate {
    private let brushLibrary: BrushLibrary
    private let renderer: InkMetalRenderer
    private let commandQueue: MTLCommandQueue
    private let tileCache: InkTileCache

    private var completed: [InkStroke] = []
    private var active: InkStroke?
    private var predicted: InkStroke?
    private var pageSize: SIMD2<Float> = .zero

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
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        pageSize = SIMD2<Float>(Float(bounds.width), Float(bounds.height))
        tileCache.update(strokes: completed, pageSize: bounds.size)
        setNeedsDisplay()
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

        tileCache.render(commandBuffer: commandBuffer, descriptor: descriptor)

        var directStrokes: [MetalStroke] = []
        if let active, let mesh = buildMesh(for: active) {
            directStrokes.append(MetalStroke(
                mesh: mesh,
                color: color(for: active),
                mode: mode(for: active),
                grain: grain(for: active)
            ))
        }
        if let predicted, let mesh = buildMesh(for: predicted) {
            directStrokes.append(MetalStroke(
                mesh: mesh,
                color: color(for: predicted),
                mode: mode(for: predicted),
                grain: grain(for: predicted)
            ))
        }

        if !directStrokes.isEmpty {
            descriptor.colorAttachments[0].loadAction = .load
            descriptor.stencilAttachment.loadAction = .clear
            descriptor.stencilAttachment.storeAction = .dontCare
            descriptor.stencilAttachment.clearStencil = 0
            renderer.render(
                strokes: directStrokes,
                pageSize: pageSize,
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
