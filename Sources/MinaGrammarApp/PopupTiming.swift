import Foundation

/// Opt-in benchmark stream. Only event types and monotonic timestamps are emitted.
enum PopupTiming {
    enum Event: String { case badge, loading, hideAX, hidePoll, hideActivation }
    static let enabled = CommandLine.arguments.contains("--measure-popup")

    static func start() -> UInt64? { enabled ? DispatchTime.now().uptimeNanoseconds : nil }
    static func end(_ event: Event, since start: UInt64?) {
        guard let start else { return }
        let end = DispatchTime.now().uptimeNanoseconds
        FileHandle.standardError.write(Data("MG_TIMING \(event.rawValue) \(start) \(end)\n".utf8))
    }
}
