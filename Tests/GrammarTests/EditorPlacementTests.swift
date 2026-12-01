import Application
import CoreGraphics
import Testing

@Test func editorPlacementDistinguishesCharacterAndFieldCoordinates() {
    let field = CGRect(x: 10, y: 20, width: 300, height: 80)
    let character = CGRect(x: 30, y: 40, width: 8, height: 18)
    let exact = EditorPlacement.resolve(character: character, field: field)
    #expect(exact?.kind == .character && exact?.rect == character)
    let edge = EditorPlacement.resolve(character: nil, field: field)
    #expect(edge?.kind == .fieldEdge && edge?.rect == CGRect(x: 309, y: 99, width: 1, height: 1))
    #expect(EditorPlacement.resolve(character: character.offsetBy(dx: 0, dy: 100), field: field, manual: character) == nil)
    #expect(EditorPlacement.resolve(character: nil, field: nil) == nil)
    #expect(EditorPlacement.resolve(character: nil, field: nil, manual: character)?.kind == .manual)
}
