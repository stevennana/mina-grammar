import ApplicationServices
import Foundation

final class TextEditTarget: AXTarget {
    static let bundleID = "com.apple.TextEdit"

    override var canApply: Bool {
        return [kAXSelectedTextRangeAttribute, kAXSelectedTextAttribute].allSatisfy {
            var writable = DarwinBoolean(false)
            return AXUIElementIsAttributeSettable(element, $0 as CFString, &writable) == .success && writable.boolValue
        }
    }

    override func apply(_ replacement: String, excluding: Set<String>) -> Bool {
        guard let current = AXEditor.capture(excluding: excluding), current.matches(self), canApply else { return false }
        var span = CFRange(location: range.location, length: range.length)
        guard let value = AXValueCreate(.cfRange, &span),
              AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success,
              let selected = AXEditor.capture(excluding: excluding), CFEqual(selected.element, element),
              selected.range == range, selected.document.utf16.elementsEqual(document.utf16) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, replacement as CFString) == .success
    }
}
