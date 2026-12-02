import Testing
import Foundation
import Domain
import Application
@testable import AIIntegration

private let mixedSelection = "We has updates.\r\n\r\n~~~swift\r\nCODE_CANARY\r\n~~~\r\n\r\nPlease checks this.\r\n\r\n![ALT_CANARY][figure]\r\n\r\n[figure]: https://example.invalid/URL_CANARY \"TITLE_CANARY\""

@Test func selectionProtectsAndRestoresOriginalSlices() throws {
    let doc = try SelectionDocument(mixedSelection)
    let wire = try doc.wireText()
    #expect(wire.contains("We has updates.") && wire.contains("Please checks this."))
    #expect(!wire.contains("CANARY"))
    let response = doc.spans.filter(\.editable).map { ["id":"t\($0.id)", "text":$0.original] }
    #expect(try doc.restore(String(decoding: JSONEncoder().encode(response), as: UTF8.self)).joined().utf8.elementsEqual(mixedSelection.utf8))
    #expect(throws: SelectionDocument.Failure.self) { try doc.restore("[]") }
    let partial = (mixedSelection as NSString).range(of: "CODE_CANARY")
    #expect(try !SelectionDocument(mixedSelection, selection: partial).hasProse)
}

@Test func selectionRejectsUnsafePayloads() throws {
    for value in ["Before `CODE_CANARY` after.", "Before\n\n    CODE_CANARY\n\nAfter",
                  "Before\n\n````\nCODE_CANARY\n```\nCODE_CANARY",
                  "Before\n\n![ALT_CANARY](data:image/png;base64,IMAGE_CANARY)\n\nAfter",
                  "Before\n\n<pre>\nCODE_CANARY\n</pre>"] {
        let doc = try SelectionDocument(value)
        if doc.hasProse { #expect(try !doc.wireText().contains("CANARY")) }
    }
}

private final class WireCapture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let body: Data
        if let data = request.httpBody { body = data }
        else if let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            body = (try? JSONSerialization.data(withJSONObject: JSONSerialization.jsonObject(with: stream))) ?? Data()
        } else { body = Data() }
        let payload = String(decoding: body, as: UTF8.self)
        #expect(payload.contains("Please checks this.") && payload.contains("We has updates."))
        #expect(!payload.contains("CANARY"))
        let result = request.url!.path.hasSuffix("/messages")
            ? #"{"stop_reason":"end_turn","content":[{"type":"text","text":"[]"}]}"#
            : #"{"choices":[{"finish_reason":"stop","message":{"content":"[]"}}]}"#
        client?.urlProtocol(self,didReceive: HTTPURLResponse(url:request.url!,statusCode:200,httpVersion:nil,headerFields:nil)!,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:Data(result.utf8)); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Test func bothSelectionTransportsSendOnlyProse() async throws {
    let claude = try Claude(model:"test", key:"fixture")
    let compatible = try OpenAICompatible(baseURL:"https://example.invalid", model:"test", key:"fixture")
    claude.configuration.protocolClasses = [WireCapture.self]
    compatible.configuration.protocolClasses = [WireCapture.self]
    let request = try SuggestionRequest(selection: SelectionDocument(mixedSelection), mode: .correct, style: .original)
    _ = try await claude.suggest(request)
    _ = try await compatible.suggest(request)
}

import AppKit
@testable import MacIntegration

