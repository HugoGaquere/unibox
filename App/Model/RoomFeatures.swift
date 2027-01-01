import Foundation

/// What a bridged chat supports, as announced by its bridge in a `com.beeper.room_features` event.
struct RoomFeatures: Decodable, Equatable {
    static let eventType = "com.beeper.room_features"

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
