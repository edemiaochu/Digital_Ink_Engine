import Foundation

enum LaunchMarker {
    static func write() {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }
        let marker = documents.appendingPathComponent("launch-marker.txt")
        let body = "launched \(ISO8601DateFormatter().string(from: Date()))\n"
        try? body.write(to: marker, atomically: true, encoding: .utf8)
    }
}
