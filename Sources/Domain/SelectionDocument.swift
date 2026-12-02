import Foundation
import cmark_gfm

/// Only source-verified literal prose nodes are eligible for transmission. Everything between
/// them (including reference definitions that disappear from the AST) stays in local memory.
public struct SelectionDocument {
    public struct Span: Identifiable {
        public let id: Int
        public let original: String
        public let kind: String?
        public var editable: Bool { kind == nil }
    }
    public var spans: [Span]
    public enum Failure: Error { case invalidRange, tooLarge, invalidResponse }
    public init(_ body: String, selection: NSRange? = nil,
                localObjects: [(range: NSRange, kind: String)] = [], textBoundaries: [Int] = []) throws {
        guard body.utf8.count <= 512_000 else { throw Failure.tooLarge }
        let source = body as NSString
        let selected = selection ?? NSRange(location: 0, length: source.length)
        guard selected.location >= 0, selected.length >= 0, selected.location <= source.length,
              selected.length <= source.length - selected.location else { throw Failure.invalidRange }
        let bytes = Array(body.utf8)
        var starts = [0]
        for i in bytes.indices {
            if bytes[i] == 10 || (bytes[i] == 13 && (i+1 == bytes.count || bytes[i+1] != 10)) { starts.append(i+1) }
        }
        var pieces: [Span] = []
        func append(_ range: NSRange, kind: String?) {
            let clipped = NSIntersectionRange(selected, range)
            guard clipped.length > 0 else { return }
            let value = source.substring(with: clipped)
            pieces.append(Span(id: pieces.count, original: value, kind: kind))
        }
        var cursor = 0
        func gap(to end: Int) {
            guard cursor < end else { return }
            let range = NSRange(location: cursor, length: end-cursor)
            let value = source.substring(with: range)
            let kind: String
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { kind = "layout" }
            else if value.contains("![") || value.contains("\u{fffc}") || value.localizedCaseInsensitiveContains("data:image/") { kind = "image" }
            else if value.contains("`") || value.contains("~~~") || value.hasPrefix("    ") { kind = "code" }
            else { kind = "protected" }
            append(range, kind: kind)
            cursor = end
        }
        guard let root = body.withCString({ cmark_parse_document($0, bytes.count, CMARK_OPT_SOURCEPOS) }) else { throw Failure.invalidRange }
        defer { cmark_node_free(root) }
        var html = false
        func visit(_ node: UnsafeMutablePointer<cmark_node>) {
            switch cmark_node_get_type(node) {
            case CMARK_NODE_IMAGE, CMARK_NODE_LINK, CMARK_NODE_CODE, CMARK_NODE_CODE_BLOCK: return
            case CMARK_NODE_HTML_INLINE, CMARK_NODE_HTML_BLOCK: html = true; return
            case CMARK_NODE_TEXT:
                let line = Int(cmark_node_get_start_line(node))-1
                let column = Int(cmark_node_get_start_column(node))-1
                guard starts.indices.contains(line), column >= 0, let raw = cmark_node_get_literal(node) else { return }
                let literal = String(cString: raw)
                let start = starts[line]+column, end = start+literal.utf8.count
                guard start <= end, end <= bytes.count, bytes[start..<end].elementsEqual(literal.utf8),
                      !literal.contains("!["), !literal.contains("`"), !literal.localizedCaseInsensitiveContains("data:image/"),
                      let a = String.Index(body.utf8.index(body.utf8.startIndex, offsetBy: start), within: body),
                      let b = String.Index(body.utf8.index(body.utf8.startIndex, offsetBy: end), within: body) else { return }
                let range = NSRange(a..<b, in: body)
                guard range.location >= cursor else { return }
                gap(to: range.location)
                append(range, kind: nil)
                cursor = NSMaxRange(range)
            default:
                var child = cmark_node_first_child(node)
                while let current = child { visit(current); child = cmark_node_next(current) }
            }
        }
        visit(root)
        if html {
            pieces.removeAll()
            cursor = 0
        }
        gap(to: source.length)
        // Split verified Markdown spans at rich-text node and attachment boundaries.
        // Offsets in localObjects are relative to the selection presented to the user.
        var protected = localObjects
        var search = selected
        while search.length > 0 {
            let found = source.range(of: "\u{fffc}", options: .literal, range: search)
            if found.location == NSNotFound { break }
            protected.append((NSRange(location: found.location-selected.location, length: found.length), "image"))
            search = NSRange(location:NSMaxRange(found), length:NSMaxRange(selected)-NSMaxRange(found))
        }
        let boundaries = Set(textBoundaries + protected.flatMap { [$0.range.location, NSMaxRange($0.range)] }).sorted()
        if boundaries.isEmpty {
            spans = Self.preserveSpacing(pieces)
            return
        }
        var split: [Span] = []
        var offset = 0
        var next = 0
        let objects = protected.sorted { $0.range.location < $1.range.location }
        var object = 0
        for piece in pieces {
            let value = piece.original as NSString
            let stop = offset + value.length
            var start = offset
            while start < stop {
                while next < boundaries.count && boundaries[next] <= start { next += 1 }
                while object < objects.count && NSMaxRange(objects[object].range) <= start { object += 1 }
                let end = next < boundaries.count ? min(stop, boundaries[next]) : stop
                let kind = object < objects.count && NSLocationInRange(start, objects[object].range) ? objects[object].kind : piece.kind
                split.append(Span(id: split.count, original: value.substring(with: NSRange(location:start-offset,length:end-start)),
                                  kind: kind))
                start = end
            }
            offset = stop
        }
        spans = Self.preserveSpacing(split)
    }

