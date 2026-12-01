import Foundation

public struct StyleProfile: Codable, Identifiable, Equatable {
    public let id: String
    public var name: String
    public var instruction: String
    public init(id: String = UUID().uuidString, name: String, instruction: String) {
        self.id = id
        self.name = name
        self.instruction = instruction
    }
    public static let original = StyleProfile(id: "original", name: "기존 문체", instruction: "")
}

public struct StylePreferences: Codable, Equatable {
    public let version: Int
    public var profiles: [StyleProfile]
    public var defaultID: String
    public var apps: [String: String]
    public init() {
        version = 1
        profiles = [.original,
                    StyleProfile(id: "support", name: "고객 지원", instruction: "Use a courteous, helpful customer support tone with a clear next step."),
                    StyleProfile(id: "business", name: "업무 메일", instruction: "Write concise, professional business English suitable for a work email."),
                    StyleProfile(id: "friend", name: "친구", instruction: "Write warm, casual conversational English for a close friend. Use natural contractions.")]
        defaultID = StyleProfile.original.id
        apps = [:]
    }
    public func resolve(appID: String?) -> StyleProfile {
        if let appID, let id = apps[appID], let p = profiles.first(where: { $0.id == id }) { return p }
        return profiles.first { $0.id == defaultID } ?? .original
    }
    public mutating func remove(_ id: String) {
        guard id != StyleProfile.original.id else { return }
        profiles.removeAll { $0.id == id }
        apps = apps.filter { $0.value != id }
        if defaultID == id { defaultID = StyleProfile.original.id }
    }
    public var validationError: String? {
        let ids = Set(profiles.map(\.id))
        guard ids.count == profiles.count, profiles.contains(.original), ids.contains(defaultID),
              apps.values.allSatisfy({ $0.isEmpty || ids.contains($0) }) else { return "문체 선택을 확인하세요." }
        let names = profiles.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        guard !names.contains(""), Set(names).count == names.count else { return "서로 다른 문체 이름을 입력하세요." }
        guard profiles.allSatisfy({ $0.id == StyleProfile.original.id || !$0.instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return "각 문체의 지시문을 입력하세요." }
        return nil
    }
}
