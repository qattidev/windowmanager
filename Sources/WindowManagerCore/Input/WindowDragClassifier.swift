import Foundation

public enum MouseDragPhase: Equatable, Hashable, Sendable {
    case down
    case dragged
    case up
}

public struct MouseDragSample: Equatable, Sendable {
    public let phase: MouseDragPhase
    public let cursorPoint: QuartzPoint
    public let modifiers: ModifierChord

    public init(
        phase: MouseDragPhase,
        cursorPoint: QuartzPoint,
        modifiers: ModifierChord
    ) {
        self.phase = phase
        self.cursorPoint = cursorPoint
        self.modifiers = modifiers
    }
}

public struct WindowDragClassifier: Sendable {
    private static let minimumWindowOriginDelta: Double = 2.0
    private static let maximumWindowSizeDelta: Double = 2.0
    private static let maximumUnmovedCursorTravel: Double = 24.0

    private enum TrackingState: Sendable {
        case idle
        case pendingMouseDown(mouseDownPoint: QuartzPoint, lastCursorPoint: QuartzPoint)
        case awaitingWindowMovement(
            capturePoint: QuartzPoint,
            lastCursorPoint: QuartzPoint,
            initialWindow: WindowSnapshot
        )
        case confirmedWindowDrag(
            initialWindow: WindowSnapshot,
            lastCursorPoint: QuartzPoint,
            activeFraction: WidthFraction?,
            cancelledByEscape: Bool
        )
        case ignoredDrag
    }

    private var state: TrackingState = .idle

    public init() {}

    public var isSessionActive: Bool {
        if case .confirmedWindowDrag(_, _, let activeFraction, false) = state {
            return activeFraction != nil
        }
        return false
    }

    public var isTrackingMouseDown: Bool {
        if case .idle = state {
            return false
        }
        return true
    }

    public var isConfirmedWindowDrag: Bool {
        if case .confirmedWindowDrag = state {
            return true
        }
        return false
    }

    public mutating func processMouse(
        _ sample: MouseDragSample,
        config: AppConfig,
        windowQuery: DraggedWindowQuerying,
        log: LogContext = LogContext(category: "WindowDragClassifier")
    ) -> [GestureIntent] {
        guard config.enableModifierWindowDrag else {
            let wasActive = isSessionActive
            if sample.phase == .up || wasActive {
                state = .idle
            }
            return wasActive ? [.cancel] : []
        }

        switch sample.phase {
        case .down:
            let cleanupIntents: [GestureIntent] = isSessionActive ? [.cancel] : []
            if config.modifierBindings[sample.modifiers] != nil {
                if let candidate = windowQuery.windowCandidate(at: sample.cursorPoint, log: log) {
                    state = .awaitingWindowMovement(
                        capturePoint: sample.cursorPoint,
                        lastCursorPoint: sample.cursorPoint,
                        initialWindow: candidate
                    )
                } else {
                    state = .ignoredDrag
                }
            } else {
                // Defer WindowServer queries until the first drag event so normal clicks stay zero-overhead.
                state = .pendingMouseDown(
                    mouseDownPoint: sample.cursorPoint,
                    lastCursorPoint: sample.cursorPoint
                )
            }
            return cleanupIntents

        case .dragged:
            switch state {
            case .idle, .ignoredDrag:
                return []

            case .pendingMouseDown(let mouseDownPoint, _):
                guard let candidate = windowQuery.windowCandidate(at: mouseDownPoint, log: log) else {
                    state = .ignoredDrag
                    return []
                }
                state = .awaitingWindowMovement(
                    capturePoint: sample.cursorPoint,
                    lastCursorPoint: sample.cursorPoint,
                    initialWindow: candidate
                )
                guard let fraction = config.modifierBindings[sample.modifiers] else {
                    return []
                }
                return evaluateWindowMovement(
                    capturePoint: sample.cursorPoint,
                    cursorPoint: sample.cursorPoint,
                    initialWindow: candidate,
                    fraction: fraction,
                    windowQuery: windowQuery
                )

            case .awaitingWindowMovement(let capturePoint, _, let initialWindow):
                guard let fraction = config.modifierBindings[sample.modifiers] else {
                    state = .awaitingWindowMovement(
                        capturePoint: capturePoint,
                        lastCursorPoint: sample.cursorPoint,
                        initialWindow: initialWindow
                    )
                    return []
                }
                return evaluateWindowMovement(
                    capturePoint: capturePoint,
                    cursorPoint: sample.cursorPoint,
                    initialWindow: initialWindow,
                    fraction: fraction,
                    windowQuery: windowQuery
                )

            case .confirmedWindowDrag(let initialWindow, _, let activeFraction, let cancelledByEscape):
                guard !cancelledByEscape else {
                    state = .confirmedWindowDrag(
                        initialWindow: initialWindow,
                        lastCursorPoint: sample.cursorPoint,
                        activeFraction: nil,
                        cancelledByEscape: true
                    )
                    return []
                }

                if let newFraction = config.modifierBindings[sample.modifiers] {
                    state = .confirmedWindowDrag(
                        initialWindow: initialWindow,
                        lastCursorPoint: sample.cursorPoint,
                        activeFraction: newFraction,
                        cancelledByEscape: false
                    )
                    if activeFraction == nil {
                        return [
                            .beginDrag(
                                targetWindow: initialWindow,
                                cursorLocation: sample.cursorPoint,
                                fraction: newFraction
                            )
                        ]
                    }
                    return [
                        .updateDrag(
                            cursorLocation: sample.cursorPoint,
                            fraction: newFraction
                        )
                    ]
                }

                state = .confirmedWindowDrag(
                    initialWindow: initialWindow,
                    lastCursorPoint: sample.cursorPoint,
                    activeFraction: nil,
                    cancelledByEscape: false
                )
                return activeFraction != nil ? [.cancel] : []
            }

        case .up:
            let previousState = state
            state = .idle

            if case .confirmedWindowDrag(_, _, let activeFraction, false) = previousState,
               activeFraction != nil {
                if let commitFraction = config.modifierBindings[sample.modifiers] {
                    return [
                        .commitDrag(
                            cursorLocation: sample.cursorPoint,
                            fraction: commitFraction
                        )
                    ]
                }
                return [.cancel]
            }
            return []
        }
    }

