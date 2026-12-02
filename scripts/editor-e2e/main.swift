import AppKit
import ApplicationServices

let phrase = "\u{AE08}\u{C694}\u{C77C}\u{AE4C}\u{C9C0} \u{CD08}\u{C548} \u{ACF5}\u{C720}\u{D574} \u{C8FC}\u{C2E4} \u{C218} \u{C788}\u{C744}\u{AE4C}\u{C694}?"
let answer = "Could you share the draft by Friday?"
let original = ["Before 🙂.", phrase, "Between.", phrase, "After."].joined(separator: "\n")
let fixtureFlags: CGEventFlags = [.maskControl, .maskAlternate]
var results: [[String: String]] = []

func record(_ test: String) {
    results.append(["case": test, "status": "passed"])
}

func safari(_ kind: String, html: String, directory: URL) throws -> FixtureWindow {
    let title = "MinaGrammar-" + kind + "-" + UUID().uuidString + ".html"
    let url = directory.appendingPathComponent(title)
    try html.replacingOccurrences(of: "__KIND__", with: kind).write(to: url, atomically: true, encoding: .utf8)
    try runOpen(url, in: "Safari")
    let window = try FixtureWindow(appID: "com.apple.Safari", title: title)
    let field = try until("Fixture input did not load") { () -> AXUIElement? in
        guard let focused = element(attr(window.root, kAXFocusedWindowAttribute)) else { return nil }
        return find(focused, { attr($0, "AXDOMIdentifier") as? String == "field" })
    }
    try window.check()
    _ = AXUIElementSetAttributeValue(field, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    return window
}

func targetRange(_ field: AXUIElement) -> CFRange? {
    guard let raw = attr(field, kAXSelectedTextRangeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
    var result = CFRange()
    return AXValueGetValue(raw as! AXValue, .cfRange, &result) ? result : nil
}

func browserCase(_ kind: String, app: InstalledApp, html: String, directory: URL, retry: Bool) throws {
    let window = try safari(kind, html: html, directory: directory)
    defer { window.close() }
    let field = try until("Missing fixture content") { window.field.flatMap { attr($0, kAXValueAttribute) as? String == original ? $0 : nil } }
    let second = (original as NSString).range(of: phrase, options: .backwards)
    try window.key(kind == "rich" ? 19 : 18, flags: fixtureFlags) // Ctrl-Option-2 selects the second occurrence.
    let selection = try until("Wrong occurrence") { targetRange(field).flatMap {
        $0.location == second.location + (kind == "rich" ? 0 : 4) && $0.length == (kind == "rich" ? second.length : 0) ? $0 : nil
    }}
    let before = try app.count("request")
    _ = try until("No character-positioned badge") { app.control("Translate") }
    // Compare the actual panel against the second occurrence, not just the availability of coordinates.
    var span = CFRange(location: second.location, length: 1)
    var raw: CFTypeRef?
    let axRange = AXValueCreate(.cfRange, &span)!
    var bounds = CGRect.zero
    guard AXUIElementCopyParameterizedAttributeValue(field, kAXBoundsForRangeParameterizedAttribute as CFString, axRange, &raw) == .success,
          let raw, CFGetTypeID(raw) == AXValueGetTypeID(), AXValueGetValue(raw as! AXValue, .cgRect, &bounds), let panel = app.panel,
          bounds.height > 0, abs(bounds.minX - panel.minX) <= 6, abs(bounds.maxY - panel.minY) <= 8 else {
        throw TestFailure("Badge not adjacent to target characters")
    }
    try expect(try app.count("request") == before, "Badge requested AI")
    record("Safari \(kind): second occurrence, \(selection.length == 0 ? "caret" : "selection"), character anchor")
    try app.press("Translate", from: window)
    if retry {
        _ = try until("Expected failure card") { app.control("Retry") }
        try expect(attr(field, kAXValueAttribute) as? String == original, "Error changed content")
        try app.press("Retry", from: window)
    }
    _ = try until("Suggestion did not arrive") { app.control("Copy") }
    try expect(app.availableActionsMarker == "C", "Missing copy-only C indicator")
    try expect(app.control("Insert") == nil, "Copy-only surface offered direct write")
    try app.copy(expected: answer, from: window)
    try expect(attr(field, kAXValueAttribute) as? String == original, "Copy edited the document")
    try expect(try app.count("request") == before + (retry ? 2 : 1), "Incorrect number of requests")
    record("Safari \(kind): copy-only result, clipboard, preserved content" + (retry ? ", one retry" : ""))
    try window.key(20, flags: fixtureFlags)
    try window.key(18, flags: fixtureFlags)
    try app.press("Translate", from: window)
    _ = try until("Copy unavailable for scroll test") { app.control("Copy") }
    let requestCount = try app.count("request")
    let initialPanel = try until("Card not visible") { app.panel }
    try window.key(21, flags: fixtureFlags) // Ctrl-Option-4 scrolls the page 36 points.
    _ = try until("Visible card did not follow target") {
        guard let panel = app.panel, abs(panel.minY - initialPanel.minY) > 10 else { return Optional<Bool>.none }
        return app.control("Copy") != nil ? true : nil
    }
    try window.key(23, flags: fixtureFlags) // Ctrl-Option-5 scrolls the target out of view.
    _ = try until("Offscreen target retained panel") { app.panel == nil ? true : nil }
    try expect(try app.count("request") == requestCount, "Scrolling requested a second suggestion")
    record("Safari \(kind): card reposition, offscreen dismissal, no re-request")
    // Reopen through a new selection, then move to another field before the delayed answer completes.
    try window.key(20, flags: fixtureFlags)
    _ = try until("Field departure did not settle") { window.field.map { !CFEqual($0, field) } == true ? true : nil }
    try window.key(18, flags: fixtureFlags)
    try app.press("Translate", from: window)
    _ = try until("Delayed request not started") { (try? app.count("request")) == requestCount + 1 ? true : nil }
    try window.key(20, flags: fixtureFlags)
    _ = try until("Stale card visible after departure") { app.panel == nil ? true : nil }
    Thread.sleep(forTimeInterval: 1.15)
    try expect(app.panel == nil && attr(field, kAXValueAttribute) as? String == original, "Late response survived departure")
    record("Safari \(kind): delayed response after focus change")
    try window.key(18, flags: fixtureFlags)
    try app.press("Translate", from: window)
    _ = try until("Missing copy action for Tab test") { app.control("Copy") }
    try window.key(48) // Browser should move focus, without accepting the card.
    _ = try until("Tab was intercepted") { window.field.map { !CFEqual($0, field) } == true && app.panel == nil ? true : nil }
    try expect(attr(field, kAXValueAttribute) as? String == original, "Tab replaced fixture content")
    try expect(try app.count("apply") == 0, "Copy-only surface attempted a write")
    record("Safari \(kind): native Tab preserved")
    if kind == "plain" {
        try window.key(18, flags: fixtureFlags)
        let countAtOpen = try app.count("request") + 1
        try app.press("Translate", from: window)
        _ = try until("First document did not start a request") { (try? app.count("request")) == countAtOpen ? true : nil }
        let next = try safari("plain", html: html, directory: directory)
        defer { next.close() }
        _ = try until("Second document did not acquire a new badge") { app.control("Translate") }
        Thread.sleep(forTimeInterval: 1.15)
        let after = try app.count("request")
        try expect(app.control("Copy") == nil && app.control("Translate") != nil && after == countAtOpen,
                   "Previous document's response leaked into the next fixture")
        record("Safari: same text in another page invalidates pending result")
        try next.key(37, flags: .maskCommand) // Cmd-L focuses the Safari address field.
        _ = try until("Location bar still shows page overlay") { app.panel == nil ? true : nil }
        let readCount = try app.count("readBody")
        Thread.sleep(forTimeInterval: 2.3)
        try next.check()
        try expect(try app.count("readBody") == readCount && app.count("request") == countAtOpen && app.panel == nil,
                   "Address bar handled as page text")
        try next.key(53)
        record("Safari address bar: page session ended; no body read or request")
    }
}

func denyCase(bundle: URL, html: String, directory: URL, excluded: Bool) throws {
    let w = try safari(excluded ? "plain" : "secure", html: html, directory: directory)
    defer { if !excluded { try? w.key(20, flags: fixtureFlags) }; w.close() }
    _ = try until("Fixture field not focused") {
        guard let field = w.field else { return Optional<Bool>.none }
        return excluded ? (attr(field,kAXRoleAttribute) as? String == kAXTextAreaRole ? true : nil)
                        : (attr(field,kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole ? true : nil)
    }
    let app = try InstalledApp(bundle: bundle, directory: directory, arguments: ["-appPolicyModes", excluded ? "{ \"com.apple.Safari\" = exclude; }" : "{}"])
    defer { app.stop() }
    _ = try until("Negative branch was not exercised") {
        let times = (try? app.count(excluded ? "excludedSkipped" : "secureSkipped")) ?? 0
        return times > 0 ? true : nil
    }
    Thread.sleep(forTimeInterval: 2.6)
    try w.check()
    try expect(try app.count("readBody") == 0 && app.count("request") == 0 && app.panel == nil,
               "Excluded or secure input was observed")
    record(excluded ? "Safari excluded: no reads, requests or panel" : "Safari password: no reads, requests or panel")
}

func textEditCase(_ app: InstalledApp, directory: URL, actions: String = "both") throws {
    let title = "MinaGrammar-" + UUID().uuidString + ".txt"
    let file = directory.appendingPathComponent(title)
    try original.write(to: file, atomically: true, encoding: .utf8)
    try runOpen(file, in: "TextEdit")
    let window = try FixtureWindow(appID: "com.apple.TextEdit", title: title)
    defer { window.close() }
    let field = try until("Missing TextEdit document") { window.field.flatMap { attr($0,kAXValueAttribute) as? String == original ? $0 : nil } }
    let span = (original as NSString).range(of: phrase, options: .backwards)
    var caret = CFRange(location: span.location + 4, length: 0)
    try expect(AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, AXValueCreate(.cfRange,&caret)!) == .success, "Cannot set caret")
    try app.press("Translate", from: window)
    if actions == "copy" {
        _ = try until("Missing copy action") { app.control("Copy") }
        try expect(app.availableActionsMarker == "C" && app.control("Insert") == nil, "Copy policy offered a write")
        try app.copy(expected: answer, from: window)
        try expect(attr(field,kAXValueAttribute) as? String == original, "Copy policy changed the document")
        record("TextEdit: Copy-only preference kept the original and offered C")
        return
    }
    let applyButton = try until("No apply action") { app.control("Insert") }
    try expect(app.availableActionsMarker == nil, "Wrong capability marker in TextEdit")
    try expect(app.control("Copy") != nil, "Wrong Copy availability in TextEdit")
    try expect((attr(applyButton, kAXHelpAttribute) as? String)?.contains("Tab") == true,
               "TextEdit Tab unavailable; check whether a password input has keyboard focus")
    try window.key(48)
    let expected = (original as NSString).replacingCharacters(in: span, with: answer)
    _ = try until("Tab did not replace just the second occurrence") { attr(field,kAXValueAttribute) as? String == expected ? true : nil }
    _ = try until("Applied card remained open") { app.panel == nil ? true : nil }
    try window.key(6, flags: .maskCommand)
    _ = try until("Undo did not restore original") { attr(field,kAXValueAttribute) as? String == original ? true : nil }
    try expect(try app.count("apply") == 1, "Expected one TextEdit write")
    record("TextEdit (" + actions + "): Tab applied second occurrence; single undo restored all lines")
}

func multilineBadge(_ app: InstalledApp, directory: URL) throws {
    let title = "MinaPlacement-" + UUID().uuidString + ".txt"
    let middleSentence = "\u{B2E4}\u{C74C}."
    let wrapped = Array(repeating: "Another short phrase", count: 10).joined(separator: " ") + "."
    let body = "Thisss is the first line.\nThe last selected line ends here 🙂\nOK. " + middleSentence + "\n" + wrapped
    let file = directory.appendingPathComponent(title)
    try body.write(to: file, atomically: true, encoding: .utf8)
    try runOpen(file, in: "TextEdit")
    let window = try FixtureWindow(appID: "com.apple.TextEdit", title: title)
    defer { window.close() }
    let field = try until("Missing multiline fixture") { window.field.flatMap { attr($0,kAXValueAttribute) as? String == body ? $0 : nil } }
    let ns = body as NSString
    let last = ns.range(of: "🙂")
    let short = ns.range(of: "Thisss")
    let middle = ns.range(of: "selected line")
    for (label, range, lastGlyph) in [("short selection", short, NSRange(location: NSMaxRange(short)-1, length: 1)),
                                      ("mid-paragraph selection", middle, NSRange(location: NSMaxRange(middle)-1, length: 1)),
                                      ("multiline selection with trailing newline", NSRange(location: 0, length: NSMaxRange(last)+1), last)] {
        var span = CFRange(location: range.location, length: range.length)
        try expect(AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, AXValueCreate(.cfRange,&span)!) == .success, "Cannot select fixture range")
        try expectLeftBadge(app, field: field, first: NSRange(location: range.location, length: 1), last: lastGlyph, label: "TextEdit " + label)
    }
    let sentence = ns.range(of: middleSentence)
    let wrap = ns.range(of: wrapped)
    for (label, selection, measured) in [("caret in second sentence", NSRange(location:sentence.location+1,length:0), sentence),
                                          ("soft-wrapped selection",wrap,wrap)] {
        var span = CFRange(location:selection.location,length:selection.length)
        try expect(AXUIElementSetAttributeValue(field,kAXSelectedTextRangeAttribute as CFString,AXValueCreate(.cfRange,&span)!) == .success,
                   "Cannot set TextEdit fixture selection")
        try expectLeftBadge(app, field: field, first: NSRange(location:measured.location,length:1),
                            last:NSRange(location:NSMaxRange(measured)-1,length:1), label:"TextEdit " + label,
                            multiline:label == "soft-wrapped selection")
    }
}

func run() throws {
    let option = CommandLine.arguments.count == 4 ? CommandLine.arguments[3] : ""
    let live = option == "--live"
    guard CommandLine.arguments.count == 3 || (CommandLine.arguments.count == 4 && ["--web-chrome","--web-safari","--selection-attachment", "--selection-stale", "--selection-chrome","--selection-copy", "--selection-textedit", "--slack-placement", "--slack", "--tab-insert", "--live", "--late-copy", "--late-focus", "--notes", "--messages", "--unregistered", "--ignore-write", "--paste", "--chrome-translate", "--chrome", "--vscode", "--chrome-default", "--vscode-default"].contains(option)) else {
        throw TestFailure("Expected a bundle, a fixture template and at most one documented editor test option")
    }
    guard AXIsProcessTrusted() else { throw TestFailure("Driver requires Accessibility permission") }
    guard NSRunningApplication.runningApplications(withBundleIdentifier: "com.stevennana.LightGrammar").isEmpty else {
        throw TestFailure("Quit Mina Grammar before running the isolated example session.")
    }
    let bundle = URL(fileURLWithPath: CommandLine.arguments[1])
    let html = try String(contentsOfFile: CommandLine.arguments[2], encoding: .utf8)
    // Electron creates a Unix domain socket under its profile; keep the directory name short.
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mg-" + UUID().uuidString.prefix(12))
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    if ["--late-copy", "--late-focus", "--notes", "--messages", "--unregistered", "--ignore-write", "--paste"].contains(option) {
        try preparedEditor(bundle: bundle, directory: dir, option: option)
        return
    }
    if option.hasPrefix("--web-") {
        try webMatrix(bundle: bundle, directory: dir, chrome: option == "--web-chrome")
        return
    }
    if option.hasPrefix("--selection-") {
        try selectionCase(bundle: bundle, directory: dir, option: option)
        return
    }
    if option.hasPrefix("--chrome") || option.hasPrefix("--vscode") {
        try isolatedEditor(bundle: bundle, directory: dir, html: html, chrome: option.hasPrefix("--chrome"),
                           forceAccessibility: !option.hasSuffix("-default") && option != "--chrome-translate",
                           googleTranslate: option == "--chrome-translate")
        return
    }
    if option == "--slack-placement" {
        try slackPlacement(bundle: bundle, directory: dir)
        return
    }
    if option == "--slack" {
        try slackComposer(bundle: bundle, directory: dir)
        return
    }
    if option == "--tab-insert" {
        try switchedTab(bundle: bundle, directory: dir, html: html)
        return
    }
    if live {
        let configured = UserDefaults(suiteName: "com.stevennana.LightGrammar")?.string(forKey: "provider") ?? "automatic"
        let mode = configured
        try expect(["automatic", "environment", "keychain", "openai"].contains(mode), "Select a live provider in Settings before --live")
        let app = try InstalledApp(bundle: bundle, directory: dir, arguments: ["-provider", mode], examples: false)
        defer { app.stop() }
        let w = try safari("plain", html: html, directory: dir)
        defer { w.close() }
        try app.press("Translate", from: w)
        _ = try until("No live recommendation", seconds: 25) { app.control("Copy") }
        let result = try until("Live result did not preserve draft and Friday") {
            let root = AXUIElementCreateApplication(app.process.processIdentifier)
            for panel in attr(root, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
                if let text = find(panel, {
                    guard attr($0, kAXRoleAttribute) as? String == kAXStaticTextRole,
                          let value = attr($0, kAXValueAttribute) as? String else { return false }
                    return value.localizedCaseInsensitiveContains("draft") && value.localizedCaseInsensitiveContains("Friday")
                }) { return attr(text, kAXValueAttribute) as? String }
            }
            return nil
        }
        try app.copy(expected: result, from: w)
        try expect(try app.count("request") == 1, "Expected one live request")
        record("Safari textarea: configured provider response and copy")
        let searchHTML = """
        <title>Mina Grammar</title><input id="field" type="search" value="what is your name?">
        <script>document.title = decodeURIComponent(location.pathname.split('/').pop());</script>
        """
        let search = try safari("search", html: searchHTML, directory: dir)
        defer { search.close() }
        try search.key(0, flags: .maskCommand)
        try app.press("Refine", from: search)
        _ = try until("Missing live Refine result", seconds: 25) { app.control("Copy") }
        try app.copy(expected: "What is your name?", from: search)
        try expect(search.field.flatMap { attr($0, kAXValueAttribute) as? String } == "what is your name?", "Refine changed the source")
        record("Safari search: Refine returned the edited question via Copy")
        return
    }
    let app = try InstalledApp(bundle: bundle, directory: dir, arguments: ["-exampleDelayMS","1000","-exampleFailFirst","YES","-appPolicyModes","{}"])
    do {
        defer { app.stop() }
        try browserCase("plain", app: app, html: html, directory: dir, retry: true)
        try browserCase("rich", app: app, html: html, directory: dir, retry: false)
        try multilineBadge(app, directory: dir)
        try textEditCase(app, directory: dir)
    }
    for mode in ["copy", "insert"] {
        let configured = try InstalledApp(bundle: bundle, directory: dir, arguments: [
            "-appPolicyModes", "{ \"com.apple.TextEdit\" = " + mode + "; }"
        ])
        defer { configured.stop() }
        try textEditCase(configured, directory: dir, actions: mode)
    }
    let override = try InstalledApp(bundle: bundle, directory: dir,
                                    arguments: ["-appPolicyModes", "{ \"com.apple.Safari\" = insert; }"])
    do {
        defer { override.stop() }
        for kind in ["plain", "rich"] {
            let window = try safari(kind, html: html, directory: dir)
            defer { window.close() }
            let field = try until("Missing Safari input") { window.field.flatMap { attr($0, kAXValueAttribute) as? String == original ? $0 : nil } }
            try window.key(19, flags: fixtureFlags)
            try override.press("Translate", from: window)
            try override.press("Insert", from: window)
            let span = (original as NSString).range(of: phrase, options: .backwards)
            let expected = (original as NSString).replacingCharacters(in: span, with: answer)
            _ = try until("Safari paste failed in " + kind) { attr(field,kAXValueAttribute) as? String == expected ? true : nil }
            // The editor updates its value before Mina Grammar finishes verifying the paste.
            // Undo after the app releases its temporary clipboard transaction.
            let marker = NSPasteboard.PasteboardType("com.stevennana.LightGrammar.paste-operation")
            _ = try until("Paste verification did not finish in " + kind) {
                NSPasteboard.general.types?.contains(marker) == true ? nil : true
            }
            try window.key(6, flags: .maskCommand)
            _ = try until("Safari undo failed") { attr(field,kAXValueAttribute) as? String == original ? true : nil }
            record("Safari " + kind + ": explicit Insert replaced the second occurrence and Undo restored all lines")
        }
        try expect(try override.count("pasteWrite") == 2 && override.count("directWrite") == 0, "Wrong Safari insertion path")
    }
    try denyCase(bundle: bundle, html: html, directory: dir, excluded: false)
    try denyCase(bundle: bundle, html: html, directory: dir, excluded: true)
}
var failure: String?
do { try run() } catch { failure = String(describing: error) }
var report: [String: Any] = ["passed": failure == nil, "cases": results, "os": ProcessInfo.processInfo.operatingSystemVersionString]
if CommandLine.arguments.count >= 2, let bundle = Bundle(url: URL(fileURLWithPath: CommandLine.arguments[1])) {
    report["version"] = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString")
}
for id in ["com.google.Chrome", "com.apple.Safari", "com.apple.TextEdit", "com.apple.Notes", "com.apple.MobileSMS", "com.tinyspeck.slackmacgap"] {
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
        report[id] = Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleShortVersionString")
    }
}
if let failure { report["failure"] = failure }
print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
exit(failure == nil ? 0 : 1)
