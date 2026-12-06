import Foundation

public struct TrajectoryRecord: Codable, Equatable {
    public var version: Int
    public var deviceModel: String
    public var pageWidth: Float
    public var pageHeight: Float
    public var createdAt: Date
    public var strokes: [InkStroke]

    public init(
        version: Int = 1,
        deviceModel: String,
        pageWidth: Float,
        pageHeight: Float,
        createdAt: Date = Date(),
        strokes: [InkStroke]
    ) {
        self.version = version
        self.deviceModel = deviceModel
        self.pageWidth = pageWidth
        self.pageHeight = pageHeight
        self.createdAt = createdAt
        self.strokes = strokes
    }
}

public enum TrajectoryError: Error, Equatable {
    case unsupportedVersion(Int)
    case empty
}

public enum TrajectoryCodec {
    public static func encode(_ record: TrajectoryRecord) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .secondsSince1970
        return try encoder.encode(record)
    }

    public static func decode(_ data: Data) throws -> TrajectoryRecord {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let record = try decoder.decode(TrajectoryRecord.self, from: data)
        guard record.version == 1 else {
            throw TrajectoryError.unsupportedVersion(record.version)
        }
        return record
    }
}

public struct TrajectoryStep: Equatable {
    public let strokeIndex: Int
    public let pointIndex: Int
    public let point: InkPoint
    public let at: TimeInterval
    public let isFirstInStroke: Bool
    public let isLastInStroke: Bool
}

public enum TrajectoryReplayMode {
    case realTime
    case fixedStep(TimeInterval)
}

public struct TrajectoryReplayer {
    public let record: TrajectoryRecord

    public init(record: TrajectoryRecord) {
        self.record = record
    }

    public func steps(mode: TrajectoryReplayMode = .realTime) throws -> [TrajectoryStep] {
        let strokes = record.strokes.filter { !$0.points.isEmpty }
        guard !strokes.isEmpty else { throw TrajectoryError.empty }

        let firstTimestamp = strokes
            .compactMap { $0.points.first?.timestamp }
            .min() ?? 0

        var steps: [TrajectoryStep] = []
        var fixedIndex = 0

        for (strokeIndex, stroke) in strokes.enumerated() {
            for (pointIndex, point) in stroke.points.enumerated() {
                let at: TimeInterval
                switch mode {
                case .realTime:
                    at = max(0, point.timestamp - firstTimestamp)
                case let .fixedStep(interval):
                    at = Double(fixedIndex) * interval
                }

                steps.append(TrajectoryStep(
                    strokeIndex: strokeIndex,
                    pointIndex: pointIndex,
                    point: point,
                    at: at,
                    isFirstInStroke: pointIndex == 0,
                    isLastInStroke: pointIndex == stroke.points.count - 1
                ))
                fixedIndex += 1
            }
        }

        return steps.sorted {
            if $0.at == $1.at { return $0.strokeIndex == $1.strokeIndex && $0.pointIndex < $1.pointIndex }
            return $0.at < $1.at
        }
    }
}
