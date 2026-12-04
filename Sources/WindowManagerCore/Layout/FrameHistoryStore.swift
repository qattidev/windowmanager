import Foundation

public final class FrameHistoryStore: @unchecked Sendable {
    private let lock = NSLock()
    private var originalFrames: [UInt32: QuartzRect] = [:]

    public init() {}

    public func recordOriginalFrameIfAbsent(_ frame: QuartzRect, for windowID: UInt32) {
        lock.lock()
        defer { lock.unlock() }
        if originalFrames[windowID] == nil {
            originalFrames[windowID] = frame
        }
    }

    public func previousFrame(for windowID: UInt32) -> QuartzRect? {
        lock.lock()
        defer { lock.unlock() }
        return originalFrames[windowID]
    }

    @discardableResult
    public func consumePreviousFrame(for windowID: UInt32) -> QuartzRect? {
        lock.lock()
        defer { lock.unlock() }
        return originalFrames.removeValue(forKey: windowID)
    }

    public func clear(windowID: UInt32) {
        lock.lock()
        defer { lock.unlock() }
        originalFrames.removeValue(forKey: windowID)
    }

    public func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        originalFrames.removeAll()
    }
}
