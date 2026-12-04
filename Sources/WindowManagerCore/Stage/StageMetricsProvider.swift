import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

public protocol SystemDefaultsReading: Sendable {
    func bool(forKey key: String, inDomain domain: String) -> Bool
}

public struct StageStripWindowInfo: Equatable, Sendable {
    public let ownerName: String
    public let bounds: QuartzRect
    public let isOnScreen: Bool

    public init(ownerName: String, bounds: QuartzRect, isOnScreen: Bool) {
        self.ownerName = ownerName
        self.bounds = bounds
        self.isOnScreen = isOnScreen
    }
}

public protocol WindowServerQuerying: Sendable {
    func onScreenWindows() -> [StageStripWindowInfo]
}

public struct RawScreenMetric: Equatable, Sendable {
    public let uuid: String
    public let isPrimary: Bool
    public let appKitFrame: CGRect
    public let appKitVisibleFrame: CGRect

    public init(
        uuid: String,
        isPrimary: Bool,
        appKitFrame: CGRect,
        appKitVisibleFrame: CGRect
    ) {
        self.uuid = uuid
        self.isPrimary = isPrimary
        self.appKitFrame = appKitFrame
        self.appKitVisibleFrame = appKitVisibleFrame
    }
}

public protocol ScreenSnapshotProviding: Sendable {
    func currentScreens() -> [RawScreenMetric]
}

public struct SystemDefaultsReader: SystemDefaultsReading {
    public init() {}

    public func bool(forKey key: String, inDomain domain: String) -> Bool {
        let cfDomain = domain as CFString
        CFPreferencesAppSynchronize(cfDomain)
        guard let value = CFPreferencesCopyAppValue(key as CFString, cfDomain) else {
            return false
        }
        if let boolValue = value as? Bool {
            return boolValue
        }
        if let numberValue = value as? NSNumber {
            return numberValue.boolValue
        }
        return false
    }
}

public struct CGWindowServerQuery: WindowServerQuerying {
    private let excludedPID: Int32

    public init(excludedPID: Int32 = ProcessInfo.processInfo.processIdentifier) {
        self.excludedPID = excludedPID
    }

    public func onScreenWindows() -> [StageStripWindowInfo] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        return rawList.compactMap { entry in
            if let ownerPID = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
               ownerPID == excludedPID {
                return nil
            }
            guard let ownerName = entry[kCGWindowOwnerName as String] as? String,
                  let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                return nil
            }
            let isOnScreen = (entry[kCGWindowIsOnscreen as String] as? Bool)
                ?? ((entry[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? true)
            return StageStripWindowInfo(
                ownerName: ownerName,
                bounds: QuartzRect(cgRect),
                isOnScreen: isOnScreen
            )
        }
    }
}

public struct NSScreenSnapshotProvider: ScreenSnapshotProviding {
    public init() {}

    public func currentScreens() -> [RawScreenMetric] {
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                Self.readScreensOnMainActor()
            }
        }
        return DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                Self.readScreensOnMainActor()
            }
        }
    }

    @MainActor
    private static func readScreensOnMainActor() -> [RawScreenMetric] {
        let screens = NSScreen.screens
        return screens.enumerated().map { index, screen in
            RawScreenMetric(
                uuid: displayUUID(for: screen),
                isPrimary: index == 0,
                appKitFrame: screen.frame,
                appKitVisibleFrame: screen.visibleFrame
            )
        }
    }

    @MainActor
    private static func displayUUID(for screen: NSScreen) -> String {
        if let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            let displayID = CGDirectDisplayID(screenNumber.uint32Value)
            if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
               let cfString = CFUUIDCreateString(nil, uuid) {
                return cfString as String
            }
            return "display-\(displayID)"
        }
        return "display-unknown"
    }
}

