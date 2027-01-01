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
    /// By message type, such as `m.image`.
    var file: [String: FileFeatures]?
    var messageRequest: RequestFeatures?

    /// How a message request can be accepted from outside the network's own app.
    struct RequestFeatures: Decodable, Equatable {
        var acceptWithMessage: Int?
        var acceptWithButton: Int?

        enum CodingKeys: String, CodingKey {
            case acceptWithMessage = "accept_with_message"
            case acceptWithButton = "accept_with_button"
        }
    }

    struct FileFeatures: Decodable, Equatable {
        var caption: Int?
        var maxSize: Int?
        var mimeTypes: [String: Int]?

        enum CodingKeys: String, CodingKey {
            case caption
            case maxSize = "max_size"
            case mimeTypes = "mime_types"
        }

        func supports(_ mimeType: String) -> Bool {
            let family = mimeType.prefix { $0 != "/" } + "/*"
            return [mimeType, String(family), "*/*"].contains { (mimeTypes?[$0] ?? 0) > 0 }
        }
    }

    enum CodingKeys: String, CodingKey {
        case reply, reaction, edit, delete, file
        case editMaxAge = "edit_max_age"
        case deleteMaxAge = "delete_max_age"
        case maxTextLength = "max_text_length"
        case messageRequest = "message_request"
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

    static let voice = "org.matrix.msc3245.voice"

    /// Whether the chat takes this type of message at all.
    func canSend(_ messageType: String) -> Bool { !isBridged || features?.file?[messageType] != nil }

    func canCaption(_ messageType: String) -> Bool { supports(features?.file?[messageType]?.caption) }

    var voiceFormat: VoiceRecorder.Format {
        guard isBridged else { return .oggOpus }
        let types = features?.file?[Self.voice]?.mimeTypes ?? [:]
        return (types["audio/mp4"] ?? 0) > 1 ? .m4a : .oggOpus
    }

    /// Why a file can't be sent, or nil when it can.
    func problem(messageType: String, mimeType: String, size: Int, network: Network) -> String? {
        guard isBridged else { return nil }
        guard let file = features?.file?[messageType], file.supports(mimeType) else {
            return "\(network.title) doesn't accept this type of file."
        }
        if let limit = file.maxSize, size > limit {
            let (limit, size) = (limit.formatted(.byteCount(style: .file)), size.formatted(.byteCount(style: .file)))
            return "\(network.title) accepts files up to \(limit). This one is \(size)."
        }
        return nil
    }

    private func supports(_ level: Int?) -> Bool { !isBridged || (level ?? 0) > 0 }

    private func isRecent(_ date: Date, limit: Double?, now: Date) -> Bool {
        guard isBridged, let limit else { return true }
        return now.timeIntervalSince(date) < limit
    }
}
