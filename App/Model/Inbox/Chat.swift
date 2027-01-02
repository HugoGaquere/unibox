import Foundation
import MatrixRustSDK

/// What the inbox shows for one chat.
struct Chat: Identifiable, Hashable {
    let id: String
    var name: String
    var network: Network
    /// The latest message, without who sent it.
    var previewText: String
    /// "You", or the sender's first name in a group.
    var previewAuthor: String?
    /// Stands for a photo, a voice message and so on.
    var previewSymbol: String?
    var date: Date?
    var isLatestOwn = false
    var unreadCount: Int
    var isMarkedUnread = false
    var isFavourite = false
    var isArchived = false
    var isMuted = false
    /// Kept out of the inbox until someone names or answers you.
    var isLowPriority = false
    /// When a snoozed chat comes back. Nil once that time has come.
    var snoozedUntil: Date?
    /// Since when a snoozed chat is back, until it is opened.
    var snoozeEnded: Date?
    var isInvite = false
    /// A conversation with a bridge's own bot, used to manage that bridge.
    var isBridgeChat = false
    var isDirect = true
    var memberCount = 2
    /// The other person in a bridged one-to-one chat.
    var contactId: String?
    /// Someone named you in a message you haven't read.
    var mentionsMe = false
    var avatar: Media?
    /// Unsent text, shown instead of the latest message. "Reply" when only the message to answer was chosen.
    var draft: String?

    /// The latest message in words, such as "Nina: Photo".
    var preview: String { [previewAuthor, previewText].compactMap { $0 }.joined(separator: ": ") }

    var isUnread: Bool { unreadCount > 0 || isMarkedUnread }

    /// A low priority chat that shows in the inbox all the same.
    var needsYou: Bool { isLowPriority && mentionsMe && isUnread }

    enum Place { case inbox, lowPriority, archive }

    /// Archive comes first: another app may archive a chat that has low priority here.
    var place: Place { isArchived ? .archive : isLowPriority ? .lowPriority : .inbox }

    /// "WhatsApp", or "WhatsApp · 6 people" for a group.
    var subtitle: String { isDirect ? network.title : "\(network.title) · \(memberCount) people" }
}

/// The inbox list: chats that need an answer first, then everything else. Each chat appears once.
struct InboxSections: Equatable {
    enum Folder { case inbox, favourites, lowPriority, archived }

    var unread: [Chat] = []
    var recent: [Chat] = []

    var isEmpty: Bool { unread.isEmpty && recent.isEmpty }

    init(chats: [Chat], folder: Folder = .inbox, network: Network? = nil) {
        var returned: [Chat] = []
        for chat in chats where !chat.isInvite && !chat.isBridgeChat && chat.snoozedUntil == nil {
            guard network == nil || chat.network == network else { continue }
            // Wherever it was, a chat that comes back does so in the inbox.
            if chat.snoozeEnded != nil {
                if folder == .inbox { returned.append(chat) }
                continue
            }
            switch folder {
            case .inbox: if chat.place != .inbox, chat.place != .lowPriority || !chat.needsYou { continue }
            case .favourites: if chat.isArchived || !chat.isFavourite { continue }
            case .lowPriority: if chat.place != .lowPriority { continue }
            case .archived: if !chat.isArchived { continue }
            }
            // Muted chats never ask for attention, so they stay in Recent. Low priority ones only when someone needs you.
            let asksAttention = chat.isLowPriority ? chat.needsYou && folder != .lowPriority : chat.isUnread && !chat.isMuted
            if asksAttention { unread.append(chat) } else { recent.append(chat) }
        }
        unread = returned.sorted { ($0.snoozeEnded ?? .distantPast) > ($1.snoozeEnded ?? .distantPast) } + unread
    }
}

