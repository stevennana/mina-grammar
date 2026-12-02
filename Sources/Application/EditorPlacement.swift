import CoreGraphics
import Foundation

public struct EditorPlacement {
    public enum Kind: String { case character, fieldEdge, manual }
    public let kind: Kind
    public let rect: CGRect

    public static func resolve(for target: any EditorTarget, issue: NSRange?, manual: CGRect? = nil) -> Self? {
        let field = target.fieldFrame
        if target.selected {
            let text = target.text as NSString
            let last = text.rangeOfCharacter(from: CharacterSet.newlines.inverted, options: .backwards)
            if last.location != NSNotFound {
                let end = text.rangeOfComposedCharacterSequence(at: last.location)
                let throughEnd = NSRange(location: 0, length: NSMaxRange(end))
                if text.rangeOfCharacter(from: .newlines, range: throughEnd).location != NSNotFound {
                    return resolve(character: target.anchor(relativeRange: end), field: field, manual: manual, multiline: true)
                }
                if issue != nil, let first = target.anchor(relativeRange: text.rangeOfComposedCharacterSequence(at: 0)),
                   let final = target.anchor(relativeRange: end), final.maxY <= first.minY {
                    // A single paragraph can span multiple visual lines.
                    return resolve(character: final, field: field, manual: manual, multiline: true)
                }
            }
        }
        return resolve(character: target.anchor(relativeRange: issue), field: field, manual: manual)
    }

    public static func resolve(character: CGRect?, field: CGRect?, manual: CGRect? = nil, multiline: Bool = false) -> Self? {
        if let character {
            guard field?.intersects(character) != false else { return nil }
            return Self(kind: .character, rect: character)
        }
        if let field, !field.isEmpty {
            return Self(kind: .fieldEdge, rect: CGRect(x: field.maxX - 1, y: multiline ? field.minY : field.maxY - 1, width: 1, height: 1))
        }
        return manual.map { Self(kind: .manual, rect: $0) }
    }
}

/// Fixed event names only; the installed test harness counts these on its private stderr.
public enum EditorTestEvent: String {
    case selectionShortcutReady, selectionInvoked, selectionBlocked
    case staleFeedbackSkipped, readBody, request, apply, directWrite, pasteWrite, character, fieldEdge, manual, secureSkipped, excludedSkipped
    private static let enabled = CommandLine.arguments.contains("--editor-e2e")
    public func emit() {
        if Self.enabled { FileHandle.standardError.write(Data("MG_EDITOR \(rawValue)\n".utf8)) }
    }
}
