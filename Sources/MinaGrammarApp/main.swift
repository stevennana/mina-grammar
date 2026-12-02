import AppKit
import SwiftUI
import ApplicationServices
import Application
import Domain
import Presentation
import MacIntegration
import AIIntegration

@MainActor final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let displayName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Mina Grammar"
    let developerMode = CommandLine.arguments.contains("--dev-mode")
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
    private let accessibilityItem = NSMenuItem()
    var timer: Timer?
    let popup = PopupSession()
    let dismissal = CardDismissal()
    lazy var selectionEditor = SelectionController(self)
    lazy var selectionShortcut = SelectionShortcut { [weak self] in self?.selectionEditor.start() }
    var shortcutChoice: String { defaults.string(forKey: "selectionShortcut") ?? "Control–Option–G" }
    var shortcutRegistered = false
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
    let loginItem = LoginItem()
    let policyStore = LocalAppPolicies()
    lazy var appPolicy = policyStore.load()
    lazy var discovered = policyStore.discoveredApps()
    var excluded: Set<String> { appPolicy.excluded }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Bundle.main.bundleURL.pathExtension == "app", !developerMode, !PopupTiming.enabled,
           !CommandLine.arguments.contains("--editor-e2e") {
            do { try loginItem.applyFirstLaunchDefault() }
            catch { diagnostics.record(DiagnosticEvent(.settings, code: .settings, osCode: (error as NSError).code)) }
        }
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
        // Accessory apps have no default Edit menu to route standard text-field shortcuts.
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        appItem.submenu = NSMenu()
        let edit = NSMenu(title: "Edit")
        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        editItem.submenu = edit
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = mainMenu
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let icon = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: displayName)
        icon?.isTemplate = true
        status.button?.image = icon
        status.button?.toolTip = interrupted ? displayName + " · The previous session may have ended unexpectedly. See Settings → Diagnostics." : displayName
        status.button?.setAccessibilityLabel(displayName + " writing menu")
        let menu = NSMenu()
        menu.delegate = self
        accessibilityItem.title = "Set Up Accessibility…"
        accessibilityItem.target = self
        accessibilityItem.action = #selector(settings)
        menu.addItem(accessibilityItem)
        menuWillOpen(menu)
        if developerMode {
            menu.addItem(withTitle: "Check current sentence", action: #selector(current), keyEquivalent: "").target = self
            menu.addItem(withTitle: "Compose…", action: #selector(manual), keyEquivalent: "").target = self
        }
        for (title, action) in [
            ("Pause", #selector(pause(_:))), ("Settings…", #selector(settings)), ("Quit", #selector(quit))
        ] {
            if action == #selector(settings) { menu.addItem(.separator()) }
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: action == #selector(settings) ? "," : "")
            item.target = self
        }
        shortcutRegistered = selectionShortcut.configure(shortcutChoice)
        if shortcutRegistered && shortcutChoice != "Off" { EditorTestEvent.selectionShortcutReady.emit() }
        status.menu = menu
        editor.onEdit = { [weak self] in self?.editorDidChange() }
        let center = NSWorkspace.shared.notificationCenter
        discovered.observe(Set(NSWorkspace.shared.runningApplications.compactMap(LocalAppPolicies.discoverableID)))
        center.addObserver(self, selector: #selector(activated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(contextChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(availability(_:)), name: name, object: nil)
        }
        let distributed = DistributedNotificationCenter.default()
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            distributed.addObserver(self, selector: #selector(availability(_:)), name: Notification.Name(name), object: nil)
        }
        schedule()
        let showGuide = !editor.hasPermission && !defaults.bool(forKey: "accessibilityGuideShown")
        if showGuide { defaults.set(true, forKey: "accessibilityGuideShown") }
        if showGuide || needsConnectionSetup || CommandLine.arguments.contains("--settings") { DispatchQueue.main.async { self.settings() } }
        else if developerMode && CommandLine.arguments.contains("--compose") {
            DispatchQueue.main.async { self.manual() }
        }
    }

    private var needsConnectionSetup: Bool {
        guard !CommandLine.arguments.contains("--editor-e2e"), !PopupTiming.enabled else { return false }
        return ConnectionPreferences.Mode(rawValue: defaults.string(forKey: "provider") ?? "") == nil
    }

    func menuWillOpen(_ menu: NSMenu) {
        accessibilityItem.isHidden = editor.hasPermission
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

    @objc func activated(_ note: Notification) {
        if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
           let id = LocalAppPolicies.discoverableID(app) { discovered.observe([id]) }
        selectionEditor.checkOwner()
        contextChanged()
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
        if !suspended.isEmpty { selectionEditor.close() }
        if suspended.isEmpty { schedule() }
        else { timer?.invalidate(); timer = nil }
    }

    func editorDidChange() {
        if selectionEditor.visible { selectionEditor.checkOwner(); return }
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
        if selectionEditor.visible { selectionEditor.checkOwner(); return }
        guard !modal, !paused, suspended.isEmpty, popup.phase != .applying else { return }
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
        let placement = EditorPlacement.resolve(for: now, manual: fallbackAnchor)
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

    private func unavailableSentence(_ detail: String) {
        reset()
        let alert = NSAlert()
        alert.messageText = "No sentence available"
        alert.informativeText = detail
        alert.addButton(withTitle: "Close")
        alert.runModal()
    }

    @objc func current() {
        guard developerMode, !paused, suspended.isEmpty else { return }
        guard let target = editor.capture(excluding: excluded) else {
            unavailableSentence(editor.hasPermission
                ? "Place the cursor in a readable, non-excluded editor field and try again."
                : "Allow Accessibility access under Settings → Editor.")
            return
        }
        reset()
        let actions = appPolicy.allowed(for: target.sourceAppID)
        guard actions.copy || actions.insert else {
            unavailableSentence("The configured actions are unavailable for this field. Check Settings → Editor.")
            return
        }
        popup.track(target)
        let automatic = WritingMode.automatic(target.text)
        if automatic == .correct { issue = LocalGrammarChecker.issue(in: target.text) }
        let mode: WritingMode = automatic == .correct && issue == nil && target.selected ? .refine : automatic
        badgeMode = mode
        overlay.enableKeyboardNavigation()
        guard let placement = EditorPlacement.resolve(for: target, manual: fallbackRect()) else { return }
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
            let actions = owner.map { appPolicy.allowed(for: $0.sourceAppID) } ?? (copy: true, insert: false)
            if let owner, let output, output != source, actions.insert {
                apply = { [weak self] in
                    guard let self, valid(), self.appPolicy.allowed(for: owner.sourceAppID).insert, self.popup.beginApply(ticket) else { return false }
                    let writeAttempt = DiagnosticAttempt()
                    EditorTestEvent.apply.emit()
                    self.overlay.hide()
                    self.editorTab.disarm()
                    Task { @MainActor in
                        guard self.popup.ownsApply(ticket), self.appPolicy.allowed(for: owner.sourceAppID).insert else { return }
                        let result = await owner.apply(output, excluding: self.excluded)
                        (result == .success ? EditorTestEvent.writeConfirmed : .writeUnconfirmed).emit()
                        if self.popup.ownsApply(ticket) {
                            self.editor.stop()
                            self.dismissCard(at: self.editor.capture(excluding: self.excluded))
                        }
                        self.reportApply(result, attempt: writeAttempt, owner: owner, mode: mode, editorCategory: category)
                    }
                    return true
                }
            }
            let excludeApp: (() -> Void)? = owner.map { target in
                { [weak self] in
                    guard let self, self.popup.accepts(ticket) else { return }
                    let id = target.sourceAppID
                    self.appPolicy.select(.exclude, for: id)
                    self.policyStore.save(self.appPolicy)
                    self.reset()
                    self.editor.stop()
                    self.discovered.observe([id])
                    self.discovered.popupExclusions.send(id)
                }
            }
            let editorTabAvailable = apply.map { editorTab.arm(accept: $0) } ?? false
            overlay.card(source: source, mode: mode, styleName: style.name, at: lastRect ?? rect, output: output, failure: failure,
                         incident: incident, export: exportDiagnostics, excludeApp: excludeApp, settingsHint: "Check your credentials and model under Settings → AI Connection.", configure: { [weak self] in
                             if valid() { self?.settings() }
                         }, copy: actions.copy ? {
                if let output, valid() {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(output, forType: .string)
                    close()
                }
            } : nil, apply: apply, editorTabAvailable: editorTabAvailable, close: close, request: { [weak self] next in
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
            provider = try resolveProvider(kind: &providerKind)
        } catch { show(nil, ReportedFailure(error)); return }
        session.start(source, mode: mode, style: style, provider: provider) { result in
            switch result {
            case .success(let output): show(output, nil)
            case .failure(let error): show(nil, ReportedFailure(error))
            }
        }
    }

    func resolveProvider(kind providerKind: inout DiagnosticProvider) throws -> any SuggestionProvider {
        let provider: any SuggestionProvider
        switch defaults.string(forKey: "provider") {
        case "examples" where defaults.volatileDomain(forName: UserDefaults.argumentDomain)["provider"] as? String == "examples": provider = exampleProvider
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
        case "environment":
            providerKind = .claude
            guard let claude = try Claude.fromEnvironment(
                keyName: defaults.string(forKey: "claudeKeyVariable") ?? "ANTHROPIC_API_KEY",
                baseName: defaults.string(forKey: "claudeBaseVariable") ?? "ANTHROPIC_BASE_URL",
                modelName: defaults.string(forKey: "claudeModelVariable") ?? "ANTHROPIC_MODEL"
            ) else { throw SuggestionFailure.configuration }
            provider = claude
        case "automatic":
            providerKind = .claude
            if let claude = try Claude.fromEnvironment() { provider = claude }
            else {
                providerKind = .openAICompatible
                let env = ProcessInfo.processInfo.environment
                guard let base = env["LLM_BASE"], let key = env["TOKEN"], let model = env["MODEL"] else {
                    throw SuggestionFailure.configuration
                }
                provider = try OpenAICompatible(baseURL: base, model: model, key: key)
            }
        default: throw SuggestionFailure.configuration
        }
        return provider
    }

    @objc func manual() {
        guard developerMode, !paused, suspended.isEmpty else { return }
        reset()
        modal = true
        let field = NSTextField(string: "")
        field.placeholderString = "Example: She have sent the report."
        let accepted = prompt("Text to check", fields: [field], button: "Get suggestion")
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
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = fields.first
        return alert.runModal() == .alertFirstButtonReturn
    }

    @objc func settings() {
        selectionEditor.close()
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
            claudeModel: defaults.string(forKey: "model") ?? "", policy: appPolicy)
        initial.keyVariable = defaults.string(forKey: "claudeKeyVariable") ?? initial.keyVariable
        initial.baseVariable = defaults.string(forKey: "claudeBaseVariable") ?? initial.baseVariable
        initial.modelVariable = defaults.string(forKey: "claudeModelVariable") ?? initial.modelVariable
        initial.shortcut = shortcutChoice
        initial.shortcutConflict = !shortcutRegistered
        initial.styles = styles.load()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 650, height: 580),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.delegate = self
        window.title = displayName + " Settings"
        window.isReleasedWhenClosed = false
        var names: [String: String] = [:]
        window.contentView = NSHostingView(rootView: SettingsView(initial: initial, setupConnection: needsConnectionSetup, displayName: displayName, loginStatus: { self.loginItem.status }, openLoginItems: loginItem.openSystemSettings, discovered: discovered, diagnostics: diagnostics, export: exportDiagnostics, chooseApp: AppSelection.choose, appName: { id in
            if let cached = names[id] { return cached }
            let name = AppSelection.name(id)
            names[id] = name
            return name
        }, permission: { self.editor.hasPermission }, openAccessibility: {
            if !NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) {
                _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            }
        }, models: { mode, url, entered in
            let attempt = DiagnosticAttempt()
            do {
                if mode == .keychain {
                    guard let key = entered.isEmpty ? try Secret.read() : entered else { throw SuggestionFailure.configuration }
                    return try await Claude.models(key: key)
                }
                guard let key = entered.isEmpty ? try self.openAIKey(url) : entered else { throw SuggestionFailure.configuration }
                return try await OpenAICompatible.models(baseURL: url, key: key)
            } catch {
                if !Task.isCancelled && !(error is CancellationError) {
                    let report = ReportedFailure(error)
                    self.diagnostics.record(DiagnosticEvent(.models, code: report.failure.diagnosticCode, attempt: attempt,
                        provider: mode == .keychain ? .claude : .openAICompatible, httpStatus: report.httpStatus, osCode: report.osCode))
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
        let previousShortcut = shortcutChoice
        let changingShortcut = draft.shortcut != previousShortcut || !shortcutRegistered
        var savedShortcut = false
        if changingShortcut {
            guard selectionShortcut.configure(draft.shortcut) else { return "Shortcut unavailable. Choose a different combination." }
            shortcutRegistered = true
        }
        defer {
            if changingShortcut && !savedShortcut { shortcutRegistered = selectionShortcut.configure(previousShortcut) }
        }
        let trim = CharacterSet.whitespacesAndNewlines
        let url = draft.baseURL.trimmingCharacters(in: trim)
        if draft.mode == .environment {
            let names = [draft.keyVariable, draft.baseVariable, draft.modelVariable]
            guard names.allSatisfy({ $0.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil }),
                  Set(names).count == names.count else { return "Enter three distinct environment variable names." }
        }
        let connectionChanged = draft.mode != initial.mode || draft.baseURL != initial.baseURL || draft.openAIModel != initial.openAIModel || draft.claudeModel != initial.claudeModel || !key.isEmpty
        if connectionChanged && (draft.mode == .openai || draft.mode == .keychain) {
            let openAI = draft.mode == .openai
            let model = (openAI ? draft.openAIModel : draft.claudeModel).trimmingCharacters(in: trim)
            guard !model.isEmpty else { return "Enter a model ID." }
            let service: String
            do { service = openAI ? try openAIService(url) : "LightGrammar.Claude" }
            catch { return "Enter an HTTPS base URL. Loopback servers may use HTTP." }
            if key.isEmpty {
                do {
                    guard try Secret.read(service: service) != nil || (openAI && OpenAICompatible.environmentKey(for: url) != nil) else {
                        return "Enter an API key for this connection."
                    }
                } catch {
                    diagnostics.record(DiagnosticEvent(.settings, code: .keychain, osCode: ReportedFailure(error).osCode))
                    return SuggestionFailure.keychain.message
                }
            } else {
                guard key.rangeOfCharacter(from: .newlines) == nil else { return "The key contains a line break." }
                do { try Secret.save(key, service: service) } catch {
                    diagnostics.record(DiagnosticEvent(.settings, code: .keychain, osCode: ReportedFailure(error).osCode))
                    return "Could not save the key. Check your entry and Keychain access."
                }
            }
            defaults.set(model, forKey: openAI ? "openAIModel" : "model")
            if openAI { defaults.set(url, forKey: "openAIBaseURL") }
        }
        do { try styles.save(draft.styles) } catch { diagnostics.record(DiagnosticEvent(.settings, code: .settings)); return "Could not save style settings." }
        if let enabled = draft.loginItemChange {
            do { try loginItem.setEnabled(enabled) }
            catch {
                diagnostics.record(DiagnosticEvent(.settings, code: .settings, osCode: (error as NSError).code))
                return "Could not update Open at login. Check Login Items in System Settings."
            }
        }
        if draft.mode == .environment {
            defaults.set(draft.keyVariable, forKey: "claudeKeyVariable")
            defaults.set(draft.baseVariable, forKey: "claudeBaseVariable")
            defaults.set(draft.modelVariable, forKey: "claudeModelVariable")
        }
        if changingShortcut { defaults.set(draft.shortcut, forKey: "selectionShortcut") }
        savedShortcut = true
        defaults.set(draft.mode.rawValue, forKey: "provider")
        appPolicy = draft.policy
        policyStore.save(appPolicy)
        discovered.observe(draft.addedAppIDs.union(appPolicy.overrides.keys).union(excluded))
        editor.stop()
        reset()
        return nil
    }

    private func reportApply(_ result: ApplyResult, attempt: DiagnosticAttempt, owner: any EditorTarget,
                             mode: WritingMode, editorCategory: DiagnosticEditor) {
        let code: DiagnosticCode
        let message: String
        switch result {
        case .success, .changed: return
        case .permission: code = .permission; message = "Check Accessibility permission in System Settings."
        case .writeFailed: code = .write; message = "Could not write to the editor. Check the input field."
        case .uncertain: code = .uncertain; message = "Could not confirm the change. Check the sentence in your editor."
        }
        let event = DiagnosticEvent(.apply, code: code, attempt: attempt, mode: mode, editor: editorCategory)
        diagnostics.record(event)
        guard let current = editor.capture(excluding: excluded), owner.ownsApplyFeedback(at: current) else {
            EditorTestEvent.staleFeedbackSkipped.emit()
            return
        }
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = event.summary
        alert.addButton(withTitle: "Close")
        alert.addButton(withTitle: "Export this incident…")
        if alert.runModal() == .alertSecondButtonReturn { exportDiagnostics(.operation(event.operationID)) }
    }

    private func exportDiagnostics(_ scope: DiagnosticScope) {
        let rows = diagnostics.snapshot(scope)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "MinaGrammar-diagnostics-" + Date().ISO8601Format().prefix(10) + ".jsonl"
        let range: String
        switch scope {
        case .operation: range = "Selected operation"
        case .day: range = "Last 24 hours"
        case .all: range = "All retained events"
        }
        panel.message = range + " · " + String(rows.count) + " records. Includes timestamps, versions, error codes and attempts."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try DiagnosticExport.data(rows).write(to: url, options: .atomic) }
        catch {
            let alert = NSAlert()
            alert.messageText = "Could not save the file. Choose another location."
            alert.runModal()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if defaults.integer(forKey: "diagnosticSessionPID") == Int(ProcessInfo.processInfo.processIdentifier) {
            defaults.set(false, forKey: "diagnosticSessionOpen")
        }
    }

    @objc func pause(_ item: NSMenuItem) {
        selectionEditor.close()
        paused.toggle()
        reset()
        timer?.invalidate()
        editor.stop()
        if !paused { schedule() }
        item.title = paused ? "Resume" : "Pause"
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
