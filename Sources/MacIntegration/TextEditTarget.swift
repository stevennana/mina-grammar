import Application

final class TextEditTarget: AXSelectionWritableTarget {
    static let bundleID = "com.apple.TextEdit"
    override var diagnosticEditor: DiagnosticEditor { .textEdit }
}
