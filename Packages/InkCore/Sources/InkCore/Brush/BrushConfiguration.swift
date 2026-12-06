import Foundation

public enum PressureCurve: Codable, Equatable {
    case linear
    case gamma(Double)
    case easeInOut

    public func value(for pressure: Float) -> Float {
        let p = min(1, max(0, Double(pressure)))
        switch self {
        case .linear:
            return Float(p)
        case let .gamma(exponent):
            return Float(pow(p, max(0.01, exponent)))
        case .easeInOut:
            return Float(p * p * (3 - 2 * p))
        }
    }
}

public struct BrushConfiguration: Codable, Equatable, Identifiable {
    public var id: String
    public var displayName: String
    public var baseWidth: Float
    public var minWidth: Float
    public var maxWidth: Float
    public var opacity: Float
    public var pressureResponse: Float
    public var velocityResponse: Float
    public var velocityReference: Float
    public var tiltResponse: Float
    public var pressureCurve: PressureCurve
    public var grain: Float

    public init(
        id: String,
        displayName: String,
        baseWidth: Float,
        minWidth: Float,
        maxWidth: Float,
        opacity: Float = 1,
        pressureResponse: Float = 1,
        velocityResponse: Float = 0,
        velocityReference: Float = 1500,
        tiltResponse: Float = 0,
        pressureCurve: PressureCurve = .linear,
        grain: Float = 0
    ) {
        self.id = id
        self.displayName = displayName
        self.baseWidth = baseWidth
        self.minWidth = minWidth
        self.maxWidth = maxWidth
        self.opacity = opacity
        self.pressureResponse = pressureResponse
        self.velocityResponse = velocityResponse
        self.velocityReference = velocityReference
        self.tiltResponse = tiltResponse
        self.pressureCurve = pressureCurve
        self.grain = grain
    }
}

public struct BrushLibrary {
    public let presets: [BrushConfiguration]

    public init(presets: [BrushConfiguration]) {
        self.presets = presets
    }

    public func configuration(for id: String) -> BrushConfiguration {
        presets.first(where: { $0.id == id }) ?? presets[0]
    }

    public var defaultConfiguration: BrushConfiguration {
        configuration(for: "pen")
    }

    public static let standard: BrushLibrary = {
        BrushLibrary(presets: [
            BrushConfiguration(
                id: "ballpoint",
                displayName: "Ballpoint",
                baseWidth: 2.5,
                minWidth: 2.2,
                maxWidth: 3.2,
                opacity: 1,
                pressureResponse: 0.2,
                velocityResponse: 0.1,
                pressureCurve: .linear
            ),
            BrushConfiguration(
                id: "pen",
                displayName: "Pen",
                baseWidth: 3,
                minWidth: 1,
                maxWidth: 6,
                opacity: 1,
                pressureResponse: 0.9,
                velocityResponse: 0.35,
                velocityReference: 1500,
                tiltResponse: 0.15,
                pressureCurve: .gamma(0.8)
            ),
            BrushConfiguration(
                id: "pencil",
                displayName: "Pencil",
                baseWidth: 3.5,
                minWidth: 2,
                maxWidth: 5,
                opacity: 0.82,
                pressureResponse: 0.6,
                velocityResponse: 0.2,
                tiltResponse: 0.1,
                pressureCurve: .gamma(1.2),
                grain: 0.35
            ),
            BrushConfiguration(
                id: "highlighter",
                displayName: "Highlighter",
                baseWidth: 16,
                minWidth: 14,
                maxWidth: 20,
                opacity: 0.35,
                pressureResponse: 0.1,
                velocityResponse: 0,
                tiltResponse: 0.05,
                pressureCurve: .linear
            ),
            BrushConfiguration(
                id: "brush",
                displayName: "Brush",
                baseWidth: 7,
                minWidth: 1.5,
                maxWidth: 14,
                opacity: 0.95,
                pressureResponse: 1,
                velocityResponse: 0.3,
                velocityReference: 1200,
                tiltResponse: 0.8,
                pressureCurve: .gamma(0.7)
            )
        ])
    }()
}
