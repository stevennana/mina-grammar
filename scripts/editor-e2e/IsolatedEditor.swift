import AppKit
import ApplicationServices

/// Every launched process uses a disposable profile. Check ownership before sending input.
func isolatedEditor(bundle: URL, directory: URL, html: String, chrome: Bool, forceAccessibility: Bool) throws {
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
        try html.replacingOccurrences(of: "__KIND__", with: "plain").write(to: file, atomically: true, encoding: .utf8)
        args += ["--no-first-run", "--no-default-browser-check", "--disable-sync", file.absoluteString]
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
    try app.press("Translate", from: window)
    try app.press("Insert", from: window)
    let expected = (original as NSString).replacingCharacters(in: span, with: answer)
    _ = try until("Targeted edit did not reach the document") {
        guard let current = window.field, (try? window.check()) != nil else { return nil as Bool? }
        return attr(current, kAXValueAttribute) as? String == expected ? true : nil
    }
    try window.key(6, flags: .maskCommand)
    _ = try until("Undo did not restore the document") {
        window.field.flatMap { attr($0,kAXValueAttribute) as? String == original ? true : nil }
    }
    try expect(try app.count("pasteWrite") == 1 && app.count("directWrite") == 0, "Unexpected method count")
    record(id + (forceAccessibility ? " (forced accessibility)" : " (default accessibility)") + ": isolated editor replaced the second occurrence; Undo restored the full document")
}
