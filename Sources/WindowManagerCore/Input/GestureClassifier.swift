import Foundation

public enum ScrollPhase: Equatable, Hashable, Sendable {
    case none
    case mayBegin
    case began
    case changed
    case ended
    case cancelled
}

public struct ScrollSample: Equatable, Sendable {
    public let phase: ScrollPhase
    public let momentumPhase: ScrollPhase
    public let rawDeltaX: Double
    public let rawDeltaY: Double
    public let isDirectionInvertedFromDevice: Bool
    public let modifiers: ModifierChord
    public let cursorPoint: QuartzPoint

    public init(
        phase: ScrollPhase,
        momentumPhase: ScrollPhase = .none,
        rawDeltaX: Double,
        rawDeltaY: Double,
        isDirectionInvertedFromDevice: Bool,
        modifiers: ModifierChord,
        cursorPoint: QuartzPoint
    ) {
        self.phase = phase
        self.momentumPhase = momentumPhase
        self.rawDeltaX = rawDeltaX
        self.rawDeltaY = rawDeltaY
        self.isDirectionInvertedFromDevice = isDirectionInvertedFromDevice
        self.modifiers = modifiers
        self.cursorPoint = cursorPoint
    }
}

public struct GestureClassifier: Sendable {
    private struct ActiveSession: Sendable {
        let originCursor: QuartzPoint
        var fraction: WidthFraction
        var sumDX: Double
        var sumDY: Double
        var lastDirection: SnapDirection?
    }

    private var activeSession: ActiveSession?

    public init() {}

    public var isSessionActive: Bool {
        activeSession != nil
    }

    public mutating func process(_ sample: ScrollSample, config: AppConfig) -> [GestureIntent] {
        // Reject trackpad inertia so post-release coasting never triggers an extra snap.
        guard sample.momentumPhase == .none else {
            return []
        }

        let directionSign: Double = sample.isDirectionInvertedFromDevice ? 1.0 : -1.0
        let fingerDX = sample.rawDeltaX * directionSign
        let fingerDY = sample.rawDeltaY * directionSign

        if activeSession == nil {
            guard sample.phase == .began || sample.phase == .changed else {
                return []
            }
            guard let fraction = config.modifierBindings[sample.modifiers] else {
                return []
            }

            var session = ActiveSession(
                originCursor: sample.cursorPoint,
                fraction: fraction,
                sumDX: fingerDX,
                sumDY: fingerDY,
                lastDirection: nil
            )
            let direction = Self.classifyDirection(
                dx: session.sumDX,
                dy: session.sumDY,
                threshold: config.swipeThresholdPoints,
                enableDiagonals: config.enableDiagonalCornerQuarters
            )
            session.lastDirection = direction
            activeSession = session

            var intents: [GestureIntent] = [
                .begin(cursorLocation: sample.cursorPoint, fraction: fraction)
            ]
            if fingerDX != 0 || fingerDY != 0 || direction != nil {
                intents.append(
                    .update(
                        cursorLocation: sample.cursorPoint,
                        fraction: fraction,
                        direction: direction
                    )
                )
            }
            return intents
        }

        guard var session = activeSession else {
            return []
        }

        switch sample.phase {
        case .cancelled:
            activeSession = nil
            return [.cancel]

        case .ended:
            session.sumDX += fingerDX
            session.sumDY += fingerDY
            let finalDirection = Self.classifyDirection(
                dx: session.sumDX,
                dy: session.sumDY,
                threshold: config.swipeThresholdPoints,
                enableDiagonals: config.enableDiagonalCornerQuarters
            )
            activeSession = nil
            if let finalDirection {
                return [
                    .commit(
                        cursorLocation: session.originCursor,
                        fraction: session.fraction,
                        direction: finalDirection
                    )
                ]
            }
            return [.cancel]

        case .began, .changed:
            if let updatedFraction = config.modifierBindings[sample.modifiers] {
                session.fraction = updatedFraction
            }
            session.sumDX += fingerDX
            session.sumDY += fingerDY
            let direction = Self.classifyDirection(
                dx: session.sumDX,
                dy: session.sumDY,
                threshold: config.swipeThresholdPoints,
                enableDiagonals: config.enableDiagonalCornerQuarters
            )
            session.lastDirection = direction
            activeSession = session
            return [
                .update(
                    cursorLocation: session.originCursor,
                    fraction: session.fraction,
                    direction: direction
                )
            ]

        case .none, .mayBegin:
            return []
        }
    }

    public mutating func handleEscapeKey() -> GestureIntent? {
        guard activeSession != nil else {
            return nil
        }
        activeSession = nil
        return .cancel
    }

    public mutating func handleModifiersChanged(
        _ modifiers: ModifierChord,
        config: AppConfig,
        cancelOnModifierRelease: Bool = false
    ) -> GestureIntent? {
        guard var session = activeSession else {
            return nil
        }
        if let updatedFraction = config.modifierBindings[modifiers] {
            if updatedFraction != session.fraction {
                session.fraction = updatedFraction
                activeSession = session
                return .update(
                    cursorLocation: session.originCursor,
                    fraction: session.fraction,
                    direction: session.lastDirection
                )
            }
            return nil
        }
        if cancelOnModifierRelease && modifiers.isEmpty {
            activeSession = nil
            return .cancel
        }
        return nil
    }

    public mutating func reset() {
        activeSession = nil
    }

    public static func classifyDirection(
        dx: Double,
        dy: Double,
        threshold: Double,
        enableDiagonals: Bool
    ) -> SnapDirection? {
        let distance = hypot(dx, dy)
        guard distance >= max(0.0, threshold) else {
            return nil
        }

        let degrees = atan2(dy, dx) * (180.0 / .pi)

        if enableDiagonals {
            if degrees >= 25.0 && degrees <= 65.0 {
                return .bottomRight
            }
            if degrees >= 115.0 && degrees <= 155.0 {
                return .bottomLeft
            }
            if degrees <= -25.0 && degrees >= -65.0 {
                return .topRight
            }
            if degrees <= -115.0 && degrees >= -155.0 {
                return .topLeft
            }
            if degrees > -25.0 && degrees < 25.0 {
                return .right
            }
            if degrees > 65.0 && degrees < 115.0 {
                return .down
            }
            if degrees > -115.0 && degrees < -65.0 {
                return .up
            }
            return .left
        }

        if degrees >= -45.0 && degrees < 45.0 {
            return .right
        }
        if degrees >= 45.0 && degrees < 135.0 {
            return .down
        }
        if degrees >= -135.0 && degrees < -45.0 {
            return .up
        }
        return .left
    }
}
