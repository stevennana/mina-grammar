import ApplicationServices
import Application

final class NotesTarget: AXTarget {
    static let bundleID = "com.apple.Notes"

    override class func accepts(_ element: AXUIElement) -> Bool {
        attribute(element, kAXRoleAttribute) as? String == kAXTextAreaRole &&
            attribute(element, kAXIdentifierAttribute) as? String == "Note Body Text View"
    }

    override func apply(_ replacement: String, excluding: Set<String>) -> ApplyResult {
        guard !text.contains("\u{FFFC}") else { return .writeFailed }
        return super.apply(replacement, excluding: excluding)
    }
}
