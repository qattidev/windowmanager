# WindowManager v0 — Architecture & Swarm Execution Plan

## 1. Product Vision & Scope

**WindowManager** (`com.johannessarpola.windowmanager`) is a native macOS menu bar utility built in **Swift 6** that brings fluid, trackpad-driven window snapping (inspired by [Swish](https://highlyopinionated.co/swish/)) and deterministic multi-window workspace presets to **macOS Stage Manager**, using low-level `AXUIElement` reliability techniques proven in [Amethyst](https://github.com/ianyh/Amethyst).

### Core Capabilities (v0)
1. **Modifier-Encoded Trackpad Swipe Snapping**:
   - Holding a modifier chord selects the target window size fraction (`Opt + Shift` = **2/3**, `Ctrl + Opt` = **1/2**, `Ctrl + Shift` = **1/3**, `Ctrl + Opt + Shift` = **1/4**; user-configurable).
   - Performing a two-finger swipe on the trackpad targets the **window under the mouse cursor** (Swish *Superfinger* behavior), falling back to the frontmost focused window only when the cursor sits over empty desktop or the Stage Manager strip.
   - While swiping, active `.scrollWheel` trackpad events are swallowed so underlying web pages/editors do not scroll, and a translucent floating preview overlay (`NSPanel`) shows the exact destination frame.
   - Releasing fingers snaps the target window into place while respecting the **Stage Manager sidebar strip**, **Dock**, and **Menu Bar**.
2. **Stage-Aware Window Layout Presets (`Opt + Shift + 1..9`)**:
   - **Save / Update (`Opt + Shift + Cmd + 1..9` or Menu Bar click)**: Snapshots all visible standard windows across the active Stage and connected displays—recording `bundleIdentifier`, `windowTitleHint`, per-app window index, front-to-back `zOrderIndex`, `displayUUID`, raw `QuartzRect`, and Stage-normalized coordinates (`NormalizedRect`).
   - **Restore (`Opt + Shift + 1..9` or Menu Bar click)**: Matches open windows deterministically, optionally launches missing apps (`launchMissingApps`), unminimizes hidden/minimized target windows, restores Stage-aware positions/sizes, and restores focus order without breaking existing Stage Manager groupings.
3. **Decoupled Input Architecture (Mouse-Ready)**:
   - Trackpad gesture detection communicates exclusively through the `InputTriggerProviding` protocol (`GestureIntent` stream). Mouse-only triggers (e.g., modifier + mouse flick or scroll wheel) will plug into the exact same `GestureCoordinator` in v0.1+ with zero changes to layout math, presets, or Accessibility code.

### Explicit Non-Goals (v0)
- **No automatic tiling engine**: Unlike Amethyst, windows are never automatically re-tiled when opening/closing apps. Amethyst serves strictly as an engineering reference for `AXUIElement` geometry manipulation (`Size -> Position -> Size`, `AXEnhancedUserInterface` handling, and `_AXUIElementGetWindow` bridging).
- **No private `MultitouchSupport.framework`**: Two-finger swipes are captured via public `CoreGraphics` session event taps (`CGEventTap` continuous `.scrollWheel` phase streams), avoiding undocumented private HID frameworks.
- **No App Store Sandboxing**: App Sandbox must remain disabled (`Disable App Sandbox`) because `AXUIElement` cross-process window control and session `CGEventTap` require non-sandboxed execution with user-granted **Accessibility** (and **Input Monitoring**) permissions.

---

## 2. Mandatory Swarm Engineering Conventions

Every agent working on this repository **must** follow these rules without exception:

1. **Zero External Dependencies**:
   - `Package.swift` must have **zero** external package dependencies. Use only Apple system frameworks (`Foundation`, `AppKit`, `SwiftUI`, `ApplicationServices`, `CoreGraphics`, `Carbon.HIToolbox`, `os`).
   - Do **not** add `Quick`, `Nimble`, `testify`-style matchers, or third-party hotkey/AX libraries.
2. **Testing Rules**:
   - Use Swift's built-in `Testing` (or `XCTest`) framework exclusively.
   - Write **table-driven tests** (`struct TestCase` arrays iterated in `@Test` functions or `@Test(arguments:)`).
   - **Never** call `Thread.sleep` or `Task.sleep` in tests. Use deterministic clocks, async streams, or expectation continuations.
   - Mock cross-component dependencies (`WindowControlling`, `ScreenAndStageProviding`, `ApplicationLaunching`, `ConfigAndPresetStoring`, `OverlayPresenting`, `HUDPresenting`) via protocols defined in `Sources/WindowManagerCore/Contracts/Protocols.swift`.
3. **Contextual Logging**:
   - Pass `LogContext` explicitly down call chains (`GestureCoordinator` / `PresetManager` → resolvers/matchers → `AXWindowController`), enriching metadata (`operation`, `slot`, `windowID`, `bundleID`, `displayUUID`) at each boundary.
4. **Pragmatic Fallbacks**:
   - Add fallback logic **only** where omitting it breaks a concrete user workflow:
     - Cursor over empty desktop/Stage strip → fall back to frontmost focused window.
     - External display unplugged during preset restore → fall back to primary display using `normalizedStageFrame`.
     - Live `WindowManager` strip window not exposed in `CGWindowList` while `GloballyEnabled == 1 && AutoHide == 0` → fall back to configured `stageStripWidth` (`190pt`).
   - Do **not** invent speculative silent fallbacks that mask bugs.
5. **Code Comment Style**:
   - **Never** put useless numbering on comments (`// 1. Check permissions`, `// 2. Apply size`). Write concise, descriptive comments only where intent isn't obvious (`// Disable enhanced UI temporarily so Electron apps do not fight frame updates`).
6. **Git & Workspace Discipline**:
   - **Never** run `git push` or rewrite git history unless explicitly requested by the user.
   - **Never** co-sign commits as an AI agent; use standard local git config.
   - Prefer standard filesystem inspection (`ls`, `cat`, `find`) and `read_file` tools over git-based file discovery.
   - Stay strictly inside your assigned **Workstream Exclusive File Ownership** boundary so parallel workers merge cleanly without conflicts.

---

## 3. Swarm Execution Topology & Wave Schedule

To prevent merge conflicts and type drift across parallel agents, work is divided into **4 sequential waves**, with **Wave 1 fanning out across 5 parallel workers** with strictly disjoint file ownership.

```mermaid
flowchart TD
    W0["Wave 0: WS-0 Foundation & Frozen Contracts (Single Worker)"]

    subgraph Wave1["Wave 1: Parallel Core & UI Subsystems (5 Workers, Disjoint Files)"]
        WS1["WS-1: layout-stage (Stage Metrics + Frame Math)"]
        WS2["WS-2: input-gesture (GestureClassifier + EventTap + Hotkeys)"]
        WS3["WS-3: ax-window (AXWindowController + TargetResolver)"]
        WS4["WS-4: presets-store (JSONStore + PresetManager)"]
        WS5["WS-5: ui-hud (Preview Overlay + HUD Toast + MenuBar SwiftUI)"]
    end

    W2["Wave 2: WS-6 Coordinator & App Wiring (Single Worker)"]
    W3["Wave 3: WS-7 Bundle Build, Test Audit & Verification"]

    W0 --> WS1
    W0 --> WS2
    W0 --> WS3
    W0 --> WS4
    W0 --> WS5

    WS1 --> W2
    WS2 --> W2
    WS3 --> W2
    WS4 --> W2
    WS5 --> W2

    W2 --> W3
```

### Swarm Roster & Workspace Strategy

| Workstream | Suggested Worker Name | Wave | Swarm Workspace Mode | Scope Summary |
| :--- | :--- | :---: | :---: | :--- |
| **WS-0** | `foundation` | 0 | `share` | `Package.swift`, `Makefile`, `Info.plist`, geometry types, models, `LogContext`, frozen protocols, shared test mocks |
| **WS-1** | `layout-stage` | 1 | `share` | Stage Manager strip detection, AppKit↔Quartz screen metrics, `StageFrameCalculator`, `FrameHistoryStore` + unit tests |
| **WS-2** | `input-gesture` | 1 | `share` | Pure `GestureClassifier`, `TrackpadEventTapService` (`CGEventTap`), `GlobalHotkeyService` (`Carbon`), mouse stub + unit tests |
| **WS-3** | `ax-window` | 1 | `share` | `_AXUIElementGetWindow` bridge, `WindowTargetResolver`, `AXWindowController` (`Size->Pos->Size`), `WorkspaceApplicationLauncher` + unit tests |
| **WS-4** | `presets-store` | 1 | `share` | Atomic `JSONConfigAndPresetStore`, `WindowCandidateMatcher`, `PresetManager` (capture/update/restore) + unit tests |
| **WS-5** | `ui-hud` | 1 | `share` | Non-activating `SnapPreviewOverlayController`, `HUDToastController`, `MenuBarViewModel`, SwiftUI popover & settings views |
| **WS-6** | `app-wiring` | 2 | `share` | `GestureCoordinator`, `AppDelegate`, `@main` entry point wiring all services together + coordinator integration tests |
| **WS-7** | `verifier` | 3 | `inherit` | Full `swift test`, `make app` bundle check, code-style/rule audit, concurrency check |

---

## 4. Frozen Shared Contracts (Wave 0 Specification)

> [!IMPORTANT]
> **Contract Immutability Rule for Wave 1 Workers**
> Once **WS-0 (`foundation`)** merges into the coordinator workspace, no Wave 1 worker may modify files under `Sources/WindowManagerCore/Contracts/`, `Geometry/`, `Config/`, `Logging/`, or `Package.swift` without coordinating on the board first. Wave 1 workers implement and consume these exact interfaces.

### 4.1 Complete Repository Layout

```text
windowmanager/
├── .gitignore
├── Makefile
├── Package.swift
├── Resources/
│   └── Info.plist
├── docs/
│   └── v.0/
│       └── plan.md
├── Sources/
│   ├── WindowManagerCore/
│   │   ├── Logging/
│   │   │   └── LogContext.swift                  [WS-0]
│   │   ├── Geometry/
│   │   │   └── QuartzGeometry.swift              [WS-0]
│   │   ├── Config/
│   │   │   └── AppConfig.swift                   [WS-0]
│   │   ├── Presets/
│   │   │   ├── PresetModels.swift                [WS-0]
│   │   │   ├── WindowCandidateMatcher.swift      [WS-4]
│   │   │   └── PresetManager.swift               [WS-4]
│   │   ├── Contracts/
│   │   │   └── Protocols.swift                   [WS-0]
│   │   ├── Stage/
│   │   │   └── StageMetricsProvider.swift        [WS-1]
│   │   ├── Layout/
│   │   │   ├── StageFrameCalculator.swift        [WS-1]
│   │   │   └── FrameHistoryStore.swift           [WS-1]
│   │   ├── Input/
│   │   │   ├── GestureClassifier.swift           [WS-2]
│   │   │   └── MouseTriggerStub.swift            [WS-2]
│   │   ├── Accessibility/
│   │   │   ├── AXPrivateBridge.swift             [WS-3]
│   │   │   ├── WindowTargetResolver.swift        [WS-3]
│   │   │   ├── AXWindowController.swift          [WS-3]
│   │   │   └── WorkspaceApplicationLauncher.swift[WS-3]
│   │   ├── Storage/
│   │   │   └── JSONConfigAndPresetStore.swift    [WS-4]
│   │   └── Coordinators/
│   │       └── GestureCoordinator.swift          [WS-6]
│   └── WindowManagerApp/
│       ├── WindowManagerAppMain.swift            [WS-0 stub -> WS-6 live]
│       ├── AppDelegate.swift                     [WS-6]
│       ├── Input/
│       │   ├── TrackpadEventTapService.swift     [WS-2]
│       │   └── GlobalHotkeyService.swift         [WS-2]
│       └── UI/
│           ├── SnapPreviewOverlayController.swift[WS-5]
│           ├── HUDToastController.swift          [WS-5]
│           ├── MenuBarViewModel.swift            [WS-5]
│           ├── MenuBarPopoverView.swift          [WS-5]
│           └── SettingsView.swift                [WS-5]
└── Tests/
    └── WindowManagerCoreTests/
        ├── TestDoubles/
        │   └── CoreMocks.swift                   [WS-0]
        ├── Geometry/
        │   └── QuartzGeometryTests.swift         [WS-0]
        ├── Stage/
        │   └── StageMetricsProviderTests.swift   [WS-1]
        ├── Layout/
        │   └── StageFrameCalculatorTests.swift   [WS-1]
        ├── Input/
        │   └── GestureClassifierTests.swift      [WS-2]
        ├── Accessibility/
        │   └── WindowTargetResolverTests.swift   [WS-3]
        ├── Storage/
        │   └── JSONConfigAndPresetStoreTests.swift[WS-4]
        ├── Presets/
        │   └── PresetManagerTests.swift          [WS-4]
        └── Coordinators/
            └── GestureCoordinatorTests.swift     [WS-6]
```

### 4.2 `LogContext` Contract (`Sources/WindowManagerCore/Logging/LogContext.swift`)

```swift
import Foundation
import os

public struct LogContext: Sendable {
    private let logger: Logger
    public let metadata: [String: String]

    public init(
        subsystem: String = "com.johannessarpola.windowmanager",
        category: String,
        metadata: [String: String] = [:]
    ) {
        self.logger = Logger(subsystem: subsystem, category: category)
        self.metadata = metadata
    }

    private init(logger: Logger, metadata: [String: String]) {
        self.logger = logger
        self.metadata = metadata
    }

    public func with(_ extra: [String: String]) -> LogContext {
        var merged = metadata
        for (key, value) in extra {
            merged[key] = value
        }
        return LogContext(logger: logger, metadata: merged)
    }

    public func debug(_ message: String) {
        let prefix = formattedMetadata()
        logger.debug("\(prefix, privacy: .public)\(message, privacy: .public)")
    }

    public func info(_ message: String) {
        let prefix = formattedMetadata()
        logger.info("\(prefix, privacy: .public)\(message, privacy: .public)")
    }

    public func warning(_ message: String) {
        let prefix = formattedMetadata()
        logger.warning("\(prefix, privacy: .public)\(message, privacy: .public)")
    }

    public func error(_ message: String) {
        let prefix = formattedMetadata()
        logger.error("\(prefix, privacy: .public)\(message, privacy: .public)")
    }

    private func formattedMetadata() -> String {
        guard !metadata.isEmpty else { return "" }
        let pairs = metadata
            .sorted(by: { $0.key < $1.key })
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: " ")
        return "[\(pairs)] "
    }
}
```

### 4.3 Geometry & Domain Primitives (`Sources/WindowManagerCore/Geometry/QuartzGeometry.swift`)

All internal geometry uses **Quartz global coordinates** (origin `(0, 0)` at the **top-left** of the primary screen, matching `CGEvent`, `CGWindowListCopyWindowInfo`, and `AXUIElement`). AppKit `NSRect` values (origin at bottom-left of primary screen) are converted immediately at the `StageMetricsProvider` / UI boundary:
`quartzY = primaryDisplayHeight - appKitRect.maxY`
`appKitY = primaryDisplayHeight - quartzRect.maxY`

```swift
import CoreGraphics
import Foundation

public struct QuartzPoint: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public init(_ cgPoint: CGPoint) {
        self.x = cgPoint.x
        self.y = cgPoint.y
    }

    public var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

public struct QuartzSize: Codable, Equatable, Hashable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public init(_ cgSize: CGSize) {
        self.width = cgSize.width
        self.height = cgSize.height
    }

    public var cgSize: CGSize { CGSize(width: width, height: height) }
}

public struct QuartzRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(_ cgRect: CGRect) {
        self.x = cgRect.origin.x
        self.y = cgRect.origin.y
        self.width = cgRect.size.width
        self.height = cgRect.size.height
    }

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var origin: QuartzPoint { QuartzPoint(x: x, y: y) }
    public var size: QuartzSize { QuartzSize(width: width, height: height) }
    public var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }

    public func contains(_ point: QuartzPoint) -> Bool {
        point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }

    public func insetBy(dx: Double, dy: Double) -> QuartzRect {
        QuartzRect(
            x: x + dx,
            y: y + dy,
            width: max(0, width - 2 * dx),
            height: max(0, height - 2 * dy)
        )
    }

    public func approximatelyEquals(_ other: QuartzRect, tolerance: Double = 2.0) -> Bool {
        abs(x - other.x) <= tolerance &&
        abs(y - other.y) <= tolerance &&
        abs(width - other.width) <= tolerance &&
        abs(height - other.height) <= tolerance
    }
}

/// Coordinates normalized to [0.0 ... 1.0] relative to a display's usable Stage bounds.
public struct NormalizedRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public static func from(frame: QuartzRect, within bounds: QuartzRect) -> NormalizedRect {
        guard bounds.width > 0, bounds.height > 0 else {
            return NormalizedRect(x: 0, y: 0, width: 1, height: 1)
        }
        return NormalizedRect(
            x: (frame.x - bounds.x) / bounds.width,
            y: (frame.y - bounds.y) / bounds.height,
            width: frame.width / bounds.width,
            height: frame.height / bounds.height
        )
    }

    public func resolve(within bounds: QuartzRect) -> QuartzRect {
        QuartzRect(
            x: (bounds.x + x * bounds.width).rounded(),
            y: (bounds.y + y * bounds.height).rounded(),
            width: (width * bounds.width).rounded(),
            height: (height * bounds.height).rounded()
        )
    }
}

public enum DockEdge: String, Codable, Equatable, Sendable {
    case left
    case bottom
    case right
    case hiddenOrNone
}

public struct DisplayDescriptor: Codable, Equatable, Sendable {
    public let uuid: String
    public let isPrimary: Bool
    public let fullFrame: QuartzRect
    public let visibleFrame: QuartzRect
    public let dockEdge: DockEdge

    public init(
        uuid: String,
        isPrimary: Bool,
        fullFrame: QuartzRect,
        visibleFrame: QuartzRect,
        dockEdge: DockEdge
    ) {
        self.uuid = uuid
        self.isPrimary = isPrimary
        self.fullFrame = fullFrame
        self.visibleFrame = visibleFrame
        self.dockEdge = dockEdge
    }
}

public enum WidthFraction: String, Codable, CaseIterable, Sendable {
    case twoThirds
    case half
    case oneThird
    case oneFourth
}

public enum SnapDirection: String, Codable, CaseIterable, Sendable {
    case left
    case right
    case up
    case down
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
}

public struct ModifierChord: Codable, Equatable, Hashable, Sendable {
    public var control: Bool
    public var option: Bool
    public var shift: Bool
    public var command: Bool

    public init(
        control: Bool = false,
        option: Bool = false,
        shift: Bool = false,
        command: Bool = false
    ) {
        self.control = control
        self.option = option
        self.shift = shift
        self.command = command
    }

    public static let optionShift = ModifierChord(option: true, shift: true)
    public static let controlOption = ModifierChord(control: true, option: true)
    public static let controlShift = ModifierChord(control: true, shift: true)
    public static let controlOptionShift = ModifierChord(control: true, option: true, shift: true)
}
```

### 4.4 Cross-Module Protocols (`Sources/WindowManagerCore/Contracts/Protocols.swift`)

```swift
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
```

---

## 5. Detailed Workstream Specifications

### WS-0: `foundation` (Wave 0 — Blocking Prerequisite)

**Exclusive File Ownership**:
- `Package.swift`
- `Makefile`
- `Resources/Info.plist`
- `Sources/WindowManagerCore/Logging/LogContext.swift`
- `Sources/WindowManagerCore/Geometry/QuartzGeometry.swift`
- `Sources/WindowManagerCore/Config/AppConfig.swift`
- `Sources/WindowManagerCore/Presets/PresetModels.swift`
- `Sources/WindowManagerCore/Contracts/Protocols.swift`
- `Sources/WindowManagerApp/WindowManagerAppMain.swift` (minimal compiling `@main` placeholder replaced in WS-6)
- `Tests/WindowManagerCoreTests/TestDoubles/CoreMocks.swift`
- `Tests/WindowManagerCoreTests/Geometry/QuartzGeometryTests.swift`

**Implementation Details**:
- `Package.swift` uses `swift-tools-version: 6.0`, `platforms: [.macOS(.v14)]`, defining library `WindowManagerCore`, executable `WindowManagerApp`, and test target `WindowManagerCoreTests`.
- `AppConfig` stores:
  - `modifierBindings: [ModifierChord: WidthFraction]` defaulting to:
    - `.optionShift` (`⌥⇧`) → `.twoThirds`
    - `.controlOption` (`⌃⌥`) → `.half`
    - `.controlShift` (`⌃⇧`) → `.oneThird`
    - `.controlOptionShift` (`⌃⌥⇧`) → `.oneFourth`
  - `swipeThresholdPoints: Double = 28.0`
  - `enableDiagonalCornerQuarters: Bool = true`
  - `respectStageManagerStrip: Bool = true`
  - `stageManagerStripWidthOverride: Double? = nil` (defaults to `190.0` when `nil` and live strip window width isn't found)
  - `windowGapPoints: Double = 0.0`
  - `launchMissingAppsOnPresetRestore: Bool = true`
- `PresetModels.swift` defines `WindowPreset` (`slot: Int`, `name: String`, `updatedAt: Date`, `launchMissingApps: Bool?`, `entries: [PresetWindowEntry]`) and `PresetWindowEntry` (`bundleIdentifier`, `appName`, `windowTitleHint: String?`, `windowIndexWithinApp: Int`, `displayUUID: String`, `rawFrame: QuartzRect`, `normalizedStageFrame: NormalizedRect`, `zOrderIndex: Int`).
- `Makefile` targets:
  - `make build` → `swift build`
  - `make test` → `swift test`
  - `make app` → builds release/debug binary, creates `build/WindowManager.app/Contents/MacOS/WindowManagerApp` + `Contents/Info.plist`, runs `codesign --force --deep --sign - build/WindowManager.app`
  - `make run` → `open build/WindowManager.app`
  - `make reset-tcc` → `tccutil reset Accessibility com.johannessarpola.windowmanager`
- `Resources/Info.plist` sets `LSUIElement = true`, `CFBundleIdentifier = com.johannessarpola.windowmanager`, `CFBundleName = WindowManager`, and `NSAccessibilityUsageDescription`.
- `CoreMocks.swift` provides reusable thread-safe mock implementations (`MockScreenAndStageProvider`, `MockWindowController`, `MockApplicationLauncher`, `MockConfigAndPresetStore`, `MockOverlayPresenter`, `MockHUDPresenter`) so Wave 1 workers write unit tests without duplicating test doubles.

**Acceptance Gate**: `swift build && swift test` exits `0` with zero warnings.

---

### WS-1: `layout-stage` (Wave 1 — Parallel)

**Dependencies**: WS-0
**Exclusive File Ownership**:
- `Sources/WindowManagerCore/Stage/StageMetricsProvider.swift`
- `Sources/WindowManagerCore/Layout/StageFrameCalculator.swift`
- `Sources/WindowManagerCore/Layout/FrameHistoryStore.swift`
- `Tests/WindowManagerCoreTests/Stage/StageMetricsProviderTests.swift`
- `Tests/WindowManagerCoreTests/Layout/StageFrameCalculatorTests.swift`

**Implementation Details**:
1. **Stage Manager Detection & Usable Frame (`StageMetricsProvider`)**:
   - Abstracts `SystemDefaultsReading` (`com.apple.WindowManager` keys `GloballyEnabled` and `AutoHide`) and `WindowServerQuerying` (`CGWindowListCopyWindowInfo`) behind injectable closures/protocols inside `StageMetricsProvider.swift` so Stage Manager states are 100% unit-testable.
   - Converts `NSScreen.screens` `frame` and `visibleFrame` from AppKit bottom-left coordinates into `QuartzRect` using `NSScreen.screens.first!.frame.height`.
   - Infers `DockEdge` by comparing `fullFrame` vs `visibleFrame` insets (`left` if `visibleFrame.minX > fullFrame.minX`, `right` if `visibleFrame.maxX < fullFrame.maxX`, `bottom` if `visibleFrame.maxY < fullFrame.maxY`).
   - Obtains `displayUUID` via `CGDisplayCreateUUIDFromDisplayID` (`CFUUIDCreateString`).
   - When `config.respectStageManagerStrip == true`, `GloballyEnabled == true`, and `AutoHide == false`:
     - Checks `CGWindowListCopyWindowInfo` for any visible window owned by `"WindowManager"` or `"Dock"` occupying the strip edge (`width > 40 && width < 320`) on that display.
     - Otherwise reserves `config.stageManagerStripWidthOverride ?? 190.0` points on the **left** edge of `visibleFrame` (or **right** edge when `dockEdge == .left`, because macOS flips the Stage Manager strip opposite the Dock).
2. **Modifier + Swipe Fraction Matrix (`StageFrameCalculator`)**:

   | `WidthFraction` | `.left` | `.right` | `.up` | `.down` | Diagonals (`.topLeft`, `.topRight`, `.bottomLeft`, `.bottomRight`) |
   | :--- | :--- | :--- | :--- | :--- | :--- |
   | **`.twoThirds`** (`⌥⇧`) | Left `2/3` width, full height | Right `2/3` width, full height | Full Stage (`100%` width & height) | Centered `2/3` width, full height | Corner `2/3` width × `1/2` height |
   | **`.half`** (`⌃⌥`) | Left `1/2` width, full height | Right `1/2` width, full height | Top `1/2` height, full width | Bottom `1/2` height, full width | Corner Quarter (`1/2` width × `1/2` height) |
   | **`.oneThird`** (`⌃⇧`) | Left `1/3` width, full height | Right `1/3` width, full height | **Center `1/3`** width, full height | `.restorePreviousFrame` | Corner `1/3` width × `1/2` height |
   | **`.oneFourth`** (`⌃⌥⇧`) | Column 1 (`0..1/4`), or Column 2 (`1/4..2/4`) if already at Column 1 | Column 4 (`3/4..1`), or Column 3 (`2/4..3/4`) if already at Column 4 | Full Stage (`100%`) | Centered `1/2` width, full height | Corner Quarter (`1/2` width × `1/2` height) |

   - Respects `windowGapPoints`: outer inset around `usableBounds` and inner `gap` between adjacent fractional columns so side-by-side windows (`Left 2/3` + `Right 1/3`, or three `1/3` columns) tile cleanly to exact rounded pixel coordinates without overlap.
3. **`FrameHistoryStore`**:
   - Thread-safe dictionary keyed by `WindowIdentity.windowID` storing the window's original `QuartzRect` prior to its first snap session, enabling `.restorePreviousFrame` (`⌃⇧` + Down swipe).

**Acceptance Gate**: `swift test --filter StageMetricsProviderTests` and `swift test --filter StageFrameCalculatorTests` pass table-driven test matrices covering multi-monitor negative offsets, Stage Manager ON/OFF, Dock left/bottom/right, and every `(WidthFraction, SnapDirection)` combination.

---

### WS-2: `input-gesture` (Wave 1 — Parallel)

**Dependencies**: WS-0
**Exclusive File Ownership**:
- `Sources/WindowManagerCore/Input/GestureClassifier.swift`
- `Sources/WindowManagerCore/Input/MouseTriggerStub.swift`
- `Sources/WindowManagerApp/Input/TrackpadEventTapService.swift`
- `Sources/WindowManagerApp/Input/GlobalHotkeyService.swift`
- `Tests/WindowManagerCoreTests/Input/GestureClassifierTests.swift`

**Implementation Details**:
1. **`GestureClassifier` (Pure State Machine in `WindowManagerCore`)**:
   - Consumes value-type `ScrollSample` structs (`phase: ScrollPhase`, `momentumPhase: ScrollPhase`, `rawDeltaX: Double`, `rawDeltaY: Double`, `isDirectionInvertedFromDevice: Bool`, `modifiers: ModifierChord`, `cursorPoint: QuartzPoint`).
   - **Momentum rejection**: Immediately ignores any sample where `momentumPhase != .none` so trackpad coasting after finger lift never triggers an unintended second snap.
   - **Natural Scrolling normalization**:
     - On macOS, when "Natural Scrolling" is ON (`isDirectionInvertedFromDevice == true`), swiping two fingers physically **right** yields positive horizontal point delta (`pointDeltaAxis2 > 0`), whereas with Natural Scrolling OFF (`false`), swiping physically right yields negative delta (`pointDeltaAxis2 < 0`). Similarly for vertical axis (`pointDeltaAxis1`).
     - Normalize raw physical finger delta (`fingerDX`, `fingerDY` with `+X = right`, `+Y = down` in Quartz space) using `isDirectionInvertedFromDevice` so **physical right finger swipe always resolves to `.right`** and **physical up finger swipe always resolves to `.up`** regardless of system scroll settings.
   - **Direction classification**:
     - Accumulates `(sumDX, sumDY)` from session start.
     - While `hypot(sumDX, sumDY) < config.swipeThresholdPoints` (`28pt`), emits `.update(..., direction: nil)`.
     - Once distance `>= swipeThresholdPoints`, computes `atan2(sumDY, sumDX)`:
       - If `enableDiagonalCornerQuarters` is enabled and angle lies within `±20°` of a `45°` diagonal (`25°..65°`, `115°..155°`, etc.), classifies as `.topLeft`, `.topRight`, `.bottomLeft`, or `.bottomRight`.
       - Otherwise classifies into cardinal `.left`, `.right`, `.up`, `.down`.
     - Emits `.update` as fingers move (allowing the user to steer/correct the preview zone before lifting!) and emits `.commit` when `phase == .ended` (or `.cancel` on `phase == .cancelled` / `handleEscapeKey()` / modifier release if configured).
2. **`TrackpadEventTapService` (`WindowManagerApp`)**:
   - Creates `CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, ...)` listening for `.scrollWheel`, `.flagsChanged`, and `.keyDown`.
   - Fast path: if `event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0` OR active `CGEventFlags` do not match any configured `ModifierChord` (and no gesture session is currently active), returns `Unmanaged.passUnretained(event)` immediately with zero allocation.
   - Active gesture path: converts `CGEvent` fields into `ScrollSample`, feeds `GestureClassifier`, and **returns `nil`** to swallow the scroll event so the hovered window's scrollbars do not move.
   - Re-enables the tap immediately if callback receives `.tapDisabledByTimeout` or `.tapDisabledByUserInput`.
3. **`GlobalHotkeyService` (`WindowManagerApp`)**:
   - Uses `Carbon.HIToolbox` (`InstallEventHandler` + `RegisterEventHotKey`) for keycodes corresponding to ANSI digits `1...9` (`kVK_ANSI_1` ... `kVK_ANSI_9`):
     - `optionKey + shiftKey + 1..9` → `HotkeyAction.applyPreset(slot: 1..9)`
     - `cmdKey + optionKey + shiftKey + 1..9` → `HotkeyAction.savePreset(slot: 1..9)`
4. **`MouseTriggerStub` (`WindowManagerCore`)**:
   - Clean documented `InputTriggerProviding` stub illustrating where v0.1 mouse-only triggers (e.g., modifier + right-drag flick or discrete wheel step) emit `GestureIntent` into the exact same pipeline.

**Acceptance Gate**: `swift test --filter GestureClassifierTests` passes table-driven tests covering Natural Scrolling ON vs OFF, momentum rejection, cardinal & diagonal angles, mid-swipe steering updates, and `Esc` cancellation.

---

### WS-3: `ax-window` (Wave 1 — Parallel)

**Dependencies**: WS-0
**Exclusive File Ownership**:
- `Sources/WindowManagerCore/Accessibility/AXPrivateBridge.swift`
- `Sources/WindowManagerCore/Accessibility/WindowTargetResolver.swift`
- `Sources/WindowManagerCore/Accessibility/AXWindowController.swift`
- `Sources/WindowManagerCore/Accessibility/WorkspaceApplicationLauncher.swift`
- `Tests/WindowManagerCoreTests/Accessibility/WindowTargetResolverTests.swift`

**Implementation Details**:
1. **`AXPrivateBridge.swift`**:
   - Declares `@_silgen_name("_AXUIElementGetWindow") func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError` (the standard symbol used by Amethyst, Rectangle, and yabai to pair `AXUIElement` handles with WindowServer `CGWindowID`s).
2. **`WindowTargetResolver.swift` (Pure Z-Order Hit-Testing Logic)**:
   - Accepts an array of `WindowServerCandidate` metadata structs (`windowID`, `ownerPID`, `bundleID`, `bounds: QuartzRect`, `layer: Int`, `alpha: Double`, `isOnScreen: Bool`) plus `currentProcessPID` and optional `frontmostFocusedWindow`.
   - Filters candidates: `layer == 0`, `alpha > 0.01`, `ownerPID != currentProcessPID`, `bounds.width >= 60 && bounds.height >= 60`.
   - Picks the **first** (frontmost in WindowServer z-order) candidate whose `bounds.contains(cursorPoint)` is `true`.
   - **Fallback**: When no standard window contains `cursorPoint` (e.g., cursor is over desktop wallpaper, Menu Bar, or Stage Manager sidebar thumbnails), returns `frontmostFocusedWindow`.
3. **`AXWindowController.swift` (`WindowControlling` Implementation)**:
   - Checks permissions via `AXIsProcessTrusted()` and prompts with `[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]`.
   - Resolves live `AXUIElement` matching `WindowIdentity` (`AXUIElementCreateApplication(pid)` → `kAXWindowsAttribute` → `_AXUIElementGetWindow`).
   - **Amethyst-Style Reliable Frame Setter (`applyFrame`)**:
     - Unminimizes window first if `kAXMinimizedAttribute == true`.
     - Checks `AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString, &isSettable)`. If non-resizable (e.g., Calculator / About panel), centers the window's existing size inside `targetFrame` and sets `kAXPositionAttribute` only.
     - Reads `"AXEnhancedUserInterface"` on the parent `AXApplication`; if `true` (common in Electron/Chrome/VS Code), temporarily sets it to `false` during geometry updates and restores it on `defer`.
     - Applies **Size → Position → Size** (`kAXSizeAttribute`, then `kAXPositionAttribute`, then `kAXSizeAttribute`) so macOS never clamps dimensions when moving across display boundaries or screen edges.
   - **Stage-Safe Focus & Raise (`raiseAndFocus`)**:
     - Sets `kAXMainAttribute = true`, `kAXFocusedAttribute = true`, and performs `kAXRaiseAction`.
     - Calls `NSRunningApplication(processIdentifier: pid)?.activate()` **only when `activateAppIfOffStage == true`**, preventing Stage Manager from hiding other visible apps when restoring multi-app presets already on the active Stage.
4. **`WorkspaceApplicationLauncher.swift` (`ApplicationLaunching` Implementation)**:
   - Uses `NSWorkspace.shared.urlForApplication(withBundleIdentifier:)` + `NSWorkspace.shared.openApplication(at:configuration:)`.
   - Observes `NSWorkspace.shared.notificationCenter` (`didLaunchApplicationNotification`) + bounded readiness check (`100ms` RunLoop/AsyncStream ticks up to `timeoutSeconds`) rather than blind fixed delays.

**Acceptance Gate**: `swift test --filter WindowTargetResolverTests` passes table-driven z-order hit-testing, transparent/overlay/tiny-popover filtering, own-PID exclusion, and empty-desktop focused-window fallback tests.

---

### WS-4: `presets-store` (Wave 1 — Parallel)

**Dependencies**: WS-0
**Exclusive File Ownership**:
- `Sources/WindowManagerCore/Storage/JSONConfigAndPresetStore.swift`
- `Sources/WindowManagerCore/Presets/WindowCandidateMatcher.swift`
- `Sources/WindowManagerCore/Presets/PresetManager.swift`
- `Tests/WindowManagerCoreTests/Storage/JSONConfigAndPresetStoreTests.swift`
- `Tests/WindowManagerCoreTests/Presets/PresetManagerTests.swift`

**Implementation Details**:
1. **`JSONConfigAndPresetStore.swift`**:
   - Stores human-readable pretty-printed JSON (`JSONEncoder.OutputFormatting = [.prettyPrinted, .sortedKeys]`, ISO-8601 dates) in `~/Library/Application Support/WindowManager/config.json` and `presets.json` (injectable base directory URL for isolated temp-dir unit tests).
   - Writes atomically (`.atomic`) so crashes never corrupt user presets.
2. **`WindowCandidateMatcher.swift`**:
   - Pure deterministic 1-to-1 matching algorithm pairing `[PresetWindowEntry]` for a given `bundleIdentifier` against live `[WindowSnapshot]` open windows of that app:
     - Exact non-empty `windowTitleHint == snapshot.title` match (+100 score)
     - Case-insensitive substring `windowTitleHint` match (+50 score)
     - Same `displayUUID` (+20 score)
     - Matching `windowIndexWithinApp` (+10 score)
   - Assigns highest-scoring pairs greedily so each live window is claimed by at most one preset entry.
3. **`PresetManager.swift`**:
   - **`saveOrUpdatePreset(slot: Int, customName: String?, log: LogContext) throws -> WindowPreset`**:
     - Queries `windowController.listReorderableWindows(onScreenOnly: true, log: childLog)` (captures all currently visible standard windows on the active Stage and connected displays).
     - Maps each window's center/overlap to its `DisplayDescriptor`, computes `usableStageFrame`, records both `rawFrame` and `NormalizedRect.from(frame:within:usableStageFrame)`, preserves `zOrderIndex`, and persists to `store`.
   - **`restorePreset(slot: Int, log: LogContext) async throws -> PresetRestoreReport`**:
     - Loads preset for `slot` (`1...9`).
     - If `launchMissingApps` (preset override ?? `config.launchMissingAppsOnPresetRestore`) is `true`, launches any missing `bundleIdentifier`s concurrently via `ApplicationLaunching`.
     - Queries `windowController.listReorderableWindows(onScreenOnly: false, log: childLog)` (includes minimized/off-stage windows so they can be pulled back and resized).
     - Resolves each entry's destination frame:
       - If saved `displayUUID` is currently connected, computes its current `usableStageFrame` and resolves `entry.normalizedStageFrame.resolve(within: usableStageFrame)` (adapts seamlessly if Stage Manager `AutoHide` or Dock size changed; equals `rawFrame` within rounding when unchanged!).
       - **Unplugged monitor fallback**: If saved `displayUUID` is absent, resolves `entry.normalizedStageFrame` onto the primary display's `usableStageFrame`.
     - Applies frames and raises windows in **reverse `zOrderIndex` order** (back-to-front so `zOrderIndex == 0` ends up focused on top):
       - Checks `snapshot.isOnScreen` first: passes `activateAppIfOffStage: !snapshot.isOnScreen` (plus always activating the top `zOrderIndex == 0` primary window last) so multi-app windows already sharing the active Stage are resized cleanly without Stage Manager swapping stages!
     - Returns `PresetRestoreReport` (`restoredCount`, `missingApps`, `unmatchedEntries`, `offStageWarningCount`) for HUD toast display.

**Acceptance Gate**: `swift test --filter JSONConfigAndPresetStoreTests` and `swift test --filter PresetManagerTests` pass table-driven tests covering save/update overwrites, multi-window same-app disambiguation, unplugged monitor fallback, z-order focus restoration, Stage-safe activation flags, and missing-app launching.

---

### WS-5: `ui-hud` (Wave 1 — Parallel)

**Dependencies**: WS-0
**Exclusive File Ownership**:
- `Sources/WindowManagerApp/UI/SnapPreviewOverlayController.swift`
- `Sources/WindowManagerApp/UI/HUDToastController.swift`
- `Sources/WindowManagerApp/UI/MenuBarViewModel.swift`
- `Sources/WindowManagerApp/UI/MenuBarPopoverView.swift`
- `Sources/WindowManagerApp/UI/SettingsView.swift`

**Implementation Details**:
1. **`SnapPreviewOverlayController` (`OverlayPresenting`)**:
   - Uses a non-activating borderless `NSPanel` (`styleMask: [.borderless, .nonactivatingPanel]`, `level: .floating`, `ignoresMouseEvents = true`, `isOpaque = false`, `backgroundColor = .clear`, `collectionBehavior: [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]`).
   - Renders an `NSVisualEffectView` (`.hudWindow` / `.underWindowBackground` vibrancy, `12pt` corner radius, `2pt` accent border) converting incoming `QuartzRect` to AppKit coordinates (`appKitY = primaryScreenHeight - frame.maxY`).
   - Animates frame transitions (`0.10s` ease-out `NSAnimationContext`) when the user steers between zones mid-swipe.
2. **`HUDToastController` (`HUDPresenting`)**:
   - Compact pill `NSPanel` centered `80pt` above the Dock on the active screen (`ignoresMouseEvents = true`, non-activating), displaying brief confirmation (e.g., `"Preset 1 Applied • 3 windows"` or `"Preset 1 Updated • 3 windows"`) and auto-dismissing via cancellable `DispatchWorkItem` after `1.4s`.
3. **`MenuBarViewModel`, `MenuBarPopoverView` & `SettingsView` (SwiftUI)**:
   - Driven by closure callbacks/delegates injected from `AppDelegate` (no direct singletons!).
   - Displays:
     - **Accessibility Banner**: Prominent warning + `"Grant Accessibility Access"` button whenever `isAccessibilityTrusted == false`.
     - **Presets List (`Slots 1–9`)**: Shows saved presets with window counts, app names, **"Apply (`⌥⇧N`)"**, **"Update (`⌥⇧⌘N`)"**, inline rename, delete, and quick **"Save Current Layout to Next Slot"** button.
     - **Settings Sheet/Tab**: Configure modifier chords for `2/3`, `1/2`, `1/3`, `1/4`, toggle `Respect Stage Manager Strip`, optional custom strip width, `Window Gap (0–24 pt)`, `Swipe Threshold`, and `Launch Missing Apps on Restore`.

**Acceptance Gate**: `swift build` compiles `WindowManagerApp` UI components cleanly under Swift 6 `@MainActor` strict concurrency with zero warnings.

---

### WS-6: `app-wiring` (Wave 2 — Integration)

**Dependencies**: WS-0, WS-1, WS-2, WS-3, WS-4, WS-5
**Exclusive File Ownership**:
- `Sources/WindowManagerCore/Coordinators/GestureCoordinator.swift`
- `Sources/WindowManagerApp/AppDelegate.swift`
- `Sources/WindowManagerApp/WindowManagerAppMain.swift`
- `Tests/WindowManagerCoreTests/Coordinators/GestureCoordinatorTests.swift`

**Implementation Details**:
1. **`GestureCoordinator.swift`**:
   - Stateful coordinator receiving `GestureIntent` events:
     - On `.begin(cursorLocation, fraction)`: resolves target `WindowSnapshot` via `WindowControlling.resolveTargetWindow`, determines target `DisplayDescriptor` (containing cursor), records original frame in `FrameHistoryStore`, and initializes contextual `LogContext` (`windowID`, `bundleID`, `displayUUID`).
     - On `.update(..., direction)`: computes `SnapCalculationResult` via `StageFrameCalculator`; if `.frame(rect)` or restorable previous frame exists, dispatches to `OverlayPresenting.showPreview`.
     - On `.commit(..., direction)`: hides overlay and calls `WindowControlling.applyFrame`.
     - On `.cancel`: hides overlay without touching the target window.
2. **`AppDelegate.swift` & `WindowManagerAppMain.swift`**:
   - Configures `NSApplication.shared.setActivationPolicy(.accessory)`.
   - Instantiates `JSONConfigAndPresetStore`, `MacStageMetricsProvider`, `AXWindowController`, `WorkspaceApplicationLauncher`, `FrameHistoryStore`, `StageFrameCalculator`, `PresetManager`, `SnapPreviewOverlayController`, `HUDToastController`, `GestureCoordinator`, `TrackpadEventTapService`, and `GlobalHotkeyService`.
   - Sets up `NSStatusBar.system.statusItem` with crisp SF Symbol icon (`macwindow.on.rectangle`) and `NSPopover` hosting `MenuBarPopoverView`.
   - Starts `TrackpadEventTapService` and `GlobalHotkeyService` (automatically retrying `TrackpadEventTapService.start` via a lightweight permission check timer only while `isAccessibilityTrusted() == false`, stopping the check once trusted).
   - Listens to `NSApplication.didChangeScreenParametersNotification` to invalidate any cached screen geometry.

**Acceptance Gate**: `swift build && swift test` passes all unit and coordinator integration tests (`GestureCoordinatorTests`).

---

### WS-7: `verifier` (Wave 3 — Final Verification & Audit)

**Dependencies**: WS-6
**Responsibilities**:
1. Run `swift test` and verify 100% pass rate with zero `sleep` calls and zero external dependencies.
2. Run `make app` and inspect `build/WindowManager.app/Contents/Info.plist`, binary architecture, and `codesign -dv build/WindowManager.app`.
3. Audit all Swift files against Section 2 conventions:
   - No numbered step comments (`// 1.`, `// 2.`).
   - `LogContext` threaded cleanly through coordinators, preset manager, and system adapters.
   - Strict Swift 6 concurrency compliance.

---

## 6. Persistence Schemas (`~/Library/Application Support/WindowManager/`)

### `config.json`
```json
{
  "enableDiagonalCornerQuarters": true,
  "launchMissingAppsOnPresetRestore": true,
  "modifierBindings": [
    {
      "chord": { "command": false, "control": false, "option": true, "shift": true },
      "fraction": "twoThirds"
    },
    {
      "chord": { "command": false, "control": true, "option": true, "shift": false },
      "fraction": "half"
    },
    {
      "chord": { "command": false, "control": true, "option": false, "shift": true },
      "fraction": "oneThird"
    },
    {
      "chord": { "command": false, "control": true, "option": true, "shift": true },
      "fraction": "oneFourth"
    }
  ],
  "respectStageManagerStrip": true,
  "stageManagerStripWidthOverride": null,
  "swipeThresholdPoints": 28.0,
  "windowGapPoints": 0.0
}
```

### `presets.json`
```json
[
  {
    "entries": [
      {
        "appName": "Ghostty",
        "bundleIdentifier": "com.mitchellh.ghostty",
        "displayUUID": "37D8832A-2D66-02CA-B9F7-8F30A301B230",
        "normalizedStageFrame": {
          "height": 1.0,
          "width": 0.6667,
          "x": 0.0,
          "y": 0.0
        },
        "rawFrame": {
          "height": 1042.0,
          "width": 1020.0,
          "x": 190.0,
          "y": 38.0
        },
        "windowIndexWithinApp": 0,
        "windowTitleHint": "windowmanager — zsh",
        "zOrderIndex": 0
      },
      {
        "appName": "Safari",
        "bundleIdentifier": "com.apple.Safari",
        "displayUUID": "37D8832A-2D66-02CA-B9F7-8F30A301B230",
        "normalizedStageFrame": {
          "height": 1.0,
          "width": 0.3333,
          "x": 0.6667,
          "y": 0.0
        },
        "rawFrame": {
          "height": 1042.0,
          "width": 510.0,
          "x": 1210.0,
          "y": 38.0
        },
        "windowIndexWithinApp": 0,
        "windowTitleHint": "Documentation",
        "zOrderIndex": 1
      }
    ],
    "launchMissingApps": true,
    "name": "Coding",
    "slot": 1,
    "updatedAt": "2026-12-04T11:30:00Z"
  }
]
```

---

## 7. Critical macOS Edge Cases Matrix

| Edge Case | Required Behavior | Owning Workstream |
| :--- | :--- | :--- |
| **Stage Manager ON (`AutoHide = 0`) + Dock on Left** | macOS moves the Stage Manager strip to the **right** screen edge; `StageMetricsProvider` insets the right edge instead of the left edge. | `WS-1` |
| **Stage Manager ON (`AutoHide = 1`)** | Strip auto-hides when not hovered; `StageMetricsProvider` uses full `visibleFrame` width without reserving `190pt`. | `WS-1` |
| **macOS Natural Scrolling ON vs OFF** | `GestureClassifier` normalizes finger delta via `isDirectionInvertedFromDevice` so physical right swipe always snaps `.right`. | `WS-2` |
| **Trackpad Momentum / Coasting** | `GestureClassifier` drops any event with `momentumPhase != .none` so post-release inertia never triggers a second snap. | `WS-2` |
| **`CGEventTap` Timeout Disable** | `TrackpadEventTapService` handles `.tapDisabledByTimeout` and calls `CGEvent.tapEnable` immediately. | `WS-2` |
| **Electron / Chromium Window Lag** | `AXWindowController` temporarily sets `AXEnhancedUserInterface = false` on the parent `AXApplication` while applying `Size -> Position -> Size`. | `WS-3` |
| **Cross-Monitor Clamping** | `AXWindowController` applies `Size -> Position -> Size` so windows moving from a smaller display to a larger display (or vice versa) achieve exact target dimensions. | `WS-3` |
| **Fixed-Size / Non-Resizable Window** | `AXWindowController` checks `AXUIElementIsAttributeSettable(kAXSizeAttribute)`; if `false`, centers the window inside the target zone without failing. | `WS-3` |
| **Multi-App Preset on Active Stage** | `PresetManager` checks `snapshot.isOnScreen` and avoids calling `NSRunningApplication.activate()` on secondary apps already visible on-stage so Stage Manager doesn't swap stages mid-restore. | `WS-4` |
| **External Monitor Unplugged on Restore** | `PresetManager` maps `normalizedStageFrame` onto the primary display's usable Stage bounds when `displayUUID` is absent. | `WS-4` |
