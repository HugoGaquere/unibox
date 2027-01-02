import Foundation
import MatrixRustSDK

/// Signs in to a Matrix server and owns the local database that goes with the session.
struct MatrixAccount {
    let client: Client
    let stored: StoredSession

    static func signIn(server: String, username: String, password: String) async throws -> MatrixAccount {
        guard !isInsecure(server) else { throw insecureServer }
        let storeId = UUID().uuidString
        let storeKey = randomKey()
        do {
            let client = try await builder(storeId: storeId, storeKey: storeKey)
                .serverNameOrHomeserverUrl(serverNameOrUrl: server)
                .slidingSyncVersionBuilder(versionBuilder: .discover)
                .build()
            // The server's name may lead to another address.
            guard !isInsecure(client.homeserver()) else { throw insecureServer }
            try await client.login(username: username, password: password,
                                   initialDeviceName: "Pip on iPhone", deviceId: nil)
            let stored = StoredSession(session: try client.session(), storeId: storeId, storeKey: storeKey)
            return MatrixAccount(client: client, stored: stored)
        } catch {
            deleteStore(storeId)
            throw error
        }
    }

    static func restore(_ stored: StoredSession) async throws -> MatrixAccount {
        let client = try await builder(storeId: stored.storeId, storeKey: stored.storeKey)
            .homeserverUrl(url: stored.homeserverUrl)
            .build()
        try await client.restoreSession(session: stored.session)
        return MatrixAccount(client: client, stored: stored)
    }

    /// Deletes everything from this iPhone. Returns false when the server couldn't be told, and still knows the session.
    @discardableResult
    func signOut() async -> Bool {
        let isEnded: Bool
        do {
            try await client.logout()
            isEnded = true
        } catch {
            isEnded = false
        }
        Self.deleteData(of: stored)
        return isEnded
    }

    /// The same for a session that can't be opened, which the SDK therefore can't end.
    static func signOut(_ stored: StoredSession) async -> Bool {
        deleteData(of: stored)
        let server = stored.homeserverUrl.hasSuffix("/") ? String(stored.homeserverUrl.dropLast()) : stored.homeserverUrl
        guard let url = URL(string: "\(server)/_matrix/client/v3/logout") else { return false }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("Bearer \(stored.accessToken)", forHTTPHeaderField: "Authorization")
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    private static func deleteData(of stored: StoredSession) {
        MediaLoader.clearDownloads()
        Attachment.deleteLeftovers()
        deleteStore(stored.storeId)
    }

    /// Whether anyone on the way could read the password. The tests' own server is on the same machine.
    static func isInsecure(_ server: String) -> Bool {
        guard server.lowercased().hasPrefix("http://") else { return false }
        #if DEBUG
        return URL(string: server)?.host() != "localhost"
        #else
        return true
        #endif
    }

    private static let insecureServer = ActionError("Pip needs a secure connection. Use an address that starts with https://.")

    // MARK: - Storage

    struct Storage: Equatable {
        /// Pictures and files that can be downloaded again.
        var media: Int
        var messages: Int
        var total: Int { media + messages }
    }

    func storage() async -> Storage? {
        guard let sizes = try? await client.getStoreSizes() else { return nil }
        let messages = [sizes.cryptoStore, sizes.stateStore, sizes.eventCacheStore, sizes.searchIndex].compactMap { $0 }.reduce(0, +)
        return Storage(media: Int(sizes.mediaStore ?? 0) + MediaLoader.downloadsSize(), messages: Int(messages))
    }

    /// The SDK can't empty its media while it is in use, so restore the account afterwards.
    func deleteMedia() {
        MediaLoader.clearDownloads()
        let cache = Self.folders(stored.storeId).cache
        let files = (try? FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("matrix-sdk-media.sqlite3") { try? FileManager.default.removeItem(at: file) }
    }

    // MARK: - Local database

    /// Deleted with the rest of the account's data on sign-out.
    var bridgeCache: URL { Self.folders(stored.storeId).data.appending(path: "bridges.json") }
    var chatSettingsCache: URL { Self.folders(stored.storeId).data.appending(path: "chats.json") }

    private static func builder(storeId: String, storeKey: String) throws -> ClientBuilder {
        let folders = folders(storeId)
        let searchIndex = folders.data.appending(path: "search")
        for var folder in [folders.data, folders.cache, searchIndex] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
        }
        let store = SqliteStoreBuilder(dataPath: folders.data.path, cachePath: folders.cache.path)
            .passphrase(passphrase: storeKey)
        return ClientBuilder()
            .sqliteStore(config: store)
            .withSearchIndexStore(path: searchIndex.path, key: storeKey)
            // Fetches older messages in the background, so that search finds them.
            .enableAutomaticBackPagination(enableAutomaticBackPagination: true)
    }

    private static func folders(_ storeId: String) -> (data: URL, cache: URL) {
        (URL.applicationSupportDirectory.appending(path: "Sessions/\(storeId)"),
         URL.cachesDirectory.appending(path: "Sessions/\(storeId)"))
    }

    private static func deleteStore(_ storeId: String) {
        let folders = folders(storeId)
        try? FileManager.default.removeItem(at: folders.data)
        try? FileManager.default.removeItem(at: folders.cache)
    }

    private static func randomKey() -> String {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }).base64EncodedString()
    }
}

/// Turns SDK errors into something a person can act on.
func friendlyMessage(for error: Error) -> String {
    switch error {
    case ClientError.MatrixApi(_, let code, let message, _):
        switch code {
        case "M_FORBIDDEN": "Wrong username or password."
        case "M_LIMIT_EXCEEDED": "Too many attempts. Wait a minute and try again."
        case "M_USER_DEACTIVATED": "This account has been deactivated."
        default: message
        }
    case ClientError.Generic(let message, _):
        message
    case ClientBuildError.InvalidServerName, ClientBuildError.ServerUnreachable:
        "Can't reach that server. Check the address and your connection."
    case ClientBuildError.SlidingSyncVersion, ClientBuildError.SlidingSync:
        "This server is too old: it doesn't support sliding sync."
    default:
        error.localizedDescription
    }
}
