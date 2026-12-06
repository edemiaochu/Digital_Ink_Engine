import Foundation
import simd

public struct StrokeVertex: Equatable {
    public var position: SIMD2<Float>
    public var uv: SIMD2<Float>
    public var width: Float
    public var pressure: Float
    public var altitude: Float
    public var azimuth: Float

    public init(
        position: SIMD2<Float>,
        uv: SIMD2<Float>,
        width: Float,
        pressure: Float = 0,
        altitude: Float = 0,
        azimuth: Float = 0
    ) {
        self.position = position
        self.uv = uv
        self.width = width
        self.pressure = pressure
        self.altitude = altitude
        self.azimuth = azimuth
    }
}

public struct StrokeMeshBounds: Equatable {
    public var minX: Float
    public var minY: Float
    public var maxX: Float
    public var maxY: Float

    public init(minX: Float, minY: Float, maxX: Float, maxY: Float) {
        self.minX = minX
        self.minY = minY
        self.maxX = maxX
        self.maxY = maxY
    }

    public init(vertices: [StrokeVertex]) {
        guard let first = vertices.first else {
            self.init(minX: 0, minY: 0, maxX: 0, maxY: 0)
            return
        }
        var minX = first.position.x
        var minY = first.position.y
        var maxX = first.position.x
        var maxY = first.position.y
        for vertex in vertices.dropFirst() {
            minX = min(minX, vertex.position.x)
            minY = min(minY, vertex.position.y)
            maxX = max(maxX, vertex.position.x)
            maxY = max(maxY, vertex.position.y)
        }
        self.init(minX: minX, minY: minY, maxX: maxX, maxY: maxY)
    }
}

public struct StrokeMesh: Equatable {
    public var vertices: [StrokeVertex]
    public var indices: [UInt32]
    public var bounds: StrokeMeshBounds

    public init(vertices: [StrokeVertex], indices: [UInt32]) {
        self.vertices = vertices
        self.indices = indices
        self.bounds = StrokeMeshBounds(vertices: vertices)
    }
}

public enum StrokeVertexLayout {
    public static let stride = MemoryLayout<StrokeVertex>.stride
    public static let positionOffset = MemoryLayout<StrokeVertex>.offset(of: \.position) ?? 0
    public static let uvOffset = MemoryLayout<StrokeVertex>.offset(of: \.uv) ?? 0
    public static let widthOffset = MemoryLayout<StrokeVertex>.offset(of: \.width) ?? 0
    public static let pressureOffset = MemoryLayout<StrokeVertex>.offset(of: \.pressure) ?? 0
    public static let altitudeOffset = MemoryLayout<StrokeVertex>.offset(of: \.altitude) ?? 0
    public static let azimuthOffset = MemoryLayout<StrokeVertex>.offset(of: \.azimuth) ?? 0
    public static let indexSize = MemoryLayout<UInt32>.size
}
