import AppKit
import Foundation
import SwiftUI
import WindowManagerCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let log = LogContext(category: "AppDelegate")

    private var store: JSONConfigAndPresetStore!
    private var stageProvider: MacStageMetricsProvider!
    private var windowController: AXWindowController!
    private var appLauncher: WorkspaceApplicationLauncher!
    private var historyStore: FrameHistoryStore!
    private var calculator: StageFrameCalculator!
    private var presetManager: PresetManager!
    private var overlayController: SnapPreviewOverlayController!
    private var hudController: HUDToastController!
    private var gestureCoordinator: GestureCoordinator!
    private var trackpadService: TrackpadEventTapService!
    private var hotkeyService: GlobalHotkeyService!
    private var viewModel: MenuBarViewModel!

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var permissionRetryTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private var currentConfig: AppConfig = .default

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)

        let startupLog = log.with(["operation": "startup"])
        store = JSONConfigAndPresetStore()
        stageProvider = MacStageMetricsProvider()
        windowController = AXWindowController()
        appLauncher = WorkspaceApplicationLauncher()
        historyStore = FrameHistoryStore()
        calculator = StageFrameCalculator()
        presetManager = PresetManager(
            store: store,
            windowController: windowController,
            stageProvider: stageProvider,
            appLauncher: appLauncher
        )
        overlayController = SnapPreviewOverlayController()
        hudController = HUDToastController()

        do {
            currentConfig = try store.loadConfig(log: startupLog)
        } catch {
            startupLog.error("Failed to load config.json; using defaults: \(error.localizedDescription)")
            currentConfig = .default
        }

        let initialPresets: [WindowPreset]
        do {
            initialPresets = try presetManager.loadPresets(log: startupLog)
        } catch {
            startupLog.error("Failed to load presets.json: \(error.localizedDescription)")
            initialPresets = []
        }

        gestureCoordinator = GestureCoordinator(
            windowController: windowController,
            stageProvider: stageProvider,
            calculator: calculator,
            historyStore: historyStore,
            overlayPresenter: overlayController,
            config: currentConfig,
            log: LogContext(category: "GestureCoordinator")
        )

        trackpadService = TrackpadEventTapService(
            config: currentConfig,
            log: LogContext(category: "TrackpadEventTapService")
        )
        trackpadService.onIntent = { [weak self] intent in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.gestureCoordinator.handle(intent)
                }
            } else {
                Task { @MainActor in
                    self?.gestureCoordinator.handle(intent)
                }
            }
        }

        hotkeyService = GlobalHotkeyService(log: LogContext(category: "GlobalHotkeyService"))
        hotkeyService.onAction = { [weak self] action in
            Task { @MainActor in
                self?.handleHotkeyAction(action)
            }
        }

        viewModel = MenuBarViewModel(
            isAccessibilityTrusted: windowController.isAccessibilityTrusted(),
            isStageManagerActive: stageProvider.isStageManagerActive(log: startupLog),
            presets: initialPresets,
            config: currentConfig,
            actions: makeViewModelActions()
        )

        setupStatusItemAndPopover()
        observeScreenParameterChanges()

        _ = hotkeyService.start(log: startupLog)
        attemptStartTrackpadTap(log: startupLog)

        let trusted = windowController.isAccessibilityTrusted()
        if !trusted || !trackpadService.isRunning {
            startPermissionRetryTimer()
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if !trusted {
                self.showPopover()
            } else {
                self.hudController.showToast(
                    title: "WindowManager Active",
                    subtitle: "Top bar ready • Hold chord + drag window or swipe"
                )
            }
        }

        startupLog.info("WindowManager v0 launched")
    }

    func applicationWillTerminate(_ notification: Notification) {
        let shutdownLog = log.with(["operation": "shutdown"])
        stopPermissionRetryTimer()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        trackpadService?.stop(log: shutdownLog)
        hotkeyService?.stop(log: shutdownLog)
        overlayController?.hidePreview()
    }

    private func setupStatusItemAndPopover() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.isVisible = true
        if let button = item.button {
            if let image = NSImage(
                systemSymbolName: "macwindow.on.rectangle",
                accessibilityDescription: "WindowManager"
            ) {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "WM"
            }
            button.toolTip = "WindowManager — Presets, Guide & Settings"
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        statusItem = item

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(viewModel: viewModel)
        )
        self.popover = popover
    }

    private func observeScreenParameterChanges() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleScreenParametersChanged()
            }
        }
    }

    private func handleScreenParametersChanged() {
        let screenLog = log.with(["operation": "screenParametersChanged"])
        stageProvider.invalidateScreenCache(log: screenLog)
        refreshStatus()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let popover, let button = statusItem?.button else { return }
        refreshStatus()
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func makeViewModelActions() -> MenuBarViewModel.Actions {
        MenuBarViewModel.Actions(
            onGrantAccessibility: { [weak self] in
                self?.requestAccessibilityAccess()
            },
            onRefreshStatus: { [weak self] in
                self?.refreshStatus()
            },
            onApplyPreset: { [weak self] slot in
                self?.applyPreset(slot: slot)
            },
            onUpdatePreset: { [weak self] slot in
                self?.saveOrUpdatePreset(slot: slot)
            },
            onSaveToNextSlot: { [weak self] in
                self?.savePresetToNextAvailableSlot()
            },
            onRenamePreset: { [weak self] slot, newName in
                self?.renamePreset(slot: slot, newName: newName)
            },
            onDeletePreset: { [weak self] slot in
                self?.deletePreset(slot: slot)
            },
            onUpdateConfig: { [weak self] updatedConfig in
                self?.applyUpdatedConfig(updatedConfig)
            },
            onQuit: {
                NSApplication.shared.terminate(nil)
            }
        )
    }

    private func requestAccessibilityAccess() {
        popover?.performClose(nil)
        windowController.promptForAccessibilityPermission()
        if !windowController.isAccessibilityTrusted() {
            startPermissionRetryTimer()
        } else {
            attemptStartTrackpadTap(log: log.with(["operation": "grantAccessibility"]))
        }
        refreshStatus()
    }

    private func startPermissionRetryTimer() {
        guard permissionRetryTimer == nil else { return }
        permissionRetryTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkAccessibilityAndStartTap()
            }
        }
    }

    private func stopPermissionRetryTimer() {
        permissionRetryTimer?.invalidate()
        permissionRetryTimer = nil
    }

    private func checkAccessibilityAndStartTap() {
        let trusted = windowController.isAccessibilityTrusted()
        viewModel.isAccessibilityTrusted = trusted
        guard trusted else { return }

        attemptStartTrackpadTap(log: log.with(["operation": "permissionRetry"]))
        if trackpadService.isRunning {
            stopPermissionRetryTimer()
        }
    }

    private func attemptStartTrackpadTap(log: LogContext) {
        guard windowController.isAccessibilityTrusted() else { return }
        _ = trackpadService.start(log: log)
    }

    private func refreshStatus() {
        let statusLog = log.with(["operation": "refreshStatus"])
        let trusted = windowController.isAccessibilityTrusted()
        viewModel.isAccessibilityTrusted = trusted
        viewModel.isStageManagerActive = stageProvider.isStageManagerActive(log: statusLog)
        if trusted && !trackpadService.isRunning {
            attemptStartTrackpadTap(log: statusLog)
            if trackpadService.isRunning {
                stopPermissionRetryTimer()
            }
        }
        if let presets = try? presetManager.loadPresets(log: statusLog) {
            viewModel.presets = presets
        }
    }

    private func handleHotkeyAction(_ action: HotkeyAction) {
        switch action {
        case .applyPreset(let slot):
            applyPreset(slot: slot)
        case .savePreset(let slot):
            saveOrUpdatePreset(slot: slot)
        }
    }

    private func savePresetToNextAvailableSlot() {
        let saveLog = log.with(["operation": "saveNextSlot"])
        do {
            guard let slot = try presetManager.nextAvailableSlot(log: saveLog) else {
                hudController.showToast(title: "All Preset Slots Full", subtitle: "Update or delete a slot 1–9")
                return
            }
            saveOrUpdatePreset(slot: slot)
        } catch {
            saveLog.error("Failed to determine next available preset slot: \(error.localizedDescription)")
            viewModel.statusMessage = error.localizedDescription
        }
    }

    private func saveOrUpdatePreset(slot: Int) {
        let saveLog = log.with(["operation": "savePreset", "slot": "\(slot)"])
        let existedBefore = viewModel.preset(for: slot) != nil
        do {
            let saved = try presetManager.saveOrUpdatePreset(
                slot: slot,
                customName: nil,
                config: currentConfig,
                log: saveLog
            )
            viewModel.presets = try presetManager.loadPresets(log: saveLog)
            viewModel.statusMessage = nil

            let verb = existedBefore ? "Updated" : "Saved"
            let count = saved.entries.count
            let windowLabel = count == 1 ? "1 window" : "\(count) windows"
            hudController.showToast(
                title: "\(saved.name) \(verb)",
                subtitle: "Slot \(slot) • \(windowLabel)"
            )
        } catch {
            saveLog.error("Failed to save preset: \(error.localizedDescription)")
            viewModel.statusMessage = error.localizedDescription
            hudController.showToast(title: "Save Failed", subtitle: error.localizedDescription)
        }
    }

    private func applyPreset(slot: Int) {
        popover?.performClose(nil)
        let applyLog = log.with(["operation": "applyPreset", "slot": "\(slot)"])
        let config = currentConfig
        let manager = presetManager!
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let report = try await manager.restorePreset(
                    slot: slot,
                    config: config,
                    log: applyLog
                )
                self.viewModel.statusMessage = nil
                let windowLabel = report.restoredCount == 1
                    ? "1 window"
                    : "\(report.restoredCount) windows"
                var subtitleParts = [windowLabel]
                if !report.missingApps.isEmpty {
                    subtitleParts.append("\(report.missingApps.count) missing app(s)")
                } else if report.unmatchedEntries > 0 {
                    subtitleParts.append("\(report.unmatchedEntries) unmatched")
                }
                self.hudController.showToast(
                    title: "\(report.presetName) Applied",
                    subtitle: subtitleParts.joined(separator: " • ")
                )
            } catch {
                applyLog.error("Failed to restore preset: \(error.localizedDescription)")
                self.viewModel.statusMessage = error.localizedDescription
                self.hudController.showToast(
                    title: "Preset \(slot) Unavailable",
                    subtitle: error.localizedDescription
                )
            }
        }
    }

    private func renamePreset(slot: Int, newName: String) {
        let renameLog = log.with(["operation": "renamePreset", "slot": "\(slot)"])
        do {
            _ = try presetManager.renamePreset(slot: slot, newName: newName, log: renameLog)
            viewModel.presets = try presetManager.loadPresets(log: renameLog)
            viewModel.statusMessage = nil
        } catch {
            renameLog.error("Failed to rename preset: \(error.localizedDescription)")
            viewModel.statusMessage = error.localizedDescription
        }
    }

    private func deletePreset(slot: Int) {
        let deleteLog = log.with(["operation": "deletePreset", "slot": "\(slot)"])
        do {
            try presetManager.deletePreset(slot: slot, log: deleteLog)
            viewModel.presets = try presetManager.loadPresets(log: deleteLog)
            viewModel.statusMessage = nil
        } catch {
            deleteLog.error("Failed to delete preset: \(error.localizedDescription)")
            viewModel.statusMessage = error.localizedDescription
        }
    }

    private func applyUpdatedConfig(_ updatedConfig: AppConfig) {
        let configLog = log.with(["operation": "updateConfig"])
        currentConfig = updatedConfig
        gestureCoordinator.updateConfig(updatedConfig)
        trackpadService.updateConfig(updatedConfig)
        do {
            try store.saveConfig(updatedConfig, log: configLog)
            viewModel.statusMessage = nil
        } catch {
            configLog.error("Failed to save config.json: \(error.localizedDescription)")
            viewModel.statusMessage = error.localizedDescription
        }
    }
}
