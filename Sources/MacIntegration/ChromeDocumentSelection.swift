import AppKit

/// The shortcut may copy a read-only web document even without an inline editor target.
final class ChromeDocumentSelection: AXTarget {
    static let bundleID = "com.google.Chrome"

    override class func selectionFocus(in root: AXUIElement) async throws -> AXUIElement? {
        if let focused = focusedElement(in: root) { return focused }
        _ = attribute(root, kAXRoleAttribute)
        for _ in 0..<24 {
            try await Task.sleep(nanoseconds: 50_000_000)
            if let focused = focusedElement(in: root) { return focused }
        }
        return nil
    }

    override class func allowsDocumentCopy(_ element: AXUIElement) -> Bool { true }

    override class func acceptsSelection(_ element: AXUIElement) -> Bool {
        attribute(element, kAXRoleAttribute) as? String == "AXWebArea" || webDocument(element) != nil
    }
}
