import AppKit
import AIIntegration
import Application
import MacIntegration
import Testing
@testable import LightGrammarApp

private struct FixtureTarget: EditorTarget {
    let diagnosticEditor = DiagnosticEditor.textEdit
    let sourceAppID = "fixture"
    let text = "Hello."
    let selected = true
    let fieldFrame: CGRect? = nil
    func matches(_ other: any EditorTarget) -> Bool { other is FixtureTarget }
    func anchor(relativeRange: NSRange?) -> CGRect? { nil }
    let canApply = false
    func apply(_ replacement: String, excluding: Set<String>) -> ApplyResult { .writeFailed }
}

private final class FixtureEditor: EditorAccess {
    var hasPermission = true
    var needsPolling = false
    var onEdit: (() -> Void)?
    var reads = 0
    var freshReads = 0
    func snapshot(excluding: Set<String>, requireFresh: Bool) -> (any EditorTarget)? {
        reads += 1
        if requireFresh { freshReads += 1 }
        return capture(excluding: excluding)
    }
    func capture(excluding: Set<String>) -> (any EditorTarget)? { hasPermission ? FixtureTarget() : nil }
    func stop() {}
}

@Test @MainActor func interruptionAndRecovery() async throws {
    _ = NSApplication.shared
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }
    let journal = LocalDiagnosticJournal(directory: directory)
    let diagnostic = Diagnostics(journal: journal, defaults: defaults)
    let access = FixtureEditor()
    let app = App(editor: access, diagnostics: diagnostic)
    defer { app.timer?.invalidate() }
    let locks = [
        (Notification.Name("com.apple.screenIsLocked"), Notification.Name("com.apple.screenIsUnlocked")),
        (NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification)
    ]
    for ready in [false, true] {
        for (stop, resume) in locks {
            app.tick()
            let ticket = app.popup.request()
            if ready { app.popup.finish(ticket, success: true) }
            else {
                app.session.start("She have sent the report.", mode: .correct, provider: Examples(delayMilliseconds: 30)) { _ in
                    Issue.record("A request predating suspension was delivered")
                }
                await Task.yield()
            }
            app.availability(Notification(name: stop))
            let reads = access.reads
            app.tick()
            #expect(access.reads == reads && app.timer?.isValid != true)
            app.availability(Notification(name: resume))
            #expect(!app.popup.accepts(ticket) && app.timer?.isValid == true)
            app.tick()
            #expect(app.popup.phase == .settling)
            try await Task.sleep(nanoseconds: 60_000_000)
            #expect(!app.popup.accepts(ticket))
        }
        let ticket = app.popup.request()
        if ready { app.popup.finish(ticket, success: true) }
        access.hasPermission = false
        app.tick()
        #expect(!app.popup.accepts(ticket) && diagnostic.records.last?.code == .permission)
        access.hasPermission = true
        app.tick()
        #expect(app.popup.phase == .settling)
    }
    app.availability(Notification(name: NSWorkspace.willSleepNotification))
    app.availability(Notification(name: Notification.Name("com.apple.screenIsLocked")))
    app.availability(Notification(name: NSWorkspace.didWakeNotification))
    #expect(app.timer?.isValid != true)
    app.availability(Notification(name: Notification.Name("com.apple.screenIsUnlocked")))
    #expect(app.timer?.isValid == true)

    access.needsPolling = true
    app.popup.track(FixtureTarget())
    _ = app.popup.request()
    app.schedule()
    app.tick()
    #expect(app.timer?.timeInterval == 0.04 && access.freshReads > 0)
    app.reset()
    #expect(app.timer?.timeInterval == 0.25)

    let previousArguments = app.defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    var arguments = previousArguments
    arguments["provider"] = "examples"
    app.defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    defer {
        app.defaults.setVolatileDomain(previousArguments, forName: UserDefaults.argumentDomain)
        app.reset()
    }
    access.hasPermission = false
    app.tick()
    app.begin(source: "She have sent the report.", mode: .correct, rect: app.fallbackRect())
    try await Task.sleep(nanoseconds: 100_000_000)
    #expect(app.popup.phase == .ready && app.tracked == nil)
    app.tick()
    #expect(app.popup.phase == .ready)
}