@Test @MainActor func richAttachmentAndCodeAreLocal() throws {
    let text = NSMutableAttributedString(string:"We has updates.\n")
    text.append(NSAttributedString(string:"CODE_CANARY",attributes:[.font:NSFont.monospacedSystemFont(ofSize:12,weight:.regular)]))
    text.append(NSAttributedString(string:"\nPlease checks this.\n"))
    let bytes = Data(base64Encoded:"R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==")!
    let file = FileWrapper(regularFileWithContents: bytes)
    file.preferredFilename = "IMAGE_CANARY.gif"
    text.append(NSAttributedString(attachment:NSTextAttachment(fileWrapper:file)))
    let item = NSPasteboardItem()
    item.setData(try text.data(from:NSRange(location:0,length:text.length),documentAttributes:[.documentType:NSAttributedString.DocumentType.rtfd]), forType:.rtfd)
    guard case .captured(let capture) = try SelectionCapture.decode(item,target:nil) else { Issue.record("Missing rich preview"); return }
    let doc = capture.document
    #expect(try !doc.wireText().contains("CANARY"))
    #expect(try doc.wireText().contains("We has updates."))
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    #expect(capture.write(doc.spans.map { $0.original.replacingOccurrences(of:"We has",with:"We have") }, to:board))
    let data = try #require(board.data(forType:.rtfd))
    let result = try NSAttributedString(data:data,options:[.documentType:NSAttributedString.DocumentType.rtfd],documentAttributes:nil)
    let attachment = try #require(result.attribute(.attachment,at:result.length-1,effectiveRange:nil) as? NSTextAttachment)
    #expect(result.string.contains("We have updates.") && result.string.contains("CODE_CANARY"))
    #expect(attachment.fileWrapper?.regularFileContents == bytes)
}

@Test func modifiedResponseIDsAreRejected() throws {
    let doc = try SelectionDocument("First paragraph.\n\nSecond paragraph.")
    let rows = doc.spans.filter(\.editable).map { ["id":"t\($0.id)","text":$0.original] }
    for invalid in [Array(rows.reversed()), [rows[0],rows[0]], rows + [["id":"p1","text":"injected"]],
                    [rows[0],["id":rows[1]["id"]!, "text":" "]], [rows[0]], [rows[0], ["id":"x","text":"wrong"]]] {
        let response = String(decoding: try JSONEncoder().encode(invalid), as: UTF8.self)
        #expect(throws: SelectionDocument.Failure.self) { try doc.restore(response) }
    }
}

@Test func selectionRetainsWhitespaceAroundInlineCodeAndImages() throws {
    let original = "🙂 Please fix `SECRET` and see ![private](private.png) next."
    let doc = try SelectionDocument(original)
    let rows = doc.spans.filter(\.editable).map { ["id":"t\($0.id)", "text":$0.original.uppercased()] }
    let response = String(decoding: try JSONEncoder().encode(rows), as: UTF8.self)
    #expect(try doc.restore(response).joined() == "🙂 PLEASE FIX `SECRET` AND SEE ![private](private.png) NEXT.")
    #expect(try !doc.wireText().contains("SECRET"))
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["LIGHT_GRAMMAR_LIVE_TEST"] == "1"))
func liveClaudeProtectedSelection() async throws {
    let doc = try SelectionDocument(mixedSelection)
    let request = try SuggestionRequest(selection: doc, mode: .correct, style: .original)
    let provider = try #require(try Claude.fromEnvironment())
    let response = try await provider.suggest(request)
    let restored = try doc.restore(response)
    #expect(zip(doc.spans, restored).allSatisfy { $0.editable || $0.original.utf16.elementsEqual($1.utf16) })
    #expect(restored.joined().contains("We have updates.") && restored.joined().contains("Please check this."))
}

@Test func draftReparsesTypedMarkdownAndKeepsLocalObjects() throws {
    var draft = SelectionDraft(try SelectionDocument("First.\n\nSecond.\n\n![ALT_CANARY](img.png)"), editableLayout: true)
    let accepted = draft.replace(NSRange(location: 0, length: 15), with: "New prose.\n\n```\nCODE_CANARY\n```\n\nLast.")
    #expect(accepted)
    let changedImage = draft.replace(NSRange(location: draft.parts.joined().utf16.count-2, length: 1), with: "x")
    #expect(!changedImage)
    let doc = try draft.projection()
    #expect(try !doc.wireText().contains("CANARY"))
    let rows = doc.spans.filter(\.editable).map { ["id":"t\($0.id)", "text":$0.original.uppercased()] }
    let output = try doc.restore(String(decoding: JSONEncoder().encode(rows), as: UTF8.self))
    #expect(try draft.restoredParts(document: doc, result: output).joined() == "NEW PROSE.\n\n```\nCODE_CANARY\n```\n\nLAST.\n\n![ALT_CANARY](img.png)")
}
