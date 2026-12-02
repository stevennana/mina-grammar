import CoreGraphics
import Foundation

public struct EditorPlacement {
    public enum Kind: String { case character, endpoints, paragraph, fieldEdge, manual }
    public let kind: Kind
    public let rect: CGRect

    public static func resolve(for target: any EditorTarget, manual: CGRect? = nil) -> Self? {
        let field = target.fieldFrame
        let text = target.text as NSString
        let visible = CharacterSet.newlines.inverted
        let start = text.rangeOfCharacter(from: visible)
        guard start.location != NSNotFound else { return nil }
        let firstRange = text.rangeOfComposedCharacterSequence(at: start.location)
        let last = text.rangeOfCharacter(from: visible, options: .backwards)
        let lastRange = text.rangeOfComposedCharacterSequence(at: last.location)
        let range = NSRange(location: firstRange.location, length: NSMaxRange(lastRange) - firstRange.location)
        let multiline = text.rangeOfCharacter(from: .newlines, range: range).location != NSNotFound
        func placed(_ bounds: CGRect, as kind: Kind) -> Self? {
            if let field {
                // Do not pin an offscreen top or bottom line to a visible field edge.
                guard field.intersects(bounds), bounds.minX >= field.minX - 1, bounds.maxY <= field.maxY + 1, bounds.minY >= field.minY - 1 else { return nil }
            }
            return Self(kind: kind, rect: bounds)
        }

        let first = target.characterBounds(firstRange)
        if let first, field?.intersects(first) == false { return nil }
        let full = range == firstRange ? first : target.characterBounds(range)
        if let full, let first, full.height > first.height + 1, full.intersects(first) {
            return placed(full, as: .character)
        }
        if let first {
            if !multiline, let full, full.contains(first), full.height <= first.height + 1,
               full.width > first.width + 1 { return placed(first, as: .character) }
            if range != firstRange, let end = target.characterBounds(lastRange), end.maxY <= first.minY + 1 {
                return placed(first.union(end), as: .endpoints)
            }
            if !multiline { return placed(first, as: .character) }
        } else if let full { return placed(full, as: .character) }
        if let paragraph = target.paragraphBounds(range) { return placed(paragraph, as: .paragraph) }
        if let field, !field.isEmpty {
            return Self(kind: .fieldEdge, rect: CGRect(x: field.maxX - 1, y: multiline ? field.minY : field.maxY - 1, width: 1, height: 1))
        }
        return manual.map { Self(kind: .manual, rect: $0) }
    }
}

/// Fixed event names only; the installed test harness counts these on its private stderr.
public enum EditorTestEvent: String {
    case selectionShortcutReady, selectionInvoked, selectionBlocked
    case writeConfirmed, writeUnconfirmed
    case staleFeedbackSkipped, readBody, request, apply, directWrite, pasteWrite, character, endpoints, paragraph, fieldEdge, manual, secureSkipped, excludedSkipped
    private static let enabled = CommandLine.arguments.contains("--editor-e2e")
    public func emit() {
        if Self.enabled { FileHandle.standardError.write(Data("MG_EDITOR \(rawValue)\n".utf8)) }
    }
}
