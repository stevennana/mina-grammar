import Application
import Foundation
import MacIntegration
import Testing

@Test @MainActor func diagnosticExportSeparatesOperationsAndSecrets() throws {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let prefs = UserDefaults(suiteName: UUID().uuidString)!
    defer { try? FileManager.default.removeItem(at: path) }
    let journal = LocalDiagnosticJournal(directory: path)
    let log = Diagnostics(journal: journal, defaults: prefs)
    let operation = DiagnosticAttempt()
    let secret = "private-customer-text/test-api-key/https://private.example"
    let report = ReportedFailure(NSError(domain: secret, code: 42, userInfo: [NSLocalizedDescriptionKey:secret]))
    let first = DiagnosticEvent(.suggest, code: report.failure.diagnosticCode, attempt: operation)
    log.record(first)
    log.record(DiagnosticEvent(.settings, code: .settings))
    log.record(DiagnosticEvent(.suggest, code: .recovered, attempt: operation.retry()))
    let rows = log.snapshot(.operation(operation.operationID))
    #expect(rows.map(\.attempt) == [1,2])
    #expect(rows.map(\.code) == [.invalid,.recovered])
    let export = try DiagnosticExport.data(rows)
    #expect(!String(decoding: export, as: UTF8.self).contains(secret))
    #expect(!first.summary.contains(secret))
    let lines = export.split(separator: 10)
    #expect(lines.count == 3)
    let header = try JSONSerialization.jsonObject(with: Data(lines[0])) as? [String:Any]
    #expect(header?["count"] as? Int == 2)
    let files = try FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil)
    for file in files { #expect(try !String(contentsOf: file).contains(secret)) }
    log.setEnabled(false)
    log.record(DiagnosticEvent(.models, code: .offline))
    #expect(try journal.read(since: .distantPast).count == 3)
    #expect(log.records.count == 4)
    try log.clear()
    #expect(log.records.isEmpty)
}

@Test func diagnosticRotationAndExpiry() throws {
    let fm = FileManager.default
    let path = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: path) }
    let journal = LocalDiagnosticJournal(directory: path, segmentBytes: 500)
    for _ in 0..<8 { try journal.append(DiagnosticEvent(.apply, code: .write, at: .init(timeIntervalSince1970: 10))) }
    #expect(try fm.contentsOfDirectory(atPath: path.path).filter { $0.hasSuffix(".jsonl") }.count <= 3)
    #expect(try journal.read(since: Date()).isEmpty)
}

@Test @MainActor func diagnosticDiskFailureKeepsFiftyIncidents() throws {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try Data().write(to: path)
    defer { try? FileManager.default.removeItem(at: path) }
    let log = Diagnostics(journal: LocalDiagnosticJournal(directory: path), defaults: UserDefaults(suiteName: UUID().uuidString)!)
    for _ in 0..<55 { log.record(DiagnosticEvent(.settings, code: .keychain)) }
    #expect(log.storageFailed)
    #expect(log.records.count == 50)
}

@Test func twoJournalInstancesCoordinateWrites() async throws {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: path) }
    let first = LocalDiagnosticJournal(directory: path)
    let second = LocalDiagnosticJournal(directory: path)
    try await withThrowingTaskGroup(of: Void.self) { tasks in
        for journal in [first, second] {
            tasks.addTask { for _ in 0..<30 { try journal.append(DiagnosticEvent(.suggest, code: .network)) } }
        }
        try await tasks.waitForAll()
    }
    #expect(try first.read(since: .distantPast).count == 60)
}
