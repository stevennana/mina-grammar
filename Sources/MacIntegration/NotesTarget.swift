import ApplicationServices

final class NotesTarget: AXSelectionWritableTarget {
    static let bundleID = "com.apple.Notes"

    override class func accepts(_ element: AXUIElement) -> Bool {
        attribute(element, kAXRoleAttribute) as? String == kAXTextAreaRole &&
            attribute(element, kAXIdentifierAttribute) as? String == "Note Body Text View"
    }

    override var canApply: Bool { !text.contains("\u{FFFC}") && super.canApply }
}
