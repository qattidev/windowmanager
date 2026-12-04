import AppKit
import SwiftUI
import WindowManagerCore

public struct MenuBarPopoverView: View {
    @ObservedObject private var viewModel: MenuBarViewModel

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

            switch viewModel.selectedTab {
            case .presets:
                presetsContent
            case .guide:
                guideContent
            case .settings:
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
                HStack(spacing: 7) {
                    appLogoImage
                    Text("WindowManager")
                        .font(.headline)
                }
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

    @ViewBuilder
    private var appLogoImage: some View {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let nsImage = NSImage(contentsOf: url) {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 20, height: 20)
        } else {
            Image(systemName: "macwindow.on.rectangle")
                .font(.headline)
        }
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

                if viewModel.renamingSlot == preset.slot {
                    TextField("Preset Name", text: $viewModel.renameDraft)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                        .onSubmit {
                            viewModel.commitRename(slot: preset.slot)
                        }
                    Button("Save") {
                        viewModel.commitRename(slot: preset.slot)
                    }
                    .controlSize(.small)
                    Button("Cancel") {
                        viewModel.cancelRenaming()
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

            if viewModel.renamingSlot != preset.slot {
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
                        viewModel.beginRenaming(preset: preset)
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

    private var guideContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Trackpad Swipe Snapping")
                        .font(.subheadline.weight(.semibold))
                    Text("Hold a modifier chord, place your cursor over any window, and swipe with two fingers. Steer mid-swipe to preview zones, then lift fingers to snap.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 4) {
                        guideShortcutRow(
                            chord: chordDisplay(for: .twoThirds),
                            title: "Two-Thirds (2/3)",
                            detail: "←/→ Side • ↑ Full • ↓ Center • Corners"
                        )
                        guideShortcutRow(
                            chord: chordDisplay(for: .half),
                            title: "Half (1/2)",
                            detail: "←/→ Side • ↑/↓ Top/Bottom • Corners"
                        )
                        guideShortcutRow(
                            chord: chordDisplay(for: .oneThird),
                            title: "One-Third (1/3)",
                            detail: "←/→ Side • ↑ Center 1/3 • ↓ Restore"
                        )
                        guideShortcutRow(
                            chord: chordDisplay(for: .oneFourth),
                            title: "One-Fourth (1/4)",
                            detail: "← Col 1↔2 • → Col 4↔3 • ↑ Full • ↓ Center 1/2"
                        )
                    }
                    .padding(.top, 2)
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Modifier + Window Drag Tiling")
                        .font(.subheadline.weight(.semibold))
                    Text("Drag any window by its title bar while holding a chord (or press the chord mid-drag) to preview screen spots, then release the mouse to tile.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 4) {
                        guideShortcutRow(
                            chord: chordDisplay(for: .twoThirds),
                            title: "Two-Thirds (2/3)",
                            detail: "Left 2/3 • Right 2/3 • Corners • Top-Center 100%"
                        )
                        guideShortcutRow(
                            chord: chordDisplay(for: .half),
                            title: "Half (1/2)",
                            detail: "Left 1/2 • Center 2/4 • Right 1/2 • Corners"
                        )
                        guideShortcutRow(
                            chord: chordDisplay(for: .oneThird),
                            title: "One-Third (1/3)",
                            detail: "Left 1/3 • Center 1/3 • Right 1/3 • Corners"
                        )
                        guideShortcutRow(
                            chord: chordDisplay(for: .oneFourth),
                            title: "One-Fourth (1/4)",
                            detail: "Cols 1–4 • Outer 1/4 Corners • Top-Center 100%"
                        )
                    }
                    .padding(.top, 2)
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Gesture Controls")
                        .font(.subheadline.weight(.semibold))
                    guideShortcutRow(
                        chord: "\(chordDisplay(for: .oneThird)) + ↓",
                        title: "Restore Original Frame",
                        detail: "Reverts window to pre-snap size"
                    )
                    guideShortcutRow(
                        chord: "Esc",
                        title: "Cancel Active Swipe",
                        detail: "Hides preview without moving window"
                    )
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Stage-Aware Presets (Slots 1–9)")
                        .font(.subheadline.weight(.semibold))
                    guideShortcutRow(
                        chord: "⌥⇧1–9",
                        title: "Apply Preset",
                        detail: "Restores layout across Stage & displays"
                    )
                    guideShortcutRow(
                        chord: "⌥⇧⌘1–9",
                        title: "Save / Update Preset",
                        detail: "Snapshots visible Stage windows"
                    )
                }
            }
            .padding(14)
        }
        .frame(maxHeight: 360)
    }

    private func guideShortcutRow(chord: String, title: String, detail: String) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(chord)
                .font(.caption.monospaced().weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .frame(minWidth: 68)
                .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 5))

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption.weight(.medium))
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private func chordDisplay(for fraction: WidthFraction) -> String {
        guard let chord = viewModel.config.chord(for: fraction), !chord.isEmpty else {
            return "Unbound"
        }
        return chord.displaySymbols
    }

    private var footerSection: some View {
        HStack {
            Text("Hold chord + drag window or two-finger swipe")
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
