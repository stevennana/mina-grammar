import Application
import Domain
import SwiftUI

struct StyleSettings: View {
    @Binding var styles: StylePreferences
    let chooseApp: () -> String?
    let appName: (String) -> String
    @State private var editing = StyleProfile.original.id
    @State private var previewMode = WritingMode.refine
    @State private var confirmDelete = false

    private var selected: StyleProfile { styles.profiles.first { $0.id == editing } ?? .original }

    var body: some View {
        Form {
            Section("적용할 문체") {
                Picker("전체 기본", selection: $styles.defaultID) { profiles }
                ForEach(styles.apps.keys.sorted(), id: \.self) { id in
                    HStack {
                        Picker(appName(id), selection: Binding(get: { styles.apps[id] ?? "" }, set: { styles.apps[id] = $0 })) {
                            Text("기본값 따르기 · " + styles.resolve(appID: nil).name).tag("")
                            profiles
                        }
                        Button { styles.apps.removeValue(forKey: id) } label: { Image(systemName: "minus.circle") }
                            .accessibilityLabel(appName(id) + " 지정 해제")
                    }
                }
                Button("앱별 문체 추가…") {
                    if let id = chooseApp(), styles.apps[id] == nil { styles.apps[id] = "" }
                }
            }
            Section("프로필 편집") {
                Picker("편집할 문체", selection: $editing) { profiles }
                HStack {
                    Button("새로 만들기") { add(name: "새 문체", body: "") }
                    Button("복제") { add(name: selected.name + " 복사본", body: selected.instruction) }
                    Button("삭제") { confirmDelete = true }.disabled(editing == StyleProfile.original.id)
                }
                if editing != StyleProfile.original.id, let index = styles.profiles.firstIndex(where: { $0.id == editing }) {
                    TextField("이름", text: $styles.profiles[index].name)
                    VStack(alignment: .leading) {
                        Text("AI 지시문")
                        TextEditor(text: $styles.profiles[index].instruction)
                            .accessibilityLabel("AI 지시문").frame(minHeight: 64)
                    }
                }
                DisclosureGroup("AI에 보낼 지시문 미리보기") {
                    Picker("작업", selection: $previewMode) {
                        ForEach(WritingMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Text(SuggestionRequest(text: "", mode: previewMode, style: selected).instruction)
                        .textSelection(.enabled)
                }
            }
        }.formStyle(.grouped)
        .alert("‘" + selected.name + "’ 문체를 삭제할까요?", isPresented: $confirmDelete) {
            Button("취소", role: .cancel) {}
            Button("삭제", role: .destructive) {
                let id = editing
                editing = StyleProfile.original.id
                styles.remove(id)
            }
        } message: {
            let apps = styles.apps.filter { $0.value == editing }.keys.sorted().map(appName)
            Text(([styles.defaultID == editing ? "전체 기본은 기존 문체로 돌아갑니다." : "",
                   apps.isEmpty ? "" : apps.joined(separator: ", ") + "에서는 전체 기본을 따릅니다.",
                   "설정을 저장하면 반영됩니다."]).filter { !$0.isEmpty }.joined(separator: " "))
        }
    }

    private var profiles: some View {
        ForEach(styles.profiles) { profile in Text(profile.name).tag(profile.id) }
    }

    private func add(name: String, body: String) {
        var unique = name
        var suffix = 2
        while styles.profiles.contains(where: { $0.name == unique }) {
            unique = name + " " + String(suffix)
            suffix += 1
        }
        let profile = StyleProfile(name: unique, instruction: body)
        styles.profiles.append(profile)
        editing = profile.id
    }
}
