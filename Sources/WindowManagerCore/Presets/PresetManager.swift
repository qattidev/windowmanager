import Foundation

public enum PresetError: Error, Equatable, Sendable, LocalizedError {
    case invalidSlot(Int)
    case presetNotFound(slot: Int)
    case noConnectedDisplays
    case noVisibleWindowsToCapture

    public var errorDescription: String? {
        switch self {
        case .invalidSlot(let slot):
            return "Preset slot \(slot) is out of range (must be 1...9)."
        case .presetNotFound(let slot):
            return "No preset is saved in slot \(slot)."
        case .noConnectedDisplays:
            return "No connected displays were detected."
        case .noVisibleWindowsToCapture:
            return "No visible standard windows were found to save."
        }
    }
}

public final class PresetManager: Sendable {
    public static let validSlotRange = 1...9

    private let store: ConfigAndPresetStoring
    private let windowController: WindowControlling
    private let stageProvider: ScreenAndStageProviding
    private let appLauncher: ApplicationLaunching
    private let matcher: WindowCandidateMatcher
    private let now: @Sendable () -> Date
    private let launchTimeoutSeconds: Double

    public init(
        store: ConfigAndPresetStoring,
        windowController: WindowControlling,
        stageProvider: ScreenAndStageProviding,
        appLauncher: ApplicationLaunching,
        matcher: WindowCandidateMatcher = WindowCandidateMatcher(),
        now: @escaping @Sendable () -> Date = { Date() },
        launchTimeoutSeconds: Double = 5.0
    ) {
        self.store = store
        self.windowController = windowController
        self.stageProvider = stageProvider
        self.appLauncher = appLauncher
        self.matcher = matcher
        self.now = now
        self.launchTimeoutSeconds = launchTimeoutSeconds
    }

    public func loadPresets(log: LogContext) throws -> [WindowPreset] {
        try store.loadPresets(log: log.with(["operation": "loadPresets"]))
    }

    public func nextAvailableSlot(log: LogContext) throws -> Int? {
        let existingSlots = Set(try loadPresets(log: log).map(\.slot))
        return Self.validSlotRange.first(where: { !existingSlots.contains($0) })
    }

    @discardableResult
    public func saveOrUpdatePreset(
        slot: Int,
        customName: String? = nil,
        config: AppConfig,
        log: LogContext
    ) throws -> WindowPreset {
        guard Self.validSlotRange.contains(slot) else {
            throw PresetError.invalidSlot(slot)
        }
        let scopedLog = log.with(["operation": "savePreset", "slot": "\(slot)"])

        let displays = stageProvider.connectedDisplays(log: scopedLog)
        guard let primaryDisplay = displays.first(where: \.isPrimary) ?? displays.first else {
            throw PresetError.noConnectedDisplays
        }

        let visibleWindows = windowController
            .listReorderableWindows(onScreenOnly: true, log: scopedLog)
            .sorted(by: { $0.zOrderIndex < $1.zOrderIndex })
        guard !visibleWindows.isEmpty else {
            throw PresetError.noVisibleWindowsToCapture
        }

        var perAppIndex: [String: Int] = [:]
        var entries: [PresetWindowEntry] = []

        for (zOrder, snapshot) in visibleWindows.enumerated() {
            let display = stageProvider.display(forWindowFrame: snapshot.frame, log: scopedLog)
                ?? primaryDisplay
            let usableStage = stageProvider.usableStageFrame(
                for: display,
                config: config,
                log: scopedLog
            )
            let normalized = NormalizedRect.from(frame: snapshot.frame, within: usableStage)
            let bundleID = snapshot.identity.bundleIdentifier
            let appIndex = perAppIndex[bundleID, default: 0]
            perAppIndex[bundleID] = appIndex + 1

            entries.append(
                PresetWindowEntry(
                    bundleIdentifier: bundleID,
                    appName: snapshot.identity.appName,
                    windowTitleHint: snapshot.title.isEmpty ? nil : snapshot.title,
                    windowIndexWithinApp: appIndex,
                    displayUUID: display.uuid,
                    rawFrame: snapshot.frame,
                    normalizedStageFrame: normalized,
                    zOrderIndex: zOrder
                )
            )
        }

        var presets = try store.loadPresets(log: scopedLog)
        let existing = presets.first(where: { $0.slot == slot })
        let resolvedName: String
        if let customName, !customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            resolvedName = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let existing {
            resolvedName = existing.name
        } else {
            resolvedName = "Preset \(slot)"
        }

        let updatedPreset = WindowPreset(
            slot: slot,
            name: resolvedName,
            updatedAt: now(),
            launchMissingApps: existing?.launchMissingApps,
            entries: entries
        )

        presets.removeAll(where: { $0.slot == slot })
        presets.append(updatedPreset)
        presets.sort(by: { $0.slot < $1.slot })
        try store.savePresets(presets, log: scopedLog)

        scopedLog.info("Saved preset '\(resolvedName)' with \(entries.count) window(s)")
        return updatedPreset
    }

