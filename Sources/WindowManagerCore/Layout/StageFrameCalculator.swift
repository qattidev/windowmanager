import Foundation

public struct StageFrameCalculator: Sendable {
    private static let toggleMatchTolerance: Double = 4.0
    private static let topMaximizeMaxHeight: Double = 44.0
    private static let topMaximizeHeightRatio: Double = 0.06
    private static let topMaximizeMinNormX: Double = 0.38
    private static let topMaximizeMaxNormX: Double = 0.62
    private static let cornerMaxHeight: Double = 130.0
    private static let cornerHeightRatio: Double = 0.16
    private static let cornerWidthRatio: Double = 0.22

    public init() {}

    public func calculate(
        fraction: WidthFraction,
        direction: SnapDirection,
        usableBounds: QuartzRect,
        currentWindowFrame: QuartzRect? = nil,
        windowGapPoints: Double = 0.0
    ) -> SnapCalculationResult {
        let grid = StageGrid(usableBounds: usableBounds, windowGapPoints: windowGapPoints)

        switch fraction {
        case .twoThirds:
            switch direction {
            case .left:
                return .frame(QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.leftTwoThirdsWidth, height: grid.fullHeight))
            case .right:
                return .frame(QuartzRect(x: grid.col2X, y: grid.fullY, width: grid.rightTwoThirdsWidth, height: grid.fullHeight))
            case .up:
                return .frame(grid.fullStageRect)
            case .down:
                return .frame(QuartzRect(x: grid.centeredTwoThirdsX, y: grid.fullY, width: grid.leftTwoThirdsWidth, height: grid.fullHeight))
            case .topLeft:
                return .frame(QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.leftTwoThirdsWidth, height: grid.topHeight))
            case .topRight:
                return .frame(QuartzRect(x: grid.col2X, y: grid.fullY, width: grid.rightTwoThirdsWidth, height: grid.topHeight))
            case .bottomLeft:
                return .frame(QuartzRect(x: grid.fullX, y: grid.bottomY, width: grid.leftTwoThirdsWidth, height: grid.bottomHeight))
            case .bottomRight:
                return .frame(QuartzRect(x: grid.col2X, y: grid.bottomY, width: grid.rightTwoThirdsWidth, height: grid.bottomHeight))
            }

