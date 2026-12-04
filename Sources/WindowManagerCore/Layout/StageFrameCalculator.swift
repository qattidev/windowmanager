import Foundation

public struct StageFrameCalculator: Sendable {
    private static let toggleMatchTolerance: Double = 4.0

    public init() {}

    public func calculate(
        fraction: WidthFraction,
        direction: SnapDirection,
        usableBounds: QuartzRect,
        currentWindowFrame: QuartzRect? = nil,
        windowGapPoints: Double = 0.0
    ) -> SnapCalculationResult {
        let gap = max(0.0, windowGapPoints)
        let inner = usableBounds.insetBy(dx: gap, dy: gap)

        let fullX = inner.minX.rounded()
        let fullMaxX = inner.maxX.rounded()
        let fullY = inner.minY.rounded()
        let fullMaxY = inner.maxY.rounded()
        let fullHeight = max(0, fullMaxY - fullY)
        let fullWidth = max(0, fullMaxX - fullX)

        // Vertical half rows shared by half-height snaps and corner diagonals.
        let topMaxY = (inner.minY + (inner.height - gap) / 2.0).rounded()
        let bottomY = (topMaxY + gap).rounded()
        let topHeight = max(0, topMaxY - fullY)
        let bottomHeight = max(0, fullMaxY - bottomY)

        // Horizontal two-column grid.
        let halfLeftMaxX = (inner.minX + (inner.width - gap) / 2.0).rounded()
        let halfRightX = (halfLeftMaxX + gap).rounded()
        let halfLeftWidth = max(0, halfLeftMaxX - fullX)
        let halfRightWidth = max(0, fullMaxX - halfRightX)

        // Horizontal three-column grid aligned so 2/3 + 1/3 and 1/3 + 1/3 + 1/3 tile cleanly.
        let thirdUnit = (inner.width - 2.0 * gap) / 3.0
        let col1MaxX = (inner.minX + thirdUnit).rounded()
        let col2X = (col1MaxX + gap).rounded()
        let col2MaxX = (inner.minX + 2.0 * thirdUnit + gap).rounded()
        let col3X = (col2MaxX + gap).rounded()

        let leftThirdWidth = max(0, col1MaxX - fullX)
        let centerThirdWidth = max(0, col2MaxX - col2X)
        let rightThirdWidth = max(0, fullMaxX - col3X)
        let leftTwoThirdsWidth = max(0, col2MaxX - fullX)
        let rightTwoThirdsWidth = max(0, fullMaxX - col2X)

        // Horizontal four-column grid for quarter columns.
        let quarterUnit = (inner.width - 3.0 * gap) / 4.0
        let q1MaxX = (inner.minX + quarterUnit).rounded()
        let q2X = (q1MaxX + gap).rounded()
        let q2MaxX = (inner.minX + 2.0 * quarterUnit + gap).rounded()
        let q3X = (q2MaxX + gap).rounded()
        let q3MaxX = (inner.minX + 3.0 * quarterUnit + 2.0 * gap).rounded()
        let q4X = (q3MaxX + gap).rounded()

        let fullStageRect = QuartzRect(x: fullX, y: fullY, width: fullWidth, height: fullHeight)

        switch fraction {
        case .twoThirds:
            switch direction {
            case .left:
                return .frame(QuartzRect(x: fullX, y: fullY, width: leftTwoThirdsWidth, height: fullHeight))
            case .right:
                return .frame(QuartzRect(x: col2X, y: fullY, width: rightTwoThirdsWidth, height: fullHeight))
            case .up:
                return .frame(fullStageRect)
            case .down:
                let centeredX = (inner.minX + (inner.width - leftTwoThirdsWidth) / 2.0).rounded()
                return .frame(QuartzRect(x: centeredX, y: fullY, width: leftTwoThirdsWidth, height: fullHeight))
            case .topLeft:
                return .frame(QuartzRect(x: fullX, y: fullY, width: leftTwoThirdsWidth, height: topHeight))
            case .topRight:
                return .frame(QuartzRect(x: col2X, y: fullY, width: rightTwoThirdsWidth, height: topHeight))
            case .bottomLeft:
                return .frame(QuartzRect(x: fullX, y: bottomY, width: leftTwoThirdsWidth, height: bottomHeight))
            case .bottomRight:
                return .frame(QuartzRect(x: col2X, y: bottomY, width: rightTwoThirdsWidth, height: bottomHeight))
            }

        case .half:
            switch direction {
            case .left:
                return .frame(QuartzRect(x: fullX, y: fullY, width: halfLeftWidth, height: fullHeight))
            case .right:
                return .frame(QuartzRect(x: halfRightX, y: fullY, width: halfRightWidth, height: fullHeight))
            case .up:
                return .frame(QuartzRect(x: fullX, y: fullY, width: fullWidth, height: topHeight))
            case .down:
                return .frame(QuartzRect(x: fullX, y: bottomY, width: fullWidth, height: bottomHeight))
            case .topLeft:
                return .frame(QuartzRect(x: fullX, y: fullY, width: halfLeftWidth, height: topHeight))
            case .topRight:
                return .frame(QuartzRect(x: halfRightX, y: fullY, width: halfRightWidth, height: topHeight))
            case .bottomLeft:
                return .frame(QuartzRect(x: fullX, y: bottomY, width: halfLeftWidth, height: bottomHeight))
            case .bottomRight:
                return .frame(QuartzRect(x: halfRightX, y: bottomY, width: halfRightWidth, height: bottomHeight))
            }

        case .oneThird:
            switch direction {
            case .left:
                return .frame(QuartzRect(x: fullX, y: fullY, width: leftThirdWidth, height: fullHeight))
            case .right:
                return .frame(QuartzRect(x: col3X, y: fullY, width: rightThirdWidth, height: fullHeight))
            case .up:
                return .frame(QuartzRect(x: col2X, y: fullY, width: centerThirdWidth, height: fullHeight))
            case .down:
                return .restorePreviousFrame
            case .topLeft:
                return .frame(QuartzRect(x: fullX, y: fullY, width: leftThirdWidth, height: topHeight))
            case .topRight:
                return .frame(QuartzRect(x: col3X, y: fullY, width: rightThirdWidth, height: topHeight))
            case .bottomLeft:
                return .frame(QuartzRect(x: fullX, y: bottomY, width: leftThirdWidth, height: bottomHeight))
            case .bottomRight:
                return .frame(QuartzRect(x: col3X, y: bottomY, width: rightThirdWidth, height: bottomHeight))
            }

        case .oneFourth:
            switch direction {
            case .left:
                let col1 = QuartzRect(x: fullX, y: fullY, width: max(0, q1MaxX - fullX), height: fullHeight)
                let col2 = QuartzRect(x: q2X, y: fullY, width: max(0, q2MaxX - q2X), height: fullHeight)
                if let current = currentWindowFrame,
                   current.approximatelyEquals(col1, tolerance: Self.toggleMatchTolerance) {
                    return .frame(col2)
                }
                return .frame(col1)
            case .right:
                let col4 = QuartzRect(x: q4X, y: fullY, width: max(0, fullMaxX - q4X), height: fullHeight)
                let col3 = QuartzRect(x: q3X, y: fullY, width: max(0, q3MaxX - q3X), height: fullHeight)
                if let current = currentWindowFrame,
                   current.approximatelyEquals(col4, tolerance: Self.toggleMatchTolerance) {
                    return .frame(col3)
                }
                return .frame(col4)
            case .up:
                return .frame(fullStageRect)
            case .down:
                let centeredX = (inner.minX + (inner.width - halfLeftWidth) / 2.0).rounded()
                return .frame(QuartzRect(x: centeredX, y: fullY, width: halfLeftWidth, height: fullHeight))
            case .topLeft:
                return .frame(QuartzRect(x: fullX, y: fullY, width: halfLeftWidth, height: topHeight))
            case .topRight:
                return .frame(QuartzRect(x: halfRightX, y: fullY, width: halfRightWidth, height: topHeight))
            case .bottomLeft:
                return .frame(QuartzRect(x: fullX, y: bottomY, width: halfLeftWidth, height: bottomHeight))
            case .bottomRight:
                return .frame(QuartzRect(x: halfRightX, y: bottomY, width: halfRightWidth, height: bottomHeight))
            }
        }
    }
}
