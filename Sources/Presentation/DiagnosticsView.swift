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
            Toggle("로컬 파일에 오류 기록", isOn: Binding(get: { diagnostics.enabled }, set: diagnostics.setEnabled))
            Text("최근 7일 · 최대 3 MiB. 문장, 제안, 지시문, 키, 서버 주소는 기록하지 않습니다.").font(.caption)
            if diagnostics.storageFailed { Text("파일 보관에 문제가 있어 최근 오류를 메모리에 보관하고 있습니다.") }
            Section("최근 오류") {
                let failures = diagnostics.records.filter { $0.code != .recovered }.reversed()
                if failures.isEmpty { Text("기록된 오류가 없습니다.").foregroundStyle(.secondary) }
                else {
                    Picker("사건", selection: Binding(get: { selected ?? failures.first?.id }, set: { selected = $0 })) {
                        ForEach(failures) { event in Text(event.code.rawValue + " · " + event.at.formatted()).tag(Optional(event.id)) }
                    }
                    if let event = failures.first(where: { $0.id == selected }) ?? failures.first {
                        if event.code == .interrupted { Text("이전 실행이 정상적으로 종료되지 않았을 수 있습니다.") }
                        Text(event.summary).textSelection(.enabled)
                        HStack {
                            Button("오류 정보 복사") { copyIncident(event) }
                            Button("이 오류 로그 저장…") { export(.operation(event.operationID)) }
                        }
                    }
                }
            }
            HStack {
                Menu("기간별 로그 저장…") {
                    Button("최근 24시간") { export(.day) }
                    Button("보관 중인 전체 기록") { export(.all) }
                }.disabled(diagnostics.records.isEmpty)
                Button("기록 삭제…") { confirmClear = true }.disabled(diagnostics.records.isEmpty)
            }
            if let error { Text(error).foregroundStyle(.red) }
        }.formStyle(.grouped)
        .onAppear { diagnostics.refresh() }
        .alert("로컬 진단 기록을 삭제할까요?", isPresented: $confirmClear) {
            Button("취소", role: .cancel) {}
            Button("삭제", role: .destructive) {
                do { try diagnostics.clear(); error = nil } catch { self.error = "기록을 삭제할 수 없습니다." }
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
        Button("상세 정보…") { open = true }
            .popover(isPresented: $open) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(event.summary).textSelection(.enabled)
                    HStack {
                        Button("오류 정보 복사") { copyIncident(event) }
                        Button("이 오류 로그 저장…") { open = false; export() }
                    }
                }.padding()
            }
    }
}
