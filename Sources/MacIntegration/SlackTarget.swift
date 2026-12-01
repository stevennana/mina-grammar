import ApplicationServices

final class SlackTarget: AXTarget {
    static let bundleID = "com.tinyspeck.slackmacgap"

    override class func focusedElement(in root: AXUIElement) -> AXUIElement? {
        if let focused = super.focusedElement(in: root) { return focused }
        // Slack can withhold the focused Quill editor until a client queries the app role.
        _ = attribute(root, kAXRoleAttribute)
        return super.focusedElement(in: root)
    }
}
