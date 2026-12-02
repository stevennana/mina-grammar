import Application
import CoreGraphics
import Foundation
import Testing

private struct PlacementFixture: EditorTarget {
    let text: String
    var selected = true
    let diagnosticEditor = DiagnosticEditor.other
    let sourceAppID = "fixture"
    var fieldFrame: CGRect? = CGRect(x: 0, y: 0, width: 300, height: 120)
    var paragraph: CGRect? = nil
    let geometry: (NSRange) -> CGRect?
    func matches(_ other: any EditorTarget) -> Bool { false }
    func paragraphBounds(_ relativeRange: NSRange) -> CGRect? { paragraph }
    func characterBounds(_ relativeRange: NSRange) -> CGRect? { geometry(relativeRange) }
    func apply(_ replacement: String, excluding: Set<String>) -> ApplyResult { .writeFailed }
}

@Test func selectionUsesBottomLeftBounds() {
    let text = "Typoo\r\nLast 🙂\r\n"
    let end = (text as NSString).range(of: "🙂")
    let top = CGRect(x: 30, y: 80, width: 25, height: 16)
    let bottom = CGRect(x: 120, y: 60, width: 12, height: 16)
    let target = PlacementFixture(text: text) { $0 == end ? bottom : top }
    #expect(EditorPlacement.resolve(for: target)?.rect == top.union(bottom))
    let missing = PlacementFixture(text: text) { _ in nil }
    #expect(EditorPlacement.resolve(for: missing)?.rect.minY == 0)
    let single = PlacementFixture(text: "Typoo here") { $0.location == 0 ? top : CGRect(x: 100, y: 80, width: 8, height: 16) }
    #expect(EditorPlacement.resolve(for: single)?.rect == top)
    let wrapped = PlacementFixture(text: "Typoo here") { $0.location == 9 ? bottom : top }
    #expect(EditorPlacement.resolve(for: wrapped)?.rect == top.union(bottom))
    #expect(EditorPlacement.resolve(for: wrapped)?.kind == .endpoints)
}

@Test func paragraphEstimateAndOffscreenStart() {
    let bounds = CGRect(x: 25, y: 30, width: 140, height: 18)
    let estimated = PlacementFixture(text: "Second sentence.", paragraph: bounds) { _ in nil }
    #expect(EditorPlacement.resolve(for: estimated)?.kind == .paragraph)
    #expect(EditorPlacement.resolve(for: estimated)?.rect == bounds)
    let scrolled = PlacementFixture(text: "One\nTwo", paragraph: bounds) { $0.location == 0 ? bounds.offsetBy(dx: 0, dy: 150) : nil }
    #expect(EditorPlacement.resolve(for: scrolled) == nil)
}

@Test func unavailableBoundsUseFieldOrExplicitManualAnchor() {
    var target = PlacementFixture(text: "One line.") { _ in nil }
    #expect(EditorPlacement.resolve(for: target)?.kind == .fieldEdge)
    #expect(EditorPlacement.resolve(for: target)?.rect.maxY == target.fieldFrame?.maxY)
    target.fieldFrame = nil
    #expect(EditorPlacement.resolve(for: target) == nil)
    let mouse = CGRect(x: 100, y: 20, width: 1, height: 1)
    #expect(EditorPlacement.resolve(for: target, manual: mouse)?.rect == mouse)
}
