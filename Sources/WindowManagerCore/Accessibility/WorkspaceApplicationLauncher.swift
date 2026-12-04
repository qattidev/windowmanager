import AppKit
import ApplicationServices
import Foundation

public final class WorkspaceApplicationLauncher: ApplicationLaunching, @unchecked Sendable {
    public init() {}

    public func runningBundleIdentifiers() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    public func launchApplicationIfNeeded(
        bundleIdentifier: String,
        timeoutSeconds: Double,
        log: LogContext
    ) async -> Bool {
        let scopedLog = log.with([
            "operation": "launchApplication",
            "bundleID": bundleIdentifier
        ])

        if runningBundleIdentifiers().contains(bundleIdentifier) {
            scopedLog.debug("Application already running")
            return true
        }

        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            scopedLog.warning("No installed application found for bundleIdentifier")
            return false
        }

        let launchSignal = LaunchNotificationMonitor(bundleIdentifier: bundleIdentifier)
        defer { launchSignal.stop() }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false

        let launchedPID: Int32
        do {
            let runningApp = try await NSWorkspace.shared.openApplication(
                at: appURL,
                configuration: configuration
            )
            launchedPID = runningApp.processIdentifier
        } catch {
            scopedLog.error("Failed to launch application: \(error.localizedDescription)")
            return false
        }

        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(max(0.1, timeoutSeconds)))

        while clock.now < deadline {
            if Self.hasReadyWindow(pid: launchedPID) {
                scopedLog.info("Application launched and exposed an inspectable window")
                return true
            }
            if launchSignal.didObserveLaunch && Self.isFinishedLaunching(pid: launchedPID) && Self.hasAnyAXWindow(pid: launchedPID) {
                scopedLog.info("Application launch notification received and window ready")
                return true
            }
            do {
                try await clock.sleep(for: .milliseconds(100))
            } catch {
                return Self.isFinishedLaunching(pid: launchedPID)
            }
        }

        let finished = Self.isFinishedLaunching(pid: launchedPID) || runningBundleIdentifiers().contains(bundleIdentifier)
        if finished {
            scopedLog.warning("Application launched before timeout but no standard window appeared yet")
        } else {
            scopedLog.warning("Timed out waiting for application launch readiness")
        }
        return finished
    }

    private static func isFinishedLaunching(pid: Int32) -> Bool {
        NSRunningApplication(processIdentifier: pid)?.isFinishedLaunching ?? false
    }

    private static func hasReadyWindow(pid: Int32) -> Bool {
        isFinishedLaunching(pid: pid) && hasAnyAXWindow(pid: pid)
    }

    private static func hasAnyAXWindow(pid: Int32) -> Bool {
        guard AXIsProcessTrusted() else {
            return isFinishedLaunching(pid: pid)
        }
        let appElement = AXUIElementCreateApplication(pid)
        var rawValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &rawValue)
        guard status == .success, let windows = rawValue as? [AXUIElement] else {
            return false
        }
        return !windows.isEmpty
    }
}

private final class LaunchNotificationMonitor: @unchecked Sendable {
    private let lock = NSLock()
    private var observed = false
    private var token: NSObjectProtocol?

    init(bundleIdentifier: String) {
        self.token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.bundleIdentifier == bundleIdentifier {
                self?.markObserved()
            }
        }
    }

    deinit {
        stop()
    }

    var didObserveLaunch: Bool {
        lock.lock()
        defer { lock.unlock() }
        return observed
    }

    func stop() {
        lock.lock()
        let currentToken = token
        token = nil
        lock.unlock()
        if let currentToken {
            NSWorkspace.shared.notificationCenter.removeObserver(currentToken)
        }
    }

    private func markObserved() {
        lock.lock()
        observed = true
        lock.unlock()
    }
}
