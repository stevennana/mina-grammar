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
    var status: NSStatusItem!
    var timer: Timer?
    var tracked: (any EditorTarget)?
    var settled = Date()
    var badgeMode: WritingMode?
    var issue: NSRange?
    var lastRect: CGRect?
    var manualPosition = false
    var showingCard = false
    var dismissed = false
    var modal = false
    var paused = false
    var excluded: Set<String> { Set(defaults.stringArray(forKey: "excluded") ?? []) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "Aa"
        status.button?.toolTip = "Light Grammar"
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

    func reset() {
        session.cancel()
        overlay.hide()
        tracked = nil
        showingCard = false
        manualPosition = false
        dismissed = false
        badgeMode = nil
        lastRect = nil
        issue = nil
    }

    func tick() {
        guard !modal, !paused else { return }
        // A manually entered source is independent of the frontmost editor.
        if showingCard && tracked == nil { return }
        guard let now = editor.snapshot(excluding: excluded) else {
            if tracked != nil { reset() }
            return
        }
        guard let old = tracked, old.matches(now) else {
            reset()
            tracked = now
            settled = Date()
            return
        }
        guard !dismissed, Date().timeIntervalSince(settled) >= 0.5 else { return }
        if badgeMode == nil {
            let automatic = WritingMode.automatic(now.text)
            if automatic == .correct { issue = LocalGrammarChecker.issue(in: now.text) }
            if automatic == .translate || issue != nil { badgeMode = automatic }
            else if now.selected { badgeMode = .refine }
            else { dismissed = true; return }
        }
        guard let mode = badgeMode else { return }
        if showingCard && manualPosition { return }
        let field = now.fieldFrame
        let rect = now.anchor(relativeRange: issue) ?? field.map { CGRect(x: $0.maxX - 1, y: $0.maxY - 1, width: 1, height: 1) }
        guard let rect, field?.intersects(rect) != false, NSScreen.screens.contains(where: { $0.frame.intersects(rect) }) else {
            if showingCard { session.cancel(); showingCard = false }
            overlay.hide()
            lastRect = nil
            return
        }
        guard rect != lastRect else { return }
        if showingCard { session.cancel(); showingCard = false }
        lastRect = rect
        overlay.badge(mode: mode, at: rect) { [weak self] in self?.begin(source: now.text, mode: mode, rect: rect) }
    }

    func fallbackRect() -> CGRect { CGRect(origin: NSEvent.mouseLocation, size: CGSize(width: 1, height: 1)) }

    @objc func current() {
        guard !paused else { return }
        guard let target = editor.capture(excluding: excluded) else { manual(); return }
        reset()
        tracked = target
        let mode = WritingMode.automatic(target.text)
        badgeMode = mode
        let rect = target.anchor(relativeRange: nil) ?? fallbackRect()
        lastRect = rect
        manualPosition = true
        begin(source: target.text, mode: mode, rect: rect)
    }

    func begin(source: String, mode: WritingMode, rect: CGRect) {
        if let target = tracked {
            guard let now = editor.capture(excluding: excluded), target.matches(now) else { reset(); return }
        }
        showingCard = true
        dismissed = false
        let close: () -> Void = { [weak self] in
            guard let self else { return }
            let old = self.tracked
            self.reset()
            self.dismissed = true
            self.tracked = old
        }
        func show(_ output: String?, _ message: String?) {
            let target = tracked
            var apply: (() -> Void)?
            if let target, let output, target.canApply {
                apply = { [weak self] in
                    guard let self, self.showingCard else { return }
                    if target.apply(output, excluding: self.excluded) { close() }
                    else { close(); NSSound.beep() }
                }
            }
            overlay.card(source: source, mode: mode, at: rect, output: output, message: message, copy: {
                if let output { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(output, forType: .string); close() }
            }, apply: apply, close: close, request: { [weak self] in self?.begin(source: source, mode: $0, rect: rect) })
        }
        session.cancel()
        show(nil, nil)
        let provider: SuggestionProvider
        do {
            switch defaults.string(forKey: "provider") {
            case "examples": provider = Examples()
            case "keychain":
                guard let model = defaults.string(forKey: "model"), let key = Secret.read() else {
                    throw ProviderFailure("메뉴에서 Claude 연결을 설정하세요.")
                }
                provider = try Claude(model: model, key: key)
            default:
                if let environment = try Claude.fromEnvironment() { provider = environment }
                else if defaults.string(forKey: "provider") == "environment" {
                    throw ProviderFailure("환경 변수를 export한 터미널에서 앱 실행 파일을 시작하세요.")
                } else { provider = Examples() }
            }
        } catch { show(nil, error.localizedDescription); return }
        session.start(source, mode: mode, provider: provider) { [self] result in
            if let target = tracked {
                guard let now = editor.capture(excluding: excluded), target.matches(now) else { reset(); return }
            }
            switch result {
            case .success(let output): show(output, nil)
            case .failure(let error): show(nil, error.localizedDescription)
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
        if accepted && !source.isEmpty { begin(source: source, mode: WritingMode.automatic(source), rect: fallbackRect()) }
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
