import AppKit
import ApplicationServices

/// Explicit opt-in. The driver never creates a recipient, sends a message, or deletes a note.
func preparedAppleEditor(bundle: URL, directory: URL, notes: Bool) throws {
    let id = notes ? "com.apple.Notes" : "com.apple.MobileSMS"
    let fieldID = notes ? "Note Body Text View" : "messageBodyField"
    let sentence = "She have sent the report."
    let suggestion = "She has sent the report."
    let source = notes ? ["MG test.", sentence, "Between.", sentence, "End."].joined(separator: "\n")
                       : "MG test. " + sentence + " End."
    guard let host = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { throw TestFailure("Open the prepared fixture first") }
    _ = host.activate(options: .activateAllWindows)
    let root = AXUIElementCreateApplication(host.processIdentifier)
    let field = try until("Focus the prepared note body or unsent message body") { () -> AXUIElement? in
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == host.processIdentifier,
              let field = element(attr(root,kAXFocusedUIElementAttribute)),
              attr(field,kAXIdentifierAttribute) as? String == fieldID,
              attr(field,kAXValueAttribute) as? String == source else { return nil }
        return field
    }
    let window = FixtureWindow(app: host, field: field)
    let app = try InstalledApp(bundle: bundle, directory: directory,
                               arguments: ["-appPolicyModes", "{ \"" + id + "\" = insert; }"])
    defer { app.stop() }
    let range = (source as NSString).range(of: sentence, options: .backwards)
    var selection = CFRange(location: range.location, length: range.length)
    try window.check()
    try expect(AXUIElementSetAttributeValue(field,kAXSelectedTextRangeAttribute as CFString,AXValueCreate(.cfRange,&selection)!) == .success, "Cannot select fixture sentence")
    try app.press("Correct", from: window)
    _ = try until("Missing generated suggestion") { app.control("Copy") }
    if notes {
        try expect(app.control("Apply") != nil && app.availableActionsMarker == nil, "Expected copy and apply on note body")
        try window.key(48)
        let expected = (source as NSString).replacingCharacters(in:range, with:suggestion)
        _ = try until("Notes partial replacement failed") { attr(field,kAXValueAttribute) as? String == expected ? true : nil }
        _ = try until("Applied card remained visible") { app.panel == nil ? true : nil }
        try window.key(6, flags:.maskCommand)
        _ = try until("Notes undo failed") { attr(field,kAXValueAttribute) as? String == source ? true : nil }
        try expect(try app.count("apply") == 1, "Incorrect Notes write count")
        record("Notes: Tab replaced the second sentence once; undo restored all lines")
    } else {
        try expect(app.control("Apply") == nil && app.availableActionsMarker == "C", "Unexpected Messages insertion capability")
        try app.copy(expected:suggestion, from:window)
        try expect(try app.count("apply") == 0 && attr(field,kAXValueAttribute) as? String == source, "Draft was edited during copy")
        record("Messages: Insert preference safely fell back to copy; unsent draft preserved")
    }
}
