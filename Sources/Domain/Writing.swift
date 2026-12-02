import Foundation

public enum WritingMode: String, CaseIterable, Codable {
    case translate = "Translate"
    case correct = "Correct"
    case refine = "Refine"

    // Read incident records written before the English UI was introduced.
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        switch value {
        case "\u{C601}\u{C5B4}\u{B85C}": self = .translate
        case "\u{AD50}\u{C815}": self = .correct
        case "\u{B2E4}\u{B4EC}\u{AE30}": self = .refine
        default:
            guard let mode = Self(rawValue: value) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown writing mode")
            }
            self = mode
        }
    }

    public static func automatic(_ text: String) -> Self {
        text.range(of: "[\u{AC00}-\u{D7A3}\u{3131}-\u{314E}\u{314F}-\u{3163}\u{1100}-\u{11FF}]", options: .regularExpression) == nil ? .correct : .translate
    }
}

public enum Sentence {
    // Accessibility offsets count UTF-16 code units.
    public static func range(in text: String, selection: NSRange) -> NSRange? {
        let source = text as NSString
        guard selection.location >= 0, selection.length >= 0,
              selection.location <= source.length,
              selection.length <= source.length - selection.location else { return nil }
        if selection.length > 0 { return selection }
        var result: NSRange?
        source.enumerateSubstrings(in: NSRange(location: 0, length: source.length), options: .bySentences) { _, range, enclosing, stop in
            if NSLocationInRange(selection.location, enclosing) || (selection.location == source.length && NSMaxRange(range) == selection.location) {
                result = range
                stop.pointee = true
            }
        }
        guard let result else { return nil }
        let content = CharacterSet.whitespacesAndNewlines.inverted
        let first = source.rangeOfCharacter(from: content, options: [], range: result)
        guard first.location != NSNotFound else { return nil }
        let last = source.rangeOfCharacter(from: content, options: .backwards, range: result)
        return NSRange(location: first.location, length: NSMaxRange(last) - first.location)
    }
}
