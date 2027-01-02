import QuickLook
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
                ConversationView(conversation: conversation, inbox: inbox) { focusedEventId = nil } onHide: { hide(conversation.chat) }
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
            Button(chat.isFavourite ? "Remove from favourites" : "Favourite",
                   systemImage: chat.isFavourite ? "star.slash" : "star") {
                Task { await inbox.setFavourite(chat, !chat.isFavourite) }
            }
            Button(chat.isMuted ? "Unmute" : "Mute", systemImage: chat.isMuted ? "bell" : "bell.slash") {
                Task { await inbox.setMuted(chat, !chat.isMuted) }
            }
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

private struct ConversationView: View {
    @Bindable var conversation: Conversation
    let inbox: Inbox
    /// Leaves an older message for the latest ones.
    let onShowLatest: () -> Void
    /// Hides a message request in Pip.
    let onHide: () -> Void

    @Environment(Router.self) private var router
    @State private var typing: [String] = []
    @State private var isLatestVisible = true
    @State private var scrollToLatest = 0
    @State private var messageToDelete: Message?
    @State private var openedPhoto: OpenedPhoto?
    @Environment(\.mediaLoader) private var loader
    @State private var openedFile: URL?
    @State private var reactionSheet: ReactionSheet?
    @State private var forwarding: Forwarding?
    @Environment(VoicePlayer.self) private var player
    @FocusState private var isWriting: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var chat: Chat { conversation.chat }
    private var isOnline: Bool { inbox.connection != .offline }
    private var isFocused: Bool { conversation.focusedEventId != nil }
    private var problem: NetworkProblem? { chat.isBridgeChat ? nil : inbox.problem(with: chat.network) }
    private var canWrite: Bool { !conversation.isRequest || conversation.requestAnswer == .reply }

    private var focusedRowId: String? {
        conversation.focusedEventId.flatMap { eventId in conversation.messages.first { $0.eventId == eventId }?.id }
    }

    private var failedCount: Int { conversation.messages.count { $0.sendState == .failed } }

    private func showLatest() {
        if isFocused { onShowLatest() } else { scrollToLatest += 1 }
    }

    var body: some View {
        GeometryReader { screen in
            messages
                .overlay { if conversation.rows.isEmpty { emptyState } }
                .overlay(alignment: .bottomTrailing) { latestButton }
                .modifier(EdgeBar(edge: .top) { warning })
                .modifier(EdgeBar(edge: .bottom) {
                    Group { if conversation.selection == nil { bottomBar } else { forwardButton } }.padding(.bottom, Self.gap(aboveEdge: screen.safeAreaInsets.bottom))
                })
        }
        .task {
            for await names in inbox.typing(in: chat.id) { withAnimation { typing = names } }
        }
        .task { await conversation.start() }
        // Runs again for each new message, so an open chat stays read.
        .task(id: ReadTrigger(latest: conversation.rows.last?.id, isVisible: isLatestVisible && scenePhase == .active)) {
            if isLatestVisible, scenePhase == .active, !conversation.rows.isEmpty { await conversation.markRead() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { Task { await conversation.saveDraft() } }
        }
        .onChange(of: conversation.mode) { _, mode in if mode != .new { isWriting = true } }
        .sensoryFeedback(.error, trigger: failedCount) { old, new in new > old }
        .onChange(of: failedCount) { old, new in
            if new > old { AccessibilityNotification.Announcement("Message failed to send").post() }
        }
        .confirmationDialog("Delete this message?", isPresented: isPresent($messageToDelete), titleVisibility: .visible,
                            presenting: messageToDelete) { message in
            Button("Delete for everyone", role: .destructive) {
                messageToDelete = nil
                Task { await conversation.delete(message) }
            }
            Button("Cancel", role: .cancel) { messageToDelete = nil }
        }
        .alert("That didn't work", isPresented: isPresent($conversation.errorMessage)) {
            Button("OK") { conversation.errorMessage = nil }
        } message: {
            Text(conversation.errorMessage ?? "")
        }
        .alert(conversation.missingAccess == .camera ? "Camera access is off" : "Microphone access is off",
               isPresented: isPresent($conversation.missingAccess)) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(conversation.missingAccess == .camera ? "Allow Pip to use the camera in Settings to take photos."
                : "Allow Pip to use the microphone in Settings to record voice messages.")
        }
        .alert("Time to edit has passed", isPresented: $conversation.isEditTooLate) {
            Button("Copy changes") {
                UIPasteboard.general.string = conversation.draft
                conversation.cancelMode()
            }
            Button("Cancel", role: .cancel) { conversation.cancelMode() }
        } message: {
            Text("Your original message hasn't changed.")
        }
        .fullScreenCover(item: $openedPhoto) { ImageViewer(photo: $0) }
        .quickLookPreview($openedFile)
        .onChange(of: conversation.selection == nil) { _, isOver in if !isOver { isWriting = false } }
        .sheet(item: $forwarding) { forwarding in
            ForwardSheet(forwarding: forwarding, inbox: inbox, source: chat) { conversation.selection = nil }
                .environment(router)
        }
        .sheet(item: $reactionSheet) { sheet in
            switch sheet {
            case .pick(let message):
                ReactionPicker { emoji in Task { await conversation.toggleReaction(emoji, on: message) } }
            case .people(let message):
                ReactionPeople(conversation: conversation, inbox: inbox, message: message)
            }
        }
    }

    /// The controls end 12 points above the keyboard or the edge of the screen. The room for the home indicator counts.
    private static func gap(aboveEdge inset: CGFloat) -> CGFloat {
        inset > 0 && inset < 60 ? max(0, 12 - inset) : 12
    }

