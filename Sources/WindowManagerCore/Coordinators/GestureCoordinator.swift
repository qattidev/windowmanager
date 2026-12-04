import Foundation

@MainActor
public final class GestureCoordinator {
    private struct ActiveSession {
        let targetWindow: WindowSnapshot
        let targetDisplay: DisplayDescriptor
        let usableStageBounds: QuartzRect
        let primaryScreenHeight: Double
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

        let displays = stageProvider.connectedDisplays(log: beginLog)
        let targetDisplay = stageProvider.display(containing: cursorLocation, log: beginLog)
            ?? stageProvider.display(forWindowFrame: targetWindow.frame, log: beginLog)
            ?? displays.first(where: \.isPrimary)
            ?? displays.first

        guard let targetDisplay else {
            activeSession = nil
            beginLog.warning("No display found for gesture session")
            return
        }

        let primaryScreenHeight = (displays.first(where: \.isPrimary) ?? displays.first ?? targetDisplay)
            .fullFrame
            .height

        let sessionLog = baseLog.with([
            "operation": "gestureSnap",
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

        activeSession = ActiveSession(
            targetWindow: targetWindow,
            targetDisplay: targetDisplay,
            usableStageBounds: usableStageBounds,
            primaryScreenHeight: primaryScreenHeight,
            log: sessionLog
        )
        sessionLog.debug("Started gesture session")
    }

    private func handleUpdate(fraction: WidthFraction, direction: SnapDirection?) {
        guard let session = activeSession else { return }
        guard let direction else {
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
            overlayPresenter.showPreview(
                frame: rect,
                primaryScreenHeight: session.primaryScreenHeight
            )

        case .restorePreviousFrame:
            if let previousFrame = historyStore.previousFrame(for: session.targetWindow.identity.windowID) {
                overlayPresenter.showPreview(
                    frame: previousFrame,
                    primaryScreenHeight: session.primaryScreenHeight
                )
            } else {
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

    private func handleCancel() {
        overlayPresenter.hidePreview()
        if let session = activeSession {
            session.log.debug("Cancelled gesture session without modifying window")
            activeSession = nil
        }
    }
}
