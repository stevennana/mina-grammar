import ApplicationServices

final class SlackTarget: AXTarget {
    static let bundleID = "com.tinyspeck.slackmacgap"

    override class func focusedElement(in root: AXUIElement) -> AXUIElement? {
        if let focused = super.focusedElement(in: root) { return focused }
        // Slack can withhold the focused Quill editor until a client queries the app role.
        _ = attribute(root, kAXRoleAttribute)
        return super.focusedElement(in: root)
    }

    override func paragraphBounds(_ relativeRange: NSRange) -> CGRect? {
        guard (attribute(element, "AXDOMClassList") as? [String])?.contains("ql-editor") == true,
              let groups = attribute(element, kAXChildrenAttribute) as? [AXUIElement] else { return nil }
        let lines = document.components(separatedBy: "\n")
        let indices: ClosedRange<Int>?
        if selected, let actual = attribute(element, kAXSelectedTextAttribute) as? String {
            indices = Self.paragraphs(lines, offset: NSRange(location: selection.location, length: selection.length), selectedText: actual)
        } else {
            indices = Self.paragraphs(lines, offset: NSRange(location: range.location + relativeRange.location,
                                                              length: relativeRange.length), selectedText: nil)
        }
        guard let indices, indices.upperBound < groups.count else { return nil }
        var bounds = CGRect.null
        for index in indices where !lines[index].isEmpty {
            guard let runs = attribute(groups[index], kAXChildrenAttribute) as? [AXUIElement], !runs.isEmpty else { return nil }
            var rendered = ""
            for run in runs {
                guard attribute(run, kAXRoleAttribute) as? String == kAXStaticTextRole,
                      let value = attribute(run, kAXValueAttribute) as? String,
                      let rect = frame(of: run), !rect.isEmpty else { return nil }
                rendered += value
                bounds = bounds.union(rect)
            }
            guard rendered.utf16.elementsEqual(lines[index].utf16) else { return nil }
        }
        return bounds.isNull ? nil : bounds
    }

    // Quill can count text-run characters without the newlines present in AXValue.
    // Accept only a paragraph mapping consistent with the actual selected string.
    static func paragraphs(_ lines: [String], offset: NSRange, selectedText: String?) -> ClosedRange<Int>? {
        var matches = Set<ClosedRange<Int>>()
        for separator in selectedText == nil ? ["\n"] : ["\n", ""] {
            let body = lines.joined(separator: separator) as NSString
            guard offset.location >= 0, offset.length > 0, offset.location <= body.length,
                  offset.length <= body.length - offset.location else { continue }
            if let selectedText {
                let slice = body.substring(with: offset).replacingOccurrences(of: "\n", with: "")
                guard slice.utf16.elementsEqual(selectedText.replacingOccurrences(of: "\n", with: "").utf16) else { continue }
            }
            var cursor = 0
            var first: Int?, last: Int?
            for (index, line) in lines.enumerated() {
                let length = line.utf16.count
                if NSIntersectionRange(NSRange(location: cursor, length: length), offset).length > 0 {
                    if first == nil { first = index }
                    last = index
                }
                cursor += length + separator.utf16.count
                if cursor >= NSMaxRange(offset) { break }
            }
            if let first, let last { matches.insert(first...last) }
        }
        return matches.count == 1 ? matches.first : nil
    }
}
