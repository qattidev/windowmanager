import Foundation

public struct AppConfig: Codable, Equatable, Sendable {
    public static let defaultStageManagerStripWidth: Double = 190.0

    public static let defaultModifierBindings: [ModifierChord: WidthFraction] = [
        .optionShift: .twoThirds,
        .controlOption: .half,
        .controlShift: .oneThird,
        .controlOptionShift: .oneFourth
    ]

    public var modifierBindings: [ModifierChord: WidthFraction]
    public var swipeThresholdPoints: Double
    public var enableModifierWindowDrag: Bool
    public var enableDiagonalCornerQuarters: Bool
    public var respectStageManagerStrip: Bool
    public var stageManagerStripWidthOverride: Double?
    public var windowGapPoints: Double
    public var launchMissingAppsOnPresetRestore: Bool

    public init(
        modifierBindings: [ModifierChord: WidthFraction] = AppConfig.defaultModifierBindings,
        swipeThresholdPoints: Double = 28.0,
        enableModifierWindowDrag: Bool = true,
        enableDiagonalCornerQuarters: Bool = true,
        respectStageManagerStrip: Bool = true,
        stageManagerStripWidthOverride: Double? = nil,
        windowGapPoints: Double = 0.0,
        launchMissingAppsOnPresetRestore: Bool = true
    ) {
        self.modifierBindings = modifierBindings
        self.swipeThresholdPoints = swipeThresholdPoints
        self.enableModifierWindowDrag = enableModifierWindowDrag
        self.enableDiagonalCornerQuarters = enableDiagonalCornerQuarters
        self.respectStageManagerStrip = respectStageManagerStrip
        self.stageManagerStripWidthOverride = stageManagerStripWidthOverride
        self.windowGapPoints = windowGapPoints
        self.launchMissingAppsOnPresetRestore = launchMissingAppsOnPresetRestore
    }

    public static let `default` = AppConfig()

    public func chord(for fraction: WidthFraction) -> ModifierChord? {
        modifierBindings.first(where: { $0.value == fraction })?.key
    }

    public mutating func setChord(_ chord: ModifierChord, for fraction: WidthFraction) {
        let existingKeys = modifierBindings.filter { $0.value == fraction }.map(\.key)
        for key in existingKeys {
            modifierBindings.removeValue(forKey: key)
        }
        if !chord.isEmpty {
            modifierBindings[chord] = fraction
        }
    }

    private struct BindingEntry: Codable {
        let chord: ModifierChord
        let fraction: WidthFraction
    }

    private enum CodingKeys: String, CodingKey {
        case modifierBindings
        case swipeThresholdPoints
        case enableModifierWindowDrag
        case enableDiagonalCornerQuarters
        case respectStageManagerStrip
        case stageManagerStripWidthOverride
        case windowGapPoints
        case launchMissingAppsOnPresetRestore
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let entries = try container.decodeIfPresent([BindingEntry].self, forKey: .modifierBindings) {
            var bindings: [ModifierChord: WidthFraction] = [:]
            for entry in entries {
                bindings[entry.chord] = entry.fraction
            }
            self.modifierBindings = bindings
        } else {
            self.modifierBindings = Self.defaultModifierBindings
        }
        self.swipeThresholdPoints = try container.decodeIfPresent(Double.self, forKey: .swipeThresholdPoints) ?? 28.0
        self.enableModifierWindowDrag = try container.decodeIfPresent(Bool.self, forKey: .enableModifierWindowDrag) ?? true
        self.enableDiagonalCornerQuarters = try container.decodeIfPresent(Bool.self, forKey: .enableDiagonalCornerQuarters) ?? true
        self.respectStageManagerStrip = try container.decodeIfPresent(Bool.self, forKey: .respectStageManagerStrip) ?? true
        self.stageManagerStripWidthOverride = try container.decodeIfPresent(Double.self, forKey: .stageManagerStripWidthOverride)
        self.windowGapPoints = try container.decodeIfPresent(Double.self, forKey: .windowGapPoints) ?? 0.0
        self.launchMissingAppsOnPresetRestore = try container.decodeIfPresent(Bool.self, forKey: .launchMissingAppsOnPresetRestore) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let fractionOrder = Dictionary(uniqueKeysWithValues: WidthFraction.allCases.enumerated().map { ($1, $0) })
        let entries = modifierBindings
            .map { BindingEntry(chord: $0.key, fraction: $0.value) }
            .sorted { lhs, rhs in
                let lhsOrder = fractionOrder[lhs.fraction] ?? Int.max
                let rhsOrder = fractionOrder[rhs.fraction] ?? Int.max
                if lhsOrder != rhsOrder {
                    return lhsOrder < rhsOrder
                }
                return lhs.chord.displaySymbols < rhs.chord.displaySymbols
            }
        try container.encode(entries, forKey: .modifierBindings)
        try container.encode(swipeThresholdPoints, forKey: .swipeThresholdPoints)
        try container.encode(enableModifierWindowDrag, forKey: .enableModifierWindowDrag)
        try container.encode(enableDiagonalCornerQuarters, forKey: .enableDiagonalCornerQuarters)
        try container.encode(respectStageManagerStrip, forKey: .respectStageManagerStrip)
        try container.encode(stageManagerStripWidthOverride, forKey: .stageManagerStripWidthOverride)
        try container.encode(windowGapPoints, forKey: .windowGapPoints)
        try container.encode(launchMissingAppsOnPresetRestore, forKey: .launchMissingAppsOnPresetRestore)
    }
}
