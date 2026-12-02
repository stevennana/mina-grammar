import AppKit
import ApplicationServices

func selectionCase(bundle: URL, directory: URL, option: String) throws {
    let chrome = option == "--selection-chrome"
    let attachment = option == "--selection-attachment"
    let stale = option == "--selection-stale"
    let detached = chrome || attachment || option == "--selection-copy"
    let gif = Data(base64Encoded:"R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==")!
    let source = "We has updates.\n\n```swift\nCODE_CANARY\n```\n\nPlease checks this.\n\n![ALT_CANARY](https://example.invalid/URL_CANARY)"
    let addedCode = option == "--selection-textedit" ? " `DRAFT_CANARY`" : ""
    let expected = source.replacingOccurrences(of: "We has updates.", with: "We have news." + addedCode).replacingOccurrences(of: "Please checks", with: "Please check")
    let window: FixtureWindow
    let browser = Process()
    defer {
        if browser.isRunning {
            _ = NSRunningApplication(processIdentifier: browser.processIdentifier)?.terminate()
            if (try? until("Quit disposable Chrome", seconds: 3, { browser.isRunning ? nil : true })) == nil { kill(browser.processIdentifier, SIGKILL) }
            browser.waitUntilExit()
        }
    }
    if chrome {
        let file = directory.appendingPathComponent("MinaSelection-" + UUID().uuidString + ".html")
        let page = """
        <title>\(file.lastPathComponent)</title>
        <main tabindex="0"><p>We has updates.</p><pre><code>CODE_CANARY</code></pre><p>Please checks this.</p>
        <img alt="ALT_CANARY" src="data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==#URL_CANARY"></main>
        <script>addEventListener("load", () => { const main = document.querySelector("main"); main.focus(); window.getSelection().selectAllChildren(main); });</script>
        """
        try page.write(to:file,atomically:true,encoding:.utf8)
        let id = "com.google.Chrome"
        guard let bundleURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier:id),
              let binary = Bundle(url:bundleURL)?.executableURL else { throw TestFailure("Install Chrome to run this case") }
        browser.executableURL = binary
        browser.arguments = ["--no-first-run","--no-default-browser-check","--disable-sync","--user-data-dir=" + directory.appendingPathComponent("profile").path,file.absoluteString]
        browser.standardInput = FileHandle.nullDevice
        browser.standardError = FileHandle.nullDevice
        browser.standardOutput = FileHandle.nullDevice
        try browser.run()
        let host = try until("Chrome did not launch", seconds: 15) { NSRunningApplication(processIdentifier: browser.processIdentifier).flatMap { $0.isFinishedLaunching ? $0 : nil } }
        _ = host.activate(options:.activateAllWindows)
        window = try FixtureWindow(appID:id,title:file.lastPathComponent)
    } else if option == "--selection-copy" {
        let host = try until("No copy-only fixture") { NSRunningApplication.runningApplications(withBundleIdentifier: "org.example.MinaGrammarFixture").first }
        _ = host.activate(options: .activateAllWindows)
        window = try FixtureWindow(appID:"org.example.MinaGrammarFixture", title:"Mina Grammar disposable editor")
        guard let field = window.field else { throw TestFailure("Fixture has no focused field") }
        try expect(attr(field, kAXSelectedTextRangeAttribute) == nil || attr(field,kAXValueAttribute) == nil, "Fixture exposes normal AX text capture")
    } else {
        let url = directory.appendingPathComponent("MinaSelection-" + UUID().uuidString + (attachment ? ".rtfd" : ".txt"))
        if attachment {
            let rich = NSMutableAttributedString(string:"We has updates.\n\n```swift\nCODE_CANARY\n```\n\nPlease checks this.\n\n",
                                                 attributes:[.font:NSFont.systemFont(ofSize:14)])
            let file = FileWrapper(regularFileWithContents:gif)
            file.preferredFilename = "IMAGE_CANARY.gif"
            rich.append(NSAttributedString(attachment:NSTextAttachment(fileWrapper:file)))
            let wrapper = try rich.fileWrapper(from:NSRange(location:0,length:rich.length), documentAttributes:[.documentType:NSAttributedString.DocumentType.rtfd])
            try wrapper.write(to:url,options:.atomic,originalContentsURL:nil)
        } else {
            try source.write(to: url, atomically: true, encoding: .utf8)
        }
        try runOpen(url, in: "TextEdit")
        window = try FixtureWindow(appID:"com.apple.TextEdit", title:url.lastPathComponent)
    }
    defer { window.close() }
    let env = ProcessInfo.processInfo.environment
    guard let base = env["LLM_BASE"], let model = env["MODEL"] else { throw TestFailure("Set up the selection test server") }
    let live = env["MG_SELECTION_LIVE"] == "1"
    try expect(live || base.hasPrefix("http://127.0.0.1:"), "Use a loopback payload verifier or explicitly enable the live test")
    let app = try InstalledApp(bundle:bundle, directory:directory, arguments:["-provider","openai","-openAIBaseURL",base,"-openAIModel",model,
        "-appPolicyModes","{}", "-selectionShortcut","Control–Option–G"], examples:false)
    defer { app.stop() }
    let board = NSPasteboard.general
    let before = board.changeCount
    let old: [NSPasteboardItem] = try (board.pasteboardItems ?? []).map { item in
        let copy = NSPasteboardItem()
        for type in item.types {
            guard let data = item.data(forType:type), copy.setData(data, forType:type) else { throw TestFailure("Cannot preserve clipboard") }
        }
        return copy
    }
    try expect(board.changeCount == before, "Concurrent clipboard change")
    let sentinel = UUID().uuidString
    defer {
        if stale, board.string(forType:.string) == sentinel {
            board.clearContents()
            if !old.isEmpty { board.writeObjects(old) }
        } else if attachment, board.string(forType:.string)?.contains("CODE_CANARY") == true {
            board.clearContents()
            if !old.isEmpty { board.writeObjects(old) }
        } else if chrome, board.data(forType:.html).flatMap({ String(data:$0,encoding:.utf8) })?.contains("CODE_CANARY") == true {
            board.clearContents()
            if !old.isEmpty { board.writeObjects(old) }
        } else if detached, let text = board.string(forType:.string), [source, expected].contains(text) {
            board.clearContents()
            if !old.isEmpty { board.writeObjects(old) }
        }
    }
    _ = try until("Packaged app did not finish launching") {
        (try? app.count("selectionShortcutReady")) == 1 ? true : nil
    }
    try window.key(0, flags:.maskCommand)
    if !detached || attachment {
        _ = try until("TextEdit did not select all fixture paragraphs") {
            window.field.flatMap { (attr($0,kAXSelectedTextAttribute) as? String)?.contains("CODE_CANARY") == true ? true : nil }
        }
    }
    // Registered hotkeys are dispatched by the WindowServer.
    try window.check()
    func shortcut() throws {
        try window.check()
        for down in [true,false] {
            let e = CGEvent(keyboardEventSource:nil,virtualKey:5,keyDown:down)!
            e.flags = [.maskControl,.maskAlternate]; e.post(tap:.cghidEventTap)
            Thread.sleep(forTimeInterval: 0.08)
        }
    }
    try shortcut()
    let root = AXUIElementCreateApplication(app.process.processIdentifier)
    _ = try until("Registered global shortcut did not receive the key press") { (try? app.count("selectionInvoked")) == 1 ? true : nil }
    let panel: AXUIElement
    do { panel = try until("Shortcut did not open selection preview", seconds: 10) {
        (attr(root,kAXWindowsAttribute) as? [AXUIElement])?.first { attr($0,kAXTitleAttribute) as? String == "Edit selection" }
    }
    } catch {
        let blocked = try app.count("selectionBlocked")
        throw TestFailure("Selection preview missing (blocked: \(blocked), host still focused: \(NSWorkspace.shared.frontmostApplication?.processIdentifier == window.pid), process running: \(app.process.isRunning), clipboard changed: \(board.changeCount != before))")
    }
    try expect(app.control("Paste selection") == nil, "Automatic capture returned manual mode (clipboard changed: \(board.changeCount != before), copied fixture: \(board.string(forType:.string) == source))")
    try expect(find(panel, { attr($0, kAXRoleAttribute) as? String == kAXCheckBoxRole }) == nil,
               "Selection preview still shows checkboxes")
    let draftArea = try until("Missing editable draft") {
        find(panel, { attr($0,kAXRoleAttribute) as? String == kAXTextAreaRole && attr($0,kAXDescriptionAttribute) as? String == "Draft" })
    }
    var editRange = CFRange(location: 7, length: 8)
    try expect(AXUIElementSetAttributeValue(draftArea,kAXSelectedTextRangeAttribute as CFString,AXValueCreate(.cfRange,&editRange)!) == .success &&
               attr(draftArea,kAXSelectedTextAttribute) as? String == "updates.", "Cannot select draft word")
    try expect(AXUIElementSetAttributeValue(draftArea,kAXSelectedTextAttribute as CFString,("news." + addedCode) as CFString) == .success, "Cannot edit draft")
    _ = try until("Draft edit did not appear") { (attr(draftArea,kAXValueAttribute) as? String)?.contains("We has news.") == true ? true : nil }
    func press(_ name: String) throws {
        let button = try until("Missing result action " + name, seconds: 25) { app.control(name) }
        try expect(AXUIElementPerformAction(button,kAXPressAction as CFString) == .success,"Cannot press " + name)
    }
    try expect(try app.count("request") == 0, "Preview sent a request before review")
    try press("Correct")
    if stale { try window.key(124) }
    _ = try until("Missing validated selection result", seconds: 30) { app.control("Copy") }
    for (label, sample) in [("Draft", "We has news."), ("Suggestion", "We have news.")] {
        let area = try until("Missing read-only " + label) {
            find(panel, { attr($0, kAXRoleAttribute) as? String == kAXTextAreaRole &&
                attr($0, kAXDescriptionAttribute) as? String == label })
        }
        var writable = DarwinBoolean(false)
        try expect(AXUIElementIsAttributeSettable(area, kAXValueAttribute as CFString, &writable) == .success && writable.boolValue == (label == "Draft"),
                   label + " has incorrect editability")
        try expect((attr(area, kAXValueAttribute) as? String)?.contains(sample) == true,
                   label + " shows incorrect content")
        var selection = CFRange(location: 0, length: sample.utf16.count)
        let value = AXValueCreate(.cfRange, &selection)!
        try expect(AXUIElementSetAttributeValue(area, kAXSelectedTextRangeAttribute as CFString, value) == .success &&
                   attr(area, kAXSelectedTextAttribute) as? String == sample, label + " does not allow text selection")

    }
    if stale {
        _ = try until("Stale Insert action remained available") { app.control("Insert") == nil ? true : nil }
        try expect(window.field.flatMap { attr($0,kAXValueAttribute) as? String } == source, "Caret departure changed document")
        try press("Close")
        try expect(board.changeCount == before, "Concurrent clipboard change before empty selection case")
        board.clearContents()
        board.setString(sentinel, forType:.string)
        try shortcut()
        _ = try until("Empty selection did not open explicit paste area") { app.control("Paste selection") }
        try expect(app.control("Correct") == nil && app.control("Copy") == nil, "Empty selection imported older content")
        try expect(board.string(forType:.string) == sentinel, "Empty selection changed clipboard")
        try expect(try app.count("request") == 1, "Unexpected request after empty selection")
        try press("Close")
        record("Moving the caret invalidated Insert; an empty selection did not reuse the clipboard")
        return
    }
    if detached {
        try expect(app.control("Insert") == nil, "Detached capture offered Insert")
        try press("Copy")
        if attachment {
            _ = try until("Native rich Copy lost an attachment or its surrounding prose") {
                guard let bytes = board.data(forType:.rtfd),
                      let restored = try? NSAttributedString(data:bytes, options:[.documentType:NSAttributedString.DocumentType.rtfd], documentAttributes:nil),
                      restored.string.contains("We have news."), restored.string.contains("Please check this."),
                      restored.string.contains("CODE_CANARY") else { return nil as Bool? }
                var preserved = false
                restored.enumerateAttribute(.attachment, in:NSRange(location:0,length:restored.length)) { value, _, _ in
                    if (value as? NSTextAttachment)?.fileWrapper?.regularFileContents == gif { preserved = true }
                }
                return preserved ? true : nil
            }
        } else if chrome {
            _ = try until("Incomplete rich result") {
                guard let html = board.string(forType:.html), html.contains("We have news."), html.contains("Please check this."),
                      ["CODE_CANARY","ALT_CANARY","URL_CANARY","R0lGODlh"].allSatisfy(html.contains) else { return nil as Bool? }
                return true
            }
        } else {
            _ = try until("Restored clipboard differs") { board.string(forType:.string) == expected ? true : nil }
        }
    } else {
        try press("Insert")
        _ = try until("TextEdit did not receive full restored selection") {
            window.field.flatMap { attr($0,kAXValueAttribute) as? String == expected ? true : nil }
        }
        try window.key(6, flags:.maskCommand)
        _ = try until("Undo did not restore original") { window.field.flatMap { attr($0,kAXValueAttribute) as? String == source ? true : nil } }
    }
    try expect(try app.count("request") == 1, "Expected one request for the entire selection")
    if attachment { record("TextEdit RTFD: native image bytes and code preserved after rich Copy"); return }
    if chrome {
        record("Chrome read-only page: code and embedded image restored in HTML Copy")
        try window.key(37, flags:.maskCommand)
        _ = try until("Address field did not acquire focus") {
            window.field.flatMap { attr($0,kAXRoleAttribute) as? String == kAXTextFieldRole ? true : nil }
        }
        try shortcut()
        Thread.sleep(forTimeInterval: 1.4)
        let panels = attr(root, kAXWindowsAttribute) as? [AXUIElement] ?? []
        try expect(!panels.contains { attr($0,kAXTitleAttribute) as? String == "Edit selection" }, "Address bar opened a selection preview")
        try expect(try app.count("request") == 1, "Address bar triggered AI")
        record("Chrome address bar blocked the selection shortcut")
        return
    }
    record(detached ? "Global shortcut captured copy-only host and restored protected spans to clipboard" :
               "Global shortcut edited multiple paragraphs in TextEdit with protected spans and one Undo")
}
