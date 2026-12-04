import Foundation
import Testing
@testable import WindowManagerCore

@Suite("PresetManager & WindowCandidateMatcher Tests")
struct PresetManagerTests {
    private let log = LogContext(category: "PresetManagerTests")

    private static let primaryDisplay = DisplayDescriptor(
        uuid: "PRIMARY-UUID",
        isPrimary: true,
        fullFrame: QuartzRect(x: 0, y: 0, width: 1720, height: 1080),
        visibleFrame: QuartzRect(x: 0, y: 38, width: 1720, height: 1042),
        dockEdge: .hiddenOrNone
    )

    private static let primaryStageBounds = QuartzRect(x: 190, y: 38, width: 1530, height: 1042)

    private static let externalDisplay = DisplayDescriptor(
        uuid: "EXTERNAL-UUID",
        isPrimary: false,
        fullFrame: QuartzRect(x: 1720, y: 0, width: 2560, height: 1440),
        visibleFrame: QuartzRect(x: 1720, y: 38, width: 2560, height: 1402),
        dockEdge: .hiddenOrNone
    )

    struct MatchScoringCase: Sendable {
        let name: String
        let entryTitle: String?
        let entryDisplay: String
        let entryAppIndex: Int
        let candidateTitle: String
        let candidateDisplay: String?
        let candidateAppIndex: Int?
        let expectedScore: Int
    }

    @Test("WindowCandidateMatcher scores exact title, substring, display, and app index deterministically", arguments: [
        MatchScoringCase(
            name: "Exact title + same display + same index",
            entryTitle: "Documentation",
            entryDisplay: "PRIMARY-UUID",
            entryAppIndex: 0,
            candidateTitle: "Documentation",
            candidateDisplay: "PRIMARY-UUID",
            candidateAppIndex: 0,
            expectedScore: 130
        ),
        MatchScoringCase(
            name: "Case-insensitive substring match + same display",
            entryTitle: "docs",
            entryDisplay: "PRIMARY-UUID",
            entryAppIndex: 0,
            candidateTitle: "Swift Docs — Safari",
            candidateDisplay: "PRIMARY-UUID",
            candidateAppIndex: 1,
            expectedScore: 70
        ),
        MatchScoringCase(
            name: "No title hint matches on display and index only",
            entryTitle: nil,
            entryDisplay: "PRIMARY-UUID",
            entryAppIndex: 1,
            candidateTitle: "Untitled",
            candidateDisplay: "PRIMARY-UUID",
            candidateAppIndex: 1,
            expectedScore: 30
        ),
        MatchScoringCase(
            name: "Different display and index with mismatched title scores zero",
            entryTitle: "Notes",
            entryDisplay: "EXTERNAL-UUID",
            entryAppIndex: 0,
            candidateTitle: "Mail",
            candidateDisplay: "PRIMARY-UUID",
            candidateAppIndex: 2,
            expectedScore: 0
        )
    ])
    func matcherScoring(_ testCase: MatchScoringCase) {
        let entry = PresetWindowEntry(
            bundleIdentifier: "com.apple.Safari",
            appName: "Safari",
            windowTitleHint: testCase.entryTitle,
            windowIndexWithinApp: testCase.entryAppIndex,
            displayUUID: testCase.entryDisplay,
            rawFrame: QuartzRect(x: 0, y: 0, width: 500, height: 500),
            normalizedStageFrame: NormalizedRect(x: 0, y: 0, width: 0.5, height: 1.0),
            zOrderIndex: 0
        )
        let candidate = WindowSnapshot(
            identity: WindowIdentity(windowID: 1, pid: 10, bundleIdentifier: "com.apple.Safari", appName: "Safari"),
            title: testCase.candidateTitle,
            frame: QuartzRect(x: 0, y: 0, width: 500, height: 500),
            isMinimized: false,
            isResizable: true,
            isOnScreen: true,
            zOrderIndex: 0
        )
        let score = WindowCandidateMatcher.computeScore(
            entry: entry,
            candidate: candidate,
            candidateDisplayUUID: testCase.candidateDisplay,
            candidateWindowIndexWithinApp: testCase.candidateAppIndex
        )
        #expect(score == testCase.expectedScore)
    }

