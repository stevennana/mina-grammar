import AppKit
import ApplicationServices
import Application
import Domain
import Presentation
import MacIntegration
import AIIntegration

@MainActor final class App: NSObject, NSApplicationDelegate {
    let overlay = Overlay()
    let editor: any EditorAccess

    init(editor: any EditorAccess) { self.editor = editor }
    let session = SuggestionSession()
    let defaults = UserDefaults.standard
    lazy var exampleProvider = Examples(delayMilliseconds: defaults.integer(forKey: "exampleDelayMS"),
                                 failFirst: defaults.bool(forKey: "exampleFailFirst"))
    var status: NSStatusItem!
    var timer: Timer?
    let popup = PopupSession()
    let dismissal = CardDismissal()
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
            ("Claude 연결…", #selector(settings)), ("환경 변수 연결", #selector(environmentMode)), ("로컬 예제 모드", #selector(examples)),
            ("손쉬운 사용 권한 요청", #selector(permission)), ("현재 앱 제외 / 해제", #selector(toggleApp)),
            ("일시정지", #selector(pause(_:))), ("종료", #selector(quit))
        ] {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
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
        if CommandLine.arguments.contains("--compose") {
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

    func begin(source: String, mode: WritingMode, rect: CGRect) {
        if let target = tracked {
            guard let now = editor.capture(excluding: excluded), target.matches(now) else { reset(); return }
        }
        let owner = tracked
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
            var apply: (() -> Void)?
            if let owner, let output, owner.canApply {
                apply = { [weak self] in
                    guard let self, valid(), self.popup.beginApply(ticket) else { return }
                    let success = owner.apply(output, excluding: self.excluded)
                    self.editor.stop()
                    self.dismissCard(at: self.editor.capture(excluding: self.excluded))
                    if !success { NSSound.beep() }
                }
            }
            let keychain = defaults.string(forKey: "provider") == "keychain"
            let hint = keychain ? "키체인에 저장할 모델과 키를 입력하세요." :
                "셸의 ANTHROPIC_API_KEY, ANTHROPIC_MODEL, ANTHROPIC_BASE_URL을 확인하고 앱을 다시 실행하세요."
            overlay.card(source: source, mode: mode, at: lastRect ?? rect, output: output, failure: failure,
                         settingsHint: hint, configure: keychain ? { [weak self] in if valid() { self?.settings() } } : nil, copy: {
                if let output, valid() {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(output, forType: .string)
                    close()
                }
            }, apply: apply, close: close, request: { [weak self] next in
                guard let self, valid() else { return }
                if case .retry(let date) = failure?.recovery, let date, Date() < date { return }
                self.begin(source: source, mode: next, rect: self.lastRect ?? rect)
            })
        }
        session.cancel()
        show(nil, nil)
        let provider: SuggestionProvider
        do {
            switch defaults.string(forKey: "provider") {
            case "examples": provider = exampleProvider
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
        session.start(source, mode: mode, provider: provider) { result in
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
        modal = true
        defer { modal = false }
        let model = NSTextField(string: defaults.string(forKey: "model") ?? "")
        model.placeholderString = "Anthropic 모델 ID"
        let key = NSSecureTextField(string: "")
        key.placeholderString = "Anthropic API 키"
        if prompt("Claude 연결 · api.anthropic.com", fields: [model, key], button: "저장") {
            guard !model.stringValue.isEmpty, !key.stringValue.isEmpty, Secret.save(key.stringValue) else {
                let alert = NSAlert(); alert.messageText = "모델과 키를 입력하고 키체인 접근을 확인하세요."; alert.runModal(); return
            }
            defaults.set(model.stringValue, forKey: "model")
            defaults.set("keychain", forKey: "provider")
        }
    }

    @objc func environmentMode() { reset(); defaults.set("environment", forKey: "provider") }
    @objc func examples() { reset(); defaults.set("examples", forKey: "provider") }
    @objc func permission() { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
    @objc func toggleApp() {
        guard let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return }
        var apps = excluded
        if apps.contains(id) { apps.remove(id) } else { apps.insert(id) }
        defaults.set(Array(apps), forKey: "excluded")
        reset()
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
