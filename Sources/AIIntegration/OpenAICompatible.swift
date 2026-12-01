import Application
import Domain
import Foundation

public struct OpenAICompatible: SuggestionProvider {
    public let endpoint: URL
    private let key: String
    private let model: String
    let configuration = URLSessionConfiguration.ephemeral

    public static func endpoint(for baseURL: String) throws -> URL {
        guard let url = URL(string: baseURL), let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.scheme == "https" || (url.scheme == "http" && ["localhost", "127.0.0.1", "[::1]"].contains(host))
        else { throw SuggestionFailure.configuration }
        if url.path.hasSuffix("/chat/completions") { return url }
        let base = url.path.isEmpty || url.path == "/" ? url.appendingPathComponent("v1") : url
        return base.appendingPathComponent("chat/completions")
    }

    public static func environmentKey(for baseURL: String, environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        guard let configured = environment["LLM_BASE"], let token = environment["TOKEN"], !token.isEmpty,
              let expected = try? endpoint(for: configured), let actual = try? endpoint(for: baseURL),
              expected == actual else { return nil }
        return token
    }

    public static func models(baseURL: String, key: String) async throws -> [String] {
        guard !key.isEmpty, key.rangeOfCharacter(from: .newlines) == nil else { throw SuggestionFailure.configuration }
        let url = try endpoint(for: baseURL).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("models")
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        struct Catalog: Decodable {
            struct Model: Decodable { let id: String }
            let data: [Model]
        }
        let data = try await send(request, configuration: .ephemeral)
        guard let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else { throw SuggestionFailure.invalidReply }
        return Set(catalog.data.map(\.id).filter { !$0.isEmpty }).sorted()
    }

    public init(baseURL: String, model: String, key: String) throws {
        endpoint = try Self.endpoint(for: baseURL)
        guard !model.isEmpty, !key.isEmpty, key.rangeOfCharacter(from: .newlines) == nil else {
            throw SuggestionFailure.configuration
        }
        self.model = model
        self.key = key
    }

    public func suggest(_ input: SuggestionRequest) async throws -> String {
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model, "messages": [
                ["role": "system", "content": input.instruction],
                ["role": "user", "content": input.sourceMessage]
            ]
        ])
        struct Reply: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String? }
                let finish_reason: String?
                let message: Message
            }
            let choices: [Choice]
        }
        let data = try await send(request, configuration: configuration)
        guard let choice = (try? JSONDecoder().decode(Reply.self, from: data))?.choices.first else {
            throw SuggestionFailure.invalidReply
        }
        if choice.finish_reason == "length" { throw SuggestionFailure.incomplete }
        guard choice.finish_reason == "stop", let result = choice.message.content,
              !result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw SuggestionFailure.invalidReply }
        return result
    }
}
