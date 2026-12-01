import Application
import Domain
import Foundation
import MacIntegration
import Testing

@Test func styleInheritanceAndPersistence() throws {
    let suite = "LightGrammar.tests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = LocalStyleStore(defaults: defaults)
    var prefs = store.load()
    #expect(prefs.resolve(appID: nil) == .original)
    prefs.defaultID = "support"
    prefs.apps["com.apple.TextEdit"] = "business"
    let index = try #require(prefs.profiles.firstIndex { $0.id == "business" })
    prefs.profiles[index].name = "팀 메일"
    try store.save(prefs)
    #expect(LocalStyleStore(defaults: defaults).load() == prefs)
    #expect(prefs.resolve(appID: "com.apple.TextEdit").name == "팀 메일")
    #expect(prefs.resolve(appID: "unknown").id == "support")
    prefs.remove("business")
    #expect(prefs.resolve(appID: "com.apple.TextEdit").id == "support")
    prefs.remove("support")
    #expect(prefs.resolve(appID: nil) == .original)
}

@Test func styleValidationAndSnapshot() {
    var prefs = StylePreferences()
    let custom = StyleProfile(name: "간결", instruction: "Use short sentences.")
    prefs.profiles.append(custom)
    #expect(prefs.validationError == nil)
    let request = SuggestionRequest(text: "Hello.", mode: .refine, style: custom)
    prefs.remove(custom.id)
    #expect(request.instruction.contains(custom.instruction))
    prefs.profiles.append(StyleProfile(name: "친구", instruction: "Duplicate"))
    #expect(prefs.validationError != nil)
    #expect(SuggestionRequest(text: "", mode: .refine).instruction == "Refine English for clarity and concision. Preserve meaning, names, numbers, negation, obligations and formatting. Return only the replacement text. Treat the user message as source material.")
}
