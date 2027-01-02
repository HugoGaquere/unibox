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

    enum People: Equatable { case loading, failed, loaded([Member]) }
    enum Acceptance { case pending, inProgress, failed }

    let chat: Chat
    private(set) var rows: [ConversationRow] = []
    private(set) var hasLoaded = false
    var rules: ChatRules { bridges.rules(for: chat) }
    /// The messages picked to forward, or nil when none are being picked.
    var selection: Set<String>?
    var draft = ""
    /// People named in the draft.
    private(set) var mentions: [Mention] = []
    private(set) var people = People.loading
    private(set) var mode: ComposerMode = .new
    private(set) var acceptance = Acceptance.pending
    /// Set when an action failed, for an alert.
    var errorMessage: String?
    /// Set when the user turned off the camera or the microphone for Pip.
    var missingAccess: AccessError?
    /// Set when an edit was refused because the network's time limit has passed.
    var isEditTooLate = false

    @ObservationIgnored private let room: Room
    @ObservationIgnored private let bridges: BridgeInfo
    @ObservationIgnored private let timeline: Timeline
    @ObservationIgnored private var items: [ConversationRow.Item] = []
    @ObservationIgnored private var handle: TaskHandle?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var isLoadingHistory = false
    private(set) var hasAllHistory = false
    @ObservationIgnored private var isLoadingNewer = false
    @ObservationIgnored private var hasReachedLatest = false
    /// True once the messages known on this iPhone are in `rows`.
    @ObservationIgnored private var hasReceivedRows = false
    @ObservationIgnored private var requestedQuotes: Set<String> = []
    /// What the message box held before an edit started.
    @ObservationIgnored private var draftBeforeEdit = ""

    /// Set when the chat was opened around an older message, for example from search.
    let focusedEventId: String?

    var messages: [Message] { rows.compactMap(\.message) }

    init(chat: Chat, room: Room, bridges: BridgeInfo, focusedEventId: String? = nil,
         filter: TimelineFilter = .all) async throws {
        self.focusedEventId = focusedEventId
        self.chat = chat
        self.room = room
        self.bridges = bridges
        timeline = try await room.timelineWithConfiguration(configuration: TimelineConfiguration(
            focus: focusedEventId.map {
                .event(eventId: $0, numContextEvents: 40, threadMode: .automatic(hideThreadedEvents: false))
            } ?? .live(hideThreadedEvents: false),
            filter: filter, internalIdPrefix: nil,
            dateDividerMode: .daily, trackReadReceipts: .messageLikeEvents, reportUtds: false))
        await observe()
        await restoreDraft()
    }

    /// Loads what can wait until the chat is on screen.
    func start() async {
        if rules.isBridged, rules.features == nil { Task { await bridges.update() } }
        if !chat.isDirect { Task { await loadPeople() } }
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
        if focusedEventId == nil, !isRequest { try? await timeline.markAsRead(receiptType: .fullyRead) }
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
        // Someone who isn't a contact yet shouldn't learn that you looked.
        guard focusedEventId == nil, !isRequest else { return }
        try? await timeline.markAsRead(receiptType: .read)
        if chat.isMarkedUnread { try? await room.setUnreadFlag(newValue: false) }
    }

    func show(_ error: Error) {
        if let error = error as? AccessError { missingAccess = error } else { errorMessage = friendlyMessage(for: error) }
    }

    // MARK: - Writing

    /// Characters left, or nil when the network announces no limit.
    var remainingCharacters: Int? { rules.maxTextLength.map { $0 - draft.count } }

    var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (remainingCharacters ?? 0) >= 0 && !isReplyTargetDeleted
    }

    func send() async {
        guard canSend else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let mode = mode
        let mentions = mentions
        draft = mode.isEdit ? draftBeforeEdit : ""
        self.mentions = []
        self.mode = .new
        do {
            let content = try Self.content(text, mentions: mentions)
            switch mode {
            case .new:
                _ = try await timeline.send(msg: content)
            case .reply(let message):
                guard let eventId = message.eventId else { return }
                _ = try await timeline.sendReply(msg: content, eventId: eventId)
            case .edit(let message):
                guard rules.canEdit(sentAt: message.date) else {
                    draft = text
                    self.mentions = mentions
                    self.mode = mode
                    isEditTooLate = true
                    return
                }
                try await timeline.edit(eventOrTransactionId: message.reference, newContent: .roomMessage(content: content))
            }
            await saveDraft()
            if isRequest { Task { await waitForAcceptance() } }
        } catch {
            // Never lose what was typed.
            draft = text
            self.mentions = mentions
            self.mode = mode
            errorMessage = friendlyMessage(for: error)
        }
    }

    private static func content(_ text: String, mentions: [Mention]) throws -> RoomMessageEventContentWithoutRelation {
        let used = Mention.ranges(of: mentions, in: text).map(\.mention)
        guard !used.isEmpty else {
            return try messageEventContentNew(msgtype: .text(content: TextMessageContent(body: text, formatted: nil)))
        }
        return messageEventContentFromHtml(body: text, htmlBody: Mention.html(text, mentions: used))
            .withMentions(mentions: Mentions(userIds: Array(Set(used.map(\.userId))), room: false))
    }

    /// Sends a command to a bridge's bot, in its own chat, and waits for the answer. Nil when there was none.
    func ask(_ command: String, seconds: Double = 20) async throws -> BotReply? {
        let known = Set(messages.compactMap(\.eventId))
        _ = try await timeline.send(msg: Self.content(command, mentions: []))
        let deadline = Date.now.addingTimeInterval(seconds)
        while Date.now < deadline {
            try await Task.sleep(for: .milliseconds(150))
            for message in messages where Network.isBridgeBot(message.senderId) {
                guard let eventId = message.eventId, !known.contains(eventId),
                      let reply = BotReply(text: message.plainText, html: message.html) else { continue }
                return reply
            }
        }
        return nil
    }

    // MARK: - Mentions

    func loadPeople() async {
        people = .loading
        do { people = .loaded(try await room.people()) } catch { people = .failed }
    }

    /// What follows an "@" at the end of the draft, in a group. Nil when no name is being typed.
    var mentionQuery: String? {
        guard !chat.isDirect, let match = draft.firstMatch(of: #/(?:^|\s)@([^\s@]*)$/#) else { return nil }
        return String(match.1)
    }

    /// The people whose name fits what follows the "@".
    var mentionSuggestions: [Member] {
        guard let query = mentionQuery, case .loaded(let people) = people else { return [] }
        return people.filter { person in
            !person.isMe && (query.isEmpty || person.name.split(separator: " ").contains {
                $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil
            })
        }
    }

    func insertMention(_ person: Member) {
        guard let query = mentionQuery else { return }
        let mention = Mention(userId: person.id, name: person.name)
        draft.removeLast(query.count + 1)
        draft += mention.token + " "
        if !mentions.contains(mention) { mentions.append(mention) }
    }

    /// Call after each change of the draft. Deleting the last letter of a name deletes the whole name.
    func removeBrokenMentions(before old: String) {
        guard !mentions.isEmpty else { return }
        let kept = Mention.ranges(of: mentions, in: draft).map(\.mention)
        for mention in mentions where !kept.contains(mention) {
            mentions.removeAll { $0 == mention }
            if old.count == draft.count + 1, let range = Mention.ranges(of: [mention], in: old).last?.range {
                let shortened = old.replacingCharacters(in: range, with: mention.token.dropLast())
                if shortened == draft { draft = old.replacingCharacters(in: range, with: "") }
            }
        }
    }

    // MARK: - Message requests

    /// Someone you aren't connected with wrote first, and waits for you to accept.
    var isRequest: Bool { bridges.requests.contains(chat.id) }

    enum RequestAnswer { case button, reply, nativeAppOnly }

    var requestAnswer: RequestAnswer {
        let ways = rules.features?.messageRequest
        if (ways?.acceptWithButton ?? 0) > 0 { return .button }
        return (ways?.acceptWithMessage ?? 0) > 1 ? .reply : .nativeAppOnly
    }

    func acceptRequest() async {
        guard acceptance != .inProgress else { return }
        acceptance = .inProgress
        do {
            _ = try await room.sendRaw(eventType: "com.beeper.accept_message_request", content: "{}")
            await waitForAcceptance()
            if !isRequest, chat.isArchived { try? await room.setIsLowPriority(isLowPriority: false, tagOrder: nil) }
        } catch {}
        acceptance = isRequest ? .failed : .pending
    }

    /// The bridge confirms by no longer announcing the chat as a request.
    private func waitForAcceptance() async {
        for _ in 0..<20 where isRequest {
            await bridges.update()
            if isRequest { try? await Task.sleep(for: .seconds(1)) }
        }
    }

    // MARK: - Attachments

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
        mentions = message.mentions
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

    func canReply(to message: Message) -> Bool {
        (!isRequest || requestAnswer == .reply) && rules.canReply && message.canBeRepliedTo && message.eventId != nil
    }
    func canReact(to message: Message) -> Bool {
        !isRequest && rules.canReact && message.eventId != nil && message.content != .deleted
    }
    func canDelete(_ message: Message) -> Bool {
        message.isOwn && message.eventId != nil && message.content != .deleted && rules.canDelete(sentAt: message.date)
    }
    func canEdit(_ message: Message) -> Bool {
        guard case .text = message.content else { return false }
        return message.isOwn && message.isEditable && message.eventId != nil && rules.canEdit(sentAt: message.date)
    }

    /// True once the message you are replying to is gone.
    var isReplyTargetDeleted: Bool {
        guard case .reply(let target) = mode else { return false }
        return messages.contains { $0.eventId == target.eventId && $0.content == .deleted }
    }

    /// The name and picture of someone who reacted.
    func person(_ id: String) -> Member {
        if id == room.ownUserId() { return Member(id: id, name: "You", isMe: true) }
        if case .loaded(let people) = people, let person = people.first(where: { $0.id == id }) { return person }
        if let message = messages.last(where: { $0.senderId == id }) {
            return Member(id: id, name: message.senderName, avatar: message.senderAvatar)
        }
        return chat.isDirect ? Member(id: id, name: chat.name, avatar: chat.avatar) : Member(id: id, name: id)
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

    // MARK: - Forwarding

    /// Oldest first.
    var selectedMessages: [Message] { messages.filter { selection?.contains($0.id) == true } }

    /// The messages as they can be sent again. Files stay on the server, so nothing is uploaded twice.
    func copies(of messages: [Message]) async throws -> [RoomMessageEventContentWithoutRelation] {
        var copies: [RoomMessageEventContentWithoutRelation] = []
        for message in messages {
            guard let eventId = message.eventId else { continue }
            let event = try await timeline.getEventTimelineItemByEventId(eventId: eventId)
            guard case .msgLike(let content) = event.content, case .message(let original) = content.kind else {
                throw ActionError("This message can't be forwarded.")
            }
            if case .text(let text) = original.msgType, !message.mentions.isEmpty {
                // The people it names aren't in the other chat.
                copies.append(try messageEventContentNew(msgtype: .text(content: TextMessageContent(body: text.body, formatted: nil))))
            } else {
                copies.append(try messageEventContentNew(msgtype: original.msgType))
            }
        }
        return copies
    }

    /// Sends and waits until the server has it.
    func deliver(_ content: RoomMessageEventContentWithoutRelation) async -> Forwarding.Progress {
        for _ in 0..<100 where !hasReceivedRows { try? await Task.sleep(for: .milliseconds(50)) }
        let latest = messages.last?.id
        do { _ = try await timeline.send(msg: content) } catch { return .failed }
        let deadline = Date.now.addingTimeInterval(30)
        while Date.now < deadline {
            let start = messages.lastIndex { $0.id == latest }.map { $0 + 1 } ?? 0
            if let sent = messages[start...].last(where: \.isOwn) {
                if sent.sendState == .sent, sent.eventId != nil { return .sent }
                if sent.sendState == .failed {
                    await discard(sent)
                    return .failed
                }
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return .unconfirmed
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
                self.hasReceivedRows = true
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

/// Something the user can only allow in the Settings app.
enum AccessError: Error { case camera, microphone }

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