    @Test("Saves preset with normalized Stage coordinates and preserves name when updating slot")
    func saveAndUpdatePreset() throws {
        let store = MockConfigAndPresetStore()
        let stageProvider = MockScreenAndStageProvider(
            displays: [Self.primaryDisplay],
            stageManagerActive: true,
            usableStageFramesByUUID: ["PRIMARY-UUID": Self.primaryStageBounds]
        )
        let ghostty = WindowSnapshot(
            identity: WindowIdentity(windowID: 10, pid: 100, bundleIdentifier: "com.mitchellh.ghostty", appName: "Ghostty"),
            title: "windowmanager — zsh",
            frame: QuartzRect(x: 190, y: 38, width: 1020, height: 1042),
            isMinimized: false,
            isResizable: true,
            isOnScreen: true,
            zOrderIndex: 0
        )
        let safari = WindowSnapshot(
            identity: WindowIdentity(windowID: 20, pid: 200, bundleIdentifier: "com.apple.Safari", appName: "Safari"),
            title: "Documentation",
            frame: QuartzRect(x: 1210, y: 38, width: 510, height: 1042),
            isMinimized: false,
            isResizable: true,
            isOnScreen: true,
            zOrderIndex: 1
        )
        let windowController = MockWindowController(windows: [ghostty, safari])
        let launcher = MockApplicationLauncher(runningBundles: ["com.mitchellh.ghostty", "com.apple.Safari"])
        let fixedTime = Date(timeIntervalSince1970: 1_796_383_800)

        let manager = PresetManager(
            store: store,
            windowController: windowController,
            stageProvider: stageProvider,
            appLauncher: launcher,
            now: { fixedTime }
        )

        let saved = try manager.saveOrUpdatePreset(slot: 1, customName: "Coding", config: .default, log: log)
        #expect(saved.slot == 1)
        #expect(saved.name == "Coding")
        #expect(saved.entries.count == 2)
        #expect(saved.entries[0].zOrderIndex == 0)
        #expect(saved.entries[1].zOrderIndex == 1)
        #expect(abs(saved.entries[0].normalizedStageFrame.width - (1020.0 / 1530.0)) < 0.0001)
        #expect(abs(saved.entries[1].normalizedStageFrame.x - (1020.0 / 1530.0)) < 0.0001)

        // Updating the same slot without a customName preserves "Coding".
        let updated = try manager.saveOrUpdatePreset(slot: 1, customName: nil, config: .default, log: log)
        #expect(updated.name == "Coding")
        #expect(store.presets.count == 1)
    }

