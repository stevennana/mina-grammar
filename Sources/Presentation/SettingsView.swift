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
    private let permission: (Bool) -> Bool
    private let save: (ConnectionPreferences, String) -> String?
    private let close: () -> Void
    public init(initial: ConnectionPreferences, permission: @escaping (Bool) -> Bool,
                save: @escaping (ConnectionPreferences, String) -> String?, close: @escaping () -> Void) {
        _draft = State(initialValue: initial)
        _trusted = State(initialValue: permission(false))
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
                        TextField("모델 ID", text: $draft.openAIModel)
                    } else if draft.mode == .keychain {
                        TextField("모델 ID", text: $draft.claudeModel)
                    }
                    if draft.mode == .openai || draft.mode == .keychain {
                        SecureField("API 키", text: $apiKey, prompt: Text("저장된 키를 유지하려면 비워 두세요"))
                    } else if draft.mode != .examples {
                        Text("터미널에서 실행하면 ANTHROPIC_API_KEY와 ANTHROPIC_BASE_URL을 읽습니다.").foregroundStyle(.secondary)
                    }
                }.formStyle(.grouped).tabItem { Label("AI 연결", systemImage: "network") }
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
                            let panel = NSOpenPanel()
                            panel.allowedContentTypes = [.applicationBundle]
                            panel.directoryURL = URL(fileURLWithPath: "/Applications")
                            if panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier {
                                draft.excluded.insert(id)
                            }
                        }
                    }
                }.formStyle(.grouped).tabItem { Label("편집기", systemImage: "text.cursor") }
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
        .frame(minWidth: 490, minHeight: 340)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in trusted = permission(false) }
    }
}
