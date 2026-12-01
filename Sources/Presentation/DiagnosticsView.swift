import Application
import SwiftUI

struct DiagnosticsView: View {
    @ObservedObject var diagnostics: Diagnostics
    let export: (DiagnosticScope) -> Void
    @State private var selected: UUID?
    @State private var confirmClear = false
    @State private var error: String?

    var body: some View {
        Form {
            Toggle("Save diagnostic events locally", isOn: Binding(get: { diagnostics.enabled }, set: diagnostics.setEnabled))
            Text("Up to 7 days and 3 MiB. Text, suggestions, instructions, keys and server addresses are excluded.").font(.caption)
            if diagnostics.storageFailed { Text("Local storage is unavailable. Recent incidents are held in memory.") }
            Section("Recent incidents") {
                let failures = diagnostics.records.filter { $0.code != .recovered }.reversed()
                if failures.isEmpty { Text("No incidents recorded.").foregroundStyle(.secondary) }
                else {
                    Picker("Incident", selection: Binding(get: { selected ?? failures.first?.id }, set: { selected = $0 })) {
                        ForEach(failures) { event in Text(event.code.rawValue + " · " + event.at.formatted()).tag(Optional(event.id)) }
                    }
                    if let event = failures.first(where: { $0.id == selected }) ?? failures.first {
                        if event.code == .interrupted { Text("The previous session may have ended unexpectedly.") }
                        Text(event.summary).textSelection(.enabled)
                        HStack {
                            Button("Copy incident details") { copyIncident(event) }
                            Button("Export this incident…") { export(.operation(event.operationID)) }
                        }
                    }
                }
            }
            HStack {
                Menu("Export by period…") {
                    Button("Last 24 hours") { export(.day) }
                    Button("All retained events") { export(.all) }
                }.disabled(diagnostics.records.isEmpty)
                Button("Clear history…") { confirmClear = true }.disabled(diagnostics.records.isEmpty)
            }
            if let error { Text(error).foregroundStyle(.red) }
        }.formStyle(.grouped)
        .onAppear { diagnostics.refresh() }
        .alert("Clear local diagnostic history?", isPresented: $confirmClear) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                do { try diagnostics.clear(); error = nil } catch { self.error = "Could not clear the history." }
            }
        }
    }
}

func copyIncident(_ event: DiagnosticEvent) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(event.summary, forType: .string)
}

struct IncidentDetails: View {
    let event: DiagnosticEvent
    let export: () -> Void
    @State private var open = false
    var body: some View {
        Button("Details…") { open = true }
            .popover(isPresented: $open) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(event.summary).textSelection(.enabled)
                    HStack {
                        Button("Copy incident details") { copyIncident(event) }
                        Button("Export this incident…") { open = false; export() }
                    }
                }.padding()
            }
    }
}
