import Foundation

public struct PresetWindowEntry: Codable, Equatable, Hashable, Sendable {
    public var bundleIdentifier: String
    public var appName: String
    public var windowTitleHint: String?
    public var windowIndexWithinApp: Int
    public var displayUUID: String
    public var rawFrame: QuartzRect
    public var normalizedStageFrame: NormalizedRect
    public var zOrderIndex: Int

    public init(
        bundleIdentifier: String,
        appName: String,
        windowTitleHint: String?,
        windowIndexWithinApp: Int,
        displayUUID: String,
        rawFrame: QuartzRect,
        normalizedStageFrame: NormalizedRect,
        zOrderIndex: Int
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.windowTitleHint = windowTitleHint
        self.windowIndexWithinApp = windowIndexWithinApp
        self.displayUUID = displayUUID
        self.rawFrame = rawFrame
        self.normalizedStageFrame = normalizedStageFrame
        self.zOrderIndex = zOrderIndex
    }
}

public struct WindowPreset: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var slot: Int
    public var name: String
    public var updatedAt: Date
    public var launchMissingApps: Bool?
    public var entries: [PresetWindowEntry]

    public var id: Int { slot }

    public init(
        slot: Int,
        name: String,
        updatedAt: Date = Date(),
        launchMissingApps: Bool? = nil,
        entries: [PresetWindowEntry]
    ) {
        self.slot = slot
        self.name = name
        self.updatedAt = updatedAt
        self.launchMissingApps = launchMissingApps
        self.entries = entries
    }
}

public struct PresetRestoreReport: Equatable, Sendable {
    public let slot: Int
    public let presetName: String
    public let restoredCount: Int
    public let missingApps: [String]
    public let unmatchedEntries: Int
    public let offStageWarningCount: Int

    public init(
        slot: Int = 0,
        presetName: String = "",
        restoredCount: Int,
        missingApps: [String],
        unmatchedEntries: Int,
        offStageWarningCount: Int
    ) {
        self.slot = slot
        self.presetName = presetName
        self.restoredCount = restoredCount
        self.missingApps = missingApps
        self.unmatchedEntries = unmatchedEntries
        self.offStageWarningCount = offStageWarningCount
    }
}
