import Application
import AppKit

public struct LocalAppPolicies {
    private let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load() -> AppActionPolicy {
        let raw = defaults.dictionary(forKey: "editorActions") as? [String: String] ?? [:]
        return AppActionPolicy(excluded: Set(defaults.stringArray(forKey: "excluded") ?? []),
                               overrides: raw.compactMapValues(AppActions.init(rawValue:)),
                               insertCapable: AXEditor.insertCapableAppIDs)
    }

    public func save(_ policy: AppActionPolicy) {
        defaults.set(policy.excluded.sorted(), forKey: "excluded")
        defaults.set(policy.overrides.mapValues(\.rawValue), forKey: "editorActions")
    }

    @MainActor public func discoveredApps() -> DiscoveredApps {
        DiscoveredApps(ids: Set(defaults.stringArray(forKey: "discoveredApps") ?? [])) {
            defaults.set($0.sorted(), forKey: "discoveredApps")
        }
    }

    public static func discoverableID(_ app: NSRunningApplication) -> String? {
        guard app.activationPolicy == .regular, app.bundleIdentifier != Bundle.main.bundleIdentifier else { return nil }
        return app.bundleIdentifier
    }
}
