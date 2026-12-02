import Application
import ApplicationServices
import Foundation

/// Browser toolbars also expose text inputs. Bind each target to its web document.
class BrowserTarget: AXTarget {
    private let webArea: AXUIElement?
    private let page: URL?

    override class func accepts(_ element: AXUIElement) -> Bool { webDocument(element) != nil }
    override class func acceptsInlineRole(_ role: String, of element: AXUIElement) -> Bool {
        let textControl = super.acceptsInlineRole(role, of: element)
        guard textControl || isEditableContainer(role, element),
              attribute(element, kAXEnabledAttribute) as? Bool != false else { return false }
        var settable = DarwinBoolean(false)
        let status = AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable)
        // The tested browsers explicitly report a non-settable value for readonly inputs.
        // Selection via the global shortcut stays available on read-only web content.
        return status == .success ? settable.boolValue : textControl
    }

    class func isEditableContainer(_ role: String, _ element: AXUIElement) -> Bool { false }

    override class func allowsDocumentCopy(_ element: AXUIElement) -> Bool { true }
    override class func acceptsSelection(_ element: AXUIElement) -> Bool {
        attribute(element, kAXRoleAttribute) as? String == "AXWebArea" || accepts(element)
    }
    required init(sourceAppID: String, element: AXUIElement, document: String, selection: CFRange, documentSelection: NSRange, range: NSRange, text: String) {
        webArea = Self.webDocument(element)
        page = webArea.flatMap { attribute($0, kAXURLAttribute) as? URL }
        super.init(sourceAppID: sourceAppID, element: element, document: document, selection: selection, documentSelection: documentSelection, range: range, text: text)
    }
    override func sameOrigin(as other: AXTarget) -> Bool {
        guard let target = other as? BrowserTarget, let webArea, webArea == target.webArea, page == target.page else { return false }
        return super.sameOrigin(as: other)
    }
}

final class SafariTarget: BrowserTarget {
    static let bundleID = "com.apple.Safari"
}
