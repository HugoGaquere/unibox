import Foundation
import MatrixRustSDK
import Observation

/// An open chat: its messages, live, and everything you can do in it.
@MainActor
@Observable
final class Conversation {
    enum ComposerMode: Equatable {
        case new
        case reply(Message)
        case edit(Message)
    }

    let chat: Chat
    private(set) var rows: [ConversationRow] = []
    private(set) var hasLoaded = false
    private(set) var rules: ChatRules
    var draft = ""
    private(set) var mode: ComposerMode = .new
    /// Set when an action failed, for an alert.
    var errorMessage: String?

    @ObservationIgnored private let room: Room
    @ObservationIgnored private let account: MatrixAccount
    @ObservationIgnored private let timeline: Timeline
    @ObservationIgnored private var items: [ConversationRow.Item] = []
    @ObservationIgnored private var handle: TaskHandle?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var isLoadingHistory = false
    @ObservationIgnored private var hasAllHistory = false
    @ObservationIgnored private var isLoadingNewer = false
    @ObservationIgnored private var hasReachedLatest = false
    @ObservationIgnored private var requestedQuotes: Set<String> = []
    /// What the message box held before an edit started.
    @ObservationIgnored private var draftBeforeEdit = ""

    /// Set when the chat was opened around an older message, for example from search.
    let focusedEventId: String?

    var messages: [Message] { rows.compactMap(\.message) }

    init(chat: Chat, room: Room, account: MatrixAccount, focusedEventId: String? = nil) async throws {
        self.focusedEventId = focusedEventId
        self.chat = chat
        self.room = room
        self.account = account
        rules = ChatRules(isBridged: chat.network != .matrix && !chat.isBridgeChat, features: nil)
        timeline = try await room.timelineWithConfiguration(configuration: TimelineConfiguration(
            focus: focusedEventId.map {
                .event(eventId: $0, numContextEvents: 40, threadMode: .automatic(hideThreadedEvents: false))
            } ?? .live(hideThreadedEvents: false),
            filter: .all, internalIdPrefix: nil,
            dateDividerMode: .daily, trackReadReceipts: .messageLikeEvents, reportUtds: false))
        await observe()
        await restoreDraft()
    }

    /// Loads what can wait until the chat is on screen.
    func start() async {
        if rules.isBridged {
            rules.features = await RoomFeatures.load(homeserver: account.stored.homeserverUrl,
                                                     accessToken: account.stored.accessToken, roomId: chat.id)
        }
        // The first page may contain few visible messages, so fill the screen.
        var attempts = 0
        while rows.count < 25, !hasAllHistory, attempts < 4 {
            await loadHistory()
            attempts += 1
        }
        hasLoaded = true
    }

    func close() async {
        await saveDraft()
        if focusedEventId == nil { try? await timeline.markAsRead(receiptType: .fullyRead) }
        stop()
    }

    /// Ends the live updates and nothing else.
    func stop() {
        handle?.cancel()
        updatesTask?.cancel()
    }

    func loadHistory() async {
        guard !isLoadingHistory, !hasAllHistory else { return }
        isLoadingHistory = true
        hasAllHistory = (try? await timeline.paginateBackwards(numEvents: 40)) ?? false
        isLoadingHistory = false
    }

    /// Loads messages after the ones shown, when the chat was opened around an older one.
    func loadNewer() async {
        guard focusedEventId != nil, !isLoadingNewer, !hasReachedLatest else { return }
        isLoadingNewer = true
        hasReachedLatest = (try? await timeline.paginateForwards(numEvents: 40)) ?? false
        isLoadingNewer = false
    }

    /// Call when the latest message is on screen. The other person may see that you read it.
    func markRead() async {
        guard focusedEventId == nil else { return }
        try? await timeline.markAsRead(receiptType: .read)
        if chat.isMarkedUnread { try? await room.setUnreadFlag(newValue: false) }
    }

    // MARK: - Writing

    /// Characters left, or nil when the network announces no limit.
    var remainingCharacters: Int? { rules.maxTextLength.map { $0 - draft.count } }

