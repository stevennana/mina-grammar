import AppKit
import ApplicationServices

private func navigate(_ executable: URL, _ arguments: [String]) throws {
    let p = Process()
    p.executableURL = executable; p.arguments = arguments
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    try p.run(); p.waitUntilExit()
    try expect(p.terminationStatus == 0, "Could not open test URL")
}

private func matrixCase(_ window: FixtureWindow, bundle: URL, directory: URL, id: String, kind: String, token: String) throws {
    func launch() throws -> InstalledApp {
        try InstalledApp(bundle:bundle, directory:directory, arguments:[
            "-selectionShortcut", "Control–Option–G", "-exampleDelayMS", kind == "frame-switch" ? "1200" : "0",
            "-appPolicyModes", "{ \"" + id + "\" = insert; }"
        ])
    }
    var app = try launch()
    defer { app.stop() }
    func state(_ expected: String) -> Bool {
        guard let win = element(attr(window.root,kAXFocusedWindowAttribute)),
              let title = attr(win,kAXTitleAttribute) as? String else { return false }
        return title.components(separatedBy: token + " ").last?.components(separatedBy: .whitespaces).first == expected
    }
    _ = try until("Fixture did not finish loading", seconds: 12) { state("READY") ? true : nil }
    try window.check()
    // Use the fixture button as a viewport landmark, then focus the editor itself.
    func selectSample() throws {
        try window.check()
        let button = try until("Fixture selection button unavailable",seconds:5) {
            guard let win = element(attr(window.root,kAXFocusedWindowAttribute)) else { return nil as AXUIElement? }
            return find(win, { el in
                attr(el,kAXRoleAttribute) as? String == kAXButtonRole &&
                    [kAXTitleAttribute,kAXDescriptionAttribute].contains { attr(el,$0) as? String == "Select sample" }
            })
        }
        guard let win = element(attr(window.root,kAXFocusedWindowAttribute)),
              let origin = attr(win,kAXPositionAttribute), let landmark = attr(button,kAXPositionAttribute) else {
            throw TestFailure("Missing test viewport bounds")
        }
        var left = CGPoint.zero, top = CGPoint.zero
        guard AXValueGetValue(origin as! AXValue,.cgPoint,&left),
              AXValueGetValue(landmark as! AXValue,.cgPoint,&top) else { throw TestFailure("Invalid test viewport bounds") }
        let system = AXUIElementCreateSystemWide()
        let point = try until("Fixture editor is covered") { () -> CGPoint? in
            for x in [200.0, 280.0, 140.0] {
                let p = CGPoint(x:left.x+x,y:top.y+58)
                var hit: AXUIElement?
                var pid: pid_t = 0
                if AXUIElementCopyElementAtPosition(system,Float(p.x),Float(p.y),&hit) == .success,
                   let hit, AXUIElementGetPid(hit,&pid) == .success, pid == window.pid { return p }
            }
            return nil
        }
        for type in [CGEventType.leftMouseDown,.leftMouseUp] {
            try window.check()
            CGEvent(mouseEventSource:nil,mouseType:type,mouseCursorPosition:point,mouseButton:.left)?.post(tap:.cghidEventTap)
        }
        if (try? until("Click selection",seconds:0.35, { state("SELECTED") || state("CANVAS_ONLY") ? true : nil })) == nil {
            try window.key(19, flags:fixtureFlags)
        }
    }
    try selectSample()
    if (try? until("Waiting for selection", seconds:1, { state("SELECTED") || state("CANVAS_ONLY") ? true : nil })) == nil {
        try selectSample()
        _ = try until("Fixture selection not confirmed") { state("SELECTED") || state("CANVAS_ONLY") ? true : nil }
    }
    func selectShadowText() throws {
        try window.key(123, flags:.maskCommand)
        for _ in "Before. " { try window.key(124) }
        for _ in "I just wanted to ask if you could share the draft." { try window.key(124,flags:.maskShift) }
    }
    let nativeShadow = kind.hasPrefix("shadow-") && window.pid == NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.Safari").first?.processIdentifier
    if nativeShadow { try selectShadowText() }
    let f = try until("No focused AX element", seconds:4) { window.field }
    let role = attr(f,kAXRoleAttribute) as? String ?? "-"
    let sub = attr(f,kAXSubroleAttribute) as? String ?? "-"
    let flags = ["AXEditable","AXEnabled","AXValue","AXSelectedText"].map { key -> String in
        if ["AXEditable","AXEnabled"].contains(key) { return key + "=" + ((attr(f,key) as? Bool).map(String.init) ?? "?") }
        var value = DarwinBoolean(false)
        return key + "Set=" + String(AXUIElementIsAttributeSettable(f,key as CFString,&value) == .success && value.boolValue)
    }
    let extra = ["AXEditableAncestor","AXHighestEditableAncestor","AXReadOnly","AXARIARole"].map { key -> String in
        if let v = element(attr(f,key)) { return key + "=" + (attr(v,kAXRoleAttribute) as? String ?? "?") }
        return key + "=" + ((attr(f,key) as? String) ?? (attr(f,key) as? Bool).map(String.init) ?? "-")
    }
    let meta = role + "/" + sub + " " + (flags + extra).joined(separator:" ")
    if ProcessInfo.processInfo.environment["MG_MATRIX_METADATA"] == "1" { FileHandle.standardError.write(Data((kind + " " + meta + "\n").utf8)) }
    if kind.hasSuffix("-paragraph"), let body = attr(f,kAXValueAttribute) as? String {
        let phrase = "I just wanted to ask if you could share the draft."
        let slice = (body as NSString).range(of:phrase)
        let sel = targetRange(f) ?? CFRange(location:-1,length:0)
        let count = attr(f,kAXNumberOfCharactersAttribute) as? Int ?? -1
        FileHandle.standardError.write(Data(("Rich selection: value offsets \(slice), raw offsets \(sel), body length \(body.utf16.count), reported length \(count), selected attribute matches \((attr(f,kAXSelectedTextAttribute) as? String) == phrase)\n").utf8))
    }
    if kind == "designMode" {
        let textMatches = (attr(f,kAXValueAttribute) as? String)?.contains("I just wanted") == true
        let range = targetRange(f)
        let markerRange = attr(f, "AXSelectedTextMarkerRange")
        var markerText: CFTypeRef?
        if let markerRange {
            _ = AXUIElementCopyParameterizedAttributeValue(f,"AXStringForTextMarkerRange" as CFString,markerRange,&markerText)
        }
        record(kind + ": focused " + meta + ", value contains fixture " + String(textMatches) +
               ", selected range " + String(describing:range) + ", selected markers match " + String((markerText as? String) == "I just wanted to ask if you could share the draft."))
    }
    if kind == "aria-static" {
        Thread.sleep(forTimeInterval:1.1)
        try expect(try app.count("request") == 0 && app.count("apply") == 0, "Unexpected automatic action")
        if app.panel == nil { record(kind + ": no inline panel") }
        else { results.append(["case":kind + ": false-positive badge on an ARIA textbox without an editing implementation","status":"limited"]) }
        return
    }
    if ["article","aria-readonly","island","readonly","password","canvas"].contains(kind) {
        let focusedReads = try app.count("readBody")
        Thread.sleep(forTimeInterval:2.2)
        try expect(try app.panel == nil && app.count("request") == 0 && app.count("readBody") == focusedReads, "Unexpected inline panel, read or request; " + meta)
        record(kind + ": no inline panel, body read or AI request" + (state("CANVAS_ONLY") ? " (EditContext unavailable)" : ""))
        if ["article","readonly","canvas"].contains(kind) { try matrixDetached(window, app:app, kind:kind) }
        return
    }
    let caret = kind.hasSuffix("-caret")
    if caret {
        try window.key(19, flags:fixtureFlags)
        Thread.sleep(forTimeInterval:0.3)
    }
    if caret, let current = window.field {
        let raw = targetRange(current)
        let index = (attr(current,kAXValueAttribute) as? NSString)?.range(of:phrase).location
        func param(_ key: String, _ input: CFTypeRef) -> CFTypeRef? {
            var out: CFTypeRef?
            return AXUIElementCopyParameterizedAttributeValue(current,key as CFString,input,&out) == .success ? out : nil
        }
        if let whole = param("AXTextMarkerRangeForUIElement",current), CFGetTypeID(whole) == AXTextMarkerRangeGetTypeID(),
           let selected = attr(current,"AXSelectedTextMarkerRange"), CFGetTypeID(selected) == AXTextMarkerRangeGetTypeID() {
            let origin = AXTextMarkerRangeCopyStartMarker(whole as! AXTextMarkerRange)
            let cursor = AXTextMarkerRangeCopyStartMarker(selected as! AXTextMarkerRange)
            let prefix = AXTextMarkerRangeCreate(kCFAllocatorDefault,origin,cursor)
            let markerText = param("AXStringForTextMarkerRange", whole) as? String
            let prefixText = param("AXStringForTextMarkerRange",prefix) as? String
            let owner = element(param("AXUIElementForTextMarker", cursor))
            let ownValue = owner.flatMap { attr($0,kAXValueAttribute) as? String }
            FileHandle.standardError.write(Data(("Marker full matches AXValue " + String(markerText == (attr(current,kAXValueAttribute) as? String)) +
              "; prefix length " + String(prefixText?.utf16.count ?? -1) + "; owner is phrase " + String(ownValue == phrase) + "\n").utf8))
        }
        FileHandle.standardError.write(Data(("Caret: AX " + String(describing:raw) + " expected index " + String(describing:index) + "\n").utf8))
    }
    let mode = caret ? "Translate" : "Refine"
    let selected = attr(f,kAXSelectedTextAttribute) as? String
    let englishSample = "I just wanted to ask if you could share the draft."
    if (try? until("Inline badge", seconds:3, { app.control(mode) })) == nil {
        if ["plaintext","designMode","shadow-open","shadow-closed"].contains(kind), window.pid == NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.Safari").first?.processIdentifier {
            results.append(["case":kind + ": no inline capture; focused " + role + ", exact AX selection " + String(selected == englishSample), "status":"limited"])
            try matrixDetached(window, app:app, kind:kind)
            return
        }
        throw TestFailure("No " + mode + " badge; exact selection=" + String(selected == englishSample) + "; " + meta)
    }
    let originalCaret = caret ? window.field.flatMap(targetRange) : nil
    try app.press(mode, from:window)
    if kind == "frame-switch" {
        _ = try until("Request not dispatched in frame A") { (try? app.count("request")) == 1 ? true : nil }
        try window.key(20,flags:fixtureFlags)
        _ = try until("Frame B did not receive focus") { state("SECOND_SELECTED") ? true : nil }
        Thread.sleep(forTimeInterval: 1.4)
        try expect(try state("SECOND_SELECTED") && app.control("Insert") == nil && app.control("Copy") == nil &&
                   app.count("request") == 1 && app.count("apply") == 0, "Stale action survived frame switch")
        record("frame-switch: delayed result invalidated across same-URL sibling frames containing identical text")
        return
    }
    _ = try until("No matching suggestion; " + meta) { app.control("Copy") }
    try app.copy(expected:caret ? "Could you share the draft by Friday?" : "Could you share the draft?", from:window)
    record(kind + ": captured and copied the expected suggestion")
    // The first run intentionally dismissed an identical selection after Copy. Start a
    // fresh app session on the same browser selection to exercise Insert independently.
    try expect(try app.count("request") == 1, "Incorrect Copy request count")
    app.stop()
    app = try launch()
    try window.check()
    if caret {
        guard let originalCaret, originalCaret.length == 0 else { throw TestFailure("Missing original caret") }
        func caretRestored() -> Bool {
            window.field.flatMap(targetRange).map { $0.location == originalCaret.location && $0.length == 0 } == true
        }
        if !caretRestored() {
            try window.key(19, flags:fixtureFlags)
            _ = try until("Fixture caret did not return to its original offset") { caretRestored() ? true : nil }
        }
    } else if window.field.flatMap({ attr($0,kAXSelectedTextAttribute) as? String }) != englishSample {
        try selectSample()
        if nativeShadow { try selectShadowText() }
    }
    try app.press(mode, from:window)
    try app.press("Insert", from:window)
    if (try? until("Document edit", seconds: 3, { state("EDITED") || state("EDITED_NBSP") ? true : nil })) == nil {
        let marker = ["SELECTED","BAD_SELECTION","WRONG_OWNER","WRONG_FORMAT","UNEXPECTED_EDIT","SPACE_NORMALIZATION"].first(where:state) ?? "other"
        throw TestFailure("Document edit not confirmed: " + marker + ", paste dispatches " + String(try app.count("pasteWrite")) + "; " + meta)
    }
    _ = try until("Paste verification remained active") {
        NSPasteboard.general.types?.contains(.init("com.stevennana.LightGrammar.paste-operation")) == true ? nil : true
    }
    let normalized = state("EDITED_NBSP")
    let confirmed = try until("App did not report the outcome of Insert") { () -> Bool? in
        if (try? app.count("writeConfirmed")) == 1 { return true }
        if (try? app.count("writeUnconfirmed")) == 1 { return false }
        return nil
    }
    let uncertain = !confirmed
    if uncertain, let close = try? until("Incident dialog",seconds:2, {
        app.control("Export this incident…") == nil ? nil : app.control("Close")
    }) {
        _ = AXUIElementPerformAction(close,kAXPressAction as CFString)
        _ = NSRunningApplication(processIdentifier:window.pid)?.activate(options:.activateAllWindows)
    }
    try window.key(6,flags:.maskCommand)
    _ = try until("Undo did not restore content and neighboring formatting") { state("UNDONE") ? true : nil }
    try expect(try app.count("request") == 1 && app.count("apply") == 1 && app.count("pasteWrite") == 1, "Unexpected request or write count")
    let outcome = kind + ": model/input event, neighbors and one Undo; " + (normalized ? "space converted to NBSP" : "exact text")
    if uncertain { results.append(["case":outcome + "; unconfirmed app result","status":"limited"]) }
    else { record(outcome) }
}

