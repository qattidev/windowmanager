import Foundation
import Testing
@testable import WindowManagerCore

@Suite("WindowDragClassifier Tests")
struct WindowDragClassifierTests {
    private final class MockDraggedWindowQuery: DraggedWindowQuerying, @unchecked Sendable {
        struct State {
            var candidate: WindowSnapshot?
            var liveFramesByID: [UInt32: QuartzRect]
            var candidateQueryCount: Int = 0
            var frameQueryCount: Int = 0
        }

        private let box: TestLockedBox<State>

        init(candidate: WindowSnapshot? = nil, liveFramesByID: [UInt32: QuartzRect] = [:]) {
            self.box = TestLockedBox(State(candidate: candidate, liveFramesByID: liveFramesByID))
        }

        var candidateQueryCount: Int { box.withLock { $0.candidateQueryCount } }
        var frameQueryCount: Int { box.withLock { $0.frameQueryCount } }

        func setLiveFrame(_ frame: QuartzRect?, for windowID: UInt32) {
            box.withLock { state in
                state.liveFramesByID[windowID] = frame
            }
        }

        func windowCandidate(at cursorPoint: QuartzPoint, log: LogContext) -> WindowSnapshot? {
            box.withLock { state in
                state.candidateQueryCount += 1
                return state.candidate
            }
        }

        func currentFrame(for windowID: UInt32) -> QuartzRect? {
            box.withLock { state in
                state.frameQueryCount += 1
                return state.liveFramesByID[windowID]
            }
        }
    }

    private static let initialWindow = WindowSnapshot(
        identity: WindowIdentity(
            windowID: 77,
            pid: 770,
            bundleIdentifier: "com.apple.Safari",
            appName: "Safari"
        ),
        title: "Docs",
        frame: QuartzRect(x: 200, y: 100, width: 800, height: 600),
        isMinimized: false,
        isResizable: true,
        isOnScreen: true,
        zOrderIndex: 0
    )