    var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (remainingCharacters ?? 0) >= 0
    }

    func send() async {
        guard canSend else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let mode = mode
        draft = mode.isEdit ? draftBeforeEdit : ""
        self.mode = .new
        do {
            let content = try messageEventContentNew(msgtype: .text(content: TextMessageContent(body: text, formatted: nil)))
            switch mode {
            case .new:
                _ = try await timeline.send(msg: content)
            case .reply(let message):
                guard let eventId = message.eventId else { return }
                _ = try await timeline.sendReply(msg: content, eventId: eventId)
            case .edit(let message):
                guard rules.canEdit(sentAt: message.date) else {
                    throw ActionError("\(chat.network.title) no longer allows editing this message.")
                }
                try await timeline.edit(eventOrTransactionId: message.reference, newContent: .roomMessage(content: content))
            }
            await saveDraft()
        } catch {
            // Never lose what was typed.
            draft = text
            self.mode = mode
            errorMessage = friendlyMessage(for: error)
        }
    }

    /// Sends files in order. The caption goes with the first one.
    func send(_ attachments: [Attachment], caption: String) async {
        let caption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        await attempt {
            for (index, attachment) in attachments.enumerated() {
                if let problem = self.rules.problem(messageType: attachment.messageType, mimeType: attachment.mimeType,
                                                    size: attachment.size, network: self.chat.network) {
                    throw ActionError(problem)
                }
                let parameters = self.upload(attachment.url, caption: index == 0 && !caption.isEmpty ? caption : nil)
                let (width, height) = (UInt64(attachment.pixelSize.width), UInt64(attachment.pixelSize.height))
                let handle: SendAttachmentJoinHandle
                switch attachment.kind {
                case .image:
                    handle = try self.timeline.sendImage(params: parameters, thumbnailSource: nil, imageInfo: ImageInfo(
                        height: height, width: width, mimetype: attachment.mimeType, size: UInt64(attachment.size),
                        thumbnailInfo: nil, thumbnailSource: nil, blurhash: nil, isAnimated: attachment.mimeType == "image/gif"))
                case .video:
                    let thumbnail = attachment.preview?.jpegData(compressionQuality: 0.7)
                    let size = attachment.preview?.size ?? .zero
                    handle = try self.timeline.sendVideo(
                        params: parameters, thumbnailSource: thumbnail.map { .data(bytes: $0, filename: "thumbnail.jpg") },
                        videoInfo: VideoInfo(
                            duration: attachment.duration, height: height, width: width, mimetype: attachment.mimeType,
                            size: UInt64(attachment.size),
                            thumbnailInfo: thumbnail.map { ThumbnailInfo(height: UInt64(size.height), width: UInt64(size.width),
                                                                         mimetype: "image/jpeg", size: UInt64($0.count)) },
                            thumbnailSource: nil, blurhash: nil))
                case .file:
                    handle = try self.timeline.sendFile(params: parameters, fileInfo: FileInfo(
                        mimetype: attachment.mimeType, size: UInt64(attachment.size), thumbnailInfo: nil, thumbnailSource: nil))
                }
                self.mode = .new
                try await handle.join()
                // The SDK keeps its own copy until the upload succeeds.
                try? FileManager.default.removeItem(at: attachment.url)
            }
        }
    }

    /// Returns false when the recording wasn't accepted, so that it isn't thrown away.
    func send(_ recording: VoiceRecorder.Recording) async -> Bool {
        await attempt {
            let size = (try? recording.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if let problem = self.rules.problem(messageType: ChatRules.voice, mimeType: recording.mimeType, size: size,
                                                network: self.chat.network) { throw ActionError(problem) }
            let handle = try self.timeline.sendVoiceMessage(
                params: self.upload(recording.url, caption: nil),
                audioInfo: AudioInfo(duration: recording.duration, size: UInt64(size), mimetype: recording.mimeType),
                waveform: recording.waveform)
            self.mode = .new
            try await handle.join()
        }
    }

    private func upload(_ url: URL, caption: String?) -> UploadParameters {
        var replyTo: String?
        if case .reply(let message) = mode { replyTo = message.eventId }
        return UploadParameters(source: .file(filename: url.path), caption: caption, formattedCaption: nil, mentions: nil,
                                inReplyTo: replyTo)
    }

    func reply(to message: Message) {
        cancelEdit()
        mode = .reply(message)
    }

    func edit(_ message: Message) {
        if !mode.isEdit { draftBeforeEdit = draft }
        mode = .edit(message)
        draft = message.plainText
    }

    func cancelMode() {
        cancelEdit()
        mode = .new
    }

    private func cancelEdit() {
        if mode.isEdit { draft = draftBeforeEdit }
    }

    // MARK: - Message actions

    func canReply(to message: Message) -> Bool { rules.canReply && message.canBeRepliedTo && message.eventId != nil }
    func canReact(to message: Message) -> Bool { rules.canReact && message.eventId != nil && message.content != .deleted }
    func canDelete(_ message: Message) -> Bool {
        message.isOwn && message.eventId != nil && message.content != .deleted && rules.canDelete(sentAt: message.date)
    }
    func canEdit(_ message: Message) -> Bool {
        guard case .text = message.content else { return false }
        return message.isOwn && message.isEditable && message.eventId != nil && rules.canEdit(sentAt: message.date)
    }

    func toggleReaction(_ key: String, on message: Message) async {
        await attempt { _ = try await self.timeline.toggleReaction(itemId: message.reference, key: key) }
    }

    func delete(_ message: Message) async {
        await attempt { try await self.timeline.redactEvent(eventOrTransactionId: message.reference, reason: nil) }
    }

    func retry(_ message: Message) async {
        await attempt { _ = try await self.timeline.retrySend(itemId: message.reference, target: .event) }
    }

    func discard(_ message: Message) async {
        await attempt { _ = try await self.timeline.abortSend(itemId: message.reference, target: .event) }
    }

    @discardableResult
    private func attempt(_ action: () async throws -> Void) async -> Bool {
        do {
            try await action()
            return true
        } catch {
            errorMessage = friendlyMessage(for: error)
            return false
        }
    }

    // MARK: - Drafts

    private func restoreDraft() async {
        if let saved = try? await room.loadComposerDraft(threadRoot: nil) { draft = saved.plainText }
    }

    func saveDraft() async {
        let text = mode.isEdit ? draftBeforeEdit : draft
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try? await room.clearComposerDraft(threadRoot: nil)
        } else {
            let saved = ComposerDraft(plainText: text, htmlText: nil, draftType: .newMessage, attachments: [])
            try? await room.saveComposerDraft(draft: saved, threadRoot: nil)
        }
    }

    // MARK: - Live updates

    private func observe() async {
        let (updates, continuation) = AsyncStream.makeStream(of: [TimelineDiff].self)
        handle = await timeline.addListener(listener: DiffListener(continuation))
        let ownUserId = room.ownUserId()
        updatesTask = Task { [weak self] in
            for await batch in updates {
                guard let self else { return }
                for diff in batch { self.items.apply(ListChange(diff, ownUserId: ownUserId)) }
                self.rows = ConversationRow.rows(from: self.items)
                self.loadMissingQuotes()
            }
        }
    }

    /// Replies can quote a message that isn't loaded. Ask for each one once.
    private func loadMissingQuotes() {
        for case .message(let message) in items {
            guard let quote = message.quote, quote.excerpt == nil, let eventId = message.eventId,
                  requestedQuotes.insert(eventId).inserted else { continue }
            Task { try? await timeline.fetchDetailsForEvent(eventId: eventId) }
        }
    }
}

