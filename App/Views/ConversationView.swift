import SwiftUI

/// Opens a chat, then shows it.
struct ConversationScreen: View {
    let inbox: Inbox
    let chatId: String

    @State private var conversation: Conversation?
    @State private var failure: String?

    var body: some View {
        Group {
            if let conversation {
                ConversationView(conversation: conversation, isOnline: inbox.connection != .offline)
            } else if let failure {
                ContentUnavailableView("Couldn't open this chat", systemImage: "exclamationmark.triangle", description: Text(failure))
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.conversation)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let chat = inbox.chat(chatId) ?? conversation?.chat {
                ToolbarItem(placement: .principal) { header(chat) }
                ToolbarItem(placement: .topBarTrailing) { menu(chat) }
            }
        }
        .task {
            guard conversation == nil, let chat = inbox.chat(chatId) else { return }
            do { conversation = try await inbox.openConversation(chat) } catch { failure = friendlyMessage(for: error) }
        }
        .onDisappear {
            guard let conversation else { return }
            Task {
                await conversation.close()
                await inbox.refresh(chatId)
            }
        }
    }

    private func header(_ chat: Chat) -> some View {
        HStack(spacing: 9) {
            Avatar(name: chat.name, media: chat.avatar, tint: chat.network.color, size: 36)
            VStack(alignment: .leading, spacing: 0) {
                Text(chat.name).font(.headline).foregroundStyle(Theme.label).lineLimit(1)
                Text(chat.subtitle).font(.footnote).foregroundStyle(chat.network.color).lineLimit(1)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func menu(_ chat: Chat) -> some View {
        Menu("More", systemImage: "ellipsis") {
            Button(chat.isFavourite ? "Remove from favourites" : "Favourite",
                   systemImage: chat.isFavourite ? "star.slash" : "star") {
                Task { await inbox.setFavourite(chat, !chat.isFavourite) }
            }
            Button(chat.isMuted ? "Unmute" : "Mute", systemImage: chat.isMuted ? "bell" : "bell.slash") {
                Task { await inbox.setMuted(chat, !chat.isMuted) }
            }
        }
    }
}

private struct ConversationView: View {
    @Bindable var conversation: Conversation
    let isOnline: Bool

    @State private var isLatestVisible = true
    @State private var scrollToLatest = 0
    @State private var messageToDelete: Message?
    @State private var openedImage: Media?
    @Environment(\.mediaLoader) private var loader
    @FocusState private var isWriting: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        MessageTable(rows: conversation.rows, scrollToLatest: scrollToLatest) { isVisible in
            isLatestVisible = isVisible
        } onReachOldest: {
            Task { await conversation.loadHistory() }
        } rowView: { row in
            MessageRow(row: row, conversation: conversation, messageToDelete: $messageToDelete, openedImage: $openedImage)
                // Table cells don't inherit the environment, and they are reused for other rows.
                .environment(\.mediaLoader, loader)
                .id(row.id)
        }
        .overlay {
            if conversation.rows.isEmpty {
                if conversation.hasLoaded {
                    ContentUnavailableView("No messages yet", systemImage: "bubble.left.and.bubble.right")
                } else {
                    ProgressView()
                }
            }
        }
        .overlay(alignment: .bottomTrailing) { latestButton }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Composer(conversation: conversation, isOnline: isOnline, isWriting: $isWriting) { scrollToLatest += 1 }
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
        .fullScreenCover(item: $openedImage) { ImageViewer(media: $0) }
    }

    private struct ReadTrigger: Equatable {
        var latest: String?
        var isVisible: Bool
    }

    @ViewBuilder private var latestButton: some View {
        if !isLatestVisible {
            Button { scrollToLatest += 1 } label: {
                Image(systemName: "chevron.down")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.label)
                    .frame(width: 44, height: 44)
                    .background(.regularMaterial, in: .circle)
                    .overlay(Circle().strokeBorder(Theme.rule))
            }
            .padding(14)
            .accessibilityLabel("Latest messages")
        }
    }
}

private struct Composer: View {
    @Bindable var conversation: Conversation
    let isOnline: Bool
    @FocusState.Binding var isWriting: Bool
    let onSend: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            context
            if !isOnline {
                Text("You're offline. Your draft is saved.").font(.footnote).foregroundStyle(Theme.secondary)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Message", text: $conversation.draft, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($isWriting)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .frame(minHeight: 48)
                    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Theme.rule))
                    .accessibilityIdentifier("composer")
                if !conversation.draft.isEmpty || conversation.mode.isEdit {
                    Button {
                        Task {
                            await conversation.send()
                            onSend()
                        }
                    } label: {
                        Image(systemName: conversation.mode.isEdit ? "checkmark" : "arrow.up")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Theme.onAction)
                            .frame(width: 48, height: 48)
                            .background(Theme.action, in: .circle)
                    }
                    .disabled(!conversation.canSend || !isOnline)
                    .opacity(conversation.canSend && isOnline ? 1 : 0.4)
                    .accessibilityLabel(conversation.mode.isEdit ? "Save" : "Send")
                }
            }
            if let remaining = conversation.remainingCharacters, remaining < 100 {
                Text(remaining >= 0 ? "\(remaining) characters left" : "\(-remaining) characters too long for \(conversation.chat.network.title)")
                    .font(.footnote)
                    .foregroundStyle(remaining >= 0 ? Theme.secondary : Theme.destructive)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.conversation)
    }

    @ViewBuilder private var context: some View {
        switch conversation.mode {
        case .new: EmptyView()
        case .reply(let message): contextBar(title: message.isOwn ? "You" : message.senderName, text: message.plainText)
        case .edit(let message): contextBar(title: "Edit message", text: message.plainText)
        }
    }

    private func contextBar(title: String, text: String) -> some View {
        HStack(spacing: 10) {
            QuoteView(author: title, excerpt: text, accent: Theme.action, text: Theme.label)
            Spacer(minLength: 0)
            Button("Cancel", systemImage: "xmark") { conversation.cancelMode() }
                .labelStyle(.iconOnly)
                .foregroundStyle(Theme.label)
                .frame(width: 44, height: 44)
        }
        .padding(.leading, 14)
        .padding(.vertical, 6)
        .background(Theme.incoming, in: .rect(cornerRadius: 18))
    }
}

