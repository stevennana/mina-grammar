import Application
import SwiftUI

struct EditorPolicyTable: View {
    @Binding var policy: AppActionPolicy
    @ObservedObject var discovered: DiscoveredApps
    let chooseApp: () -> String?
    let appName: (String) -> String
    @State private var query = ""

    var body: some View {
        Section("App permissions") {
            TextField("Find an app", text: $query)
            Text("New apps default to Copy. Inline suggestions require a readable text field. Insert requires a supported editor.")
                .font(.caption).foregroundStyle(.secondary)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    Text("App name").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Exclude"); Text("Copy"); Text("Insert")
                }.font(.caption).foregroundStyle(.secondary)
                ForEach(rows, id: \.id) { row in
                    let excluded = policy.excluded.contains(row.id)
                    let actions = policy.preference(for: row.id)
                    GridRow {
                        VStack(alignment: .leading) {
                            Text(row.name).lineLimit(1)
                            Text(row.id).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }.help(row.id)
                        box("Exclude", row.name, Binding(get: { excluded }, set: { value in
                            if value { policy.excluded.insert(row.id) } else { policy.excluded.remove(row.id) }
                        }))
                        box("Copy", row.name, Binding(get: { !excluded && actions.canCopy }, set: { value in
                            policy.setCopy(value, for: row.id)
                        })).disabled(excluded)
                        box("Insert", row.name, Binding(get: { !excluded && actions.canInsert }, set: { value in
                            policy.setInsert(value, for: row.id)
                        })).disabled(excluded || !policy.insertCapable.contains(row.id))
                            .help(policy.insertCapable.contains(row.id) ? "Allow direct replacement in writable fields" : "Direct replacement is not verified for this app")
                    }
                }
            }
            Button("Add app…") {
                if let id = chooseApp() { policy.overrides[id] = policy.preference(for: id); query = "" }
            }
        }
    }

    private func box(_ action: String, _ name: String, _ binding: Binding<Bool>) -> some View {
        Toggle(action, isOn: binding).toggleStyle(.checkbox).labelsHidden()
            .accessibilityLabel(name + " " + action)
    }

    private var rows: [(id: String, name: String)] {
        let ids = discovered.ids.union(policy.overrides.keys).union(policy.excluded).union(policy.insertCapable)
        return ids.map { (id: $0, name: appName($0)) }
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query) }
            .sorted { $0.name == $1.name ? $0.id < $1.id : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
