import Foundation

/// Serial ownership of an editor location and the revision of the card shown for it.
@MainActor public final class PopupSession {
    public enum Phase { case idle, settling, badge, loading, ready, failed, applying, dismissed }
    public struct Ticket: Equatable {
        fileprivate let location: UUID
        fileprivate let revision: UUID
    }
    public private(set) var phase = Phase.idle
    public private(set) var target: (any EditorTarget)?
    private var location = UUID()
    private var revision = UUID()
    public init() {}

    public func track(_ target: (any EditorTarget)?) {
        location = UUID()
        self.target = target
        phase = target == nil ? .idle : .settling
    }
    public func dismiss(at target: (any EditorTarget)?) {
        track(target)
        phase = target == nil ? .idle : .dismissed
    }
    public func badge() { phase = .badge }
    public func request() -> Ticket {
        revision = UUID()
        phase = .loading
        return Ticket(location: location, revision: revision)
    }
    public func accepts(_ ticket: Ticket) -> Bool {
        ticket.location == location && ticket.revision == revision && cardVisible
    }
    public var cardVisible: Bool { [.loading, .ready, .failed].contains(phase) }
    public func finish(_ ticket: Ticket, success: Bool) {
        if accepts(ticket) { phase = success ? .ready : .failed }
    }
    public func ownsApply(_ ticket: Ticket) -> Bool {
        phase == .applying && ticket.location == location && ticket.revision == revision
    }
    public func beginApply(_ ticket: Ticket) -> Bool {
        guard phase == .ready, accepts(ticket) else { return false }
        phase = .applying
        return true
    }
}
