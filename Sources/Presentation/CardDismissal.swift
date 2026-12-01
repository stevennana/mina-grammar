import AppKit
import Carbon

/// Reserve Escape only while the card is open, including when the editor owns keyboard focus.
@MainActor public final class CardDismissal {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var mouse: Any?
    private var localEscape: Any?
    private var dismiss: (() -> Void)?
    public init() {}

    public func start(outside: @escaping () -> Bool, dismiss: @escaping () -> Void) {
        stop()
        self.dismiss = dismiss
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, pointer in
            guard let pointer, let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout.size(ofValue: id), nil, &id)
            guard status == noErr, id.signature == 0x4D474553, id.id == 1 else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { Unmanaged<CardDismissal>.fromOpaque(pointer).takeUnretainedValue().dismiss?() }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: 0x4D474553, id: 1),
                            GetApplicationEventTarget(), 0, &hotKey)
        localEscape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) { dismiss(); return nil }
            return event
        }
        mouse = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { _ in
            if outside() { dismiss() }
        }
    }

    public func stop() {
        if let mouse { NSEvent.removeMonitor(mouse) }
        if let localEscape { NSEvent.removeMonitor(localEscape) }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        mouse = nil
        localEscape = nil
        hotKey = nil
        handler = nil
        dismiss = nil
    }
}
