import Application
import ApplicationServices
import Foundation

/// Safari's toolbar also exposes text inputs. Only capture fields inside a web document.
final class SafariTarget: AXTarget {
    static let bundleID = "com.apple.Safari"
    private let webArea: AXUIElement?
    private let page: URL?

    override class func accepts(_ element: AXUIElement) -> Bool { webDocument(element) != nil }
    override class func allowsDocumentCopy(_ element: AXUIElement) -> Bool { true }
    override class func acceptsSelection(_ element: AXUIElement) -> Bool {
        attribute(element, kAXRoleAttribute) as? String == "AXWebArea" || accepts(element)
    }
    required init(sourceAppID: String, element: AXUIElement, document: String, selection: CFRange, range: NSRange, text: String) {
        webArea = Self.webDocument(element)
        page = webArea.flatMap { attribute($0, kAXURLAttribute) as? URL }
        super.init(sourceAppID: sourceAppID, element: element, document: document, selection: selection, range: range, text: text)
    }
    override func sameOrigin(as other: AXTarget) -> Bool {
        guard let target = other as? SafariTarget, let webArea, webArea == target.webArea, page == target.page else { return false }
        return super.sameOrigin(as: other)
    }
}
