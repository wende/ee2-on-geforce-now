import AppKit
import Carbon.HIToolbox
import IOKit.hid

enum Shortcut: Equatable {
    case check, copy, dismiss

    init?(keyCode: Int, flags: CGEventFlags) {
        let modifiers = flags.intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand])
        switch keyCode {
        case kVK_ANSI_D where modifiers == .maskControl: self = .check
        case kVK_ANSI_C where modifiers == .maskControl: self = .copy
        case kVK_Escape where modifiers.isEmpty: self = .dismiss
        default: return nil
        }
    }
}

/// A HID tap sees the shortcuts even while GeForce NOW has captured the keyboard.
/// Accessibility lets us keep handled Control+D and Esc presses out of the game.
final class KeyTap {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var swallowed = Set<Int>()
    private let handle: @MainActor (Shortcut) -> Bool
    let active = AXIsProcessTrusted()

    static var permitted: Bool { IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted }
    static func requestPermission() { IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }

    init?(handle: @escaping @MainActor (Shortcut) -> Bool) {
        self.handle = handle
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap,
                                options: active ? .defaultTap : .listenOnly,
                                eventsOfInterest: mask, callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let listener = Unmanaged<KeyTap>.fromOpaque(context).takeUnretainedValue()
            let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
            switch type {
            case .tapDisabledByTimeout, .tapDisabledByUserInput:
                listener.swallowed.removeAll()
                if let tap = listener.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            case .keyDown:
                if listener.swallowed.contains(code) { return nil }
                if event.getIntegerValueField(.keyboardEventAutorepeat) == 0,
                   let key = Shortcut(keyCode: code, flags: event.flags) {
                    let handled = MainActor.assumeIsolated { listener.handle(key) }
                    if handled, listener.active, key != .copy {
                        listener.swallowed.insert(code)
                        return nil
                    }
                }
            case .keyUp:
                if listener.swallowed.remove(code) != nil { return nil }
            default: break
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: refcon)
        guard let tap else { return nil }
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    deinit {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    }
}