    @Test("Chord held before title-bar drag previews updates and commits on mouse up")
    func chordHeldBeforeDragCommitsOnMouseUp() {
        let query = MockDraggedWindowQuery(
            candidate: Self.initialWindow,
            liveFramesByID: [77: Self.initialWindow.frame]
        )
        var classifier = WindowDragClassifier()
        let config = AppConfig.default

        let downIntents = classifier.processMouse(
            MouseDragSample(phase: .down, cursorPoint: QuartzPoint(x: 400, y: 112), modifiers: .controlShift),
            config: config,
            windowQuery: query
        )
        #expect(downIntents.isEmpty)
        #expect(!classifier.isSessionActive)

        // Simulate macOS moving the window as the user drags toward the center of the screen.
        query.setLiveFrame(QuartzRect(x: 210, y: 100, width: 800, height: 600), for: 77)
        let firstMove = classifier.processMouse(
            MouseDragSample(phase: .dragged, cursorPoint: QuartzPoint(x: 410, y: 112), modifiers: .controlShift),
            config: config,
            windowQuery: query
        )
        #expect(firstMove == [
            .beginDrag(
                targetWindow: Self.initialWindow,
                cursorLocation: QuartzPoint(x: 410, y: 112),
                fraction: .oneThird
            )
        ])
        #expect(classifier.isSessionActive)

        let centerMove = classifier.processMouse(
            MouseDragSample(phase: .dragged, cursorPoint: QuartzPoint(x: 955, y: 400), modifiers: .controlShift),
            config: config,
            windowQuery: query
        )
        #expect(centerMove == [
            .updateDrag(cursorLocation: QuartzPoint(x: 955, y: 400), fraction: .oneThird)
        ])

        let commitIntents = classifier.processMouse(
            MouseDragSample(phase: .up, cursorPoint: QuartzPoint(x: 955, y: 400), modifiers: .controlShift),
            config: config,
            windowQuery: query
        )
        #expect(commitIntents == [
            .commitDrag(cursorLocation: QuartzPoint(x: 955, y: 400), fraction: .oneThird)
        ])
        #expect(!classifier.isSessionActive)
        #expect(!classifier.isTrackingMouseDown)
    }

    @Test("Pressing chord mid-drag while stationary in center immediately starts drag session with pre-drag frame")
    func chordPressedMidDragStartsImmediately() {
        let query = MockDraggedWindowQuery(
            candidate: Self.initialWindow,
            liveFramesByID: [77: Self.initialWindow.frame]
        )
        var classifier = WindowDragClassifier()
        let config = AppConfig.default

        // Start drag without modifiers: zero WindowServer queries on mouse down.
        _ = classifier.processMouse(
            MouseDragSample(phase: .down, cursorPoint: QuartzPoint(x: 400, y: 112), modifiers: ModifierChord()),
            config: config,
            windowQuery: query
        )
        #expect(query.candidateQueryCount == 0)

        // First drag captures initial window; subsequent drags without modifiers do zero frame queries.
        _ = classifier.processMouse(
            MouseDragSample(phase: .dragged, cursorPoint: QuartzPoint(x: 402, y: 112), modifiers: ModifierChord()),
            config: config,
            windowQuery: query
        )
        query.setLiveFrame(QuartzRect(x: 750, y: 260, width: 800, height: 600), for: 77)
        _ = classifier.processMouse(
            MouseDragSample(phase: .dragged, cursorPoint: QuartzPoint(x: 955, y: 272), modifiers: ModifierChord()),
            config: config,
            windowQuery: query
        )
        #expect(query.frameQueryCount == 0)

        // User pauses cursor in center and presses ⌃⇧ (1/3).
        let flagsIntents = classifier.handleModifiersChanged(
            .controlShift,
            cursorPoint: QuartzPoint(x: 955, y: 272),
            config: config,
            windowQuery: query
        )
        #expect(flagsIntents == [
            .beginDrag(
                targetWindow: Self.initialWindow,
                cursorLocation: QuartzPoint(x: 955, y: 272),
                fraction: .oneThird
            )
        ])
        #expect(classifier.isSessionActive)
    }

    @Test("Switching chords mid-drag updates fraction and releasing chord before mouse up cancels")
    func midDragChordSwitchAndReleaseCancel() {
        let query = MockDraggedWindowQuery(
            candidate: Self.initialWindow,
            liveFramesByID: [77: Self.initialWindow.frame]
        )
        var classifier = WindowDragClassifier()
        let config = AppConfig.default

        _ = classifier.processMouse(
            MouseDragSample(phase: .down, cursorPoint: QuartzPoint(x: 400, y: 112), modifiers: .controlShift),
            config: config,
            windowQuery: query
        )
        query.setLiveFrame(QuartzRect(x: 240, y: 110, width: 800, height: 600), for: 77)
        _ = classifier.processMouse(
            MouseDragSample(phase: .dragged, cursorPoint: QuartzPoint(x: 440, y: 122), modifiers: .controlShift),
            config: config,
            windowQuery: query
        )

        // Switch from 1/3 (⌃⇧) to 1/2 (⌃⌥) mid-drag.
        let switchIntents = classifier.handleModifiersChanged(
            .controlOption,
            cursorPoint: QuartzPoint(x: 955, y: 400),
            config: config,
            windowQuery: query
        )
        #expect(switchIntents == [
            .updateDrag(cursorLocation: QuartzPoint(x: 955, y: 400), fraction: .half)
        ])

        // Release modifier chord while still holding mouse button -> cancels preview.
        let releaseModifierIntents = classifier.handleModifiersChanged(
            ModifierChord(),
            cursorPoint: QuartzPoint(x: 955, y: 400),
            config: config,
            windowQuery: query
        )
        #expect(releaseModifierIntents == [.cancel])
        #expect(!classifier.isSessionActive)

        // Releasing mouse button drops the window freely with no commit.
        let mouseUpIntents = classifier.processMouse(
            MouseDragSample(phase: .up, cursorPoint: QuartzPoint(x: 955, y: 400), modifiers: ModifierChord()),
            config: config,
            windowQuery: query
        )
        #expect(mouseUpIntents.isEmpty)
    }

    @Test("Escape key cancels active drag session and suppresses further updates until next drag")
    func escapeCancelsDragSession() {
        let query = MockDraggedWindowQuery(
            candidate: Self.initialWindow,
            liveFramesByID: [77: Self.initialWindow.frame]
        )
        var classifier = WindowDragClassifier()
        let config = AppConfig.default

        _ = classifier.processMouse(
            MouseDragSample(phase: .down, cursorPoint: QuartzPoint(x: 400, y: 112), modifiers: .controlShift),
            config: config,
            windowQuery: query
        )
        query.setLiveFrame(QuartzRect(x: 230, y: 110, width: 800, height: 600), for: 77)
        _ = classifier.processMouse(
            MouseDragSample(phase: .dragged, cursorPoint: QuartzPoint(x: 430, y: 122), modifiers: .controlShift),
            config: config,
            windowQuery: query
        )

        #expect(classifier.handleEscapeKey() == .cancel)
        #expect(!classifier.isSessionActive)

        let postEscapeMove = classifier.processMouse(
            MouseDragSample(phase: .dragged, cursorPoint: QuartzPoint(x: 955, y: 400), modifiers: .controlShift),
            config: config,
            windowQuery: query
        )
        #expect(postEscapeMove.isEmpty)

        let postEscapeUp = classifier.processMouse(
            MouseDragSample(phase: .up, cursorPoint: QuartzPoint(x: 955, y: 400), modifiers: .controlShift),
            config: config,
            windowQuery: query
        )
        #expect(postEscapeUp.isEmpty)
    }

    struct NonMoveDragCase: Sendable {
        let name: String
        let candidate: WindowSnapshot?
        let liveFrameAfterDrag: QuartzRect?
        let enableFeature: Bool
    }

    @Test("Ignores non-window-move drags (text selection, edge resize, desktop selection, disabled config)", arguments: [
        NonMoveDragCase(
            name: "In-window text selection keeps window frame stationary",
            candidate: initialWindow,
            liveFrameAfterDrag: initialWindow.frame,
            enableFeature: true
        ),
        NonMoveDragCase(
            name: "Window edge resize changes window dimensions",
            candidate: initialWindow,
            liveFrameAfterDrag: QuartzRect(x: 200, y: 100, width: 840, height: 600),
            enableFeature: true
        ),
        NonMoveDragCase(
            name: "Desktop rubber-band drag has no window under cursor",
            candidate: nil,
            liveFrameAfterDrag: nil,
            enableFeature: true
        ),
        NonMoveDragCase(
            name: "Disabled enableModifierWindowDrag config ignores drag",
            candidate: initialWindow,
            liveFrameAfterDrag: QuartzRect(x: 240, y: 120, width: 800, height: 600),
            enableFeature: false
        )
    ])
    func ignoresNonMoveDrags(_ testCase: NonMoveDragCase) {
        var config = AppConfig.default
        config.enableModifierWindowDrag = testCase.enableFeature

        let query = MockDraggedWindowQuery(
            candidate: testCase.candidate,
            liveFramesByID: testCase.candidate.flatMap { window in
                testCase.liveFrameAfterDrag.map { [window.identity.windowID: $0] }
            } ?? [:]
        )
        var classifier = WindowDragClassifier()

        let down = classifier.processMouse(
            MouseDragSample(phase: .down, cursorPoint: QuartzPoint(x: 400, y: 300), modifiers: .optionShift),
            config: config,
            windowQuery: query
        )
        let drag1 = classifier.processMouse(
            MouseDragSample(phase: .dragged, cursorPoint: QuartzPoint(x: 440, y: 300), modifiers: .optionShift),
            config: config,
            windowQuery: query
        )
        let drag2 = classifier.processMouse(
            MouseDragSample(phase: .dragged, cursorPoint: QuartzPoint(x: 600, y: 300), modifiers: .optionShift),
            config: config,
            windowQuery: query
        )
        let up = classifier.processMouse(
            MouseDragSample(phase: .up, cursorPoint: QuartzPoint(x: 600, y: 300), modifiers: .optionShift),
            config: config,
            windowQuery: query
        )

        #expect(down.isEmpty)
        #expect(drag1.isEmpty)
        #expect(drag2.isEmpty)
        #expect(up.isEmpty)
        #expect(!classifier.isSessionActive)
    }
}
