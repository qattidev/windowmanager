import Foundation
import Testing
@testable import WindowManagerCore

@Suite("StageFrameCalculator Tests")
struct StageFrameCalculatorTests {
    private let calculator = StageFrameCalculator()
    private static let stageBounds = QuartzRect(x: 190, y: 38, width: 1530, height: 1042)

    struct MatrixCase: Sendable {
        let fraction: WidthFraction
        let direction: SnapDirection
        let currentFrame: QuartzRect?
        let expected: SnapCalculationResult
    }

    @Test("Computes full WidthFraction x SnapDirection matrix with zero gap", arguments: [
        // Two-Thirds
        MatrixCase(fraction: .twoThirds, direction: .left, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 1020, height: 1042))),
        MatrixCase(fraction: .twoThirds, direction: .right, currentFrame: nil, expected: .frame(QuartzRect(x: 700, y: 38, width: 1020, height: 1042))),
        MatrixCase(fraction: .twoThirds, direction: .up, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 1530, height: 1042))),
        MatrixCase(fraction: .twoThirds, direction: .down, currentFrame: nil, expected: .frame(QuartzRect(x: 445, y: 38, width: 1020, height: 1042))),
        MatrixCase(fraction: .twoThirds, direction: .topLeft, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 1020, height: 521))),
        MatrixCase(fraction: .twoThirds, direction: .topRight, currentFrame: nil, expected: .frame(QuartzRect(x: 700, y: 38, width: 1020, height: 521))),
        MatrixCase(fraction: .twoThirds, direction: .bottomLeft, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 559, width: 1020, height: 521))),
        MatrixCase(fraction: .twoThirds, direction: .bottomRight, currentFrame: nil, expected: .frame(QuartzRect(x: 700, y: 559, width: 1020, height: 521))),

        // Half
        MatrixCase(fraction: .half, direction: .left, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 765, height: 1042))),
        MatrixCase(fraction: .half, direction: .right, currentFrame: nil, expected: .frame(QuartzRect(x: 955, y: 38, width: 765, height: 1042))),
        MatrixCase(fraction: .half, direction: .up, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 1530, height: 521))),
        MatrixCase(fraction: .half, direction: .down, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 559, width: 1530, height: 521))),
        MatrixCase(fraction: .half, direction: .topLeft, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 765, height: 521))),
        MatrixCase(fraction: .half, direction: .topRight, currentFrame: nil, expected: .frame(QuartzRect(x: 955, y: 38, width: 765, height: 521))),
        MatrixCase(fraction: .half, direction: .bottomLeft, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 559, width: 765, height: 521))),
        MatrixCase(fraction: .half, direction: .bottomRight, currentFrame: nil, expected: .frame(QuartzRect(x: 955, y: 559, width: 765, height: 521))),

        // One-Third
        MatrixCase(fraction: .oneThird, direction: .left, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 510, height: 1042))),
        MatrixCase(fraction: .oneThird, direction: .right, currentFrame: nil, expected: .frame(QuartzRect(x: 1210, y: 38, width: 510, height: 1042))),
        MatrixCase(fraction: .oneThird, direction: .up, currentFrame: nil, expected: .frame(QuartzRect(x: 700, y: 38, width: 510, height: 1042))),
        MatrixCase(fraction: .oneThird, direction: .down, currentFrame: nil, expected: .restorePreviousFrame),
        MatrixCase(fraction: .oneThird, direction: .topLeft, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 510, height: 521))),
        MatrixCase(fraction: .oneThird, direction: .topRight, currentFrame: nil, expected: .frame(QuartzRect(x: 1210, y: 38, width: 510, height: 521))),
        MatrixCase(fraction: .oneThird, direction: .bottomLeft, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 559, width: 510, height: 521))),
        MatrixCase(fraction: .oneThird, direction: .bottomRight, currentFrame: nil, expected: .frame(QuartzRect(x: 1210, y: 559, width: 510, height: 521))),

        // One-Fourth
        MatrixCase(fraction: .oneFourth, direction: .left, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 383, height: 1042))),
        MatrixCase(
            fraction: .oneFourth,
            direction: .left,
            currentFrame: QuartzRect(x: 190, y: 38, width: 383, height: 1042),
            expected: .frame(QuartzRect(x: 573, y: 38, width: 382, height: 1042))
        ),
        MatrixCase(fraction: .oneFourth, direction: .right, currentFrame: nil, expected: .frame(QuartzRect(x: 1338, y: 38, width: 382, height: 1042))),
        MatrixCase(
            fraction: .oneFourth,
            direction: .right,
            currentFrame: QuartzRect(x: 1338, y: 38, width: 382, height: 1042),
            expected: .frame(QuartzRect(x: 955, y: 38, width: 383, height: 1042))
        ),
        MatrixCase(fraction: .oneFourth, direction: .up, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 1530, height: 1042))),
        MatrixCase(fraction: .oneFourth, direction: .down, currentFrame: nil, expected: .frame(QuartzRect(x: 573, y: 38, width: 765, height: 1042))),
        MatrixCase(fraction: .oneFourth, direction: .topLeft, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 38, width: 765, height: 521))),
        MatrixCase(fraction: .oneFourth, direction: .topRight, currentFrame: nil, expected: .frame(QuartzRect(x: 955, y: 38, width: 765, height: 521))),
        MatrixCase(fraction: .oneFourth, direction: .bottomLeft, currentFrame: nil, expected: .frame(QuartzRect(x: 190, y: 559, width: 765, height: 521))),
        MatrixCase(fraction: .oneFourth, direction: .bottomRight, currentFrame: nil, expected: .frame(QuartzRect(x: 955, y: 559, width: 765, height: 521)))
    ])
    func fullFractionDirectionMatrix(_ testCase: MatrixCase) {
        let result = calculator.calculate(
            fraction: testCase.fraction,
            direction: testCase.direction,
            usableBounds: Self.stageBounds,
            currentWindowFrame: testCase.currentFrame,
            windowGapPoints: 0.0
        )
        #expect(result == testCase.expected)
    }

    @Test("Adjacent fractional columns tile cleanly with exact windowGapPoints separation")
    func tilingWithWindowGaps() {
        let bounds = QuartzRect(x: 0, y: 0, width: 1240, height: 820)
        let gap = 10.0

        guard case .frame(let leftTwoThirds) = calculator.calculate(
            fraction: .twoThirds,
            direction: .left,
            usableBounds: bounds,
            windowGapPoints: gap
        ),
        case .frame(let rightOneThird) = calculator.calculate(
            fraction: .oneThird,
            direction: .right,
            usableBounds: bounds,
            windowGapPoints: gap
        ),
        case .frame(let leftOneThird) = calculator.calculate(
            fraction: .oneThird,
            direction: .left,
            usableBounds: bounds,
            windowGapPoints: gap
        ),
        case .frame(let centerOneThird) = calculator.calculate(
            fraction: .oneThird,
            direction: .up,
            usableBounds: bounds,
            windowGapPoints: gap
        ) else {
            Issue.record("Expected frame results for fractional third tiles")
            return
        }

        #expect(leftTwoThirds == QuartzRect(x: 10, y: 10, width: 810, height: 800))
        #expect(rightOneThird == QuartzRect(x: 830, y: 10, width: 400, height: 800))
        #expect(rightOneThird.minX - leftTwoThirds.maxX == gap)

        #expect(leftOneThird == QuartzRect(x: 10, y: 10, width: 400, height: 800))
        #expect(centerOneThird == QuartzRect(x: 420, y: 10, width: 400, height: 800))
        #expect(centerOneThird.minX - leftOneThird.maxX == gap)
        #expect(rightOneThird.minX - centerOneThird.maxX == gap)
    }

    @Test("FrameHistoryStore preserves only the first pre-snap frame and clears on consume")
    func frameHistoryStoreBehavior() {
        let store = FrameHistoryStore()
        let original = QuartzRect(x: 100, y: 100, width: 600, height: 500)
        let intermediate = QuartzRect(x: 190, y: 38, width: 1020, height: 1042)

        store.recordOriginalFrameIfAbsent(original, for: 42)
        store.recordOriginalFrameIfAbsent(intermediate, for: 42)
        #expect(store.previousFrame(for: 42) == original)

        let consumed = store.consumePreviousFrame(for: 42)
        #expect(consumed == original)
        #expect(store.previousFrame(for: 42) == nil)
    }

    struct DropZoneCase: Sendable {
        let name: String
        let fraction: WidthFraction
        let cursor: QuartzPoint
        let enableCorners: Bool
        let expectedZone: SnapDropZone
        let expectedFrame: QuartzRect
    }

    @Test("Resolves positional drop zones and frames across all width fractions", arguments: [
        // Small top-center 100% Full Stage hotspot (works on every chord, including cursor inside menu bar)
        DropZoneCase(
            name: "1/3 top-center hotspot maximizes to 100%",
            fraction: .oneThird,
            cursor: QuartzPoint(x: 955, y: 50),
            enableCorners: true,
            expectedZone: .fullStage,
            expectedFrame: QuartzRect(x: 190, y: 38, width: 1530, height: 1042)
        ),
        DropZoneCase(
            name: "2/3 cursor in menu bar above center maximizes to 100%",
            fraction: .twoThirds,
            cursor: QuartzPoint(x: 955, y: 12),
            enableCorners: true,
            expectedZone: .fullStage,
            expectedFrame: QuartzRect(x: 190, y: 38, width: 1530, height: 1042)
        ),

        // Upper-center below the 44pt hotspot stays full-height horizontal spot (title-bar drag ergonomics)
        DropZoneCase(
            name: "1/3 upper-center below hotspot resolves Center 1/3",
            fraction: .oneThird,
            cursor: QuartzPoint(x: 955, y: 110),
            enableCorners: true,
            expectedZone: .center,
            expectedFrame: QuartzRect(x: 700, y: 38, width: 510, height: 1042)
        ),
        DropZoneCase(
            name: "1/2 upper-center below hotspot resolves Center 2/4",
            fraction: .half,
            cursor: QuartzPoint(x: 955, y: 110),
            enableCorners: true,
            expectedZone: .center,
            expectedFrame: QuartzRect(x: 573, y: 38, width: 765, height: 1042)
        ),

        // One-Third horizontal spots (Left, Center, Right)
        DropZoneCase(
            name: "1/3 left spot",
            fraction: .oneThird,
            cursor: QuartzPoint(x: 350, y: 500),
            enableCorners: true,
            expectedZone: .left,
            expectedFrame: QuartzRect(x: 190, y: 38, width: 510, height: 1042)
        ),
        DropZoneCase(
            name: "1/3 center spot",
            fraction: .oneThird,
            cursor: QuartzPoint(x: 955, y: 500),
            enableCorners: true,
            expectedZone: .center,
            expectedFrame: QuartzRect(x: 700, y: 38, width: 510, height: 1042)
        ),
        DropZoneCase(
            name: "1/3 right spot",
            fraction: .oneThird,
            cursor: QuartzPoint(x: 1500, y: 500),
            enableCorners: true,
            expectedZone: .right,
            expectedFrame: QuartzRect(x: 1210, y: 38, width: 510, height: 1042)
        ),

        // Two-Thirds horizontal spots (Left 2/3 and Right 2/3 only)
        DropZoneCase(
            name: "2/3 left half of screen resolves Left 2/3",
            fraction: .twoThirds,
            cursor: QuartzPoint(x: 850, y: 500),
            enableCorners: true,
            expectedZone: .left,
            expectedFrame: QuartzRect(x: 190, y: 38, width: 1020, height: 1042)
        ),
        DropZoneCase(
            name: "2/3 right half of screen resolves Right 2/3",
            fraction: .twoThirds,
            cursor: QuartzPoint(x: 1050, y: 500),
            enableCorners: true,
            expectedZone: .right,
            expectedFrame: QuartzRect(x: 700, y: 38, width: 1020, height: 1042)
        ),

        // Half horizontal spots (Left 1/2, Center 2/4, Right 1/2)
        DropZoneCase(
            name: "1/2 left spot",
            fraction: .half,
            cursor: QuartzPoint(x: 400, y: 500),
            enableCorners: true,
            expectedZone: .left,
            expectedFrame: QuartzRect(x: 190, y: 38, width: 765, height: 1042)
        ),
        DropZoneCase(
            name: "1/2 center spot resolves Center 2/4",
            fraction: .half,
            cursor: QuartzPoint(x: 955, y: 500),
            enableCorners: true,
            expectedZone: .center,
            expectedFrame: QuartzRect(x: 573, y: 38, width: 765, height: 1042)
        ),
        DropZoneCase(
            name: "1/2 right spot",
            fraction: .half,
            cursor: QuartzPoint(x: 1500, y: 500),
            enableCorners: true,
            expectedZone: .right,
            expectedFrame: QuartzRect(x: 955, y: 38, width: 765, height: 1042)
        ),

        // One-Fourth horizontal spots (4 columns)
        DropZoneCase(
            name: "1/4 column 1",
            fraction: .oneFourth,
            cursor: QuartzPoint(x: 300, y: 500),
            enableCorners: true,
            expectedZone: .quarterColumn(.first),
            expectedFrame: QuartzRect(x: 190, y: 38, width: 383, height: 1042)
        ),
        DropZoneCase(
            name: "1/4 column 2",
            fraction: .oneFourth,
            cursor: QuartzPoint(x: 700, y: 500),
            enableCorners: true,
            expectedZone: .quarterColumn(.second),
            expectedFrame: QuartzRect(x: 573, y: 38, width: 382, height: 1042)
        ),
        DropZoneCase(
            name: "1/4 column 3",
            fraction: .oneFourth,
            cursor: QuartzPoint(x: 1100, y: 500),
            enableCorners: true,
            expectedZone: .quarterColumn(.third),
            expectedFrame: QuartzRect(x: 955, y: 38, width: 383, height: 1042)
        ),
        DropZoneCase(
            name: "1/4 column 4",
            fraction: .oneFourth,
            cursor: QuartzPoint(x: 1600, y: 500),
            enableCorners: true,
            expectedZone: .quarterColumn(.fourth),
            expectedFrame: QuartzRect(x: 1338, y: 38, width: 382, height: 1042)
        ),

        // 4 Outer Screen Corners (enabled vs disabled)
        DropZoneCase(
            name: "1/3 top-left corner",
            fraction: .oneThird,
            cursor: QuartzPoint(x: 250, y: 80),
            enableCorners: true,
            expectedZone: .corner(.topLeft),
            expectedFrame: QuartzRect(x: 190, y: 38, width: 510, height: 521)
        ),
        DropZoneCase(
            name: "1/2 bottom-right corner",
            fraction: .half,
            cursor: QuartzPoint(x: 1650, y: 1030),
            enableCorners: true,
            expectedZone: .corner(.bottomRight),
            expectedFrame: QuartzRect(x: 955, y: 559, width: 765, height: 521)
        ),
        DropZoneCase(
            name: "2/3 top-right corner",
            fraction: .twoThirds,
            cursor: QuartzPoint(x: 1650, y: 80),
            enableCorners: true,
            expectedZone: .corner(.topRight),
            expectedFrame: QuartzRect(x: 700, y: 38, width: 1020, height: 521)
        ),
        DropZoneCase(
            name: "1/4 bottom-left corner uses Col 1 x bottom half",
            fraction: .oneFourth,
            cursor: QuartzPoint(x: 250, y: 1030),
            enableCorners: true,
            expectedZone: .corner(.bottomLeft),
            expectedFrame: QuartzRect(x: 190, y: 559, width: 383, height: 521)
        ),
        DropZoneCase(
            name: "Corner disabled falls back to full-height column",
            fraction: .oneThird,
            cursor: QuartzPoint(x: 250, y: 80),
            enableCorners: false,
            expectedZone: .left,
            expectedFrame: QuartzRect(x: 190, y: 38, width: 510, height: 1042)
        ),

        // Cursor clamped from Stage Manager strip resolves left spot cleanly
        DropZoneCase(
            name: "Cursor inside Stage Manager left strip clamps to Left 1/3",
            fraction: .oneThird,
            cursor: QuartzPoint(x: 40, y: 500),
            enableCorners: true,
            expectedZone: .left,
            expectedFrame: QuartzRect(x: 190, y: 38, width: 510, height: 1042)
        )
    ])
    func dropZoneResolutionAndFrames(_ testCase: DropZoneCase) {
        let zone = calculator.resolveDropZone(
            fraction: testCase.fraction,
            cursorLocation: testCase.cursor,
            usableBounds: Self.stageBounds,
            enableCornerZones: testCase.enableCorners
        )
        #expect(zone == testCase.expectedZone)

        let frame = calculator.calculateDropFrame(
            fraction: testCase.fraction,
            cursorLocation: testCase.cursor,
            usableBounds: Self.stageBounds,
            windowGapPoints: 0.0,
            enableCornerZones: testCase.enableCorners
        )
        #expect(frame == testCase.expectedFrame)
    }

    @Test("Center 2/4 tiles flush with Col 1 (1/4) and Col 4 (1/4) using exact windowGapPoints")
    func centerTwoFourthsTilesWithQuarterColumnsAndGaps() {
        let bounds = QuartzRect(x: 0, y: 0, width: 1240, height: 820)
        let gap = 10.0

        let col1 = calculator.calculate(
            fraction: .oneFourth,
            dropZone: .quarterColumn(.first),
            usableBounds: bounds,
            windowGapPoints: gap
        )
        let centerTwoFourths = calculator.calculate(
            fraction: .half,
            dropZone: .center,
            usableBounds: bounds,
            windowGapPoints: gap
        )
        let col4 = calculator.calculate(
            fraction: .oneFourth,
            dropZone: .quarterColumn(.fourth),
            usableBounds: bounds,
            windowGapPoints: gap
        )

        #expect(centerTwoFourths.minX - col1.maxX == gap)
        #expect(col4.minX - centerTwoFourths.maxX == gap)
        #expect(col1.height == 800)
        #expect(centerTwoFourths.height == 800)
        #expect(col4.height == 800)
    }
}