/// Drives a dialog from an optional value: closing the dialog clears it.
private func isPresent<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
    Binding { value.wrappedValue != nil } set: { if !$0 { value.wrappedValue = nil } }
}

struct QuoteView: View {
    let author: String
    let excerpt: String
    let accent: Color
    let text: Color

    var body: some View {
        HStack(spacing: 9) {
            Capsule().fill(accent).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(author).font(.footnote.weight(.semibold)).foregroundStyle(accent)
                Text(excerpt).font(.footnote).foregroundStyle(text).lineLimit(2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension Media: Identifiable {
    var id: String { url }
}

private struct ImageViewer: View {
    let media: Media
    @Environment(\.dismiss) private var dismiss
    @State private var zoom = 1.0
    @GestureState private var pinch = 1.0

    var body: some View {
        RemoteImage(media: media, size: nil, contentMode: .fit) { ProgressView().tint(.white) }
            .scaleEffect(zoom * pinch)
            .gesture(MagnifyGesture()
                .updating($pinch) { value, state, _ in state = value.magnification }
                .onEnded { zoom = min(max(zoom * $0.magnification, 1), 5) })
            .onTapGesture(count: 2) { withAnimation { zoom = zoom > 1 ? 1 : 2.5 } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .overlay(alignment: .topLeading) {
                Button("Close", systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: .circle)
                    .padding(16)
            }
            .environment(\.colorScheme, .dark)
    }
}
