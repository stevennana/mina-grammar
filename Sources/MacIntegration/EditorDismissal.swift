import AppKit
import Carbon.HIToolbox

/// Observe dismissal gestures directed to the owning editor, including accessibility input
/// delivered to its PID. Never consume the editor's event or extract typed characters.
public final class EditorDismissal {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var dismiss: (() -> Void)?
    public init() {}

    public func start(dismissOnMouseDown: Bool = true, dismiss: @escaping () -> Void) {
        stop()
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier else { return }
        self.dismiss = dismiss
        let types: [CGEventType] = dismissOnMouseDown ? [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown] : [.keyDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        tap = CGEvent.tapCreateForPid(pid: pid, place: .tailAppendEventTap, options: .listenOnly,
                                    eventsOfInterest: mask, callback: { _, type, event, context in
            if let context {
                let watcher = Unmanaged<EditorDismissal>.fromOpaque(context).takeUnretainedValue()
                switch type {
                case .leftMouseDown, .rightMouseDown, .otherMouseDown:
                    watcher.dismiss?()
                case .keyDown where event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_Escape):
                    watcher.dismiss?()
                default: break
                }
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        if let tap {
            source = CFMachPortCreateRunLoopSource(nil, tap, 0)
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    public func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        dismiss = nil
    }
}
