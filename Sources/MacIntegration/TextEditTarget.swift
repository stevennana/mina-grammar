import Application

final class TextEditTarget: AXTarget {
    static let bundleID = "com.apple.TextEdit"
    override var diagnosticEditor: DiagnosticEditor { .textEdit }
}
