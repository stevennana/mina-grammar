// Run on a logged-in Mac with Accessibility permission for the driver and app.
// swift scripts/benchmark-popup.swift /Applications/MinaGrammar.app 100 > results.json
import AppKit
import ApplicationServices

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
func wait<T>(_ timeout: Double = 3, _ check: () -> T?) -> T? {
    let deadline = now() + UInt64(timeout * 1e9)
    repeat {
        if let value = check() { return value }
        Thread.sleep(forTimeInterval: 0.004)
    } while now() < deadline
    return nil
}
func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}
func element(_ value: CFTypeRef?) -> AXUIElement? {
    guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
}
func button(_ root: AXUIElement, depth: Int = 0) -> AXUIElement? {
    if attribute(root, kAXRoleAttribute) as? String == kAXButtonRole { return root }
    guard depth < 5 else { return nil }
    for child in attribute(root, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
        if let found = button(child, depth: depth + 1) { return found }
    }
    return nil
}
func setCaret(_ field: AXUIElement, _ location: Int) throws {
    var range = CFRange(location: location, length: 0)
    guard let value = AXValueCreate(.cfRange, &range),
          AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, value) == .success
    else { throw Failure("Failed to move the test document caret") }
}
func panelWidth(_ pid: pid_t) -> Double? {
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    for window in windows where window[kCGWindowOwnerPID as String] as? Int32 == pid
        && window[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.floatingWindow)) {
        if let bounds = window[kCGWindowBounds as String] as? [String: Double] { return bounds["Width"] }
    }
    return nil
}
func report(_ samples: [Double]) -> [String: Any] {
    let s = samples.sorted()
    guard let maximum = s.last else { return ["count": 0] }
    func percentile(_ p: Double) -> Double { s[Int(ceil(Double(s.count) * p)) - 1] }
    return ["count": s.count, "p50_ms": percentile(0.50), "p95_ms": percentile(0.95), "max_ms": maximum]
}
struct Observation { let move, badge, press, loading, leave, hidden: UInt64 }