func webMatrix(bundle: URL, directory: URL, chrome: Bool) throws {
    let env = ProcessInfo.processInfo.environment
    guard let port = env["MG_MATRIX_PORT"].flatMap(Int.init), (1...65535).contains(port) else { throw TestFailure("Run scripts/test-web-editors.sh") }
    let id = chrome ? "com.google.Chrome" : "com.apple.Safari"
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:id), let exe = Bundle(url:url)?.executableURL else { throw TestFailure("Browser unavailable") }
    let profile = "--user-data-dir=" + directory.appendingPathComponent("profile").path
    let process = Process()
    defer {
        if process.isRunning {
            _ = NSRunningApplication(processIdentifier:process.processIdentifier)?.terminate()
            if (try? until("Browser quit", seconds:3, { process.isRunning ? nil : true })) == nil { kill(process.processIdentifier,SIGKILL) }
            process.waitUntilExit()
        }
    }
    let available = [
        "input", "textarea", "textarea-caret", "div", "plaintext", "aria", "body",
        "iframe-body", "iframe-paragraph", "iframe-caret", "iframe-nested", "iframe-cross", "frame-switch", "designMode",
        "shadow-open", "shadow-closed", "tinymce", "tinymce-paragraph", "prosemirror", "react", "quill", "codemirror",
        "article", "aria-static", "aria-readonly", "readonly", "island", "password", "canvas"
    ]
    let kinds = env["MG_MATRIX_CASES"]?.components(separatedBy:",") ?? available
    try expect(kinds.allSatisfy(available.contains), "Unknown fixture in MG_MATRIX_CASES")

    var failures: [String] = []
    for kind in kinds {
        let firstResult = results.count
        let token = "MinaWeb-" + UUID().uuidString
        let address = "http://127.0.0.1:\(port)/fixture.html?kind=\(kind)&token=\(token)"
        do {
            if chrome {
                if !process.isRunning {
                    process.executableURL = exe
                    process.arguments = [profile,"--no-first-run","--no-default-browser-check","--disable-sync",address]
                    process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
                    try process.run()
                } else { try navigate(exe,[profile,address]) }
                let host = try until("Browser startup",seconds:12) { NSRunningApplication(processIdentifier:process.processIdentifier).flatMap { $0.isFinishedLaunching ? $0:nil } }
                _ = host.activate(options:.activateAllWindows)
            } else { try navigate(URL(fileURLWithPath:"/usr/bin/open"),["-a","Safari",address]) }
            let window = try FixtureWindow(appID:id,title:token)
            defer { window.close() }
            try matrixCase(window, bundle:bundle, directory:directory, id:id, kind:kind, token:token)
        } catch {
            let message = kind + ": " + String(describing:error)
            failures.append(message); results.append(["case":message,"status":"failed"])
        }
        let steps = results[firstResult...]
        let outcome = steps.first(where: { $0["status"] == "failed" })?["case"] ??
            (steps.contains(where: { $0["status"] == "limited" }) ? "limited" : "passed")
        FileHandle.standardError.write(Data((kind + ": " + outcome + "\n").utf8))
    }
    if !failures.isEmpty { throw TestFailure("\(failures.count) matrix cases require review") }
}

