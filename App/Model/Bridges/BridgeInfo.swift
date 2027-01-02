import Foundation
import Observation

/// What the bridges say about the chats they mirror, for every chat at once.
///
/// The SDK only syncs the room state it knows about, so this asks for the rest. It uses its own sync connection, which
/// returns what changed since the last request and leaves the SDK's encryption messages alone.
@MainActor
@Observable
final class BridgeInfo {
    private(set) var features: [String: RoomFeatures] = [:]
    /// Chats from people you aren't connected with, which their network holds back until you accept.
    private(set) var requests: Set<String> = []

    @ObservationIgnored private let homeserver: String
    @ObservationIgnored private let accessToken: String
    /// Remembers the latest answers, so that chats are right from the start, also without a connection.
    @ObservationIgnored private let cache: URL?
    @ObservationIgnored private var position: String?
    /// The chats the server described since Pip started.
    @ObservationIgnored private var described: Set<String> = []
    @ObservationIgnored private var latestUpdate: Task<Void, Never>?

    private struct Saved: Codable {
        var features: [String: RoomFeatures]
        var requests: Set<String>
    }

    init(homeserver: String, accessToken: String, cache: URL? = nil) {
        self.homeserver = homeserver.hasSuffix("/") ? String(homeserver.dropLast()) : homeserver
        self.accessToken = accessToken
        self.cache = cache
        if let cache, let data = try? Data(contentsOf: cache), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            features = saved.features
            requests = saved.requests
        }
    }

    /// What a chat's network allows.
    func rules(for chat: Chat) -> ChatRules {
        ChatRules(isBridged: chat.network != .matrix && !chat.isBridgeChat, features: features[chat.id])
    }

    /// Whether a chat is a request, asking the server first if it was never described.
    func isRequest(_ chatId: String) async -> Bool {
        if features[chatId] == nil, !requests.contains(chatId), !described.contains(chatId) { await update() }
        return requests.contains(chatId)
    }

    /// Returns once everything that had changed before this call is known, or couldn't be fetched.
    func update() async {
        let previous = latestUpdate
        let task = Task {
            await previous?.value
            // The server may have forgotten the position, and then wants to start over.
            if await !fetch(), position != nil {
                position = nil
                _ = await fetch()
            }
        }
        latestUpdate = task
        await task.value
    }

    private func fetch() async -> Bool {
        guard let changes = await Self.changes(homeserver: homeserver, accessToken: accessToken, position: position) else { return false }
        // Without a position the server describes every chat, which replaces what was saved.
        var saved = position == nil ? Saved(features: [:], requests: []) : Saved(features: features, requests: requests)
        position = changes.pos
        for (roomId, room) in changes.rooms ?? [:] {
            described.insert(roomId)
            for event in room.requiredState ?? [] {
                if let features = event.features { saved.features[roomId] = features }
                if let isRequest = event.isRequest {
                    if isRequest { saved.requests.insert(roomId) } else { saved.requests.remove(roomId) }
                }
            }
        }
        // Screens redraw when these are set, so leave them alone if nothing changed.
        guard saved.features != features || saved.requests != requests else { return true }
        features = saved.features
        requests = saved.requests
        if let cache { await Self.write(saved, to: cache) }
        return true
    }

    /// Not on the main thread: the description of a few hundred chats takes a while to read.
    private nonisolated static func changes(homeserver: String, accessToken: String, position: String?) async -> Changes? {
        var components = URLComponents(string: "\(homeserver)/_matrix/client/unstable/org.matrix.simplified_msc3575/sync")
        components?.queryItems = [URLQueryItem(name: "timeout", value: "0")] + (position.map { [URLQueryItem(name: "pos", value: $0)] } ?? [])
        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(query.utf8)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Changes.self, from: data)
    }

    private nonisolated static func write(_ saved: Saved, to cache: URL) async {
        try? JSONEncoder().encode(saved).write(to: cache, options: .atomic)
    }

    // Bridges store these under their own name, which the server's owner chose. Hence any state key.
    private nonisolated static let query = """
        {"conn_id": "pip-bridges", "lists": {"all": {"ranges": [[0, 9999]], "timeline_limit": 0, \
        "required_state": [["\(RoomFeatures.eventType)", "*"], ["\(Changes.Bridge.eventType)", "*"]]}}}
        """

    struct Changes: Decodable {
        struct Room: Decodable {
            var requiredState: [StateEvent]?
            enum CodingKeys: String, CodingKey { case requiredState = "required_state" }
        }

        struct StateEvent: Decodable {
            var features: RoomFeatures?
            var isRequest: Bool?

            private enum CodingKeys: String, CodingKey { case type, content }

            init(from decoder: Decoder) throws {
                let event = try decoder.container(keyedBy: CodingKeys.self)
                switch try event.decode(String.self, forKey: .type) {
                case RoomFeatures.eventType: features = try? event.decode(RoomFeatures.self, forKey: .content)
                case Bridge.eventType: isRequest = (try? event.decode(Bridge.self, forKey: .content))?.channel?.isRequest ?? false
                default: break
                }
            }
        }

        /// Which chat on the other network a room mirrors.
        struct Bridge: Decodable {
            static let eventType = "m.bridge"

            struct Channel: Decodable {
                var isRequest: Bool?
                enum CodingKeys: String, CodingKey { case isRequest = "com.beeper.message_request" }
            }
            var channel: Channel?
        }

        var pos: String
        var rooms: [String: Room]?
    }
}
