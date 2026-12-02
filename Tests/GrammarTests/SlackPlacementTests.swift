import Foundation
@testable import MacIntegration
import Testing

@Test func quillParagraphsWithImplicitSeparators() {
    let lines = ["Hello", "Second paragraph.", "Second paragraph."]
    #expect(SlackTarget.paragraphs(lines, offset: NSRange(location:5,length:6), selectedText:"Second") == 1...1)
    #expect(SlackTarget.paragraphs(lines, offset: NSRange(location:24,length:6), selectedText:"Second") == 2...2)
    #expect(SlackTarget.paragraphs(lines, offset: NSRange(location:0,length:22), selectedText:"HelloSecond paragraph.") == 0...1)
    #expect(SlackTarget.paragraphs(lines, offset: NSRange(location:2,length:6), selectedText:"Second") == nil)
}