func run(bundle: URL, count: Int, polling: Bool) throws -> Bool {
    guard AXIsProcessTrusted() else { throw Failure("The benchmark driver requires Accessibility permission.") }
    guard NSRunningApplication.runningApplications(withBundleIdentifier: "com.stevennana.LightGrammar").isEmpty else {
        throw Failure("Quit the running Mina Grammar instance before starting the measurement.")
    }
    let fm = FileManager.default
    let directory = fm.temporaryDirectory.appendingPathComponent("MinaGrammar-benchmark-" + UUID().uuidString)
    try fm.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: directory) }
    let trace = directory.appendingPathComponent("timing")
    fm.createFile(atPath: trace.path, contents: nil)
    let file = try FileHandle(forWritingTo: trace)
    defer { try? file.close() }
    let app = Process()
    app.executableURL = bundle.appendingPathComponent("Contents/MacOS/MinaGrammar")
    app.arguments = ["--measure-popup", "-provider", "examples", "-exampleDelayMS", "1000"]
    if polling { app.arguments?.append("--measure-polling") }
    app.standardError = file
    try app.run()
    defer {
        if app.isRunning {
            NSRunningApplication(processIdentifier: app.processIdentifier)?.terminate()
            if wait(2, { !app.isRunning ? true : nil }) == nil { app.terminate() }
        }
    }
    let fixture = directory.appendingPathComponent("Popup-latency.txt")
    let phrase = "\u{AE08}\u{C694}\u{C77C}\u{AE4C}\u{C9C0} \u{CD08}\u{C548} \u{ACF5}\u{C720}\u{D574} \u{C8FC}\u{C2E4} \u{C218} \u{C788}\u{C744}\u{AE4C}\u{C694}?"
    let text = "Before.\n" + phrase + "\nAfter."
    try text.write(to: fixture, atomically: true, encoding: .utf8)
    let launch = Process()
    launch.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    launch.arguments = ["-a","TextEdit",fixture.path]
    try launch.run(); launch.waitUntilExit()
    guard let editor: NSRunningApplication = wait(5, {
        let active = NSWorkspace.shared.frontmostApplication
        return active?.bundleIdentifier == "com.apple.TextEdit" ? active : nil
    }) else { throw Failure("TextEdit did not open the fixture") }
    let root = AXUIElementCreateApplication(editor.processIdentifier)
    func testWindow() -> AXUIElement? {
        guard let window = element(attribute(root, kAXFocusedWindowAttribute)),
              let doc = attribute(window, kAXDocumentAttribute) as? String,
              let url = URL(string: doc), url.resolvingSymlinksInPath().path == fixture.resolvingSymlinksInPath().path else { return nil }
        return window
    }
    guard let window = wait(5, testWindow), let field = element(attribute(root, kAXFocusedUIElementAttribute)),
          attribute(field, kAXValueAttribute) as? String == text else { throw Failure("Cannot identify the isolated fixture") }
    defer { if let close = element(attribute(window, kAXCloseButtonAttribute)) { AXUIElementPerformAction(close, kAXPressAction as CFString) } }
    let pid = app.processIdentifier
    let overlay = AXUIElementCreateApplication(pid)
    let inside = (text as NSString).range(of: phrase).location + 3
    let outside = (text as NSString).length
    var observations: [Observation] = []
    var misses: [String: Int] = [:]
    try setCaret(field, outside)
    for _ in 0..<count {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == editor.processIdentifier,
              testWindow() != nil, app.isRunning else { throw Failure("Fixture lost focus or app exited") }
        try setCaret(field, outside)
        guard wait(2, { panelWidth(pid) == nil ? true : nil }) != nil else { misses["initial_hide", default: 0] += 1; continue }
        let move = now()
        try setCaret(field, inside)
        guard let badge = wait(2, { panelWidth(pid).map { $0 < 160 } == true ? now() : nil }),
              let windows = attribute(overlay, kAXWindowsAttribute) as? [AXUIElement],
              let action = windows.compactMap({button($0)}).first else {
            misses["badge", default: 0] += 1; continue
        }
        let press = now()
        guard AXUIElementPerformAction(action, kAXPressAction as CFString) == .success,
              let loading = wait(2, { (panelWidth(pid) ?? 0) > 250 ? now() : nil }) else {
            misses["loading", default: 0] += 1; continue
        }
        let leave = now()
        try setCaret(field, outside)
        guard let hidden = wait(2, { panelWidth(pid) == nil ? now() : nil }) else {
            misses["hide", default: 0] += 1; continue
        }
        observations.append(Observation(move: move,badge: badge,press: press,loading: loading,leave: leave,hidden: hidden))
    }
    let entries = try String(contentsOf: trace, encoding: .utf8).split(separator: "\n").compactMap { line -> (String,UInt64,UInt64)? in
        let parts = line.split(separator: " ")
        guard parts.count == 4, parts[0] == "MG_TIMING", let a = UInt64(parts[2]), let b = UInt64(parts[3]) else { return nil }
        return (String(parts[1]),a,b)
    }
    var metrics: [String:[Double]] = [:]
    func add(_ name: String,_ start: UInt64,_ end: UInt64) {
        if end >= start { metrics[name, default: []].append(Double(end - start) / 1e6) }
    }
    for o in observations {
        add("action_to_loading",o.press,o.loading); add("departure_to_hidden",o.leave,o.hidden)
        add("caret_to_badge_including_idle",o.move,o.badge)
        if let e = entries.first(where: { $0.0 == "badge" && $0.1 >= o.move && $0.1 <= o.badge }) {
            add("analysis_to_badge",e.1,o.badge)
        }
        if let e = entries.first(where: { $0.0 == "loading" && $0.1 >= o.press && $0.1 <= o.loading }) {
            add("handler_to_loading",e.1,o.loading)
        }
        if let e = entries.first(where: { $0.0.hasPrefix("hide") && $0.1 >= o.leave && $0.1 <= o.hidden }) {
            add(e.0 + "_callback_to_hidden",e.1,o.hidden)
        }
    }
    if metrics["analysis_to_badge", default: []].count < observations.count {
        misses["analysis_trace"] = observations.count - metrics["analysis_to_badge", default: []].count
    }
    let goals = ["analysis_to_badge":150.0,"action_to_loading":100.0,"departure_to_hidden":100.0]
    let pass = goals.allSatisfy { name, limit in
        let samples = metrics[name] ?? []
        return samples.count == count && (report(samples)["p95_ms"] as? Double ?? .infinity) <= limit
    }
    let result: [String:Any] = ["requested": count,"observed": observations.count,"notification_mode": polling ? "polling" : "native","misses": misses,"pass": pass,
        "version": Bundle(url: bundle)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "unknown",
        "os": ProcessInfo.processInfo.operatingSystemVersionString, "metrics": metrics.mapValues(report)]
    let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted,.sortedKeys])
    print(String(decoding: data, as: UTF8.self))
    return pass
}

do {
    let args = CommandLine.arguments
    guard args.count <= 4, args.count < 4 || args[3] == "--polling" else { throw Failure("Unknown benchmark option") }
    let count = args.count > 2 ? Int(args[2]) ?? 0 : 100
    guard args.count >= 2, count > 0 else { throw Failure("Usage: benchmark-popup.swift APP_PATH [positive sample count] [--polling]") }
    exit(try run(bundle: URL(fileURLWithPath: args[1]), count: count, polling: args.dropFirst(3).contains("--polling")) ? 0 : 2)
} catch {
    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    exit(1)
}
