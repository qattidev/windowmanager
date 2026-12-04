import CoreGraphics
import Foundation
import Testing
@testable import WindowManagerCore

@Suite("QuartzGeometry Tests")
struct QuartzGeometryTests {
    struct AppKitConversionCase: Sendable {
        let name: String
        let primaryHeight: Double
        let appKitRect: CGRect
        let expectedQuartz: QuartzRect
    }

    @Test("AppKit to Quartz and back round-trip", arguments: [
        AppKitConversionCase(
            name: "Primary display full frame",
            primaryHeight: 1080,
            appKitRect: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            expectedQuartz: QuartzRect(x: 0, y: 0, width: 1920, height: 1080)
        ),
        AppKitConversionCase(
            name: "Primary display visible frame with menu bar and bottom dock",
            primaryHeight: 1080,
            appKitRect: CGRect(x: 0, y: 70, width: 1920, height: 972),
            expectedQuartz: QuartzRect(x: 0, y: 38, width: 1920, height: 972)
        ),
        AppKitConversionCase(
            name: "Secondary display to the left with negative X",
            primaryHeight: 1080,
            appKitRect: CGRect(x: -1440, y: 100, width: 1440, height: 900),
            expectedQuartz: QuartzRect(x: -1440, y: 80, width: 1440, height: 900)
        ),
        AppKitConversionCase(
            name: "Secondary display stacked above primary with negative Quartz Y",
            primaryHeight: 1080,
            appKitRect: CGRect(x: 0, y: 1080, width: 2560, height: 1440),
            expectedQuartz: QuartzRect(x: 0, y: -1440, width: 2560, height: 1440)
        ),
        AppKitConversionCase(
            name: "Secondary display stacked below primary with negative AppKit Y",
            primaryHeight: 1080,
            appKitRect: CGRect(x: 200, y: -900, width: 1600, height: 900),
            expectedQuartz: QuartzRect(x: 200, y: 1080, width: 1600, height: 900)
        )
    ])
    func appKitQuartzConversion(_ testCase: AppKitConversionCase) {
        let converted = QuartzRect.fromAppKit(
            testCase.appKitRect,
            primaryDisplayHeight: testCase.primaryHeight
        )
        #expect(converted == testCase.expectedQuartz)

        let roundTripped = converted.toAppKit(primaryDisplayHeight: testCase.primaryHeight)
        #expect(roundTripped == testCase.appKitRect)
    }

    struct NormalizedRoundTripCase: Sendable {
        let name: String
        let frame: QuartzRect
        let sourceBounds: QuartzRect
        let targetBounds: QuartzRect
        let expectedResolved: QuartzRect
    }

    @Test("NormalizedRect maps proportionally across displays", arguments: [
        NormalizedRoundTripCase(
            name: "Same display restores identical rounded frame",
            frame: QuartzRect(x: 190, y: 38, width: 1020, height: 1042),
            sourceBounds: QuartzRect(x: 190, y: 38, width: 1530, height: 1042),
            targetBounds: QuartzRect(x: 190, y: 38, width: 1530, height: 1042),
            expectedResolved: QuartzRect(x: 190, y: 38, width: 1020, height: 1042)
        ),
        NormalizedRoundTripCase(
            name: "Left half on ultrawide scales to left half on laptop display",
            frame: QuartzRect(x: 0, y: 25, width: 1720, height: 1415),
            sourceBounds: QuartzRect(x: 0, y: 25, width: 3440, height: 1415),
            targetBounds: QuartzRect(x: 190, y: 38, width: 1322, height: 944),
            expectedResolved: QuartzRect(x: 190, y: 38, width: 661, height: 944)
        ),
        NormalizedRoundTripCase(
            name: "Right third on negative-X display maps to right third on primary",
            frame: QuartzRect(x: -500, y: 38, width: 500, height: 900),
            sourceBounds: QuartzRect(x: -1500, y: 38, width: 1500, height: 900),
            targetBounds: QuartzRect(x: 0, y: 25, width: 1800, height: 1055),
            expectedResolved: QuartzRect(x: 1200, y: 25, width: 600, height: 1055)
        )
    ])
    func normalizedRectMapping(_ testCase: NormalizedRoundTripCase) {
        let normalized = NormalizedRect.from(frame: testCase.frame, within: testCase.sourceBounds)
        let resolved = normalized.resolve(within: testCase.targetBounds)
        #expect(resolved == testCase.expectedResolved)
    }

    @Test("NormalizedRect handles zero-dimension bounds safely")
    func normalizedRectZeroBounds() {
        let normalized = NormalizedRect.from(
            frame: QuartzRect(x: 10, y: 20, width: 300, height: 200),
            within: QuartzRect(x: 0, y: 0, width: 0, height: 100)
        )
        #expect(normalized == NormalizedRect(x: 0, y: 0, width: 1, height: 1))
    }

    struct RectPredicateCase: Sendable {
        let rect: QuartzRect
        let point: QuartzPoint
        let expectedContains: Bool
    }

    @Test("QuartzRect contains checks inclusive boundaries", arguments: [
        RectPredicateCase(rect: QuartzRect(x: 100, y: 50, width: 400, height: 300), point: QuartzPoint(x: 100, y: 50), expectedContains: true),
        RectPredicateCase(rect: QuartzRect(x: 100, y: 50, width: 400, height: 300), point: QuartzPoint(x: 500, y: 350), expectedContains: true),
        RectPredicateCase(rect: QuartzRect(x: 100, y: 50, width: 400, height: 300), point: QuartzPoint(x: 99.9, y: 100), expectedContains: false),
        RectPredicateCase(rect: QuartzRect(x: 100, y: 50, width: 400, height: 300), point: QuartzPoint(x: 200, y: 350.1), expectedContains: false)
    ])
    func rectContains(_ testCase: RectPredicateCase) {
        #expect(testCase.rect.contains(testCase.point) == testCase.expectedContains)
    }

    @Test("QuartzRect insetBy clamps dimensions at zero and approximatelyEquals respects tolerance")
    func rectInsetAndEquality() {
        let base = QuartzRect(x: 10, y: 20, width: 100, height: 80)
        #expect(base.insetBy(dx: 8, dy: 4) == QuartzRect(x: 18, y: 24, width: 84, height: 72))
        #expect(base.insetBy(dx: 80, dy: 80) == QuartzRect(x: 90, y: 100, width: 0, height: 0))

        let slightlyShifted = QuartzRect(x: 11.5, y: 19.0, width: 101.0, height: 78.5)
        #expect(base.approximatelyEquals(slightlyShifted, tolerance: 2.0))
        #expect(!base.approximatelyEquals(slightlyShifted, tolerance: 1.0))
    }

    @Test("AppConfig encodes and decodes modifierBindings in human-readable array format")
    func appConfigCodableRoundTrip() throws {
        var config = AppConfig.default
        config.windowGapPoints = 8.0
        config.stageManagerStripWidthOverride = 210.0

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        let jsonString = String(decoding: data, as: UTF8.self)

        #expect(jsonString.contains("\"chord\""))
        #expect(jsonString.contains("\"fraction\""))
        #expect(jsonString.contains("\"twoThirds\""))

        let decoded = try JSONDecoder().decode(AppConfig.self, from: data)
        #expect(decoded == config)
    }
}
