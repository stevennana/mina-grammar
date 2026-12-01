import Foundation

public enum AppActions: String, Codable {
    case copy, insert, both
    public var canCopy: Bool { self != .insert }
    public var canInsert: Bool { self != .copy }
}

public struct AppActionPolicy {
    public var excluded: Set<String>
    public var overrides: [String: AppActions]
    public let insertCapable: Set<String>
    public init(excluded: Set<String>, overrides: [String: AppActions], insertCapable: Set<String>) {
        self.excluded = excluded
        self.overrides = overrides
        self.insertCapable = insertCapable
    }
    public func preference(for id: String) -> AppActions {
        guard insertCapable.contains(id) else { return .copy }
        return overrides[id] ?? .both
    }
    public mutating func setCopy(_ value: Bool, for id: String) {
        guard !excluded.contains(id) else { return }
        let current = preference(for: id)
        if !value && !current.canInsert { excluded.insert(id); return }
        overrides[id] = value ? (current.canInsert ? .both : .copy) : .insert
    }
    public mutating func setInsert(_ value: Bool, for id: String) {
        guard !excluded.contains(id), insertCapable.contains(id) else { return }
        let current = preference(for: id)
        if !value && !current.canCopy { excluded.insert(id); return }
        overrides[id] = value ? (current.canCopy ? .both : .insert) : .copy
    }
    public func allowed(for id: String, writable: Bool) -> (copy: Bool, insert: Bool) {
        guard !excluded.contains(id) else { return (false, false) }
        let actions = preference(for: id)
        return (actions.canCopy, actions.canInsert && writable)
    }
}

@MainActor public final class DiscoveredApps: ObservableObject {
    @Published public private(set) var ids: Set<String>
    private let persist: (Set<String>) -> Void
    public init(ids: Set<String>, persist: @escaping (Set<String>) -> Void) {
        self.ids = ids
        self.persist = persist
    }
    public func observe(_ apps: Set<String>) {
        guard !apps.isSubset(of: ids) else { return }
        ids.formUnion(apps)
        persist(ids)
    }
}
