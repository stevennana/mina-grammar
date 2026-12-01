import AppKit
import ApplicationServices

/// Explicit opt-in. The driver never creates a recipient, sends a message, or deletes a note.
func preparedEditor(bundle: URL, directory: URL, option: String) throws {
    let generic = ["--late-copy", "--late-focus", "--unregistered", "--ignore-write", "--paste"].contains(option)
    let notes = option == "--notes"
    let id = generic ? "org.example.MinaGrammarFixture" : notes ? "com.apple.Notes" : "com.apple.MobileSMS"
    let fieldID = generic ? "fixture-body" : notes ? "Note Body Text View" : "messageBodyField"
    let sentence = "She have sent the report."
    let suggestion = "She has sent the report."
    let source = (notes || generic) ? ["MG test.", sentence, "Between.", sentence, "End."].joined(separator: "\n")
                       : "MG test. " + sentence + " End."
    let host = try until("Open the prepared fixture first") { NSRunningApplication.runningApplications(withBundleIdentifier: id).first }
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
                               arguments: (generic || option == "--messages") ? ["-appPolicyModes", "{}"] : ["-appPolicyModes", "{ \"" + id + "\" = insert; }"])
    defer { app.stop() }
    let range = (source as NSString).range(of: sentence, options: .backwards)
    var selection = CFRange(location: range.location, length: range.length)
    try window.check()
    try expect(AXUIElementSetAttributeValue(field,kAXSelectedTextRangeAttribute as CFString,AXValueCreate(.cfRange,&selection)!) == .success, "Cannot select fixture sentence")
    try app.press("Correct", from: window)
    _ = try until("Missing generated suggestion") { app.control("Copy") }
    if option.hasPrefix("--late-") {
        try latePaste(app, window: window, field: field, source: source, changeCopy: option == "--late-copy")
        return
    }
    if option != "--ignore-write" {
        try expect(app.control("Insert") != nil && app.availableActionsMarker == nil, "Expected both actions and no marker")
        let usingPaste = option == "--paste" || option == "--messages"
        let previous = usingPaste ? try clipboardContents() : []
        if !notes { try app.press("Insert", from: window) } else { try window.key(48) }
        let expected = (source as NSString).replacingCharacters(in:range, with:suggestion)
        _ = try until("Partial replacement failed") { attr(field,kAXValueAttribute) as? String == expected ? true : nil }
        _ = try until("Applied card remained visible") { app.panel == nil ? true : nil }
        try window.key(6, flags:.maskCommand)
        _ = try until("Undo failed") { attr(field,kAXValueAttribute) as? String == source ? true : nil }
        try expect(try app.count("apply") == 1, "Incorrect write count")
        if usingPaste { _ = try until("Clipboard was not restored") { (try? clipboardContents()) == previous ? true : nil } }
        let event = usingPaste ? "pasteWrite" : "directWrite"
        try expect(try app.count(event) == 1, "Incorrect insertion method")
        record((option == "--messages" ? "Messages: Insert" : generic ? "Unregistered editor: Insert" : "Notes: Tab") + " replaced the target once; undo restored the original")
    } else {
        try expect(app.availableActionsMarker == nil, "Insert override showed C")
        try app.press("Insert", from: window)
        _ = try until("Insert was not attempted") { (try? app.count("apply")) == 1 ? true : nil }
        let close = try until("Missing unconfirmed-change alert") {
            app.control("Export this incident…") == nil ? nil : app.control("Close")
        }
        try expect(AXUIElementPerformAction(close, kAXPressAction as CFString) == .success, "Cannot close incident")

        try expect(attr(field,kAXValueAttribute) as? String == source, "Unexpected fixture change")
        try expect(try app.count("directWrite") == 1 && app.count("pasteWrite") == 0, "Unexpected retry")
        record("Unregistered editor: ignored direct write reported once; no paste retry")

    }
}

private func clipboardContents() throws -> [[String: Data]] {
    try (NSPasteboard.general.pasteboardItems ?? []).map { item in
        var contents: [String: Data] = [:]
        for type in item.types {
            guard let data = item.data(forType: type) else { throw TestFailure("Cannot compare clipboard") }
            contents[type.rawValue] = data
        }
        return contents
    }
}

private func latePaste(_ app: InstalledApp, window: FixtureWindow, field: AXUIElement,
                       source: String, changeCopy: Bool) throws {
    guard let hostWindow = element(attr(window.root, kAXFocusedWindowAttribute)),
          let second = find(hostWindow, { attr($0,kAXIdentifierAttribute) as? String == "second-body" }) else {
        throw TestFailure("Missing disposable second field")
    }
    let board = NSPasteboard.general
    let generation = board.changeCount
    let previous = try clipboardContents()
    try expect(board.changeCount == generation, "Clipboard changed during fixture preparation")
    let items = previous.map { contents in
        let item = NSPasteboardItem()
        for (name, bytes) in contents { item.setData(bytes, forType: NSPasteboard.PasteboardType(name)) }
        return item
    }
    let marker = NSPasteboard.PasteboardType("org.example.MinaGrammarFixture.owner")
    let token = UUID().uuidString
    func write(_ value: String) throws {
        let item = NSPasteboardItem()
        item.setString(value, forType: .string)
        item.setString(token, forType: marker)
        board.clearContents()
        try expect(board.writeObjects([item]), "Cannot set fixture clipboard")
    }
    try write("Prior fixture copy")
    defer {
        if board.string(forType: marker) == token {
            board.clearContents()
            if !items.isEmpty { board.writeObjects(items) }
        }
    }
    try app.press("Insert", from: window)
    _ = try until("Paste was not queued") { attr(hostWindow,kAXTitleAttribute) as? String == "Delayed paste queued" ? true : nil }
    if changeCopy { try write("New fixture copy") }
    else {
        try expect(AXUIElementSetAttributeValue(second,kAXFocusedAttribute as CFString,kCFBooleanTrue) == .success,
                   "Cannot focus disposable second field")
    }
    _ = try until("Delayed paste did not finish") { attr(hostWindow,kAXTitleAttribute) as? String == "Delayed paste finished" ? true : nil }
    try expect(try app.count("pasteWrite") == 1 && app.count("directWrite") == 0, "Unexpected retry")
    let text = attr(field,kAXValueAttribute) as? String ?? ""
    try expect(!text.contains("New fixture copy") && !text.contains("Prior fixture copy"), "Unrelated clipboard contents reached the original field")
    try expect(attr(second,kAXValueAttribute) as? String == "Second fixture field", "Delayed command wrote into the other field")
    try expect(text == source || text.contains("She has sent the report."), "Unexpected target text")
    record("Late paste preserved clipboard and target ownership")
}
