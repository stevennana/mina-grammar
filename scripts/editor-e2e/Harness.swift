import AppKit
import ApplicationServices

struct TestFailure: Error, CustomStringConvertible { let description: String; init(_ message: String) { description = message } }

func expect(_ condition: Bool, _ message: String) throws {
    if !condition { throw TestFailure(message) }
}

// Wait for an observable condition, not an assumed UI animation duration.
func until<T>(_ message: String, seconds: Double = 5, _ read: () -> T?) throws -> T {
    let end = ProcessInfo.processInfo.systemUptime + seconds
    repeat {
        if let value = read() { return value }
        Thread.sleep(forTimeInterval: 0.03)
    } while ProcessInfo.processInfo.systemUptime < end
    throw TestFailure(message)
}

func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(el, name as CFString, &value) == .success else { return nil }
    return value
}

func element(_ value: CFTypeRef?) -> AXUIElement? {
    guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
}

func find(_ el: AXUIElement, depth: Int = 0, _ predicate: (AXUIElement) -> Bool) -> AXUIElement? {
    if predicate(el) { return el }
    guard depth < 10 else { return nil }
    for child in attr(el, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
        if let result = find(child, depth: depth + 1, predicate) { return result }
    }
    return nil
}

func runOpen(_ url: URL, in name: String) throws {
    let command = Process()
    command.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    command.arguments = ["-a", name, url.path]
    try command.run()
    command.waitUntilExit()
    try expect(command.terminationStatus == 0, "Could not open fixture in " + name)
}

/// Input actions are allowed only while the unique fixture window owns focus.
struct FixtureWindow {
    let pid: pid_t
    let root: AXUIElement
    let title: String
    private var preparedField: AXUIElement?
    init(appID: String, title: String) throws {
        self.title = title
        let app = try until("Fixture did not acquire focus: " + title, seconds: 12) { () -> NSRunningApplication? in
            guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == appID,
                  let w = element(attr(AXUIElementCreateApplication(app.processIdentifier), kAXFocusedWindowAttribute)),
                  (attr(w, kAXTitleAttribute) as? String)?.contains(title) == true else { return nil }
            return app
        }
        pid = app.processIdentifier
        root = AXUIElementCreateApplication(pid)
    }
    init(app: NSRunningApplication, field: AXUIElement) {
        pid = app.processIdentifier
        root = AXUIElementCreateApplication(pid)
        title = ""
        preparedField = field
    }
    func check() throws {
        if let preparedField {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  let current = field, CFEqual(current, preparedField) else { throw TestFailure("Prepared field lost focus") }
            return
        }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let window = element(attr(root, kAXFocusedWindowAttribute)),
              (attr(window, kAXTitleAttribute) as? String)?.contains(title) == true else {
            throw TestFailure("Fixture lost focus; stopping input")
        }
    }
    var field: AXUIElement? { element(attr(root, kAXFocusedUIElementAttribute)) }
    func key(_ code: CGKeyCode, flags: CGEventFlags = []) throws {
        try check()
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: CGEventSource(stateID: .combinedSessionState), virtualKey: code, keyDown: down) else { throw TestFailure("Cannot create input event") }
            event.flags = flags
            event.postToPid(pid)
            if down { Thread.sleep(forTimeInterval: 0.08) }
        }
    }
    func close() { try? key(13, flags: .maskCommand) }
}

