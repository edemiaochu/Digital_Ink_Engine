import Foundation

public struct OneEuroFilterParameters: Equatable {
    public var minCutoff: Double
    public var beta: Double
    public var dCutoff: Double

    public init(minCutoff: Double = 2.0, beta: Double = 0.02, dCutoff: Double = 1.0) {
        self.minCutoff = minCutoff
        self.beta = beta
        self.dCutoff = dCutoff
    }
}

public final class OneEuroFilter {
    private let parameters: OneEuroFilterParameters
    private var filteredValue: Double?
    private var filteredDerivative = 0.0
    private var previousTimestamp: Double?

    public init(parameters: OneEuroFilterParameters = OneEuroFilterParameters()) {
        self.parameters = parameters
    }

    public func reset() {
        filteredValue = nil
        filteredDerivative = 0
        previousTimestamp = nil
    }

    public func filter(_ value: Double, timestamp: Double) -> Double {
        guard let previousTimestamp else {
            filteredValue = value
            self.previousTimestamp = timestamp
            return value
        }

        let dt = max(0.0001, min(0.5, timestamp - previousTimestamp))
        let previous = filteredValue ?? value
        let derivative = (value - previous) / dt
        let derivativeAlpha = alpha(cutoff: parameters.dCutoff, dt: dt)
        let smoothedDerivative = derivativeAlpha * derivative + (1 - derivativeAlpha) * filteredDerivative

        let cutoff = parameters.minCutoff + parameters.beta * abs(smoothedDerivative)
        let valueAlpha = alpha(cutoff: cutoff, dt: dt)
        let result = valueAlpha * value + (1 - valueAlpha) * previous

        filteredValue = result
        filteredDerivative = smoothedDerivative
        self.previousTimestamp = timestamp
        return result
    }

    private func alpha(cutoff: Double, dt: Double) -> Double {
        let tau = 1.0 / (2.0 * Double.pi * cutoff)
        return 1.0 / (1.0 + tau / dt)
    }
}
