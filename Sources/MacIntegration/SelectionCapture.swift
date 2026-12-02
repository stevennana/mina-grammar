import AppKit
import Application
import Carbon.HIToolbox
import Domain
import UniformTypeIdentifiers

public struct CapturedSelection {
    public let document: SelectionDocument
    public let target: (any EditorTarget)?
    var html: SelectionHTML? = nil
    let rich: NSAttributedString?
    public var editableLayout: Bool { rich == nil && html == nil }
    public func copyResult(_ parts: [String]) -> Bool {
        write(parts, to: .general)
    }

    func write(_ parts: [String], to board: NSPasteboard) -> Bool {
        guard parts.count == document.spans.count,
              zip(document.spans, parts).allSatisfy({ $0.kind == nil || (editableLayout && $0.kind == "layout") || $0.original.utf16.elementsEqual($1.utf16) }) else { return false }
        let item = NSPasteboardItem()
        guard item.setString(parts.joined(), forType: .string) else { return false }
        if let html {
            guard let markup = html.result(document: document, parts: parts), item.setString(markup, forType: .html) else { return false }
        }
        if let rich {
            let result = NSMutableAttributedString(attributedString: rich)
            var offset = result.length
            for (span, value) in zip(document.spans, parts).reversed() {
                let count = (span.original as NSString).length
                offset -= count
                if value != span.original { result.replaceCharacters(in: NSRange(location: offset, length: count), with: value) }
            }
            guard let data = try? result.data(from: NSRange(location: 0, length: result.length), documentAttributes: [.documentType:NSAttributedString.DocumentType.rtfd]),
                  item.setData(data, forType: .rtfd) else { return false }
        }
        board.clearContents()
        return board.writeObjects([item])
    }
}

@MainActor public enum SelectionCapture {
    public enum Outcome { case captured(CapturedSelection), manual, blocked }