    @discardableResult
    public func renamePreset(
        slot: Int,
        newName: String,
        log: LogContext
    ) throws -> WindowPreset {
        guard Self.validSlotRange.contains(slot) else {
            throw PresetError.invalidSlot(slot)
        }
        let scopedLog = log.with(["operation": "renamePreset", "slot": "\(slot)"])
        var presets = try store.loadPresets(log: scopedLog)
        guard let index = presets.firstIndex(where: { $0.slot == slot }) else {
            throw PresetError.presetNotFound(slot: slot)
        }

        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        presets[index].name = trimmed.isEmpty ? "Preset \(slot)" : trimmed
        presets[index].updatedAt = now()
        try store.savePresets(presets, log: scopedLog)

        scopedLog.info("Renamed preset to '\(presets[index].name)'")
        return presets[index]
    }

    public func deletePreset(slot: Int, log: LogContext) throws {
        guard Self.validSlotRange.contains(slot) else {
            throw PresetError.invalidSlot(slot)
        }
        let scopedLog = log.with(["operation": "deletePreset", "slot": "\(slot)"])
        var presets = try store.loadPresets(log: scopedLog)
        guard presets.contains(where: { $0.slot == slot }) else {
            throw PresetError.presetNotFound(slot: slot)
        }
        presets.removeAll(where: { $0.slot == slot })
        try store.savePresets(presets, log: scopedLog)
        scopedLog.info("Deleted preset")
    }

