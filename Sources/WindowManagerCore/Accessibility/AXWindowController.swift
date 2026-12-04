import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

public final class AXWindowController: WindowControlling, @unchecked Sendable {
    private static let enhancedUserInterfaceAttribute = "AXEnhancedUserInterface"
    private static let trustedCheckOptionPromptKey = "AXTrustedCheckOptionPrompt"

    private let resolver: WindowTargetResolver
    private let currentProcessPID: Int32

    public init(
        resolver: WindowTargetResolver = WindowTargetResolver(),
        currentProcessPID: Int32 = ProcessInfo.processInfo.processIdentifier
    ) {
        self.resolver = resolver
        self.currentProcessPID = currentProcessPID
    }

    public func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    public func promptForAccessibilityPermission() {
        let options = [Self.trustedCheckOptionPromptKey: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    public func resolveTargetWindow(at cursorPoint: QuartzPoint, log: LogContext) -> WindowSnapshot? {
        let scopedLog = log.with(["operation": "resolveTargetWindow"])
        guard isAccessibilityTrusted() else {
            scopedLog.warning("Accessibility permission not granted; cannot resolve target window")
            return nil
        }

        let runningAppsByPID = runningApplicationsByPID()
        let candidates = queryWindowServerCandidates(
            onScreenOnly: true,
            runningAppsByPID: runningAppsByPID
        )
        let focused = focusedFrontmostWindow(runningAppsByPID: runningAppsByPID, log: scopedLog)

        return resolver.resolveTarget(
            at: cursorPoint,
            candidates: candidates,
            currentProcessPID: currentProcessPID,
            frontmostFocusedWindow: focused,
            snapshotHydrator: { [weak self] candidate in
                self?.hydrateSnapshot(for: candidate)
            },
            log: scopedLog
        )
    }

    public func listReorderableWindows(onScreenOnly: Bool, log: LogContext) -> [WindowSnapshot] {
        let scopedLog = log.with(["operation": "listReorderableWindows"])
        guard isAccessibilityTrusted() else {
            scopedLog.warning("Accessibility permission not granted; returning empty window list")
            return []
        }

        let runningAppsByPID = runningApplicationsByPID()
        let wsCandidates = queryWindowServerCandidates(
            onScreenOnly: onScreenOnly,
            runningAppsByPID: runningAppsByPID
        )
        var wsOrderByID: [UInt32: (index: Int, candidate: WindowServerCandidate)] = [:]
        for (index, candidate) in wsCandidates.enumerated() where wsOrderByID[candidate.windowID] == nil {
            wsOrderByID[candidate.windowID] = (index, candidate)
        }

        var collected: [(order: Int, snapshot: WindowSnapshot)] = []
        var fallbackOrder = wsCandidates.count

        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular else { continue }
            guard app.processIdentifier != currentProcessPID else { continue }
            guard let bundleID = app.bundleIdentifier, !bundleID.isEmpty else { continue }

            let appElement = AXUIElementCreateApplication(app.processIdentifier)
            let axWindows = copyWindowElements(from: appElement)
            let appName = app.localizedName ?? bundleID

            for element in axWindows {
                guard isStandardWindow(element) else { continue }
                guard let windowID = AXPrivateBridge.windowID(for: element) else { continue }

                let isMinimized = copyBoolAttribute(kAXMinimizedAttribute, from: element) ?? false
                let wsInfo = wsOrderByID[windowID]
                let isOnScreen = (wsInfo?.candidate.isOnScreen ?? false) && !isMinimized

                if onScreenOnly && (!isOnScreen || isMinimized) {
                    continue
                }

                let frame: QuartzRect
                if let position = copyCGPointAttribute(kAXPositionAttribute, from: element),
                   let size = copyCGSizeAttribute(kAXSizeAttribute, from: element) {
                    frame = QuartzRect(x: position.x, y: position.y, width: size.width, height: size.height)
                } else if let wsBounds = wsInfo?.candidate.bounds {
                    frame = wsBounds
                } else {
                    continue
                }

                if !isMinimized && (frame.width < WindowTargetResolver.minimumDimension ||
                                    frame.height < WindowTargetResolver.minimumDimension) {
                    continue
                }

                let title = copyStringAttribute(kAXTitleAttribute, from: element)
                    ?? wsInfo?.candidate.title
                    ?? ""
                let isResizable = isAttributeSettable(kAXSizeAttribute, on: element)
                let order: Int
                if let wsIndex = wsInfo?.index {
                    order = wsIndex
                } else {
                    order = fallbackOrder
                    fallbackOrder += 1
                }

                let snapshot = WindowSnapshot(
                    identity: WindowIdentity(
                        windowID: windowID,
                        pid: app.processIdentifier,
                        bundleIdentifier: bundleID,
                        appName: appName
                    ),
                    title: title,
                    frame: frame,
                    isMinimized: isMinimized,
                    isResizable: isResizable,
                    isOnScreen: isOnScreen,
                    zOrderIndex: order
                )
                collected.append((order: order, snapshot: snapshot))
            }
        }

        let sorted = collected
            .sorted(by: { $0.order < $1.order })
            .enumerated()
            .map { index, item in
                WindowSnapshot(
                    identity: item.snapshot.identity,
                    title: item.snapshot.title,
                    frame: item.snapshot.frame,
                    isMinimized: item.snapshot.isMinimized,
                    isResizable: item.snapshot.isResizable,
                    isOnScreen: item.snapshot.isOnScreen,
                    zOrderIndex: index
                )
            }

        scopedLog.debug("Enumerated \(sorted.count) reorderable window(s) (onScreenOnly=\(onScreenOnly))")
        return sorted
    }

    @discardableResult
    public func applyFrame(_ targetFrame: QuartzRect, to window: WindowIdentity, log: LogContext) -> Bool {
        let scopedLog = log.with([
            "operation": "applyFrame",
            "windowID": "\(window.windowID)",
            "bundleID": window.bundleIdentifier
        ])

        guard isAccessibilityTrusted() else {
            scopedLog.warning("Cannot apply frame without Accessibility trust")
            return false
        }

        let appElement = AXUIElementCreateApplication(window.pid)
        guard let windowElement = findWindowElement(for: window, in: appElement) else {
            scopedLog.warning("Unable to locate AXUIElement for window")
            return false
        }

        if copyBoolAttribute(kAXMinimizedAttribute, from: windowElement) == true {
            _ = AXUIElementSetAttributeValue(
                windowElement,
                kAXMinimizedAttribute as CFString,
                kCFBooleanFalse
            )
        }

        let enhancedAttr = Self.enhancedUserInterfaceAttribute as CFString
        let hadEnhancedUI = copyBoolAttribute(Self.enhancedUserInterfaceAttribute, from: appElement) ?? false
        if hadEnhancedUI {
            // Disable enhanced UI temporarily so Electron and Chromium apps do not fight frame updates.
            _ = AXUIElementSetAttributeValue(appElement, enhancedAttr, kCFBooleanFalse)
        }
        defer {
            if hadEnhancedUI {
                _ = AXUIElementSetAttributeValue(appElement, enhancedAttr, kCFBooleanTrue)
            }
        }

        if !isAttributeSettable(kAXSizeAttribute, on: windowElement) {
            let currentSize = copyCGSizeAttribute(kAXSizeAttribute, from: windowElement) ?? targetFrame.size.cgSize
            let centeredOrigin = CGPoint(
                x: (targetFrame.x + (targetFrame.width - currentSize.width) / 2.0).rounded(),
                y: (targetFrame.y + (targetFrame.height - currentSize.height) / 2.0).rounded()
            )
            let positionStatus = setCGPointAttribute(centeredOrigin, on: windowElement)
            scopedLog.info("Centered non-resizable window status=\(positionStatus.rawValue)")
            return positionStatus == .success
        }

        // Apply Size -> Position -> Size so cross-monitor moves never clamp target dimensions.
        let targetSize = targetFrame.size.cgSize
        let targetOrigin = targetFrame.origin.cgPoint

        _ = setCGSizeAttribute(targetSize, on: windowElement)
        let positionStatus = setCGPointAttribute(targetOrigin, on: windowElement)
        let finalSizeStatus = setCGSizeAttribute(targetSize, on: windowElement)

        let succeeded = positionStatus == .success && finalSizeStatus == .success
        if succeeded {
            scopedLog.debug("Applied target frame successfully")
        } else {
            scopedLog.warning(
                "Frame apply completed with partial AX status pos=\(positionStatus.rawValue) size=\(finalSizeStatus.rawValue)"
            )
        }
        return succeeded
    }

    public func raiseAndFocus(_ window: WindowIdentity, activateAppIfOffStage: Bool, log: LogContext) {
        let scopedLog = log.with([
            "operation": "raiseAndFocus",
            "windowID": "\(window.windowID)",
            "bundleID": window.bundleIdentifier
        ])

        guard isAccessibilityTrusted() else {
            scopedLog.warning("Cannot raise window without Accessibility trust")
            return
        }

        let appElement = AXUIElementCreateApplication(window.pid)
        guard let windowElement = findWindowElement(for: window, in: appElement) else {
            scopedLog.warning("Unable to locate AXUIElement to raise")
            return
        }

        if copyBoolAttribute(kAXMinimizedAttribute, from: windowElement) == true {
            _ = AXUIElementSetAttributeValue(
                windowElement,
                kAXMinimizedAttribute as CFString,
                kCFBooleanFalse
            )
        }

        _ = AXUIElementSetAttributeValue(windowElement, kAXMainAttribute as CFString, kCFBooleanTrue)
        _ = AXUIElementSetAttributeValue(windowElement, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        _ = AXUIElementPerformAction(windowElement, kAXRaiseAction as CFString)

        // Activate the owning app only when off-stage or explicitly requested so Stage Manager stays intact.
        if activateAppIfOffStage {
            NSRunningApplication(processIdentifier: window.pid)?.activate()
        }
        scopedLog.debug("Raised window (activateAppIfOffStage=\(activateAppIfOffStage))")
    }

    private func runningApplicationsByPID() -> [Int32: (bundleID: String, appName: String)] {
        var result: [Int32: (bundleID: String, appName: String)] = [:]
        for app in NSWorkspace.shared.runningApplications {
            guard let bundleID = app.bundleIdentifier, !bundleID.isEmpty else { continue }
            result[app.processIdentifier] = (bundleID, app.localizedName ?? bundleID)
        }
        return result
    }

    private func queryWindowServerCandidates(
        onScreenOnly: Bool,
        runningAppsByPID: [Int32: (bundleID: String, appName: String)]
    ) -> [WindowServerCandidate] {
        let options: CGWindowListOption = onScreenOnly
            ? [.optionOnScreenOnly, .excludeDesktopElements]
            : [.excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        return rawList.compactMap { entry in
            guard let windowNumber = (entry[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let ownerPID = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                return nil
            }
            let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            let isOnScreen = (entry[kCGWindowIsOnscreen as String] as? Bool)
                ?? ((entry[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? onScreenOnly)
            let appInfo = runningAppsByPID[ownerPID]
            let ownerName = (entry[kCGWindowOwnerName as String] as? String) ?? appInfo?.appName ?? ""
            let title = (entry[kCGWindowName as String] as? String) ?? ""

            return WindowServerCandidate(
                windowID: windowNumber,
                ownerPID: ownerPID,
                bundleID: appInfo?.bundleID ?? "",
                appName: appInfo?.appName ?? ownerName,
                title: title,
                bounds: QuartzRect(cgRect),
                layer: layer,
                alpha: alpha,
                isOnScreen: isOnScreen
            )
        }
    }

    private func focusedFrontmostWindow(
        runningAppsByPID: [Int32: (bundleID: String, appName: String)],
        log: LogContext
    ) -> WindowSnapshot? {
        guard let frontmostApp = NSWorkspace.shared.frontmostApplication,
              frontmostApp.processIdentifier != currentProcessPID else {
            return nil
        }

        let pid = frontmostApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        guard let focusedElement = copyElementAttribute(kAXFocusedWindowAttribute, from: appElement),
              let windowID = AXPrivateBridge.windowID(for: focusedElement),
              let position = copyCGPointAttribute(kAXPositionAttribute, from: focusedElement),
              let size = copyCGSizeAttribute(kAXSizeAttribute, from: focusedElement) else {
            log.debug("Frontmost application has no inspectable focused AX window")
            return nil
        }

        let appInfo = runningAppsByPID[pid]
        let bundleID = appInfo?.bundleID ?? frontmostApp.bundleIdentifier ?? ""
        let appName = appInfo?.appName ?? frontmostApp.localizedName ?? bundleID
        let title = copyStringAttribute(kAXTitleAttribute, from: focusedElement) ?? ""
        let isMinimized = copyBoolAttribute(kAXMinimizedAttribute, from: focusedElement) ?? false
        let isResizable = isAttributeSettable(kAXSizeAttribute, on: focusedElement)

        return WindowSnapshot(
            identity: WindowIdentity(
                windowID: windowID,
                pid: pid,
                bundleIdentifier: bundleID,
                appName: appName
            ),
            title: title,
            frame: QuartzRect(x: position.x, y: position.y, width: size.width, height: size.height),
            isMinimized: isMinimized,
            isResizable: isResizable,
            isOnScreen: !isMinimized,
            zOrderIndex: 0
        )
    }

    private func hydrateSnapshot(for candidate: WindowServerCandidate) -> WindowSnapshot? {
        let appElement = AXUIElementCreateApplication(candidate.ownerPID)
        let identity = WindowIdentity(
            windowID: candidate.windowID,
            pid: candidate.ownerPID,
            bundleIdentifier: candidate.bundleID,
            appName: candidate.appName
        )
        guard let element = findWindowElement(for: identity, in: appElement) else {
            return nil
        }

        let title = copyStringAttribute(kAXTitleAttribute, from: element) ?? candidate.title
        let isMinimized = copyBoolAttribute(kAXMinimizedAttribute, from: element) ?? false
        let isResizable = isAttributeSettable(kAXSizeAttribute, on: element)
        let frame: QuartzRect
        if let position = copyCGPointAttribute(kAXPositionAttribute, from: element),
           let size = copyCGSizeAttribute(kAXSizeAttribute, from: element) {
            frame = QuartzRect(x: position.x, y: position.y, width: size.width, height: size.height)
        } else {
            frame = candidate.bounds
        }

        return WindowSnapshot(
            identity: identity,
            title: title,
            frame: frame,
            isMinimized: isMinimized,
            isResizable: isResizable,
            isOnScreen: candidate.isOnScreen && !isMinimized,
            zOrderIndex: 0
        )
    }

    private func findWindowElement(for identity: WindowIdentity, in appElement: AXUIElement) -> AXUIElement? {
        for window in copyWindowElements(from: appElement) {
            if AXPrivateBridge.windowID(for: window) == identity.windowID {
                return window
            }
        }
        return nil
    }

    private func copyWindowElements(from appElement: AXUIElement) -> [AXUIElement] {
        var rawValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &rawValue)
        guard status == .success, let array = rawValue as? [AXUIElement] else {
            return []
        }
        return array
    }

    private func isStandardWindow(_ element: AXUIElement) -> Bool {
        let role = copyStringAttribute(kAXRoleAttribute, from: element)
        guard role == kAXWindowRole else { return false }
        if let subrole = copyStringAttribute(kAXSubroleAttribute, from: element) {
            return subrole == kAXStandardWindowSubrole
        }
        return true
    }

    private func copyElementAttribute(_ attribute: String, from element: AXUIElement) -> AXUIElement? {
        var rawValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &rawValue)
        guard status == .success, let rawValue else { return nil }
        guard CFGetTypeID(rawValue) == AXUIElementGetTypeID() else { return nil }
        return (rawValue as! AXUIElement)
    }

    private func copyStringAttribute(_ attribute: String, from element: AXUIElement) -> String? {
        var rawValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &rawValue)
        guard status == .success else { return nil }
        return rawValue as? String
    }

    private func copyBoolAttribute(_ attribute: String, from element: AXUIElement) -> Bool? {
        var rawValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &rawValue)
        guard status == .success else { return nil }
        if let boolValue = rawValue as? Bool {
            return boolValue
        }
        if let numberValue = rawValue as? NSNumber {
            return numberValue.boolValue
        }
        return nil
    }

    private func copyCGPointAttribute(_ attribute: String, from element: AXUIElement) -> CGPoint? {
        var rawValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &rawValue)
        guard status == .success, let rawValue else { return nil }
        guard CFGetTypeID(rawValue) == AXValueGetTypeID() else { return nil }
        let axValue = rawValue as! AXValue
        var point = CGPoint.zero
        guard AXValueGetValue(axValue, .cgPoint, &point) else { return nil }
        return point
    }

    private func copyCGSizeAttribute(_ attribute: String, from element: AXUIElement) -> CGSize? {
        var rawValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &rawValue)
        guard status == .success, let rawValue else { return nil }
        guard CFGetTypeID(rawValue) == AXValueGetTypeID() else { return nil }
        let axValue = rawValue as! AXValue
        var size = CGSize.zero
        guard AXValueGetValue(axValue, .cgSize, &size) else { return nil }
        return size
    }

    private func isAttributeSettable(_ attribute: String, on element: AXUIElement) -> Bool {
        var settable: DarwinBoolean = false
        let status = AXUIElementIsAttributeSettable(element, attribute as CFString, &settable)
        return status == .success && settable.boolValue
    }

    @discardableResult
    private func setCGSizeAttribute(_ size: CGSize, on element: AXUIElement) -> AXError {
        var mutableSize = size
        guard let axValue = AXValueCreate(.cgSize, &mutableSize) else {
            return .failure
        }
        return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, axValue)
    }

    @discardableResult
    private func setCGPointAttribute(_ point: CGPoint, on element: AXUIElement) -> AXError {
        var mutablePoint = point
        guard let axValue = AXValueCreate(.cgPoint, &mutablePoint) else {
            return .failure
        }
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, axValue)
    }
}