extension Chat {
    init(room: Room, notifications: NotificationSettings) async {
        let info = try? await room.roomInfo()
        let latest = await room.latestEvent()

        var people = info?.serviceMembers ?? []
        people += info?.heroes.map(\.userId) ?? []
        if let inviter = info?.inviter?.userId { people.append(inviter) }

        id = room.id()
        name = info?.displayName ?? room.displayName() ?? "Unnamed chat"
        let ownUserId = room.ownUserId()
        network = Network.detect(userIds: people, for: ownUserId)
        unreadCount = Int(max(info?.numUnreadMessages ?? 0, info?.notificationCount ?? 0))
        isMarkedUnread = info?.isMarkedUnread ?? false
        isFavourite = info?.isFavourite ?? false
        isArchived = info?.isLowPriority ?? false
        // The mode in `info` lags behind until something else happens in the chat.
        isMuted = (try? await notifications.getUserDefinedRoomNotificationMode(roomId: room.id())) == .mute
        isInvite = info?.membership == .invited
        let others = info?.heroes.map(\.userId) ?? []
        // Commands go to this chat, so nobody else may be in it.
        isBridgeChat = !others.isEmpty && others.allSatisfy { Network.isBridgeBot($0, for: ownUserId) }
            && info?.serviceMembers.isEmpty != false && (info?.activeMembersCount ?? 0) <= 2
        // Every bridged chat includes the bridge's bot, which the SDK only counts once it has loaded the members.
        let bots = max(Int(info?.activeServiceMembersCount ?? 0), network != .matrix && !isBridgeChat ? 1 : 0)
        memberCount = max(0, Int(info?.activeMembersCount ?? 0) - bots)
        isDirect = memberCount <= 2
        contactId = isDirect && network != .matrix && !isBridgeChat ? others.first { !Network.isBridgeBot($0, for: ownUserId) } : nil
        // A bridged one-to-one chat often has no picture of its own, so fall back to the contact's.
        let avatarUrl = info?.avatarUrl ?? (isDirect ? info?.heroes.first?.avatarUrl : nil)
        avatar = avatarUrl.map(Media.init(avatarUrl:))

        draft = (try? await room.loadComposerDraft(threadRoot: nil)).flatMap(Self.text(of:))

        mentionsMe = (info?.numUnreadMentions ?? 0) > 0
        isLatestOwn = false
        switch latest {
        case .remote(let timestamp, _, let isOwn, let profile, let content):
            isLatestOwn = isOwn
            // The count leaves out muted chats.
            if unreadCount > 0, !isOwn, content.mentions(ownUserId) { mentionsMe = true }
            previewAuthor = isOwn ? "You" : isDirect ? nil : profile.nameAndAvatar.name?.firstWord
            previewText = content.previewText
            previewSymbol = content.previewSymbol
            date = Date(matrixTimestamp: timestamp)
        case .local(let timestamp, _, _, let content, _):
            isLatestOwn = true
            previewAuthor = "You"
            previewText = content.previewText
            previewSymbol = content.previewSymbol
            date = Date(matrixTimestamp: timestamp)
        case .remoteInvite:
            previewText = "New chat"
            date = nil
        case .none:
            previewText = info?.membership == .invited ? "New chat" : ""
            date = nil
        }
    }
}

extension Chat {
    static func text(of draft: ComposerDraft) -> String? {
        guard draft.plainText.isEmpty else { return draft.plainText }
        if case .reply = draft.draftType { return "Reply" }
        return nil
    }
}

extension Date {
    init(matrixTimestamp milliseconds: UInt64) {
        self.init(timeIntervalSince1970: TimeInterval(milliseconds) / 1000)
    }
}

extension TimelineItemContent {
    var isDeleted: Bool {
        if case .msgLike(let content) = self, case .redacted = content.kind { true } else { false }
    }

    func mentions(_ userId: String) -> Bool {
        guard case .msgLike(let content) = self, case .message(let message) = content.kind else { return false }
        return message.mentions?.userIds.contains(userId) == true
    }

    var previewText: String {
        switch self {
        case .msgLike(let content): content.kind.previewText
        case .callInvite, .rtcNotification: "Call"
        case .roomMembership, .profileChange, .state: "Chat updated"
        default: "Unsupported message"
        }
    }
}

extension TimelineItemContent {
    var previewSymbol: String? {
        guard case .msgLike(let content) = self, case .message(let message) = content.kind else { return nil }
        return switch message.msgType {
        case .image(let image): SharedPost(captionHTML: image.formattedCaption?.body)?.kind.symbol ?? "photo"
        case .video(let video): SharedPost(captionHTML: video.formattedCaption?.body)?.kind.symbol ?? "video"
        case .audio(let audio): audio.voice == nil ? "music.note" : "waveform"
        case .file: "doc"
        case .location: "mappin.and.ellipse"
        default: nil
        }
    }
}

extension MsgLikeKind {
    var previewText: String {
        switch self {
        case .message(let message):
            switch message.msgType {
            case .image(let image): SharedPost(captionHTML: image.formattedCaption?.body)?.kind.title ?? "Photo"
            case .video(let video): SharedPost(captionHTML: video.formattedCaption?.body)?.kind.title ?? "Video"
            case .audio(let audio) where audio.voice != nil:
                // "Voice message · 0:18"
                (["Voice message"] + [audio.audio?.duration ?? audio.info?.duration].compactMap { $0?.clock }).joined(separator: " · ")
            case .audio: "Audio"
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
