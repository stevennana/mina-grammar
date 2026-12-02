import AppKit
import ApplicationServices

/// Every launched process uses a disposable profile. Check ownership before sending input.
func isolatedEditor(bundle: URL, directory: URL, html: String, chrome: Bool, forceAccessibility: Bool, googleTranslate: Bool = false) throws {
    let id = chrome ? "com.google.Chrome" : "com.microsoft.VSCode"
    guard let host = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
          let executable = Bundle(url: host)?.executableURL else { throw TestFailure("Missing editor " + id) }
    let title = "MinaGrammar-" + UUID().uuidString + (chrome ? ".html" : ".txt")
    let file = directory.appendingPathComponent(title)
    let profile = directory.appendingPathComponent("profile")
    let process = Process()
    process.executableURL = executable
    var args = ["--user-data-dir=" + profile.path]
    if forceAccessibility { args.append("--force-renderer-accessibility") }
    if chrome {
        try html.replacingOccurrences(of: "__KIND__", with: "chrome").write(to: file, atomically: true, encoding: .utf8)
        let page = googleTranslate ? "https://translate.google.co.kr/?hl=ko&sl=en&tl=ko&text=asks%20anything%3F%20&op=translate" : file.absoluteString
        args += ["--no-first-run", "--no-default-browser-check", "--disable-sync", page]
    } else {
        let user = profile.appendingPathComponent("User")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        var settings = ["workbench.startupEditor": "none"]
        if forceAccessibility { settings["editor.accessibilitySupport"] = "on" }
        try JSONEncoder().encode(settings).write(to: user.appendingPathComponent("settings.json"))
        try original.write(to: file, atomically: true, encoding: .utf8)
        args += ["--extensions-dir=" + directory.appendingPathComponent("extensions").path, "--disable-extensions", "--new-window", "--goto", file.path + ":4:5"]
    }
    process.arguments = args
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    defer {
        if process.isRunning {
            _ = NSRunningApplication(processIdentifier: process.processIdentifier)?.terminate()
            if (try? until("Fixture quit", seconds: 3, { process.isRunning ? nil : true })) == nil {
                kill(process.processIdentifier, SIGKILL)
            }
            process.waitUntilExit()
        }
    }
    let running = try until("Isolated host did not launch", seconds: 12) { NSRunningApplication(processIdentifier: process.processIdentifier).flatMap { $0.isFinishedLaunching ? $0 : nil } }
    let root = AXUIElementCreateApplication(process.processIdentifier)
    if googleTranslate {
        _ = running.activate(options: .activateAllWindows)
        try googleTranslateCase(bundle: bundle, directory: directory, chrome: running, root: root)
        return
    }
    _ = try until("Isolated editor did not open the fixture window", seconds: 30) {
        (attr(root, kAXWindowsAttribute) as? [AXUIElement])?.first {
            (attr($0, kAXTitleAttribute) as? String)?.contains(title) == true
        }
    }
    _ = running.activate(options: .activateAllWindows)
    let window = try FixtureWindow(appID: id, title: title)
    let app = try InstalledApp(bundle: bundle, directory: directory,
                               arguments: ["-appPolicyModes", "{ \"" + id + "\" = insert; }"])
    defer { app.stop() }
    if chrome { try window.key(19, flags: fixtureFlags) }
    else {
        try window.key(18, flags: .maskCommand)
    }
    let field = try until("Focused field did not expose the synthetic document", seconds: 8) {
        window.field.flatMap { attr($0,kAXValueAttribute) as? String == original ? $0 : nil }
    }
    let span = (original as NSString).range(of: phrase, options: .backwards)
    if !chrome {
        try window.key(125, flags: .maskCommand)
        try window.key(126)
        try window.key(123, flags: .maskCommand)
        try window.key(124, flags: [.maskCommand, .maskShift])
        _ = try until("Editor did not select the second occurrence") {
            targetRange(field).flatMap { $0.location == span.location && $0.length == span.length ? true : nil }
        }
    }
    if chrome {
        let body = original as NSString
        let multilineEnd = body.range(of: "Between.").location
        for (key, label, selection) in [(CGKeyCode(22), "short", NSRange(location: 0, length: 6)),
                                        (26, "mid-paragraph", body.range(of: "tween")),
                                        (28, "multiline", NSRange(location: 0, length: multilineEnd))] {
            try window.key(key, flags: fixtureFlags)
            _ = try until("Missing Chrome test selection") { targetRange(field).flatMap {
                $0.location == selection.location && $0.length == selection.length ? true : nil
            }}
            let multiple = label == "multiline"
            try expectLeftBadge(app, field: field, first: NSRange(location: selection.location,length: 1),
                                last: NSRange(location:NSMaxRange(selection) - (multiple ? 2 : 1),length:1),
                                label:"Chrome " + label, allowFieldEdge:true, multiline:multiple)
        }
        try window.key(19, flags: fixtureFlags)
        _ = try until("Restore Chrome translation selection") { targetRange(field).flatMap {
            $0.location == span.location && $0.length == span.length ? true : nil
        }}
        try expectLeftBadge(app, field: field, first: NSRange(location: span.location,length: 1),
                            last: NSRange(location:NSMaxRange(span)-1,length:1), label:"Chrome textarea", allowFieldEdge:true)
    }
    try app.press("Translate", from: window)
    try app.press("Insert", from: window)
    let expected = (original as NSString).replacingCharacters(in: span, with: answer)
    _ = try until("Targeted edit did not reach the document") {
        guard let current = window.field, (try? window.check()) != nil else { return nil as Bool? }
        return attr(current, kAXValueAttribute) as? String == expected ? true : nil
    }
    try waitForPasteCompletion()
    try window.key(6, flags: .maskCommand)
    _ = try until("Undo did not restore the document") {
        window.field.flatMap { attr($0,kAXValueAttribute) as? String == original ? true : nil }
    }
    try expect(try app.count("pasteWrite") == 1 && app.count("directWrite") == 0, "Unexpected method count")
    record(id + (forceAccessibility ? " (forced accessibility)" : " (default accessibility)") + ": isolated editor replaced the second occurrence; Undo restored the full document")
    if chrome {
        try window.key(20, flags: fixtureFlags)
        try window.key(0, flags: .maskCommand)
        try app.press("Refine", from: window)
        try app.copy(expected: "Could you share the draft?", from: window)
        record("Chrome HTML text input: Refine and Copy")
        try checkAddressBar(app, window: window)
    }
}

