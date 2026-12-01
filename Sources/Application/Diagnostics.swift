import Foundation
import Domain

public struct ReportedFailure: Error {
    public let failure: SuggestionFailure
    public let httpStatus: Int?
    public let osCode: Int?
    public init(_ failure: SuggestionFailure, httpStatus: Int? = nil, osCode: Int? = nil) {
        self.failure = failure
        self.httpStatus = httpStatus
        self.osCode = osCode
    }
    public init(_ error: Error) {
        self = error as? Self ?? Self(error as? SuggestionFailure ?? .invalidReply, httpStatus: nil)
    }
}

public enum DiagnosticOperation: String, Codable { case suggest, models, apply, settings, lifecycle }
public enum DiagnosticProvider: String, Codable { case claude, openAICompatible, examples }
public enum DiagnosticEditor: String, Codable { case textEdit, manual, other }
public enum DiagnosticCode: String, Codable {
    case configuration = "CONFIG_INVALID", authentication = "AI_AUTH", model = "AI_MODEL"
    case network = "NET_CONNECTION", offline = "NET_OFFLINE", dns = "NET_DNS", tls = "NET_TLS", timeout = "NET_TIMEOUT"
    case limited = "AI_RATE_LIMIT", service = "AI_SERVICE", incomplete = "AI_TRUNCATED", invalid = "AI_RESPONSE"
    case rejected = "AI_REJECTED", example = "EXAMPLE_UNAVAILABLE"
    case permission = "AX_PERMISSION", write = "AX_WRITE", uncertain = "AX_WRITE_UNCONFIRMED"
    case keychain = "KEYCHAIN_ACCESS", settings = "SETTINGS_SAVE", interrupted = "PREVIOUS_EXIT_UNCONFIRMED"
    case recovered = "RETRY_SUCCEEDED"
}

public struct DiagnosticAttempt {
    public let operationID: UUID
    public let number: Int
    public let started = ProcessInfo.processInfo.systemUptime
    public init() { operationID = UUID(); number = 1 }
    private init(id: UUID, number: Int) { operationID = id; self.number = number }
    public func retry() -> Self { Self(id: operationID, number: number + 1) }
}

public struct DiagnosticEvent: Identifiable, Codable, Equatable {
    public let schema: Int
    public let id: UUID
    public let at: Date
    public let operationID: UUID
    public let attempt: Int
    public let operation: DiagnosticOperation
    public let code: DiagnosticCode
    public let provider: DiagnosticProvider?
    public let mode: WritingMode?
    public let editor: DiagnosticEditor?
    public let httpStatus: Int?
    public let osCode: Int?
    public let recovery: RecoveryAction
    public enum RecoveryAction: String, Codable { case settings, retry, close, inspectEditor, none }
    public let stage: Stage
    public enum Stage: String, Codable { case configuration, awaitResponse, decode, apply, recovered, startup }
    public let elapsedMS: Int
    public let retryAt: Date?
    public let appVersion: String
    public let build: String

    public init(_ operation: DiagnosticOperation, code: DiagnosticCode, attempt: DiagnosticAttempt = DiagnosticAttempt(),
                provider: DiagnosticProvider? = nil, mode: WritingMode? = nil, editor: DiagnosticEditor? = nil,
                httpStatus: Int? = nil, osCode: Int? = nil, retryAt: Date? = nil, at: Date = Date()) {
        schema = 1; id = UUID(); self.at = at; operationID = attempt.operationID; self.attempt = attempt.number
        self.operation = operation; self.code = code; self.provider = provider; self.mode = mode; self.editor = editor
        self.httpStatus = httpStatus; self.osCode = osCode; self.retryAt = retryAt
        switch code {
        case .authentication, .model, .tls, .configuration, .permission, .keychain: recovery = .settings
        case .dns, .network, .offline, .timeout, .limited, .service, .invalid: recovery = .retry
        case .write, .uncertain: recovery = .inspectEditor
        case .recovered, .interrupted: recovery = .none
        default: recovery = .close
        }
        switch code {
        case .permission, .write, .uncertain: stage = .apply
        case .invalid, .incomplete: stage = .decode
        case .configuration, .settings, .keychain: stage = .configuration
        case .recovered: stage = .recovered
        case .interrupted: stage = .startup
        default: stage = .awaitResponse
        }
        elapsedMS = Int(max(0, ProcessInfo.processInfo.systemUptime - attempt.started) * 1000)
        appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
        build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "development"
    }
    public var summary: String { "\(code.rawValue) · \(at.formatted())\nIncident ID  \(id.uuidString)" }
}

public protocol DiagnosticJournal: AnyObject {
    func append(_ event: DiagnosticEvent) throws
    func read(since: Date) throws -> [DiagnosticEvent]
    func clear() throws
}

public enum DiagnosticScope { case operation(UUID), day, all }

@MainActor public final class Diagnostics: ObservableObject {
    private let journal: any DiagnosticJournal
    private let defaults: UserDefaults
    private var memory: [DiagnosticEvent] = []
    @Published public private(set) var records: [DiagnosticEvent] = []
    @Published public private(set) var storageFailed = false
    @Published public private(set) var enabled: Bool
    public init(journal: any DiagnosticJournal, defaults: UserDefaults = .standard) {
        self.journal = journal; self.defaults = defaults
        enabled = defaults.object(forKey: "diagnosticFiles") as? Bool ?? true
        refresh()
    }

    public func setEnabled(_ value: Bool) {
        enabled = value
        defaults.set(value, forKey: "diagnosticFiles")
    }
    public func refresh() {
        let cutoff = Date().addingTimeInterval(-7 * 86400)
        memory.removeAll { $0.at < cutoff }
        do {
            let stored = try journal.read(since: cutoff)
            var seen = Set<UUID>()
            records = (stored + memory).filter { seen.insert($0.id).inserted }.sorted { $0.at < $1.at }
        } catch { storageFailed = true; records = memory }
    }
    public func record(_ event: DiagnosticEvent) {
        if enabled {
            do { try journal.append(event); storageFailed = false; refresh(); return }
            catch { storageFailed = true }
        }
        memory.append(event)
        memory = Array(memory.suffix(50))
        refresh()
    }
    public func clear() throws {
        try journal.clear()
        memory = []; records = []; storageFailed = false
    }
    public func snapshot(_ scope: DiagnosticScope) -> [DiagnosticEvent] {
        refresh()
        switch scope {
        case .operation(let id): return records.filter { $0.operationID == id }
        case .day: return records.filter { $0.at >= Date().addingTimeInterval(-86400) }
        case .all: return records
        }
    }
}
