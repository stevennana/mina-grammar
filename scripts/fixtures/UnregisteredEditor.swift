import AppKit

// Standalone host with no production adapter or policy entry.
final class IgnoringEditor: NSTextView {
    override func setAccessibilitySelectedText(_ selectedText: String?) {}
}

final class PasteEditor: NSTextView {
    override func accessibilityIsAttributeSettable(_ attribute: NSAccessibility.Attribute) -> Bool {
        if attribute == .selectedText { return false }
        return super.accessibilityIsAttributeSettable(attribute)
    }

    override func isAccessibilitySelectorAllowed(_ selector: Selector) -> Bool {
        if selector == NSSelectorFromString("setAccessibilitySelectedText:") { return false }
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
case "--ignore-write": editor = IgnoringEditor(frame: frame)
case "--paste": editor = PasteEditor(frame: frame)
default: editor = NSTextView(frame: frame)
}
editor.allowsUndo = true
editor.setAccessibilityIdentifier("fixture-body")
editor.string = "MG test.\nShe have sent the report.\nBetween.\nShe have sent the report.\nEnd."
let menu = NSMenu()
let edit = NSMenuItem()
menu.addItem(edit)
edit.submenu = NSMenu(title: "Edit")
edit.submenu?.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
edit.submenu?.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
app.mainMenu = menu
window.title = "Mina Grammar disposable editor"
window.contentView = editor
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(editor)
app.activate(ignoringOtherApps: true)
app.run()
