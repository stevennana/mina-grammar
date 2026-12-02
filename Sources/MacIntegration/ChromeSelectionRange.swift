import Foundation

/// Chrome rich editors may count paragraph glyphs in AXSelectedTextRange while AXValue
/// inserts LF separators. Use the selected text to corroborate a document-relative range.
enum ChromeSelectionRange {
    static func expandedOffset(_ offset: Int, in body: String) -> Int? {
        var position = 0
        for (i, unit) in body.utf16.enumerated() where unit != 10 {
            if position == offset { return i }
            position += 1
        }
        return position == offset ? body.utf16.count : nil
    }

    static func caret(in body: String, candidates: [Int], run: String, prefix: String) -> Int? {
        guard !run.isEmpty, run.utf16.starts(with:prefix.utf16) else { return nil }
        let value = body as NSString
        let matches = Set(candidates).filter { index in
            let start = index - prefix.utf16.count
            guard start >= 0, start <= value.length, run.utf16.count <= value.length - start else { return false }
            return value.substring(with:NSRange(location:start,length:run.utf16.count)).utf16.elementsEqual(run.utf16)
        }
        return matches.count == 1 ? matches.first : nil
    }

    static func resolve(body: String, raw: NSRange, selected: String) -> NSRange? {
        let value = body as NSString
        guard raw.location >= 0, raw.length > 0, raw.location <= value.length,
              raw.length <= value.length - raw.location, !selected.isEmpty else { return nil }
        let literal = value.substring(with:raw).utf16.elementsEqual(selected.utf16) ? raw : nil
        guard body.contains("\n"), raw.length == selected.utf16.count, !selected.contains("\n") else { return literal }

        var nativeOffset = 0
        var start: Int?
        for (index, unit) in body.utf16.enumerated() where unit != 10 {
            if nativeOffset == raw.location { start = index }
            nativeOffset += 1
            if nativeOffset == NSMaxRange(raw), let start {
                let mapped = NSRange(location:start, length:index - start + 1)
                guard mapped.length == raw.length,
                      value.substring(with:mapped).utf16.elementsEqual(selected.utf16) else { return literal }
                if let literal, literal != mapped { return nil }
                return mapped
            }
        }
        return literal
    }
}
