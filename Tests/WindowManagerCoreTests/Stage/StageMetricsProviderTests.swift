import CoreGraphics
import Foundation
import Testing
@testable import WindowManagerCore

private struct StubDefaultsReader: SystemDefaultsReading {
    let values: [String: Bool]

    func bool(forKey key: String, inDomain domain: String) -> Bool {
        values["\(domain).\(key)"] ?? false
    }
}

private struct StubWindowServerQuery: WindowServerQuerying {
    let windows: [StageStripWindowInfo]

    func onScreenWindows() -> [StageStripWindowInfo] {
        windows
    }
}

private struct StubScreenSnapshotProvider: ScreenSnapshotProviding {
    let screens: [RawScreenMetric]

    func currentScreens() -> [RawScreenMetric] {
        screens
    }
}

@Suite("StageMetricsProvider Tests")
struct StageMetricsProviderTests {
    private let log = LogContext(category: "StageMetricsProviderTests")

    struct DockEdgeCase: Sendable {
        let name: String
        let fullFrame: QuartzRect
        let visibleFrame: QuartzRect
        let expected: DockEdge
    }

    @Test("Detects dock edge across left, right, bottom, and hidden docks", arguments: [
        DockEdgeCase(
            name: "Bottom dock with menu bar",
            fullFrame: QuartzRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: QuartzRect(x: 0, y: 38, width: 1920, height: 972),
            expected: .bottom
        ),
        DockEdgeCase(
            name: "Left dock on primary display",
            fullFrame: QuartzRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: QuartzRect(x: 64, y: 38, width: 1856, height: 1042),
            expected: .left
        ),
        DockEdgeCase(
            name: "Right dock on negative-X secondary display",
            fullFrame: QuartzRect(x: -1440, y: 0, width: 1440, height: 900),
            visibleFrame: QuartzRect(x: -1440, y: 25, width: 1380, height: 875),
            expected: .right
        ),
        DockEdgeCase(
            name: "Hidden dock with only menu bar inset",
            fullFrame: QuartzRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrame: QuartzRect(x: 0, y: 38, width: 1728, height: 1079),
            expected: .hiddenOrNone
        )
    ])
    func dockEdgeDetection(_ testCase: DockEdgeCase) {
        let edge = MacStageMetricsProvider.detectDockEdge(
            fullFrame: testCase.fullFrame,
            visibleFrame: testCase.visibleFrame
        )
        #expect(edge == testCase.expected)
    }

    @Test("Converts multi-monitor AppKit frames including negative coordinates into Quartz coordinates")
    func multiMonitorDescriptorConversion() {
        let rawScreens = [
            RawScreenMetric(
                uuid: "PRIMARY",
                isPrimary: true,
                appKitFrame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
                appKitVisibleFrame: CGRect(x: 0, y: 0, width: 1728, height: 1079)
            ),
            RawScreenMetric(
                uuid: "LEFT-EXT",
                isPrimary: false,
                appKitFrame: CGRect(x: -2560, y: 0, width: 2560, height: 1440),
                appKitVisibleFrame: CGRect(x: -2560, y: 60, width: 2560, height: 1355)
            ),
            RawScreenMetric(
                uuid: "TOP-EXT",
                isPrimary: false,
                appKitFrame: CGRect(x: 0, y: 1117, width: 1920, height: 1080),
                appKitVisibleFrame: CGRect(x: 0, y: 1117, width: 1920, height: 1055)
            )
        ]

        let provider = MacStageMetricsProvider(
            screenProvider: StubScreenSnapshotProvider(screens: rawScreens),
            defaultsReader: StubDefaultsReader(values: [:]),
            windowServerQuery: StubWindowServerQuery(windows: [])
        )

        let displays = provider.connectedDisplays(log: log)
        #expect(displays.count == 3)
        #expect(displays[0].fullFrame == QuartzRect(x: 0, y: 0, width: 1728, height: 1117))
        #expect(displays[0].visibleFrame == QuartzRect(x: 0, y: 38, width: 1728, height: 1079))
        #expect(displays[0].dockEdge == .hiddenOrNone)

        #expect(displays[1].fullFrame == QuartzRect(x: -2560, y: -323, width: 2560, height: 1440))
        #expect(displays[1].visibleFrame == QuartzRect(x: -2560, y: -298, width: 2560, height: 1355))
        #expect(displays[1].dockEdge == .bottom)

        #expect(displays[2].fullFrame == QuartzRect(x: 0, y: -1080, width: 1920, height: 1080))
        #expect(displays[2].visibleFrame == QuartzRect(x: 0, y: -1055, width: 1920, height: 1055))

        #expect(provider.display(containing: QuartzPoint(x: -500, y: 200), log: log)?.uuid == "LEFT-EXT")
        #expect(provider.display(containing: QuartzPoint(x: 500, y: -500), log: log)?.uuid == "TOP-EXT")
        #expect(provider.display(forWindowFrame: QuartzRect(x: 100, y: 100, width: 800, height: 600), log: log)?.uuid == "PRIMARY")
    }

    struct StageUsableFrameCase: Sendable {
        let name: String
        let dockEdge: DockEdge
        let visibleFrame: QuartzRect
        let globallyEnabled: Bool
        let autoHide: Bool
        let respectStageStrip: Bool
        let stripOverride: Double?
        let liveWindows: [StageStripWindowInfo]
        let expectedUsable: QuartzRect
    }