public final class MacStageMetricsProvider: ScreenAndStageProviding, @unchecked Sendable {
    private static let windowManagerDomain = "com.apple.WindowManager"
    private static let globallyEnabledKey = "GloballyEnabled"
    private static let autoHideKey = "AutoHide"
    private static let dockInsetTolerance: Double = 1.0
    private static let stripEdgeTolerance: Double = 32.0
    private static let minLiveStripWidth: Double = 40.0
    private static let maxLiveStripWidth: Double = 320.0

    private let screenProvider: ScreenSnapshotProviding
    private let defaultsReader: SystemDefaultsReading
    private let windowServerQuery: WindowServerQuerying
    private let lock = NSLock()
    private var cachedDisplays: [DisplayDescriptor]?

    public init(
        screenProvider: ScreenSnapshotProviding = NSScreenSnapshotProvider(),
        defaultsReader: SystemDefaultsReading = SystemDefaultsReader(),
        windowServerQuery: WindowServerQuerying = CGWindowServerQuery()
    ) {
        self.screenProvider = screenProvider
        self.defaultsReader = defaultsReader
        self.windowServerQuery = windowServerQuery
    }

    public func invalidateScreenCache(log: LogContext) {
        lock.lock()
        cachedDisplays = nil
        lock.unlock()
        log.debug("Invalidated cached screen metrics")
    }