    public mutating func handleModifiersChanged(
        _ modifiers: ModifierChord,
        cursorPoint: QuartzPoint?,
        config: AppConfig,
        windowQuery: DraggedWindowQuerying
    ) -> [GestureIntent] {
        guard config.enableModifierWindowDrag else {
            if isSessionActive {
                state = .idle
                return [.cancel]
            }
            return []
        }

        switch state {
        case .idle, .pendingMouseDown, .ignoredDrag:
            return []

        case .awaitingWindowMovement(let capturePoint, let lastCursor, let initialWindow):
            let cursor = cursorPoint ?? lastCursor
            guard let fraction = config.modifierBindings[modifiers] else {
                state = .awaitingWindowMovement(
                    capturePoint: capturePoint,
                    lastCursorPoint: cursor,
                    initialWindow: initialWindow
                )
                return []
            }
            return evaluateWindowMovement(
                capturePoint: capturePoint,
                cursorPoint: cursor,
                initialWindow: initialWindow,
                fraction: fraction,
                windowQuery: windowQuery
            )

        case .confirmedWindowDrag(let initialWindow, let lastCursor, let activeFraction, let cancelledByEscape):
            let cursor = cursorPoint ?? lastCursor
            guard !cancelledByEscape else {
                state = .confirmedWindowDrag(
                    initialWindow: initialWindow,
                    lastCursorPoint: cursor,
                    activeFraction: nil,
                    cancelledByEscape: true
                )
                return []
            }

            if let newFraction = config.modifierBindings[modifiers] {
                state = .confirmedWindowDrag(
                    initialWindow: initialWindow,
                    lastCursorPoint: cursor,
                    activeFraction: newFraction,
                    cancelledByEscape: false
                )
                if activeFraction == nil {
                    return [
                        .beginDrag(
                            targetWindow: initialWindow,
                            cursorLocation: cursor,
                            fraction: newFraction
                        )
                    ]
                }
                if newFraction != activeFraction {
                    return [
                        .updateDrag(
                            cursorLocation: cursor,
                            fraction: newFraction
                        )
                    ]
                }
                return []
            }

            state = .confirmedWindowDrag(
                initialWindow: initialWindow,
                lastCursorPoint: cursor,
                activeFraction: nil,
                cancelledByEscape: false
            )
            return activeFraction != nil ? [.cancel] : []
        }
    }

    public mutating func handleEscapeKey() -> GestureIntent? {
        guard case .confirmedWindowDrag(let initialWindow, let lastCursor, let activeFraction, false) = state,
              activeFraction != nil else {
            return nil
        }
        state = .confirmedWindowDrag(
            initialWindow: initialWindow,
            lastCursorPoint: lastCursor,
            activeFraction: nil,
            cancelledByEscape: true
        )
        return .cancel
    }

    public mutating func reset() {
        state = .idle
    }

    private mutating func evaluateWindowMovement(
        capturePoint: QuartzPoint,
        cursorPoint: QuartzPoint,
        initialWindow: WindowSnapshot,
        fraction: WidthFraction,
        windowQuery: DraggedWindowQuerying
    ) -> [GestureIntent] {
        guard let liveFrame = windowQuery.currentFrame(for: initialWindow.identity.windowID) else {
            state = .ignoredDrag
            return []
        }

        let widthDelta = abs(liveFrame.width - initialWindow.frame.width)
        let heightDelta = abs(liveFrame.height - initialWindow.frame.height)
        if widthDelta > Self.maximumWindowSizeDelta || heightDelta > Self.maximumWindowSizeDelta {
            // Window dimensions changed, indicating a manual edge/corner resize rather than a title-bar move.
            state = .ignoredDrag
            return []
        }

        let originDelta = hypot(liveFrame.x - initialWindow.frame.x, liveFrame.y - initialWindow.frame.y)
        if originDelta >= Self.minimumWindowOriginDelta {
            state = .confirmedWindowDrag(
                initialWindow: initialWindow,
                lastCursorPoint: cursorPoint,
                activeFraction: fraction,
                cancelledByEscape: false
            )
            return [
                .beginDrag(
                    targetWindow: initialWindow,
                    cursorLocation: cursorPoint,
                    fraction: fraction
                )
            ]
        }

        let cursorTravel = hypot(cursorPoint.x - capturePoint.x, cursorPoint.y - capturePoint.y)
        if cursorTravel >= Self.maximumUnmovedCursorTravel {
            // Cursor dragged without moving the window, indicating text selection, slider, or canvas drag.
            state = .ignoredDrag
            return []
        }

        state = .awaitingWindowMovement(
            capturePoint: capturePoint,
            lastCursorPoint: cursorPoint,
            initialWindow: initialWindow
        )
        return []
    }
}
