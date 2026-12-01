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

    public init(baseURL: String, model: String, key: String) throws {
        endpoint = try Self.endpoint(for: baseURL)
        guard !model.isEmpty, !key.isEmpty, key.rangeOfCharacter(from: .newlines) == nil else {
            throw SuggestionFailure.configuration
        }
        self.model = model
        self.key = key
    }

    public func suggest(_ text: String, mode: WritingMode) async throws -> String {
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model, "messages": [
                ["role": "system", "content": writingInstruction(mode)],
                ["role": "user", "content": text]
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
