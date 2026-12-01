import Application
@testable import AIIntegration
import Foundation
import Testing

private final class StubTransport: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        let scenario = url.pathComponents[1]
        if scenario == "offline" || scenario == "timeout" {
            client?.urlProtocol(self, didFailWithError: URLError(scenario == "offline" ? .notConnectedToInternet : .timedOut))
            return
        }
        if scenario == "contract" {
            var data = request.httpBody
            if data == nil, let stream = request.httpBodyStream {
                stream.open()
                defer { stream.close() }
                data = try? JSONSerialization.data(withJSONObject: JSONSerialization.jsonObject(with: stream))
            }
            let object = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            #expect(Set(object?.keys.map { $0 } ?? []) == Set(["model", "max_tokens", "system", "messages"]))
            #expect(object?["messages"] as? [[String: String]] == [["role": "user", "content": "She have sent the report."]])
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "fixture")
        }
        let status = Int(scenario) ?? 200
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Retry-After": "60"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let body: String
        switch scenario {
        case "contract": body = #"{"stop_reason":"end_turn","content":[{"type":"text","text":"She has sent the report."}]}"#
        case "truncated": body = #"{"stop_reason":"max_tokens","content":[{"type":"text","text":"Partial"}]}"#
        default: body = "{}"
        }
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Test(arguments: ["401","403","404","429","500","529","timeout","offline","truncated","malformed","400"])
func adapterRecovery(_ scenario: String) async throws {
    let provider = try Claude(model: "test", key: "fixture", baseURL: "https://fixture.invalid/" + scenario)
    provider.configuration.protocolClasses = [StubTransport.self]
    do {
        _ = try await provider.suggest("Example", mode: .correct)
        Issue.record("Fault returned a replacement")
    } catch let error as SuggestionFailure {
        switch scenario {
        case "401", "403": #expect(error == .authentication && error.recovery == .settings)
        case "404": #expect(error == .unavailableModel)
        case "429":
            guard case .rateLimited(let until) = error, let until else { Issue.record("Missing retry time"); return }
            #expect((55...61).contains(until.timeIntervalSinceNow))
        case "500", "529": #expect(error == .service && error.recovery == .retry(after: nil))
        case "timeout": #expect(error == .timeout)
        case "offline": #expect(error == .network)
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