    @Test("Disambiguates multiple windows of the same app and restores back-to-front with Stage-safe activation")
    func multiWindowSameAppAndZOrderRestore() async throws {
        let safariLeftEntry = PresetWindowEntry(
            bundleIdentifier: "com.apple.Safari",
            appName: "Safari",
            windowTitleHint: "Docs",
            windowIndexWithinApp: 0,
            displayUUID: "PRIMARY-UUID",
            rawFrame: QuartzRect(x: 190, y: 38, width: 765, height: 1042),
            normalizedStageFrame: NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0),
            zOrderIndex: 0
        )
        let safariRightEntry = PresetWindowEntry(
            bundleIdentifier: "com.apple.Safari",
            appName: "Safari",
            windowTitleHint: "Dashboard",
            windowIndexWithinApp: 1,
            displayUUID: "PRIMARY-UUID",
            rawFrame: QuartzRect(x: 955, y: 38, width: 765, height: 1042),
            normalizedStageFrame: NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 1.0),
            zOrderIndex: 1
        )
        let notesEntry = PresetWindowEntry(
            bundleIdentifier: "com.apple.Notes",
            appName: "Notes",
            windowTitleHint: "Scratchpad",
            windowIndexWithinApp: 0,
            displayUUID: "PRIMARY-UUID",
            rawFrame: QuartzRect(x: 700, y: 38, width: 510, height: 1042),
            normalizedStageFrame: NormalizedRect(x: 510.0 / 1530.0, y: 0.0, width: 510.0 / 1530.0, height: 1.0),
            zOrderIndex: 2
        )

        let preset = WindowPreset(
            slot: 2,
            name: "Research",
            entries: [safariLeftEntry, safariRightEntry, notesEntry]
        )

        // Live Safari windows are reversed relative to saved z-order; Notes is off-stage/minimized.
        let liveDashboard = WindowSnapshot(
            identity: WindowIdentity(windowID: 201, pid: 20, bundleIdentifier: "com.apple.Safari", appName: "Safari"),
            title: "Dashboard",
            frame: QuartzRect(x: 300, y: 100, width: 600, height: 600),
            isMinimized: false,
            isResizable: true,
            isOnScreen: true,
            zOrderIndex: 0
        )
        let liveDocs = WindowSnapshot(
            identity: WindowIdentity(windowID: 202, pid: 20, bundleIdentifier: "com.apple.Safari", appName: "Safari"),
            title: "Docs",
            frame: QuartzRect(x: 400, y: 120, width: 600, height: 600),
            isMinimized: false,
            isResizable: true,
            isOnScreen: true,
            zOrderIndex: 1
        )
        let liveNotesOffStage = WindowSnapshot(
            identity: WindowIdentity(windowID: 301, pid: 30, bundleIdentifier: "com.apple.Notes", appName: "Notes"),
            title: "Scratchpad",
            frame: QuartzRect(x: 100, y: 100, width: 400, height: 400),
            isMinimized: true,
            isResizable: true,
            isOnScreen: false,
            zOrderIndex: 2
        )

        let store = MockConfigAndPresetStore(presets: [preset])
        let stageProvider = MockScreenAndStageProvider(
            displays: [Self.primaryDisplay],
            stageManagerActive: true,
            usableStageFramesByUUID: ["PRIMARY-UUID": Self.primaryStageBounds]
        )
        let windowController = MockWindowController(windows: [liveDashboard, liveDocs, liveNotesOffStage])
        let launcher = MockApplicationLauncher(runningBundles: ["com.apple.Safari", "com.apple.Notes"])

        let manager = PresetManager(
            store: store,
            windowController: windowController,
            stageProvider: stageProvider,
            appLauncher: launcher
        )

        let report = try await manager.restorePreset(slot: 2, config: .default, log: log)
        #expect(report.restoredCount == 3)
        #expect(report.missingApps.isEmpty)
        #expect(report.unmatchedEntries == 0)
        #expect(report.offStageWarningCount == 1)

        // Back-to-front order: zOrder 2 (Notes 301) -> zOrder 1 (Dashboard 201) -> zOrder 0 (Docs 202).
        #expect(windowController.appliedFrames.map(\.window.windowID) == [301, 201, 202])
        #expect(windowController.appliedFrames[1].frame == QuartzRect(x: 955, y: 38, width: 765, height: 1042))
        #expect(windowController.appliedFrames[2].frame == QuartzRect(x: 190, y: 38, width: 765, height: 1042))

        // Stage-safe activation: Notes off-stage -> true, secondary on-stage Dashboard -> false, top Docs -> true.
        #expect(windowController.raisedWindows == [
            MockWindowController.RaisedWindow(window: liveNotesOffStage.identity, activateAppIfOffStage: true),
            MockWindowController.RaisedWindow(window: liveDashboard.identity, activateAppIfOffStage: false),
            MockWindowController.RaisedWindow(window: liveDocs.identity, activateAppIfOffStage: true)
        ])
    }

    @Test("Maps unplugged external monitor entry onto primary display via normalizedStageFrame")
    func unpluggedMonitorFallback() async throws {
        let externalEntry = PresetWindowEntry(
            bundleIdentifier: "com.mitchellh.ghostty",
            appName: "Ghostty",
            windowTitleHint: "shell",
            windowIndexWithinApp: 0,
            displayUUID: "EXTERNAL-UUID",
            rawFrame: QuartzRect(x: 1720, y: 38, width: 1280, height: 1402),
            normalizedStageFrame: NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0),
            zOrderIndex: 0
        )
        let preset = WindowPreset(slot: 4, name: "Dual", entries: [externalEntry])

        let liveGhostty = WindowSnapshot(
            identity: WindowIdentity(windowID: 55, pid: 55, bundleIdentifier: "com.mitchellh.ghostty", appName: "Ghostty"),
            title: "shell",
            frame: QuartzRect(x: 300, y: 200, width: 800, height: 600),
            isMinimized: false,
            isResizable: true,
            isOnScreen: true,
            zOrderIndex: 0
        )

        // External display is NOT connected; only primaryDisplay is present.
        let store = MockConfigAndPresetStore(presets: [preset])
        let stageProvider = MockScreenAndStageProvider(
            displays: [Self.primaryDisplay],
            stageManagerActive: true,
            usableStageFramesByUUID: ["PRIMARY-UUID": Self.primaryStageBounds]
        )
        let windowController = MockWindowController(windows: [liveGhostty])
        let launcher = MockApplicationLauncher(runningBundles: ["com.mitchellh.ghostty"])

        let manager = PresetManager(
            store: store,
            windowController: windowController,
            stageProvider: stageProvider,
            appLauncher: launcher
        )

        let report = try await manager.restorePreset(slot: 4, config: .default, log: log)
        #expect(report.restoredCount == 1)
        #expect(windowController.appliedFrames.first?.frame == QuartzRect(x: 190, y: 38, width: 765, height: 1042))
    }

    @Test("Launches missing apps on restore when enabled and reports failed launches")
    func launchesMissingAppsDeterministically() async throws {
        let ghosttyEntry = PresetWindowEntry(
            bundleIdentifier: "com.mitchellh.ghostty",
            appName: "Ghostty",
            windowTitleHint: nil,
            windowIndexWithinApp: 0,
            displayUUID: "PRIMARY-UUID",
            rawFrame: QuartzRect(x: 190, y: 38, width: 765, height: 1042),
            normalizedStageFrame: NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0),
            zOrderIndex: 0
        )
        let unavailableEntry = PresetWindowEntry(
            bundleIdentifier: "com.example.uninstalled",
            appName: "Uninstalled",
            windowTitleHint: nil,
            windowIndexWithinApp: 0,
            displayUUID: "PRIMARY-UUID",
            rawFrame: QuartzRect(x: 955, y: 38, width: 765, height: 1042),
            normalizedStageFrame: NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 1.0),
            zOrderIndex: 1
        )
        let preset = WindowPreset(
            slot: 5,
            name: "AutoLaunch",
            launchMissingApps: true,
            entries: [ghosttyEntry, unavailableEntry]
        )

        let store = MockConfigAndPresetStore(presets: [preset])
        let stageProvider = MockScreenAndStageProvider(
            displays: [Self.primaryDisplay],
            stageManagerActive: false,
            usableStageFramesByUUID: ["PRIMARY-UUID": Self.primaryStageBounds]
        )
        let windowController = MockWindowController(windows: [])
        let launcher = MockApplicationLauncher(
            runningBundles: [],
            launchResults: [
                "com.mitchellh.ghostty": true,
                "com.example.uninstalled": false
            ],
            onLaunch: { bundleID in
                if bundleID == "com.mitchellh.ghostty" {
                    windowController.windows = [
                        WindowSnapshot(
                            identity: WindowIdentity(
                                windowID: 901,
                                pid: 901,
                                bundleIdentifier: "com.mitchellh.ghostty",
                                appName: "Ghostty"
                            ),
                            title: "zsh",
                            frame: QuartzRect(x: 200, y: 100, width: 700, height: 500),
                            isMinimized: false,
                            isResizable: true,
                            isOnScreen: true,
                            zOrderIndex: 0
                        )
                    ]
                }
            }
        )

        let manager = PresetManager(
            store: store,
            windowController: windowController,
            stageProvider: stageProvider,
            appLauncher: launcher
        )

        let report = try await manager.restorePreset(slot: 5, config: .default, log: log)
        #expect(Set(launcher.launchedBundles) == Set(["com.mitchellh.ghostty", "com.example.uninstalled"]))
        #expect(report.restoredCount == 1)
        #expect(report.missingApps == ["com.example.uninstalled"])
        #expect(report.unmatchedEntries == 1)
    }
}
