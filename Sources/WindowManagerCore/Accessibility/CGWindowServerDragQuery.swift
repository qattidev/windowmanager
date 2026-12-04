import AppKit
import CoreGraphics
import Foundation

public struct CGWindowServerDragQuery: DraggedWindowQuerying {
    private let resolver: WindowTargetResolver
    private let currentProcessPID: Int32

    public init(
        resolver: WindowTargetResolver = WindowTargetResolver(),
        currentProcessPID: Int32 = ProcessInfo.processInfo.processIdentifier
    ) {
        self.resolver = resolver
        self.currentProcessPID = currentProcessPID
    }

    public func windowCandidate(at cursorPoint: QuartzPoint, log: LogContext) -> WindowSnapshot? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        let candidates: [WindowServerCandidate] = rawList.compactMap { entry in
            guard let windowNumber = (entry[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let ownerPID = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                return nil
            }
            let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            let isOnScreen = (entry[kCGWindowIsOnscreen as String] as? Bool)
                ?? ((entry[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? true)
            let ownerName = (entry[kCGWindowOwnerName as String] as? String) ?? ""
            let title = (entry[kCGWindowName as String] as? String) ?? ""

            return WindowServerCandidate(
                windowID: windowNumber,
                ownerPID: ownerPID,
                bundleID: "",
                appName: ownerName,
                title: title,
                bounds: QuartzRect(cgRect),
                layer: layer,
                alpha: alpha,
                isOnScreen: isOnScreen
            )
        }

        // Hit-test strictly against visible windows with no frontmost fallback so desktop drags stay ignored.
        guard let hit = resolver.resolveCandidate(
            at: cursorPoint,
            candidates: candidates,
            currentProcessPID: currentProcessPID,
            log: log
        ) else {
            return nil
        }

        let runningApp = NSRunningApplication(processIdentifier: hit.ownerPID)
        let bundleID = runningApp?.bundleIdentifier ?? ""
        let appName = runningApp?.localizedName ?? (hit.appName.isEmpty ? bundleID : hit.appName)

        return WindowSnapshot(
            identity: WindowIdentity(
                windowID: hit.windowID,
                pid: hit.ownerPID,
                bundleIdentifier: bundleID,
                appName: appName
            ),
            title: hit.title,
            frame: hit.bounds,
            isMinimized: false,
            isResizable: true,
            isOnScreen: hit.isOnScreen,
            zOrderIndex: 0
        )
    }

    public func currentFrame(for windowID: UInt32) -> QuartzRect? {
        guard let rawList = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(windowID)) as? [[String: Any]],
              let entry = rawList.first,
              let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
              let cgRect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
            return nil
        }
        return QuartzRect(cgRect)
    }
}
