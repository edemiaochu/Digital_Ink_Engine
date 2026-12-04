import Foundation
import simd

/// Screen-space to page-space mapping. Page coordinates are the only
/// coordinates written to documents.
public struct PageTransform: Equatable {
    public var scale: Float
    public var translation: SIMD2<Float>

    public init(scale: Float = 1, translation: SIMD2<Float> = .zero) {
        self.scale = max(scale, 0.0001)
        self.translation = translation
    }

    public func pagePoint(fromView point: SIMD2<Float>) -> SIMD2<Float> {
        (point - translation) / scale
    }

    public func viewPoint(fromPage point: SIMD2<Float>) -> SIMD2<Float> {
        point * scale + translation
    }
}
