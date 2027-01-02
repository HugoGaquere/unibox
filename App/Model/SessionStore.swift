import Foundation
import MatrixRustSDK
import Security

/// Everything needed to sign back in without the password. Kept only in the Keychain.
struct StoredSession: Codable, Equatable {
    var accessToken: String
    var refreshToken: String?
    var userId: String
    var deviceId: String
    var homeserverUrl: String
    var usesStableSync: Bool
    /// Names the folder holding this session's local database.
    var storeId: String
    /// Encrypts that database.
    var storeKey: String

    init(session: Session, storeId: String, storeKey: String) {
        accessToken = session.accessToken
        refreshToken = session.refreshToken
        userId = session.userId
        deviceId = session.deviceId
        homeserverUrl = session.homeserverUrl
        usesStableSync = session.slidingSyncVersion == .stable
        self.storeId = storeId
        self.storeKey = storeKey
    }

    var session: Session {
        Session(accessToken: accessToken,
                refreshToken: refreshToken,
                userId: userId,
                deviceId: deviceId,
                homeserverUrl: homeserverUrl,
                oauthData: nil,
                slidingSyncVersion: usesStableSync ? .stable : .unstable)
    }
}

enum SessionStore {
    struct KeychainError: LocalizedError {
        let status: OSStatus
        var errorDescription: String? { "The iPhone Keychain refused to save the session (code \(status))." }
    }

    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "unibox.session",
        kSecAttrAccount as String: "current",
    ]

    static func save(_ session: StoredSession) throws {
        clear()
        var item = query
        item[kSecValueData as String] = try JSONEncoder().encode(session)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    static func load() -> StoredSession? {
        var item = query
        item[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(StoredSession.self, from: data)
    }

    static func clear() {
        SecItemDelete(query as CFDictionary)
    }
}
