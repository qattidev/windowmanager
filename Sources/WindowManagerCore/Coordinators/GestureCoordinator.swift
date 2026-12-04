import Foundation

@MainActor
public final class GestureCoordinator {
    private struct ActiveSession {
        let targetWindow: WindowSnapshot
        var targetDisplay: DisplayDescriptor
        var usableStageBounds: QuartzRect
        var usableBoundsByDisplayUUID: [String: QuartzRect]
        let primaryScreenHeight: Double
        var lastPreviewFrame: QuartzRect?
        let log: LogContext
    }

    private let windowController: WindowControlling
    private let stageProvider: ScreenAndStageProviding
    private let calculator: StageFrameCalculator
    private let historyStore: FrameHistoryStore
    private let overlayPresenter: OverlayPresenting
    private let baseLog: LogContext
    private var config: AppConfig
    private var activeSession: ActiveSession?

    public init(
        windowController: WindowControlling,
        stageProvider: ScreenAndStageProviding,
        calculator: StageFrameCalculator = StageFrameCalculator(),
        historyStore: FrameHistoryStore = FrameHistoryStore(),
        overlayPresenter: OverlayPresenting,
        config: AppConfig = .default,
        log: LogContext = LogContext(category: "GestureCoordinator")
    ) {
        self.windowController = windowController
        self.stageProvider = stageProvider
        self.calculator = calculator
        self.historyStore = historyStore
        self.overlayPresenter = overlayPresenter
        self.config = config
        self.baseLog = log
    }

    public func updateConfig(_ newConfig: AppConfig) {
        config = newConfig
    }

    public func handle(_ intent: GestureIntent) {
        switch intent {
        case .begin(let cursorLocation, let fraction):
            handleBegin(cursorLocation: cursorLocation, fraction: fraction)

        case .update(_, let fraction, let direction):
            handleUpdate(fraction: fraction, direction: direction)

        case .commit(_, let fraction, let direction):
            handleCommit(fraction: fraction, direction: direction)

        case .beginDrag(let targetWindow, let cursorLocation, let fraction):
            handleBeginDrag(targetWindow: targetWindow, cursorLocation: cursorLocation, fraction: fraction)

        case .updateDrag(let cursorLocation, let fraction):
            handleUpdateDrag(cursorLocation: cursorLocation, fraction: fraction)

        case .commitDrag(let cursorLocation, let fraction):
            handleCommitDrag(cursorLocation: cursorLocation, fraction: fraction)

        case .cancel:
            handleCancel()
        }
    }

    private func handleBegin(cursorLocation: QuartzPoint, fraction: WidthFraction) {
        overlayPresenter.hidePreview()

        let beginLog = baseLog.with([
            "operation": "gestureBegin",
            "fraction": fraction.rawValue
        ])

        guard let targetWindow = windowController.resolveTargetWindow(at: cursorLocation, log: beginLog) else {
            activeSession = nil
            beginLog.debug("No target window resolved for gesture begin")
            return
        }

        guard let session = makeSession(
            targetWindow: targetWindow,
            cursorLocation: cursorLocation,
            operation: "gestureSnap",
            log: beginLog
        ) else {
            activeSession = nil
            return
        }

        activeSession = session
        session.log.debug("Started gesture session")
    }

    private func handleUpdate(fraction: WidthFraction, direction: SnapDirection?) {
        guard var session = activeSession else { return }
        guard let direction else {
            session.lastPreviewFrame = nil
            activeSession = session
            overlayPresenter.hidePreview()
            return
        }

        let result = calculator.calculate(
            fraction: fraction,
            direction: direction,
            usableBounds: session.usableStageBounds,
            currentWindowFrame: session.targetWindow.frame,
            windowGapPoints: config.windowGapPoints
        )

        switch result {
        case .frame(let rect):
            session.lastPreviewFrame = rect
            activeSession = session
            overlayPresenter.showPreview(
                frame: rect,
                primaryScreenHeight: session.primaryScreenHeight
            )

        case .restorePreviousFrame:
            if let previousFrame = historyStore.previousFrame(for: session.targetWindow.identity.windowID) {
                session.lastPreviewFrame = previousFrame
                activeSession = session
                overlayPresenter.showPreview(
                    frame: previousFrame,
                    primaryScreenHeight: session.primaryScreenHeight
                )
            } else {
                session.lastPreviewFrame = nil
                activeSession = session
                overlayPresenter.hidePreview()
            }
        }
    }

    private func handleCommit(fraction: WidthFraction, direction: SnapDirection) {
        overlayPresenter.hidePreview()

        guard let session = activeSession else { return }
        activeSession = nil

        let commitLog = session.log.with([
            "fraction": fraction.rawValue,
            "direction": direction.rawValue
        ])

        let result = calculator.calculate(
            fraction: fraction,
            direction: direction,
            usableBounds: session.usableStageBounds,
            currentWindowFrame: session.targetWindow.frame,
            windowGapPoints: config.windowGapPoints
        )

        switch result {
        case .frame(let targetFrame):
            let applied = windowController.applyFrame(
                targetFrame,
                to: session.targetWindow.identity,
                log: commitLog
            )
            commitLog.info("Committed snap applied=\(applied)")

        case .restorePreviousFrame:
            if let previousFrame = historyStore.consumePreviousFrame(for: session.targetWindow.identity.windowID) {
                let applied = windowController.applyFrame(
                    previousFrame,
                    to: session.targetWindow.identity,
                    log: commitLog
                )
                commitLog.info("Restored previous window frame applied=\(applied)")
            } else {
                commitLog.info("No previous frame recorded to restore")
            }
        }
    }

