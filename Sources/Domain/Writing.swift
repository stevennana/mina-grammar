import Foundation

public enum WritingMode: String, CaseIterable, Codable {
    case translate = "영어로"
    case correct = "교정"
    case refine = "다듬기"

    public static func automatic(_ text: String) -> Self {
        text.range(of: "[가-힣ㄱ-ㅎㅏ-ㅣᄀ-ᇿ]", options: .regularExpression) == nil ? .correct : .translate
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
            if NSLocationInRange(selection.location, enclosing) || NSMaxRange(range) == selection.location {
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
