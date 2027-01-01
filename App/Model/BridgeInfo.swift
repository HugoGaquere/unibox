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
    @ObservationIgnored private var position: String?
    @ObservationIgnored private var latestUpdate: Task<Void, Never>?

    init(homeserver: String, accessToken: String) {
        self.homeserver = homeserver.hasSuffix("/") ? String(homeserver.dropLast()) : homeserver
        self.accessToken = accessToken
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
        var components = URLComponents(string: "\(homeserver)/_matrix/client/unstable/org.matrix.simplified_msc3575/sync")
        components?.queryItems = [URLQueryItem(name: "timeout", value: "0")] + (position.map { [URLQueryItem(name: "pos", value: $0)] } ?? [])
        guard let url = components?.url else { return false }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(Self.query.utf8)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let changes = try? JSONDecoder().decode(Changes.self, from: data) else { return false }
        position = changes.pos
        for (roomId, room) in changes.rooms ?? [:] {
            for event in room.requiredState ?? [] {
                if let features = event.features { self.features[roomId] = features }
                if let isRequest = event.isRequest, isRequest != requests.contains(roomId) {
                    if isRequest { requests.insert(roomId) } else { requests.remove(roomId) }
                }
            }
        }
        return true
    }

    // Bridges store these under their own name, which the server's owner chose. Hence any state key.
    private static let query = """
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
