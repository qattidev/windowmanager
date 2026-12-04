import Foundation
import Testing
@testable import WindowManagerCore

@Suite("GestureClassifier Tests")
struct GestureClassifierTests {
    private static let cursor = QuartzPoint(x: 640, y: 400)

    struct DirectionCase: Sendable {
        let name: String
        let rawDX: Double
        let rawDY: Double
        let naturalScrolling: Bool
        let enableDiagonals: Bool
        let expected: SnapDirection
    }

    @Test("Normalizes Natural Scrolling ON vs OFF and classifies cardinal and diagonal directions", arguments: [
        // Natural Scrolling ON (raw deltas match physical finger movement)
        DirectionCase(name: "Right (Natural ON)", rawDX: 40, rawDY: 0, naturalScrolling: true, enableDiagonals: true, expected: .right),
        DirectionCase(name: "Left (Natural ON)", rawDX: -40, rawDY: 0, naturalScrolling: true, enableDiagonals: true, expected: .left),
        DirectionCase(name: "Down (Natural ON)", rawDX: 0, rawDY: 40, naturalScrolling: true, enableDiagonals: true, expected: .down),
        DirectionCase(name: "Up (Natural ON)", rawDX: 0, rawDY: -40, naturalScrolling: true, enableDiagonals: true, expected: .up),

        // Natural Scrolling OFF (raw deltas are inverted from physical finger movement)
        DirectionCase(name: "Right (Natural OFF)", rawDX: -40, rawDY: 0, naturalScrolling: false, enableDiagonals: true, expected: .right),
        DirectionCase(name: "Left (Natural OFF)", rawDX: 40, rawDY: 0, naturalScrolling: false, enableDiagonals: true, expected: .left),
        DirectionCase(name: "Down (Natural OFF)", rawDX: 0, rawDY: -40, naturalScrolling: false, enableDiagonals: true, expected: .down),
        DirectionCase(name: "Up (Natural OFF)", rawDX: 0, rawDY: 40, naturalScrolling: false, enableDiagonals: true, expected: .up),

        // Diagonals (Natural ON)
        DirectionCase(name: "Top-Left diagonal", rawDX: -35, rawDY: -35, naturalScrolling: true, enableDiagonals: true, expected: .topLeft),
        DirectionCase(name: "Top-Right diagonal", rawDX: 35, rawDY: -35, naturalScrolling: true, enableDiagonals: true, expected: .topRight),
        DirectionCase(name: "Bottom-Left diagonal", rawDX: -35, rawDY: 35, naturalScrolling: true, enableDiagonals: true, expected: .bottomLeft),
        DirectionCase(name: "Bottom-Right diagonal", rawDX: 35, rawDY: 35, naturalScrolling: true, enableDiagonals: true, expected: .bottomRight),

        // Diagonals disabled collapses 45-degree angles to cardinal directions
        DirectionCase(name: "Diagonal disabled resolves 40 deg to right", rawDX: 40, rawDY: 30, naturalScrolling: true, enableDiagonals: false, expected: .right),
        DirectionCase(name: "Diagonal disabled resolves 55 deg to down", rawDX: 25, rawDY: 40, naturalScrolling: true, enableDiagonals: false, expected: .down)
    ])
    func naturalScrollingAndDirections(_ testCase: DirectionCase) {
        var config = AppConfig.default
        config.enableDiagonalCornerQuarters = testCase.enableDiagonals

        var classifier = GestureClassifier()
        let beginIntents = classifier.process(
            ScrollSample(
                phase: .began,
                rawDeltaX: 0,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: testCase.naturalScrolling,
                modifiers: .optionShift,
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(beginIntents == [.begin(cursorLocation: Self.cursor, fraction: .twoThirds)])

        let moveIntents = classifier.process(
            ScrollSample(
                phase: .changed,
                rawDeltaX: testCase.rawDX,
                rawDeltaY: testCase.rawDY,
                isDirectionInvertedFromDevice: testCase.naturalScrolling,
                modifiers: .optionShift,
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(moveIntents == [
            .update(cursorLocation: Self.cursor, fraction: .twoThirds, direction: testCase.expected)
        ])

        let endIntents = classifier.process(
            ScrollSample(
                phase: .ended,
                rawDeltaX: 0,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: testCase.naturalScrolling,
                modifiers: .optionShift,
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(endIntents == [
            .commit(cursorLocation: Self.cursor, fraction: .twoThirds, direction: testCase.expected)
        ])
        #expect(!classifier.isSessionActive)
    }

    @Test("Rejects trackpad momentum events so coasting never triggers a second snap")
    func momentumRejection() {
        let config = AppConfig.default
        var classifier = GestureClassifier()

        let momentumIntents = classifier.process(
            ScrollSample(
                phase: .none,
                momentumPhase: .changed,
                rawDeltaX: 60,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: true,
                modifiers: .optionShift,
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(momentumIntents.isEmpty)
        #expect(!classifier.isSessionActive)
    }

    @Test("Emits nil direction below threshold and cancels if released below threshold")
    func subThresholdCancel() {
        let config = AppConfig.default
        var classifier = GestureClassifier()

        _ = classifier.process(
            ScrollSample(
                phase: .began,
                rawDeltaX: 0,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: true,
                modifiers: .controlOption,
                cursorPoint: Self.cursor
            ),
            config: config
        )

        let smallMove = classifier.process(
            ScrollSample(
                phase: .changed,
                rawDeltaX: 12,
                rawDeltaY: 4,
                isDirectionInvertedFromDevice: true,
                modifiers: .controlOption,
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(smallMove == [.update(cursorLocation: Self.cursor, fraction: .half, direction: nil)])

        let end = classifier.process(
            ScrollSample(
                phase: .ended,
                rawDeltaX: 0,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: true,
                modifiers: .controlOption,
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(end == [.cancel])
        #expect(!classifier.isSessionActive)
    }

    @Test("Allows mid-swipe steering and commits the final direction on release")
    func midSwipeSteering() {
        let config = AppConfig.default
        var classifier = GestureClassifier()

        _ = classifier.process(
            ScrollSample(
                phase: .began,
                rawDeltaX: 0,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: true,
                modifiers: .controlShift,
                cursorPoint: Self.cursor
            ),
            config: config
        )

        let firstMove = classifier.process(
            ScrollSample(
                phase: .changed,
                rawDeltaX: 40,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: true,
                modifiers: .controlShift,
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(firstMove == [.update(cursorLocation: Self.cursor, fraction: .oneThird, direction: .right)])

        let steerLeft = classifier.process(
            ScrollSample(
                phase: .changed,
                rawDeltaX: -95,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: true,
                modifiers: .controlShift,
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(steerLeft == [.update(cursorLocation: Self.cursor, fraction: .oneThird, direction: .left)])

        let commit = classifier.process(
            ScrollSample(
                phase: .ended,
                rawDeltaX: 0,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: true,
                modifiers: .controlShift,
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(commit == [.commit(cursorLocation: Self.cursor, fraction: .oneThird, direction: .left)])
    }

    @Test("Cancels active gesture on Escape key press")
    func escapeKeyCancelsActiveGesture() {
        let config = AppConfig.default
        var classifier = GestureClassifier()

        #expect(classifier.handleEscapeKey() == nil)

        _ = classifier.process(
            ScrollSample(
                phase: .began,
                rawDeltaX: 35,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: true,
                modifiers: .optionShift,
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(classifier.isSessionActive)

        #expect(classifier.handleEscapeKey() == .cancel)
        #expect(!classifier.isSessionActive)
    }

    @Test("Ignores scrolls when modifier chord does not match any binding")
    func unboundModifiersIgnored() {
        let config = AppConfig.default
        var classifier = GestureClassifier()

        let intents = classifier.process(
            ScrollSample(
                phase: .began,
                rawDeltaX: 50,
                rawDeltaY: 0,
                isDirectionInvertedFromDevice: true,
                modifiers: ModifierChord(command: true),
                cursorPoint: Self.cursor
            ),
            config: config
        )
        #expect(intents.isEmpty)
        #expect(!classifier.isSessionActive)
    }

    @Test("MouseTriggerStub emits intents only while started")
    func mouseTriggerStubLifecycle() {
        let log = LogContext(category: "GestureClassifierTests")
        let stub = MouseTriggerStub()
        let recorded = TestLockedBox<[GestureIntent]>([])

        stub.onIntent = { intent in
            recorded.withLock { $0.append(intent) }
        }

        stub.emitSimulatedIntent(.cancel)
        #expect(recorded.withLock { $0.isEmpty })

        #expect(stub.start(log: log))
        stub.emitSimulatedIntent(.begin(cursorLocation: Self.cursor, fraction: .half))
        #expect(recorded.withLock { $0 } == [.begin(cursorLocation: Self.cursor, fraction: .half)])

        stub.stop(log: log)
        stub.emitSimulatedIntent(.cancel)
        #expect(recorded.withLock { $0.count } == 1)
    }
}
