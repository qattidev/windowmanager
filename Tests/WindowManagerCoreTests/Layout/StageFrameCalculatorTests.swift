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
}
