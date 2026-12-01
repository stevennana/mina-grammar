import AppKit
import Application
import ApplicationServices

/// Observe the focused editor. Editors that omit AX notifications use periodic reads.
public final class EditorMonitor: EditorAccess {
    private var pid: pid_t?
    private var observer: AXObserver?
    private var field: AXUIElement?
    private var focusNotifications = false
    private var notificationsComplete = false
    private var dirty = true
    private var checked = Date.distantPast
    private var cached: AXTarget?
    private let events = [kAXValueChangedNotification, kAXSelectedTextChangedNotification]

    public var needsPolling: Bool { !notificationsComplete }
    public var hasPermission: Bool { AXIsProcessTrusted() }
    public var onEdit: (() -> Void)?

    private let useNotifications: Bool
    public init(useNotifications: Bool = true) { self.useNotifications = useNotifications }
    public func stop() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        field = nil
        pid = nil
        cached = nil
        checked = .distantPast
        dirty = true
        notificationsComplete = false
        focusNotifications = false
    }

    public func capture(excluding: Set<String>) -> (any EditorTarget)? {
        AXEditor.capture(excluding: excluding)
    }

    public func snapshot(excluding: Set<String>, requireFresh: Bool) -> (any EditorTarget)? {
        guard hasPermission, let app = NSWorkspace.shared.frontmostApplication,
              let id = app.bundleIdentifier,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { stop(); return nil }
        if excluding.contains(id) {
            EditorTestEvent.excludedSkipped.emit()
            stop()
            return nil
        }
        if pid != app.processIdentifier {
            stop()
            pid = app.processIdentifier
            if useNotifications { observeApplication(app.processIdentifier) }
        }
        if requireFresh || dirty || Date().timeIntervalSince(checked) >= (notificationsComplete ? 2 : 0.5) {
            checked = Date()
            dirty = false
            cached = AXEditor.capture(excluding: excluding)
            observeField(cached?.element)
        }
        return cached
    }

    private func observeApplication(_ process: pid_t) {
        var created: AXObserver?
        let status = AXObserverCreate(process, { _, _, _, context in
            guard let context else { return }
            let monitor = Unmanaged<EditorMonitor>.fromOpaque(context).takeUnretainedValue()
            monitor.dirty = true
            monitor.onEdit?()
        }, &created)
        if status == .success, let created {
            observer = created
            let root = AXUIElementCreateApplication(process)
            let results = [kAXFocusedUIElementChangedNotification, kAXFocusedWindowChangedNotification].map {
                AXObserverAddNotification(created, root, $0 as CFString, Unmanaged.passUnretained(self).toOpaque())
            }
            focusNotifications = results.allSatisfy { $0 == .success }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        }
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
            notificationsComplete = focusNotifications && results.allSatisfy { $0 == .success }
        }
    }
}
