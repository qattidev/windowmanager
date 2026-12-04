import Carbon.HIToolbox
import Foundation
import WindowManagerCore

public final class GlobalHotkeyService: @unchecked Sendable {
    private static let hotKeySignature: OSType = 0x574D4752 // "WMGR"
    private static let saveSlotIDOffset: UInt32 = 100
    private static let digitKeyCodes: [Int] = [
        kVK_ANSI_1,
        kVK_ANSI_2,
        kVK_ANSI_3,
        kVK_ANSI_4,
        kVK_ANSI_5,
        kVK_ANSI_6,
        kVK_ANSI_7,
        kVK_ANSI_8,
        kVK_ANSI_9
    ]

    private let lock = NSLock()
    private var actionHandler: (@Sendable (HotkeyAction) -> Void)?
    private var eventHandlerRef: EventHandlerRef?
    private var registeredHotKeys: [EventHotKeyRef] = []
    private var log: LogContext

    public init(log: LogContext = LogContext(category: "GlobalHotkeyService")) {
        self.log = log
    }

    deinit {
        stop(log: log)
    }

    public var onAction: (@Sendable (HotkeyAction) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return actionHandler
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            actionHandler = newValue
        }
    }

    @discardableResult
    public func start(log: LogContext) -> Bool {
        let scopedLog = log.with(["component": "GlobalHotkeyService"])
        lock.lock()
        self.log = scopedLog
        if eventHandlerRef != nil {
            lock.unlock()
            return true
        }
        lock.unlock()

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var installedHandler: EventHandlerRef?
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.hotKeyCallback,
            1,
            &eventSpec,
            Unmanaged.passUnretained(self).toOpaque(),
            &installedHandler
        )
        guard installStatus == noErr, let handlerRef = installedHandler else {
            scopedLog.error("Failed to install Carbon hotkey event handler status=\(installStatus)")
            return false
        }

        var refs: [EventHotKeyRef] = []
        let applyModifiers = UInt32(optionKey | shiftKey)
        let saveModifiers = UInt32(cmdKey | optionKey | shiftKey)

        for (index, keyCode) in Self.digitKeyCodes.enumerated() {
            let slot = UInt32(index + 1)

            var applyRef: EventHotKeyRef?
            let applyID = EventHotKeyID(signature: Self.hotKeySignature, id: slot)
            let applyStatus = RegisterEventHotKey(
                UInt32(keyCode),
                applyModifiers,
                applyID,
                GetApplicationEventTarget(),
                0,
                &applyRef
            )
            if applyStatus == noErr, let applyRef {
                refs.append(applyRef)
            } else {
                scopedLog.warning("Failed to register apply hotkey for slot=\(slot) status=\(applyStatus)")
            }

            var saveRef: EventHotKeyRef?
            let saveID = EventHotKeyID(
                signature: Self.hotKeySignature,
                id: Self.saveSlotIDOffset + slot
            )
            let saveStatus = RegisterEventHotKey(
                UInt32(keyCode),
                saveModifiers,
                saveID,
                GetApplicationEventTarget(),
                0,
                &saveRef
            )
            if saveStatus == noErr, let saveRef {
                refs.append(saveRef)
            } else {
                scopedLog.warning("Failed to register save hotkey for slot=\(slot) status=\(saveStatus)")
            }
        }

        lock.lock()
        eventHandlerRef = handlerRef
        registeredHotKeys = refs
        lock.unlock()

        scopedLog.info("Registered \(refs.count) global preset hotkeys")
        return !refs.isEmpty
    }

    public func stop(log: LogContext) {
        lock.lock()
        let refs = registeredHotKeys
        let handlerRef = eventHandlerRef
        registeredHotKeys.removeAll()
        eventHandlerRef = nil
        lock.unlock()

        for ref in refs {
            UnregisterEventHotKey(ref)
        }
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            log.info("Unregistered global preset hotkeys")
        }
    }

    private static let hotKeyCallback: EventHandlerUPP = { _, event, userInfo in
        guard let event, let userInfo else {
            return OSStatus(eventNotHandledErr)
        }

        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr else {
            return status
        }

        let service = Unmanaged<GlobalHotkeyService>.fromOpaque(userInfo).takeUnretainedValue()
        service.handleHotKey(id: hotKeyID.id)
        return noErr
    }

    private func handleHotKey(id: UInt32) {
        let action: HotkeyAction?
        if id >= 1 && id <= 9 {
            action = .applyPreset(slot: Int(id))
        } else if id > Self.saveSlotIDOffset && id <= Self.saveSlotIDOffset + 9 {
            action = .savePreset(slot: Int(id - Self.saveSlotIDOffset))
        } else {
            action = nil
        }

        guard let action else { return }

        lock.lock()
        let handler = actionHandler
        lock.unlock()
        handler?(action)
    }
}
