import Foundation
import Security

/// Stores small secrets (like the Gemini API key) in the iOS Keychain, which
/// the system encrypts at rest. We never write the key to settings.json or any
/// plain file. Items use `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`,
/// so the secret stays on this device only and is not included in backups.
struct KeychainStore {
    enum KeychainError: LocalizedError {
        case unexpectedStatus(OSStatus)

        var errorDescription: String? {
            switch self {
            case .unexpectedStatus(let status):
                let message = SecCopyErrorMessageString(status, nil) as String? ?? "غير معروف"
                return "تعذّر الوصول إلى التخزين المشفّر (\(status)): \(message)"
            }
        }
    }

    /// Namespacing keeps EnglishNova's items separate from anything else.
    private let service: String

    init(service: String = "com.englishnova.secrets") {
        self.service = service
    }

    #if DEBUG
    /// Simulator UI tests run an unsigned build, which has no Keychain access.
    /// Only in DEBUG builds launched by the test runner, secrets live in a
    /// test-only defaults suite instead. Never compiled into release builds.
    private static let testStore: UserDefaults? = ProcessInfo.processInfo.environment["ENGLISHNOVA_UITEST"] == "1"
        ? UserDefaults(suiteName: "EnglishNova.uitest.secrets") : nil
    private func testKey(_ account: String) -> String { "\(service).\(account)" }
    #endif

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    func setString(_ value: String, for account: String) throws {
        guard let data = value.data(using: .utf8) else { return }
        try setData(data, for: account)
    }

    func setData(_ data: Data, for account: String) throws {
        #if DEBUG
        if let store = Self.testStore { store.set(data, forKey: testKey(account)); return }
        #endif
        var query = baseQuery(account: account)
        SecItemDelete(query as CFDictionary)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
    }

    func string(for account: String) -> String? {
        guard let data = data(for: account) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func data(for account: String) -> Data? {
        #if DEBUG
        if let store = Self.testStore { return store.data(forKey: testKey(account)) }
        #endif
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }

    func exists(_ account: String) -> Bool {
        #if DEBUG
        if let store = Self.testStore { return store.data(forKey: testKey(account)) != nil }
        #endif
        var query = baseQuery(account: account)
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    func delete(_ account: String) -> Bool {
        #if DEBUG
        if let store = Self.testStore { store.removeObject(forKey: testKey(account)); return true }
        #endif
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
