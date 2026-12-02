import Application
import AppKit

public struct LocalAppPolicies {
    // See docs/editor-support-register.md (SF-01, CH-01/02, VS-01).
    // These are defaults for tested hosts, independent of per-field write capability.
    private static let compatibilityDefaults: [String: AppActions] = [
        TextEditTarget.bundleID: .insert,
        NotesTarget.bundleID: .insert,
        SafariTarget.bundleID: .copy,
        MessagesTarget.bundleID: .insert,
        ChromeTarget.bundleID: .copy,
        "com.microsoft.VSCode": .copy
    ]
    private let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load() -> AppActionPolicy {
        let modes: [String: AppActions]
        if let stored = defaults.dictionary(forKey: "appPolicyModes") as? [String: String] {
            modes = stored.compactMapValues(AppActions.init(rawValue:))
        } else {
            let legacy = defaults.dictionary(forKey: "editorActions") as? [String: String] ?? [:]
            var migrated = legacy.compactMapValues { $0 == "both" ? .insert : AppActions(rawValue: $0) }
            for id in defaults.stringArray(forKey: "excluded") ?? [] { migrated[id] = .exclude }
            modes = migrated
        }
        return AppActionPolicy(overrides: modes,
                               compatibilityDefaults: Self.compatibilityDefaults)
    }

    public func save(_ policy: AppActionPolicy) {
        defaults.set(policy.overrides.mapValues(\.rawValue), forKey: "appPolicyModes")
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
