import ApplicationServices
import Domain
import Foundation

final class ChromeTarget: BrowserTarget {
    static let bundleID = "com.google.Chrome"
    private var requestedMarkers: AXTextMarkerRange?

    private class func belongs(_ run: AXUIElement, to field: AXUIElement) -> Bool {
        var current = run
        for _ in 0..<64 {
            if CFEqual(current,field) { return true }
            guard let parent = attribute(current,kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID() else { return false }
            current = parent as! AXUIElement
        }
        return false
    }

    override func selectReplacementRange() -> Bool {
        guard documentSelection.location != selection.location else { return super.selectReplacementRange() }
        // At a paragraph seam the end of one run and the start of the next can have
        // the same numeric AX offset. Only select an independently identified run.
        guard let raw = attribute(element,"AXSelectedTextMarkerRange"), CFGetTypeID(raw) == AXTextMarkerRangeGetTypeID() else { return false }
        let cursor = AXTextMarkerRangeCopyStartMarker(raw as! AXTextMarkerRange)
        guard let owner = Self.parameter(element,"AXUIElementForTextMarker",cursor), CFGetTypeID(owner) == AXUIElementGetTypeID() else { return false }
        let run = owner as! AXUIElement
        guard Self.belongs(run,to:element), attribute(run,kAXRoleAttribute) as? String == kAXStaticTextRole,
              (attribute(run,kAXValueAttribute) as? String)?.utf16.elementsEqual(text.utf16) == true,
              let desired = Self.parameter(element,"AXTextMarkerRangeForUIElement",run),
              CFGetTypeID(desired) == AXTextMarkerRangeGetTypeID() else { return false }
        requestedMarkers = (desired as! AXTextMarkerRange)
        return AXUIElementSetAttributeValue(element,"AXSelectedTextMarkerRange" as CFString,desired) == .success
    }

    override func selectedTargetMatches(excluding: Set<String>) -> Bool {
        guard super.selectedTargetMatches(excluding:excluding) else { return false }
        guard let desired = requestedMarkers else { return true }
        guard let raw = attribute(element,"AXSelectedTextMarkerRange"), CFGetTypeID(raw) == AXTextMarkerRangeGetTypeID() else { return false }
        let actual = raw as! AXTextMarkerRange
        return CFEqual(AXTextMarkerRangeCopyStartMarker(desired),AXTextMarkerRangeCopyStartMarker(actual)) &&
               CFEqual(AXTextMarkerRangeCopyEndMarker(desired),AXTextMarkerRangeCopyEndMarker(actual))
    }

    override class func documentSelection(in text: String, selection: NSRange, element: AXUIElement) -> NSRange? {
        guard text.contains("\n") else { return selection }
        if selection.length > 0 {
            guard let selected = attribute(element,kAXSelectedTextAttribute) as? String else { return nil }
            return ChromeSelectionRange.resolve(body:text, raw:selection, selected:selected)
        }
        let body = text as NSString
        guard selection.location >= 0, selection.location <= body.length else { return nil }
        let alternate = ChromeSelectionRange.expandedOffset(selection.location, in: text)
        guard let alternate, alternate != selection.location else { return selection }

        // At a rich paragraph boundary the numeric offset alone cannot tell whether
        // the caret is before or after the separator. Verify its owning text run.
        if let raw = attribute(element, "AXSelectedTextMarkerRange"), CFGetTypeID(raw) == AXTextMarkerRangeGetTypeID() {
            let cursor = AXTextMarkerRangeCopyStartMarker(raw as! AXTextMarkerRange)
            if let owner = parameter(element, "AXUIElementForTextMarker", cursor), CFGetTypeID(owner) == AXUIElementGetTypeID() {
                let run = owner as! AXUIElement
                if CFEqual(run,element), let all = parameter(element,"AXTextMarkerRangeForUIElement",element),
                   let full = parameter(element,"AXStringForTextMarkerRange",all) as? String,
                   full.utf16.elementsEqual(text.utf16) { return selection }
                if belongs(run,to:element), attribute(run,kAXRoleAttribute) as? String == kAXStaticTextRole,
                   let runText = attribute(run,kAXValueAttribute) as? String,
                   let rawRun = parameter(element,"AXTextMarkerRangeForUIElement",run),
                   CFGetTypeID(rawRun) == AXTextMarkerRangeGetTypeID() {
                    let start = AXTextMarkerRangeCopyStartMarker(rawRun as! AXTextMarkerRange)
                    let prefixRange = AXTextMarkerRangeCreate(kCFAllocatorDefault,start,cursor)
                    if let prefix = parameter(element,"AXStringForTextMarkerRange",prefixRange) as? String,
                       let offset = ChromeSelectionRange.caret(in:text, candidates:[selection.location, alternate], run:runText, prefix:prefix) {
                        return NSRange(location:offset,length:0)
                    }
                }
            }
        }
        // Without corroboration, only proceed if both offsets identify the same sentence.
        let other = NSRange(location:alternate,length:0)
        return Sentence.range(in:text,selection:selection) == Sentence.range(in:text,selection:other) ? selection : nil
    }

    private class func parameter(_ el: AXUIElement, _ name: String, _ input: CFTypeRef) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyParameterizedAttributeValue(el,name as CFString,input,&value) == .success ? value : nil
    }

    override class func isEditableContainer(_ role: String, _ element: AXUIElement) -> Bool {
        guard role == kAXGroupRole, let editor = attribute(element, "AXEditableAncestor"),
              CFGetTypeID(editor) == AXUIElementGetTypeID(), CFEqual(editor, element) else { return false }
        return true
    }

    override class func focusedElement(in root: AXUIElement) -> AXUIElement? {
        // A role query enables Chromium's on-demand accessibility tree on macOS.
        _ = attribute(root, kAXRoleAttribute)
        return super.focusedElement(in: root)
    }

    override class func selectionFocus(in root: AXUIElement) async throws -> AXUIElement? {
        if let focused = focusedElement(in: root) { return focused }
        for _ in 0..<24 {
            try await Task.sleep(nanoseconds: 50_000_000)
            if let focused = super.focusedElement(in: root) { return focused }
        }
        return nil
    }
}
