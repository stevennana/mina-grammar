import Foundation
@testable import MacIntegration
import Testing

@Test func chromeSelectionWithParagraphSeparators() {
    let body = "Before.\nSample 🙂.\nAfter."
    let expected = (body as NSString).range(of:"Sample 🙂.")
    #expect(ChromeSelectionRange.resolve(body:body,raw:expected,selected:"Sample 🙂.") == expected)
    #expect(ChromeSelectionRange.resolve(body:body,raw:NSRange(location:7,length:expected.length),selected:"Sample 🙂.") == expected)
    #expect(ChromeSelectionRange.resolve(body:body,raw:NSRange(location:7,length:expected.length),selected:"mismatch") == nil)
    #expect(ChromeSelectionRange.resolve(body:"X\naaaa",raw:NSRange(location:2,length:1),selected:"a") == nil)
    #expect(ChromeSelectionRange.resolve(body:body,raw:NSRange(location:NSNotFound,length:1),selected:"X") == nil)
}

@Test func chromeCaretUsesOwningRunAtParagraphBoundary() {
    let body = "Before.\nNext."
    #expect(ChromeSelectionRange.expandedOffset(7, in:body) == 8)
    #expect(ChromeSelectionRange.caret(in:body,candidates:[7,8],run:"Next.",prefix:"") == 8)
    #expect(ChromeSelectionRange.caret(in:body,candidates:[7,8],run:"Before.",prefix:"Before.") == 7)
    #expect(ChromeSelectionRange.caret(in:"aaaa",candidates:[1,2],run:"aa",prefix:"a") == nil)
}
