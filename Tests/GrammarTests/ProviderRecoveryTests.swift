import Application
import Domain
@testable import AIIntegration
import Foundation
import Testing

private final class StubTransport: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        let scenario = url.pathComponents[1]
        if url.host == "api.anthropic.com" && url.path == "/v1/models" {
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "catalog-fixture")
            #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
            let next = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "after_id" }?.value
            if let next { #expect(next == "b") }
            let body = next == nil ? #"{"data":[{"id":"b"}],"has_more":true,"last_id":"b"}"# : #"{"data":[{"id":"a"}],"has_more":false,"last_id":"a"}"#
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let failures: [String: URLError.Code] = ["offline": .notConnectedToInternet, "timeout": .timedOut, "dns": .cannotFindHost, "tls": .serverCertificateUntrusted]
        if let failure = failures[scenario] {
            client?.urlProtocol(self, didFailWithError: URLError(failure))
            return
        }
        if ["contract", "compatible", "style-claude", "style-compatible"].contains(scenario) {
            var data = request.httpBody
            if data == nil, let stream = request.httpBodyStream {
                stream.open()
                defer { stream.close() }
                data = try? JSONSerialization.data(withJSONObject: JSONSerialization.jsonObject(with: stream))
            }
            let object = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            if scenario.hasPrefix("style-") {
                let expected = SuggestionRequest(text: "Sentence.", mode: .refine, style: StyleProfile(name: "Custom", instruction: "Use short sentences."))
                let messages = object?["messages"] as? [[String:String]]
                let system = scenario == "style-claude" ? object?["system"] as? String : messages?.first?["content"]
                #expect(system == expected.instruction)
                #expect(messages?.last == ["role":"user", "content":expected.sourceMessage])
            } else if scenario == "compatible" {
                #expect(request.httpMethod == "POST" && url.path == "/compatible/v1/chat/completions")
                #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture")
                #expect(request.value(forHTTPHeaderField: "x-api-key") == nil)
                let messages = object?["messages"] as? [[String:String]]
                #expect(messages?.first?["role"] == "system")
                #expect(messages?.last == ["role":"user","content":"Source text to edit:\n\nShe have sent the report."])
                #expect(object?["model"] as? String == "fixture-model")
            } else {
            #expect(Set(object?.keys.map { $0 } ?? []) == Set(["model", "max_tokens", "system", "messages"]))
            #expect(object?["messages"] as? [[String: String]] == [["role": "user", "content": "Source text to edit:\n\nShe have sent the report."]])
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "fixture")
            }
        }
        let status = Int(scenario) ?? 200
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Retry-After": "60"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let body: String
        switch scenario {
        case "compatible", "style-compatible": body = #"{"choices":[{"finish_reason":"stop","message":{"content":"She has sent the report."}}]}"#
        case "length": body = #"{"choices":[{"finish_reason":"length","message":{"content":"Partial"}}]}"#
        case "contract", "style-claude": body = #"{"stop_reason":"end_turn","content":[{"type":"text","text":"She has sent the report."}]}"#
        case "truncated": body = #"{"stop_reason":"max_tokens","content":[{"type":"text","text":"Partial"}]}"#
        default: body = "{}"
        }
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Test(arguments: ["401","403","404","429","500","529","timeout","offline","dns","tls","truncated","malformed","400"])
func adapterRecovery(_ scenario: String) async throws {
    let provider = try Claude(model: "test", key: "fixture", baseURL: "https://fixture.invalid/" + scenario)
    provider.configuration.protocolClasses = [StubTransport.self]
    do {
        _ = try await provider.suggest("Example", mode: .correct)
        Issue.record("Fault returned a replacement")
    } catch {
        let report = ReportedFailure(error)
        let error = report.failure
        switch scenario {
        case "401", "403": #expect(error == .authentication && error.recovery == .settings)
        case "404": #expect(error == .unavailableModel)
        case "429":
            guard case .rateLimited(let until) = error, let until else { Issue.record("Missing retry time"); return }
            #expect(report.httpStatus == 429)
            #expect((55...61).contains(until.timeIntervalSinceNow))
        case "500", "529": #expect(error == .service && error.recovery == .retry(after: nil))
        case "dns": #expect(error == .dns)
        case "tls": #expect(error == .tls)
        case "timeout": #expect(error == .timeout)
        case "offline": #expect(error == .offline && report.osCode == URLError.notConnectedToInternet.rawValue)
        case "truncated": #expect(error == .incomplete && error.recovery == .close)
        case "malformed": #expect(error == .invalidReply)
        default: #expect(error == .rejected)
        }
    }
}

@Test func retryHeaderFormats() {
    #expect(Claude.retryDate("Thu, 01 Jan 1970 00:01:00 GMT") == Date(timeIntervalSince1970: 60))
    #expect(Claude.retryDate("invalid") == nil)
}