    /// The voice message being played shows more controls, and circles take room while selecting.
    private var resizedRows: [String: String] {
        if conversation.selection != nil {
            return Dictionary(conversation.messages.map { ($0.id, "selecting") }, uniquingKeysWith: { first, _ in first })
        }
        let (current, failed) = (player.currentId, player.failedId)
        guard let id = current ?? failed,
              let message = conversation.messages.last(where: { ($0.eventId ?? $0.id) == id }) else { return [:] }
        return [message.id: failed != nil ? "failed" : player.isLoading ? "loading" : "playing"]
    }

    private var messages: some View {
        // Measures the bars and the keyboard, which the list scrolls behind.
        GeometryReader { area in
            MessageTable(rows: conversation.rows, focusedRowId: focusedRowId, scrollToLatest: scrollToLatest,
                         covered: area.safeAreaInsets, resized: resizedRows) { isVisible in
                isLatestVisible = isVisible
                if isVisible { Task { await conversation.loadNewer() } }
            } onReachOldest: {
                Task { await conversation.loadHistory() }
            } canReply: { row in
                conversation.selection == nil && row.message.map { conversation.canReply(to: $0) } ?? false
            } onReply: { row in
                if let message = row.message { reply(to: message) }
            } rowView: { row in
                MessageRow(row: row, conversation: conversation, messageToDelete: $messageToDelete, openedPhoto: $openedPhoto,
                           openedFile: $openedFile, reactionSheet: $reactionSheet, onReply: reply, onForward: { message in
                    forwarding = Forwarding(messages: [message], source: conversation, inbox: inbox)
                }) { router.openApp(of: chat.network, contactId: chat.contactId) }
                    .environment(player)
                    // Table cells don't inherit the environment, and they are reused for other rows.
                    .environment(\.mediaLoader, loader)
                    .environment(\.openURL, OpenURLAction { openLink($0) })
                    .id(row.id)
            }
            .ignoresSafeArea()
        }
    }

    private func reply(to message: Message) {
        conversation.reply(to: message)
        // The mode may already be a reply, to another message.
        isWriting = true
    }

    /// A person's name opens their details. Other links open as usual.
    private func openLink(_ url: URL) -> OpenURLAction.Result {
        guard url.scheme == Message.personScheme,
              let id = url.absoluteString.dropFirst(Message.personScheme.count + 1).removingPercentEncoding else { return .systemAction }
        if case .loaded(let people) = conversation.people, let person = people.first(where: { $0.id == id }) {
            if person.isMe { router.showsSettings = true } else { router.open(.member(person, chatId: chat.id)) }
        }
        return .handled
    }

    @ViewBuilder private var emptyState: some View {
        if !conversation.hasLoaded {
            ProgressView()
        } else if chat.isBridgeChat || !chat.isDirect {
            ContentUnavailableView("No messages yet", systemImage: "bubble.left.and.bubble.right")
        } else {
            ContentUnavailableView("Say hello to \(chat.name.firstWord)", systemImage: "square.and.pencil",
                                   description: Text("Messages will go to \(chat.name) on \(chat.network.title)."))
        }
    }

    @ViewBuilder private var warning: some View {
        if let problem {
            Button { router.open(.network(chat.network)) } label: {
                WarningCard(title: problem.title(chat.network), detail: problem.detail, opensMore: true)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if !typing.isEmpty { typingStrip }
            if conversation.isRequest { RequestPanel(conversation: conversation, inbox: inbox, onHide: onHide) }
            if canWrite {
                Composer(conversation: conversation, isOnline: isOnline, isPaused: problem?.kind == .signedOut,
                         isWriting: $isWriting, onSend: showLatest)
            }
        }
        .padding(.horizontal, 16)
    }

    private var forwardButton: some View {
        let count = conversation.selectedMessages.count
        return Button { forwarding = Forwarding(messages: conversation.selectedMessages, source: conversation, inbox: inbox) } label: {
            PrimaryLabel(title: count == 1 ? "Forward 1 message" : "Forward \(count) messages")
        }
        .primaryAction()
        .disabled(count == 0)
        .padding(.horizontal, 16)
    }

    private var typingStrip: some View {
        HStack(spacing: 10) {
            Image(systemName: "ellipsis").font(.title3.bold()).symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
            Text(typingText(typing, isDirect: chat.isDirect))
            Spacer(minLength: 0)
        }
        .font(.subheadline)
        .foregroundStyle(Theme.label)
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(Theme.incoming, in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }

    private struct ReadTrigger: Equatable {
        var latest: String?
        var isVisible: Bool
    }

    @ViewBuilder private var latestButton: some View {
        if isFocused || !isLatestVisible {
            Button(action: showLatest) {
                if isFocused {
                    Label("Latest", systemImage: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.label)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .glass(in: Capsule(), isInteractive: true)
                } else {
                    Glyph(symbol: "chevron.down", size: 44)
                }
            }
            .buttonStyle(.plain)
            .padding(.trailing, 16)
            .padding(.bottom, 8)
            .accessibilityLabel("Latest messages")
        }
    }
}

/// Drives a dialog from an optional value: closing the dialog clears it.
func isPresent<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
    Binding { value.wrappedValue != nil } set: { if !$0 { value.wrappedValue = nil } }
}

struct QuoteView: View {
    let author: String
    let excerpt: String
    let accent: Color
    let text: Color
    var lineLimit = 2

    var body: some View {
        HStack(spacing: 9) {
            Capsule().fill(accent).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(author).font(.footnote.weight(.semibold)).foregroundStyle(accent)
                Text(excerpt).font(.footnote).foregroundStyle(text).lineLimit(lineLimit)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