        case .half:
            switch direction {
            case .left:
                return .frame(QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.halfLeftWidth, height: grid.fullHeight))
            case .right:
                return .frame(QuartzRect(x: grid.halfRightX, y: grid.fullY, width: grid.halfRightWidth, height: grid.fullHeight))
            case .up:
                return .frame(QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.fullWidth, height: grid.topHeight))
            case .down:
                return .frame(QuartzRect(x: grid.fullX, y: grid.bottomY, width: grid.fullWidth, height: grid.bottomHeight))
            case .topLeft:
                return .frame(QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.halfLeftWidth, height: grid.topHeight))
            case .topRight:
                return .frame(QuartzRect(x: grid.halfRightX, y: grid.fullY, width: grid.halfRightWidth, height: grid.topHeight))
            case .bottomLeft:
                return .frame(QuartzRect(x: grid.fullX, y: grid.bottomY, width: grid.halfLeftWidth, height: grid.bottomHeight))
            case .bottomRight:
                return .frame(QuartzRect(x: grid.halfRightX, y: grid.bottomY, width: grid.halfRightWidth, height: grid.bottomHeight))
            }

        case .oneThird:
            switch direction {
            case .left:
                return .frame(QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.leftThirdWidth, height: grid.fullHeight))
            case .right:
                return .frame(QuartzRect(x: grid.col3X, y: grid.fullY, width: grid.rightThirdWidth, height: grid.fullHeight))
            case .up:
                return .frame(QuartzRect(x: grid.col2X, y: grid.fullY, width: grid.centerThirdWidth, height: grid.fullHeight))
            case .down:
                return .restorePreviousFrame
            case .topLeft:
                return .frame(QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.leftThirdWidth, height: grid.topHeight))
            case .topRight:
                return .frame(QuartzRect(x: grid.col3X, y: grid.fullY, width: grid.rightThirdWidth, height: grid.topHeight))
            case .bottomLeft:
                return .frame(QuartzRect(x: grid.fullX, y: grid.bottomY, width: grid.leftThirdWidth, height: grid.bottomHeight))
            case .bottomRight:
                return .frame(QuartzRect(x: grid.col3X, y: grid.bottomY, width: grid.rightThirdWidth, height: grid.bottomHeight))
            }

        case .oneFourth:
            switch direction {
            case .left:
                let col1 = grid.quarterColumnRect(.first, y: grid.fullY, height: grid.fullHeight)
                let col2 = grid.quarterColumnRect(.second, y: grid.fullY, height: grid.fullHeight)
                if let current = currentWindowFrame,
                   current.approximatelyEquals(col1, tolerance: Self.toggleMatchTolerance) {
                    return .frame(col2)
                }
                return .frame(col1)
            case .right:
                let col4 = grid.quarterColumnRect(.fourth, y: grid.fullY, height: grid.fullHeight)
                let col3 = grid.quarterColumnRect(.third, y: grid.fullY, height: grid.fullHeight)
                if let current = currentWindowFrame,
                   current.approximatelyEquals(col4, tolerance: Self.toggleMatchTolerance) {
                    return .frame(col3)
                }
                return .frame(col4)
            case .up:
                return .frame(grid.fullStageRect)
            case .down:
                return .frame(QuartzRect(x: grid.centeredHalfX, y: grid.fullY, width: grid.halfLeftWidth, height: grid.fullHeight))
            case .topLeft:
                return .frame(QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.halfLeftWidth, height: grid.topHeight))
            case .topRight:
                return .frame(QuartzRect(x: grid.halfRightX, y: grid.fullY, width: grid.halfRightWidth, height: grid.topHeight))
            case .bottomLeft:
                return .frame(QuartzRect(x: grid.fullX, y: grid.bottomY, width: grid.halfLeftWidth, height: grid.bottomHeight))
            case .bottomRight:
                return .frame(QuartzRect(x: grid.halfRightX, y: grid.bottomY, width: grid.halfRightWidth, height: grid.bottomHeight))
            }
        }
    }

    public func resolveDropZone(
        fraction: WidthFraction,
        cursorLocation: QuartzPoint,
        usableBounds: QuartzRect,
        enableCornerZones: Bool = true
    ) -> SnapDropZone {
        guard usableBounds.width > 0, usableBounds.height > 0 else {
            return fraction == .oneFourth ? .quarterColumn(.first) : .left
        }

        let clampedX = min(max(cursorLocation.x, usableBounds.minX), usableBounds.maxX)
        let clampedY = min(max(cursorLocation.y, usableBounds.minY), usableBounds.maxY)
        let normX = (clampedX - usableBounds.minX) / usableBounds.width

        // Small top-center hotspot expands to 100% Full Stage across all modifier chords.
        let topMaximizeHeight = min(Self.topMaximizeMaxHeight, usableBounds.height * Self.topMaximizeHeightRatio)
        if clampedY <= usableBounds.minY + topMaximizeHeight &&
            normX >= Self.topMaximizeMinNormX &&
            normX <= Self.topMaximizeMaxNormX {
            return .fullStage
        }

        if enableCornerZones {
            let cornerHeight = min(Self.cornerMaxHeight, usableBounds.height * Self.cornerHeightRatio)
            let isTop = clampedY < usableBounds.minY + cornerHeight
            let isBottom = clampedY > usableBounds.maxY - cornerHeight
            let isLeftCorner = normX < Self.cornerWidthRatio
            let isRightCorner = normX > (1.0 - Self.cornerWidthRatio)

            if isTop && isLeftCorner {
                return .corner(.topLeft)
            }
            if isTop && isRightCorner {
                return .corner(.topRight)
            }
            if isBottom && isLeftCorner {
                return .corner(.bottomLeft)
            }
            if isBottom && isRightCorner {
                return .corner(.bottomRight)
            }
        }

        switch fraction {
        case .twoThirds:
            return normX < 0.5 ? .left : .right

        case .half, .oneThird:
            if normX < (1.0 / 3.0) {
                return .left
            }
            if normX < (2.0 / 3.0) {
                return .center
            }
            return .right

        case .oneFourth:
            if normX < 0.25 {
                return .quarterColumn(.first)
            }
            if normX < 0.50 {
                return .quarterColumn(.second)
            }
            if normX < 0.75 {
                return .quarterColumn(.third)
            }
            return .quarterColumn(.fourth)
        }
    }

    public func calculate(
        fraction: WidthFraction,
        dropZone: SnapDropZone,
        usableBounds: QuartzRect,
        windowGapPoints: Double = 0.0
    ) -> QuartzRect {
        let grid = StageGrid(usableBounds: usableBounds, windowGapPoints: windowGapPoints)

        switch dropZone {
        case .fullStage:
            return grid.fullStageRect

        case .left:
            switch fraction {
            case .twoThirds:
                return QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.leftTwoThirdsWidth, height: grid.fullHeight)
            case .half:
                return QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.halfLeftWidth, height: grid.fullHeight)
            case .oneThird:
                return QuartzRect(x: grid.fullX, y: grid.fullY, width: grid.leftThirdWidth, height: grid.fullHeight)
            case .oneFourth:
                return grid.quarterColumnRect(.first, y: grid.fullY, height: grid.fullHeight)
            }

        case .center:
            switch fraction {
            case .oneThird:
                return QuartzRect(x: grid.col2X, y: grid.fullY, width: grid.centerThirdWidth, height: grid.fullHeight)
            case .half, .oneFourth:
                // Align Center 2/4 exactly with quarter Columns 2 + 3 so Col 1 + Center 2/4 + Col 4 tile cleanly.
                return QuartzRect(x: grid.q2X, y: grid.fullY, width: grid.centerTwoFourthsWidth, height: grid.fullHeight)
            case .twoThirds:
                return QuartzRect(x: grid.centeredTwoThirdsX, y: grid.fullY, width: grid.leftTwoThirdsWidth, height: grid.fullHeight)
            }

        case .right:
            switch fraction {
            case .twoThirds:
                return QuartzRect(x: grid.col2X, y: grid.fullY, width: grid.rightTwoThirdsWidth, height: grid.fullHeight)
            case .half:
                return QuartzRect(x: grid.halfRightX, y: grid.fullY, width: grid.halfRightWidth, height: grid.fullHeight)
            case .oneThird:
                return QuartzRect(x: grid.col3X, y: grid.fullY, width: grid.rightThirdWidth, height: grid.fullHeight)
            case .oneFourth:
                return grid.quarterColumnRect(.fourth, y: grid.fullY, height: grid.fullHeight)
            }

        case .quarterColumn(let column):
            return grid.quarterColumnRect(column, y: grid.fullY, height: grid.fullHeight)

        case .corner(let corner):
            let isTop = corner == .topLeft || corner == .topRight
            let isLeft = corner == .topLeft || corner == .bottomLeft
            let y = isTop ? grid.fullY : grid.bottomY
            let height = isTop ? grid.topHeight : grid.bottomHeight

            switch fraction {
            case .twoThirds:
                return QuartzRect(
                    x: isLeft ? grid.fullX : grid.col2X,
                    y: y,
                    width: isLeft ? grid.leftTwoThirdsWidth : grid.rightTwoThirdsWidth,
                    height: height
                )
            case .half:
                return QuartzRect(
                    x: isLeft ? grid.fullX : grid.halfRightX,
                    y: y,
                    width: isLeft ? grid.halfLeftWidth : grid.halfRightWidth,
                    height: height
                )
            case .oneThird:
                return QuartzRect(
                    x: isLeft ? grid.fullX : grid.col3X,
                    y: y,
                    width: isLeft ? grid.leftThirdWidth : grid.rightThirdWidth,
                    height: height
                )
            case .oneFourth:
                return grid.quarterColumnRect(isLeft ? .first : .fourth, y: y, height: height)
            }
        }
    }

    public func calculateDropFrame(
        fraction: WidthFraction,
        cursorLocation: QuartzPoint,
        usableBounds: QuartzRect,
        windowGapPoints: Double = 0.0,
        enableCornerZones: Bool = true
    ) -> QuartzRect {
        let zone = resolveDropZone(
            fraction: fraction,
            cursorLocation: cursorLocation,
            usableBounds: usableBounds,
            enableCornerZones: enableCornerZones
        )
        return calculate(
            fraction: fraction,
            dropZone: zone,
            usableBounds: usableBounds,
            windowGapPoints: windowGapPoints
        )
    }
}

