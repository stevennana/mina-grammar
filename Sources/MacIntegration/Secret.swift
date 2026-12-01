import Security
import Foundation
import Application

public enum Secret {
    private static func query(_ service: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: "api-key"]
    }
    public static func read(service: String = "LightGrammar.Claude") throws -> String? {
        var q = query(service)
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw ReportedFailure(.keychain, osCode: Int(status)) }
        return String(data: data, encoding: .utf8)
    }
    public static func save(_ key: String, service: String = "LightGrammar.Claude") throws {
        let data = Data(key.utf8)
        let status = SecItemUpdate(query(service) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw ReportedFailure(.keychain, osCode: Int(status)) }
        var q = query(service)
        q[kSecValueData as String] = data
        let addStatus = SecItemAdd(q as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw ReportedFailure(.keychain, osCode: Int(addStatus)) }
    }
}
