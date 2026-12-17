import Foundation
import Security

/// เก็บข้อมูลลับ (token, ค่าเชื่อมต่อเซิร์ฟเวอร์) ใน Keychain เท่านั้น
enum Keychain {
    private static let service: String = "com.flicko.app"

    static func save(_ data: Data, for account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var attributes: [String: Any] = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(attributes as CFDictionary, nil)
    }

    static func read(_ account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status: OSStatus = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// ค่าเชื่อมต่อ Supabase: URL ของโปรเจกต์ + publishable key
struct BackendConfig: Codable, Equatable, Sendable {
    var url: URL
    var key: String

    var host: String { url.host ?? url.absoluteString }
}

enum BackendConfigStore {
    private static let account: String = "backend.config"

    /// ลำดับ: ค่าที่ CI ใส่มากับ build (จาก GitHub Secrets) → ค่าใน Keychain
    /// ค่าที่ได้จะถูกเก็บลง Keychain เสมอ
    static func load() -> BackendConfig? {
        let stored: BackendConfig? = readKeychain()
        if let bundled = bundled() {
            if bundled != stored {
                save(bundled)
            }
            return bundled
        }
        return stored
    }

    static func save(_ config: BackendConfig) {
        guard let data = try? JSONEncoder().encode(config) else { return }
        Keychain.save(data, for: account)
    }

    static func clear() {
        Keychain.delete(account)
    }

    static func make(urlString: String, key: String) -> BackendConfig? {
        var text: String = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") {
            text.removeLast()
        }
        let trimmedKey: String = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("https://"), let url = URL(string: text), url.host != nil, !trimmedKey.isEmpty else {
            return nil
        }
        return BackendConfig(url: url, key: trimmedKey)
    }

    private static func readKeychain() -> BackendConfig? {
        guard let data = Keychain.read(account) else { return nil }
        return try? JSONDecoder().decode(BackendConfig.self, from: data)
    }

    /// SupabaseConfig.plist ถูกสร้างตอน build บน GitHub Actions (ไม่อยู่ใน repo)
    private static func bundled() -> BackendConfig? {
        guard let url = Bundle.main.url(forResource: "SupabaseConfig", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let dict = plist as? [String: Any],
              let urlString = dict["SUPABASE_URL"] as? String,
              let key = dict["SUPABASE_PUBLISHABLE_KEY"] as? String else {
            return nil
        }
        return make(urlString: urlString, key: key)
    }
}
