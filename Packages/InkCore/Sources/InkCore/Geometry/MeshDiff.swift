import Foundation

public enum MeshDiff {
    public static func firstVertexDifference(
        _ old: [StrokeVertex],
        _ new: [StrokeVertex]
    ) -> Int {
        let count = min(old.count, new.count)
        for index in 0..<count where old[index] != new[index] {
            return index
        }
        return count
    }

    public static func firstIndexDifference(
        _ old: [UInt32],
        _ new: [UInt32]
    ) -> Int {
        let count = min(old.count, new.count)
        for index in 0..<count where old[index] != new[index] {
            return index
        }
        return count
    }
}
