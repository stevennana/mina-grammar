import AppKit
import SwiftUI
import Domain
import Application
import MacIntegration
import Presentation

@MainActor final class SelectionController: NSObject, NSWindowDelegate {
    unowned let app: App
    private var task: Task<Void, Never>?
    private var generation = UUID()
    private let dismissal = EditorDismissal()
    private var window: NSPanel?
    private var captured: CapturedSelection?
    private var host: NSRunningApplication?
    private var style = StyleProfile.original
    private var state = SelectionPreviewState()
    var visible: Bool { window != nil }
    init(_ app: App) { self.app = app }

    func start() {
        EditorTestEvent.selectionInvoked.emit()
        let source = NSWorkspace.shared.frontmostApplication
        close()
        guard !app.paused, app.suspended.isEmpty, let source, let id = source.bundleIdentifier,
              id != Bundle.main.bundleIdentifier, !app.excluded.contains(id) else { return }
        app.reset()
        host = source
        style = app.styles.load().resolve(appID: id)
        let ticket = generation
        task = Task {
            do {
                let outcome = try await SelectionCapture.capture(host: source, excluded: app.excluded)
                guard ticket == generation, !app.paused, app.suspended.isEmpty, !app.excluded.contains(id) else { return }
                if case .blocked = outcome { EditorTestEvent.selectionBlocked.emit(); return }
                load(outcome)
                present()
            } catch {
                guard ticket == generation else { return }
                state.message = "The selection could not be captured. Try a smaller selection."
                present()
            }
        }
    }

    private func load(_ outcome: SelectionCapture.Outcome) {
        if case .captured(let value) = outcome {
            captured = value
            state.update(SelectionDraft(value.document, editableLayout: value.editableLayout))
            state.insertAvailable = value.target != nil && host?.bundleIdentifier.map { app.appPolicy.allowed(for: $0).insert } == true
            state.message = value.document.hasProse ? "" : "This selection contains only protected content."
        } else { state.message = "No verified selection was captured." }
    }

    private func present() {
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 570, height: 470),
                            styleMask: [.titled,.resizable,.closable,.nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Edit selection"
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: SelectionPreview(state: state, paste: { [weak self] in
            guard let self else { return }
            do { self.load(try SelectionCapture.readClipboard()) }
            catch { self.state.message = "Cannot preview these clipboard contents." }
        }, pasteText: { [weak self] in
            let text = SelectionCapture.plainDraftPaste()
            if text == nil { self?.state.message = "Use the selection shortcut on rich content to preserve its code and objects." }
            return text
        }, request: { [weak self] in self?.submit($0) }, copy: { [weak self] in
            guard let self, let result = self.outputParts else { return }
            if self.captured?.copyResult(result) == true { self.close() }
            else { self.state.message = "Could not copy the complete result." }
        }, insert: { [weak self] in self?.insert() }, close: { [weak self] in self?.close() }))
        dismissal.start(dismissOnMouseDown: false) { [weak self] in self?.close() }
        window = panel
        panel.center()
        panel.orderFrontRegardless()
    }

    private func submit(_ mode: WritingMode) {
        guard let draft = state.draft, !state.busy else { return }
        let ticket = generation
        state.busy = true
        state.message = ""
        task = Task {
            defer { if ticket == generation { state.busy = false } }
            do {
                let doc = try draft.projection()
                guard doc.hasProse else { state.message = "No editable prose to send."; return }
                let request = try SuggestionRequest(selection: doc, mode: mode, style: style)
                var kind: DiagnosticProvider = .examples
                let provider = try app.resolveProvider(kind: &kind)
                EditorTestEvent.request.emit()
                let response = try await provider.suggest(request)
                guard ticket == generation else { return }
                state.document = doc
                state.result = try doc.restore(response)
            } catch {
                guard ticket == generation else { return }
                if let failure = error as? SelectionDocument.Failure {
                    state.message = failure == .invalidResponse ? "The response did not preserve the selection structure." : "Try a smaller selection."
                } else { state.message = ReportedFailure(error).failure.message }
            }
        }
    }

    func checkOwner() {
        guard visible, state.insertAvailable,
              let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        guard front == host, let owner = captured?.target, let now = app.editor.capture(excluding: app.excluded),
              owner.matches(now) else { state.insertAvailable = false; return }
    }

    private var outputParts: [String]? {
        guard let draft = state.draft, let document = state.document, let result = state.result else { return nil }
        return try? draft.restoredParts(document: document, result: result)
    }

    private func insert() {
        checkOwner()
        guard state.insertAvailable, !state.busy, let owner = captured?.target, let host,
              let result = outputParts, app.appPolicy.allowed(for: owner.sourceAppID).insert else { return }
        let ticket = generation
        state.insertAvailable = false
        state.busy = true
        window?.orderOut(nil)
        _ = host.activate(options: [])
        task = Task {
            await Task.yield()
            guard generation == ticket else { return }
            let outcome = await owner.apply(result.joined(), excluding: app.excluded)
            guard generation == ticket else { return }
            if outcome == .success { close() }
            else {
                state.busy = false
                state.message = "Could not confirm the replacement. Check your editor before copying."
                window?.orderFrontRegardless()
            }
        }
    }

    func close() {
        dismissal.stop()
        let previous = window
        window = nil
        previous?.delegate = nil
        previous?.close()
        generation = UUID()
        task?.cancel()
        task = nil
        captured = nil
        host = nil
        state = SelectionPreviewState()
    }
    func windowWillClose(_ notification: Notification) { window = nil; close() }
}