final class InstalledApp {
    let process = Process()
    let trace: URL
    let file: FileHandle
    init(bundle: URL, directory: URL, arguments: [String], examples: Bool = true) throws {
        trace = directory.appendingPathComponent(UUID().uuidString + ".trace")
        FileManager.default.createFile(atPath: trace.path, contents: nil)
        file = try FileHandle(forWritingTo: trace)
        process.executableURL = bundle.appendingPathComponent("Contents/MacOS/MinaGrammar")
        process.arguments = ["--editor-e2e", "-diagnosticFiles", "NO"] + (examples ? ["-provider", "examples"] : []) + arguments
        process.standardError = file
        try process.run()
    }
    func stop() {
        if process.isRunning {
            NSRunningApplication(processIdentifier: process.processIdentifier)?.terminate()
            if (try? until("quit", seconds: 2, { self.process.isRunning ? nil : true })) == nil { process.terminate(); process.waitUntilExit() }
        }
        try? file.close()
    }
    func count(_ name: String) throws -> Int {
        try String(contentsOf: trace, encoding: .utf8).split(separator: "\n").filter { $0 == "MG_EDITOR " + name }.count
    }
    var availableActionsMarker: String? {
        let app = AXUIElementCreateApplication(process.processIdentifier)
        for window in attr(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
            if let marker = find(window, { attr($0, kAXIdentifierAttribute) as? String == "available-actions" }) {
                return attr(marker, kAXValueAttribute) as? String
            }
        }
        return nil
    }
    func control(_ name: String) -> AXUIElement? {
        let app = AXUIElementCreateApplication(process.processIdentifier)
        for window in attr(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
            if let result = find(window, {
                guard attr($0, kAXRoleAttribute) as? String == kAXButtonRole else { return false }
                return attr($0, kAXTitleAttribute) as? String == name || attr($0, kAXDescriptionAttribute) as? String == name
            }) { return result }
        }
        return nil
    }
    func press(_ name: String, from window: FixtureWindow) throws {
        let el = try until("Missing button: " + name) { self.control(name) }
        try window.check()
        try expect(AXUIElementPerformAction(el, kAXPressAction as CFString) == .success, "Press failed: " + name)
    }
    var panel: CGRect? {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
        for w in windows where w[kCGWindowOwnerPID as String] as? Int32 == process.processIdentifier
            && w[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.floatingWindow)) {
            if let bounds = w[kCGWindowBounds as String] { return CGRect(dictionaryRepresentation: bounds as! CFDictionary) }
        }
        return nil
    }
    func copy(expected: String, from window: FixtureWindow) throws {
        let board = NSPasteboard.general
        let generation = board.changeCount
        let original = try (board.pasteboardItems ?? []).map { item -> NSPasteboardItem in
            let snapshot = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type), snapshot.setData(data, forType: type) else {
                    throw TestFailure("Cannot preserve current clipboard; copy test not started")
                }
            }
            return snapshot
        }
        try expect(board.changeCount == generation, "Clipboard changed before copy test")
        try press("Copy", from: window)
        _ = try until("Copy did not update clipboard") { board.changeCount != generation ? true : nil }
        let testGeneration = board.changeCount
        try expect(board.string(forType: .string) == expected, "Copied suggestion mismatch")
        if board.changeCount == testGeneration {
            board.clearContents()
            if !original.isEmpty { board.writeObjects(original) }
        }
    }
}

func expectLeftBadge(_ app: InstalledApp, field: AXUIElement, first: NSRange, last: NSRange, label: String, allowFieldEdge: Bool = false, multiline: Bool = false) throws {
    func bounds(_ range: NSRange) throws -> CGRect {
        var span = CFRange(location: range.location, length: range.length)
        var raw: CFTypeRef?
        var rect = CGRect.zero
        guard AXUIElementCopyParameterizedAttributeValue(field, kAXBoundsForRangeParameterizedAttribute as CFString,
                  AXValueCreate(.cfRange,&span)!, &raw) == .success, let raw,
              CFGetTypeID(raw) == AXValueGetTypeID(), AXValueGetValue(raw as! AXValue,.cgRect,&rect), rect.height > 0 else {
            throw TestFailure("Missing fixture glyph bounds for " + label)
        }
        return rect
    }
    if allowFieldEdge, (try? bounds(first)) == nil,
       (try? bounds(NSRange(location:first.location,length:NSMaxRange(last)-first.location))) == nil {
        guard let position = attr(field,kAXPositionAttribute), let size = attr(field,kAXSizeAttribute) else { throw TestFailure("Missing field frame") }
        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        try expect(AXValueGetValue(position as! AXValue,.cgPoint,&origin) && AXValueGetValue(size as! AXValue,.cgSize,&dimensions), "Invalid field frame")
        _ = try until("Field-edge fallback missing for " + label) {
            guard let panel = app.panel else { return nil as Bool? }
            return abs(panel.minX - origin.x - dimensions.width) <= 6 &&
                abs(panel.minY - origin.y - (multiline ? dimensions.height : 0) - 2) <= 6 ? true : nil
        }
        record(label + ": empty text bounds; verified visible field-edge fallback")
        return
    }
    let start = try bounds(first)
    let end = try bounds(last)
    if multiline { try expect(end.minY >= start.maxY - 1, "Fixture must span distinct visual lines") }
    _ = try until("Incorrect bottom-left position for " + label) {
        guard let badge = app.panel, ["Translate","Correct","Refine"].contains(where: { app.control($0) != nil }) else { return nil as Bool? }
        return abs(badge.minX - start.minX) <= 6 && abs(badge.minY - end.maxY - 2) <= 6 ? true : nil
    }
    record(label + ": actual panel aligned below the selected text at its left edge")
}
