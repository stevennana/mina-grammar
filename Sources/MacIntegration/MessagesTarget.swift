import Application
import ApplicationServices

final class MessagesTarget: AXTarget {
    override var preferredInsertion: InsertionMethod? { .paste }
    static let bundleID = "com.apple.MobileSMS"

    override class func accepts(_ element: AXUIElement) -> Bool {
        attribute(element, kAXRoleAttribute) as? String == kAXTextFieldRole &&
            attribute(element, kAXIdentifierAttribute) as? String == "messageBodyField"
    }
}