    public func restorePreset(
        slot: Int,
        config: AppConfig,
        log: LogContext
    ) async throws -> PresetRestoreReport {
        guard Self.validSlotRange.contains(slot) else {
            throw PresetError.invalidSlot(slot)
        }
        let scopedLog = log.with(["operation": "restorePreset", "slot": "\(slot)"])

        let presets = try store.loadPresets(log: scopedLog)
        guard let preset = presets.first(where: { $0.slot == slot }) else {
            throw PresetError.presetNotFound(slot: slot)
        }

        let displays = stageProvider.connectedDisplays(log: scopedLog)
        guard let primaryDisplay = displays.first(where: \.isPrimary) ?? displays.first else {
            throw PresetError.noConnectedDisplays
        }
        let displaysByUUID = Dictionary(uniqueKeysWithValues: displays.map { ($0.uuid, $0) })

        let shouldLaunchMissing = preset.launchMissingApps ?? config.launchMissingAppsOnPresetRestore
        let requiredBundles = Array(Set(preset.entries.map(\.bundleIdentifier))).sorted()
        let runningBundles = appLauncher.runningBundleIdentifiers()
        let notRunning = requiredBundles.filter { !runningBundles.contains($0) }

        var missingApps: [String] = []
        if shouldLaunchMissing && !notRunning.isEmpty {
            let launcher = self.appLauncher
            let timeout = self.launchTimeoutSeconds
            await withTaskGroup(of: (String, Bool).self) { group in
                for bundleID in notRunning {
                    group.addTask {
                        let launched = await launcher.launchApplicationIfNeeded(
                            bundleIdentifier: bundleID,
                            timeoutSeconds: timeout,
                            log: scopedLog
                        )
                        return (bundleID, launched)
                    }
                }
                for await (bundleID, launched) in group where !launched {
                    missingApps.append(bundleID)
                }
            }
            missingApps.sort()
        } else if !shouldLaunchMissing {
            missingApps = notRunning
        }

        let liveWindows = windowController.listReorderableWindows(
            onScreenOnly: false,
            log: scopedLog
        )
        var candidateDisplayUUIDs: [UInt32: String] = [:]
        for window in liveWindows {
            if let display = stageProvider.display(forWindowFrame: window.frame, log: scopedLog) {
                candidateDisplayUUIDs[window.identity.windowID] = display.uuid
            }
        }

        let matchResult = matcher.match(
            entries: preset.entries,
            candidates: liveWindows,
            candidateDisplayUUIDs: candidateDisplayUUIDs
        )

        // Apply back-to-front so the saved zOrderIndex == 0 window finishes raised on top.
        let orderedMatches = matchResult.matches.sorted { lhs, rhs in
            lhs.entry.zOrderIndex > rhs.entry.zOrderIndex
        }
        let topmostZOrder = orderedMatches.map(\.entry.zOrderIndex).min()
        let stageManagerActive = stageProvider.isStageManagerActive(log: scopedLog)

        var restoredCount = 0
        var offStageWarningCount = 0

        for match in orderedMatches {
            let targetDisplay: DisplayDescriptor
            if let connectedSavedDisplay = displaysByUUID[match.entry.displayUUID] {
                targetDisplay = connectedSavedDisplay
            } else {
                // Fall back to the primary display via normalized coordinates when an external monitor is unplugged.
                targetDisplay = primaryDisplay
                scopedLog.with([
                    "bundleID": match.entry.bundleIdentifier,
                    "missingDisplayUUID": match.entry.displayUUID,
                    "fallbackDisplayUUID": primaryDisplay.uuid
                ]).info("Saved display unplugged; mapping normalized frame onto primary display")
            }

            let entryLog = scopedLog.with([
                "windowID": "\(match.snapshot.identity.windowID)",
                "bundleID": match.snapshot.identity.bundleIdentifier,
                "displayUUID": targetDisplay.uuid
            ])

            let usableStage = stageProvider.usableStageFrame(
                for: targetDisplay,
                config: config,
                log: entryLog
            )
            let destinationFrame = match.entry.normalizedStageFrame.resolve(within: usableStage)
            let applied = windowController.applyFrame(
                destinationFrame,
                to: match.snapshot.identity,
                log: entryLog
            )
            if applied {
                restoredCount += 1
            }

            let isOffStage = !match.snapshot.isOnScreen
            if isOffStage && stageManagerActive {
                offStageWarningCount += 1
            }

            let isTopmostWindow = match.entry.zOrderIndex == topmostZOrder
            let shouldActivateApp = isOffStage || isTopmostWindow
            windowController.raiseAndFocus(
                match.snapshot.identity,
                activateAppIfOffStage: shouldActivateApp,
                log: entryLog
            )
        }

        let report = PresetRestoreReport(
            slot: slot,
            presetName: preset.name,
            restoredCount: restoredCount,
            missingApps: missingApps,
            unmatchedEntries: matchResult.unmatchedEntries.count,
            offStageWarningCount: offStageWarningCount
        )
        scopedLog.info(
            "Restored preset '\(preset.name)' restored=\(restoredCount) unmatched=\(report.unmatchedEntries) missingApps=\(missingApps.count)"
        )
        return report
    }
}
