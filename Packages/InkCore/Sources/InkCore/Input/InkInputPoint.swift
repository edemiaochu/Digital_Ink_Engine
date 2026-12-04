import Foundation
import UIKit

/// One raw sample captured from UIKit, before filtering or prediction.
public struct InkInputPoint: Equatable {
    public var position: SIMD2<Float>
    public var timestamp: TimeInterval
    public var force: Float
    public var altitudeAngle: Float
    public var azimuthAngle: Float
    public var estimatedProperties: UITouch.Properties
    public var estimationUpdateIndex: Int?

    public init(
        position: SIMD2<Float>,
        timestamp: TimeInterval,
        force: Float,
        altitudeAngle: Float,
        azimuthAngle: Float,
        estimatedProperties: UITouch.Properties = [],
        estimationUpdateIndex: Int? = nil
    ) {
        self.position = position
        self.timestamp = timestamp
        self.force = force
        self.altitudeAngle = altitudeAngle
        self.azimuthAngle = azimuthAngle
        self.estimatedProperties = estimatedProperties
        self.estimationUpdateIndex = estimationUpdateIndex
    }
}

/// A sample as delivered by a single UIKit callback. Coalesced samples are
/// kept in their original order and are later sorted/deduplicated by the
/// input pipeline.
public struct RawSampleEvent: Equatable {
    public var point: InkInputPoint
    public var isCoalesced: Bool
    public var isPredicted: Bool

    public init(point: InkInputPoint, isCoalesced: Bool = false, isPredicted: Bool = false) {
        self.point = point
        self.isCoalesced = isCoalesced
        self.isPredicted = isPredicted
    }
}