    /// Called before activating the preview window. Never read an earlier clipboard generation.
    public static func capture(host: NSRunningApplication, excluded: Set<String>) async throws -> Outcome {
        guard let id = host.bundleIdentifier, !excluded.contains(id), !IsSecureEventInputEnabled(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == host.processIdentifier else { return .blocked }
        guard AXIsProcessTrusted() else { return .manual }
        let root = AXUIElementCreateApplication(host.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.2)
        let adapter = AXEditor.selectionAdapter(for: id)
        guard let field = try await adapter.selectionFocus(in: root) else { return .manual }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == host.processIdentifier, !IsSecureEventInputEnabled(),
              attribute(field, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
              let role = attribute(field, kAXRoleAttribute) as? String,
              adapter.acceptsSelection(field) else { return .blocked }
        let textSurface = [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole, kAXStaticTextRole, "AXLayoutArea"].contains(role)
        guard textSurface || adapter.allowsDocumentCopy(field) else { return .manual }
        if [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
           let raw = attribute(field, kAXSelectedTextRangeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() {
            var range = CFRange()
            if AXValueGetValue(raw as! AXValue, .cfRange, &range), range.length == 0,
               (attribute(field, kAXSelectedTextAttribute) as? String ?? "").isEmpty { return .manual }
        }
        let target = AXEditor.capture(excluding: excluded)
        if let target, !target.selected { return .manual }
        if let target, target.hasPlainSelectionContext {
            let document = try SelectionDocument(target.document, selection: target.range)
            return .captured(CapturedSelection(document: document, target: target, rich: nil))
        }
        guard let command = AXTarget.standardCommand("C", pid: host.processIdentifier),
              attribute(command,kAXEnabledAttribute) as? Bool != false else { return .manual }
        let board = NSPasteboard.general
        let before = board.changeCount
        guard let prior = ClipboardLease.snapshot(board), before == board.changeCount,
              !IsSecureEventInputEnabled(), NSWorkspace.shared.frontmostApplication?.processIdentifier == host.processIdentifier,
              adapter.focusedElement(in: root) == field, !Task.isCancelled else { return .manual }
        guard AXUIElementPerformAction(command,kAXPressAction as CFString) == .success else { return .manual }
        for _ in 0..<30 {
            try Task.checkCancellation()
            guard !IsSecureEventInputEnabled(),
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == host.processIdentifier else { return .blocked }
            // A native Copy menu item can briefly own AX focus while its command is running.
            // Wait for the original element before inspecting any new clipboard contents.
            let focused = adapter.focusedElement(in: root)
            if let focused, !CFEqual(focused, field) {
                let role = attribute(focused, kAXRoleAttribute) as? String
                guard [kAXMenuRole, kAXMenuItemRole, kAXMenuBarItemRole].contains(role) else { return .blocked }
            } else if focused == field, board.changeCount != before {
                let generation = board.changeCount
                if let declared = board.string(forType: .init("org.nspasteboard.source")), declared != id { return .manual }
                if let target, let copied = board.string(forType: .string), !copied.utf16.elementsEqual(target.text.utf16) { return .manual }
                let result = try readClipboard(target: target)
                guard board.changeCount == generation, !Task.isCancelled, NSWorkspace.shared.frontmostApplication?.processIdentifier == host.processIdentifier,
                      !IsSecureEventInputEnabled(), adapter.focusedElement(in: root) == field else { return .manual }
                // The general board does not guarantee provenance. Only restore an attested
                // source with independently verified selection contents.
                if board.string(forType: .init("org.nspasteboard.source")) == id,
                   let target, board.string(forType: .string) == target.text, board.changeCount == generation {
                    board.clearContents()
                    if !prior.isEmpty { board.writeObjects(prior) }
                }
                return result
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        return .manual
    }

    /// Accept ordinary text and Markdown pastes. When rich copying adds protected semantics
    /// that plain text cannot represent, keep the draft intact.
    public static func plainDraftPaste() -> String? {
        let board = NSPasteboard.general
        let generation = board.changeCount
        guard let items = board.pasteboardItems, items.count == 1, let item = items.first,
              !item.types.contains(.fileURL), !item.types.contains(.rtfd),
              !item.types.contains(where: { UTType($0.rawValue)?.conforms(to: .image) == true }),
              let plain = item.string(forType: .string), !plain.contains("\u{fffc}"), plain.utf8.count <= 512_000 else { return nil }
        if item.types.contains(.html) || item.types.contains(.rtf) {
            guard let outcome = try? decode(item, target: nil), case .captured(let pasted) = outcome,
                  let parsed = try? SelectionDocument(plain) else { return nil }
            let richText = pasted.document.spans.map(\.original).joined()
            guard richText.utf16.elementsEqual(plain.utf16) || richText.utf16.elementsEqual((plain + "\n").utf16) else { return nil }
            var protected = IndexSet()
            var position = 0
            for span in pasted.document.spans {
                let end = position + span.original.utf16.count
                if let kind = span.kind, kind != "layout" { protected.insert(integersIn: position..<end) }
                position = end
            }
            position = 0
            for span in parsed.spans {
                let end = position + span.original.utf16.count
                if span.editable && protected.intersects(integersIn: position..<end) { return nil }
                position = end
            }
        }
        return board.changeCount == generation ? plain : nil
    }

    public static func readClipboard() throws -> Outcome {
        try readClipboard(target: nil)
    }

    private static func readClipboard(target: AXTarget?) throws -> Outcome {
        let board = NSPasteboard.general
        guard let items = board.pasteboardItems, items.count == 1, let item = items.first else { return .manual }
        return try decode(item, target: target)
    }

    static func decode(_ item: NSPasteboardItem, target: AXTarget?) throws -> Outcome {
        var rich: NSAttributedString?
        for (type,format) in [(NSPasteboard.PasteboardType.rtfd,NSAttributedString.DocumentType.rtfd),(.rtf,.rtf)] {
            if item.types.contains(type) {
                guard let data = item.data(forType: type), data.count < 8_000_000,
                      let decoded = try? NSAttributedString(data: data, options: [.documentType:format], documentAttributes: nil) else { return .manual }
                rich = decoded
                break
            }
        }
        var objects: [(range: NSRange, kind: String)] = []
        if item.types.contains(.html) {
            guard let data = item.data(forType: .html), let html = SelectionHTML(data) else { return .manual }
            if item.types.contains(.rtfd), let rich {
                // Preserve the actual native attachment bytes. Conflicting HTML and RTFD
                // projections cannot safely share offsets.
                guard let ranges = html.nativeRanges(for: rich.string) else { return .manual }
                objects = ranges
            } else {
                let doc = try html.selection()
                return .captured(CapturedSelection(document: doc, target: nil, html: html, rich: nil))
            }
        }
        let hasImage = item.types.contains { UTType($0.rawValue)?.conforms(to: .image) == true }
        if rich == nil && hasImage {
            guard !item.types.contains(.string) else { return .manual }
            return .captured(CapturedSelection(document: try SelectionDocument("\u{fffc}"), target: nil, rich: nil))
        }
        guard !item.types.contains(.fileURL), let text = rich?.string ?? item.string(forType: .string),
              !text.isEmpty else { return .manual }
        guard rich != nil || !text.contains("\u{fffc}") else { return .manual }
        let verified = target.flatMap { $0.text.utf16.elementsEqual(text.utf16) ? $0 : nil }
        rich?.enumerateAttributes(in: NSRange(location:0,length:rich?.length ?? 0)) { attributes, range, _ in
            if attributes[.attachment] != nil { objects.append((range,"image")) }
            else if (attributes[.font] as? NSFont)?.isFixedPitch == true { objects.append((range,"code")) }
        }
        let doc = try SelectionDocument(verified?.document ?? text, selection: verified?.range,
                                        localObjects: objects)
        return .captured(CapturedSelection(document: doc, target: rich == nil ? verified : nil, rich: rich))
    }
}
