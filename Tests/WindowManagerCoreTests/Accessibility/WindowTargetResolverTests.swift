import Foundation
import Testing
@testable import WindowManagerCore

@Suite("WindowTargetResolver Tests")
struct WindowTargetResolverTests {
    private let resolver = WindowTargetResolver()
    private let log = LogContext(category: "WindowTargetResolverTests")
    private static let selfPID: Int32 = 999

    private static let fallbackWindow = WindowSnapshot(
        identity: WindowIdentity(
            windowID: 777,
            pid: 500,
            bundleIdentifier: "com.apple.Terminal",
            appName: "Terminal"
        ),
        title: "Fallback Focused",
        frame: QuartzRect(x: 200, y: 100, width: 900, height: 600),
        isMinimized: false,
        isResizable: true,
        isOnScreen: true,
        zOrderIndex: 0
    )

    struct ResolutionCase: Sendable {
        let name: String
        let cursor: QuartzPoint
        let candidates: [WindowServerCandidate]
        let fallback: WindowSnapshot?
        let expectedWindowID: UInt32?
    }

    @Test("Resolves z-order window under cursor with filtering and focused fallback", arguments: [
        ResolutionCase(
            name: "Picks frontmost overlapping standard window in z-order",
            cursor: QuartzPoint(x: 400, y: 300),
            candidates: [
                WindowServerCandidate(
                    windowID: 101,
                    ownerPID: 10,
                    bundleID: "com.apple.Safari",
                    appName: "Safari",
                    bounds: QuartzRect(x: 200, y: 100, width: 600, height: 500),
                    layer: 0,
                    alpha: 1.0,
                    isOnScreen: true
                ),
                WindowServerCandidate(
                    windowID: 102,
                    ownerPID: 11,
                    bundleID: "com.mitchellh.ghostty",
                    appName: "Ghostty",
                    bounds: QuartzRect(x: 100, y: 50, width: 900, height: 700),
                    layer: 0,
                    alpha: 1.0,
                    isOnScreen: true
                )
            ],
            fallback: fallbackWindow,
            expectedWindowID: 101
        ),
        ResolutionCase(
            name: "Skips floating non-zero layer overlay and hits standard window underneath",
            cursor: QuartzPoint(x: 400, y: 300),
            candidates: [
                WindowServerCandidate(
                    windowID: 201,
                    ownerPID: 20,
                    bundleID: "com.example.overlay",
                    bounds: QuartzRect(x: 0, y: 0, width: 1920, height: 1080),
                    layer: 3,
                    alpha: 1.0,
                    isOnScreen: true
                ),
                WindowServerCandidate(
                    windowID: 202,
                    ownerPID: 21,
                    bundleID: "com.apple.TextEdit",
                    bounds: QuartzRect(x: 200, y: 150, width: 500, height: 400),
                    layer: 0,
                    alpha: 1.0,
                    isOnScreen: true
                )
            ],
            fallback: fallbackWindow,
            expectedWindowID: 202
        ),
        ResolutionCase(
            name: "Skips transparent, tiny popover, off-screen, and own-PID windows",
            cursor: QuartzPoint(x: 320, y: 220),
            candidates: [
                WindowServerCandidate(
                    windowID: 301,
                    ownerPID: selfPID,
                    bundleID: "com.johannessarpola.windowmanager",
                    bounds: QuartzRect(x: 0, y: 0, width: 1200, height: 900),
                    layer: 0,
                    alpha: 1.0,
                    isOnScreen: true
                ),
                WindowServerCandidate(
                    windowID: 302,
                    ownerPID: 30,
                    bundleID: "com.example.ghost",
                    bounds: QuartzRect(x: 0, y: 0, width: 1200, height: 900),
                    layer: 0,
                    alpha: 0.005,
                    isOnScreen: true
                ),
                WindowServerCandidate(
                    windowID: 303,
                    ownerPID: 31,
                    bundleID: "com.example.tooltip",
                    bounds: QuartzRect(x: 300, y: 200, width: 48, height: 48),
                    layer: 0,
                    alpha: 1.0,
                    isOnScreen: true
                ),
                WindowServerCandidate(
                    windowID: 304,
                    ownerPID: 32,
                    bundleID: "com.example.hidden",
                    bounds: QuartzRect(x: 200, y: 100, width: 600, height: 500),
                    layer: 0,
                    alpha: 1.0,
                    isOnScreen: false
                ),
                WindowServerCandidate(
                    windowID: 305,
                    ownerPID: 33,
                    bundleID: "com.apple.Notes",
                    bounds: QuartzRect(x: 250, y: 180, width: 500, height: 400),
                    layer: 0,
                    alpha: 1.0,
                    isOnScreen: true
                )
            ],
            fallback: fallbackWindow,
            expectedWindowID: 305
        ),
        ResolutionCase(
            name: "Falls back to frontmost focused window when cursor is over empty desktop or Stage strip",
            cursor: QuartzPoint(x: 40, y: 400),
            candidates: [
                WindowServerCandidate(
                    windowID: 401,
                    ownerPID: 40,
                    bundleID: "com.apple.Safari",
                    bounds: QuartzRect(x: 250, y: 100, width: 800, height: 600),
                    layer: 0,
                    alpha: 1.0,
                    isOnScreen: true
                )
            ],
            fallback: fallbackWindow,
            expectedWindowID: 777
        ),
        ResolutionCase(
            name: "Returns nil when cursor misses all windows and no fallback window exists",
            cursor: QuartzPoint(x: 10, y: 10),
            candidates: [],
            fallback: nil,
            expectedWindowID: nil
        )
    ])
    func resolveTargetWindow(_ testCase: ResolutionCase) {
        let resolved = resolver.resolveTarget(
            at: testCase.cursor,
            candidates: testCase.candidates,
            currentProcessPID: Self.selfPID,
            frontmostFocusedWindow: testCase.fallback,
            log: log
        )
        #expect(resolved?.identity.windowID == testCase.expectedWindowID)
    }

