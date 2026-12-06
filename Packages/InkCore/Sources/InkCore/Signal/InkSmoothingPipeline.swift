import Foundation

/// Applies One Euro filters to position and pressure-like channels. Raw
/// samples are never modified; the returned array is for display only.
public final class InkSmoothingPipeline {
    public let enabled: Bool
    public let parameters: OneEuroFilterParameters

    private let xFilter: OneEuroFilter
    private let yFilter: OneEuroFilter
    private let pressureFilter: OneEuroFilter
    private let altitudeFilter: OneEuroFilter
    private let azimuthFilter: OneEuroFilter

    public init(
        enabled: Bool = true,
        parameters: OneEuroFilterParameters = OneEuroFilterParameters()
    ) {
        self.enabled = enabled
        self.parameters = parameters
        self.xFilter = OneEuroFilter(parameters: parameters)
        self.yFilter = OneEuroFilter(parameters: parameters)
        self.pressureFilter = OneEuroFilter(parameters: parameters)
        self.altitudeFilter = OneEuroFilter(parameters: parameters)
        self.azimuthFilter = OneEuroFilter(parameters: parameters)
    }

    public func reset() {
        xFilter.reset()
        yFilter.reset()
        pressureFilter.reset()
        altitudeFilter.reset()
        azimuthFilter.reset()
    }

    public func process(_ points: [InkPoint]) -> [InkPoint] {
        guard enabled else { return points }
        reset()

        return points.map { point in
            var filtered = point
            filtered.x = Float(xFilter.filter(Double(point.x), timestamp: point.timestamp))
            filtered.y = Float(yFilter.filter(Double(point.y), timestamp: point.timestamp))
            filtered.pressure = Float(pressureFilter.filter(Double(point.pressure), timestamp: point.timestamp))
            filtered.altitude = Float(altitudeFilter.filter(Double(point.altitude), timestamp: point.timestamp))
            filtered.azimuth = Float(azimuthFilter.filter(Double(point.azimuth), timestamp: point.timestamp))
            return filtered
        }
    }
}
