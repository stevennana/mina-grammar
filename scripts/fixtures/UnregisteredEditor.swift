import AppKit

// Standalone host with no production adapter or policy entry.
final class IgnoringEditor: NSTextView {
    override func setAccessibilitySelectedText(_ selectedText: String?) {}
}

class PasteEditor: NSTextView {
    override func accessibilityIsAttributeSettable(_ attribute: NSAccessibility.Attribute) -> Bool {
        if attribute == .selectedText { return false }
        return super.accessibilityIsAttributeSettable(attribute)
    }

    override func isAccessibilitySelectorAllowed(_ selector: Selector) -> Bool {
        if selector == NSSelectorFromString("setAccessibilitySelectedText:") { return false }
        return super.isAccessibilitySelectorAllowed(selector)
    }
}

final class DelayedEditor: PasteEditor {
    let other = NSTextView()
    override func paste(_ sender: Any?) {
        window?.title = "Delayed paste queued"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            // Read only synthetic test strings; never insert unrelated clipboard data.
            guard let value = NSPasteboard.general.string(forType: .string),
                  ["Prior fixture copy", "New fixture copy", "She has sent the report."].contains(value),
                  let target = self.window?.firstResponder as? NSTextView else { return }
            target.insertText(value, replacementRange: target.selectedRange())
            self.window?.title = "Delayed paste finished"
        }
    }
}

final class CopyOnlyEditor: NSTextView {
    override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        if attribute == .selectedTextRange || attribute == .selectedText || attribute == .value { return nil }
        return super.accessibilityAttributeValue(attribute)
    }
    override func isAccessibilitySelectorAllowed(_ selector: Selector) -> Bool {
        let name = NSStringFromSelector(selector)
        if ["accessibilitySelectedTextRange", "accessibilitySelectedText", "accessibilityValue"].contains(name) { return false }
        return super.isAccessibilitySelectorAllowed(selector)
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(contentRect: NSRect(x: 150, y: 220, width: 520, height: 180),
                      styleMask: [.titled, .closable], backing: .buffered, defer: false)
let frame = window.contentView!.bounds
let editor: NSTextView
switch CommandLine.arguments.last {
case "--selection-copy": editor = CopyOnlyEditor(frame: frame)
case "--ignore-write": editor = IgnoringEditor(frame: frame)
case "--late-copy", "--late-focus": editor = DelayedEditor(frame: frame)
case "--paste": editor = PasteEditor(frame: frame)
default: editor = NSTextView(frame: frame)
}
editor.allowsUndo = true
editor.setAccessibilityIdentifier("fixture-body")
editor.string = "MG test.\nShe have sent the report.\nBetween.\nShe have sent the report.\nEnd."
if CommandLine.arguments.contains("--selection-copy") {
    editor.string = "We has updates.\n\n```swift\nCODE_CANARY\n```\n\nPlease checks this.\n\n![ALT_CANARY](https://example.invalid/URL_CANARY)"
}
let menu = NSMenu()
let edit = NSMenuItem()
menu.addItem(edit)
edit.submenu = NSMenu(title: "Edit")
edit.submenu?.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
edit.submenu?.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
edit.submenu?.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
edit.submenu?.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
app.mainMenu = menu
window.title = "Mina Grammar disposable editor"
if let delayed = editor as? DelayedEditor, let content = window.contentView {
    editor.frame = NSRect(x: 0, y: 80, width: 510, height: 90)
    delayed.other.frame = NSRect(x: 0, y: 0, width: 510, height: 72)
    delayed.other.string = "Second fixture field"
    delayed.other.setAccessibilityIdentifier("second-body")
    content.addSubview(editor)
    content.addSubview(delayed.other)
} else { window.contentView = editor }
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(editor)
app.activate(ignoringOtherApps: true)
app.run()
