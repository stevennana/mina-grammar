import Foundation
import Domain

/// Parse clipboard HTML as an inert local tree. Only text-node contents are candidates for
/// editing. No WebView, resource loader, alt text, URI or DOM attributes enter the projection.
final class SelectionHTML {
    private let tree: XMLDocument
    private var textNodes: [(range: NSRange, node: XMLNode)] = []
    private let body = NSMutableString(capacity: 256)
    private var objects: [(range: NSRange, kind: String)] = []

    init?(_ data: Data) {
        guard data.count <= 1_000_000, let raw = String(data: data, encoding: .utf8),
              !raw.localizedCaseInsensitiveContains("<!ENTITY"), !raw.localizedCaseInsensitiveContains("<!DOCTYPE"),
              let tree = try? XMLDocument(data: data, options: [.documentTidyHTML,.nodeLoadExternalEntitiesNever]),
              let root = tree.rootElement() else { return nil }
        self.tree = tree
        walk(root)
    }

    private func walk(_ node: XMLNode) {
        if node.kind == .text {
            let text = node.stringValue ?? ""
            textNodes.append((NSRange(location: body.length, length: (text as NSString).length), node))
            body.append(text)
            return
        }
        guard let el = node as? XMLElement else { return }
        let name = el.name?.lowercased() ?? ""
        if ["head","script","style","template"].contains(name) { return }
        let style = el.attribute(forName: "style")?.stringValue?.lowercased() ?? ""
        let code = ["pre","code","kbd","samp"].contains(name) || style.contains("monospace")
        if code || ["img","picture","svg","video","object","canvas","iframe","math","audio","embed"].contains(name) {
            let value = code ? (el.stringValue ?? "") : "\u{fffc}"
            objects.append((NSRange(location:body.length,length:(value as NSString).length), code ? "code" : "image"))
            body.append(value)
            if name == "pre" { body.append("\n") }
            return
        }
        if name == "br" { body.append("\n"); return }
        let block = ["div","p","li","tr","blockquote","section","article","h1","h2","h3","h4","h5","h6"].contains(name)
        if block, body.length > 0, !body.hasSuffix("\n") { body.append("\n") }
        for child in node.children ?? [] { walk(child) }
        if block, !body.hasSuffix("\n") { body.append("\n") }
    }

    func nativeRanges(for text: String) -> [(range: NSRange, kind: String)]? {
        guard !objects.isEmpty else { return [] }
        let length = (text as NSString).length
        let candidate = body as String
        guard candidate.utf16.elementsEqual(text.utf16) || candidate.utf16.elementsEqual((text + "\n").utf16),
              objects.allSatisfy({ NSMaxRange($0.range) <= length }) else { return nil }
        return objects
    }

    func selection() throws -> SelectionDocument {
        try SelectionDocument(body as String, localObjects: objects,
                              textBoundaries: textNodes.flatMap { [$0.range.location, NSMaxRange($0.range)] })
    }

    func result(document: SelectionDocument, parts: [String]) -> String? {
        var offset = body.length, index = textNodes.count
        var saved: [(XMLNode, String)] = []
        defer { for (node, original) in saved.reversed() { node.stringValue = original } }
        for (span, replacement) in zip(document.spans, parts).reversed() {
            // Replacements run from the end so original offsets remain valid within each node.
            offset -= (span.original as NSString).length
            guard span.original != replacement else { continue }
            while index > 0 && textNodes[index-1].range.location > offset { index -= 1 }
            guard index > 0 else { return nil }
            let (range, node) = textNodes[index-1]
            let size = (span.original as NSString).length
            guard offset+size <= NSMaxRange(range), let value = node.stringValue else { return nil }
            saved.append((node,value))
            node.stringValue = (value as NSString).replacingCharacters(in:NSRange(location:offset-range.location,length:size), with:replacement)
        }
        return tree.xmlString(options: .nodePreserveWhitespace)
    }
}
