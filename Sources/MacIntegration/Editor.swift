import AppKit
import ApplicationServices
import Domain

private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}

public struct EditTarget {
    let element: AXUIElement
    fileprivate let document: String
    fileprivate let selection: CFRange
    fileprivate let range: NSRange
    public let text: String
    public let appID: String
    public var selected: Bool { selection.length > 0 }

    public func matches(_ other: Self) -> Bool {
        CFEqual(element, other.element) && document.utf16.elementsEqual(other.document.utf16) && range == other.range &&
        selection.location == other.selection.location && selection.length == other.selection.length
    }

    public var fieldFrame: CGRect? {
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

    public func anchor(relativeRange: NSRange?) -> CGRect? {
        let relative = relativeRange ?? NSRange(location: max(0, range.length - 1), length: min(1, range.length))
        var span = CFRange(location: range.location + relative.location, length: relative.length)
        guard let input = AXValueCreate(.cfRange, &span) else { return nil }
        var output: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, input, &output) == .success,
              let output, CFGetTypeID(output) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(output as! AXValue, .cgRect, &rect), rect.height > 0,
              let primary = NSScreen.screens.first else { return nil }
        rect.origin.y = primary.frame.maxY - rect.maxY
        return rect
    }
}

public enum Editor {
    public static func capture(excluding: Set<String>) -> EditTarget? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              let id = app.bundleIdentifier, !excluding.contains(id), app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.15)
        guard let raw = attribute(root, kAXFocusedUIElementAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        let element = raw as! AXUIElement
        guard let role = attribute(element, kAXRoleAttribute) as? String,
              [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
              attribute(element, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
              let value = attribute(element, kAXSelectedTextRangeAttribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var selection = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &selection),
              let text = attribute(element, kAXValueAttribute) as? String,
              let range = Sentence.range(in: text, selection: NSRange(location: selection.location, length: selection.length)) else { return nil }
        let candidate = (text as NSString).substring(with: range)
        guard !candidate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return EditTarget(element: element, document: text, selection: selection, range: range, text: candidate, appID: id)
    }

    public static func canApply(_ target: EditTarget) -> Bool {
        guard target.appID == "com.apple.TextEdit" else { return false }
        return [kAXSelectedTextRangeAttribute, kAXSelectedTextAttribute].allSatisfy {
            var writable = DarwinBoolean(false)
            return AXUIElementIsAttributeSettable(target.element, $0 as CFString, &writable) == .success && writable.boolValue
        }
    }

    public static func apply(_ replacement: String, to target: EditTarget, excluding: Set<String>) -> Bool {
        guard let current = capture(excluding: excluding), current.matches(target), canApply(target) else { return false }
        var span = CFRange(location: target.range.location, length: target.range.length)
        guard let value = AXValueCreate(.cfRange, &span),
              AXUIElementSetAttributeValue(target.element, kAXSelectedTextRangeAttribute as CFString, value) == .success,
              let selected = capture(excluding: excluding), CFEqual(selected.element, target.element),
              selected.range == target.range, selected.document.utf16.elementsEqual(target.document.utf16) else { return false }
        return AXUIElementSetAttributeValue(target.element, kAXSelectedTextAttribute as CFString, replacement as CFString) == .success
    }

    public static func issue(in text: String) -> NSRange? {
        var count = 0
        let matches = NSSpellChecker.shared.check(text, range: NSRange(location: 0, length: (text as NSString).length),
            types: NSTextCheckingResult.CheckingType.spelling.rawValue | NSTextCheckingResult.CheckingType.grammar.rawValue,
            options: [:], inSpellDocumentWithTag: 0, orthography: nil, wordCount: &count)
        return matches.first?.range
    }
}
