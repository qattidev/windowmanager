import Foundation

/// Placeholder trigger adapter demonstrating how mouse-only triggers (e.g., modifier + drag flick
/// or discrete scroll wheel step) plug into the shared `GestureCoordinator` pipeline in v0.1+.
public final class MouseTriggerStub: InputTriggerProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var intentHandler: (@Sendable (GestureIntent) -> Void)?
    private var isRunning = false

    public init() {}

    public var onIntent: (@Sendable (GestureIntent) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return intentHandler
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            intentHandler = newValue
        }
    }

    public func start(log: LogContext) -> Bool {
        lock.lock()
        isRunning = true
        lock.unlock()
        log.info("MouseTriggerStub initialized (inactive placeholder reserved for v0.1 mouse triggers)")
        return true
    }

    public func stop(log: LogContext) {
        lock.lock()
        isRunning = false
        lock.unlock()
        log.debug("MouseTriggerStub stopped")
    }

    public func emitSimulatedIntent(_ intent: GestureIntent) {
        lock.lock()
        let handler = isRunning ? intentHandler : nil
        lock.unlock()
        handler?(intent)
    }
}
