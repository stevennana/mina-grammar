import Domain
import Application
import AppKit
import SwiftUI

public struct ConnectionPreferences {
    public enum Mode: String, CaseIterable {
        case automatic, openai, keychain, environment, examples
        var title: String {
            switch self {
            case .automatic: return "Automatic (environment or examples)"
            case .openai: return "OpenAI-compatible API"
            case .keychain: return "Claude API"
            case .environment: return "Claude environment variables"
            case .examples: return "Local examples"
            }
        }
    }
    public var mode: Mode
    public var baseURL: String
    public var openAIModel: String
    public var claudeModel: String
    public var styles = StylePreferences()
    public var excluded: Set<String>
    public init(mode: Mode, baseURL: String, openAIModel: String, claudeModel: String, excluded: Set<String>) {
        self.mode = mode; self.baseURL = baseURL; self.openAIModel = openAIModel
        self.claudeModel = claudeModel; self.excluded = excluded
    }
}

public struct SettingsView: View {
    @State private var draft: ConnectionPreferences
    @State private var apiKey = ""
    @State private var error: String?
    @State private var trusted: Bool
    @State private var catalog: [String] = []
    @State private var lookup: UUID?
    @State private var pickingModel = false
    @State private var search = ""
    private let diagnostics: Diagnostics
    private let export: (DiagnosticScope) -> Void
    private let models: (String, String) async throws -> [String]
    private let chooseApp: () -> String?
    private let appName: (String) -> String
    private let permission: (Bool) -> Bool
    private let save: (ConnectionPreferences, String) -> String?
    private let close: () -> Void
    public init(initial: ConnectionPreferences, diagnostics: Diagnostics, export: @escaping (DiagnosticScope) -> Void, chooseApp: @escaping () -> String?, appName: @escaping (String) -> String, permission: @escaping (Bool) -> Bool,
                models: @escaping (String, String) async throws -> [String],
                save: @escaping (ConnectionPreferences, String) -> String?, close: @escaping () -> Void) {
        _draft = State(initialValue: initial)
        _trusted = State(initialValue: permission(false))
        self.diagnostics = diagnostics
        self.export = export
        self.chooseApp = chooseApp
        self.appName = appName
        self.models = models
        self.permission = permission; self.save = save; self.close = close
    }
    public var body: some View {
        VStack(alignment: .leading) {
            TabView {
                Form {
                    Picker("Connection", selection: $draft.mode) {
                        ForEach(ConnectionPreferences.Mode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .onChange(of: draft.mode) { _ in apiKey = ""; error = nil }
                    if draft.mode == .openai {
                        TextField("Base URL", text: $draft.baseURL, prompt: Text("https://api.openai.com/v1"))
                        HStack {
                            TextField("Model ID", text: $draft.openAIModel)
                            Button(lookup == nil ? "Models…" : "Loading…") {
                                if catalog.isEmpty { lookup = UUID() } else { pickingModel = true }
                            }.disabled(lookup != nil)
                            .popover(isPresented: $pickingModel) {
                                VStack {
                                    TextField("Search models", text: $search)
                                    List(catalog.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) }, id: \.self) { id in
                                        Button(id) { draft.openAIModel = id; pickingModel = false }
                                            .buttonStyle(.plain)
                                    }
                                    HStack {
                                        Text("\(catalog.count) models").foregroundStyle(.secondary)
                                        Spacer()
                                        Button("Refresh") { pickingModel = false; lookup = UUID() }
                                    }
                                }.padding().frame(width: 360, height: 320)
                            }
                        }
                    } else if draft.mode == .keychain {
                        TextField("Model ID", text: $draft.claudeModel)
                    }
                    if draft.mode == .openai || draft.mode == .keychain {
                        SecureField("API key", text: $apiKey, prompt: Text(draft.mode == .openai ? "Use saved key or TOKEN for this endpoint" : "Leave blank to keep the saved key"))
                    } else if draft.mode != .examples {
                        Text("Launch from a terminal to use ANTHROPIC_API_KEY and ANTHROPIC_BASE_URL.").foregroundStyle(.secondary)
                    }
                }.formStyle(.grouped).tabItem { Label("AI Connection", systemImage: "network") }
                StyleSettings(styles: $draft.styles, chooseApp: chooseApp, appName: appName).tabItem { Label("Style", systemImage: "text.quote") }
                Form {
                    HStack {
                        Text("Accessibility")
                        Spacer()
                        if trusted { Text("Allowed").foregroundStyle(.secondary) }
                        else { Button("Request permission") { trusted = permission(true) } }
                    }
                    Section("Excluded apps") {
                        ForEach(draft.excluded.sorted(), id: \.self) { id in
                            HStack { Text(id); Spacer(); Button("Remove") { draft.excluded.remove(id) } }
                        }
                        Button("Add app…") {
                            if let id = chooseApp() {
                                draft.excluded.insert(id)
                            }
                        }
                    }
                }.formStyle(.grouped).tabItem { Label("Editor", systemImage: "text.cursor") }
                DiagnosticsView(diagnostics: diagnostics, export: export).tabItem { Label("Diagnostics", systemImage: "stethoscope") }
            }
            if let error { Text(error).foregroundStyle(.red).padding(.horizontal) }
            HStack {
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Save") {
                    error = save(draft, apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                    if error == nil { close() }
                }.keyboardShortcut(.defaultAction)
            }.padding([.horizontal, .bottom])
        }
        .task(id: lookup) {
            guard let ticket = lookup else { return }
            do {
                let ids = try await models(draft.baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                                           apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                guard !Task.isCancelled, lookup == ticket else { return }
                catalog = ids
                error = ids.isEmpty ? "No models returned. Enter a model ID manually." : nil
                search = ""
                pickingModel = !ids.isEmpty
            } catch let failure {
                guard !Task.isCancelled, lookup == ticket else { return }
                error = ReportedFailure(failure).failure.message
            }
            lookup = nil
        }
        .onChange(of: draft.baseURL) { _ in clearCatalog() }
        .onChange(of: apiKey) { _ in clearCatalog() }
        .onChange(of: draft.mode) { _ in clearCatalog() }
        .frame(minWidth: 490, minHeight: 340)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in trusted = permission(false) }
    }

    private func clearCatalog() {
        lookup = nil
        catalog = []
        pickingModel = false
        error = nil
    }
}
