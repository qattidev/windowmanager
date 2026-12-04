import Foundation
import Testing
@testable import WindowManagerCore

@Suite("GestureCoordinator Integration Tests")
struct GestureCoordinatorTests {
    private static let primaryDisplay = DisplayDescriptor(
        uuid: "PRIMARY-UUID",
        isPrimary: true,
        fullFrame: QuartzRect(x: 0, y: 0, width: 1720, height: 1080),
        visibleFrame: QuartzRect(x: 0, y: 38, width: 1720, height: 1042),
        dockEdge: .hiddenOrNone
    )

    private static let primaryStageBounds = QuartzRect(x: 190, y: 38, width: 1530, height: 1042)

    private static let secondaryLeftDisplay = DisplayDescriptor(
        uuid: "LEFT-UUID",
        isPrimary: false,
        fullFrame: QuartzRect(x: -1440, y: 0, width: 1440, height: 900),
        visibleFrame: QuartzRect(x: -1440, y: 38, width: 1440, height: 862),
        dockEdge: .hiddenOrNone
    )

    private static let targetWindow = WindowSnapshot(
        identity: WindowIdentity(
            windowID: 42,
            pid: 420,
            bundleIdentifier: "com.mitchellh.ghostty",
            appName: "Ghostty"
        ),
        title: "windowmanager — zsh",
        frame: QuartzRect(x: 300, y: 120, width: 800, height: 600),
        isMinimized: false,
        isResizable: true,
        isOnScreen: true,
        zOrderIndex: 0
    )