    @Test("Computes usable Stage frame across Stage Manager states, Dock edges, and live strip windows", arguments: [
        StageUsableFrameCase(
            name: "Stage Manager OFF uses full visibleFrame",
            dockEdge: .bottom,
            visibleFrame: QuartzRect(x: 0, y: 38, width: 1720, height: 1042),
            globallyEnabled: false,
            autoHide: false,
            respectStageStrip: true,
            stripOverride: nil,
            liveWindows: [],
            expectedUsable: QuartzRect(x: 0, y: 38, width: 1720, height: 1042)
        ),
        StageUsableFrameCase(
            name: "Stage Manager ON with AutoHide=1 uses full visibleFrame",
            dockEdge: .bottom,
            visibleFrame: QuartzRect(x: 0, y: 38, width: 1720, height: 1042),
            globallyEnabled: true,
            autoHide: true,
            respectStageStrip: true,
            stripOverride: nil,
            liveWindows: [],
            expectedUsable: QuartzRect(x: 0, y: 38, width: 1720, height: 1042)
        ),
        StageUsableFrameCase(
            name: "Stage Manager ON with AutoHide=0 and absent live strip falls back to 190pt on left",
            dockEdge: .bottom,
            visibleFrame: QuartzRect(x: 0, y: 38, width: 1720, height: 1042),
            globallyEnabled: true,
            autoHide: false,
            respectStageStrip: true,
            stripOverride: nil,
            liveWindows: [],
            expectedUsable: QuartzRect(x: 190, y: 38, width: 1530, height: 1042)
        ),
        StageUsableFrameCase(
            name: "Stage Manager ON with Dock on left flips strip reservation to right edge",
            dockEdge: .left,
            visibleFrame: QuartzRect(x: 64, y: 38, width: 1656, height: 1042),
            globallyEnabled: true,
            autoHide: false,
            respectStageStrip: true,
            stripOverride: nil,
            liveWindows: [],
            expectedUsable: QuartzRect(x: 64, y: 38, width: 1466, height: 1042)
        ),
        StageUsableFrameCase(
            name: "Stage Manager ON with Dock on right reserves left edge",
            dockEdge: .right,
            visibleFrame: QuartzRect(x: 0, y: 38, width: 1656, height: 1042),
            globallyEnabled: true,
            autoHide: false,
            respectStageStrip: true,
            stripOverride: nil,
            liveWindows: [],
            expectedUsable: QuartzRect(x: 190, y: 38, width: 1466, height: 1042)
        ),
        StageUsableFrameCase(
            name: "Stage Manager ON detects live WindowManager strip width on left edge",
            dockEdge: .bottom,
            visibleFrame: QuartzRect(x: 0, y: 38, width: 1720, height: 1042),
            globallyEnabled: true,
            autoHide: false,
            respectStageStrip: true,
            stripOverride: nil,
            liveWindows: [
                StageStripWindowInfo(
                    ownerName: "WindowManager",
                    bounds: QuartzRect(x: 0, y: 120, width: 164, height: 640),
                    isOnScreen: true
                )
            ],
            expectedUsable: QuartzRect(x: 164, y: 38, width: 1556, height: 1042)
        ),
        StageUsableFrameCase(
            name: "Stage Manager ON with Dock on left detects live strip width on right edge",
            dockEdge: .left,
            visibleFrame: QuartzRect(x: 64, y: 38, width: 1656, height: 1042),
            globallyEnabled: true,
            autoHide: false,
            respectStageStrip: true,
            stripOverride: nil,
            liveWindows: [
                StageStripWindowInfo(
                    ownerName: "WindowManager",
                    bounds: QuartzRect(x: 1550, y: 120, width: 170, height: 640),
                    isOnScreen: true
                )
            ],
            expectedUsable: QuartzRect(x: 64, y: 38, width: 1486, height: 1042)
        ),
        StageUsableFrameCase(
            name: "Configured strip width override takes precedence over default and live strip",
            dockEdge: .bottom,
            visibleFrame: QuartzRect(x: 0, y: 38, width: 1720, height: 1042),
            globallyEnabled: true,
            autoHide: false,
            respectStageStrip: true,
            stripOverride: 220,
            liveWindows: [
                StageStripWindowInfo(
                    ownerName: "WindowManager",
                    bounds: QuartzRect(x: 0, y: 120, width: 164, height: 640),
                    isOnScreen: true
                )
            ],
            expectedUsable: QuartzRect(x: 220, y: 38, width: 1500, height: 1042)
        ),
        StageUsableFrameCase(
            name: "Respect Stage Manager strip disabled ignores active Stage Manager",
            dockEdge: .bottom,
            visibleFrame: QuartzRect(x: 0, y: 38, width: 1720, height: 1042),
            globallyEnabled: true,
            autoHide: false,
            respectStageStrip: false,
            stripOverride: nil,
            liveWindows: [],
            expectedUsable: QuartzRect(x: 0, y: 38, width: 1720, height: 1042)
        )
    ])
    func usableStageFrameCalculation(_ testCase: StageUsableFrameCase) {
        let display = DisplayDescriptor(
            uuid: "PRIMARY",
            isPrimary: true,
            fullFrame: QuartzRect(x: 0, y: 0, width: 1720, height: 1080),
            visibleFrame: testCase.visibleFrame,
            dockEdge: testCase.dockEdge
        )
        let provider = MacStageMetricsProvider(
            screenProvider: StubScreenSnapshotProvider(screens: []),
            defaultsReader: StubDefaultsReader(values: [
                "com.apple.WindowManager.GloballyEnabled": testCase.globallyEnabled,
                "com.apple.WindowManager.AutoHide": testCase.autoHide
            ]),
            windowServerQuery: StubWindowServerQuery(windows: testCase.liveWindows)
        )

        var config = AppConfig.default
        config.respectStageManagerStrip = testCase.respectStageStrip
        config.stageManagerStripWidthOverride = testCase.stripOverride

        let result = provider.usableStageFrame(for: display, config: config, log: log)
        #expect(result == testCase.expectedUsable)
    }
}