    @Test("Skips candidates that cannot be hydrated into AX windows and falls back cleanly")
    func skipsUnhydratableCandidates() {
        let stageStripCandidate = WindowServerCandidate(
            windowID: 501,
            ownerPID: 50,
            bundleID: "com.apple.WindowManager",
            appName: "WindowManager",
            bounds: QuartzRect(x: 0, y: 100, width: 180, height: 700),
            layer: 0,
            alpha: 1.0,
            isOnScreen: true
        )
        let appWindowCandidate = WindowServerCandidate(
            windowID: 502,
            ownerPID: 51,
            bundleID: "com.apple.Safari",
            appName: "Safari",
            bounds: QuartzRect(x: 150, y: 100, width: 800, height: 600),
            layer: 0,
            alpha: 1.0,
            isOnScreen: true
        )

        let hydrator: (WindowServerCandidate) -> WindowSnapshot? = { candidate in
            guard candidate.windowID == 502 else { return nil }
            return WindowSnapshot(
                identity: WindowIdentity(
                    windowID: candidate.windowID,
                    pid: candidate.ownerPID,
                    bundleIdentifier: candidate.bundleID,
                    appName: candidate.appName
                ),
                title: "Hydrated Safari",
                frame: candidate.bounds,
                isMinimized: false,
                isResizable: true,
                isOnScreen: true,
                zOrderIndex: 0
            )
        }

        // Overlap region skips WindowManager strip and hits hydrated Safari underneath.
        let hitUnderneath = resolver.resolveTarget(
            at: QuartzPoint(x: 165, y: 300),
            candidates: [stageStripCandidate, appWindowCandidate],
            currentProcessPID: Self.selfPID,
            frontmostFocusedWindow: Self.fallbackWindow,
            snapshotHydrator: hydrator,
            log: log
        )
        #expect(hitUnderneath?.identity.windowID == 502)

        // Strip-only region skips WindowManager strip and falls back to frontmost focused window.
        let fellBack = resolver.resolveTarget(
            at: QuartzPoint(x: 80, y: 300),
            candidates: [stageStripCandidate, appWindowCandidate],
            currentProcessPID: Self.selfPID,
            frontmostFocusedWindow: Self.fallbackWindow,
            snapshotHydrator: hydrator,
            log: log
        )
        #expect(fellBack?.identity.windowID == Self.fallbackWindow.identity.windowID)
    }
}
