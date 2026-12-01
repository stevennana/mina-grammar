import Application
import Domain
import Foundation

public struct LocalStyleStore: StylePreferencesStore {
    private let defaults: UserDefaults
    private let key = "writingStyles.v1"
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    public func load() -> StylePreferences {
        guard let data = defaults.data(forKey: key),
              let value = try? JSONDecoder().decode(StylePreferences.self, from: data),
              value.version == 1 else { return StylePreferences() }
        return value
    }
    public func save(_ preferences: StylePreferences) throws {
        defaults.set(try JSONEncoder().encode(preferences), forKey: key)
    }
}
