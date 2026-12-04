import Foundation
import WindowManagerCore

final class TestLockedBox<State>: @unchecked Sendable {
    private let lock = NSLock()
    private var state: State

    init(_ initialState: State) {
        self.state = initialState
    }

    func withLock<R>(_ body: (inout State) throws -> R) rethrows -> R {
        lock.lock()
        defer { lock.unlock() }
        return try body(&state)
    }
}

final class MockScreenAndStageProvider: ScreenAndStageProviding, @unchecked Sendable {
    struct State {
        var displays: [DisplayDescriptor]
        var stageManagerActive: Bool
        var usableStageFramesByUUID: [String: QuartzRect]
        var usableFrameHandler: ((DisplayDescriptor, AppConfig) -> QuartzRect)?
    }

    private let box: TestLockedBox<State>

    init(
        displays: [DisplayDescriptor] = [],
        stageManagerActive: Bool = false,
        usableStageFramesByUUID: [String: QuartzRect] = [:],
        usableFrameHandler: ((DisplayDescriptor, AppConfig) -> QuartzRect)? = nil
    ) {
        self.box = TestLockedBox(
            State(
                displays: displays,
                stageManagerActive: stageManagerActive,
                usableStageFramesByUUID: usableStageFramesByUUID,
                usableFrameHandler: usableFrameHandler
            )
        )
    }

    var displays: [DisplayDescriptor] {
        get { box.withLock { $0.displays } }
        set { box.withLock { $0.displays = newValue } }
    }

    var stageManagerActive: Bool {
        get { box.withLock { $0.stageManagerActive } }
        set { box.withLock { $0.stageManagerActive = newValue } }
    }

    var usableStageFramesByUUID: [String: QuartzRect] {
        get { box.withLock { $0.usableStageFramesByUUID } }
        set { box.withLock { $0.usableStageFramesByUUID = newValue } }
    }

    func connectedDisplays(log: LogContext) -> [DisplayDescriptor] {
        box.withLock { $0.displays }
    }

    func display(containing point: QuartzPoint, log: LogContext) -> DisplayDescriptor? {
        box.withLock { state in
            state.displays.first(where: { $0.fullFrame.contains(point) })
        }
    }

    func display(forWindowFrame frame: QuartzRect, log: LogContext) -> DisplayDescriptor? {
        box.withLock { state in
            if let containingCenter = state.displays.first(where: { $0.fullFrame.contains(frame.center) }) {
                return containingCenter
            }
            return state.displays
                .compactMap { display -> (DisplayDescriptor, Double)? in
                    guard let overlap = display.fullFrame.intersection(frame) else { return nil }
                    return (display, overlap.area)
                }
                .max(by: { $0.1 < $1.1 })?.0
        }
    }

    func usableStageFrame(for display: DisplayDescriptor, config: AppConfig, log: LogContext) -> QuartzRect {
        box.withLock { state in
            if let handler = state.usableFrameHandler {
                return handler(display, config)
            }
            if let override = state.usableStageFramesByUUID[display.uuid] {
                return override
            }
            return display.visibleFrame
        }
    }

    func isStageManagerActive(log: LogContext) -> Bool {
        box.withLock { $0.stageManagerActive }
    }
}

final class MockWindowController: WindowControlling, @unchecked Sendable {
    struct AppliedFrame: Equatable, Sendable {
        let window: WindowIdentity
        let frame: QuartzRect
    }

    struct RaisedWindow: Equatable, Sendable {
        let window: WindowIdentity
        let activateAppIfOffStage: Bool
    }

    struct State {
        var accessibilityTrusted: Bool
        var promptCallCount: Int = 0
        var resolvedTargetWindow: WindowSnapshot?
        var resolveHandler: ((QuartzPoint) -> WindowSnapshot?)?
        var windows: [WindowSnapshot]
        var applyFrameResult: Bool
        var appliedFrames: [AppliedFrame] = []
        var raisedWindows: [RaisedWindow] = []
        var resolvedPoints: [QuartzPoint] = []
    }

    private let box: TestLockedBox<State>

    init(
        accessibilityTrusted: Bool = true,
        resolvedTargetWindow: WindowSnapshot? = nil,
        windows: [WindowSnapshot] = [],
        applyFrameResult: Bool = true
    ) {
        self.box = TestLockedBox(
            State(
                accessibilityTrusted: accessibilityTrusted,
                resolvedTargetWindow: resolvedTargetWindow,
                resolveHandler: nil,
                windows: windows,
                applyFrameResult: applyFrameResult
            )
        )
    }

    var accessibilityTrusted: Bool {
        get { box.withLock { $0.accessibilityTrusted } }
        set { box.withLock { $0.accessibilityTrusted = newValue } }
    }

    var resolvedTargetWindow: WindowSnapshot? {
        get { box.withLock { $0.resolvedTargetWindow } }
        set { box.withLock { $0.resolvedTargetWindow = newValue } }
    }

    var windows: [WindowSnapshot] {
        get { box.withLock { $0.windows } }
        set { box.withLock { $0.windows = newValue } }
    }

    var appliedFrames: [AppliedFrame] {
        box.withLock { $0.appliedFrames }
    }

    var raisedWindows: [RaisedWindow] {
        box.withLock { $0.raisedWindows }
    }

    var promptCallCount: Int {
        box.withLock { $0.promptCallCount }
    }

    var resolvedPoints: [QuartzPoint] {
        box.withLock { $0.resolvedPoints }
    }

    func setResolveHandler(_ handler: ((QuartzPoint) -> WindowSnapshot?)?) {
        box.withLock { $0.resolveHandler = handler }
    }

    func isAccessibilityTrusted() -> Bool {
        box.withLock { $0.accessibilityTrusted }
    }