struct ActionError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

extension Conversation.ComposerMode {
    var isEdit: Bool { if case .edit = self { true } else { false } }
}

private extension ListChange where Element == ConversationRow.Item {
    init(_ diff: TimelineDiff, ownUserId: String) {
        func item(_ value: TimelineItem) -> ConversationRow.Item {
            let id = value.uniqueId().id
            if let event = value.asEvent() {
                return Message(event, id: id, ownUserId: ownUserId).map { .message($0) } ?? .hidden
            }
            switch value.asVirtual() {
            case .dateDivider(let timestamp): return .day(id: id, date: Date(matrixTimestamp: timestamp))
            case .readMarker: return .unread(id: id)
            case .timelineStart, .none: return .hidden
            }
        }
        switch diff {
        case .append(let values): self = .append(values.map(item))
        case .clear: self = .clear
        case .pushFront(let value): self = .pushFront(item(value))
        case .pushBack(let value): self = .pushBack(item(value))
        case .popFront: self = .popFront
        case .popBack: self = .popBack
        case .insert(let index, let value): self = .insert(Int(index), item(value))
        case .set(let index, let value): self = .set(Int(index), item(value))
        case .remove(let index): self = .remove(Int(index))
        case .truncate(let length): self = .truncate(Int(length))
        case .reset(let values): self = .reset(values.map(item))
        }
    }
}

private final class DiffListener: TimelineListener {
    private let continuation: AsyncStream<[TimelineDiff]>.Continuation
    init(_ continuation: AsyncStream<[TimelineDiff]>.Continuation) { self.continuation = continuation }
    func onUpdate(diff: [TimelineDiff]) { continuation.yield(diff) }
}
