import SwiftUI
import UIKit

struct MessageRow: View {
    let row: ConversationRow
    let conversation: Conversation
    let overlays: ConversationOverlays
    @Environment(\.mediaLoader) private var loader
    @Environment(Transcripts.self) private var transcripts
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpening = false

    /// Each network allows one reaction per person, so picking another replaces it.
    @AppStorage(QuickReactions.key) private var quickReactions = QuickReactions.standard
    @AppStorage(QuickReactions.doubleTapKey) private var reactsToDoubleTap = true

    var body: some View {
        switch row {
        case .day(_, let date):
            Text(date.dayAndTime)
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .accessibilityAddTraits(.isHeader)
        case .unread(_, let count):
            HStack(spacing: 14) {
                line
                Text(count == 1 ? "1 new message" : "\(count) new messages")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.action)
                    .fixedSize()
                line
            }
            .padding(.horizontal, 17)
            .padding(.vertical, 14)
        case .message(let message, let startsRun, let endsRun):
            if case .event(let text) = message.content {
                VStack(spacing: 0) {
                    Text(text)
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 40)
                        .padding(.vertical, 8)
                    readers(message).padding(.trailing, 17)
                }
            } else if case .bridgeNotice(let text) = message.content {
                VStack(spacing: 0) {
                    WarningCard(title: "Message from the \(conversation.chat.network.title) bridge", detail: text)
                    readers(message)
                }
                .padding(.horizontal, 17)
                .padding(.top, 12)
            } else if let selection = conversation.selection {
                selectable(message, isSelected: selection.contains(message.id)) { messageRow(message, startsRun: startsRun, endsRun: endsRun) }
            } else {
                messageRow(message, startsRun: startsRun, endsRun: endsRun)
            }
        }
    }

    /// The message with a circle to tick. Its own buttons and links rest meanwhile.
    private func selectable(_ message: Message, isSelected: Bool, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 0) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? Theme.onAction : Theme.secondary, Theme.action)
                .opacity(message.canBeForwarded ? 1 : 0)
                .padding(.leading, 16)
            content().allowsHitTesting(false)
        }
        .contentShape(.rect)
        .onTapGesture {
            guard message.canBeForwarded else { return }
            if isSelected { conversation.selection?.remove(message.id) } else { conversation.selection?.insert(message.id) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenDescription(message))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var line: some View { Rectangle().fill(Theme.action.opacity(0.3)).frame(height: 1) }

    private var isGroup: Bool { !conversation.chat.isDirect }

    private func messageRow(_ message: Message, startsRun: Bool, endsRun: Bool) -> some View {
        VStack(spacing: 0) {
            bubbleRow(message, startsRun: startsRun, endsRun: endsRun)
            // Under your own messages the photos follow the time.
            if !message.isOwn { readers(message) }
        }
        .padding(.horizontal, 17)
        .padding(.top, startsRun ? 12 : 3)
    }

    private func bubbleRow(_ message: Message, startsRun: Bool, endsRun: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.isOwn {
                Spacer(minLength: 0)
            } else if isGroup {
                Avatar(name: message.senderName, media: message.senderAvatar, tint: conversation.chat.network.color, size: 32)
                    .opacity(endsRun ? 1 : 0)
            }
            VStack(alignment: message.isOwn ? .trailing : .leading, spacing: 4) {
                if isGroup, !message.isOwn, startsRun {
                    Text(message.senderName).font(.footnote.weight(.semibold)).foregroundStyle(Theme.action)
                        .padding(.leading, 14)
                }
                CornerLayout(isMirrored: message.isOwn) {
                    bubble(message)
                    if !message.reactions.isEmpty { reactions(message).transition(landing) }
                }
                .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.4, bounce: 0.35), value: message.reactions)
                status(message)
            }
            .containerRelativeWidth(typeSize.isAccessibilitySize ? 0.95 : 0.8, alignment: message.isOwn ? .trailing : .leading)
            if !message.isOwn { Spacer(minLength: 0) }
        }
    }

    // MARK: - Bubble

    private func bubble(_ message: Message) -> some View {
        bubbleContent(message)
            .overlay {
                if let eventId = message.eventId, eventId == conversation.focusedEventId {
                    RoundedRectangle(cornerRadius: 23).strokeBorder(Theme.action, lineWidth: 2).padding(-2)
                }
            }
            .contentShape(.contextMenuPreview, .rect(cornerRadius: 21))
            .contextMenu { actions(message) }
            // Simultaneous, so that links in the text open without waiting for a second tap.
            .simultaneousGesture(TapGesture(count: 2).onEnded { react(to: message) }, including: canDoubleTap(message) ? .all : .subviews)
            .modifier(Spoken(description: spokenDescription(message), hasControls: message.content.hasControls || message.post != nil || message.previewedLink != nil))
            .accessibilityActions {
                if conversation.canReply(to: message) {
                    Button("Reply to \(message.isOwn ? "yourself" : message.senderName.firstWord)") { overlays.reply(to: message) }
                }
            }
    }

    private func canDoubleTap(_ message: Message) -> Bool {
        guard reactsToDoubleTap, message.post == nil, case .text = message.content else { return false }
        return conversation.canReact(to: message)
    }

    private func react(to message: Message) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task { await conversation.toggleReaction(quickReactions.doubleTap, on: message) }
    }

    /// A reaction picked in the menu. It lands once the menu is out of the way.
    private func react(_ emoji: String, to message: Message) {
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            await conversation.toggleReaction(emoji, on: message)
        }
    }

    /// A new reaction comes down onto the bubble.
    private var landing: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(insertion: .modifier(active: Landing(progress: 0), identity: Landing(progress: 1)),
                           removal: .scale(scale: 0.5).combined(with: .opacity))
    }

    @ViewBuilder private func bubbleContent(_ message: Message) -> some View {
        switch message.content {
        case .text where message.post != nil:
            if let post = message.post { SharedPostCard(post: post) }
        case .text(let text):
            if let link = message.previewedLink, !conversation.isRequest {
                WithLinkPreview(link: link, attached: message.attachedPreview, alignment: message.isOwn ? .trailing : .leading,
                                mayLoad: conversation.mayLoadLinkPreviews) { textBubble(text, of: message) }
            } else {
                textBubble(text, of: message)
            }
        case .image(let media, let aspectRatio, _) where message.post != nil:
            if let post = message.post {
                SharedPostCard(post: post, picture: automatic(media), aspectRatio: aspectRatio,
                               onPicture: post.kind == .post ? { showPhoto(message) } : nil)
            }
        case .image(let media, let aspectRatio, let caption):
            VStack(alignment: .leading, spacing: 5) {
                Button { showPhoto(message) } label: {
                    Theme.incoming
                        .aspectRatio(min(max(aspectRatio, 0.6), 1.8), contentMode: .fit)
                        .overlay { RemoteImage(media: automatic(media), size: 900) { Image(systemName: "photo").foregroundStyle(Theme.secondary) } }
                        .frame(maxWidth: 280)
                        .clipShape(.rect(cornerRadius: 21))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Photo")
                if let caption { filled(message) { Text(caption) } }
            }
        case .video(let file, let thumbnail, let aspectRatio, _, let caption) where message.post != nil:
            VStack(alignment: .leading, spacing: 5) {
                if let post = message.post {
                    ReelBubble(id: message.id, post: post, file: file, thumbnail: automatic(thumbnail), aspectRatio: aspectRatio,
                               player: overlays.reels) {
                        open(file)
                    } load: {
                        guard let loader else { throw ActionError("This video can't be loaded.") }
                        return try await loader.download(file)
                    }
                }
                if let caption { filled(message) { Text(caption) } }
            }
        case .video(let file, let thumbnail, let aspectRatio, let duration, let caption):
            VStack(alignment: .leading, spacing: 5) {
                Button { open(file) } label: {
                    Theme.incoming
                        .aspectRatio(min(max(aspectRatio, 0.6), 1.8), contentMode: .fit)
                        .overlay { RemoteImage(media: automatic(thumbnail), size: 900) { Color.clear } }
                        .overlay { if isOpening { ProgressView() } else { PlaySymbol() } }
                        .overlay(alignment: .bottomTrailing) {
                            if let duration, duration > 0 {
                                Text(duration.clock).font(.caption.monospacedDigit()).foregroundStyle(.white)
                                    .padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(.black.opacity(0.55), in: .capsule).padding(10)
                            }
                        }
                        .frame(maxWidth: 280)
                        .clipShape(.rect(cornerRadius: 21))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play video")
                if let caption { filled(message) { Text(caption) } }
            }
        case .voice(let file, let duration, let waveform):
            filled(message) {
                VoiceBubble(source: playerSource(message), duration: duration, waveform: waveform,
                            color: message.isOwn ? Theme.onAction : Theme.action,
                            buttonColor: message.isOwn ? Theme.action : Theme.onAction,
                            onChangeLanguage: { overlays.showsLanguages = true }) { try await playable(file) }
            }
        case .file(let file, let size, let caption):
            filled(message) {
                Button { open(file) } label: {
                    HStack(spacing: 10) {
                        if isOpening { ProgressView().tint(message.isOwn ? Theme.onAction : Theme.action) } else { Image(systemName: "doc").font(.title2) }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(file.name).lineLimit(2)
                            if let size { Text(size.formatted(.byteCount(style: .file))).font(.footnote) }
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if let caption { Text(caption) }
            }
        case .attachment(let symbol, let title):
            filled(message) { Label(title, systemImage: symbol) }
        case .deleted:
            filled(message, isMuted: true) { Text("Message deleted").italic() }
        case .unsupported(let text):
            fallbackCard(Message.unsupportedTitle(text))
        case .event(let text), .bridgeNotice(let text):
            Text(text)
        }
    }

    private func textBubble(_ text: AttributedString, of message: Message) -> some View {
        filled(message) {
            Text(text).tint(message.isOwn ? Theme.onAction : Theme.action)
        }
    }

    private func playerSource(_ message: Message) -> VoicePlayer.Source {
        let chat = conversation.chat
        let sender = message.isOwn ? "You" : message.senderName.firstWord
        return VoicePlayer.Source(id: message.voiceId, title: chat.isDirect ? chat.name : "\(sender) · \(chat.name)",
                                  route: message.eventId.map { .message(chatId: chat.id, eventId: $0) } ?? .chat(chat.id))
    }

    private func fallbackCard(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).foregroundStyle(Theme.label)
            Text("Pip can't show this message.").font(.subheadline).foregroundStyle(Theme.secondary)
            if conversation.chat.network != .matrix {
                Button("Open in \(conversation.chat.network.title)", action: overlays.openNetworkApp)
                    .buttonStyle(.plain)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.action)
                    .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 15)
        .padding(.top, 12)
        .padding(.bottom, conversation.chat.network == .matrix ? 12 : 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.incoming, in: .rect(cornerRadius: 20))
    }

    /// Pictures from someone you haven't accepted load only when you tap them.
    private func automatic(_ media: Media?) -> Media? { conversation.isRequest ? nil : media }

    private func playable(_ file: RemoteFile) async throws -> URL {
        guard let loader else { throw ActionError("This voice message can't be loaded.") }
        return try await loader.playable(file)
    }

    private func showPhoto(_ message: Message) {
        overlays.reels.pause()
        overlays.photo = OpenedPhoto(message)
    }

    private func open(_ file: RemoteFile) {
        guard !isOpening, let loader else { return }
        overlays.reels.pause()
        isOpening = true
        Task {
            do { overlays.file = try await loader.download(file) } catch { conversation.errorMessage = friendlyMessage(for: error) }
            isOpening = false
        }
    }

    private func filled(_ message: Message, isMuted: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        let isBlue = message.isOwn && !isMuted
        let text = VStack(alignment: .leading, spacing: 7, content: content)
        return Group {
            if let quote = message.quote {
                // The quote's box comes closer to the edges than text does, so that their corners run parallel.
                QuotedLayout {
                    QuoteBox(author: quote.author ?? "Reply", excerpt: quote.excerpt ?? "Loading message…", isBlue: isBlue)
                    text.padding(.horizontal, 9)
                }
                .padding(.horizontal, 6)
                .padding(.top, 6)
            } else {
                text.padding(.horizontal, 15).padding(.top, 10)
            }
        }
        .font(.body)
        .foregroundStyle(isBlue ? Theme.onAction : isMuted ? Theme.secondary : Theme.label)
        .padding(.bottom, 10)
        .background(isBlue ? Theme.action : Theme.incoming, in: .rect(cornerRadius: 21))
    }

    // MARK: - Below the bubble

    private func reactions(_ message: Message) -> some View {
        HStack(spacing: 5) {
            ForEach(message.reactions) { reaction in
                Button {
                    overlays.reactions = .people(message)
                } label: {
                    Text(reaction.count > 1 ? "\(reaction.key) \(reaction.count)" : reaction.key)
                        .font(.footnote)
                        .padding(.horizontal, 9)
                        .frame(minHeight: 28)
                        .background(reaction.isMine ? Theme.action.opacity(0.18) : .clear, in: .capsule)
                        .background(Theme.conversation, in: .capsule)
                        .overlay(Capsule().strokeBorder(reaction.isMine ? Theme.action : Theme.rule))
                        .contentShape(.rect.inset(by: -8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(reaction.key), \(reaction.count)")
                .accessibilityHint("Shows who reacted")
                .accessibilityAddTraits(reaction.isMine ? .isSelected : [])
                .transition(landing)
            }
        }
    }

    @ViewBuilder private func status(_ message: Message) -> some View {
        if message.sendState == .failed {
            VStack(alignment: .trailing, spacing: 0) {
                Text("Failed to send").font(.caption).foregroundStyle(Theme.destructive)
                HStack(spacing: 18) {
                    Button("Retry") { Task { await conversation.retry(message) } }.foregroundStyle(Theme.action)
                    Button("Delete") { Task { await conversation.discard(message) } }.foregroundStyle(Theme.destructive)
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
            }
        } else {
            let text = statusText(message)
            let showsReaders = message.isOwn && !message.readers.isEmpty
            if text != nil || showsReaders {
                HStack(spacing: 6) {
                    if let text { Text(text).font(.caption).foregroundStyle(Theme.secondary) }
                    if showsReaders { ReaderPhotos(message: message, conversation: conversation) { overlays.readers = message } }
                }
                .padding(.leading, 6)
                .padding(.trailing, showsReaders ? 0 : 6)
            }
        }
    }

    /// Who has read up to this message, at the edge of the screen.
    @ViewBuilder private func readers(_ message: Message) -> some View {
        if !message.readers.isEmpty {
            ReaderPhotos(message: message, conversation: conversation) { overlays.readers = message }
                .padding(.top, 4)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func statusText(_ message: Message) -> String? {
        let edited = message.isEdited ? "Edited" : nil
        var state: String?
        if message.sendState == .sending {
            state = "Sending…"
        } else if let readAt = message.readAt, !isGroup {
            state = "Read \(readAt.formatted(date: .omitted, time: .shortened))"
        } else if message.isOwn, message.readers.isEmpty, message.id == conversation.latestRowId, message.content != .deleted {
            // The server accepted it. Bridges don't tell us when the other network delivers it.
            state = "Sent to server \(message.date.formatted(date: .omitted, time: .shortened))"
        }
        let parts = [edited, state].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: - Actions

    @ViewBuilder private func actions(_ message: Message) -> some View {
        Group {
            if conversation.canReact(to: message) {
                ControlGroup {
                    ForEach(quickReactions.favourites, id: \.self) { emoji in
                        Button { react(emoji, to: message) } label: {
                            Label { Text(emoji) } icon: { Image(uiImage: Self.image(of: emoji)) }
                        }
                    }
                    Button("More reactions", systemImage: "plus") { overlays.reactions = .pick(message) }
                }
                .controlGroupStyle(.palette)
                // Otherwise the menu stays open, over the reaction.
                .menuActionDismissBehavior(.enabled)
            }
            if conversation.canReply(to: message) {
                Button("Reply", systemImage: "arrowshape.turn.up.left") { overlays.reply(to: message) }
            }
            if case .text = message.content {
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.plainText }
            }
            if case .voice(let file, _, _) = message.content {
                let id = message.voiceId
                if transcripts.states[id] == nil {
                    Button("Transcribe", systemImage: "text.quote") { transcripts.show(id) { try await playable(file) } }
                } else {
                    if case .text(let text) = transcripts.states[id] {
                        Button("Copy transcript", systemImage: "doc.on.doc") { UIPasteboard.general.string = text }
                    }
                    Button("Hide transcript", systemImage: "text.quote") { transcripts.hide(id) }
                }
            }
            if let post = message.post {
                Button("Open in \(post.appName)", systemImage: "arrow.up.forward.app") { overlays.open(post) }
            }
            if message.canBeForwarded, !conversation.isRequest {
                Button("Forward", systemImage: "arrowshape.turn.up.right") { overlays.forward([message]) }
                Button("Select messages", systemImage: "checkmark.circle") { conversation.selection = [message.id] }
            }
            if conversation.canEdit(message) {
                Button("Edit", systemImage: "pencil") { conversation.draft.edit(message) }
            }
        }
        .tint(Theme.label)
        if conversation.canDelete(message) {
            Button("Delete", systemImage: "trash", role: .destructive) { overlays.messageToDelete = message }
        }
    }

    /// Menus draw symbols in one colour. A picture of the emoji keeps its own.
    private static func image(of emoji: String) -> UIImage {
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 24)]
        let size = (emoji as NSString).size(withAttributes: attributes)
        return UIGraphicsImageRenderer(size: size)
            .image { _ in (emoji as NSString).draw(at: .zero, withAttributes: attributes) }
            .withRenderingMode(.alwaysOriginal)
    }

    // MARK: - Text

    private func spokenDescription(_ message: Message) -> String {
        var parts = [message.isOwn ? "You" : message.senderName]
        if let quote = message.quote?.author { parts.append("replying to \(quote)") }
        parts.append(message.content == .deleted ? "Message deleted" : message.plainText)
        parts.append(message.date.formatted(date: .omitted, time: .shortened))
        return parts.joined(separator: ", ")
    }
}

private struct Landing: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content.scaleEffect(2.4 - 1.4 * progress).offset(y: (progress - 1) * 18).opacity(progress)
    }
}

/// A bubble with its reactions on the lower corner, towards the middle of the screen. Reactions wider than the bubble
/// start at its edge, so that the bubble never moves.
private struct CornerLayout: Layout {
    let isMirrored: Bool
    private static let overlap: CGFloat = 10
    private static let overhang: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let bubble = subviews.first?.sizeThatFits(proposal) else { return .zero }
        guard subviews.count > 1 else { return bubble }
        let reactions = subviews[1].sizeThatFits(proposal)
        return CGSize(width: max(bubble.width, reactions.width), height: bubble.height + reactions.height - Self.overlap)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let bubble = subviews.first else { return }
        let size = bubble.sizeThatFits(proposal)
        bubble.place(at: CGPoint(x: isMirrored ? bounds.maxX - size.width : bounds.minX, y: bounds.minY), proposal: ProposedViewSize(size))
        guard subviews.count > 1 else { return }
        let reactions = subviews[1].sizeThatFits(proposal)
        let indent = max(0, size.width + Self.overhang - reactions.width)
        subviews[1].place(at: CGPoint(x: isMirrored ? bounds.maxX - indent - reactions.width : bounds.minX + indent,
                                      y: bounds.minY + size.height - Self.overlap), proposal: ProposedViewSize(reactions))
    }
}

private extension View {
    /// Caps the width at a share of the screen, hugging the content when it is narrower.
    func containerRelativeWidth(_ share: CGFloat, alignment: Alignment) -> some View {
        frame(maxWidth: UIScreen.main.bounds.width * share, alignment: alignment)
    }
}

/// Text is read as one sentence. Media keeps its buttons reachable.
private struct Spoken: ViewModifier {
    let description: String
    let hasControls: Bool

    func body(content: Content) -> some View {
        if hasControls {
            content.accessibilityElement(children: .contain).accessibilityLabel(description)
        } else {
            content.accessibilityElement(children: .combine).accessibilityLabel(description)
        }
    }
}

private extension Message.Content {
    var hasControls: Bool {
        switch self {
        case .image, .video, .voice, .file, .unsupported: true
        case .text, .attachment, .event, .bridgeNotice, .deleted: false
        }
    }
}
