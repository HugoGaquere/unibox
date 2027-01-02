import SwiftUI
import UIKit

/// The messages of an open chat, and the message box.
struct ConversationView: View {
    @Bindable var conversation: Conversation
    let inbox: Inbox
    /// Leaves an older message for the latest ones.
    let onShowLatest: () -> Void
    /// Hides a message request in Pip.
    let onHide: () -> Void

    private let router: Router
    @State private var overlays: ConversationOverlays
    @State private var typing: [String] = []
    @State private var isLatestVisible = true
    @State private var scrollToLatest = 0
    @FocusState private var isWriting: Bool
    @Environment(VoicePlayer.self) private var player
    @Environment(Transcripts.self) private var transcripts
    @Environment(\.mediaLoader) private var loader
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(conversation: Conversation, inbox: Inbox, router: Router, onShowLatest: @escaping () -> Void, onHide: @escaping () -> Void) {
        self.conversation = conversation
        self.inbox = inbox
        self.router = router
        self.onShowLatest = onShowLatest
        self.onHide = onHide
        _overlays = State(initialValue: ConversationOverlays(conversation: conversation, inbox: inbox, router: router))
    }

    private var chat: Chat { conversation.chat }
    private var isOnline: Bool { inbox.connection != .offline }
    private var isFocused: Bool { conversation.focusedEventId != nil }
    private var problem: NetworkProblem? { chat.isBridgeChat ? nil : inbox.problem(with: chat.network) }
    private var isIncognito: Bool { !chat.isBridgeChat && inbox.settings.isIncognito(chat.id) }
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
                .modifier(EdgeBar(edge: .top) { notices })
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
        // Voice messages and Reels take turns.
        .onChange(of: player.isPlaying) { _, isPlaying in if isPlaying { overlays.reels.pause(keepsSound: true) } }
        .onChange(of: overlays.reels.isPlaying) { _, isPlaying in if isPlaying, player.isPlaying { player.togglePlayback() } }
        .onDisappear { overlays.reels.stop() }
        .onChange(of: conversation.draft.mode.target) { _, target in if target != nil { isWriting = true } }
        .onChange(of: overlays.writingRequests) { isWriting = true }
        .sensoryFeedback(.error, trigger: failedCount) { old, new in new > old }
        .onChange(of: failedCount) { old, new in
            if new > old { AccessibilityNotification.Announcement("Message failed to send").post() }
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
                UIPasteboard.general.string = conversation.draft.text
                conversation.draft.cancelMode()
            }
            Button("Cancel", role: .cancel) { conversation.draft.cancelMode() }
        } message: {
            Text("Your original message hasn't changed.")
        }
        .onChange(of: conversation.selection == nil) { _, isOver in if !isOver { isWriting = false } }
        .modifier(OverlayPresenter(overlays: overlays, conversation: conversation, inbox: inbox))
    }

    /// The controls end 12 points above the keyboard or the edge of the screen. The room for the home indicator counts.
    private static func gap(aboveEdge inset: CGFloat) -> CGFloat {
        inset > 0 && inset < 60 ? max(0, 12 - inset) : 12
    }

    /// The voice message being played shows more controls, a transcript takes room, and so do circles while selecting.
    private var resizedRows: [String: String] {
        if conversation.selection != nil {
            return Dictionary(conversation.messages.map { ($0.id, "selecting") }, uniquingKeysWith: { first, _ in first })
        }
        let transcripts = transcripts.states
        let played = player.currentId ?? player.failedId
        guard played != nil || !transcripts.isEmpty else { return [:] }
        let playing = player.failedId != nil ? "failed" : player.isLoading ? "loading" : "playing"
        var rows: [String: String] = [:]
        for message in conversation.messages {
            guard case .voice = message.content else { continue }
            let parts = [message.voiceId == played ? playing : nil, transcripts[message.voiceId].map { "\($0)" }].compactMap { $0 }
            if !parts.isEmpty { rows[message.id] = parts.joined(separator: " ") }
        }
        return rows
    }

    private var messages: some View {
        // Measures the bars and the keyboard, which the list scrolls behind.
        GeometryReader { area in
            MessageTable(rows: conversation.rows, revision: conversation.revision, focusedRowId: focusedRowId, scrollToLatest: scrollToLatest,
                         covered: area.safeAreaInsets, resized: resizedRows) { isVisible in
                isLatestVisible = isVisible
                if isVisible { Task { await conversation.loadNewer() } }
            } onReachOldest: {
                Task { await conversation.loadHistory() }
            } onRowHidden: { visible in
                overlays.reels.pause(unlessIn: visible)
            } canReply: { row in
                conversation.selection == nil && row.message.map { conversation.canReply(to: $0) } ?? false
            } onReply: { row in
                if let message = row.message { overlays.reply(to: message) }
            } rowView: { row in
                MessageRow(row: row, conversation: conversation, overlays: overlays)
                    .environment(player)
                    .environment(transcripts)
                    // Table cells don't inherit the environment, and they are reused for other rows.
                    .environment(\.mediaLoader, loader)
                    .environment(\.openURL, OpenURLAction { overlays.open($0) })
                    .id(row.id)
            }
            .ignoresSafeArea()
        }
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

    @ViewBuilder private var notices: some View {
        if problem != nil || isIncognito {
            VStack(spacing: 8) {
                if let problem {
                    Button { router.open(.network(chat.network)) } label: {
                        WarningCard(title: problem.title(chat.network), detail: problem.detail, opensMore: true)
                    }
                    .buttonStyle(.plain)
                }
                if isIncognito { incognitoStrip }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
    }

    private var incognitoStrip: some View {
        HStack {
            Text("Incognito").foregroundStyle(Theme.label)
                .accessibilityLabel("Incognito on for \(chat.name). Replying can mark messages as read.")
            Spacer()
            Button("Change") { router.open(.readReceipts(chatId: chat.id)) }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.action)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .font(.body.weight(.semibold))
        .padding(.horizontal, 20)
        .frame(minHeight: 48)
        .glass(in: Capsule())
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if !typing.isEmpty { typingStrip }
            if conversation.isRequest { RequestPanel(conversation: conversation, inbox: inbox, onHide: onHide) }
            if canWrite, isIncognito, chat.network != .matrix {
                // On glass, because messages pass behind it. The strip at the top says it to VoiceOver.
                Text("Replying can mark messages as read.")
                    .font(.footnote)
                    .foregroundStyle(Theme.label)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .glass(in: Capsule())
                    .accessibilityHidden(true)
            }
            if canWrite {
                Composer(conversation: conversation, draft: conversation.draft, isOnline: isOnline, isPaused: problem?.kind == .signedOut,
                         isWriting: $isWriting, onSend: showLatest)
            }
        }
        .padding(.horizontal, 16)
    }

    private var forwardButton: some View {
        let count = conversation.selectedMessages.count
        return Button { overlays.forward(conversation.selectedMessages) } label: {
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
