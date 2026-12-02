import AppKit
import SwiftUI
import Domain

/// A native text area keeps selection, wrapping and keyboard copying available in both panes.
struct SelectionTextArea: NSViewRepresentable {
    let label: String
    let document: SelectionDocument
    let result: [String]

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let text = scroll.documentView as! NSTextView
        text.isEditable = false
        text.isSelectable = true
        text.textContainerInset = NSSize(width: 8, height: 8)
        text.backgroundColor = .textBackgroundColor
        text.setAccessibilityLabel(label)
        scroll.hasHorizontalScroller = false
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let text = scroll.documentView as? NSTextView, let storage = text.textStorage else { return }
        let body = NSMutableAttributedString()
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        for span in document.spans {
            let content = result[span.id]
            let comparison = span.original
            let displayed = content.replacingOccurrences(of: "\u{fffc}", with: "[Image]")
            let part = NSMutableAttributedString(string: displayed, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
            if span.editable, content != comparison {
                let words = displayed.split(whereSeparator: \.isWhitespace)
                let previous = comparison.split(whereSeparator: \.isWhitespace)
                let emphasis: [NSAttributedString.Key: Any] = [
                    .font: NSFont.boldSystemFont(ofSize: font.pointSize),
                    .backgroundColor: NSColor.selectedContentBackgroundColor.withAlphaComponent(0.18)
                ]
                if words.count + previous.count <= 500 {
                    for change in words.difference(from: previous).insertions {
                        if case let .insert(index, _, _) = change {
                            let word = words[index]
                            part.addAttributes(emphasis, range: NSRange(word.startIndex..<word.endIndex, in: displayed))
                        }
                    }
                } else {
                    part.addAttributes(emphasis, range: NSRange(location: 0, length: part.length))
                }
            }
            body.append(part)
        }
        if !storage.isEqual(to: body) { storage.setAttributedString(body) }
    }
}
