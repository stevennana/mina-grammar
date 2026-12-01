import CoreGraphics
import Foundation

public struct EditorPlacement {
    public enum Kind: String { case character, fieldEdge, manual }
    public let kind: Kind
    public let rect: CGRect

    public static func resolve(character: CGRect?, field: CGRect?, manual: CGRect? = nil) -> Self? {
        if let character {
            guard field?.intersects(character) != false else { return nil }
            return Self(kind: .character, rect: character)
        }
        if let field, !field.isEmpty {
            return Self(kind: .fieldEdge, rect: CGRect(x: field.maxX - 1, y: field.maxY - 1, width: 1, height: 1))
        }
        return manual.map { Self(kind: .manual, rect: $0) }
    }
}

/// Fixed event names only; the installed test harness counts these on its private stderr.
public enum EditorTestEvent: String {
    case staleFeedbackSkipped, readBody, request, apply, directWrite, pasteWrite, character, fieldEdge, manual, secureSkipped, excludedSkipped
    private static let enabled = CommandLine.arguments.contains("--editor-e2e")
    public func emit() {
        if Self.enabled { FileHandle.standardError.write(Data("MG_EDITOR \(rawValue)\n".utf8)) }
    }
}
