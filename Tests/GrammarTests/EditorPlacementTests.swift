import Application
import CoreGraphics
import Foundation
import Testing

@Test func editorPlacementDistinguishesCharacterAndFieldCoordinates() {
    let field = CGRect(x: 10, y: 20, width: 300, height: 80)
    let character = CGRect(x: 30, y: 40, width: 8, height: 18)
    let exact = EditorPlacement.resolve(character: character, field: field)
    #expect(exact?.kind == .character && exact?.rect == character)
    let edge = EditorPlacement.resolve(character: nil, field: field)
    #expect(edge?.kind == .fieldEdge && edge?.rect == CGRect(x: 309, y: 99, width: 1, height: 1))
    let bottom = EditorPlacement.resolve(character: nil, field: field, multiline: true)
    #expect(bottom?.kind == .fieldEdge && bottom?.rect == CGRect(x: 309, y: 20, width: 1, height: 1))
    #expect(EditorPlacement.resolve(character: character.offsetBy(dx: 0, dy: 100), field: field, manual: character) == nil)
    #expect(EditorPlacement.resolve(character: nil, field: nil) == nil)
    #expect(EditorPlacement.resolve(character: nil, field: nil, manual: character)?.kind == .manual)
}

private struct PlacementFixture: EditorTarget {
    let text: String
    var selected = true
    let diagnosticEditor = DiagnosticEditor.other
    let sourceAppID = "fixture"
    let fieldFrame: CGRect? = CGRect(x: 0, y: 0, width: 300, height: 120)
    let geometry: (NSRange?) -> CGRect?
    func matches(_ other: any EditorTarget) -> Bool { false }
    func anchor(relativeRange: NSRange?) -> CGRect? { geometry(relativeRange) }
    func apply(_ replacement: String, excluding: Set<String>) -> ApplyResult { .writeFailed }
}

@Test func selectedMultilineBadgeUsesLastGraphemeBeforeTrailingLineBreak() {
    let text = "Typoo\r\nLast 🙂\r\n"
    let end = (text as NSString).range(of: "🙂")
    let issue = NSRange(location: 0, length: 5)
    let top = CGRect(x: 30, y: 80, width: 25, height: 16)
    let bottom = CGRect(x: 120, y: 60, width: 12, height: 16)
    let target = PlacementFixture(text: text) { $0 == end ? bottom : top }
    #expect(EditorPlacement.resolve(for: target, issue: issue)?.rect == bottom)
    let missing = PlacementFixture(text: text) { _ in nil }
    #expect(EditorPlacement.resolve(for: missing, issue: issue)?.rect.minY == 0)
    let single = PlacementFixture(text: "Typoo here") { $0 == issue ? top : CGRect(x: 100, y: 80, width: 8, height: 16) }
    #expect(EditorPlacement.resolve(for: single, issue: issue)?.rect == top)
    let wrapped = PlacementFixture(text: "Typoo here") { $0?.location == 9 ? bottom : top }
    #expect(EditorPlacement.resolve(for: wrapped, issue: issue)?.rect == bottom)
}
