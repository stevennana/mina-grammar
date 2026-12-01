import AppKit
import Application
@testable import MacIntegration
import Testing

@Test func chooseMethodFromSurfaceEvidence() {
    #expect(InsertionMethod.choose(preferred: nil, directWriteReported: false) == .paste)
    #expect(InsertionMethod.choose(preferred: nil, directWriteReported: true) == .direct)
    #expect(InsertionMethod.choose(preferred: nil, directWriteReported: true, webContent: true) == .paste)
    #expect(InsertionMethod.choose(preferred: .paste, directWriteReported: true) == .paste)
    #expect(InsertionMethod.choose(preferred: .direct, directWriteReported: false) == .direct)
}

@Test @MainActor func restoreClipboardOnlyWhileOwned() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let dataType = NSPasteboard.PasteboardType("com.example.fixture")
    let first = NSPasteboardItem()
    first.setData(Data([0,1,255]), forType: dataType)
    first.setString("first", forType: .string)
    let second = NSPasteboardItem()
    second.setString("second", forType: .string)
    board.writeObjects([first, second])
    let lease = try #require(ClipboardLease(replacingWith: "replacement", on: board))
    #expect(lease.restore())
    #expect(board.pasteboardItems?.count == 2)
    #expect(board.data(forType: dataType) == Data([0,1,255]))
    #expect(board.pasteboardItems?.last?.string(forType: .string) == "second")
    let next = try #require(ClipboardLease(replacingWith: "replacement", on: board))
    board.clearContents()
    board.setString("new user copy", forType: .string)
    #expect(next.restore())
    #expect(board.string(forType: .string) == "new user copy")
}