    func promptForAccessibilityPermission() {
        box.withLock { $0.promptCallCount += 1 }
    }

    func resolveTargetWindow(at cursorPoint: QuartzPoint, log: LogContext) -> WindowSnapshot? {
        box.withLock { state in
            state.resolvedPoints.append(cursorPoint)
            if let handler = state.resolveHandler {
                return handler(cursorPoint)
            }
            return state.resolvedTargetWindow
        }
    }

    func listReorderableWindows(onScreenOnly: Bool, log: LogContext) -> [WindowSnapshot] {
        box.withLock { state in
            if onScreenOnly {
                return state.windows.filter { $0.isOnScreen && !$0.isMinimized }
            }
            return state.windows
        }
    }

    @discardableResult
    func applyFrame(_ targetFrame: QuartzRect, to window: WindowIdentity, log: LogContext) -> Bool {
        box.withLock { state in
            state.appliedFrames.append(AppliedFrame(window: window, frame: targetFrame))
            if let index = state.windows.firstIndex(where: { $0.identity == window }) {
                let existing = state.windows[index]
                state.windows[index] = WindowSnapshot(
                    identity: existing.identity,
                    title: existing.title,
                    frame: targetFrame,
                    isMinimized: false,
                    isResizable: existing.isResizable,
                    isOnScreen: true,
                    zOrderIndex: existing.zOrderIndex
                )
            }
            return state.applyFrameResult
        }
    }

    func raiseAndFocus(_ window: WindowIdentity, activateAppIfOffStage: Bool, log: LogContext) {
        box.withLock { state in
            state.raisedWindows.append(
                RaisedWindow(window: window, activateAppIfOffStage: activateAppIfOffStage)
            )
        }
    }
}

final class MockApplicationLauncher: ApplicationLaunching, @unchecked Sendable {
    struct State {
        var runningBundles: Set<String>
        var launchResults: [String: Bool]
        var launchedBundles: [String] = []
        var onLaunch: (@Sendable (String) -> Void)?
    }

    private let box: TestLockedBox<State>

    init(
        runningBundles: Set<String> = [],
        launchResults: [String: Bool] = [:],
        onLaunch: (@Sendable (String) -> Void)? = nil
    ) {
        self.box = TestLockedBox(
            State(
                runningBundles: runningBundles,
                launchResults: launchResults,
                onLaunch: onLaunch
            )
        )
    }

    var launchedBundles: [String] {
        box.withLock { $0.launchedBundles }
    }

    func runningBundleIdentifiers() -> Set<String> {
        box.withLock { $0.runningBundles }
    }

    func launchApplicationIfNeeded(bundleIdentifier: String, timeoutSeconds: Double, log: LogContext) async -> Bool {
        let result: (Bool, (@Sendable (String) -> Void)?) = box.withLock { state in
            if state.runningBundles.contains(bundleIdentifier) {
                return (true, nil)
            }
            state.launchedBundles.append(bundleIdentifier)
            let succeeded = state.launchResults[bundleIdentifier] ?? true
            if succeeded {
                state.runningBundles.insert(bundleIdentifier)
            }
            return (succeeded, succeeded ? state.onLaunch : nil)
        }
        result.1?(bundleIdentifier)
        return result.0
    }
}

final class MockConfigAndPresetStore: ConfigAndPresetStoring, @unchecked Sendable {
    struct State {
        var config: AppConfig
        var presets: [WindowPreset]
        var savedConfigs: [AppConfig] = []
        var savedPresetsHistory: [[WindowPreset]] = []
    }

    private let box: TestLockedBox<State>

    init(config: AppConfig = .default, presets: [WindowPreset] = []) {
        self.box = TestLockedBox(State(config: config, presets: presets))
    }

    var config: AppConfig {
        get { box.withLock { $0.config } }
        set { box.withLock { $0.config = newValue } }
    }

    var presets: [WindowPreset] {
        get { box.withLock { $0.presets } }
        set { box.withLock { $0.presets = newValue } }
    }

    var savedConfigs: [AppConfig] {
        box.withLock { $0.savedConfigs }
    }

    var savedPresetsHistory: [[WindowPreset]] {
        box.withLock { $0.savedPresetsHistory }
    }

    func loadConfig(log: LogContext) throws -> AppConfig {
        box.withLock { $0.config }
    }

    func saveConfig(_ config: AppConfig, log: LogContext) throws {
        box.withLock { state in
            state.config = config
            state.savedConfigs.append(config)
        }
    }

    func loadPresets(log: LogContext) throws -> [WindowPreset] {
        box.withLock { $0.presets }
    }

    func savePresets(_ presets: [WindowPreset], log: LogContext) throws {
        box.withLock { state in
            state.presets = presets
            state.savedPresetsHistory.append(presets)
        }
    }
}

@MainActor
final class MockOverlayPresenter: OverlayPresenting {
    struct PreviewCall: Equatable {
        let frame: QuartzRect
        let primaryScreenHeight: Double
    }

    private(set) var shownPreviews: [PreviewCall] = []
    private(set) var hideCallCount: Int = 0
    private(set) var isVisible: Bool = false

    func showPreview(frame: QuartzRect, primaryScreenHeight: Double) {
        shownPreviews.append(PreviewCall(frame: frame, primaryScreenHeight: primaryScreenHeight))
        isVisible = true
    }

    func hidePreview() {
        hideCallCount += 1
        isVisible = false
    }
}

@MainActor
final class MockHUDPresenter: HUDPresenting {
    struct ToastCall: Equatable {
        let title: String
        let subtitle: String?
    }

    private(set) var toasts: [ToastCall] = []

    func showToast(title: String, subtitle: String?) {
        toasts.append(ToastCall(title: title, subtitle: subtitle))
    }
}