    public func connectedDisplays(log: LogContext) -> [DisplayDescriptor] {
        lock.lock()
        if let cached = cachedDisplays {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let rawScreens = screenProvider.currentScreens()
        let descriptors = Self.buildDescriptors(from: rawScreens)

        lock.lock()
        cachedDisplays = descriptors
        lock.unlock()

        log.debug("Resolved \(descriptors.count) connected display(s)")
        return descriptors
    }

    public func display(containing point: QuartzPoint, log: LogContext) -> DisplayDescriptor? {
        let displays = connectedDisplays(log: log)
        return displays.first(where: { $0.fullFrame.contains(point) })
    }

    public func display(forWindowFrame frame: QuartzRect, log: LogContext) -> DisplayDescriptor? {
        let displays = connectedDisplays(log: log)
        if let containingCenter = displays.first(where: { $0.fullFrame.contains(frame.center) }) {
            return containingCenter
        }
        return displays
            .compactMap { display -> (DisplayDescriptor, Double)? in
                guard let overlap = display.fullFrame.intersection(frame) else { return nil }
                return (display, overlap.area)
            }
            .max(by: { $0.1 < $1.1 })?.0
    }

    public func isStageManagerActive(log: LogContext) -> Bool {
        let active = defaultsReader.bool(
            forKey: Self.globallyEnabledKey,
            inDomain: Self.windowManagerDomain
        )
        log.debug("Stage Manager GloballyEnabled=\(active)")
        return active
    }

    public func usableStageFrame(
        for display: DisplayDescriptor,
        config: AppConfig,
        log: LogContext
    ) -> QuartzRect {
        let scopedLog = log.with(["displayUUID": display.uuid])
        guard config.respectStageManagerStrip else {
            scopedLog.debug("Stage Manager strip reservation disabled in config")
            return display.visibleFrame
        }

        let globallyEnabled = defaultsReader.bool(
            forKey: Self.globallyEnabledKey,
            inDomain: Self.windowManagerDomain
        )
        let autoHide = defaultsReader.bool(
            forKey: Self.autoHideKey,
            inDomain: Self.windowManagerDomain
        )
        guard globallyEnabled && !autoHide else {
            scopedLog.debug("Stage Manager strip inactive (globallyEnabled=\(globallyEnabled), autoHide=\(autoHide))")
            return display.visibleFrame
        }

        // macOS moves the Stage Manager strip to the right edge when the Dock sits on the left.
        let stripOnRight = display.dockEdge == .left
        let stripWidth: Double
        if let configuredOverride = config.stageManagerStripWidthOverride {
            stripWidth = max(0, configuredOverride)
            scopedLog.debug("Using configured Stage strip width override=\(stripWidth)")
        } else if let liveWidth = detectLiveStripWidth(on: display, stripOnRight: stripOnRight) {
            stripWidth = liveWidth
            scopedLog.debug("Detected live Stage strip width=\(stripWidth)")
        } else {
            stripWidth = AppConfig.defaultStageManagerStripWidth
            scopedLog.debug("Live Stage strip window absent; falling back to default width=\(stripWidth)")
        }

        let visible = display.visibleFrame
        let maxReservable = max(0, visible.width - 100.0)
        let reserved = min(stripWidth, maxReservable)

        if stripOnRight {
            return QuartzRect(
                x: visible.x,
                y: visible.y,
                width: visible.width - reserved,
                height: visible.height
            )
        }

        return QuartzRect(
            x: visible.x + reserved,
            y: visible.y,
            width: visible.width - reserved,
            height: visible.height
        )
    }

    private func detectLiveStripWidth(on display: DisplayDescriptor, stripOnRight: Bool) -> Double? {
        let windows = windowServerQuery.onScreenWindows()
        let visible = display.visibleFrame
        var detectedWidth: Double?

        for window in windows {
            guard window.isOnScreen else { continue }
            guard window.ownerName == "WindowManager" || window.ownerName == "Dock" else { continue }
            guard window.bounds.width > Self.minLiveStripWidth && window.bounds.width < Self.maxLiveStripWidth else {
                continue
            }
            guard display.fullFrame.intersection(window.bounds) != nil else { continue }

            if stripOnRight {
                let touchesRightEdge = abs(window.bounds.maxX - visible.maxX) <= Self.stripEdgeTolerance
                if touchesRightEdge && window.bounds.minX < visible.maxX {
                    let widthFromEdge = visible.maxX - window.bounds.minX
                    if widthFromEdge > Self.minLiveStripWidth && widthFromEdge < Self.maxLiveStripWidth {
                        detectedWidth = max(detectedWidth ?? 0, widthFromEdge)
                    }
                }
            } else {
                let touchesLeftEdge = abs(window.bounds.minX - visible.minX) <= Self.stripEdgeTolerance
                if touchesLeftEdge && window.bounds.maxX > visible.minX {
                    let widthFromEdge = window.bounds.maxX - visible.minX
                    if widthFromEdge > Self.minLiveStripWidth && widthFromEdge < Self.maxLiveStripWidth {
                        detectedWidth = max(detectedWidth ?? 0, widthFromEdge)
                    }
                }
            }
        }

        return detectedWidth
    }

    public static func buildDescriptors(from rawScreens: [RawScreenMetric]) -> [DisplayDescriptor] {
        guard let primary = rawScreens.first(where: { $0.isPrimary }) ?? rawScreens.first else {
            return []
        }
        let primaryHeight = primary.appKitFrame.height

        return rawScreens.map { screen in
            let fullQuartz = QuartzRect.fromAppKit(
                screen.appKitFrame,
                primaryDisplayHeight: primaryHeight
            )
            let visibleQuartz = QuartzRect.fromAppKit(
                screen.appKitVisibleFrame,
                primaryDisplayHeight: primaryHeight
            )
            let dockEdge = detectDockEdge(fullFrame: fullQuartz, visibleFrame: visibleQuartz)
            return DisplayDescriptor(
                uuid: screen.uuid,
                isPrimary: screen.isPrimary,
                fullFrame: fullQuartz,
                visibleFrame: visibleQuartz,
                dockEdge: dockEdge
            )
        }
    }

    public static func detectDockEdge(fullFrame: QuartzRect, visibleFrame: QuartzRect) -> DockEdge {
        if visibleFrame.minX - fullFrame.minX > dockInsetTolerance {
            return .left
        }
        if fullFrame.maxX - visibleFrame.maxX > dockInsetTolerance {
            return .right
        }
        if fullFrame.maxY - visibleFrame.maxY > dockInsetTolerance {
            return .bottom
        }
        return .hiddenOrNone
    }
}

public typealias StageMetricsProvider = MacStageMetricsProvider
