import AppKit
import Application
import ApplicationServices

/// Observe the focused editor. Editors that omit AX notifications use periodic reads.
public final class EditorMonitor: EditorAccess {
    private var pid: pid_t?
    private var observer: AXObserver?
    private var field: AXUIElement?
    private var notificationsComplete = false
    private var dirty = true
    private var checked = Date.distantPast
    private var cached: AXTarget?
    private let events = [kAXValueChangedNotification, kAXSelectedTextChangedNotification]

    public var onEdit: (() -> Void)?

    public init() {}
    public func stop() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        field = nil
        pid = nil
        cached = nil
        dirty = true
        notificationsComplete = false
    }

    public func capture(excluding: Set<String>) -> (any EditorTarget)? {
        AXEditor.capture(excluding: excluding)
    }

    public func snapshot(excluding: Set<String>) -> (any EditorTarget)? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              let id = app.bundleIdentifier, !excluding.contains(id),
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { stop(); return nil }
        if pid != app.processIdentifier {
            stop()
            pid = app.processIdentifier
            var created: AXObserver?
            let status = AXObserverCreate(app.processIdentifier, { _, _, _, context in
                guard let context else { return }
                let monitor = Unmanaged<EditorMonitor>.fromOpaque(context).takeUnretainedValue()
                monitor.dirty = true
                monitor.onEdit?()
            }, &created)
            if status == .success, let created {
                observer = created
                let root = AXUIElementCreateApplication(app.processIdentifier)
                for name in [kAXFocusedUIElementChangedNotification, kAXFocusedWindowChangedNotification] {
                    _ = AXObserverAddNotification(created, root, name as CFString, Unmanaged.passUnretained(self).toOpaque())
                }
                CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
            }
        }
        if dirty || Date().timeIntervalSince(checked) >= (notificationsComplete ? 2 : 0.5) {
            checked = Date()
            dirty = false
            cached = AXEditor.capture(excluding: excluding)
            observeField(cached?.element)
        }
        return cached
    }

    private func observeField(_ next: AXUIElement?) {
        guard let observer else { return }
        if let field, let next, CFEqual(field, next) { return }
        if let field {
            for event in events { AXObserverRemoveNotification(observer, field, event as CFString) }
        }
        field = next
        notificationsComplete = false
        if let next {
            let results = events.map {
                AXObserverAddNotification(observer, next, $0 as CFString, Unmanaged.passUnretained(self).toOpaque())
            }
            notificationsComplete = results.allSatisfy { $0 == .success }
        }
    }
}
