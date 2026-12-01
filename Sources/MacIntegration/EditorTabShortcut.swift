import AppKit
import Carbon.HIToolbox

/// Only the owning editor receives this tap. Suppress an accepted press through key-up.
public final class EditorTabShortcut {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var accept: (() -> Bool)?
    private var held = false

    public init() {}

    public func arm(accept: @escaping () -> Bool) -> Bool {
        disarm()
        guard !held, !IsSecureEventInputEnabled(), let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier else { return false }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        guard let tap = CGEvent.tapCreateForPid(pid: pid, place: .headInsertEventTap, options: .defaultTap,
               eventsOfInterest: mask, callback: { _, type, event, pointer in
            guard let pointer else { return Unmanaged.passUnretained(event) }
            let shortcut = Unmanaged<EditorTabShortcut>.fromOpaque(pointer).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                shortcut.held = false
                if let tap = shortcut.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                if shortcut.accept == nil { shortcut.disarm() }
            } else if event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_Tab),
                      shortcut.handle(type, event: event) { return nil }
            return Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        self.accept = accept
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return true
    }

    private func handle(_ type: CGEventType, event: CGEvent) -> Bool {
        if type == .keyUp {
            guard held else { return false }
            held = false
            disarm()
            return true
        }
        let repeatPress = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if repeatPress { return held }
        held = false
        guard let accept else { disarm(); return false }
        let modifiers: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand, .maskSecondaryFn]
        guard event.flags.intersection(modifiers).isEmpty else { return false }
        held = true
        if accept() { return true }
        held = false
        disarm()
        return false
    }

    public func disarm() {
        accept = nil
        guard !held else { return }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }
}
