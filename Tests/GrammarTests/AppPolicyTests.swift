import Application
import MacIntegration
import Foundation
import Testing

@Test @MainActor func discoveredAppsAndPolicyPersistence() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["old.exclusion"], forKey: "excluded")
    let store = LocalAppPolicies(defaults: defaults)
    let directory = store.discoveredApps()
    directory.observe(["test.unknown"])
    directory.observe(["test.unknown"])
    #expect(store.discoveredApps().ids == ["test.unknown"])
    var policy = store.load()
    #expect(policy.excluded.contains("old.exclusion"))
    #expect(policy.allowed(for: "test.unknown", writable: true) == (true, false))
    policy.overrides["test.unknown"] = .both
    #expect(policy.allowed(for: "test.unknown", writable: true) == (true, false))
    let textEdit = "com.apple.TextEdit"
    #expect(policy.allowed(for: textEdit, writable: true) == (true, true))
    policy.overrides[textEdit] = .insert
    #expect(policy.allowed(for: textEdit, writable: false) == (false, false))
    #expect(policy.allowed(for: textEdit, writable: true) == (false, true))
    policy.excluded.insert(textEdit)
    store.save(policy)
    var saved = store.load()
    #expect(saved.allowed(for: textEdit, writable: true) == (false, false))
    saved.excluded.remove(textEdit)
    #expect(saved.preference(for: textEdit) == .insert)
    saved.overrides[textEdit] = .copy
    #expect(saved.allowed(for: textEdit, writable: true) == (true, false))
}

@Test func disablingLastActionExcludesAndPreservesSelection() {
    var policy = AppActionPolicy(excluded: [], overrides: [:], insertCapable: ["verified"])
    policy.setInsert(true, for: "unknown")
    #expect(policy.preference(for: "unknown") == .copy)
    policy.setCopy(false, for: "unknown")
    #expect(policy.excluded.contains("unknown"))
    policy.setCopy(false, for: "verified")
    #expect(policy.preference(for: "verified") == .insert)
    policy.setInsert(false, for: "verified")
    #expect(policy.excluded.contains("verified"))
    policy.excluded.remove("verified")
    #expect(policy.allowed(for: "verified", writable: true) == (false, true))
    policy.setCopy(true, for: "verified")
    policy.setInsert(false, for: "verified")
    #expect(policy.allowed(for: "verified", writable: true) == (true, false))
}
