import Application
import Domain
import Foundation
import MacIntegration
import Testing

@Test func styleInheritanceAndPersistence() throws {
    let suite = "MinaGrammar.tests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = LocalStyleStore(defaults: defaults)
    var prefs = store.load()
    #expect(prefs.resolve(appID: nil) == .original)
    prefs.defaultID = "support"
    prefs.apps["com.apple.TextEdit"] = "business"
    let index = try #require(prefs.profiles.firstIndex { $0.id == "business" })
    prefs.profiles[index].name = "Team email"
    try store.save(prefs)
    #expect(LocalStyleStore(defaults: defaults).load() == prefs)
    #expect(prefs.resolve(appID: "com.apple.TextEdit").name == "Team email")
    #expect(prefs.resolve(appID: "unknown").id == "support")
    prefs.remove("business")
    #expect(prefs.resolve(appID: "com.apple.TextEdit").id == "support")
    prefs.remove("support")
    #expect(prefs.resolve(appID: nil) == .original)
}

@Test func styleValidationAndSnapshot() {
    var prefs = StylePreferences()
    let custom = StyleProfile(name: "Concise", instruction: "Use short sentences.")
    prefs.profiles.append(custom)
    #expect(prefs.validationError == nil)
    let request = SuggestionRequest(text: "Hello.", mode: .refine, style: custom)
    prefs.remove(custom.id)
    #expect(request.instruction.contains(custom.instruction))
    prefs.profiles.append(StyleProfile(name: "Friend", instruction: "Duplicate"))
    #expect(prefs.validationError != nil)
    for mode in [WritingMode.translate, .correct, .refine] {
        for style in [StyleProfile.original, custom] {
            let question = SuggestionRequest(text: "what is your name?", mode: mode, style: style)
            #expect(question.instruction.contains("Rewrite questions as questions"))
            #expect(question.sourceMessage == "Source text to edit:\n\nwhat is your name?")
        }
    }
}

@Test func upgradePreservesStylesAndDiagnosticModes() throws {
    let suite = "MinaGrammar.migration." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var old = StylePreferences()
    old.profiles[0].name = "\u{AE30}\u{C874} \u{BB38}\u{CCB4}"
    old.profiles[1].name = "\u{ACE0}\u{AC1D} \u{C9C0}\u{C6D0}"
    old.profiles[2].name = "My business voice"
    old.apps["com.apple.TextEdit"] = old.profiles[2].id
    old.profiles.append(StyleProfile(name: "Original", instruction: "Use my custom voice."))
    old.defaultID = old.profiles[1].id
    let store = LocalStyleStore(defaults: defaults)
    try store.save(old)
    let migrated = store.load()
    #expect(migrated.validationError == nil)
    #expect(migrated.profiles.first?.name == "Original (2)")
    #expect(migrated.profiles.last?.name == "Original")
    #expect(migrated.resolve(appID: nil).name == "Customer support")
    #expect(migrated.resolve(appID: "com.apple.TextEdit").name == "My business voice")
    for (legacy, mode) in [("\u{C601}\u{C5B4}\u{B85C}", WritingMode.translate),
                           ("\u{AD50}\u{C815}", .correct), ("\u{B2E4}\u{B4EC}\u{AE30}", .refine)] {
        let data = try JSONEncoder().encode(legacy)
        #expect(try JSONDecoder().decode(WritingMode.self, from: data) == mode)
        #expect(try JSONDecoder().decode(String.self, from: JSONEncoder().encode(mode)) == mode.rawValue)
    }
}
