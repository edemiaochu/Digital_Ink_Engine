import Foundation
import CoreGraphics
import simd

public struct Viewport: Equatable {
    public var transform: PageTransform
    public var minScale: Float
    public var maxScale: Float

    public init(
        transform: PageTransform = PageTransform(),
        minScale: Float = 0.25,
        maxScale: Float = 8
    ) {
        self.transform = transform
        self.minScale = minScale
        self.maxScale = maxScale
    }

    public mutating func zoom(
        by factor: Float,
        around viewPoint: SIMD2<Float>,
        pageSize: CGSize,
        viewSize: CGSize
    ) {
        guard factor > 0 else { return }
        let pageAnchor = transform.pagePoint(fromView: viewPoint)
        let newScale = min(maxScale, max(minScale, transform.scale * factor))
        transform.scale = newScale
        transform.translation = viewPoint - pageAnchor * newScale
        clamp(pageSize: pageSize, viewSize: viewSize)
    }

    public mutating func pan(
        by delta: SIMD2<Float>,
        pageSize: CGSize,
        viewSize: CGSize
    ) {
        transform.translation += delta
        clamp(pageSize: pageSize, viewSize: viewSize)
    }

    public mutating func clamp(pageSize: CGSize, viewSize: CGSize) {
        let scaledWidth = Float(pageSize.width) * transform.scale
        let scaledHeight = Float(pageSize.height) * transform.scale
        let viewWidth = Float(viewSize.width)
        let viewHeight = Float(viewSize.height)

        let minX = -scaledWidth
        let maxX = viewWidth
        let minY = -scaledHeight
        let maxY = viewHeight

        transform.translation.x = min(maxX, max(minX, transform.translation.x))
        transform.translation.y = min(maxY, max(minY, transform.translation.y))
    }

    public mutating func reset() {
        transform = PageTransform()
    }
}
