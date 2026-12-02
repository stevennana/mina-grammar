import Foundation
import Application

final class TextEditTarget: AXTarget {
    static let bundleID = "com.apple.TextEdit"
    override var hasPlainSelectionContext: Bool {
        guard let id = documentID, let suffix = URL(string: id)?.pathExtension.lowercased() else { return false }
        return ["txt","md","markdown"].contains(suffix) && !text.contains("\u{fffc}")
    }
    override var diagnosticEditor: DiagnosticEditor { .textEdit }
}
