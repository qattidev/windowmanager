import CoreGraphics
import Foundation

public struct QuartzPoint: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public init(_ cgPoint: CGPoint) {
        self.x = cgPoint.x
        self.y = cgPoint.y
    }

    public var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

public struct QuartzSize: Codable, Equatable, Hashable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public init(_ cgSize: CGSize) {
        self.width = cgSize.width
        self.height = cgSize.height
    }

    public var cgSize: CGSize { CGSize(width: width, height: height) }
}

public struct QuartzRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(_ cgRect: CGRect) {
        self.x = cgRect.origin.x
        self.y = cgRect.origin.y
        self.width = cgRect.size.width
        self.height = cgRect.size.height
    }

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2.0 }
    public var midY: Double { y + height / 2.0 }
    public var center: QuartzPoint { QuartzPoint(x: midX, y: midY) }
    public var area: Double { max(0, width) * max(0, height) }
    public var origin: QuartzPoint { QuartzPoint(x: x, y: y) }
    public var size: QuartzSize { QuartzSize(width: width, height: height) }
    public var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }

    public func contains(_ point: QuartzPoint) -> Bool {
        point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }

    public func intersection(_ other: QuartzRect) -> QuartzRect? {
        let left = max(minX, other.minX)
        let top = max(minY, other.minY)
        let right = min(maxX, other.maxX)
        let bottom = min(maxY, other.maxY)
        guard right > left, bottom > top else {
            return nil
        }
        return QuartzRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    public func insetBy(dx: Double, dy: Double) -> QuartzRect {
        QuartzRect(
            x: x + dx,
            y: y + dy,
            width: max(0, width - 2 * dx),
            height: max(0, height - 2 * dy)
        )
    }

    public func approximatelyEquals(_ other: QuartzRect, tolerance: Double = 2.0) -> Bool {
        abs(x - other.x) <= tolerance &&
        abs(y - other.y) <= tolerance &&
        abs(width - other.width) <= tolerance &&
        abs(height - other.height) <= tolerance
    }

    public static func fromAppKit(_ appKitRect: CGRect, primaryDisplayHeight: Double) -> QuartzRect {
        QuartzRect(
            x: appKitRect.origin.x,
            y: primaryDisplayHeight - appKitRect.maxY,
            width: appKitRect.size.width,
            height: appKitRect.size.height
        )
    }

    public func toAppKit(primaryDisplayHeight: Double) -> CGRect {
        CGRect(
            x: x,
            y: primaryDisplayHeight - maxY,
            width: width,
            height: height
        )
    }
}

/// Coordinates normalized to [0.0 ... 1.0] relative to a display's usable Stage bounds.
public struct NormalizedRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public static func from(frame: QuartzRect, within bounds: QuartzRect) -> NormalizedRect {
        guard bounds.width > 0, bounds.height > 0 else {
            return NormalizedRect(x: 0, y: 0, width: 1, height: 1)
        }
        return NormalizedRect(
            x: (frame.x - bounds.x) / bounds.width,
            y: (frame.y - bounds.y) / bounds.height,
            width: frame.width / bounds.width,
            height: frame.height / bounds.height
        )
    }

    public func resolve(within bounds: QuartzRect) -> QuartzRect {
        QuartzRect(
            x: (bounds.x + x * bounds.width).rounded(),
            y: (bounds.y + y * bounds.height).rounded(),
            width: (width * bounds.width).rounded(),
            height: (height * bounds.height).rounded()
        )
    }
}

public enum DockEdge: String, Codable, Equatable, Sendable {
    case left
    case bottom
    case right
    case hiddenOrNone
}

public struct DisplayDescriptor: Codable, Equatable, Sendable {
    public let uuid: String
    public let isPrimary: Bool
    public let fullFrame: QuartzRect
    public let visibleFrame: QuartzRect
    public let dockEdge: DockEdge

    public init(
        uuid: String,
        isPrimary: Bool,
        fullFrame: QuartzRect,
        visibleFrame: QuartzRect,
        dockEdge: DockEdge
    ) {
        self.uuid = uuid
        self.isPrimary = isPrimary
        self.fullFrame = fullFrame
        self.visibleFrame = visibleFrame
        self.dockEdge = dockEdge
    }
}

public enum WidthFraction: String, Codable, CaseIterable, Sendable {
    case twoThirds
    case half
    case oneThird
    case oneFourth
}

public enum SnapDirection: String, Codable, CaseIterable, Sendable {
    case left
    case right
    case up
    case down
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
}

public enum CornerPosition: String, Codable, CaseIterable, Sendable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
}

public enum QuarterColumn: Int, Codable, CaseIterable, Sendable {
    case first = 0
    case second = 1
    case third = 2
    case fourth = 3
}

public enum SnapDropZone: Equatable, Hashable, Sendable {
    case fullStage
    case left
    case center
    case right
    case quarterColumn(QuarterColumn)
    case corner(CornerPosition)
}

public struct ModifierChord: Codable, Equatable, Hashable, Sendable {
    public var control: Bool
    public var option: Bool
    public var shift: Bool
    public var command: Bool

    public init(
        control: Bool = false,
        option: Bool = false,
        shift: Bool = false,
        command: Bool = false
    ) {
        self.control = control
        self.option = option
        self.shift = shift
        self.command = command
    }

    public var isEmpty: Bool {
        !control && !option && !shift && !command
    }

    public var displaySymbols: String {
        var result = ""
        if control { result += "⌃" }
        if option { result += "⌥" }
        if shift { result += "⇧" }
        if command { result += "⌘" }
        return result
    }

    public static let optionShift = ModifierChord(option: true, shift: true)
    public static let controlOption = ModifierChord(control: true, option: true)
    public static let controlShift = ModifierChord(control: true, shift: true)
    public static let controlOptionShift = ModifierChord(control: true, option: true, shift: true)
}
