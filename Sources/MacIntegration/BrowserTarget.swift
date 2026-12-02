import Application
import ApplicationServices
import Foundation

/// Browser toolbars also expose text inputs. Bind each target to its web document.
class BrowserTarget: AXTarget {
    private let webArea: AXUIElement?
    private let page: URL?

    override class func accepts(_ element: AXUIElement) -> Bool { webDocument(element) != nil }
    required init(sourceAppID: String, element: AXUIElement, document: String, selection: CFRange, range: NSRange, text: String) {
        webArea = Self.webDocument(element)
        page = webArea.flatMap { attribute($0, kAXURLAttribute) as? URL }
        super.init(sourceAppID: sourceAppID, element: element, document: document, selection: selection, range: range, text: text)
    }
    override func sameOrigin(as other: AXTarget) -> Bool {
        guard let target = other as? BrowserTarget, let webArea, webArea == target.webArea, page == target.page else { return false }
        return super.sameOrigin(as: other)
    }
}

final class SafariTarget: BrowserTarget {
    static let bundleID = "com.apple.Safari"
}

final class ChromeTarget: BrowserTarget {
    static let bundleID = "com.google.Chrome"

    override class func focusedElement(in root: AXUIElement) -> AXUIElement? {
        // A role query enables Chromium's on-demand accessibility tree on macOS.
        _ = attribute(root, kAXRoleAttribute)
        return super.focusedElement(in: root)
    }
}
