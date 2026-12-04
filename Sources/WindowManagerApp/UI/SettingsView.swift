import SwiftUI
import WindowManagerCore

public struct SettingsView: View {
    @ObservedObject private var viewModel: MenuBarViewModel

    public init(viewModel: MenuBarViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                modifierChordsSection
                Divider()
                stageAndLayoutSection
                Divider()
                presetsBehaviorSection
                Divider()
                HStack {
                    Spacer()
                    Button("Reset to Defaults") {
                        viewModel.resetConfigToDefaults()
                    }
                    .controlSize(.small)
                }
            }
            .padding(14)
        }
        .frame(maxHeight: 380)
    }

    private var modifierChordsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Modifier Chords")
                .font(.subheadline.weight(.semibold))

            ForEach(WidthFraction.allCases, id: \.self) { fraction in
                HStack {
                    Text(label(for: fraction))
                        .font(.caption)
                    Spacer()
                    chordToggleGroup(for: fraction)
                }
            }
        }
    }

    private func chordToggleGroup(for fraction: WidthFraction) -> some View {
        let currentChord = viewModel.config.chord(for: fraction) ?? ModifierChord()
        return HStack(spacing: 4) {
            modifierToggle("⌃", isOn: currentChord.control) {
                var next = currentChord
                next.control.toggle()
                applyChord(next, for: fraction)
            }
            modifierToggle("⌥", isOn: currentChord.option) {
                var next = currentChord
                next.option.toggle()
                applyChord(next, for: fraction)
            }
            modifierToggle("⇧", isOn: currentChord.shift) {
                var next = currentChord
                next.shift.toggle()
                applyChord(next, for: fraction)
            }
            modifierToggle("⌘", isOn: currentChord.command) {
                var next = currentChord
                next.command.toggle()
                applyChord(next, for: fraction)
            }
        }
    }

    private func modifierToggle(_ symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol)
                .font(.caption.weight(.medium))
                .frame(width: 24, height: 22)
        }
        .buttonStyle(.plain)
        .background(
            isOn ? Color.accentColor.opacity(0.24) : Color.secondary.opacity(0.12),
            in: RoundedRectangle(cornerRadius: 5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(isOn ? Color.accentColor : Color.clear, lineWidth: 1)
        )
    }

    private var stageAndLayoutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Stage Manager & Snapping")
                .font(.subheadline.weight(.semibold))

            Toggle("Respect Stage Manager Strip", isOn: Binding(
                get: { viewModel.config.respectStageManagerStrip },
                set: { newValue in
                    var next = viewModel.config
                    next.respectStageManagerStrip = newValue
                    viewModel.updateConfig(next)
                }
            ))
            .font(.caption)

            Toggle("Custom Stage Strip Width Override", isOn: Binding(
                get: { viewModel.config.stageManagerStripWidthOverride != nil },
                set: { enabled in
                    var next = viewModel.config
                    next.stageManagerStripWidthOverride = enabled ? AppConfig.defaultStageManagerStripWidth : nil
                    viewModel.updateConfig(next)
                }
            ))
            .font(.caption)
            .disabled(!viewModel.config.respectStageManagerStrip)

            if let overrideWidth = viewModel.config.stageManagerStripWidthOverride {
                HStack {
                    Text("Strip Width: \(Int(overrideWidth)) pt")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { overrideWidth },
                            set: { newValue in
                                var next = viewModel.config
                                next.stageManagerStripWidthOverride = newValue.rounded()
                                viewModel.updateConfig(next)
                            }
                        ),
                        in: 120...280,
                        step: 5
                    )
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Window Gap")
                        .font(.caption)
                    Spacer()
                    Text("\(Int(viewModel.config.windowGapPoints)) pt")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { viewModel.config.windowGapPoints },
                        set: { newValue in
                            var next = viewModel.config
                            next.windowGapPoints = newValue.rounded()
                            viewModel.updateConfig(next)
                        }
                    ),
                    in: 0...24,
                    step: 2
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Swipe Threshold")
                        .font(.caption)
                    Spacer()
                    Text("\(Int(viewModel.config.swipeThresholdPoints)) pt")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { viewModel.config.swipeThresholdPoints },
                        set: { newValue in
                            var next = viewModel.config
                            next.swipeThresholdPoints = newValue.rounded()
                            viewModel.updateConfig(next)
                        }
                    ),
                    in: 12...72,
                    step: 2
                )
            }

            Toggle("Enable Modifier + Window Drag Tiling", isOn: Binding(
                get: { viewModel.config.enableModifierWindowDrag },
                set: { newValue in
                    var next = viewModel.config
                    next.enableModifierWindowDrag = newValue
                    viewModel.updateConfig(next)
                }
            ))
            .font(.caption)

            Toggle("Enable Diagonal Corner Quarters", isOn: Binding(
                get: { viewModel.config.enableDiagonalCornerQuarters },
                set: { newValue in
                    var next = viewModel.config
                    next.enableDiagonalCornerQuarters = newValue
                    viewModel.updateConfig(next)
                }
            ))
            .font(.caption)
        }
    }

    private var presetsBehaviorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Presets")
                .font(.subheadline.weight(.semibold))

            Toggle("Launch Missing Apps on Restore", isOn: Binding(
                get: { viewModel.config.launchMissingAppsOnPresetRestore },
                set: { newValue in
                    var next = viewModel.config
                    next.launchMissingAppsOnPresetRestore = newValue
                    viewModel.updateConfig(next)
                }
            ))
            .font(.caption)
        }
    }

    private func applyChord(_ chord: ModifierChord, for fraction: WidthFraction) {
        guard !chord.isEmpty else { return }
        var next = viewModel.config
        // Prevent silent collisions by skipping chords already assigned to another fraction.
        if let existingFraction = next.modifierBindings[chord], existingFraction != fraction {
            return
        }
        next.setChord(chord, for: fraction)
        viewModel.updateConfig(next)
    }

    private func label(for fraction: WidthFraction) -> String {
        switch fraction {
        case .twoThirds:
            return "Two-Thirds (2/3)"
        case .half:
            return "Half (1/2)"
        case .oneThird:
            return "One-Third (1/3)"
        case .oneFourth:
            return "One-Fourth (1/4)"
        }
    }
}
