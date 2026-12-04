import SwiftUI
import WindowManagerCore

public struct MenuBarPopoverView: View {
    @ObservedObject private var viewModel: MenuBarViewModel
    @State private var renamingSlot: Int?
    @State private var renameDraft: String = ""

    public init(viewModel: MenuBarViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerSection
            Divider()

            if !viewModel.isAccessibilityTrusted {
                accessibilityBanner
                Divider()
            }

            if viewModel.selectedTab == .presets {
                presetsContent
            } else {
                SettingsView(viewModel: viewModel)
            }

            Divider()
            footerSection
        }
        .frame(width: 380)
        .onAppear {
            viewModel.refreshStatus()
        }
    }

    private var headerSection: some View {
        VStack(spacing: 8) {
            HStack {
                Label("WindowManager", systemImage: "macwindow.on.rectangle")
                    .font(.headline)
                Spacer()
                stageStatusBadge
            }

            Picker("Section", selection: $viewModel.selectedTab) {
                ForEach(MenuBarTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var stageStatusBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(viewModel.isStageManagerActive ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 7, height: 7)
            Text(viewModel.isStageManagerActive ? "Stage Manager On" : "Standard Desktop")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.secondary.opacity(0.12), in: Capsule())
    }

    private var accessibilityBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Accessibility Permission Required")
                        .font(.subheadline.weight(.semibold))
                    Text("Grant Accessibility access so WindowManager can snap windows and restore Stage presets.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Button("Grant Accessibility Access") {
                viewModel.grantAccessibility()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12))
    }

    private var presetsContent: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    viewModel.saveToNextSlot()
                } label: {
                    Label(
                        saveNextSlotTitle,
                        systemImage: "plus.rectangle.on.rectangle"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(!viewModel.isAccessibilityTrusted || viewModel.nextAvailableSlot == nil)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            if let message = viewModel.statusMessage, !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(1...9, id: \.self) { slot in
                        if let preset = viewModel.preset(for: slot) {
                            savedPresetRow(preset)
                        } else {
                            emptySlotRow(slot: slot)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
            .frame(maxHeight: 340)
        }
    }

    private var saveNextSlotTitle: String {
        if let next = viewModel.nextAvailableSlot {
            return "Save Current Layout to Slot \(next)"
        }
        return "All 9 Preset Slots Occupied"
    }

    @ViewBuilder
    private func savedPresetRow(_ preset: WindowPreset) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("\(preset.slot)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .frame(width: 22, height: 22)
                    .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 6))

                if renamingSlot == preset.slot {
                    TextField("Preset Name", text: $renameDraft)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                        .onSubmit {
                            commitRename(slot: preset.slot)
                        }
                    Button("Save") {
                        commitRename(slot: preset.slot)
                    }
                    .controlSize(.small)
                    Button("Cancel") {
                        renamingSlot = nil
                    }
                    .controlSize(.small)
                } else {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(preset.name)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Text(presetSummary(preset))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
            }

            if renamingSlot != preset.slot {
                HStack(spacing: 6) {
                    Button("Apply (⌥⇧\(preset.slot))") {
                        viewModel.applyPreset(slot: preset.slot)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!viewModel.isAccessibilityTrusted)

                    Button("Update (⌥⇧⌘\(preset.slot))") {
                        viewModel.updatePreset(slot: preset.slot)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!viewModel.isAccessibilityTrusted)

                    Spacer()

                    Button {
                        renameDraft = preset.name
                        renamingSlot = preset.slot
                    } label: {
                        Image(systemName: "pencil")
                    }
                    .buttonStyle(.borderless)
                    .help("Rename preset")

                    Button(role: .destructive) {
                        viewModel.deletePreset(slot: preset.slot)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help("Delete preset")
                }
            }
        }
        .padding(8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }

    private func emptySlotRow(slot: Int) -> some View {
        HStack(spacing: 8) {
            Text("\(slot)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))

            Text("Empty Slot")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Button("Save (⌥⇧⌘\(slot))") {
                viewModel.updatePreset(slot: slot)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .disabled(!viewModel.isAccessibilityTrusted)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
    }

    private var footerSection: some View {
        HStack {
            Text("Swipe: Hold chord + two-finger drag")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Quit") {
                viewModel.quit()
            }
            .buttonStyle(.borderless)
            .font(.caption)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func commitRename(slot: Int) {
        viewModel.renamePreset(slot: slot, newName: renameDraft)
        renamingSlot = nil
    }

    private func presetSummary(_ preset: WindowPreset) -> String {
        let count = preset.entries.count
        let countLabel = count == 1 ? "1 window" : "\(count) windows"
        var seen = Set<String>()
        let uniqueApps = preset.entries.compactMap { entry -> String? in
            guard !entry.appName.isEmpty, seen.insert(entry.appName).inserted else {
                return nil
            }
            return entry.appName
        }
        if uniqueApps.isEmpty {
            return countLabel
        }
        let appPreview = uniqueApps.prefix(3).joined(separator: ", ")
        let suffix = uniqueApps.count > 3 ? " +\(uniqueApps.count - 3)" : ""
        return "\(countLabel) • \(appPreview)\(suffix)"
    }
}
