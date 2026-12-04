import Foundation

public struct WindowServerCandidate: Equatable, Sendable {
    public let windowID: UInt32
    public let ownerPID: Int32
    public let bundleID: String
    public let appName: String
    public let title: String
    public let bounds: QuartzRect
    public let layer: Int
    public let alpha: Double
    public let isOnScreen: Bool

    public init(
        windowID: UInt32,
        ownerPID: Int32,
        bundleID: String,
        appName: String = "",
        title: String = "",
        bounds: QuartzRect,
        layer: Int,
        alpha: Double,
        isOnScreen: Bool
    ) {
        self.windowID = windowID
        self.ownerPID = ownerPID
        self.bundleID = bundleID
        self.appName = appName
        self.title = title
        self.bounds = bounds
        self.layer = layer
        self.alpha = alpha
        self.isOnScreen = isOnScreen
    }
}

public struct WindowTargetResolver: Sendable {
    public static let minimumAlpha: Double = 0.01
    public static let minimumDimension: Double = 60.0

    public init() {}

    public func resolveCandidate(
        at cursorPoint: QuartzPoint,
        candidates: [WindowServerCandidate],
        currentProcessPID: Int32,
        log: LogContext
    ) -> WindowServerCandidate? {
        for candidate in candidates {
            guard isEligible(candidate, currentProcessPID: currentProcessPID) else {
                continue
            }
            if candidate.bounds.contains(cursorPoint) {
                log.with([
                    "windowID": "\(candidate.windowID)",
                    "bundleID": candidate.bundleID
                ]).debug("Resolved window under cursor via WindowServer z-order")
                return candidate
            }
        }
        return nil
    }

    public func resolveTarget(
        at cursorPoint: QuartzPoint,
        candidates: [WindowServerCandidate],
        currentProcessPID: Int32,
        frontmostFocusedWindow: WindowSnapshot?,
        snapshotHydrator: ((WindowServerCandidate) -> WindowSnapshot?)? = nil,
        log: LogContext
    ) -> WindowSnapshot? {
        if let snapshotHydrator {
            for candidate in candidates {
                guard isEligible(candidate, currentProcessPID: currentProcessPID),
                      candidate.bounds.contains(cursorPoint) else {
                    continue
                }
                if let hydrated = snapshotHydrator(candidate) {
                    log.with([
                        "windowID": "\(candidate.windowID)",
                        "bundleID": candidate.bundleID
                    ]).debug("Resolved window under cursor via WindowServer z-order")
                    return hydrated
                }
            }
        } else if let hit = resolveCandidate(
            at: cursorPoint,
            candidates: candidates,
            currentProcessPID: currentProcessPID,
            log: log
        ) {
            return WindowSnapshot(
                identity: WindowIdentity(
                    windowID: hit.windowID,
                    pid: hit.ownerPID,
                    bundleIdentifier: hit.bundleID,
                    appName: hit.appName
                ),
                title: hit.title,
                frame: hit.bounds,
                isMinimized: false,
                isResizable: true,
                isOnScreen: hit.isOnScreen,
                zOrderIndex: 0
            )
        }

        // Fall back to the frontmost focused window when the cursor sits over desktop or Stage strip.
        if let fallback = frontmostFocusedWindow {
            log.with([
                "windowID": "\(fallback.identity.windowID)",
                "bundleID": fallback.identity.bundleIdentifier
            ]).debug("No standard window under cursor; falling back to frontmost focused window")
            return fallback
        }

        log.debug("No window under cursor and no frontmost focused window available")
        return nil
    }

    public func isEligible(_ candidate: WindowServerCandidate, currentProcessPID: Int32) -> Bool {
        guard candidate.isOnScreen else { return false }
        guard candidate.layer == 0 else { return false }
        guard candidate.alpha > Self.minimumAlpha else { return false }
        guard candidate.ownerPID != currentProcessPID else { return false }
        guard candidate.bounds.width >= Self.minimumDimension,
              candidate.bounds.height >= Self.minimumDimension else {
            return false
        }
        return true
    }
}