    /// Keep spaces around inline objects even if an editor model trims its response.
    private static func preserveSpacing(_ input: [Span]) -> [Span] {
        var result: [Span] = []
        func push(_ text: String, kind: String?) {
            if !text.isEmpty { result.append(Span(id: result.count, original: text, kind: kind)) }
        }
        let content = CharacterSet.whitespacesAndNewlines.inverted
        for span in input {
            guard span.kind == nil else { push(span.original, kind: span.kind); continue }
            let value = span.original as NSString
            let start = value.rangeOfCharacter(from: content)
            guard start.location != NSNotFound else { push(span.original, kind: "layout"); continue }
            let end = NSMaxRange(value.rangeOfCharacter(from: content, options: .backwards))
            push(value.substring(to: start.location), kind: "layout")
            push(value.substring(with: NSRange(location: start.location, length: end-start.location)),
                 kind: nil)
            push(value.substring(from: end), kind: "layout")
        }
        return result
    }

    public var hasProse: Bool { spans.contains { $0.editable && !$0.original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }

    public func wireText() throws -> String {
        let rows: [[String: String]] = spans.compactMap { span in
            if span.editable { return ["id": "t\(span.id)", "text": span.original] }
            if span.kind == "layout" {
                let separators = span.original.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines)
                guard separators.count > 1 else { return nil }
                return ["id": "p\(span.id)", "omit": separators.count > 2 ? "paragraph break" : "line break"]
            }
            return ["id": "p\(span.id)", "omit": span.kind ?? "protected"]
        }
        let data = try JSONEncoder().encode(rows)
        guard hasProse, data.count <= 48_000 else { throw Failure.tooLarge }
        return String(decoding: data, as: UTF8.self)
    }

    public func restore(_ response: String) throws -> [String] {
        let editable = spans.filter(\.editable)
        var json = response.trimmingCharacters(in: .whitespacesAndNewlines)
        if json.hasPrefix("```json\n"), json.hasSuffix("\n```") {
            json = String(json.dropFirst(8).dropLast(4))
        }
        guard let rows = try? JSONDecoder().decode([[String:String]].self, from: Data(json.utf8)),
              rows.count == editable.count else { throw Failure.invalidResponse }
        var output = spans.map(\.original)
        for (row, span) in zip(rows, editable) {
            guard row.count == 2, row["id"] == "t\(span.id)", let text = row["text"],
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !text.contains("\u{fffc}"),
                  text.rangeOfCharacter(from: .newlines) == nil else { throw Failure.invalidResponse }
            output[span.id] = text
        }
        return output
    }
}
