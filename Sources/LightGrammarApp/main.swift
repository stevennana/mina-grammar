import AppKit
import SwiftUI
import ApplicationServices
import Application
import Domain
import Presentation
import MacIntegration
import AIIntegration

@MainActor final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let overlay = Overlay()
    let editor: any EditorAccess

    init(editor: any EditorAccess) { self.editor = editor }
    let styles: any StylePreferencesStore = LocalStyleStore()
    let session = SuggestionSession()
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
    var settled = Date()
    var badgeMode: WritingMode?
    var issue: NSRange?
    var fallbackAnchor: CGRect?
    var lastRect: CGRect?
    var modal = false
    var paused = false
    var excluded: Set<String> { Set(defaults.stringArray(forKey: "excluded") ?? []) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "Aa"
        status.button?.toolTip = "Light Grammar"
        status.button?.setAccessibilityLabel("Light Grammar 글쓰기 메뉴")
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
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    @objc func contextChanged() {
        reset()
        editor.stop()
    }

    @objc func availability(_ note: Notification) {
        switch note.name {
        case NSWorkspace.willSleepNotification: suspended.insert("sleep")
        case NSWorkspace.didWakeNotification: suspended.remove("sleep")
        case NSWorkspace.sessionDidResignActiveNotification: suspended.insert("session")
        case NSWorkspace.sessionDidBecomeActiveNotification: suspended.remove("session")
        case Notification.Name("com.apple.screenIsLocked"): suspended.insert("lock")
        default: suspended.remove("lock")
        }
        contextChanged()
    }

    func editorDidChange() {
        guard tracked != nil, !modal, !paused else { return }
        // Preserve an observed departure even if the selection returns before the next timer tick.
        if popup.cardVisible { reset() }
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
    }

    func dismissCard(at target: (any EditorTarget)?) {
        reset()
        popup.dismiss(at: target)
    }

    func tick() {
        guard !modal, !paused, suspended.isEmpty else { return }
        if popup.cardVisible && tracked == nil { return }
        guard let now = editor.snapshot(excluding: excluded) else {
            if tracked != nil { reset() }
            return
        }
        guard let old = tracked, old.matches(now) else {
            reset()
            popup.track(now)
            settled = Date()
            return
        }
        guard popup.phase != .dismissed, Date().timeIntervalSince(settled) >= 0.5 else { return }
        if badgeMode == nil {
            let automatic = WritingMode.automatic(now.text)
            if automatic == .correct { issue = LocalGrammarChecker.issue(in: now.text) }
            if automatic == .translate || issue != nil { badgeMode = automatic }
            else if now.selected { badgeMode = .refine }
            else { popup.dismiss(at: now); return }
        }
        guard let mode = badgeMode else { return }
        let field = now.fieldFrame
        let anchor = now.anchor(relativeRange: issue)
        let fieldEdge = field.flatMap { bounds -> CGRect? in
            guard !bounds.isEmpty else { return nil }
            return CGRect(x: bounds.maxX - 1, y: bounds.maxY - 1, width: 1, height: 1)
        }
        let rect = anchor ?? fallbackAnchor ?? (popup.cardVisible ? nil : fieldEdge)
        guard let rect, (anchor == nil || field?.intersects(rect) != false), NSScreen.screens.contains(where: { $0.frame.intersects(rect) }) else {
            if popup.cardVisible { reset(); popup.track(now) }
            overlay.hide()
            lastRect = nil
            return
        }
        guard rect != lastRect else { return }
        lastRect = rect
        if popup.cardVisible { overlay.move(to: rect); return }
        popup.badge()
        overlay.badge(mode: mode, at: rect) { [weak self] in
            guard let self, self.popup.phase == .badge, self.tracked?.matches(now) == true else { return }
            self.fallbackAnchor = anchor == nil ? rect : nil
            self.begin(source: now.text, mode: mode, rect: rect)
        }
    }

    func fallbackRect() -> CGRect { CGRect(origin: NSEvent.mouseLocation, size: CGSize(width: 1, height: 1)) }

    @objc func current() {
        guard !paused else { return }
        guard let target = editor.capture(excluding: excluded) else { manual(); return }
        reset()
        popup.track(target)
        let automatic = WritingMode.automatic(target.text)
        if automatic == .correct { issue = LocalGrammarChecker.issue(in: target.text) }
        let mode: WritingMode = automatic == .correct && issue == nil && target.selected ? .refine : automatic
        badgeMode = mode
        overlay.enableKeyboardNavigation()
        let anchor = target.anchor(relativeRange: nil)
        let rect = anchor ?? fallbackRect()
        fallbackAnchor = anchor == nil ? rect : nil
        lastRect = rect
        begin(source: target.text, mode: mode, rect: rect)
    }

    func begin(source: String, mode: WritingMode, rect: CGRect, snapshot: StyleProfile? = nil) {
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
        func show(_ output: String?, _ failure: SuggestionFailure?) {
            guard valid() else { return }
            if output != nil || failure != nil { popup.finish(ticket, success: output != nil) }
            var apply: (() -> Bool)?
            if let owner, let output, output != source, owner.canApply {
                apply = { [weak self] in
                    guard let self, valid(), self.popup.beginApply(ticket) else { return false }
                    let success = owner.apply(output, excluding: self.excluded)
                    self.editor.stop()
                    self.dismissCard(at: self.editor.capture(excluding: self.excluded))
                    if !success { NSSound.beep() }
                    return true
                }
            }
            let editorTabAvailable = apply.map { editorTab.arm(accept: $0) } ?? false
            overlay.card(source: source, mode: mode, styleName: style.name, at: lastRect ?? rect, output: output, failure: failure,
                         settingsHint: "설정의 AI 연결에서 인증 방식과 모델을 확인하세요.", configure: { [weak self] in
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
                self.begin(source: source, mode: next, rect: self.lastRect ?? rect, snapshot: style)
            })
        }
        session.cancel()
        show(nil, nil)
        let provider: SuggestionProvider
        do {
            switch defaults.string(forKey: "provider") {
            case "examples": provider = exampleProvider
            case "openai":
                guard let url = defaults.string(forKey: "openAIBaseURL"), let model = defaults.string(forKey: "openAIModel"),
                      let key = try openAIKey(url) else { throw SuggestionFailure.configuration }
                provider = try OpenAICompatible(baseURL: url, model: model, key: key)
            case "keychain":
                guard let model = defaults.string(forKey: "model"), let key = Secret.read() else {
                    throw SuggestionFailure.configuration
                }
                provider = try Claude(model: model, key: key)
            default:
                if let environment = try Claude.fromEnvironment() { provider = environment }
                else if defaults.string(forKey: "provider") == "environment" {
                    throw SuggestionFailure.configuration
                } else { provider = Examples() }
            }
        } catch { show(nil, (error as? SuggestionFailure) ?? .invalidReply); return }
        session.start(source, mode: mode, style: style, provider: provider) { result in
            switch result {
            case .success(let output): show(output, nil)
            case .failure(let error): show(nil, (error as? SuggestionFailure) ?? .invalidReply)
            }
        }
    }

    @objc func manual() {
        guard !paused else { return }
        reset()
        modal = true
        let field = NSTextField(string: "")
        field.placeholderString = "예제: She have sent the report."
        let accepted = prompt("확인할 문장", fields: [field], button: "제안 보기")
        modal = false
        let source = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if accepted && !source.isEmpty {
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
        window.title = "Light Grammar 설정"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SettingsView(initial: initial, chooseApp: AppSelection.choose, appName: AppSelection.name, permission: { request in
            request ? AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) : AXIsProcessTrusted()
        }, models: { url, entered in
            guard let key = entered.isEmpty ? try self.openAIKey(url) : entered else { throw SuggestionFailure.configuration }
            return try await OpenAICompatible.models(baseURL: url, key: key)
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
        Secret.read(service: try openAIService(url)) ?? OpenAICompatible.environmentKey(for: url)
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
                guard Secret.read(service: service) != nil || (openAI && OpenAICompatible.environmentKey(for: url) != nil) else { return "이 연결에 사용할 API 키를 입력하세요." }
            } else {
                guard key.rangeOfCharacter(from: .newlines) == nil, Secret.save(key, service: service) else {
                    return "키를 저장할 수 없습니다. 입력값과 키체인 접근을 확인하세요."
                }
            }
            defaults.set(model, forKey: openAI ? "openAIModel" : "model")
            if openAI { defaults.set(url, forKey: "openAIBaseURL") }
        }
        do { try styles.save(draft.styles) } catch { return "문체 설정을 저장할 수 없습니다." }
        defaults.set(draft.mode.rawValue, forKey: "provider")
        defaults.set(draft.excluded.sorted(), forKey: "excluded")
        reset()
        return nil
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
    let delegate = App(editor: EditorMonitor())
    application.delegate = delegate
    withExtendedLifetime(delegate) { application.run() }
}
