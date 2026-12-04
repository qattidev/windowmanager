import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import WindowManagerCore

public final class TrackpadEventTapService: InputTriggerProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var config: AppConfig
    private var classifier = GestureClassifier()
    private var intentHandler: (@Sendable (GestureIntent) -> Void)?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var log: LogContext

    public init(
        config: AppConfig,
        log: LogContext = LogContext(category: "TrackpadEventTapService")
    ) {
        self.config = config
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
        let cancelIntent = classifier.handleEscapeKey()
        let handler = intentHandler
        lock.unlock()

        if let cancelIntent {
            handler?(cancelIntent)
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleFlagsChanged(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let chord = Self.modifierChord(from: event.flags)

        lock.lock()
        guard classifier.isSessionActive else {
            lock.unlock()
            return Unmanaged.passUnretained(event)
        }
        let currentConfig = config
        let intent = classifier.handleModifiersChanged(chord, config: currentConfig)
        let handler = intentHandler
        lock.unlock()

        if let intent {
            handler?(intent)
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
