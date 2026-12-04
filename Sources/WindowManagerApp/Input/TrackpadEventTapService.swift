import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import WindowManagerCore

public final class TrackpadEventTapService: InputTriggerProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var config: AppConfig
    private var classifier = GestureClassifier()
    private var dragClassifier = WindowDragClassifier()
    private let dragWindowQuery: DraggedWindowQuerying
    private var intentHandler: (@Sendable (GestureIntent) -> Void)?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var log: LogContext

    public init(
        config: AppConfig,
        dragWindowQuery: DraggedWindowQuerying = CGWindowServerDragQuery(),
        log: LogContext = LogContext(category: "TrackpadEventTapService")
    ) {
        self.config = config
        self.dragWindowQuery = dragWindowQuery
        self.log = log
    }

    deinit {
        stop(log: log)
    }

    public var onIntent: (@Sendable (GestureIntent) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return intentHandler
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            intentHandler = newValue
        }
    }

    public var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return eventTap != nil
    }

    public func updateConfig(_ newConfig: AppConfig) {
        lock.lock()
        config = newConfig
        lock.unlock()
    }

    public func start(log: LogContext) -> Bool {
        let scopedLog = log.with(["component": "TrackpadEventTapService"])
        lock.lock()
        self.log = scopedLog
        if eventTap != nil {
            lock.unlock()
            return true
        }
        lock.unlock()

        let eventMask: CGEventMask =
            (CGEventMask(1) << CGEventType.scrollWheel.rawValue) |
            (CGEventMask(1) << CGEventType.leftMouseDown.rawValue) |
            (CGEventMask(1) << CGEventType.leftMouseDragged.rawValue) |
            (CGEventMask(1) << CGEventType.leftMouseUp.rawValue) |
            (CGEventMask(1) << CGEventType.flagsChanged.rawValue) |
            (CGEventMask(1) << CGEventType.keyDown.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: Self.eventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            scopedLog.warning("Failed to create CGEventTap (Accessibility or Input Monitoring permission missing)")
            return false
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            scopedLog.error("Failed to create CFRunLoopSource for CGEventTap")
            return false
        }

        lock.lock()
        eventTap = tap
        runLoopSource = source
        lock.unlock()

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        scopedLog.info("Started TrackpadEventTapService")
        return true
    }

    public func stop(log: LogContext) {
        lock.lock()
        let tap = eventTap
        let source = runLoopSource
        eventTap = nil
        runLoopSource = nil
        classifier.reset()
        dragClassifier.reset()
        lock.unlock()

        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if tap != nil {
            log.info("Stopped TrackpadEventTapService")
        }
    }

    private static let eventTapCallback: CGEventTapCallBack = { proxy, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }
        let service = Unmanaged<TrackpadEventTapService>.fromOpaque(userInfo).takeUnretainedValue()
        return service.handleEvent(proxy: proxy, type: type, event: event)
    }

    private func handleEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            lock.lock()
            let tap = eventTap
            let currentLog = log
            lock.unlock()
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
                currentLog.warning("Re-enabled CGEventTap after disable event type=\(type.rawValue)")
            }
            return Unmanaged.passUnretained(event)
        }

        switch type {
        case .keyDown:
            return handleKeyDown(event)
        case .flagsChanged:
            return handleFlagsChanged(event)
        case .scrollWheel:
            return handleScrollWheel(event)
        case .leftMouseDown:
            return handleMouseDrag(event, phase: .down)
        case .leftMouseDragged:
            return handleMouseDrag(event, phase: .dragged)
        case .leftMouseUp:
            return handleMouseDrag(event, phase: .up)
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func handleKeyDown(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        guard keyCode == Int64(kVK_Escape) else {
            return Unmanaged.passUnretained(event)
        }

        lock.lock()
        let swipeCancel = classifier.handleEscapeKey()
        let dragCancel = dragClassifier.handleEscapeKey()
        let handler = intentHandler
        lock.unlock()

        if let cancelIntent = swipeCancel ?? dragCancel {
            handler?(cancelIntent)
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleFlagsChanged(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let chord = Self.modifierChord(from: event.flags)
        let cursorPoint = QuartzPoint(event.location)

        lock.lock()
        let swipeActive = classifier.isSessionActive
        let trackingDrag = dragClassifier.isTrackingMouseDown
        guard swipeActive || trackingDrag else {
            lock.unlock()
            return Unmanaged.passUnretained(event)
        }

        let currentConfig = config
        var intents: [GestureIntent] = []
        if swipeActive, let swipeIntent = classifier.handleModifiersChanged(chord, config: currentConfig) {
            intents.append(swipeIntent)
        }
        if trackingDrag {
            intents.append(
                contentsOf: dragClassifier.handleModifiersChanged(
                    chord,
                    cursorPoint: cursorPoint,
                    config: currentConfig,
                    windowQuery: dragWindowQuery
                )
            )
        }
        let handler = intentHandler
        lock.unlock()

        for intent in intents {
            handler?(intent)
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleMouseDrag(_ event: CGEvent, phase: MouseDragPhase) -> Unmanaged<CGEvent>? {
        lock.lock()
        let currentConfig = config
        if !currentConfig.enableModifierWindowDrag && !dragClassifier.isSessionActive {
            if phase == .up {
                dragClassifier.reset()
            }
            lock.unlock()
            return Unmanaged.passUnretained(event)
        }
        if phase == .dragged && !dragClassifier.isTrackingMouseDown {
            lock.unlock()
            return Unmanaged.passUnretained(event)
        }
        let currentLog = log
        let sample = MouseDragSample(
            phase: phase,
            cursorPoint: QuartzPoint(event.location),
            modifiers: Self.modifierChord(from: event.flags)
        )
        let intents = dragClassifier.processMouse(
            sample,
            config: currentConfig,
            windowQuery: dragWindowQuery,
            log: currentLog
        )
        let handler = intentHandler
        lock.unlock()

        if !intents.isEmpty, let handler {
            if phase == .up {
                // Defer commit until the next main runloop turn so WindowServer processes leftMouseUp first.
                DispatchQueue.main.async {
                    for intent in intents {
                        handler(intent)
                    }
                }
            } else {
                for intent in intents {
                    handler(intent)
                }
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func handleScrollWheel(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        // Fast path: pass discrete mouse wheel events and unmodified trackpad scrolling straight through.
        guard event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0 else {
            return Unmanaged.passUnretained(event)
        }

        let chord = Self.modifierChord(from: event.flags)

        lock.lock()
        if dragClassifier.isConfirmedWindowDrag {
            lock.unlock()
            return Unmanaged.passUnretained(event)
        }
        let currentConfig = config
        let wasActive = classifier.isSessionActive
        let matchesBinding = currentConfig.modifierBindings[chord] != nil
        if !wasActive && !matchesBinding {
            lock.unlock()
            return Unmanaged.passUnretained(event)
        }
        lock.unlock()

        guard let sample = Self.buildScrollSample(from: event, modifiers: chord) else {
            return Unmanaged.passUnretained(event)
        }

        lock.lock()
        let intents = classifier.process(sample, config: currentConfig)
        let isNowActive = classifier.isSessionActive
        let handler = intentHandler
        lock.unlock()

        for intent in intents {
            handler?(intent)
        }

        // Swallow active gesture scroll events and post-swipe inertia while the modifier chord stays held.
        if wasActive || isNowActive || !intents.isEmpty || (matchesBinding && sample.momentumPhase != .none) {
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    private static func buildScrollSample(from event: CGEvent, modifiers: ModifierChord) -> ScrollSample? {
        guard let nsEvent = NSEvent(cgEvent: event) else {
            return nil
        }
        let rawDeltaY = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        let rawDeltaX = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2)
        let cursorPoint = QuartzPoint(event.location)

        return ScrollSample(
            phase: scrollPhase(from: nsEvent.phase),
            momentumPhase: scrollPhase(from: nsEvent.momentumPhase),
            rawDeltaX: rawDeltaX,
            rawDeltaY: rawDeltaY,
            isDirectionInvertedFromDevice: nsEvent.isDirectionInvertedFromDevice,
            modifiers: modifiers,
            cursorPoint: cursorPoint
        )
    }

    private static func scrollPhase(from phase: NSEvent.Phase) -> ScrollPhase {
        if phase.contains(.cancelled) { return .cancelled }
        if phase.contains(.ended) { return .ended }
        if phase.contains(.began) { return .began }
        if phase.contains(.changed) { return .changed }
        if phase.contains(.mayBegin) { return .mayBegin }
        return .none
    }

    private static func modifierChord(from flags: CGEventFlags) -> ModifierChord {
        ModifierChord(
            control: flags.contains(.maskControl),
            option: flags.contains(.maskAlternate),
            shift: flags.contains(.maskShift),
            command: flags.contains(.maskCommand)
        )
    }
}
