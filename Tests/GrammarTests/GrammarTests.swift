import Testing
import Foundation
import Application
import Domain
import AIIntegration

@Test func utf16Selection() throws {
    let source = "🙂 Hello. \u{B3D9}\u{C77C}\u{D55C} \u{BB38}\u{C7A5}. \u{B3D9}\u{C77C}\u{D55C} \u{BB38}\u{C7A5}."
    let expected = (source as NSString).range(of: "\u{B3D9}\u{C77C}\u{D55C} \u{BB38}\u{C7A5}.", options: .backwards)
    #expect(Sentence.range(in: source, selection: expected) == expected)
    #expect(Sentence.range(in: source, selection: NSRange(location: expected.location + 2, length: 0)) == expected)
    #expect(Sentence.range(in: source, selection: NSRange(location: NSNotFound, length: 0)) == nil)
    #expect(WritingMode.automatic("PR \u{B9AC}\u{BDF0} \u{BD80}\u{D0C1}\u{D569}\u{B2C8}\u{B2E4}") == .translate)
}

@Test(arguments: ["\n", "\r\n", "\u{2029}"])
func preservesParagraphBoundary(separator: String) throws {
    let sentence = "\u{BAA9}\u{C694}\u{C77C}\u{AE4C}\u{C9C0} \u{CD08}\u{C548}\u{C744} \u{BCF4}\u{B0B4} \u{C8FC}\u{C138}\u{C694}."
    let text = ["Keep this line.", sentence, "Keep the last line."].joined(separator: separator)
    let expected = (text as NSString).range(of: sentence)
    #expect(Sentence.range(in: text, selection: NSRange(location: expected.location + 3, length: 0)) == expected)
}

@Test func caretAtSentenceStartAndDocumentEnd() {
    let text = "Before. Second sentence."
    let second = (text as NSString).range(of:"Second sentence.")
    for offset in [second.location, NSMaxRange(second)] {
        #expect(Sentence.range(in:text, selection:NSRange(location:offset,length:0)) == second)
    }
}

@Test func endpointValidation() throws {
    for url in ["http://localhost", "https://user@example.com", "https://example.com?token=x"] {
        #expect(throws: SuggestionFailure.self) { try Claude(model: "model", key: "example", baseURL: url) }
    }
    #expect(try Claude.fromEnvironment([:]) == nil)
}

@Test @MainActor func replacedRequestCannotPublish() async {
    let session = SuggestionSession()
    await withCheckedContinuation { continuation in
        session.start("She have sent the report.", mode: .correct, provider: Examples()) { _ in Issue.record("Obsolete response") }
        session.start("\u{AE08}\u{C694}\u{C77C}\u{AE4C}\u{C9C0} \u{CD08}\u{C548} \u{ACF5}\u{C720}\u{D574} \u{C8FC}\u{C2E4} \u{C218} \u{C788}\u{C744}\u{AE4C}\u{C694}?", mode: .translate, provider: Examples()) {
            #expect((try? $0.get()) == "Could you share the draft by Friday?")
            continuation.resume()
        }
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["LIGHT_GRAMMAR_LIVE_TEST"] == "1"))
func liveProvider() async throws {
    let env = ProcessInfo.processInfo.environment
    if (env["ANTHROPIC_BASE_URL"] ?? "https://api.anthropic.com").trimmingCharacters(in: CharacterSet(charactersIn: "/")) == "https://api.anthropic.com",
       let key = env["ANTHROPIC_API_KEY"] {
        #expect(try await !Claude.models(key: key).isEmpty)
    }
    let provider = try #require(try Claude.fromEnvironment())
    let corrected = try await provider.suggest("She have sent the report.", mode: .correct)
    #expect(corrected.trimmingCharacters(in: .whitespacesAndNewlines) == "She has sent the report.")
    let translation = try await provider.suggest("\u{AE08}\u{C694}\u{C77C}\u{AE4C}\u{C9C0} \u{CD08}\u{C548} \u{ACF5}\u{C720}\u{D574} \u{C8FC}\u{C2E4} \u{C218} \u{C788}\u{C744}\u{AE4C}\u{C694}?", mode: .translate)
    #expect(translation.localizedCaseInsensitiveContains("Friday") && translation.localizedCaseInsensitiveContains("draft"))
    let refined = try await provider.suggest("I just wanted to ask if you could send the draft by Friday.", mode: .refine)
    #expect(refined.localizedCaseInsensitiveContains("draft") && refined.localizedCaseInsensitiveContains("Friday"))
}

@Test @MainActor func popupRejectsOldActionsAndDoubleApply() {
    let popup = PopupSession()
    let first = popup.request()
    let retry = popup.request()
    popup.finish(first, success: true)
    #expect(popup.phase == .loading)
    #expect(!popup.accepts(first))
    popup.finish(retry, success: true)
    #expect(popup.beginApply(retry))
    #expect(!popup.beginApply(retry))
    popup.track(nil)
    let next = popup.request()
    popup.finish(retry, success: false)
    #expect(popup.phase == .loading && popup.accepts(next))
    popup.dismiss(at: nil)
    #expect(!popup.accepts(next))
}

@Test @MainActor func dismissedRequestCannotReopenCard() async throws {
    let session = SuggestionSession()
    let popup = PopupSession()
    let ticket = popup.request()
    session.start("She have sent the report.", mode: .correct, provider: Examples(delayMilliseconds: 50)) { _ in
        Issue.record("A cancelled provider completion reached the presentation layer")
    }
    await Task.yield()
    popup.dismiss(at: nil)
    session.cancel()
    try await Task.sleep(nanoseconds: 100_000_000)
    #expect(!popup.accepts(ticket))
}
