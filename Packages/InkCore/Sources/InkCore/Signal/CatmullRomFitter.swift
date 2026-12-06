import Foundation
import simd

/// Centripetal Catmull-Rom fitting with adaptive subdivision. The raw input
/// points are not modified; the returned polyline is for rendering only.
public enum CatmullRomFitter {
    public static func fit(points: [InkPoint], spacing: Float = 1.0) -> [InkPoint] {
        guard points.count >= 2 else { return points }

        let targetSpacing = max(Float(0.25), spacing)
        var result: [InkPoint] = [points[0]]
        let count = points.count

        for index in 0..<(count - 1) {
            let p0 = points[max(0, index - 1)]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = points[min(count - 1, index + 2)]

            let segmentLength = distance(p1, p2)
            guard segmentLength > 0.0001 else { continue }

            let steps = max(1, Int(ceil(segmentLength / Double(targetSpacing))))
            let t0 = 0.0
            let t1 = t0 + pow(max(distance(p0, p1), 0.0001), 0.5)
            let t2 = t1 + pow(segmentLength, 0.5)
            let t3 = t2 + pow(max(distance(p2, p3), 0.0001), 0.5)

            for step in 1...steps {
                let fraction = Double(step) / Double(steps)
                let t = t1 + (t2 - t1) * fraction
                result.append(interpolate(p0, p1, p2, p3, t0, t1, t2, t3, t))
            }
        }

        if let last = points.last {
            if let resultLast = result.last,
               resultLast.x != last.x || resultLast.y != last.y {
                result.append(last)
            }
        }
        return result
    }

    private static func interpolate(
        _ p0: InkPoint,
        _ p1: InkPoint,
        _ p2: InkPoint,
        _ p3: InkPoint,
        _ t0: Double,
        _ t1: Double,
        _ t2: Double,
        _ t3: Double,
        _ t: Double
    ) -> InkPoint {
        let denominator = max(0.0001, t2 - t1)
        let s = min(1, max(0, (t - t1) / denominator))

        let s2 = s * s
        let s3 = s2 * s
        let h00 = 2 * s3 - 3 * s2 + 1
        let h10 = s3 - 2 * s2 + s
        let h01 = -2 * s3 + 3 * s2
        let h11 = s3 - s2

        let v0 = vector(p0)
        let v1 = vector(p1)
        let v2 = vector(p2)
        let v3 = vector(p3)

        let m1 = (v2 - v0) / max(0.0001, t2 - t0)
        let m2 = (v3 - v1) / max(0.0001, t3 - t1)
        let value = h00 * v1 + h10 * denominator * m1 + h01 * v2 + h11 * denominator * m2

        return InkPoint(
            x: Float(value.x),
            y: Float(value.y),
            timestamp: scalar(p0.timestamp, p1.timestamp, p2.timestamp, p3.timestamp, t0, t1, t2, t3, t, h00, h10, h01, h11, denominator),
            pressure: Float(scalar(Double(p0.pressure), Double(p1.pressure), Double(p2.pressure), Double(p3.pressure), t0, t1, t2, t3, t, h00, h10, h01, h11, denominator)),
            altitude: Float(scalar(Double(p0.altitude), Double(p1.altitude), Double(p2.altitude), Double(p3.altitude), t0, t1, t2, t3, t, h00, h10, h01, h11, denominator)),
            azimuth: Float(scalar(Double(p0.azimuth), Double(p1.azimuth), Double(p2.azimuth), Double(p3.azimuth), t0, t1, t2, t3, t, h00, h10, h01, h11, denominator)),
            estimationUpdateIndex: nil
        )
    }

    private static func scalar(
        _ v0: Double,
        _ v1: Double,
        _ v2: Double,
        _ v3: Double,
        _ t0: Double,
        _ t1: Double,
        _ t2: Double,
        _ t3: Double,
        _ t: Double,
        _ h00: Double,
        _ h10: Double,
        _ h01: Double,
        _ h11: Double,
        _ denominator: Double
    ) -> Double {
        let m1 = (v2 - v0) / max(0.0001, t2 - t0)
        let m2 = (v3 - v1) / max(0.0001, t3 - t1)
        return h00 * v1 + h10 * denominator * m1 + h01 * v2 + h11 * denominator * m2
    }

    private static func vector(_ point: InkPoint) -> SIMD2<Double> {
        SIMD2<Double>(Double(point.x), Double(point.y))
    }

    private static func distance(_ a: InkPoint, _ b: InkPoint) -> Double {
        let dx = Double(b.x - a.x)
        let dy = Double(b.y - a.y)
        return (dx * dx + dy * dy).squareRoot()
    }
}
