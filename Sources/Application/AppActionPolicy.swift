import Combine
import Foundation

public enum AppActions: String, Codable, CaseIterable {
    case exclude, copy, insert
    public var title: String { rawValue.capitalized }
}

public struct AppActionPolicy {
    public private(set) var overrides: [String: AppActions]
    public private(set) var excluded: Set<String>
    private let compatibilityDefaults: [String: AppActions]
    public let insertCapable: Set<String>
    public init(overrides: [String: AppActions], insertCapable: Set<String>, compatibilityDefaults: [String: AppActions] = [:]) {
        self.overrides = overrides
        self.insertCapable = insertCapable
        self.compatibilityDefaults = compatibilityDefaults
        let effective = compatibilityDefaults.merging(overrides) { _, user in user }
        excluded = Set(effective.filter { $0.value == .exclude }.keys)
    }
    public func preference(for id: String) -> AppActions { overrides[id] ?? compatibilityDefaults[id] ?? .insert }

    public mutating func select(_ mode: AppActions, for id: String) {
        overrides[id] = mode
        if mode == .exclude { excluded.insert(id) } else { excluded.remove(id) }
    }

    public func allowed(for id: String, writable: Bool) -> (copy: Bool, insert: Bool) {
        switch preference(for: id) {
        case .exclude: return (false, false)
        case .copy: return (true, false)
        case .insert: return (true, insertCapable.contains(id) && writable)
        }
    }
}

@MainActor public final class DiscoveredApps: ObservableObject {
    @Published public private(set) var ids: Set<String>
    public let popupExclusions = PassthroughSubject<String, Never>()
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
