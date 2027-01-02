/// Something you can do with a chat from a swipe or a menu. Each has one name, symbol and effect, wherever it appears.
enum ChatAction: String, CaseIterable, Identifiable {
    case read, favourite, mute, snooze, lowPriority, archive

    var id: Self { self }

    /// What to call it where no chat is at hand, such as in Settings.
    var name: String {
        switch self {
        case .read: "Mark read or unread"
        case .favourite: "Favourite"
        case .mute: "Mute"
        case .snooze: "Snooze"
        case .lowPriority: "Low Priority"
        case .archive: "Archive"
        }
    }

    /// Names what would happen, which depends on the chat.
    func title(for chat: Chat) -> String {
        switch self {
        case .read: chat.isUnread ? "Mark as read" : "Mark as unread"
        case .favourite: chat.isFavourite ? "Remove from favourites" : "Favourite"
        case .mute: chat.isMuted ? "Unmute" : "Mute"
        case .snooze: chat.snoozedUntil == nil ? "Snooze" : "Change snooze"
        case .lowPriority: chat.isLowPriority ? "Move to Inbox" : "Low Priority"
        case .archive: chat.isArchived ? "Unarchive" : "Archive"
        }
    }

    func symbol(for chat: Chat) -> String {
        switch self {
        case .read: chat.isUnread ? "envelope.open" : "envelope.badge"
        case .favourite: chat.isFavourite ? "star.slash" : "star"
        case .mute: chat.isMuted ? "bell" : "bell.slash"
        case .snooze: "clock"
        case .lowPriority: chat.isLowPriority ? "tray.and.arrow.up" : "tray.and.arrow.down"
        case .archive: chat.isArchived ? "tray.and.arrow.up" : "archivebox"
        }
    }
}

extension Inbox {
    /// Returns false when the server didn't accept the change. To snooze, use `snooze(_:until:alerts:)`, which needs a time.
    @discardableResult
    func perform(_ action: ChatAction, on chat: Chat) async -> Bool {
        switch action {
        case .read: await setRead(chat, chat.isUnread)
        case .favourite: await setFavourite(chat, !chat.isFavourite)
        case .mute: await setMuted(chat, !chat.isMuted)
        case .lowPriority: await move(chat, to: chat.isLowPriority ? .inbox : .lowPriority)
        case .archive: await setArchived(chat, !chat.isArchived)
        case .snooze: false
        }
    }
}
