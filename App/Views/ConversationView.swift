import QuickLook
import SwiftUI

/// Opens a chat, then shows it.
struct ConversationScreen: View {
    let inbox: Inbox
    let chatId: String
    /// An older message to open the chat at, until the user goes to the latest ones.
    @State var focusedEventId: String?
    let onOpenNetwork: (Network) -> Void

    init(inbox: Inbox, chatId: String, focusedEventId: String? = nil, onOpenNetwork: @escaping (Network) -> Void) {
        self.inbox = inbox
        self.chatId = chatId
        _focusedEventId = State(initialValue: focusedEventId)
        self.onOpenNetwork = onOpenNetwork
    }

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
                ConversationView(conversation: conversation, inbox: inbox, onOpenNetwork: onOpenNetwork) { focusedEventId = nil }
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
        .toolbar {
            if let chat = inbox.chat(chatId) ?? conversation?.chat {
                ToolbarItem(placement: .principal) { header(chat) }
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
                await conversation.close()
                await inbox.refresh(chatId)
            }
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
    let inbox: Inbox
    let onOpenNetwork: (Network) -> Void
    /// Leaves an older message for the latest ones.
    let onShowLatest: () -> Void

    @State private var typing: [String] = []
    @State private var isLatestVisible = true
    @State private var scrollToLatest = 0
    @State private var messageToDelete: Message?
    @State private var openedImage: Media?
    @Environment(\.mediaLoader) private var loader
    @State private var openedFile: URL?
    @State private var player = VoicePlayer()
    @FocusState private var isWriting: Bool
    @Environment(\.scenePhase) private var scenePhase

    private var isOnline: Bool { inbox.connection != .offline }
    private var isFocused: Bool { conversation.focusedEventId != nil }

    private var problem: NetworkProblem? {
        conversation.chat.isBridgeChat ? nil : inbox.problem(with: conversation.chat.network)
    }

    private var focusedRowId: String? {
        conversation.focusedEventId.flatMap { eventId in conversation.messages.first { $0.eventId == eventId }?.id }
    }

    private func showLatest() {
        if isFocused { onShowLatest() } else { scrollToLatest += 1 }
    }

    var body: some View {
        MessageTable(rows: conversation.rows, focusedRowId: focusedRowId, scrollToLatest: scrollToLatest) { isVisible in
            isLatestVisible = isVisible
            if isVisible { Task { await conversation.loadNewer() } }
        } onReachOldest: {
            Task { await conversation.loadHistory() }
        } rowView: { row in
            MessageRow(row: row, conversation: conversation, messageToDelete: $messageToDelete, openedImage: $openedImage,
                       openedFile: $openedFile)
                .environment(player)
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
        .safeAreaInset(edge: .top, spacing: 0) {
            if let problem {
                Button { onOpenNetwork(conversation.chat.network) } label: {
                    WarningCard(title: problem.title(conversation.chat.network), detail: problem.detail, opensMore: true)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if !typing.isEmpty { typingStrip }
                Composer(conversation: conversation, isOnline: isOnline, isPaused: problem?.kind == .signedOut, isWriting: $isWriting,
                         onSend: showLatest)
            }
        }
        .task {
            for await names in inbox.typing(in: conversation.chat.id) { withAnimation { typing = names } }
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
        .quickLookPreview($openedFile)
        .environment(player)
        .onDisappear { player.stop() }
    }

    private var typingStrip: some View {
        HStack(spacing: 10) {
            Image(systemName: "ellipsis").font(.title3.bold()).symbolEffect(.variableColor.iterative)
            Text(typingText(typing, isDirect: conversation.chat.isDirect))
            Spacer(minLength: 0)
        }
        .font(.subheadline)
        .foregroundStyle(Theme.label)
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(Theme.incoming, in: .rect(cornerRadius: 20))
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .background(Theme.conversation)
        .accessibilityElement(children: .combine)
    }

    private struct ReadTrigger: Equatable {
        var latest: String?
        var isVisible: Bool
    }

    @ViewBuilder private var latestButton: some View {
        if isFocused {
            Button(action: showLatest) {
                Label("Latest", systemImage: "chevron.down")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.action)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(.regularMaterial, in: .capsule)
                    .overlay(Capsule().strokeBorder(Theme.rule))
            }
            .padding(14)
            .accessibilityLabel("Latest messages")
        } else if !isLatestVisible {
            Button(action: showLatest) {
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
    /// The network is signed out, so nothing would arrive.
    let isPaused: Bool
    @FocusState.Binding var isWriting: Bool
    let onSend: () -> Void

    @State private var recorder = VoiceRecorder()
    @State private var isSendingRecording = false
    @State private var picked: PickedAttachments?
    @Environment(VoicePlayer.self) private var player
    @Environment(\.scenePhase) private var scenePhase

    private struct PickedAttachments: Identifiable {
        let id = UUID()
        let items: [Attachment]
    }

    var body: some View {
        VStack(spacing: 8) {
            context
            if !isOnline {
                Text("You're offline. Your draft is saved.").font(.footnote).foregroundStyle(Theme.secondary)
            } else if isPaused {
                Text("\(conversation.draft.isEmpty ? "" : "Draft saved. ")Reconnect \(conversation.chat.network.title) to send.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
            if recorder.state != .idle {
                RecordingBar(recorder: recorder, canSend: isOnline && !isPaused && !isSendingRecording, onSend: sendRecording)
            } else {
                messageBox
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
        .sheet(item: $picked) { picked in
            AttachmentPreview(chat: conversation.chat, rules: conversation.rules, isOnline: isOnline && !isPaused, onSend: { items, caption in
                Task { await conversation.send(items, caption: caption) }
                onSend()
            }, attachments: picked.items)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: recorder.state)
        .onChange(of: scenePhase) { _, phase in if phase == .background { recorder.stop() } }
        .onDisappear { recorder.discard() }
    }

    private func record() {
        player.stop()
        isWriting = false
        Task {
            do { try await recorder.start(conversation.rules.voiceFormat) } catch { conversation.errorMessage = friendlyMessage(for: error) }
        }
    }

    private func sendRecording() {
        guard !isSendingRecording else { return }
        isSendingRecording = true
        Task {
            do {
                let recording = try recorder.finish()
                if await conversation.send(recording) {
                    recorder.discard()
                    try? FileManager.default.removeItem(at: recording.url)
                    onSend()
                }
            } catch {
                conversation.errorMessage = friendlyMessage(for: error)
            }
            isSendingRecording = false
        }
    }

    private var messageBox: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if !conversation.mode.isEdit {
                AttachmentButton(rules: conversation.rules) { picked = PickedAttachments(items: $0) }
                    onError: { conversation.errorMessage = friendlyMessage(for: $0) }
            }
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
                .disabled(!conversation.canSend || !isOnline || isPaused)
                .opacity(conversation.canSend && isOnline && !isPaused ? 1 : 0.4)
                .accessibilityLabel(conversation.mode.isEdit ? "Save" : "Send")
            } else if conversation.rules.canSend(ChatRules.voice) {
                Button(action: record) {
                    Image(systemName: "mic").font(.title3).foregroundStyle(Theme.label)
                        .frame(width: 48, height: 48)
                        .overlay(Circle().strokeBorder(Theme.rule))
                        .contentShape(.circle)
                }
                .accessibilityLabel("Record voice message")
            }
        }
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
