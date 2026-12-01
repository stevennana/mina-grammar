import ApplicationServices

final class SlackTarget: AXTarget {
    static let bundleID = "com.tinyspeck.slackmacgap"

    override class func focusedElement(in root: AXUIElement) -> AXUIElement? {
        if let focused = super.focusedElement(in: root) { return focused }
        // Slack can withhold the focused Quill editor until a client queries the app role.
        _ = attribute(root, kAXRoleAttribute)
        return super.focusedElement(in: root)
    }

    override func anchor(relativeRange: NSRange?) -> CGRect? {
        if let bounds = super.anchor(relativeRange: relativeRange) { return bounds }
        guard (attribute(element, "AXDOMClassList") as? [String])?.contains("ql-editor") == true else { return nil }

        // Quill exposes each plain paragraph as a group containing its rendered text.
        // Match by document offset as two paragraphs can contain the same sentence.
        let body = document as NSString
        var end = NSMaxRange(range)
        while end > range.location, body.character(at: end - 1) == 10 { end -= 1 }
        guard end > range.location, end == body.length || body.character(at: end) == 10 else { return nil }
        let paragraphs = body.substring(to: end).components(separatedBy: "\n")
        guard let line = paragraphs.last, !line.isEmpty,
              let groups = attribute(element, kAXChildrenAttribute) as? [AXUIElement],
              groups.indices.contains(paragraphs.count - 1),
              let runs = attribute(groups[paragraphs.count - 1], kAXChildrenAttribute) as? [AXUIElement],
              runs.count == 1, let run = runs.first,
              attribute(run, kAXRoleAttribute) as? String == kAXStaticTextRole,
              let rendered = attribute(run, kAXValueAttribute) as? String,
              rendered.utf16.elementsEqual(line.utf16),
              let bounds = frame(of: run), !bounds.isEmpty else { return nil }
        return bounds
    }
}
