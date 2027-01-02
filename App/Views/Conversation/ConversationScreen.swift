import SwiftUI

/// Opens a chat, then shows it.
struct ConversationScreen: View {
    let inbox: Inbox
    let chatId: String
    /// The chat's place in the navigation path.
    private let route: Route
    /// An older message to open the chat at, until the user goes to the latest ones.
    @State private var focusedEventId: String?

    init(inbox: Inbox, chatId: String, focusedEventId: String? = nil) {
        self.inbox = inbox
        self.chatId = chatId
        route = focusedEventId.map { .message(chatId: chatId, eventId: $0) } ?? .chat(chatId)
        _focusedEventId = State(initialValue: focusedEventId)
    }

    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var conversation: Conversation?
    @State private var failure: String?
    @State private var attempt = 0

    private struct LoadTrigger: Equatable {
        var eventId: String?
        var attempt: Int
    }

    var body: some View {
        Group {
            if let conversation {
                ConversationView(conversation: conversation, inbox: inbox, router: router) { focusedEventId = nil } onHide: { hide(conversation.chat) }
                    .id(ObjectIdentifier(conversation))
            } else if let failure {
                if focusedEventId != nil { missingMessage } else {
                    ContentUnavailableView("Couldn't open this chat", systemImage: "exclamationmark.triangle", description: Text(failure))
                }
            } else if focusedEventId != nil {
                ProgressView("Finding this message…")
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.conversation)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(conversation?.selection != nil)
        .modifier(LegacyBarBackground())
        .toolbar {
            if let conversation, let selection = conversation.selection {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { conversation.selection = nil }.tint(Theme.label)
                }
                ToolbarItem(placement: .principal) { Text("\(selection.count) selected").font(.headline) }
            } else if let chat = inbox.chat(chatId) ?? conversation?.chat {
                if #available(iOS 26, *) {
                    ToolbarItem(placement: .principal) { header(chat) }.sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .principal) { header(chat) }
                }
                ToolbarItem(placement: .topBarTrailing) { menu(chat) }
            }
        }
        .task(id: LoadTrigger(eventId: focusedEventId, attempt: attempt)) {
            if let conversation {
                // The screen came back into view, and already shows what it should.
                guard conversation.focusedEventId != focusedEventId else { return }
                self.conversation = nil
                await conversation.close()
            }
            failure = nil
            guard let chat = inbox.chat(chatId) else { return }
            do { conversation = try await inbox.openConversation(chat, at: focusedEventId) } catch { failure = friendlyMessage(for: error) }
        }
        .onDisappear {
            guard let conversation else { return }
            Task {
                await conversation.saveDraft()
                await inbox.refresh(chatId)
                // Another screen may just lie on top, such as the chat's details. The path is settled after the animation.
                try? await Task.sleep(for: .milliseconds(600))
                if !router.path.contains(route) { await conversation.close() }
            }
        }
    }

    private func hide(_ chat: Chat) {
        router.close(route)
        Task {
            guard await inbox.setArchived(chat, true) else { return }
            router.offerUndo("Hidden in Pip") { await inbox.setArchived(chat, false) }
        }
    }

    private var missingMessage: some View {
        let isOffline = inbox.connection == .offline
        return ContentUnavailableView {
            Label(isOffline ? "Message not saved on this iPhone" : "Message unavailable", systemImage: "text.bubble")
        } description: {
            Text(isOffline ? "Reconnect to load it." : "It may have been deleted.")
        } actions: {
            if isOffline { Button("Try again") { attempt += 1 } }
            Button("Open latest") { focusedEventId = nil }
        }
    }

    private func header(_ chat: Chat) -> some View {
        Button { if !chat.isBridgeChat { router.open(.details(chatId: chat.id)) } } label: {
            HStack(spacing: 9) {
                if !typeSize.isAccessibilitySize {
                    Avatar(name: chat.name, media: chat.avatar, tint: chat.network.color, size: 36)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(chat.name).font(.headline).foregroundStyle(Theme.label).lineLimit(1)
                    Text(chat.subtitle).font(.footnote).foregroundStyle(chat.network.color).lineLimit(1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(chat.name), \(chat.subtitle)\(chat.isBridgeChat ? "" : ", chat details")")
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityIdentifier("chat-header")
    }

    private func menu(_ chat: Chat) -> some View {
        Menu("More", systemImage: "ellipsis") {
            if !chat.isBridgeChat {
                Button("Chat details", systemImage: "info.circle") { router.open(.details(chatId: chat.id)) }
            }
            ForEach([ChatAction.favourite, .mute]) { ChatActionButton(action: $0, chat: chat, inbox: inbox, router: router) }
        }
        .tint(Theme.label)
    }
}

/// Before iOS 26 the title needs the normal bar behind it, because messages scroll underneath.
private struct LegacyBarBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content } else { content.toolbarBackground(.visible, for: .navigationBar) }
    }
}
