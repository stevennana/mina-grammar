import Application
import SwiftUI

struct EditorPolicyTable: View {
    @Binding var policy: AppActionPolicy
    @Binding var addedAppIDs: Set<String>
    @ObservedObject var discovered: DiscoveredApps
    let chooseApp: () -> String?
    let appName: (String) -> String
    @State private var query = ""

    var body: some View {
        Section("App permissions") {
            TextField("Find an app", text: $query)
            Text("Insert includes Copy. Fields without direct replacement support offer Copy only.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(rows, id: \.id) { row in
                HStack {
                    VStack(alignment: .leading) {
                        Text(row.name).lineLimit(1)
                        Text(row.id).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }.frame(maxWidth: .infinity, alignment: .leading).help(row.id)
                    Picker(row.name + " policy", selection: Binding(
                        get: { policy.preference(for: row.id) },
                        set: { policy.select($0, for: row.id) }
                    )) {
                        ForEach(AppActions.allCases, id: \.self) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 200)
                }
            }
            Button("Add app…") {
                if let id = chooseApp() { addedAppIDs.insert(id); query = "" }
            }
        }
    }

    private var rows: [(id: String, name: String)] {
        let ids = discovered.ids.union(addedAppIDs).union(policy.overrides.keys).union(policy.excluded).union(policy.insertCapable)
        return ids.map { (id: $0, name: appName($0)) }
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query) }
            .sorted { $0.name == $1.name ? $0.id < $1.id : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
