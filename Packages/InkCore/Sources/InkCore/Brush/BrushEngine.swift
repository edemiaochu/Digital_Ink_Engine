import Foundation
import simd

public struct BrushSample: Equatable {
    public var position: SIMD2<Float>
    public var width: Float
    public var alpha: Float
    public var speed: Float
    public var pressure: Float
    public var altitude: Float
    public var azimuth: Float

    public init(
        position: SIMD2<Float>,
        width: Float,
        alpha: Float,
        speed: Float,
        pressure: Float,
        altitude: Float = 0,
        azimuth: Float = 0
    ) {
        self.position = position
        self.width = width
        self.alpha = alpha
        self.speed = speed
        self.pressure = pressure
        self.altitude = altitude
        self.azimuth = azimuth
    }
}

public enum BrushEngine {
    public static func samples(
        for stroke: InkStroke,
        configuration: BrushConfiguration
    ) -> [BrushSample] {
        guard !stroke.points.isEmpty else { return [] }

        let widthScale = stroke.width / max(configuration.baseWidth, 0.001)
        var samples: [BrushSample] = []
        var smoothedSpeed: Float = 0

        for (index, point) in stroke.points.enumerated() {
            let speed: Float
            if index == 0 {
                speed = 0
            } else {
                let previous = stroke.points[index - 1]
                let dt = max(0.0001, Float(point.timestamp - previous.timestamp))
                let dx = point.x - previous.x
                let dy = point.y - previous.y
                speed = (dx * dx + dy * dy).squareRoot() / dt
            }
            smoothedSpeed = index == 0 ? speed : 0.65 * smoothedSpeed + 0.35 * speed

            let pressure = min(1, max(0, point.pressure))
            let curve = configuration.pressureCurve.value(for: pressure)
            let pressureWidth = configuration.minWidth
                + (configuration.maxWidth - configuration.minWidth) * curve

            let velocityFactor = 1 - configuration.velocityResponse
                * min(1, smoothedSpeed / max(1, configuration.velocityReference))
            let tilt = 1 - min(1, max(0, point.altitude / (Float.pi / 2)))
            let tiltFactor = 1 + configuration.tiltResponse * tilt

            let width = max(0.2, pressureWidth * velocityFactor * tiltFactor * widthScale)
            let alpha = min(1, max(0, configuration.opacity))
            samples.append(BrushSample(
                position: SIMD2<Float>(point.x, point.y),
                width: width,
                alpha: alpha,
                speed: smoothedSpeed,
                pressure: pressure,
                altitude: point.altitude,
                azimuth: point.azimuth
            ))
        }

        return samples
    }
}
