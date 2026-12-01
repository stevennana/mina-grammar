import AppKit
import SwiftUI
import ApplicationServices
import Application
import Domain
import Presentation
import MacIntegration
import AIIntegration

@MainActor final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let displayName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Light Grammar"
    let overlay = Overlay()
    let editor: any EditorAccess

    init(editor: any EditorAccess, diagnostics: Diagnostics? = nil) {
        self.editor = editor
        self.diagnostics = diagnostics ?? Diagnostics(journal: LocalDiagnosticJournal())
    }
    let styles: any StylePreferencesStore = LocalStyleStore()
    let session = SuggestionSession()
    let diagnostics: Diagnostics
    var retentionTimer: Timer?
    let defaults = UserDefaults.standard
    lazy var exampleProvider = Examples(delayMilliseconds: defaults.integer(forKey: "exampleDelayMS"),
                                 failFirst: defaults.bool(forKey: "exampleFailFirst"))
    var settingsWindow: NSWindow?
    var status: NSStatusItem!
    var timer: Timer?
    let popup = PopupSession()
    let dismissal = CardDismissal()
    let editorTab = EditorTabShortcut()
    let editorDismissal = EditorDismissal()
    var tracked: (any EditorTarget)? { popup.target }
    var suspended = Set<String>()
    var settled = ProcessInfo.processInfo.systemUptime
    var badgeMode: WritingMode?
    var issue: NSRange?
    var fallbackAnchor: CGRect?
    var lastRect: CGRect?
    var modal = false
    var paused = false
    var excluded: Set<String> { Set(defaults.stringArray(forKey: "excluded") ?? []) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let lastPID = Int32(truncatingIfNeeded: defaults.integer(forKey: "diagnosticSessionPID"))
        let activePrevious = lastPID > 0 && NSRunningApplication(processIdentifier: lastPID)?.bundleIdentifier == Bundle.main.bundleIdentifier
        let interrupted = defaults.bool(forKey: "diagnosticSessionOpen") && !activePrevious
        if interrupted {
            diagnostics.record(DiagnosticEvent(.lifecycle, code: .interrupted))
        }
        defaults.set(Int(ProcessInfo.processInfo.processIdentifier), forKey: "diagnosticSessionPID")
        defaults.set(true, forKey: "diagnosticSessionOpen")
        retentionTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.diagnostics.refresh() }
        }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "Aa"
        status.button?.toolTip = interrupted ? displayName + " · 이전 실행이 정상 종료되지 않았을 수 있습니다. 설정 → 진단에서 확인하세요." : displayName
        status.button?.setAccessibilityLabel(displayName + " 글쓰기 메뉴")
        let menu = NSMenu()
        for (title, action) in [
            ("현재 문장 확인", #selector(current)), ("직접 입력…", #selector(manual)),
            ("일시정지", #selector(pause(_:))), ("설정…", #selector(settings)), ("종료", #selector(quit))
        ] {
            if action == #selector(settings) { menu.addItem(.separator()) }
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: action == #selector(settings) ? "," : "")
            item.target = self
        }
        status.menu = menu
        editor.onEdit = { [weak self] in self?.editorDidChange() }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            center.addObserver(self, selector: #selector(contextChanged), name: name, object: nil)
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(availability(_:)), name: name, object: nil)
        }
        let distributed = DistributedNotificationCenter.default()
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            distributed.addObserver(self, selector: #selector(availability(_:)), name: Notification.Name(name), object: nil)
        }
        schedule()
        if CommandLine.arguments.contains("--settings") { DispatchQueue.main.async { self.settings() } }
        else if CommandLine.arguments.contains("--compose") {
            DispatchQueue.main.async { self.manual() }
        }
    }

    func schedule() {
        guard !paused, suspended.isEmpty else { return }
        let interval = popup.cardVisible && tracked != nil && editor.needsPolling ? 0.04 : 0.25
        if let timer, timer.isValid, timer.timeInterval == interval { return }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    @objc func contextChanged() {
        let started = popup.cardVisible ? PopupTiming.start() : nil
        reset()
        PopupTiming.end(.hideActivation, since: started)
        editor.stop()
    }

    @objc func availability(_ note: Notification) {
        switch note.name {
        case NSWorkspace.willSleepNotification: suspended.insert("sleep")
        case NSWorkspace.didWakeNotification: suspended.remove("sleep")
        case NSWorkspace.sessionDidResignActiveNotification: suspended.insert("session")
        case NSWorkspace.sessionDidBecomeActiveNotification: suspended.remove("session")
        case Notification.Name("com.apple.screenIsLocked"): suspended.insert("lock")
        case Notification.Name("com.apple.screenIsUnlocked"): suspended.remove("lock")
        default: return
        }
        contextChanged()
        if suspended.isEmpty { schedule() }
        else { timer?.invalidate(); timer = nil }
    }

    func editorDidChange() {
        guard tracked != nil, !modal, !paused else { return }
        // Preserve an observed departure even if the selection returns before the next timer tick.
        if popup.cardVisible {
            let started = PopupTiming.start()
            reset()
            PopupTiming.end(.hideAX, since: started)
        }
        tick()
    }

    func reset() {
        popup.track(nil)
        session.cancel()
        editorTab.disarm()
        editorDismissal.stop()
        dismissal.stop()
        overlay.hide()
        badgeMode = nil
        lastRect = nil
        fallbackAnchor = nil
        issue = nil
        if timer?.isValid == true { schedule() }
    }

    func dismissCard(at target: (any EditorTarget)?) {
        reset()
        popup.dismiss(at: target)
    }

    func tick() {
        guard !modal, !paused, suspended.isEmpty else { return }
        if popup.cardVisible && tracked == nil { return }
        let pollStart = popup.cardVisible ? PopupTiming.start() : nil
        guard let now = editor.snapshot(excluding: excluded, requireFresh: popup.cardVisible && editor.needsPolling) else {
            if let tracked {
                if !editor.hasPermission {
                    diagnostics.record(DiagnosticEvent(.lifecycle, code: .permission, editor: tracked.diagnosticEditor))
                }
                reset()
                PopupTiming.end(.hidePoll, since: pollStart)
            }
            return
        }
        guard let old = tracked, old.matches(now) else {
            reset()
            PopupTiming.end(.hidePoll, since: pollStart)
            popup.track(now)
            settled = ProcessInfo.processInfo.systemUptime
            return
        }
        guard popup.phase != .dismissed, ProcessInfo.processInfo.systemUptime - settled >= 0.5 else { return }
        let analysisStart = badgeMode == nil ? PopupTiming.start() : nil
        if badgeMode == nil {
            let automatic = WritingMode.automatic(now.text)
            if automatic == .correct { issue = LocalGrammarChecker.issue(in: now.text) }
            if automatic == .translate || issue != nil { badgeMode = automatic }
            else if now.selected { badgeMode = .refine }
            else { popup.dismiss(at: now); return }
        }
        guard let mode = badgeMode else { return }
        let placement = EditorPlacement.resolve(character: now.anchor(relativeRange: issue), field: now.fieldFrame,
                                                manual: fallbackAnchor)
        guard let placement, NSScreen.screens.contains(where: { $0.frame.intersects(placement.rect) }) else {
            if popup.cardVisible { reset(); popup.track(now) }
            overlay.hide()
            lastRect = nil
            return
        }
        let rect = placement.rect
        guard rect != lastRect else { return }
        if popup.cardVisible && placement.kind == .fieldEdge {
            // A moving field does not establish that the original line is still visible.
            reset()
            popup.track(now)
            return
        }
        lastRect = rect
        if popup.cardVisible { overlay.move(to: rect); return }
        popup.badge()
        EditorTestEvent(rawValue: placement.kind.rawValue)?.emit()
        overlay.badge(mode: mode, at: rect) { [weak self] in
            guard let self, self.popup.phase == .badge, self.tracked?.matches(now) == true else { return }
            self.fallbackAnchor = nil
            self.begin(source: now.text, mode: mode, rect: rect, clickStart: PopupTiming.start())
        }
        PopupTiming.end(.badge, since: analysisStart)
    }

    func fallbackRect() -> CGRect { CGRect(origin: NSEvent.mouseLocation, size: CGSize(width: 1, height: 1)) }

    @objc func current() {
        guard !paused, suspended.isEmpty else { return }
        guard let target = editor.capture(excluding: excluded) else { manual(); return }
        reset()
        popup.track(target)
        let automatic = WritingMode.automatic(target.text)
        if automatic == .correct { issue = LocalGrammarChecker.issue(in: target.text) }
        let mode: WritingMode = automatic == .correct && issue == nil && target.selected ? .refine : automatic
        badgeMode = mode
        overlay.enableKeyboardNavigation()
        guard let placement = EditorPlacement.resolve(character: target.anchor(relativeRange: nil),
                                                      field: target.fieldFrame, manual: fallbackRect()) else { return }
        let rect = placement.rect
        fallbackAnchor = placement.kind == .manual ? rect : nil
        lastRect = rect
        begin(source: target.text, mode: mode, rect: rect)
    }

    func begin(source: String, mode: WritingMode, rect: CGRect, snapshot: StyleProfile? = nil, attempt: DiagnosticAttempt = DiagnosticAttempt(), clickStart: UInt64? = nil) {
        if let target = tracked {
            guard let now = editor.capture(excluding: excluded), target.matches(now) else { reset(); return }
        }
        let owner = tracked
        let style = snapshot ?? styles.load().resolve(appID: owner?.sourceAppID)
        editorTab.disarm()
        let ticket = popup.request()
        lastRect = rect
        func valid() -> Bool {
            guard popup.accepts(ticket) else { return false }
            if let owner {
                guard let now = editor.capture(excluding: excluded), owner.matches(now) else { reset(); return false }
            }
            return true
        }
        let close: () -> Void = { [weak self] in
            guard let self, self.popup.accepts(ticket) else { return }
            self.dismissCard(at: owner)
        }
        if owner != nil { editorDismissal.start(dismiss: close) }
        dismissal.start(outside: { [weak self] in self?.overlay.containsMouse == false }, dismiss: close)
        var providerKind: DiagnosticProvider = .examples
        let category: DiagnosticEditor = owner?.diagnosticEditor ?? .manual
        func show(_ output: String?, _ report: ReportedFailure?) {
            let failure = report?.failure
            guard valid() else { return }
            if output != nil || failure != nil { popup.finish(ticket, success: output != nil) }
            var incident: DiagnosticEvent?
            if let report {
                let retryAt: Date?
                if case .rateLimited(let date) = report.failure { retryAt = date } else { retryAt = nil }
                let event = DiagnosticEvent(.suggest, code: report.failure.diagnosticCode, attempt: attempt,
                    provider: providerKind, mode: mode, editor: category, httpStatus: report.httpStatus, osCode: report.osCode, retryAt: retryAt)
                diagnostics.record(event)
                incident = event
            } else if output != nil && attempt.number > 1 {
                diagnostics.record(DiagnosticEvent(.suggest, code: .recovered, attempt: attempt, provider: providerKind, mode: mode, editor: category))
            }
            var apply: (() -> Bool)?
            if let owner, let output, output != source, owner.canApply {
                apply = { [weak self] in
                    guard let self, valid(), self.popup.beginApply(ticket) else { return false }
                    let writeAttempt = DiagnosticAttempt()
                    EditorTestEvent.apply.emit()
                    let result = owner.apply(output, excluding: self.excluded)
                    self.editor.stop()
                    self.dismissCard(at: self.editor.capture(excluding: self.excluded))
                    DispatchQueue.main.async {
                        self.reportApply(result, attempt: writeAttempt, owner: owner, mode: mode, editorCategory: category)
                    }
                    return true
                }
            }
            let editorTabAvailable = apply.map { editorTab.arm(accept: $0) } ?? false
            overlay.card(source: source, mode: mode, styleName: style.name, at: lastRect ?? rect, output: output, failure: failure,
                         incident: incident, export: exportDiagnostics, settingsHint: "설정의 AI 연결에서 인증 방식과 모델을 확인하세요.", configure: { [weak self] in
                             if valid() { self?.settings() }
                         }, copy: {
                if let output, valid() {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(output, forType: .string)
                    close()
                }
            }, apply: apply, editorTabAvailable: editorTabAvailable, close: close, request: { [weak self] next in
                guard let self, valid() else { return }
                if case .retry(let date) = failure?.recovery, let date, Date() < date { return }
                self.begin(source: source, mode: next, rect: self.lastRect ?? rect, snapshot: style,
                           attempt: failure != nil && next == mode ? attempt.retry() : DiagnosticAttempt())
            })
        }
        session.cancel()
        show(nil, nil)
        schedule()
        PopupTiming.end(.loading, since: clickStart)
        let provider: SuggestionProvider
        do {
            switch defaults.string(forKey: "provider") {
            case "examples": provider = exampleProvider
            case "openai":
                providerKind = .openAICompatible
                guard let url = defaults.string(forKey: "openAIBaseURL"), let model = defaults.string(forKey: "openAIModel"),
                      let key = try openAIKey(url) else { throw SuggestionFailure.configuration }
                provider = try OpenAICompatible(baseURL: url, model: model, key: key)
            case "keychain":
                providerKind = .claude
                guard let model = defaults.string(forKey: "model"), let key = try Secret.read() else {
                    throw SuggestionFailure.configuration
                }
                provider = try Claude(model: model, key: key)
            default:
                providerKind = .claude
                if let environment = try Claude.fromEnvironment() { provider = environment }
                else if defaults.string(forKey: "provider") == "environment" {
                    throw SuggestionFailure.configuration
                } else { providerKind = .examples; provider = Examples() }
            }
        } catch { show(nil, ReportedFailure(error)); return }
        session.start(source, mode: mode, style: style, provider: provider) { result in
            switch result {
            case .success(let output): show(output, nil)
            case .failure(let error): show(nil, ReportedFailure(error))
            }
        }
    }

    @objc func manual() {
        guard !paused, suspended.isEmpty else { return }
        reset()
        modal = true
        let field = NSTextField(string: "")
        field.placeholderString = "예제: She have sent the report."
        let accepted = prompt("확인할 문장", fields: [field], button: "제안 보기")
        modal = false
        let source = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if accepted && !source.isEmpty && !paused && suspended.isEmpty {
            overlay.enableKeyboardNavigation()
            begin(source: source, mode: WritingMode.automatic(source), rect: fallbackRect())
        }
    }

    func prompt(_ title: String, fields: [NSTextField], button: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        let stack = NSStackView(views: fields)
        stack.orientation = .vertical
        stack.frame.size = NSSize(width: 340, height: fields.count * 30)
        for field in fields { field.widthAnchor.constraint(equalToConstant: 340).isActive = true }
        alert.accessoryView = stack
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "취소")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = fields.first
        return alert.runModal() == .alertFirstButtonReturn
    }

    @objc func settings() {
        reset()
        if let window = settingsWindow, window.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        var initial = ConnectionPreferences(
            mode: .init(rawValue: defaults.string(forKey: "provider") ?? "") ?? .automatic,
            baseURL: defaults.string(forKey: "openAIBaseURL") ?? ProcessInfo.processInfo.environment["LLM_BASE"] ?? "https://api.openai.com/v1",
            openAIModel: defaults.string(forKey: "openAIModel") ?? ProcessInfo.processInfo.environment["MODEL"] ?? "",
            claudeModel: defaults.string(forKey: "model") ?? "", excluded: excluded)
        initial.styles = styles.load()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 568, height: 560),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.delegate = self
        window.title = displayName + " 설정"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SettingsView(initial: initial, diagnostics: diagnostics, export: exportDiagnostics, chooseApp: AppSelection.choose, appName: AppSelection.name, permission: { request in
            request ? AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) : AXIsProcessTrusted()
        }, models: { url, entered in
            let attempt = DiagnosticAttempt()
            do {
                guard let key = entered.isEmpty ? try self.openAIKey(url) : entered else { throw SuggestionFailure.configuration }
                return try await OpenAICompatible.models(baseURL: url, key: key)
            } catch {
                if !Task.isCancelled && !(error is CancellationError) {
                    let report = ReportedFailure(error)
                    self.diagnostics.record(DiagnosticEvent(.models, code: report.failure.diagnosticCode, attempt: attempt,
                        provider: .openAICompatible, httpStatus: report.httpStatus, osCode: report.osCode))
                }
                throw error
            }
        }, save: { draft, key in
            self.saveSettings(draft, key: key, initial: initial)
        }, close: { [weak window] in window?.close() }))
        window.center()
        settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === settingsWindow { settingsWindow = nil }
    }

    private func openAIKey(_ url: String) throws -> String? {
        try Secret.read(service: openAIService(url)) ?? OpenAICompatible.environmentKey(for: url)
    }

    private func openAIService(_ url: String) throws -> String {
        "LightGrammar.OpenAI." + (try OpenAICompatible.endpoint(for: url)).absoluteString
    }

    private func saveSettings(_ draft: ConnectionPreferences, key: String, initial: ConnectionPreferences) -> String? {
        if let error = draft.styles.validationError { return error }
        let trim = CharacterSet.whitespacesAndNewlines
        let url = draft.baseURL.trimmingCharacters(in: trim)
        let connectionChanged = draft.mode != initial.mode || draft.baseURL != initial.baseURL || draft.openAIModel != initial.openAIModel || draft.claudeModel != initial.claudeModel || !key.isEmpty
        if connectionChanged && (draft.mode == .openai || draft.mode == .keychain) {
            let openAI = draft.mode == .openai
            let model = (openAI ? draft.openAIModel : draft.claudeModel).trimmingCharacters(in: trim)
            guard !model.isEmpty else { return "모델 ID를 입력하세요." }
            let service: String
            do { service = openAI ? try openAIService(url) : "LightGrammar.Claude" }
            catch { return "HTTPS Base URL을 입력하세요. 로컬 서버는 HTTP도 사용할 수 있습니다." }
            if key.isEmpty {
                do {
                    guard try Secret.read(service: service) != nil || (openAI && OpenAICompatible.environmentKey(for: url) != nil) else {
                        return "이 연결에 사용할 API 키를 입력하세요."
                    }
                } catch {
                    diagnostics.record(DiagnosticEvent(.settings, code: .keychain, osCode: ReportedFailure(error).osCode))
                    return SuggestionFailure.keychain.message
                }
            } else {
                guard key.rangeOfCharacter(from: .newlines) == nil else { return "키에 줄바꿈이 포함돼 있습니다." }
                do { try Secret.save(key, service: service) } catch {
                    diagnostics.record(DiagnosticEvent(.settings, code: .keychain, osCode: ReportedFailure(error).osCode))
                    return "키를 저장할 수 없습니다. 입력값과 키체인 접근을 확인하세요."
                }
            }
            defaults.set(model, forKey: openAI ? "openAIModel" : "model")
            if openAI { defaults.set(url, forKey: "openAIBaseURL") }
        }
        do { try styles.save(draft.styles) } catch { diagnostics.record(DiagnosticEvent(.settings, code: .settings)); return "문체 설정을 저장할 수 없습니다." }
        defaults.set(draft.mode.rawValue, forKey: "provider")
        defaults.set(draft.excluded.sorted(), forKey: "excluded")
        reset()
        return nil
    }

    private func reportApply(_ result: ApplyResult, attempt: DiagnosticAttempt, owner: any EditorTarget,
                             mode: WritingMode, editorCategory: DiagnosticEditor) {
        let code: DiagnosticCode
        let message: String
        switch result {
        case .success, .changed: return
        case .permission: code = .permission; message = "손쉬운 사용 권한을 확인하세요."
        case .writeFailed: code = .write; message = "편집기에 쓸 수 없습니다. 입력 필드를 확인하세요."
        case .uncertain: code = .uncertain; message = "적용 여부를 확인할 수 없습니다. 편집기에서 문장을 확인하세요."
        }
        let event = DiagnosticEvent(.apply, code: code, attempt: attempt, mode: mode, editor: editorCategory)
        diagnostics.record(event)
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == owner.sourceAppID else { return }
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = event.summary
        alert.addButton(withTitle: "닫기")
        alert.addButton(withTitle: "이 오류 로그 저장…")
        if alert.runModal() == .alertSecondButtonReturn { exportDiagnostics(.operation(event.operationID)) }
    }

    private func exportDiagnostics(_ scope: DiagnosticScope) {
        let rows = diagnostics.snapshot(scope)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "LightGrammar-diagnostics-" + Date().ISO8601Format().prefix(10) + ".jsonl"
        let range: String
        switch scope {
        case .operation: range = "선택한 작업"
        case .day: range = "최근 24시간"
        case .all: range = "전체 보관 기간"
        }
        panel.message = range + " · " + String(rows.count) + "건. 시각·버전·오류 코드·시도 정보를 저장합니다."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try DiagnosticExport.data(rows).write(to: url, options: .atomic) }
        catch {
            let alert = NSAlert()
            alert.messageText = "선택한 위치에 파일을 저장할 수 없습니다. 다른 위치를 선택하세요."
            alert.runModal()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if defaults.integer(forKey: "diagnosticSessionPID") == Int(ProcessInfo.processInfo.processIdentifier) {
            defaults.set(false, forKey: "diagnosticSessionOpen")
        }
    }

    @objc func pause(_ item: NSMenuItem) {
        paused.toggle()
        reset()
        timer?.invalidate()
        editor.stop()
        if !paused { schedule() }
        item.title = paused ? "재개" : "일시정지"
    }
    @objc func quit() { NSApp.terminate(nil) }
}

if CommandLine.arguments.contains("--accessibility-status") {
    let trusted = AXIsProcessTrusted()
    print(trusted ? "Accessibility enabled" : "Accessibility permission required")
    exit(trusted ? 0 : 1)
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)
    let measurePolling = PopupTiming.enabled && CommandLine.arguments.contains("--measure-polling")
    let delegate = App(editor: EditorMonitor(useNotifications: !measurePolling))
    application.delegate = delegate
    withExtendedLifetime(delegate) { application.run() }
}
