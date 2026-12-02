import AppKit
import ApplicationServices
import Domain
import Application

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}

class AXTarget: EditorTarget {
    let sourceAppID: String
    let element: AXUIElement
    let window: AXUIElement?
    let documentID: String?
    let document: String
    let selection: CFRange
    let documentSelection: NSRange
    let range: NSRange
    public let text: String
    required init(sourceAppID: String, element: AXUIElement, document: String, selection: CFRange, documentSelection: NSRange, range: NSRange, text: String) {
        if let raw = attribute(element, kAXWindowAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() {
            let window = raw as! AXUIElement
            self.window = window
            documentID = attribute(window, kAXDocumentAttribute) as? String
        } else {
            window = nil
            documentID = nil
        }
        self.sourceAppID = sourceAppID
        self.element = element
        self.document = document
        self.selection = selection
        self.documentSelection = documentSelection
        self.range = range
        self.text = text
    }

    class func focusedElement(in root: AXUIElement) -> AXUIElement? {
        guard let raw = attribute(root, kAXFocusedUIElementAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        return (raw as! AXUIElement)
    }

    class func accepts(_ element: AXUIElement) -> Bool { true }

    class func acceptsInlineRole(_ role: String, of element: AXUIElement) -> Bool {
        [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role)
    }

    class func acceptsSelection(_ element: AXUIElement) -> Bool { accepts(element) }
    class func allowsDocumentCopy(_ element: AXUIElement) -> Bool { false }
    class func selectionFocus(in root: AXUIElement) async throws -> AXUIElement? { focusedElement(in: root) }
    var hasPlainSelectionContext: Bool { false }

    class func documentSelection(in text: String, selection: NSRange, element: AXUIElement) -> NSRange? {
        selection
    }

    class func capture(from root: AXUIElement, appID: String) -> AXTarget? {
        guard let element = focusedElement(in: root) else { return nil }
        if let window = attribute(element, kAXWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID(),
           attribute(window as! AXUIElement, kAXMinimizedAttribute) as? Bool == true { return nil }
        if attribute(element, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole {
            EditorTestEvent.secureSkipped.emit()
            return nil
        }
        guard let role = attribute(element, kAXRoleAttribute) as? String,
              acceptsInlineRole(role, of: element),
              let value = attribute(element, kAXSelectedTextRangeAttribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var selection = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &selection), accepts(element) else { return nil }
        EditorTestEvent.readBody.emit()
        guard let text = attribute(element, kAXValueAttribute) as? String,
              let normalized = documentSelection(in: text, selection: NSRange(location: selection.location, length: selection.length), element: element),
              let range = Sentence.range(in: text, selection: normalized) else { return nil }
        let candidate = (text as NSString).substring(with: range)
        guard !candidate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return self.init(sourceAppID: appID, element: element, document: text, selection: selection, documentSelection: normalized, range: range, text: candidate)
    }

    var diagnosticEditor: DiagnosticEditor { .other }
    static func webDocument(_ field: AXUIElement) -> AXUIElement? {
        var element = field
        for _ in 0..<64 {
            guard let parent = attribute(element, kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID() else { return nil }
            element = parent as! AXUIElement
            if attribute(element, kAXRoleAttribute) as? String == "AXWebArea" { return element }
        }
        return nil
    }

    var preferredInsertion: InsertionMethod? { nil }

    // AX actions and geometry use the host's coordinate space. The expected document
    // after replacement always uses the range in AXValue.
    private var nativeStart: Int { selection.location + (range.location - documentSelection.location) }

    func selectedTargetMatches(excluding: Set<String>) -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == sourceAppID,
              let current = AXEditor.capture(excluding: excluding), sameOrigin(as: current) else { return false }
        return current.selected && current.range == range &&
            current.document.utf16.elementsEqual(document.utf16)
    }

    func selectReplacementRange() -> Bool {
        guard nativeStart >= 0 else { return false }
        var span = CFRange(location: nativeStart, length: range.length)
        guard let value = AXValueCreate(.cfRange, &span) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success
    }

    @MainActor func apply(_ replacement: String, excluding: Set<String>) async -> ApplyResult {
        guard AXIsProcessTrusted() else { return .permission }
        guard let current = AXEditor.capture(excluding: excluding), current.matches(self) else { return .changed }
        if !selected && !selectReplacementRange() { return .writeFailed }
        let expected = (document as NSString).replacingCharacters(in: range, with: replacement)
        var settable = DarwinBoolean(false)
        let status = AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable)
        let method = InsertionMethod.choose(preferred: preferredInsertion,
                                            directWriteReported: status == .success && settable.boolValue,
                                            webContent: Self.webDocument(element) != nil)
        if method == .paste { return await paste(replacement, expected: expected, excluding: excluding) }
        guard selectedTargetMatches(excluding: excluding) else { return .changed }
        EditorTestEvent.directWrite.emit()
        guard AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, replacement as CFString) == .success,
              let actual = attribute(element, kAXValueAttribute) as? String,
              actual.utf16.elementsEqual(expected.utf16) else { return .uncertain }
        return .success
    }

    public var selected: Bool { selection.length > 0 }

    func sameOrigin(as other: AXTarget) -> Bool {
        sourceAppID == other.sourceAppID && window == other.window && documentID == other.documentID && CFEqual(element, other.element)
    }

    public func matches(_ other: any EditorTarget) -> Bool {
        guard let other = other as? AXTarget else { return false }
        return sameOrigin(as: other) && document.utf16.elementsEqual(other.document.utf16) && range == other.range &&
        selection.location == other.selection.location && selection.length == other.selection.length
    }

    func ownsApplyFeedback(at current: any EditorTarget) -> Bool {
        if matches(current) { return true }
        guard let target = current as? AXTarget, sameOrigin(as: target) else { return false }
        // Selecting the sentence is part of applying from a caret.
        return target.document.utf16.elementsEqual(document.utf16) &&
            target.selected && target.range == range
    }

    public var fieldFrame: CGRect? {
        guard let elementFrame = frame(of: element) else { return nil }
        var visible = elementFrame
        var ancestor = element
        for _ in 0..<12 {
            guard let parent = attribute(ancestor, kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            ancestor = parent as! AXUIElement
            let role = attribute(ancestor, kAXRoleAttribute) as? String
            if role == kAXScrollAreaRole || role == kAXWindowRole, let bounds = frame(of: ancestor) {
                visible = visible.intersection(bounds)
            }
            if role == kAXWindowRole { break }
        }
        return visible
    }

    func frame(of element: AXUIElement) -> CGRect? {
        guard let position = attribute(element, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = attribute(element, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID(),
              let primary = NSScreen.screens.first else { return nil }
        var point = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
              AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else { return nil }
        return CGRect(x: point.x, y: primary.frame.maxY - point.y - dimensions.height,
                      width: dimensions.width, height: dimensions.height)
    }

    func paragraphBounds(_ relativeRange: NSRange) -> CGRect? { nil }

    public func characterBounds(_ relative: NSRange) -> CGRect? {
        var span = CFRange(location: nativeStart + relative.location, length: relative.length)
        guard let input = AXValueCreate(.cfRange, &span) else { return nil }
        var output: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, input, &output) == .success,
              let output, CFGetTypeID(output) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(output as! AXValue, .cgRect, &rect), !rect.isEmpty, !rect.isInfinite,
              let primary = NSScreen.screens.first else { return nil }
        rect.origin.y = primary.frame.maxY - rect.maxY
        return rect
    }
}

enum AXEditor {
    private static let targets: [String: AXTarget.Type] = [
        TextEditTarget.bundleID: TextEditTarget.self,
        ChromeTarget.bundleID: ChromeTarget.self,
        SafariTarget.bundleID: SafariTarget.self,
        NotesTarget.bundleID: NotesTarget.self,
        MessagesTarget.bundleID: MessagesTarget.self,
        SlackTarget.bundleID: SlackTarget.self
    ]

    static func selectionAdapter(for id: String) -> AXTarget.Type {
        return targets[id] ?? AXTarget.self
    }

    public static func capture(excluding: Set<String>) -> AXTarget? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              let id = app.bundleIdentifier, !excluding.contains(id), app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.15)
        let adapter = targets[id] ?? AXTarget.self
        return adapter.capture(from: root, appID: id)
    }

}

public enum LocalGrammarChecker {
    public static func issue(in text: String) -> NSRange? {
        var count = 0
        let matches = NSSpellChecker.shared.check(text, range: NSRange(location: 0, length: (text as NSString).length),
            types: NSTextCheckingResult.CheckingType.spelling.rawValue | NSTextCheckingResult.CheckingType.grammar.rawValue,
            options: [:], inSpellDocumentWithTag: 0, orthography: nil, wordCount: &count)
        return matches.first?.range
    }
}
