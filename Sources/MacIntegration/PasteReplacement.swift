import AppKit
import Application
import Carbon.HIToolbox

/// Only restore items while this operation still owns the general pasteboard.
@MainActor struct ClipboardLease {
    private let board: NSPasteboard
    private let original: [NSPasteboardItem]
    private let generation: Int
    private static let marker = NSPasteboard.PasteboardType("com.stevennana.LightGrammar.paste-operation")
    private let token = UUID().uuidString
    var ownsContents: Bool {
        board.changeCount == generation && board.string(forType: Self.marker) == token
    }

    init?(replacingWith string: String, on board: NSPasteboard = .general) {
        let before = board.changeCount
        guard let copies = Self.snapshot(board) else { return nil }
        guard board.changeCount == before else { return nil }
        self.board = board
        original = copies
        let temporary = NSPasteboardItem()
        guard temporary.setString(string, forType: .string),
              temporary.setString(token, forType: Self.marker),
              temporary.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType")),
              board.changeCount == before else { return nil }
        let cleared = board.clearContents()
        guard board.changeCount == cleared, board.writeObjects([temporary]) else {
            if board.changeCount == cleared && !copies.isEmpty { board.writeObjects(copies) }
            return nil
        }
        generation = board.changeCount
    }

    static func snapshot(_ board: NSPasteboard) -> [NSPasteboardItem]? {
        var copies: [NSPasteboardItem] = []
        for item in board.pasteboardItems ?? [] {
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type), copy.setData(data, forType: type) else { return nil }
            }
            copies.append(copy)
        }
        return copies
    }

    func restore() -> Bool {
        guard ownsContents else { return true }
        let cleared = board.clearContents()
        guard !original.isEmpty, board.changeCount == cleared else { return true }
        return board.writeObjects(original)
    }
}

@MainActor private var pasteInProgress = false

extension AXTarget {
    /// Resolve the host's standard Paste menu equivalent without assuming a keyboard layout or menu language.
    static func standardCommand(_ equivalent: String, pid: pid_t) -> AXUIElement? {
        guard let bar = attribute(AXUIElementCreateApplication(pid), kAXMenuBarAttribute),
              CFGetTypeID(bar) == AXUIElementGetTypeID() else { return nil }
        func children(_ parent: AXUIElement) -> [AXUIElement] {
            attribute(parent, kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        for group in children(bar as! AXUIElement) {
            for menu in children(group) {
                if let paste = children(menu).first(where: {
                    (attribute($0, kAXMenuItemCmdCharAttribute) as? String)?.uppercased() == equivalent &&
                        attribute($0, kAXMenuItemCmdModifiersAttribute) as? Int == 0
                }) { return paste }
            }
        }
        return nil
    }

    @MainActor func paste(_ replacement: String, expected: String, excluding: Set<String>) async -> ApplyResult {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, !pasteInProgress, !IsSecureEventInputEnabled(), let command = Self.standardCommand("V", pid: pid) else { return .writeFailed }
        guard selectedTargetMatches(excluding: excluding) else { return .changed }
        pasteInProgress = true
        defer { pasteInProgress = false }
        guard let clipboard = ClipboardLease(replacingWith: replacement) else { return .writeFailed }
        let onQuit = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                                           object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { _ = clipboard.restore() }
        }
        defer { NotificationCenter.default.removeObserver(onQuit) }
        let result: ApplyResult
        if !selectedTargetMatches(excluding: excluding) || IsSecureEventInputEnabled() || !clipboard.ownsContents {
            result = .changed
        } else if attribute(command, kAXEnabledAttribute) as? Bool == false {
            result = .writeFailed
        } else {
            EditorTestEvent.pasteWrite.emit()
            let status = AXUIElementPerformAction(command, kAXPressAction as CFString)
            let deadline = ProcessInfo.processInfo.systemUptime + 0.8
            var observed = false
            repeat {
                guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == sourceAppID,
                      AXIsProcessTrusted(), !IsSecureEventInputEnabled() else { break }
                if let actual = attribute(element, kAXValueAttribute) as? String, actual.utf16.elementsEqual(expected.utf16) {
                    observed = true
                    break
                }
                if status != .success { break }
                try? await Task.sleep(nanoseconds: 25_000_000)
            } while ProcessInfo.processInfo.systemUptime < deadline
            result = observed ? .success : .uncertain
        }
        return clipboard.restore() ? result : .uncertain
    }
}