    private func handleBeginDrag(
        targetWindow: WindowSnapshot,
        cursorLocation: QuartzPoint,
        fraction: WidthFraction
    ) {
        overlayPresenter.hidePreview()

        let beginLog = baseLog.with([
            "operation": "windowDragBegin",
            "fraction": fraction.rawValue
        ])

        guard var session = makeSession(
            targetWindow: targetWindow,
            cursorLocation: cursorLocation,
            operation: "windowDragSnap",
            log: beginLog
        ) else {
            activeSession = nil
            return
        }

        let previewFrame = calculator.calculateDropFrame(
            fraction: fraction,
            cursorLocation: cursorLocation,
            usableBounds: session.usableStageBounds,
            windowGapPoints: config.windowGapPoints,
            enableCornerZones: config.enableDiagonalCornerQuarters
        )
        session.lastPreviewFrame = previewFrame
        activeSession = session
        overlayPresenter.showPreview(
            frame: previewFrame,
            primaryScreenHeight: session.primaryScreenHeight
        )
        session.log.debug("Started window drag snap session")
    }

    private func handleUpdateDrag(cursorLocation: QuartzPoint, fraction: WidthFraction) {
        guard var session = activeSession else { return }

        let usableBounds = resolveStageBounds(for: cursorLocation, session: &session)
        let previewFrame = calculator.calculateDropFrame(
            fraction: fraction,
            cursorLocation: cursorLocation,
            usableBounds: usableBounds,
            windowGapPoints: config.windowGapPoints,
            enableCornerZones: config.enableDiagonalCornerQuarters
        )

        // Skip redundant overlay animations while dragging within the same resolved drop zone.
        if session.lastPreviewFrame != previewFrame {
            session.lastPreviewFrame = previewFrame
            overlayPresenter.showPreview(
                frame: previewFrame,
                primaryScreenHeight: session.primaryScreenHeight
            )
        }
        activeSession = session
    }

    private func handleCommitDrag(cursorLocation: QuartzPoint, fraction: WidthFraction) {
        overlayPresenter.hidePreview()

        guard var session = activeSession else { return }
        activeSession = nil

        let usableBounds = resolveStageBounds(for: cursorLocation, session: &session)
        let dropZone = calculator.resolveDropZone(
            fraction: fraction,
            cursorLocation: cursorLocation,
            usableBounds: usableBounds,
            enableCornerZones: config.enableDiagonalCornerQuarters
        )
        let targetFrame = calculator.calculate(
            fraction: fraction,
            dropZone: dropZone,
            usableBounds: usableBounds,
            windowGapPoints: config.windowGapPoints
        )

        let commitLog = session.log.with([
            "fraction": fraction.rawValue,
            "displayUUID": session.targetDisplay.uuid
        ])
        let applied = windowController.applyFrame(
            targetFrame,
            to: session.targetWindow.identity,
            log: commitLog
        )
        commitLog.info("Committed drag snap applied=\(applied)")
    }

    private func handleCancel() {
        overlayPresenter.hidePreview()
        if let session = activeSession {
            session.log.debug("Cancelled gesture session without modifying window")
            activeSession = nil
        }
    }

    private func makeSession(
        targetWindow: WindowSnapshot,
        cursorLocation: QuartzPoint,
        operation: String,
        log: LogContext
    ) -> ActiveSession? {
        let displays = stageProvider.connectedDisplays(log: log)
        let targetDisplay = stageProvider.display(containing: cursorLocation, log: log)
            ?? stageProvider.display(forWindowFrame: targetWindow.frame, log: log)
            ?? displays.first(where: \.isPrimary)
            ?? displays.first

        guard let targetDisplay else {
            log.warning("No display found for gesture session")
            return nil
        }

        let primaryScreenHeight = (displays.first(where: \.isPrimary) ?? displays.first ?? targetDisplay)
            .fullFrame
            .height

        let sessionLog = baseLog.with([
            "operation": operation,
            "windowID": "\(targetWindow.identity.windowID)",
            "bundleID": targetWindow.identity.bundleIdentifier,
            "displayUUID": targetDisplay.uuid
        ])

        let usableStageBounds = stageProvider.usableStageFrame(
            for: targetDisplay,
            config: config,
            log: sessionLog
        )

        historyStore.recordOriginalFrameIfAbsent(
            targetWindow.frame,
            for: targetWindow.identity.windowID
        )

        return ActiveSession(
            targetWindow: targetWindow,
            targetDisplay: targetDisplay,
            usableStageBounds: usableStageBounds,
            usableBoundsByDisplayUUID: [targetDisplay.uuid: usableStageBounds],
            primaryScreenHeight: primaryScreenHeight,
            lastPreviewFrame: nil,
            log: sessionLog
        )
    }

    private func resolveStageBounds(
        for cursorLocation: QuartzPoint,
        session: inout ActiveSession
    ) -> QuartzRect {
        if session.targetDisplay.fullFrame.contains(cursorLocation) {
            return session.usableStageBounds
        }

        guard let hoveredDisplay = stageProvider.display(containing: cursorLocation, log: session.log) else {
            return session.usableStageBounds
        }

        if let cached = session.usableBoundsByDisplayUUID[hoveredDisplay.uuid] {
            session.targetDisplay = hoveredDisplay
            session.usableStageBounds = cached
            return cached
        }

        let bounds = stageProvider.usableStageFrame(
            for: hoveredDisplay,
            config: config,
            log: session.log
        )
        session.targetDisplay = hoveredDisplay
        session.usableStageBounds = bounds
        session.usableBoundsByDisplayUUID[hoveredDisplay.uuid] = bounds
        return bounds
    }
}