private struct StageGrid: Sendable {
    let fullX: Double
    let fullMaxX: Double
    let fullY: Double
    let fullMaxY: Double
    let fullWidth: Double
    let fullHeight: Double

    let topHeight: Double
    let bottomY: Double
    let bottomHeight: Double

    let halfLeftWidth: Double
    let halfRightX: Double
    let halfRightWidth: Double
    let centeredHalfX: Double

    let col2X: Double
    let col3X: Double
    let leftThirdWidth: Double
    let centerThirdWidth: Double
    let rightThirdWidth: Double
    let leftTwoThirdsWidth: Double
    let rightTwoThirdsWidth: Double
    let centeredTwoThirdsX: Double

    let q1MaxX: Double
    let q2X: Double
    let q2MaxX: Double
    let q3X: Double
    let q3MaxX: Double
    let q4X: Double
    let centerTwoFourthsWidth: Double

    let fullStageRect: QuartzRect

    init(usableBounds: QuartzRect, windowGapPoints: Double) {
        let gap = max(0.0, windowGapPoints)
        let inner = usableBounds.insetBy(dx: gap, dy: gap)

        fullX = inner.minX.rounded()
        fullMaxX = inner.maxX.rounded()
        fullY = inner.minY.rounded()
        fullMaxY = inner.maxY.rounded()
        fullHeight = max(0, fullMaxY - fullY)
        fullWidth = max(0, fullMaxX - fullX)

        // Vertical half rows shared by half-height snaps and corner diagonals.
        let topMaxY = (inner.minY + (inner.height - gap) / 2.0).rounded()
        bottomY = (topMaxY + gap).rounded()
        topHeight = max(0, topMaxY - fullY)
        bottomHeight = max(0, fullMaxY - bottomY)

        // Horizontal two-column grid.
        let halfLeftMaxX = (inner.minX + (inner.width - gap) / 2.0).rounded()
        halfRightX = (halfLeftMaxX + gap).rounded()
        halfLeftWidth = max(0, halfLeftMaxX - fullX)
        halfRightWidth = max(0, fullMaxX - halfRightX)
        centeredHalfX = (inner.minX + (inner.width - halfLeftWidth) / 2.0).rounded()

        // Horizontal three-column grid aligned so 2/3 + 1/3 and 1/3 + 1/3 + 1/3 tile cleanly.
        let thirdUnit = (inner.width - 2.0 * gap) / 3.0
        let col1MaxX = (inner.minX + thirdUnit).rounded()
        col2X = (col1MaxX + gap).rounded()
        let col2MaxX = (inner.minX + 2.0 * thirdUnit + gap).rounded()
        col3X = (col2MaxX + gap).rounded()

        leftThirdWidth = max(0, col1MaxX - fullX)
        centerThirdWidth = max(0, col2MaxX - col2X)
        rightThirdWidth = max(0, fullMaxX - col3X)
        leftTwoThirdsWidth = max(0, col2MaxX - fullX)
        rightTwoThirdsWidth = max(0, fullMaxX - col2X)
        centeredTwoThirdsX = (inner.minX + (inner.width - leftTwoThirdsWidth) / 2.0).rounded()

        // Horizontal four-column grid for quarter columns and centered 2/4 tiling.
        let quarterUnit = (inner.width - 3.0 * gap) / 4.0
        q1MaxX = (inner.minX + quarterUnit).rounded()
        q2X = (q1MaxX + gap).rounded()
        q2MaxX = (inner.minX + 2.0 * quarterUnit + gap).rounded()
        q3X = (q2MaxX + gap).rounded()
        q3MaxX = (inner.minX + 3.0 * quarterUnit + 2.0 * gap).rounded()
        q4X = (q3MaxX + gap).rounded()
        centerTwoFourthsWidth = max(0, q3MaxX - q2X)

        fullStageRect = QuartzRect(x: fullX, y: fullY, width: fullWidth, height: fullHeight)
    }

    func quarterColumnRect(_ column: QuarterColumn, y: Double, height: Double) -> QuartzRect {
        switch column {
        case .first:
            return QuartzRect(x: fullX, y: y, width: max(0, q1MaxX - fullX), height: height)
        case .second:
            return QuartzRect(x: q2X, y: y, width: max(0, q2MaxX - q2X), height: height)
        case .third:
            return QuartzRect(x: q3X, y: y, width: max(0, q3MaxX - q3X), height: height)
        case .fourth:
            return QuartzRect(x: q4X, y: y, width: max(0, fullMaxX - q4X), height: height)
        }
    }
}
