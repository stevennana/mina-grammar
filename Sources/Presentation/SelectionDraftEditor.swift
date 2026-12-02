import SwiftUI
import AppKit
import Domain

/// All changes, including edits that arrive through Accessibility, must keep protected slots intact.
struct SelectionDraftEditor: NSViewRepresentable {
    @ObservedObject var state: SelectionPreviewState
    let pasteText: () -> String?

    final class TextView: NSTextView {
        var pasteText: (() -> String?)?
        override func paste(_ sender: Any?) {
            if let text = pasteText?() { insertText(text, replacementRange: selectedRange()) }
        }
        override func pasteAsPlainText(_ sender: Any?) { paste(sender) }
        override func pasteAsRichText(_ sender: Any?) { paste(sender) }
        override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { false }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let state: SelectionPreviewState
        var pending: SelectionDraft?
        init(_ state: SelectionPreviewState) { self.state = state }

        func textView(_ view: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?) -> Bool {
            guard let replacementString else { return false }
            guard !state.busy, var draft = state.draft, draft.replace(range, with: replacementString) else { return false }
            pending = draft
            return true
        }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView, let original = state.draft else { return }
            defer { pending = nil }
            if let pending, displayed(pending).utf16.elementsEqual(view.string.utf16) {
                state.update(pending)
            } else if !displayed(original).utf16.elementsEqual(view.string.utf16) {
                // AppKit can deliver undo or accessibility edits without the single-range delegate.
                let before = Array(displayed(original).utf16), after = Array(view.string.utf16)
                var start = 0, tail = 0
                while start < min(before.count, after.count), before[start] == after[start] { start += 1 }
                while tail < min(before.count, after.count) - start,
                      before[before.count-1-tail] == after[after.count-1-tail] { tail += 1 }
                var draft = original
                let change = String(decoding: after[start..<(after.count-tail)], as: UTF16.self)
                if !state.busy, draft.replace(NSRange(location: start, length: before.count-start-tail), with: change),
                   displayed(draft).utf16.elementsEqual(view.string.utf16) {
                    state.update(draft)
                } else { view.string = displayed(original) }
            }
        }

        func displayed(_ draft: SelectionDraft) -> String {
            draft.parts.indices.map(draft.displayed).joined()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(state) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let view = TextView(frame: .zero)
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = .width
        view.textContainer?.widthTracksTextView = true
        view.textContainerInset = NSSize(width: 8, height: 8)
        view.font = .systemFont(ofSize: NSFont.systemFontSize)
        view.setAccessibilityLabel("Draft")
        view.delegate = context.coordinator
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? TextView, let draft = state.draft else { return }
        view.pasteText = pasteText
        view.isEditable = !state.busy
        let text = context.coordinator.displayed(draft)
        if !view.string.utf16.elementsEqual(text.utf16) { view.string = text }
        guard !view.hasMarkedText(), let manager = view.layoutManager else { return }
        var offset = 0
        let full = NSRange(location: 0, length: text.utf16.count)
        manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: full)
        for index in draft.parts.indices {
            let length = draft.displayed(index).utf16.count
            if !draft.writable(index), draft.source.spans[index].kind != "layout" {
                manager.addTemporaryAttribute(.backgroundColor, value: NSColor.quaternaryLabelColor,
                                              forCharacterRange: NSRange(location: offset, length: length))
            }
            offset += length
        }
    }
}
