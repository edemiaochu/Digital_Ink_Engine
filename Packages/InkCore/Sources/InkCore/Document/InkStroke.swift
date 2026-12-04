import Foundation
import UIKit

public struct InkColor: Codable, Equatable {
    public var red: Float
    public var green: Float
    public var blue: Float
    public var alpha: Float

    public init(red: Float, green: Float, blue: Float, alpha: Float = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public static let black = InkColor(red: 0, green: 0, blue: 0)

    public var uiColor: UIColor {
        UIColor(
            red: CGFloat(red),
            green: CGFloat(green),
            blue: CGFloat(blue),
            alpha: CGFloat(alpha)
        )
    }
}

public struct InkPoint: Codable, Equatable {
    public var x: Float
    public var y: Float
    public var timestamp: Double
    public var pressure: Float
    public var altitude: Float
    public var azimuth: Float
    public var estimationUpdateIndex: Int?

    public init(
        x: Float,
        y: Float,
        timestamp: Double,
        pressure: Float,
        altitude: Float,
        azimuth: Float,
        estimationUpdateIndex: Int? = nil
    ) {
        self.x = x
        self.y = y
        self.timestamp = timestamp
        self.pressure = pressure
        self.altitude = altitude
        self.azimuth = azimuth
        self.estimationUpdateIndex = estimationUpdateIndex
    }

    public var position: SIMD2<Float> {
        get { SIMD2<Float>(x, y) }
        set {
            x = newValue.x
            y = newValue.y
        }
    }
}

public struct InkStroke: Codable, Equatable, Identifiable {
    public var id: UUID
    public var brushID: String
    public var color: InkColor
    public var width: Float
    public var points: [InkPoint]
    public var isFinalized: Bool

    public init(
        id: UUID = UUID(),
        brushID: String = "pen",
        color: InkColor = .black,
        width: Float = 3,
        points: [InkPoint] = [],
        isFinalized: Bool = false
    ) {
        self.id = id
        self.brushID = brushID
        self.color = color
        self.width = width
        self.points = points
        self.isFinalized = isFinalized
    }

    public mutating func append(_ point: InkPoint) {
        guard !isFinalized else { return }
        points.append(point)
    }

    public mutating func finalize() {
        isFinalized = true
    }

    public var boundingBox: CGRect? {
        guard let first = points.first else { return nil }
        var minX = first.x
        var maxX = first.x
        var minY = first.y
        var maxY = first.y
        for point in points.dropFirst() {
            minX = min(minX, point.x)
            maxX = max(maxX, point.x)
            minY = min(minY, point.y)
            maxY = max(maxY, point.y)
        }
        let padding = width / 2
        return CGRect(
            x: CGFloat(minX - padding),
            y: CGFloat(minY - padding),
            width: CGFloat(maxX - minX + width),
            height: CGFloat(maxY - minY + width)
        )
    }
}
