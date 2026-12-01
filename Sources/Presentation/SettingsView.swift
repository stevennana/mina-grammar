import Domain
import Application
import AppKit
import SwiftUI

public struct ConnectionPreferences {
    public enum Mode: String, CaseIterable {
        case automatic, openai, keychain, environment, examples
        var title: String {
            switch self {
            case .automatic: return "자동 (환경 변수 또는 예제)"
            case .openai: return "OpenAI 호환 API"
            case .keychain: return "Claude API"
            case .environment: return "Claude 환경 변수"
            case .examples: return "로컬 예제"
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
                    Picker("연결 방식", selection: $draft.mode) {
                        ForEach(ConnectionPreferences.Mode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .onChange(of: draft.mode) { _ in apiKey = ""; error = nil }
                    if draft.mode == .openai {
                        TextField("Base URL", text: $draft.baseURL, prompt: Text("https://api.openai.com/v1"))
                        HStack {
                            TextField("모델 ID", text: $draft.openAIModel)
                            Button(lookup == nil ? "모델 목록…" : "조회 중…") {
                                if catalog.isEmpty { lookup = UUID() } else { pickingModel = true }
                            }.disabled(lookup != nil)
                            .popover(isPresented: $pickingModel) {
                                VStack {
                                    TextField("모델 검색", text: $search)
                                    List(catalog.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) }, id: \.self) { id in
                                        Button(id) { draft.openAIModel = id; pickingModel = false }
                                            .buttonStyle(.plain)
                                    }
                                    HStack {
                                        Text("모델 \(catalog.count)개").foregroundStyle(.secondary)
                                        Spacer()
                                        Button("새로고침") { pickingModel = false; lookup = UUID() }
                                    }
                                }.padding().frame(width: 360, height: 320)
                            }
                        }
                    } else if draft.mode == .keychain {
                        TextField("모델 ID", text: $draft.claudeModel)
                    }
                    if draft.mode == .openai || draft.mode == .keychain {
                        SecureField("API 키", text: $apiKey, prompt: Text(draft.mode == .openai ? "저장된 키 또는 같은 서버의 TOKEN 사용" : "저장된 키를 유지하려면 비워 두세요"))
                    } else if draft.mode != .examples {
                        Text("터미널에서 실행하면 ANTHROPIC_API_KEY와 ANTHROPIC_BASE_URL을 읽습니다.").foregroundStyle(.secondary)
                    }
                }.formStyle(.grouped).tabItem { Label("AI 연결", systemImage: "network") }
                StyleSettings(styles: $draft.styles, chooseApp: chooseApp, appName: appName).tabItem { Label("문체", systemImage: "text.quote") }
                Form {
                    HStack {
                        Text("손쉬운 사용")
                        Spacer()
                        if trusted { Text("허용됨").foregroundStyle(.secondary) }
                        else { Button("권한 요청") { trusted = permission(true) } }
                    }
                    Section("제외할 앱") {
                        ForEach(draft.excluded.sorted(), id: \.self) { id in
                            HStack { Text(id); Spacer(); Button("제거") { draft.excluded.remove(id) } }
                        }
                        Button("앱 추가…") {
                            if let id = chooseApp() {
                                draft.excluded.insert(id)
                            }
                        }
                    }
                }.formStyle(.grouped).tabItem { Label("편집기", systemImage: "text.cursor") }
                DiagnosticsView(diagnostics: diagnostics, export: export).tabItem { Label("진단", systemImage: "stethoscope") }
            }
            if let error { Text(error).foregroundStyle(.red).padding(.horizontal) }
            HStack {
                Spacer()
                Button("취소", action: close).keyboardShortcut(.cancelAction)
                Button("저장") {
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
                error = ids.isEmpty ? "서버가 반환한 모델이 없습니다. 모델 ID를 직접 입력하세요." : nil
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
