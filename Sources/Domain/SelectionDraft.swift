import Foundation

/// Keep offsets into the captured rich document independent of edits made in the popup.
public struct SelectionDraft {
    public let source: SelectionDocument
    public private(set) var parts: [String]
    public let editableLayout: Bool

    public init(_ source: SelectionDocument, editableLayout: Bool) {
        self.source = source
        self.editableLayout = editableLayout
        parts = source.spans.map(\.original)
    }

    public func writable(_ index: Int) -> Bool {
        let kind = source.spans[index].kind
        return kind == nil || (editableLayout && kind == "layout")
    }

    public func displayed(_ index: Int) -> String {
        parts[index].replacingOccurrences(of: "\u{fffc}", with: "[Object]")
    }

    public mutating func replace(_ range: NSRange, with replacement: String) -> Bool {
        guard range.location != NSNotFound, !replacement.contains("\u{fffc}") else { return false }
        var offset = 0
        var edits: [(Int, NSRange)] = []
        for i in parts.indices {
            let length = displayed(i).utf16.count
            let slot = NSRange(location: offset, length: length)
            if range.length == 0 {
                if writable(i), range.location >= offset, range.location <= NSMaxRange(slot) {
                    edits.append((i, NSRange(location: range.location-offset, length: 0)))
                    break
                }
            } else {
                let hit = NSIntersectionRange(range, slot)
                if hit.length > 0 {
                    guard writable(i) else { return false }
                    edits.append((i, NSRange(location: hit.location-offset, length: hit.length)))
                }
            }
            offset += length
        }
        guard !edits.isEmpty, edits.reduce(0, { $0 + $1.1.length }) == range.length else { return false }
        for (n, edit) in edits.enumerated() {
            parts[edit.0] = (parts[edit.0] as NSString).replacingCharacters(in: edit.1, with: n == 0 ? replacement : "")
        }
        return true
    }

    public func projection() throws -> SelectionDocument {
        var offset = 0
        var locked: [(range: NSRange, kind: String)] = []
        var ends: [Int] = []
        for i in parts.indices {
            let length = parts[i].utf16.count
            if !writable(i), let kind = source.spans[i].kind, length > 0 {
                locked.append((NSRange(location: offset, length: length), kind))
            }
            offset += length
            ends.append(offset)
        }
        // Reparse the whole draft: a newly typed Markdown fence can cross original slots.
        return try SelectionDocument(parts.joined(), localObjects: locked, textBoundaries: ends)
    }

    public func restoredParts(document: SelectionDocument, result: [String]) throws -> [String] {
        guard document.spans.count == result.count else { throw SelectionDocument.Failure.invalidResponse }
        var index = 0
        return try parts.map { part in
            var remaining = part.utf16.count
            var restored = ""
            while remaining > 0 {
                guard index < result.count else { throw SelectionDocument.Failure.invalidResponse }
                remaining -= document.spans[index].original.utf16.count
                restored += result[index]
                index += 1
            }
            guard remaining == 0 else { throw SelectionDocument.Failure.invalidResponse }
            return restored
        }
    }
}
