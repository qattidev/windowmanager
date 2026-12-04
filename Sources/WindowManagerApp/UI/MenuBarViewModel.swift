import Foundation
import SwiftUI
import WindowManagerCore

public enum MenuBarTab: String, CaseIterable, Identifiable, Sendable {
    case presets = "Presets"
    case guide = "Guide"
    case settings = "Settings"

    public var id: String { rawValue }
}

@MainActor
public final class MenuBarViewModel: ObservableObject {
    public struct Actions {
        public var onGrantAccessibility: () -> Void
        public var onRefreshStatus: () -> Void
        public var onApplyPreset: (Int) -> Void
        public var onUpdatePreset: (Int) -> Void
        public var onSaveToNextSlot: () -> Void
        public var onRenamePreset: (Int, String) -> Void
        public var onDeletePreset: (Int) -> Void
        public var onUpdateConfig: (AppConfig) -> Void
        public var onQuit: () -> Void

        public init(
            onGrantAccessibility: @escaping () -> Void = {},
            onRefreshStatus: @escaping () -> Void = {},
            onApplyPreset: @escaping (Int) -> Void = { _ in },
            onUpdatePreset: @escaping (Int) -> Void = { _ in },
            onSaveToNextSlot: @escaping () -> Void = {},
            onRenamePreset: @escaping (Int, String) -> Void = { _, _ in },
            onDeletePreset: @escaping (Int) -> Void = { _ in },
            onUpdateConfig: @escaping (AppConfig) -> Void = { _ in },
            onQuit: @escaping () -> Void = {}
        ) {
            self.onGrantAccessibility = onGrantAccessibility
            self.onRefreshStatus = onRefreshStatus
            self.onApplyPreset = onApplyPreset
            self.onUpdatePreset = onUpdatePreset
            self.onSaveToNextSlot = onSaveToNextSlot
            self.onRenamePreset = onRenamePreset
            self.onDeletePreset = onDeletePreset
            self.onUpdateConfig = onUpdateConfig
            self.onQuit = onQuit
        }
    }

    @Published public var isAccessibilityTrusted: Bool
    @Published public var isStageManagerActive: Bool
    @Published public var presets: [WindowPreset]
    @Published public var config: AppConfig
    @Published public var selectedTab: MenuBarTab = .presets
    @Published public var statusMessage: String?
    @Published public var renamingSlot: Int?
    @Published public var renameDraft: String = ""

    public var actions: Actions

    public init(
        isAccessibilityTrusted: Bool = false,
        isStageManagerActive: Bool = false,
        presets: [WindowPreset] = [],
        config: AppConfig = .default,
        actions: Actions = Actions()
    ) {
        self.isAccessibilityTrusted = isAccessibilityTrusted
        self.isStageManagerActive = isStageManagerActive
        self.presets = presets
        self.config = config
        self.actions = actions
    }

    public var nextAvailableSlot: Int? {
        let usedSlots = Set(presets.map(\.slot))
        return (1...9).first(where: { !usedSlots.contains($0) })
    }

    public func preset(for slot: Int) -> WindowPreset? {
        presets.first(where: { $0.slot == slot })
    }

    public func grantAccessibility() {
        actions.onGrantAccessibility()
    }

    public func refreshStatus() {
        actions.onRefreshStatus()
    }

    public func applyPreset(slot: Int) {
        actions.onApplyPreset(slot)
    }

    public func updatePreset(slot: Int) {
        actions.onUpdatePreset(slot)
    }

    public func saveToNextSlot() {
        actions.onSaveToNextSlot()
    }

    public func beginRenaming(preset: WindowPreset) {
        renameDraft = preset.name
        renamingSlot = preset.slot
    }

    public func cancelRenaming() {
        renamingSlot = nil
    }

    public func commitRename(slot: Int) {
        actions.onRenamePreset(slot, renameDraft)
        renamingSlot = nil
    }

    public func renamePreset(slot: Int, newName: String) {
        actions.onRenamePreset(slot, newName)
    }

    public func deletePreset(slot: Int) {
        actions.onDeletePreset(slot)
    }

    public func updateConfig(_ updated: AppConfig) {
        config = updated
        actions.onUpdateConfig(updated)
    }

    public func resetConfigToDefaults() {
        updateConfig(.default)
    }

    public func quit() {
        actions.onQuit()
    }
}
