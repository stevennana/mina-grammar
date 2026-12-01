import Application
import MacIntegration
import Foundation
import Testing

@Test @MainActor func discoveredAppsAndPolicyPersistence() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["old.exclusion"], forKey: "excluded")
    defaults.set(["old.exclusion": "both", "old.copy": "copy", "old.both": "both", "old.insert": "insert"], forKey: "editorActions")
    let store = LocalAppPolicies(defaults: defaults)
    let directory = store.discoveredApps()
    directory.observe(["new.app"])
    #expect(store.discoveredApps().ids == ["new.app"])
    var policy = store.load()
    #expect(policy.preference(for: "new.app") == .insert)
    #expect(policy.preference(for: "old.exclusion") == .exclude)
    #expect(policy.preference(for: "old.copy") == .copy)
    #expect(policy.preference(for: "old.both") == .insert)
    #expect(policy.preference(for: "old.insert") == .insert)
    policy.select(.copy, for: "old.exclusion")
    policy.select(.exclude, for: "new.app")
    store.save(policy)
    let saved = store.load()
    #expect(saved.preference(for: "old.exclusion") == .copy)
    #expect(saved.excluded == ["new.app"])
}

@Test func modesAreExclusiveAndInsertionAlwaysIncludesCopy() {
    var p = AppActionPolicy(overrides: [:], insertCapable: ["verified"])
    #expect(p.allowed(for: "unknown", writable: true) == (true, false))
    #expect(p.allowed(for: "verified", writable: false) == (true, false))
    #expect(p.allowed(for: "verified", writable: true) == (true, true))
    p.select(.exclude, for: "verified")
    #expect(p.allowed(for: "verified", writable: true) == (false, false))
    p.select(.copy, for: "verified")
    #expect(p.allowed(for: "verified", writable: true) == (true, false))
    p.select(.insert, for: "verified")
    #expect(p.excluded.isEmpty)
    #expect(p.allowed(for: "verified", writable: true) == (true, true))
}

@Test func testedCopyOnlyAppsUseCompatibilityDefaultsUntilExplicitlyOverridden() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = LocalAppPolicies(defaults: defaults)
    var policy = store.load()
    for id in ["com.google.Chrome", "com.apple.Safari", "com.microsoft.VSCode", "com.apple.MobileSMS"] {
        #expect(policy.preference(for: id) == .copy)
        #expect(policy.allowed(for: id, writable: true) == (true, false))
        #expect(!policy.excluded.contains(id))
    }
    #expect(policy.allowed(for: "com.apple.Notes", writable: true) == (true, true))
    #expect(policy.allowed(for: "com.apple.Notes", writable: false) == (true, false))
    #expect(policy.preference(for: "unregistered") == .insert)
    #expect(policy.preference(for: "com.apple.TextEdit") == .insert)
    policy.select(.insert, for: "com.google.Chrome")
    policy.select(.exclude, for: "com.apple.Safari")
    store.save(policy)
    let reloaded = store.load()
    #expect(reloaded.preference(for: "com.google.Chrome") == .insert)
    #expect(reloaded.allowed(for: "com.google.Chrome", writable: true) == (true, false))
    #expect(reloaded.excluded.contains("com.apple.Safari"))
    #expect(reloaded.preference(for: "com.microsoft.VSCode") == .copy)
}
