import ApplicationServices
import Application

final class NotesTarget: AXTarget {
    override var preferredInsertion: InsertionMethod? { .direct }
    static let bundleID = "com.apple.Notes"

    override class func accepts(_ element: AXUIElement) -> Bool {
        attribute(element, kAXRoleAttribute) as? String == kAXTextAreaRole &&
            attribute(element, kAXIdentifierAttribute) as? String == "Note Body Text View"
    }

    override func apply(_ replacement: String, excluding: Set<String>) async -> ApplyResult {
        guard !text.contains("\u{FFFC}") else { return .writeFailed }
        return await super.apply(replacement, excluding: excluding)
    }
}
