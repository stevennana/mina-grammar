import Carbon.HIToolbox
import Foundation

@MainActor public final class SelectionShortcut {
    private var handler: EventHandlerRef?
    private var key: EventHotKeyRef?
    private var held = false
    private var serial: UInt32 = 0
    private let perform: () -> Void
    public init(perform: @escaping () -> Void) { self.perform = perform }

    public func configure(_ choice: String) -> Bool {
        let codes = ["Control–Option–G": kVK_ANSI_G, "Control–Option–M": kVK_ANSI_M]
        if choice == "Off" {
            if let key { UnregisterEventHotKey(key) }
            key = nil
            return true
        }
        guard let code = codes[choice] else { return false }
        if handler == nil {
            let events = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout.size(ofValue: id), nil, &id) == noErr,
                      id.signature == 0x4D475348 else { return OSStatus(eventNotHandledErr) }
                MainActor.assumeIsolated {
                    let owner = Unmanaged<SelectionShortcut>.fromOpaque(context).takeUnretainedValue()
                    guard owner.serial == id.id else { return }
                    if GetEventKind(event) == UInt32(kEventHotKeyReleased) { owner.held = false }
                    else if !owner.held { owner.held = true; owner.perform() }
                }
                return noErr
            }, events.count, events, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard status == noErr else { return false }
        }
        let next = serial &+ 1
        var registered: EventHotKeyRef?
        guard RegisterEventHotKey(UInt32(code), UInt32(controlKey | optionKey),
                                  EventHotKeyID(signature: 0x4D475348, id: next), GetApplicationEventTarget(), 0, &registered) == noErr else { return false }
        if let key { UnregisterEventHotKey(key) }
        key = registered
        held = false
        serial = next
        return true
    }
    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}
