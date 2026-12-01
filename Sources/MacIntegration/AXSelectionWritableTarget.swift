import ApplicationServices
import Foundation
import Application

class AXSelectionWritableTarget: AXTarget {
    override class var supportsInsertion: Bool { true }
    override var canApply: Bool {
        return [kAXSelectedTextRangeAttribute, kAXSelectedTextAttribute].allSatisfy {
            var writable = DarwinBoolean(false)
            return AXUIElementIsAttributeSettable(element, $0 as CFString, &writable) == .success && writable.boolValue
        }
    }

    override func apply(_ replacement: String, excluding: Set<String>) -> ApplyResult {
        guard AXIsProcessTrusted() else { return .permission }
        guard let current = AXEditor.capture(excluding: excluding), current.matches(self) else { return .changed }
        guard canApply else { return .writeFailed }
        var span = CFRange(location: range.location, length: range.length)
        guard let value = AXValueCreate(.cfRange, &span),
              AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success else { return .writeFailed }
        guard let selected = AXEditor.capture(excluding: excluding), CFEqual(selected.element, element),
              selected.range == range, selected.document.utf16.elementsEqual(document.utf16) else { return .changed }
        let expected = (document as NSString).replacingCharacters(in: range, with: replacement)
        guard AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, replacement as CFString) == .success,
              let actual = attribute(element, kAXValueAttribute) as? String,
              actual.utf16.elementsEqual(expected.utf16) else { return .uncertain }
        return .success
    }
}