    @Test("End-to-end swipe previews steered zones and commits final Stage-aware frame")
    @MainActor
    func swipePreviewSteerAndCommit() {
        let stageProvider = MockScreenAndStageProvider(
            displays: [Self.primaryDisplay],
            stageManagerActive: true,
            usableStageFramesByUUID: ["PRIMARY-UUID": Self.primaryStageBounds]
        )
        let windowController = MockWindowController(resolvedTargetWindow: Self.targetWindow)
        let historyStore = FrameHistoryStore()
        let overlay = MockOverlayPresenter()

        let coordinator = GestureCoordinator(
            windowController: windowController,
            stageProvider: stageProvider,
            calculator: StageFrameCalculator(),
            historyStore: historyStore,
            overlayPresenter: overlay,
            config: .default,
            log: LogContext(category: "GestureCoordinatorTests")
        )

        let cursor = QuartzPoint(x: 500, y: 300)
        coordinator.handle(.begin(cursorLocation: cursor, fraction: .twoThirds))
        #expect(historyStore.previousFrame(for: 42) == Self.targetWindow.frame)

        // Sub-threshold update keeps preview hidden.
        coordinator.handle(.update(cursorLocation: cursor, fraction: .twoThirds, direction: nil))
        #expect(!overlay.isVisible)

        // Initial swipe left previews Left 2/3.
        coordinator.handle(.update(cursorLocation: cursor, fraction: .twoThirds, direction: .left))
        #expect(overlay.isVisible)
        #expect(overlay.shownPreviews.last?.frame == QuartzRect(x: 190, y: 38, width: 1020, height: 1042))
        #expect(overlay.shownPreviews.last?.primaryScreenHeight == 1080)

        // Mid-swipe steering right previews Right 2/3.
        coordinator.handle(.update(cursorLocation: cursor, fraction: .twoThirds, direction: .right))
        #expect(overlay.shownPreviews.last?.frame == QuartzRect(x: 700, y: 38, width: 1020, height: 1042))

        // Commit hides overlay and applies Right 2/3.
        coordinator.handle(.commit(cursorLocation: cursor, fraction: .twoThirds, direction: .right))
        #expect(!overlay.isVisible)
        #expect(windowController.appliedFrames == [
            MockWindowController.AppliedFrame(
                window: Self.targetWindow.identity,
                frame: QuartzRect(x: 700, y: 38, width: 1020, height: 1042)
            )
        ])
    }

    @Test("Cancel hides preview without touching the target window")
    @MainActor
    func cancelDoesNotApplyFrame() {
        let stageProvider = MockScreenAndStageProvider(
            displays: [Self.primaryDisplay],
            usableStageFramesByUUID: ["PRIMARY-UUID": Self.primaryStageBounds]
        )
        let windowController = MockWindowController(resolvedTargetWindow: Self.targetWindow)
        let overlay = MockOverlayPresenter()

        let coordinator = GestureCoordinator(
            windowController: windowController,
            stageProvider: stageProvider,
            overlayPresenter: overlay,
            config: .default
        )

        let cursor = QuartzPoint(x: 500, y: 300)
        coordinator.handle(.begin(cursorLocation: cursor, fraction: .half))
        coordinator.handle(.update(cursorLocation: cursor, fraction: .half, direction: .left))
        #expect(overlay.isVisible)

        coordinator.handle(.cancel)
        #expect(!overlay.isVisible)
        #expect(windowController.appliedFrames.isEmpty)
    }

    @Test("One-third down swipe previews and restores pre-snap original frame from FrameHistoryStore")
    @MainActor
    func restorePreviousFrameWorkflow() {
        let stageProvider = MockScreenAndStageProvider(
            displays: [Self.primaryDisplay],
            usableStageFramesByUUID: ["PRIMARY-UUID": Self.primaryStageBounds]
        )
        let windowController = MockWindowController(resolvedTargetWindow: Self.targetWindow)
        let historyStore = FrameHistoryStore()
        let overlay = MockOverlayPresenter()

        let coordinator = GestureCoordinator(
            windowController: windowController,
            stageProvider: stageProvider,
            historyStore: historyStore,
            overlayPresenter: overlay,
            config: .default
        )

        let cursor = QuartzPoint(x: 500, y: 300)
        // First snap moves window to Left 1/2 while recording its original frame.
        coordinator.handle(.begin(cursorLocation: cursor, fraction: .half))
        coordinator.handle(.commit(cursorLocation: cursor, fraction: .half, direction: .left))
        #expect(windowController.appliedFrames.count == 1)

        // Update mock window frame to reflect the snapped position before restoring.
        windowController.resolvedTargetWindow = WindowSnapshot(
            identity: Self.targetWindow.identity,
            title: Self.targetWindow.title,
            frame: QuartzRect(x: 190, y: 38, width: 765, height: 1042),
            isMinimized: false,
            isResizable: true,
            isOnScreen: true,
            zOrderIndex: 0
        )

        coordinator.handle(.begin(cursorLocation: cursor, fraction: .oneThird))
        coordinator.handle(.update(cursorLocation: cursor, fraction: .oneThird, direction: .down))
        #expect(overlay.shownPreviews.last?.frame == Self.targetWindow.frame)

        coordinator.handle(.commit(cursorLocation: cursor, fraction: .oneThird, direction: .down))
        #expect(windowController.appliedFrames.last?.frame == Self.targetWindow.frame)
        #expect(historyStore.previousFrame(for: 42) == nil)
    }

    @Test("Snaps window on negative-X secondary display using primary display height for overlay conversion")
    @MainActor
    func multiMonitorSecondaryDisplaySnap() {
        let secondaryWindow = WindowSnapshot(
            identity: WindowIdentity(
                windowID: 88,
                pid: 880,
                bundleIdentifier: "com.apple.Safari",
                appName: "Safari"
            ),
            title: "Docs",
            frame: QuartzRect(x: -1200, y: 120, width: 800, height: 600),
            isMinimized: false,
            isResizable: true,
            isOnScreen: true,
            zOrderIndex: 0
        )

        let stageProvider = MockScreenAndStageProvider(
            displays: [Self.primaryDisplay, Self.secondaryLeftDisplay],
            stageManagerActive: false,
            usableStageFramesByUUID: [
                "PRIMARY-UUID": Self.primaryDisplay.visibleFrame,
                "LEFT-UUID": Self.secondaryLeftDisplay.visibleFrame
            ]
        )
        let windowController = MockWindowController(resolvedTargetWindow: secondaryWindow)
        let overlay = MockOverlayPresenter()

        let coordinator = GestureCoordinator(
            windowController: windowController,
            stageProvider: stageProvider,
            overlayPresenter: overlay,
            config: .default
        )

        let cursorOnLeftMonitor = QuartzPoint(x: -700, y: 400)
        coordinator.handle(.begin(cursorLocation: cursorOnLeftMonitor, fraction: .half))
        coordinator.handle(.update(cursorLocation: cursorOnLeftMonitor, fraction: .half, direction: .right))
        #expect(overlay.shownPreviews.last?.frame == QuartzRect(x: -720, y: 38, width: 720, height: 862))
        #expect(overlay.shownPreviews.last?.primaryScreenHeight == 1080)

        coordinator.handle(.commit(cursorLocation: cursorOnLeftMonitor, fraction: .half, direction: .right))
        #expect(windowController.appliedFrames.last?.frame == QuartzRect(x: -720, y: 38, width: 720, height: 862))
    }

    @Test("Window drag previews Left -> Center 1/3 -> Top-Center 100%, deduplicates within same zone, and commits Center 1/3")
    @MainActor
    func windowDragPreviewsAndCommitsCenterThird() {
        let stageProvider = MockScreenAndStageProvider(
            displays: [Self.primaryDisplay],
            stageManagerActive: true,
            usableStageFramesByUUID: ["PRIMARY-UUID": Self.primaryStageBounds]
        )
        let windowController = MockWindowController(resolvedTargetWindow: Self.targetWindow)
        let historyStore = FrameHistoryStore()
        let overlay = MockOverlayPresenter()

        let coordinator = GestureCoordinator(
            windowController: windowController,
            stageProvider: stageProvider,
            historyStore: historyStore,
            overlayPresenter: overlay,
            config: .default
        )

        // Begin drag on left third -> immediately shows Left 1/3 preview and records pre-drag frame.
        coordinator.handle(.beginDrag(
            targetWindow: Self.targetWindow,
            cursorLocation: QuartzPoint(x: 350, y: 400),
            fraction: .oneThird
        ))
        #expect(historyStore.previousFrame(for: 42) == Self.targetWindow.frame)
        #expect(overlay.shownPreviews.count == 1)
        #expect(overlay.shownPreviews.last?.frame == QuartzRect(x: 190, y: 38, width: 510, height: 1042))

        // Drag into Center 1/3 -> updates preview once, then deduplicates subsequent points in Center 1/3.
        coordinator.handle(.updateDrag(cursorLocation: QuartzPoint(x: 900, y: 400), fraction: .oneThird))
        coordinator.handle(.updateDrag(cursorLocation: QuartzPoint(x: 960, y: 420), fraction: .oneThird))
        #expect(overlay.shownPreviews.count == 2)
        #expect(overlay.shownPreviews.last?.frame == QuartzRect(x: 700, y: 38, width: 510, height: 1042))

        // Drag into small top-center hotspot -> previews 100% Full Stage.
        coordinator.handle(.updateDrag(cursorLocation: QuartzPoint(x: 955, y: 48), fraction: .oneThird))
        #expect(overlay.shownPreviews.count == 3)
        #expect(overlay.shownPreviews.last?.frame == Self.primaryStageBounds)

        // Return to Center 1/3 and commit.
        coordinator.handle(.commitDrag(cursorLocation: QuartzPoint(x: 955, y: 500), fraction: .oneThird))
        #expect(!overlay.isVisible)
        #expect(windowController.appliedFrames == [
            MockWindowController.AppliedFrame(
                window: Self.targetWindow.identity,
                frame: QuartzRect(x: 700, y: 38, width: 510, height: 1042)
            )
        ])
    }

    @Test("Window drag transitions seamlessly across monitors and commits Center 2/4 on secondary display")
    @MainActor
    func windowDragAcrossMonitorsCommitsCenterTwoFourths() {
        let stageProvider = MockScreenAndStageProvider(
            displays: [Self.primaryDisplay, Self.secondaryLeftDisplay],
            stageManagerActive: false,
            usableStageFramesByUUID: [
                "PRIMARY-UUID": Self.primaryDisplay.visibleFrame,
                "LEFT-UUID": Self.secondaryLeftDisplay.visibleFrame
            ]
        )
        let windowController = MockWindowController(resolvedTargetWindow: Self.targetWindow)
        let overlay = MockOverlayPresenter()

        let coordinator = GestureCoordinator(
            windowController: windowController,
            stageProvider: stageProvider,
            overlayPresenter: overlay,
            config: .default
        )

        // Start drag on primary display.
        coordinator.handle(.beginDrag(
            targetWindow: Self.targetWindow,
            cursorLocation: QuartzPoint(x: 860, y: 400),
            fraction: .half
        ))
        #expect(overlay.shownPreviews.last?.frame == QuartzRect(x: 430, y: 38, width: 860, height: 1042))

        // Drag onto negative-X secondary display center -> previews Center 2/4 on LEFT-UUID.
        coordinator.handle(.updateDrag(cursorLocation: QuartzPoint(x: -720, y: 400), fraction: .half))
        #expect(overlay.shownPreviews.last?.frame == QuartzRect(x: -1080, y: 38, width: 720, height: 862))
        #expect(overlay.shownPreviews.last?.primaryScreenHeight == 1080)

        coordinator.handle(.commitDrag(cursorLocation: QuartzPoint(x: -720, y: 400), fraction: .half))
        #expect(!overlay.isVisible)
        #expect(windowController.appliedFrames.last?.frame == QuartzRect(x: -1080, y: 38, width: 720, height: 862))
    }
}
