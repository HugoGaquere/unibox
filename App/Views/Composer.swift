import SwiftUI

/// The message box: three separate glass shapes, with what you reply to or edit inside the middle one.
struct Composer: View {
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
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let recordingId = "recording"

    private struct PickedAttachments: Identifiable {
        let id = UUID()
        let items: [Attachment]
    }

    private var canDeliver: Bool { isOnline && !isPaused }
    private var hasText: Bool { !conversation.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var isTooLong: Bool { (conversation.remainingCharacters ?? 0) < 0 }

    var body: some View {
        VStack(spacing: 8) {
            notice
            if recorder.state == .idle, conversation.mentionQuery != nil { MentionList(conversation: conversation) }
            GlassGroup {
                HStack(alignment: .bottom, spacing: 8) {
                    leadingControl
                    middle
                    trailingControl
                }
            }
        }
        .onChange(of: conversation.draft) { old, _ in conversation.removeBrokenMentions(before: old) }
        .onChange(of: isTooLong) { _, isTooLong in
            guard isTooLong, let remaining = conversation.remainingCharacters else { return }
            AccessibilityNotification.Announcement("\(-remaining) characters over limit").post()
        }
        .sheet(item: $picked) { picked in
            AttachmentPreview(chat: conversation.chat, rules: conversation.rules, isOnline: canDeliver, onSend: { items, caption in
                Task { await conversation.send(items, caption: caption) }
                onSend()
            }, attachments: picked.items)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: recorder.state)
        .onChange(of: scenePhase) { _, phase in if phase == .background { recorder.stop() } }
        .onDisappear {
            if player.currentId == Self.recordingId { player.stop() }
            recorder.discard()
        }
    }

    // MARK: - Above the box

    @ViewBuilder private var notice: some View {
        if let text = limitText {
            noticeText(text, color: isTooLong ? Theme.destructive : Theme.secondary)
        } else if !isOnline {
            noticeText("You're offline. Your draft is saved.", color: Theme.secondary)
        } else if isPaused {
            noticeText("\(hasText ? "Draft saved. " : "")Reconnect \(conversation.chat.network.title) to send.", color: Theme.secondary)
        }
    }

    private var limitText: String? {
        guard let limit = conversation.rules.maxTextLength, let remaining = conversation.remainingCharacters, remaining < 100 else { return nil }
        let count = "\((limit - remaining).formatted()) / \(limit.formatted())"
        guard remaining < 0 else { return count }
        return "\(count) · Remove \(-remaining) character\(remaining == -1 ? "" : "s") to send on \(conversation.chat.network.title)."
    }

    /// On a solid background, because messages scroll underneath.
    private func noticeText(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Theme.conversation, in: .rect(cornerRadius: 14))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - The three controls

    @ViewBuilder private var leadingControl: some View {
        if recorder.state != .idle {
            Button {
                player.stop()
                recorder.discard()
            } label: { Glyph(symbol: "trash") }
                .buttonStyle(.plain)
                .accessibilityLabel("Discard recording")
        } else if !conversation.mode.isEdit {
            AttachmentButton(rules: conversation.rules) { picked = PickedAttachments(items: $0) }
                onError: { conversation.errorMessage = friendlyMessage(for: $0) }
        }
    }

    private var middle: some View {
        VStack(alignment: .leading, spacing: 0) {
            context
            switch recorder.state {
            case .idle:
                TextField("Message", text: $conversation.draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    // Six lines of very large text would leave no room for the conversation.
                    .lineLimit(1...(typeSize.isAccessibilitySize ? 3 : 6))
                    .focused($isWriting)
                    .padding(.vertical, 13)
                    .frame(minHeight: 48)
                    .accessibilityIdentifier("composer")
            case .recording:
                HStack(spacing: 12) {
                    Waveform(values: Array(recorder.levels.suffix(32)), color: Theme.secondary).frame(height: 28)
                    Text(recorder.elapsed.clock).monospacedDigit().foregroundStyle(Theme.destructive)
                }
                .frame(minHeight: 48)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Recording, \(recorder.elapsed.clock)")
            case .review:
                if let url = recorder.previewURL {
                    VoiceBubble(source: .init(id: Self.recordingId, title: "Recording"), duration: recorder.elapsed,
                                waveform: recorder.levels, color: Theme.action, buttonColor: Theme.onAction, waveformWidth: 100) { url }
                        .padding(.vertical, 6)
                        .frame(minHeight: 48)
                }
            }
        }
        .padding(.horizontal, 17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    @ViewBuilder private var trailingControl: some View {
        switch recorder.state {
        case .recording:
            Button(action: recorder.stop) { Glyph(symbol: "stop.fill", color: Theme.destructive) }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop recording")
        case .review:
            Button(action: sendRecording) { Glyph(symbol: "arrow.up", isProminent: true) }
                .buttonStyle(.plain)
                .disabled(!canDeliver || isSendingRecording)
                .accessibilityLabel("Send voice message")
        case .idle:
            if hasText || conversation.mode.isEdit {
                Button {
                    Task {
                        await conversation.send()
                        onSend()
                    }
                } label: {
                    Glyph(symbol: conversation.mode.isEdit ? "checkmark" : "arrow.up", isProminent: true)
                }
                .buttonStyle(.plain)
                .disabled(!conversation.canSend || !canDeliver)
                .accessibilityLabel(conversation.mode.isEdit ? "Save" : "Send")
            } else if conversation.rules.canSend(ChatRules.voice) {
                Button(action: record) { Glyph(symbol: "mic") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Record voice message")
            }
        }
    }

    // MARK: - Reply and edit

    @ViewBuilder private var context: some View {
        switch conversation.mode {
        case .new: EmptyView()
        case .reply where conversation.isReplyTargetDeleted: unavailableReply
        case .reply(let message): excerpt(of: message, title: message.isOwn ? "You" : message.senderName, cancel: "Cancel reply")
        case .edit(let message): excerpt(of: message, title: "Editing message", cancel: "Cancel editing")
        }
    }

    private var unavailableReply: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Message unavailable").font(.subheadline.weight(.semibold))
            Text("Keep your text and remove the reply.").font(.footnote).foregroundStyle(Theme.secondary)
            Button("Remove reply") { conversation.cancelMode() }
                .buttonStyle(.plain)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.action)
                .frame(minHeight: 44)
                .contentShape(.rect)
            Rectangle().fill(Theme.rule).frame(height: 1)
        }
        .padding(.top, 12)
    }

    private func excerpt(of message: Message, title: String, cancel: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                QuoteView(author: title, excerpt: message.plainText, accent: Theme.action, text: Theme.label, lineLimit: 1)
                Spacer(minLength: 0)
                Button { conversation.cancelMode() } label: {
                    Image(systemName: "xmark").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(cancel)
                // The symbol lines up with the text below, and the whole area can be tapped.
                .padding(.trailing, -14)
            }
            .padding(.vertical, 7)
            Rectangle().fill(Theme.rule).frame(height: 1)
        }
    }

    // MARK: - Voice

    private func record() {
        player.stop()
        isWriting = false
        Task {
            do { try await recorder.start(conversation.rules.voiceFormat) } catch { conversation.errorMessage = friendlyMessage(for: error) }
        }
    }

    private func sendRecording() {
        guard !isSendingRecording else { return }
        player.stop()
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
}

/// The people whose name fits what follows an "@".
private struct MentionList: View {
    let conversation: Conversation

    private static let rowHeight: CGFloat = 66
    @ScaledMetric private var scale = 1.0

    var body: some View {
        let matches = conversation.mentionSuggestions
        Group {
            switch conversation.people {
            case .loading:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Finding members…")
                }
                .padding(16)
            case .failed:
                VStack(alignment: .leading, spacing: 6) {
                    Text("Couldn't load members").font(.headline)
                    Text("You can still type a name.").font(.subheadline).foregroundStyle(Theme.secondary)
                    Button("Try again") { Task { await conversation.loadPeople() } }.bold().foregroundStyle(Theme.action)
                }
                .padding(16)
            case .loaded where matches.isEmpty:
                VStack(alignment: .leading, spacing: 4) {
                    Text("No matching members").font(.headline)
                    Text("Keep typing to send plain text.").font(.subheadline).foregroundStyle(Theme.secondary)
                }
                .padding(16)
            case .loaded:
                let height = Self.rowHeight * max(scale, 1)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(matches) { person in
                            row(person, height: height)
                            if person != matches.last { Rectangle().fill(Theme.rule).frame(height: 1) }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: height * CGFloat(min(matches.count, 3)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.conversation)
        .clipShape(.rect(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.rule))
    }

    private func row(_ person: Member, height: CGFloat) -> some View {
        Button { conversation.insertMention(person) } label: {
            HStack(spacing: 12) {
                Avatar(name: person.name, media: person.avatar, tint: conversation.chat.network.color, size: 42)
                VStack(alignment: .leading, spacing: 1) {
                    Text(person.name).font(.headline).foregroundStyle(Theme.label)
                    Text(conversation.chat.name).font(.subheadline).foregroundStyle(Theme.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(height: height)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mention \(person.name)")
        .accessibilityAddTraits(.isButton)
    }
}
