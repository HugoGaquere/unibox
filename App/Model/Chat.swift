import Foundation
import MatrixRustSDK

/// What the inbox shows for one chat.
struct Chat: Identifiable, Hashable {
    let id: String
    var name: String
    var network: Network
    var preview: String
    var date: Date?
    var unreadCount: Int
    var isMarkedUnread: Bool

    var isUnread: Bool { unreadCount > 0 || isMarkedUnread }
}

extension Chat {
    init(room: Room) async {
        let info = try? await room.roomInfo()
        let latest = await room.latestEvent()

        var people = info?.serviceMembers ?? []
        people += info?.heroes.map(\.userId) ?? []
        if let inviter = info?.inviter?.userId { people.append(inviter) }

        id = room.id()
        name = info?.displayName ?? room.displayName() ?? "Unnamed chat"
        network = Network.detect(userIds: people)
        unreadCount = Int(max(info?.numUnreadMessages ?? 0, info?.notificationCount ?? 0))
        isMarkedUnread = info?.isMarkedUnread ?? false

        switch latest {
        case .remote(let timestamp, _, let isOwn, _, let content):
            preview = (isOwn ? "You: " : "") + content.previewText
            date = Date(matrixTimestamp: timestamp)
        case .local(let timestamp, _, _, let content, _):
            preview = "You: " + content.previewText
            date = Date(matrixTimestamp: timestamp)
        case .remoteInvite:
            preview = "New chat"
            date = nil
        case .none:
            preview = info?.membership == .invited ? "New chat" : ""
            date = nil
        }
    }
}

extension Date {
    init(matrixTimestamp milliseconds: UInt64) {
        self.init(timeIntervalSince1970: TimeInterval(milliseconds) / 1000)
    }
}

extension TimelineItemContent {
    var previewText: String {
        switch self {
        case .msgLike(let content): content.kind.previewText
        case .callInvite, .rtcNotification: "Call"
        case .roomMembership, .profileChange, .state: "Chat updated"
        default: "Unsupported message"
        }
    }
}

extension MsgLikeKind {
    var previewText: String {
        switch self {
        case .message(let message):
            switch message.msgType {
            case .image: "Photo"
            case .video: "Video"
            case .audio: "Audio message"
            case .file: "File"
            case .location: "Location"
            default: message.body
            }
        case .sticker: "Sticker"
        case .poll(let question, _, _, _, _, _, _): "Poll: \(question)"
        case .redacted: "Message deleted"
        case .unableToDecrypt: "Encrypted message"
        case .liveLocation: "Live location"
        default: "Unsupported message"
        }
    }
}
