import AppKit
import ApplicationServices

func switchedTab(bundle: URL, directory: URL, html: String) throws {
    let b = try safari("plain", html: html, directory: directory)
    defer { b.close() }
    // Cancel the native paste so verification remains pending while switching tabs.
    let blocked = html.replacingOccurrences(of: "</script>", with: """
        field.addEventListener('paste', event => {
          event.preventDefault();
          document.title += " queued";
        });
        </script>
        """)
    let a = try safari("plain", html: blocked, directory: directory)
    defer { b.close(); a.close() }
    guard let root = element(attr(a.root,kAXFocusedWindowAttribute)),
          let tab = find(root, { el in
              attr(el,kAXRoleAttribute) as? String == kAXRadioButtonRole &&
              [kAXTitleAttribute,kAXDescriptionAttribute].contains {
                  (attr(el,$0) as? String)?.contains(b.title) == true
              }
          }) else { throw TestFailure("Both fixture tabs must be in the same Safari window") }
    let app = try InstalledApp(bundle: bundle, directory: directory, arguments: ["-appPolicyModes", "{ \"com.apple.Safari\" = insert; }"])
    defer { app.stop() }
    try a.key(19, flags: fixtureFlags)
    try app.press("Translate", from: a)
    try app.press("Insert", from: a)
    _ = try until("Tab A did not receive paste") { (attr(root,kAXTitleAttribute) as? String)?.contains(" queued") == true ? true : nil }
    try expect(AXUIElementPerformAction(tab,kAXPressAction as CFString) == .success, "Could not activate tab B")
    _ = try until("Tab B did not activate") { (try? b.check()) != nil ? true : nil }
    _ = try until("Late incident was not suppressed") { (try? app.count("staleFeedbackSkipped")) == 1 ? true : nil }
    try expect(b.field.flatMap { attr($0,kAXValueAttribute) as? String } == original, "Tab B was modified")
    try expect(app.control("Export this incident…") == nil && app.control("Copy") == nil, "Tab A UI appeared in tab B")
    try expect(try app.count("pasteWrite") == 1, "Unexpected paste count")
    record("Safari: tab B kept identical text and received no stale incident or card after tab A Insert")
}
