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
            Section("Style preferences") {
                Picker("Default style", selection: $styles.defaultID) { profiles }
                ForEach(styles.apps.keys.sorted(), id: \.self) { id in
                    HStack {
                        Picker(appName(id), selection: Binding(get: { styles.apps[id] ?? "" }, set: { styles.apps[id] = $0 })) {
                            Text("Use default · " + styles.resolve(appID: nil).name).tag("")
                            profiles
                        }
                        Button { styles.apps.removeValue(forKey: id) } label: { Image(systemName: "minus.circle") }
                            .accessibilityLabel(appName(id) + " override: remove")
                    }
                }
                Button("Add app override…") {
                    if let id = chooseApp(), styles.apps[id] == nil { styles.apps[id] = "" }
                }
            }
            Section("Edit profiles") {
                Picker("Profile", selection: $editing) { profiles }
                HStack {
                    Button("New") { add(name: "New style", body: "") }
                    Button("Duplicate") { add(name: selected.name + " copy", body: selected.instruction) }
                    Button("Delete") { confirmDelete = true }.disabled(editing == StyleProfile.original.id)
                }
                if editing != StyleProfile.original.id, let index = styles.profiles.firstIndex(where: { $0.id == editing }) {
                    TextField("Name", text: $styles.profiles[index].name)
                    VStack(alignment: .leading) {
                        Text("AI instruction")
                        TextEditor(text: $styles.profiles[index].instruction)
                            .accessibilityLabel("AI instruction").frame(minHeight: 64)
                    }
                }
                DisclosureGroup("Preview the system instruction") {
                    Picker("Mode", selection: $previewMode) {
                        ForEach(WritingMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Text(SuggestionRequest(text: "", mode: previewMode, style: selected).instruction)
                        .textSelection(.enabled)
                }
            }
        }.formStyle(.grouped)
        .alert("Delete “" + selected.name + "”?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                let id = editing
                editing = StyleProfile.original.id
                styles.remove(id)
            }
        } message: {
            let apps = styles.apps.filter { $0.value == editing }.keys.sorted().map(appName)
            Text(([styles.defaultID == editing ? "The default style will revert to Original." : "",
                   apps.isEmpty ? "" : apps.joined(separator: ", ") + " will use the default style.",
                   "Changes take effect when you save."]).filter { !$0.isEmpty }.joined(separator: " "))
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
