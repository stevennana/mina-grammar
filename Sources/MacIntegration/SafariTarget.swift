import Application
import ApplicationServices
import Foundation

/// Safari's toolbar also exposes text inputs. Only capture fields inside a web document.
final class SafariTarget: AXTarget {
    static let bundleID = "com.apple.Safari"
    private let webArea: AXUIElement?
    private let page: URL?

    private static func webDocument(_ field: AXUIElement) -> AXUIElement? {
        var element = field
        for _ in 0..<64 {
            guard let parent = attribute(element, kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID() else { return nil }
            element = parent as! AXUIElement
            if attribute(element, kAXRoleAttribute) as? String == "AXWebArea" { return element }
        }
        return nil
    }

    override class func accepts(_ element: AXUIElement) -> Bool { webDocument(element) != nil }
    required init(sourceAppID: String, element: AXUIElement, document: String, selection: CFRange, range: NSRange, text: String) {
        webArea = Self.webDocument(element)
        page = webArea.flatMap { attribute($0, kAXURLAttribute) as? URL }
        super.init(sourceAppID: sourceAppID, element: element, document: document, selection: selection, range: range, text: text)
    }
    override func matches(_ other: any EditorTarget) -> Bool {
        guard let target = other as? SafariTarget, let webArea, webArea == target.webArea, page == target.page else { return false }
        return super.matches(other)
    }
}