@Test func interchangeableProvidersUseSelectedText() async throws {
    let claude = try Claude(model: "test", key: "fixture", baseURL: "https://fixture.invalid/contract")
    claude.configuration.protocolClasses = [StubTransport.self]
    for provider: any SuggestionProvider in [Examples() as any SuggestionProvider, claude] {
        let output = try await provider.suggest("She have sent the report.", mode: .correct)
        #expect(output == "She has sent the report.")
    }
}

@Test func chatCompletionEndpoint() throws {
    for base in ["https://fixture.invalid", "https://fixture.invalid/v1/", "https://fixture.invalid/v1/chat/completions"] {
        #expect(try OpenAICompatible.endpoint(for: base).absoluteString == "https://fixture.invalid/v1/chat/completions")
    }
    #expect(throws: SuggestionFailure.self) { try OpenAICompatible.endpoint(for: "http://external.example") }
    #expect(try OpenAICompatible.endpoint(for: "http://127.0.0.1:8080/proxy/v1").path == "/proxy/v1/chat/completions")
}

@Test(arguments: ["compatible", "length", "absent", "401"])
func chatCompletionContract(_ scenario: String) async throws {
    let provider = try OpenAICompatible(baseURL: "https://fixture.invalid/" + scenario + "/v1", model: "fixture-model", key: "fixture")
    provider.configuration.protocolClasses = [StubTransport.self]
    do {
        let output = try await provider.suggest("She have sent the report.", mode: .correct)
        #expect(scenario == "compatible" && output == "She has sent the report.")
    } catch {
        let report = ReportedFailure(error)
        let error = report.failure
        #expect(error == (scenario == "401" ? .authentication : scenario == "length" ? .incomplete : .invalidReply))
        #expect(scenario != "compatible")
    }
}

@Test func environmentTokenIsBoundToBase() {
    let env = ["LLM_BASE": "https://fixture.invalid/api/v1", "TOKEN": "fixture"]
    #expect(OpenAICompatible.environmentKey(for: "https://fixture.invalid/api/v1/", environment: env) == "fixture")
    #expect(OpenAICompatible.environmentKey(for: "https://other.invalid/api/v1", environment: env) == nil)
    #expect(OpenAICompatible.environmentKey(for: "https://fixture.invalid/other", environment: env) == nil)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["LIGHT_GRAMMAR_OPENROUTER_TEST"] == "1"))
func liveOpenRouterModelsAndCorrection() async throws {
    let env = ProcessInfo.processInfo.environment
    let base = try #require(env["LLM_BASE"])
    let model = try #require(env["MODEL"])
    guard base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) == "https://openrouter.ai/api/v1",
          let key = OpenAICompatible.environmentKey(for: base, environment: env) else { throw SuggestionFailure.configuration }
    let ids = try await OpenAICompatible.models(baseURL: base, key: key)
    #expect(ids.contains(model))
    print("OpenRouter catalog count:", ids.count, "configured model listed:", ids.contains(model))
    let provider = try OpenAICompatible(baseURL: base, model: model, key: key)
    let question = try await provider.suggest("what is your name?", mode: .refine)
    #expect(question == "What is your name?")
    let translated = try await provider.suggest("\u{C774}\u{B984}\u{C774} \u{BB50}\u{C608}\u{C694}?", mode: .translate)
    let support = try #require(StylePreferences().profiles.first { $0.id == "support" })
    let refined = try await provider.suggest(SuggestionRequest(text: "can you send me the invoice?", mode: .refine, style: support))
    print("Synthetic translation:", translated, "Synthetic support request:", refined)
    #expect(translated.hasSuffix("?") && translated.localizedCaseInsensitiveContains("your name"))
    #expect(refined.hasSuffix("?") && refined.localizedCaseInsensitiveContains("invoice") && refined.localizedCaseInsensitiveContains("you"))
    let result = try await provider.suggest("She have sent the report.", mode: .correct)
    #expect(result.trimmingCharacters(in: .whitespacesAndNewlines) == "She has sent the report.")
}

@Test func bothProvidersReceiveResolvedInstruction() async throws {
    let claude = try Claude(model: "fixture", key: "fixture", baseURL: "https://fixture.invalid/style-claude")
    let compatible = try OpenAICompatible(baseURL: "https://fixture.invalid/style-compatible", model: "fixture", key: "fixture")
    claude.configuration.protocolClasses = [StubTransport.self]
    compatible.configuration.protocolClasses = [StubTransport.self]
    let request = SuggestionRequest(text: "Sentence.", mode: .refine, style: StyleProfile(name: "Custom", instruction: "Use short sentences."))
    for provider: any SuggestionProvider in [claude as any SuggestionProvider, compatible] {
        _ = try await provider.suggest(request)
    }
}

@Test func claudeCatalogAndCustomVariableNames() async throws {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubTransport.self]
    #expect(try await Claude.models(key: "catalog-fixture", configuration: config) == ["a", "b"])
    let env = ["MY_KEY": "fixture", "MY_URL": "https://example.invalid", "MY_MODEL": "model"]
    #expect(try Claude.fromEnvironment(env) == nil)
    #expect(try Claude.fromEnvironment(env, keyName: "MY_KEY", baseName: "MY_URL", modelName: "MY_MODEL") != nil)
}
