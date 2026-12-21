import Foundation
import Security

/// Stores account passwords in the iOS Keychain so `accounts.json` never
/// contains them in cleartext and they stay out of file backups.
enum KeychainStore {
    private static let service = "com.hamzaozcan.iptvlite.account-password"

    private static func query(for accountID: UUID) -> [String: Any] {
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accountID.uuidString
        ]
    }

    static func password(for accountID: UUID) -> String? {
        var request = query(for: accountID)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func setPassword(_ password: String, for accountID: UUID) -> Bool {
        guard !password.isEmpty else {
            removePassword(for: accountID)
            return true
        }
        let query = query(for: accountID)
        let data = Data(password.utf8)
        // Update in place first so a failed write never deletes the existing
        // password. Accessibility is re-applied for migrated items too.
        let updates: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, updates as CFDictionary)
        if updateStatus == errSecSuccess { return true }
        guard updateStatus == errSecItemNotFound else { return false }

        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        return status == errSecSuccess
    }

    static func removePassword(for accountID: UUID) {
        _ = SecItemDelete(query(for: accountID) as CFDictionary)
    }
}
