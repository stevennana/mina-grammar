import Application
import Domain
import Foundation

public actor Examples: SuggestionProvider {
    private let delayMilliseconds: Int
    private var failNext: Bool
    public init(delayMilliseconds: Int = 0, failFirst: Bool = false) {
        self.delayMilliseconds = min(30000, max(0, delayMilliseconds))
        failNext = failFirst
    }
    public func suggest(_ input: SuggestionRequest) async throws -> String {
        if failNext { failNext = false; throw SuggestionFailure.service }
        if delayMilliseconds > 0 {
            // Simulate a transport that still delivers its result after local cancellation.
            await withCheckedContinuation { continuation in
                DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(delayMilliseconds)) { continuation.resume() }
            }
        }
        switch (input.mode, input.text) {
        case (.correct, "She have sent the report."): return "She has sent the report."
        case (.translate, "\u{AE08}\u{C694}\u{C77C}\u{AE4C}\u{C9C0} \u{CD08}\u{C548} \u{ACF5}\u{C720}\u{D574} \u{C8FC}\u{C2E4} \u{C218} \u{C788}\u{C744}\u{AE4C}\u{C694}?"): return "Could you share the draft by Friday?"
        case (.refine, "I just wanted to ask if you could share the draft."): return "Could you share the draft?"
        case (.refine, "We may deliver 12 units by Friday."): return input.text
        default: throw SuggestionFailure.exampleUnavailable
        }
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

public struct Claude: SuggestionProvider {
    private let model: String
    private let key: String
    let configuration = URLSessionConfiguration.ephemeral
    private let endpoint: URL
    public init(model: String, key: String, baseURL: String = "https://api.anthropic.com") throws {
        guard let url = URL(string: baseURL), url.scheme?.lowercased() == "https",
              url.host?.isEmpty == false, url.user == nil, url.password == nil,
              url.fragment == nil, url.query == nil, !model.isEmpty, !key.isEmpty else {
            throw SuggestionFailure.configuration
        }
        self.model = model
        self.key = key
        endpoint = url.appendingPathComponent("v1/messages")
    }

    public static func models(key: String, configuration: URLSessionConfiguration = .ephemeral) async throws -> [String] {
        guard !key.isEmpty, key.rangeOfCharacter(from: .newlines) == nil else { throw SuggestionFailure.configuration }
        struct Page: Decodable {
            struct Model: Decodable { let id: String }
            let data: [Model]
            let has_more: Bool
            let last_id: String?
        }
        var url = URLComponents(string: "https://api.anthropic.com/v1/models")!
        url.queryItems = [URLQueryItem(name: "limit", value: "1000")]
        var ids = Set<String>()
        var cursors = Set<String>()
        while true {
            try Task.checkCancellation()
            var request = URLRequest(url: url.url!, timeoutInterval: 20)
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            let data = try await send(request, configuration: configuration)
            guard let page = try? JSONDecoder().decode(Page.self, from: data) else { throw SuggestionFailure.invalidReply }
            ids.formUnion(page.data.map(\.id).filter { !$0.isEmpty })
            if !page.has_more { return ids.sorted() }
            guard let cursor = page.last_id, !cursor.isEmpty, cursors.insert(cursor).inserted else { throw SuggestionFailure.invalidReply }
            url.queryItems = [URLQueryItem(name: "limit", value: "1000"), URLQueryItem(name: "after_id", value: cursor)]
        }
    }

    public static func fromEnvironment(_ environment: [String: String] = ProcessInfo.processInfo.environment,
                                       keyName: String = "ANTHROPIC_API_KEY", baseName: String = "ANTHROPIC_BASE_URL",
                                       modelName: String = "ANTHROPIC_MODEL") throws -> Claude? {
        guard let key = environment[keyName], !key.isEmpty else { return nil }
        guard baseName == "ANTHROPIC_BASE_URL" || environment[baseName] != nil,
              modelName == "ANTHROPIC_MODEL" || environment[modelName] != nil else { throw SuggestionFailure.configuration }
        return try Claude(model: environment[modelName] ?? "claude-haiku-4-5-20251001", key: key,
                          baseURL: environment[baseName] ?? "https://api.anthropic.com")
    }

    public func suggest(_ input: SuggestionRequest) async throws -> String {
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model, "max_tokens": 2048,
            "system": input.instruction,
            "messages": [["role": "user", "content": input.sourceMessage]]
        ])
        let data = try await send(request, configuration: configuration)
        struct Reply: Decodable {
            struct Block: Decodable { let type: String; let text: String? }
            let stop_reason: String?
            let content: [Block]
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw SuggestionFailure.invalidReply }
        if reply.stop_reason == "max_tokens" { throw SuggestionFailure.incomplete }
        let result = reply.content.filter { $0.type == "text" }.compactMap(\.text).joined()
        guard reply.stop_reason == "end_turn", !result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SuggestionFailure.invalidReply
        }
        return result
    }

    static func retryDate(_ header: String?, now: Date = Date()) -> Date? {
        guard let header else { return nil }
        let value = header.trimmingCharacters(in: .whitespaces)
        if let seconds = Int(value), seconds >= 0 { return now.addingTimeInterval(TimeInterval(seconds)) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: value)
    }
}

func send(_ request: URLRequest, configuration: URLSessionConfiguration) async throws -> Data {
    let session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
    defer { session.finishTasksAndInvalidate() }
    let data: Data
    let response: URLResponse
    do { (data, response) = try await session.data(for: request) }
    catch let error as URLError {
        let failure: SuggestionFailure
        switch error.code {
        case .cancelled: throw CancellationError()
        case .timedOut: failure = .timeout
        case .notConnectedToInternet: failure = .offline
        case .cannotFindHost, .dnsLookupFailed: failure = .dns
        case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .clientCertificateRequired,
             .clientCertificateRejected: failure = .tls
        default: failure = .network
        }
        throw ReportedFailure(failure, osCode: error.errorCode)
    }
    guard let http = response as? HTTPURLResponse else { throw SuggestionFailure.invalidReply }
    let failure: SuggestionFailure
    switch http.statusCode {
    case 200: return data
    case 401, 403: failure = .authentication
    case 404: failure = .unavailableModel
    case 408: failure = .timeout
    case 429: failure = .rateLimited(until: Claude.retryDate(http.value(forHTTPHeaderField: "Retry-After")))
    case 500...599: failure = .service
    default: failure = .rejected
    }
    throw ReportedFailure(failure, httpStatus: http.statusCode)
}
