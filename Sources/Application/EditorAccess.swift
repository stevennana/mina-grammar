import Foundation

/// An editor-owned snapshot. The adapter controls identity, geometry and replacement.
public enum ApplyResult: Equatable { case success, changed, permission, writeFailed, uncertain }

public protocol EditorTarget {
    var diagnosticEditor: DiagnosticEditor { get }
    var sourceAppID: String { get }
    var text: String { get }
    var selected: Bool { get }
    var fieldFrame: CGRect? { get }
    func matches(_ other: any EditorTarget) -> Bool
    func ownsApplyFeedback(at current: any EditorTarget) -> Bool
    func characterBounds(_ relativeRange: NSRange) -> CGRect?
    func paragraphBounds(_ relativeRange: NSRange) -> CGRect?
    @MainActor func apply(_ replacement: String, excluding: Set<String>) async -> ApplyResult
}

public extension EditorTarget {
    func paragraphBounds(_ relativeRange: NSRange) -> CGRect? { nil }
    func ownsApplyFeedback(at current: any EditorTarget) -> Bool { matches(current) }
}

public protocol EditorAccess: AnyObject {
    var hasPermission: Bool { get }
    var needsPolling: Bool { get }
    var onEdit: (() -> Void)? { get set }
    func snapshot(excluding: Set<String>, requireFresh: Bool) -> (any EditorTarget)?
    func capture(excluding: Set<String>) -> (any EditorTarget)?
    func stop()
}
