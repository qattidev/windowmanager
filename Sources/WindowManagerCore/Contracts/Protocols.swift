import CoreGraphics
import Foundation

public struct WindowIdentity: Codable, Equatable, Hashable, Sendable {
    public let windowID: UInt32
    public let pid: Int32
    public let bundleIdentifier: String
    public let appName: String

    public init(windowID: UInt32, pid: Int32, bundleIdentifier: String, appName: String) {
        self.windowID = windowID
        self.pid = pid
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
    }
}

public struct WindowSnapshot: Codable, Equatable, Sendable {
    public let identity: WindowIdentity
    public let title: String
    public let frame: QuartzRect
    public let isMinimized: Bool
    public let isResizable: Bool
    public let isOnScreen: Bool
    public let zOrderIndex: Int

    public init(
        identity: WindowIdentity,
        title: String,
        frame: QuartzRect,
        isMinimized: Bool,
        isResizable: Bool,
        isOnScreen: Bool,
        zOrderIndex: Int
    ) {
        self.identity = identity
        self.title = title
        self.frame = frame
        self.isMinimized = isMinimized
        self.isResizable = isResizable
        self.isOnScreen = isOnScreen
        self.zOrderIndex = zOrderIndex
    }
}

public enum SnapCalculationResult: Equatable, Sendable {
    case frame(QuartzRect)
    case restorePreviousFrame
}

public enum GestureIntent: Equatable, Sendable {
    case begin(cursorLocation: QuartzPoint, fraction: WidthFraction)
    case update(cursorLocation: QuartzPoint, fraction: WidthFraction, direction: SnapDirection?)
    case commit(cursorLocation: QuartzPoint, fraction: WidthFraction, direction: SnapDirection)
    case beginDrag(targetWindow: WindowSnapshot, cursorLocation: QuartzPoint, fraction: WidthFraction)
    case updateDrag(cursorLocation: QuartzPoint, fraction: WidthFraction)
    case commitDrag(cursorLocation: QuartzPoint, fraction: WidthFraction)
    case cancel
}

public enum HotkeyAction: Equatable, Sendable {
    case applyPreset(slot: Int)
    case savePreset(slot: Int)
}

public protocol ScreenAndStageProviding: Sendable {
    func connectedDisplays(log: LogContext) -> [DisplayDescriptor]
    func display(containing point: QuartzPoint, log: LogContext) -> DisplayDescriptor?
    func display(forWindowFrame frame: QuartzRect, log: LogContext) -> DisplayDescriptor?
    func usableStageFrame(for display: DisplayDescriptor, config: AppConfig, log: LogContext) -> QuartzRect
    func isStageManagerActive(log: LogContext) -> Bool
}

public protocol WindowControlling: Sendable {
    func isAccessibilityTrusted() -> Bool
    func promptForAccessibilityPermission()
    func resolveTargetWindow(at cursorPoint: QuartzPoint, log: LogContext) -> WindowSnapshot?
    func listReorderableWindows(onScreenOnly: Bool, log: LogContext) -> [WindowSnapshot]
    @discardableResult
    func applyFrame(_ targetFrame: QuartzRect, to window: WindowIdentity, log: LogContext) -> Bool
    func raiseAndFocus(_ window: WindowIdentity, activateAppIfOffStage: Bool, log: LogContext)
}

public protocol ApplicationLaunching: Sendable {
    func runningBundleIdentifiers() -> Set<String>
    func launchApplicationIfNeeded(bundleIdentifier: String, timeoutSeconds: Double, log: LogContext) async -> Bool
}

public protocol ConfigAndPresetStoring: Sendable {
    func loadConfig(log: LogContext) throws -> AppConfig
    func saveConfig(_ config: AppConfig, log: LogContext) throws
    func loadPresets(log: LogContext) throws -> [WindowPreset]
    func savePresets(_ presets: [WindowPreset], log: LogContext) throws
}

@MainActor
public protocol OverlayPresenting: AnyObject {
    func showPreview(frame: QuartzRect, primaryScreenHeight: Double)
    func hidePreview()
}

@MainActor
public protocol HUDPresenting: AnyObject {
    func showToast(title: String, subtitle: String?)
}

public protocol InputTriggerProviding: AnyObject {
    var onIntent: (@Sendable (GestureIntent) -> Void)? { get set }
    func start(log: LogContext) -> Bool
    func stop(log: LogContext)
}

public protocol DraggedWindowQuerying: Sendable {
    func windowCandidate(at cursorPoint: QuartzPoint, log: LogContext) -> WindowSnapshot?
    func currentFrame(for windowID: UInt32) -> QuartzRect?
}
