import Foundation
import Testing
@testable import WindowManagerCore

@Suite("JSONConfigAndPresetStore Tests")
struct JSONConfigAndPresetStoreTests {
    private let log = LogContext(category: "JSONConfigAndPresetStoreTests")

    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("WindowManagerStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("Returns defaults when config.json and presets.json do not exist yet")
    func missingFilesReturnDefaults() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = JSONConfigAndPresetStore(baseDirectory: dir)
        #expect(try store.loadConfig(log: log) == AppConfig.default)
        #expect(try store.loadPresets(log: log).isEmpty)
    }

    @Test("Saves and reloads AppConfig with pretty-printed sorted keys JSON")
    func configRoundTripAndFormatting() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = JSONConfigAndPresetStore(baseDirectory: dir)
        var config = AppConfig.default
        config.windowGapPoints = 12.0
        config.swipeThresholdPoints = 32.0
        config.stageManagerStripWidthOverride = 200.0
        config.enableModifierWindowDrag = false
        config.enableDiagonalCornerQuarters = false

        try store.saveConfig(config, log: log)

        let rawJSON = try String(contentsOf: store.configFileURL, encoding: .utf8)
        #expect(rawJSON.contains("\n"))
        #expect(rawJSON.contains("\"enableDiagonalCornerQuarters\" : false"))
        #expect(rawJSON.contains("\"enableModifierWindowDrag\" : false"))
        #expect(rawJSON.contains("\"stageManagerStripWidthOverride\" : 200"))

        let loaded = try store.loadConfig(log: log)
        #expect(loaded == config)
    }

    @Test("Legacy config.json without enableModifierWindowDrag defaults to true")
    func legacyConfigDefaultsEnableModifierWindowDragToTrue() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = JSONConfigAndPresetStore(baseDirectory: dir)
        let legacyJSON = """
        {
          "enableDiagonalCornerQuarters" : true,
          "launchMissingAppsOnPresetRestore" : true,
          "respectStageManagerStrip" : true,
          "swipeThresholdPoints" : 28,
          "windowGapPoints" : 4
        }
        """
        try Data(legacyJSON.utf8).write(to: store.configFileURL)

        let loaded = try store.loadConfig(log: log)
        #expect(loaded.enableModifierWindowDrag == true)
        #expect(loaded.windowGapPoints == 4.0)
    }

    @Test("Saves and reloads WindowPresets sorted by slot with ISO-8601 timestamps")
    func presetsRoundTripAndSorting() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = JSONConfigAndPresetStore(baseDirectory: dir)
        let fixedDate = Date(timeIntervalSince1970: 1_796_383_800)

        let slot3 = WindowPreset(
            slot: 3,
            name: "Review",
            updatedAt: fixedDate,
            launchMissingApps: false,
            entries: []
        )
        let slot1 = WindowPreset(
            slot: 1,
            name: "Coding",
            updatedAt: fixedDate,
            launchMissingApps: true,
            entries: [
                PresetWindowEntry(
                    bundleIdentifier: "com.mitchellh.ghostty",
                    appName: "Ghostty",
                    windowTitleHint: "windowmanager — zsh",
                    windowIndexWithinApp: 0,
                    displayUUID: "DISPLAY-PRIMARY",
                    rawFrame: QuartzRect(x: 190, y: 38, width: 1020, height: 1042),
                    normalizedStageFrame: NormalizedRect(x: 0.0, y: 0.0, width: 0.6667, height: 1.0),
                    zOrderIndex: 0
                )
            ]
        )

        try store.savePresets([slot3, slot1], log: log)

        let rawJSON = try String(contentsOf: store.presetsFileURL, encoding: .utf8)
        #expect(rawJSON.contains("2026-12-04T"))

        let loaded = try store.loadPresets(log: log)
        #expect(loaded.map(\.slot) == [1, 3])
        #expect(loaded[0] == slot1)
        #expect(loaded[1] == slot3)
    }

    @Test("Throws decoding error on corrupted JSON instead of masking corruption")
    func corruptJSONThrows() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = JSONConfigAndPresetStore(baseDirectory: dir)
        try Data("{ invalid json".utf8).write(to: store.configFileURL)

        #expect(throws: Error.self) {
            _ = try store.loadConfig(log: log)
        }
    }
}
