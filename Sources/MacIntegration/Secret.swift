import Security
import Foundation

public enum Secret {
    private static func query(_ service: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: "api-key"]
    }
    public static func read(service: String = "LightGrammar.Claude") -> String? {
        var q = query(service)
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    public static func save(_ key: String, service: String = "LightGrammar.Claude") -> Bool {
        let data = Data(key.utf8)
        let status = SecItemUpdate(query(service) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status != errSecItemNotFound { return status == errSecSuccess }
        var q = query(service)
        q[kSecValueData as String] = data
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
}
