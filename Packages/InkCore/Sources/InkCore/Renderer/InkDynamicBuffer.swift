import Foundation
import Metal

public final class InkDynamicBuffer {
    public let device: MTLDevice
    public private(set) var buffer: MTLBuffer?
    public private(set) var capacity = 0
    public private(set) var lastUploadedBytes = 0

    public init(device: MTLDevice) {
        self.device = device
    }

    @discardableResult
    public func upload(
        _ data: UnsafeRawPointer,
        length: Int,
        at offset: Int = 0
    ) -> Int {
        guard length > 0 else {
            lastUploadedBytes = 0
            return 0
        }
        ensureCapacity(offset + length)
        guard let buffer else { return 0 }
        memcpy(buffer.contents().advanced(by: offset), data, length)
        lastUploadedBytes = length
        return length
    }

    public func ensureCapacity(_ required: Int) {
        guard required > capacity else { return }
        var newCapacity = max(required, 1024)
        if capacity > 0 {
            newCapacity = max(newCapacity, capacity * 2)
        }
        guard let newBuffer = device.makeBuffer(
            length: newCapacity,
            options: .storageModeShared
        ) else {
            return
        }
        if let oldBuffer = buffer, capacity > 0 {
            memcpy(newBuffer.contents(), oldBuffer.contents(), min(capacity, newCapacity))
        }
        buffer = newBuffer
        capacity = newCapacity
    }
}
