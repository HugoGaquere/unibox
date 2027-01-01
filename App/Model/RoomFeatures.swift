import Foundation

/// What a bridged chat supports, as announced by its bridge in a `com.beeper.room_features` event.
struct RoomFeatures: Decodable, Equatable {
    /// -2 rejected, -1 dropped, 0 unsupported, 1 partial, 2 full.
    var reply: Int?
    var reaction: Int?
    var edit: Int?
    var delete: Int?
    /// Seconds.
    var editMaxAge: Double?
    var deleteMaxAge: Double?
    var maxTextLength: Int?

    enum CodingKeys: String, CodingKey {
        case reply, reaction, edit, delete
        case editMaxAge = "edit_max_age"
        case deleteMaxAge = "delete_max_age"
        case maxTextLength = "max_text_length"
    }

    static func load(homeserver: String, accessToken: String, roomId: String) async -> RoomFeatures? {
        let id = roomId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? roomId
        let base = homeserver.hasSuffix("/") ? String(homeserver.dropLast()) : homeserver
        guard let url = URL(string: "\(base)/_matrix/client/v3/rooms/\(id)/state/com.beeper.room_features/") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(RoomFeatures.self, from: data)
    }
}

/// Decides which message actions a chat offers. A bridged chat whose features are unknown only gets plain text,
/// because an action the network drops would look as if it had worked.
struct ChatRules: Equatable {
    var isBridged: Bool
    var features: RoomFeatures?

    var canReply: Bool { supports(features?.reply) }
    var canReact: Bool { supports(features?.reaction) }
    var maxTextLength: Int? { isBridged ? features?.maxTextLength : nil }

    func canEdit(sentAt: Date, now: Date = .now) -> Bool {
        supports(features?.edit) && isRecent(sentAt, limit: features?.editMaxAge, now: now)
    }

    func canDelete(sentAt: Date, now: Date = .now) -> Bool {
        supports(features?.delete) && isRecent(sentAt, limit: features?.deleteMaxAge, now: now)
    }

    private func supports(_ level: Int?) -> Bool { !isBridged || (level ?? 0) > 0 }

    private func isRecent(_ date: Date, limit: Double?, now: Date) -> Bool {
        guard isBridged, let limit else { return true }
        return now.timeIntervalSince(date) < limit
    }
}