private func matrixDetached(_ window: FixtureWindow, app: InstalledApp, kind: String) throws {
    let phrase = "I just wanted to ask if you could share the draft."
    let board = NSPasteboard.general
    let before = board.changeCount
    let saved = try (board.pasteboardItems ?? []).map { item -> NSPasteboardItem in
        let copy = NSPasteboardItem()
        for type in item.types {
            guard let bytes = item.data(forType:type), copy.setData(bytes,forType:type) else { throw TestFailure("Cannot snapshot clipboard") }
        }
        return copy
    }
    try expect(board.changeCount == before, "Clipboard changed before shortcut")
    defer {
        if board.changeCount != before, board.string(forType:.string)?.trimmingCharacters(in:.whitespacesAndNewlines) == phrase {
            board.clearContents()
            if !saved.isEmpty { board.writeObjects(saved) }
        }
    }
    try window.check()
    for down in [true,false] {
        let event = CGEvent(keyboardEventSource:nil,virtualKey:5,keyDown:down)!
        event.flags = [.maskControl,.maskAlternate]
        event.post(tap:.cghidEventTap)
        Thread.sleep(forTimeInterval:0.08)
    }
    let root = AXUIElementCreateApplication(app.process.processIdentifier)
    let panel = try until("No selection shortcut panel") {
        (attr(root,kAXWindowsAttribute) as? [AXUIElement])?.first { attr($0,kAXTitleAttribute) as? String == "Edit selection" }
    }
    if let draft = find(panel, { attr($0,kAXRoleAttribute) as? String == kAXTextAreaRole && attr($0,kAXDescriptionAttribute) as? String == "Draft" }) {
        try expect((attr(draft,kAXValueAttribute) as? String)?.trimmingCharacters(in:.whitespacesAndNewlines) == phrase,
                   "Captured a different selection")
        record(kind + ": shortcut captured the exact selection in a local draft")
    } else {
        try expect(app.control("Paste selection") != nil, "Unknown shortcut outcome")
        try window.key(8,flags:.maskCommand)
        let exactCopy = (try? until("Native clipboard selection", seconds:1, {
            board.changeCount != before && board.string(forType:.string)?.trimmingCharacters(in:.whitespacesAndNewlines) == phrase ? true : nil
        })) != nil
        if exactCopy, let paste = app.control("Paste selection") {
            _ = AXUIElementPerformAction(paste,kAXPressAction as CFString)
            _ = try until("Explicit paste did not capture fixture") {
                find(panel,{ attr($0,kAXRoleAttribute) as? String == kAXTextAreaRole &&
                    (attr($0,kAXValueAttribute) as? String)?.trimmingCharacters(in:.whitespacesAndNewlines) == phrase })
            }
            record(kind + ": manual Copy and Paste selection verified")
        } else { results.append(["case": kind + ": manual preview opened; exact native Copy unavailable","status":"limited"]) }
    }
    try expect(try app.count("request") == 0, "Preview sent an AI request")
    if let button = app.control("Close") { _ = AXUIElementPerformAction(button,kAXPressAction as CFString) }
}
