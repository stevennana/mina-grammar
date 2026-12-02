import AppKit
import ApplicationServices

/// Opt-in, local examples only. Requires a prepared, unsent single-line Slack draft.
func slackComposer(bundle: URL, directory: URL) throws {
    let id = "com.tinyspeck.slackmacgap"
    let source = "I just wanted to ask if you could share the draft."
    let expected = "Could you share the draft?"
    guard let slack = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else {
        throw TestFailure("Open Slack with the disposable draft")
    }
    _ = slack.activate(options: .activateAllWindows)
    let app = try InstalledApp(bundle: bundle, directory: directory, arguments: ["-appPolicyModes", "{}"])
    defer { app.stop() }
    let root = AXUIElementCreateApplication(slack.processIdentifier)
    let field = try until("Slack composer did not expose the prepared draft") { () -> AXUIElement? in
        guard let current = element(attr(root, kAXFocusedUIElementAttribute)),
              (attr(current, "AXDOMClassList") as? [String])?.contains("ql-editor") == true,
              (attr(current, kAXValueAttribute) as? String)?.trimmingCharacters(in: .newlines) == source else { return nil }
        return current
    }
    let original = attr(field, kAXValueAttribute) as? String
    let window = FixtureWindow(app: slack, field: field)
    try window.key(124, flags: .maskCommand)
    try window.key(123, flags: [.maskCommand, .maskShift])
    _ = try until("Missing positioned Slack badge") { app.control("Refine") }
    guard let run = find(field, { attr($0, kAXRoleAttribute) as? String == kAXStaticTextRole && attr($0, kAXValueAttribute) as? String == source }),
          let position = attr(run, kAXPositionAttribute), let size = attr(run, kAXSizeAttribute),
          let badge = app.panel else { throw TestFailure("Missing Slack text or badge bounds") }
    var origin = CGPoint.zero
    var dimensions = CGSize.zero
    try expect(AXValueGetValue(position as! AXValue, .cgPoint, &origin) && AXValueGetValue(size as! AXValue, .cgSize, &dimensions),
               "Cannot read Slack text bounds")
    try expect(abs(badge.minX - origin.x) <= 6 && abs(badge.minY - origin.y - dimensions.height) <= 8,
               "Badge is not adjacent to the rendered Slack sentence")
    record("Slack: badge beside the rendered sentence")
    try app.press("Refine", from: window)
    _ = try until("No Slack suggestion") { app.control("Copy") }
    try expect(app.control("Insert") != nil && app.availableActionsMarker == nil, "Missing Slack Insert action")
    try app.copy(expected: expected, from: window)
    try expect(attr(field, kAXValueAttribute) as? String == original, "Copy changed the Slack draft")
    try window.key(124)
    try window.key(123, flags: [.maskCommand, .maskShift])
    try app.press("Refine", from: window)
    try app.press("Insert", from: window)
    _ = try until("Slack Insert did not replace the selected text") {
        (attr(field, kAXValueAttribute) as? String)?.trimmingCharacters(in: .newlines) == expected ? true : nil
    }
    _ = try until("Paste verification still active") {
        NSPasteboard.general.types?.contains(.init("com.stevennana.LightGrammar.paste-operation")) == true ? nil : true
    }
    try window.key(6, flags: .maskCommand)
    _ = try until("Slack Undo did not restore the draft") { attr(field, kAXValueAttribute) as? String == original ? true : nil }
    try expect(try app.count("pasteWrite") == 1 && app.count("apply") == 1, "Unexpected Slack write count")
    record("Slack composer: selected text, Refine, Copy, Insert and one Undo in an unsent draft")
}

/// Always use a disposable draft with these exact two paragraphs. No input is sent to Slack.
func slackPlacement(bundle: URL, directory: URL) throws {
    let lines = ["Short question?", "Please let me know. Could you share the document?"]
    let source = lines.joined(separator: "\n")
    guard let host = NSRunningApplication.runningApplications(withBundleIdentifier: "com.tinyspeck.slackmacgap").first else { throw TestFailure("Open Slack") }
    _ = host.activate(options: .activateAllWindows)
    let app = try InstalledApp(bundle: bundle, directory: directory, arguments: ["-appPolicyModes","{}"])
    defer { app.stop() }
    let root = AXUIElementCreateApplication(host.processIdentifier)
    let field = try until("Focus the two-paragraph Slack fixture") {
        element(attr(root,kAXFocusedUIElementAttribute)).flatMap { (attr($0,kAXValueAttribute) as? String)?.trimmingCharacters(in: .newlines) == source ? $0 : nil }
    }
    let window = FixtureWindow(app: host, field: field)
    func textFrame(_ line: String) throws -> CGRect {
        guard let run = find(field, { attr($0,kAXRoleAttribute) as? String == kAXStaticTextRole && attr($0,kAXValueAttribute) as? String == line }),
              let p = attr(run,kAXPositionAttribute), let s = attr(run,kAXSizeAttribute) else { throw TestFailure("Slack text run missing") }
        var pt = CGPoint.zero, size = CGSize.zero
        try expect(AXValueGetValue(p as! AXValue,.cgPoint,&pt) && AXValueGetValue(s as! AXValue,.cgSize,&size), "Cannot read text run")
        return CGRect(origin: pt, size: size)
    }
    let first = try textFrame(lines[0]), second = try textFrame(lines[1])
    for (label, expected, frame) in [("short",lines[0],first), ("mid-paragraph","let me know",second), ("multiline",source,first.union(second))] {
        if label == "short" {
            try window.key(126, flags:.maskCommand)
            try window.key(124, flags:[.maskCommand,.maskShift])
        } else if label == "mid-paragraph" {
            try window.key(125, flags:.maskCommand)
            try window.key(123, flags:.maskCommand)
            for _ in "Please ".utf16 { try window.key(124) }
            for _ in expected.utf16 { try window.key(124, flags:.maskShift) }
        } else {
            try window.key(125, flags:.maskCommand)
            try window.key(126, flags:[.maskCommand,.maskShift])
        }
        _ = try until("Wrong Slack selection for " + label) {
            guard let selected = attr(field,kAXSelectedTextAttribute) as? String else { return nil as Bool? }
            // Chromium may omit Quill's paragraph separators in AXSelectedText.
            return selected.trimmingCharacters(in:.newlines) == expected ||
                (label == "multiline" && selected == lines.joined() && targetRange(field)?.location == 0) ? true : nil
        }
        _ = try until("Slack paragraph position mismatch: " + label) {
            guard let panel = app.panel, app.control("Refine") != nil || app.control("Correct") != nil else { return nil as Bool? }
            return abs(panel.minX-frame.minX) <= 6 && abs(panel.minY-frame.maxY-2) <= 6 ? true : nil
        }
        record("Slack " + label + ": bottom-left of the verified paragraph bounds")
    }
}
