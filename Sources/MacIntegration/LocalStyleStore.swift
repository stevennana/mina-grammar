import Application
import Domain
import Foundation

public struct LocalStyleStore: StylePreferencesStore {
    private let defaults: UserDefaults
    private let key = "writingStyles.v1"
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    public func load() -> StylePreferences {
        guard let data = defaults.data(forKey: key),
              var value = try? JSONDecoder().decode(StylePreferences.self, from: data),
              value.version == 1 else { return StylePreferences() }
        // Translate unchanged starter labels only. Custom names and instructions belong to the user.
        let oldLabels = [
            "original": "\u{AE30}\u{C874}\u{20}\u{BB38}\u{CCB4}",
            "support": "\u{ACE0}\u{AC1D}\u{20}\u{C9C0}\u{C6D0}",
            "business": "\u{C5C5}\u{BB34}\u{20}\u{BA54}\u{C77C}",
            "friend": "\u{CE5C}\u{AD6C}",
        ]
        let starters = StylePreferences().profiles
        for index in value.profiles.indices {
            let profile = value.profiles[index]
            if profile.name == oldLabels[profile.id], let starter = starters.first(where: { $0.id == profile.id }) {
                let taken = Set(value.profiles.filter { $0.id != profile.id }.map {
                    $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                })
                var label = starter.name
                var number = 2
                while taken.contains(label.lowercased()) {
                    label = starter.name + " (\(number))"
                    number += 1
                }
                value.profiles[index].name = label
            }
        }
        return value
    }
    public func save(_ preferences: StylePreferences) throws {
        defaults.set(try JSONEncoder().encode(preferences), forKey: key)
    }
}