private func waitForPasteCompletion() throws {
    _ = try until("Paste verification did not finish") {
        NSPasteboard.general.types?.contains(.init("com.stevennana.LightGrammar.paste-operation")) == true ? nil : true
    }
}

private func checkAddressBar(_ app: InstalledApp, window: FixtureWindow) throws {
    try window.key(37, flags: .maskCommand)
    _ = try until("Chrome address bar did not acquire focus") {
        window.field.flatMap { attr($0,kAXRoleAttribute) as? String == kAXTextFieldRole ? true : nil }
    }
    Thread.sleep(forTimeInterval: 0.8)
    let reads = try app.count("readBody")
    let requests = try app.count("request")
    Thread.sleep(forTimeInterval: 2.3)
    try expect(try app.panel == nil && app.count("readBody") == reads && app.count("request") == requests,
               "Chrome address bar produced a panel, read or request")
    record("Chrome address bar: no badge, body reads or requests while focused")
}

/// Opt-in network test. Only the prefilled, synthetic source in a disposable profile is submitted.
private func googleTranslateCase(bundle: URL, directory: URL, chrome: NSRunningApplication, root: AXUIElement) throws {
    let app = try InstalledApp(bundle: bundle, directory: directory,
                               arguments: ["-appPolicyModes", "{ \"com.google.Chrome\" = insert; }"], examples: false)
    defer { app.stop() }
    let field = try until("Google Translate did not focus its prefilled source", seconds: 25) { () -> AXUIElement? in
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == chrome.processIdentifier,
              let f = element(attr(root,kAXFocusedUIElementAttribute)), attr(f,kAXRoleAttribute) as? String == kAXTextAreaRole,
              (attr(f,kAXValueAttribute) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) == "asks anything?" else { return nil }
        var node = f
        for _ in 0..<64 {
            if attr(node,kAXRoleAttribute) as? String == "AXWebArea" {
                return (attr(node,kAXURLAttribute) as? URL)?.host == "translate.google.co.kr" ? f : nil
            }
            guard let parent = element(attr(node,kAXParentAttribute)) else { break }
            node = parent
        }
        return nil
    }
    let window = FixtureWindow(app: chrome, field: field)
    let original = attr(field,kAXValueAttribute) as? String
    try window.key(0, flags: .maskCommand)
    let badge = try until("Missing Google Translate source badge") {
        ["Correct", "Refine"].first { app.control($0) != nil }
    }
    try app.press(badge, from: window)
    _ = try until("Missing live suggestion", seconds: 30) { app.control("Insert") }
    try app.press("Insert", from: window)
    _ = try until("Source field was not updated") {
        (attr(field,kAXValueAttribute) as? String).flatMap { !$0.isEmpty && $0 != original ? true : nil }
    }
    try waitForPasteCompletion()
    try window.key(6, flags: .maskCommand)
    _ = try until("Undo did not restore Google Translate source") { attr(field,kAXValueAttribute) as? String == original ? true : nil }
    record("Google Translate source: " + badge + ", live suggestion, Insert and Undo")
}
