import SwiftUI

/// One chat in a list, with its swipe and long-press actions.
struct ChatRow: View {
    let chat: Chat
    let inbox: Inbox
    let onArchive: () -> Void
    let onOpen: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var typing: [String] = []

    var body: some View {
        Button(action: onOpen) {
            Group {
                if typeSize.isAccessibilitySize { largeLayout } else { standardLayout }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenDescription)
        .accessibilityAddTraits(.isButton)
        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(Theme.rule)
        .alignmentGuide(.listRowSeparatorLeading) { _ in typeSize.isAccessibilitySize ? 0 : 69 }
        .task(id: chat.id) {
            typing = []
            for await names in inbox.typing(in: chat.id) { typing = names }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            readButton.tint(Theme.action)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            archiveButton.tint(.indigo)
            muteButton.tint(.gray)
        }
        .contextMenu {
            Group {
                readButton
                Button(chat.isFavourite ? "Remove from favourites" : "Favourite",
                       systemImage: chat.isFavourite ? "star.slash" : "star") {
                    Task { await inbox.setFavourite(chat, !chat.isFavourite) }
                }
                muteButton
                archiveButton
            }
            .tint(Theme.label)
        }
    }

    // MARK: - Actions

    private var readButton: some View {
        Button(chat.isUnread ? "Mark as read" : "Mark as unread",
               systemImage: chat.isUnread ? "envelope.open" : "envelope.badge") {
            Task { await inbox.toggleRead(chat) }
        }
    }

    private var muteButton: some View {
        Button(chat.isMuted ? "Unmute" : "Mute", systemImage: chat.isMuted ? "bell" : "bell.slash") {
            Task { await inbox.setMuted(chat, !chat.isMuted) }
        }
    }

    private var archiveButton: some View {
        Button(chat.isArchived ? "Unarchive" : "Archive",
               systemImage: chat.isArchived ? "tray.and.arrow.up" : "archivebox") {
            if chat.isArchived { Task { await inbox.setArchived(chat, false) } } else { onArchive() }
        }
    }

    // MARK: - Layouts

    private var standardLayout: some View {
        HStack(spacing: 15) {
            avatar
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    title.lineLimit(1)
                    marks
                    Spacer(minLength: 8)
                    time
                }
                HStack(alignment: .top, spacing: 8) {
                    preview.lineLimit(1)
                    Spacer(minLength: 0)
                    counter
                }
            }
        }
        .frame(minHeight: 85)
    }

    /// Names and previews wrap instead of being cut off, and the network is spelled out.
    private var largeLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Avatar(name: chat.name, media: chat.avatar, tint: chat.network.color, size: 54)
                title
                marks
                Spacer(minLength: 0)
                counter
            }
            preview.lineLimit(3)
            HStack {
                Text(chat.network.title).foregroundStyle(chat.network.color)
                Spacer()
                time
            }
            .font(.footnote)
        }
        .padding(.vertical, 12)
    }

    private var avatar: some View {
        Avatar(name: chat.name, media: chat.avatar, tint: chat.network.color, size: 54)
            .overlay(alignment: .bottomTrailing) {
                Text(chat.network.shortTitle)
                    .font(.caption2.bold())
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .foregroundStyle(Theme.onBadge)
                    .padding(.horizontal, 5)
                    .frame(height: 18)
                    .background(chat.network.color, in: .capsule)
                    .padding(2)
                    .background(Theme.canvas, in: .capsule)
                    .offset(x: 5, y: 3)
            }
    }

    private var title: some View { Text(chat.name).font(.headline).foregroundStyle(Theme.label) }

    @ViewBuilder private var marks: some View {
        Group {
            if chat.isFavourite { Image(systemName: "star.fill") }
            if chat.isMuted { Image(systemName: "bell.slash") }
        }
        .font(.footnote)
        .foregroundStyle(Theme.secondary)
    }

    private var preview: some View {
        Group {
            if let draft = chat.draft, !draft.isEmpty {
                Text("Draft: ").foregroundStyle(Theme.destructive) + Text(draft)
            } else if !typing.isEmpty {
                Text(typingText(typing, isDirect: chat.isDirect)).foregroundStyle(Theme.action)
            } else {
                latestMessage
            }
        }
        .font(.subheadline)
        .foregroundStyle(needsAttention ? Theme.label : Theme.secondary)
    }

    private var latestMessage: Text {
        let mention = chat.mentionsMe && chat.isUnread ? Text("@ You").foregroundStyle(Theme.action) + Text(" · ") : Text("")
        let author = chat.previewAuthor.map { Text("\($0): ") } ?? Text("")
        let symbol = chat.previewSymbol.map { Text(Image(systemName: $0)) + Text(" ") } ?? Text("")
        return mention + author + symbol + Text(chat.previewText)
    }

    @ViewBuilder private var time: some View {
        if let date = chat.date {
            Text(Self.timeText(date))
                .font(.footnote)
                .foregroundStyle(needsAttention ? Theme.action : Theme.secondary)
        }
    }

    @ViewBuilder private var counter: some View {
        if needsAttention, chat.unreadCount > 0 {
            Text(chat.unreadCount > 99 ? "99+" : "\(chat.unreadCount)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.onAction)
                .padding(.horizontal, 6)
                .frame(minWidth: 21, minHeight: 21)
                .background(Theme.action, in: .capsule)
        } else if chat.isUnread {
            Circle().fill(chat.isMuted ? Theme.secondary : Theme.action).frame(width: 10, height: 10).padding(.top, 5)
        }
    }

    private var needsAttention: Bool { chat.isUnread && !chat.isMuted }

    private var spokenDescription: String {
        var parts = [chat.name, chat.network.title]
        if chat.unreadCount > 0 { parts.append("\(chat.unreadCount) unread") } else if chat.isMarkedUnread { parts.append("Marked as unread") }
        if chat.mentionsMe, chat.isUnread { parts.append("Mentions you") }
        if chat.isMuted { parts.append("Muted") }
        if chat.isFavourite { parts.append("Favourite") }
        parts.append(chat.draft.map { "Draft: \($0)" } ?? chat.preview)
        if let date = chat.date { parts.append(Self.timeText(date)) }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func timeText(_ date: Date, calendar: Calendar = .current, now: Date = .now) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return date.formatted(date: .omitted, time: .shortened) }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        if let week = calendar.date(byAdding: .day, value: -6, to: now), date > week {
            return date.formatted(.dateTime.weekday(.wide))
        }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}

/// "Typing…" in a one-to-one chat, otherwise who is typing.
func typingText(_ names: [String], isDirect: Bool) -> String {
    switch names.count {
    case _ where isDirect: "Typing…"
    case 1: "\(names[0]) is typing…"
    case 2: "\(names[0]) and \(names[1]) are typing…"
    default: "Several people are typing…"
    }
}
