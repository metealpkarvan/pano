import Carbon.HIToolbox
import CoreGraphics

final class PasteShortcut {
    static let replayTag: Int64 = 0x50414E4F
    var onPaste: (() -> Bool)?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var interceptedKeyDown = false

    var available: Bool { tap != nil }

    func start() {
        guard tap == nil, CGPreflightPostEventAccess() else { return }
        let mask = CGEventMask(1) << CGEventType.keyDown.rawValue
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let shortcut = Unmanaged<PasteShortcut>.fromOpaque(context).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = shortcut.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                } else if event.getIntegerValueField(.eventSourceUserData) != PasteShortcut.replayTag,
                          event.getIntegerValueField(.keyboardEventKeycode) == kVK_ANSI_V,
                          event.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl]) == .maskCommand {
                    if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                        shortcut.interceptedKeyDown = shortcut.onPaste?() == true
                    }
                    if shortcut.interceptedKeyDown { return nil }
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let loopSource = CFMachPortCreateRunLoopSource(nil, port, 0) else { return }
        tap = port
        source = loopSource
        CFRunLoopAddSource(CFRunLoopGetMain(), loopSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        interceptedKeyDown = false
    }
}
