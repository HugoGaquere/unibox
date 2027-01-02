import Foundation
import MatrixRustSDK
import Observation

/// An open chat: its messages, live. What you can do in it is in `Conversation+Actions.swift`.
@MainActor
@Observable
final class Conversation {
    enum People: Equatable { case loading, failed, loaded([Member]) }
    enum Acceptance { case pending, inProgress, failed }

    let chat: Chat
    /// Set when the chat was opened around an older message, for example from search.
    let focusedEventId: String?
    /// What is being written.
    let draft = MessageDraft()

    private(set) var rows: [ConversationRow] = []
    /// The messages in `rows`, oldest first.
    private(set) var messages: [Message] = []
    /// Increases each time `rows` changes, which is quicker to compare than the rows themselves.
    private(set) var revision = 0
    private(set) var latestRowId: String?
    private(set) var hasLoaded = false
    private(set) var hasAllHistory = false
    private(set) var people = People.loading
    private(set) var acceptance = Acceptance.pending
    /// The messages picked to forward, or nil when none are being picked.
    var selection: Set<String>?
    /// Set when an action failed, for an alert.
    var errorMessage: String?
    /// Set when the user turned off the camera or the microphone for Pip.
    var missingAccess: AccessError?
    /// Set when an edit was refused because the network's time limit has passed.
    var isEditTooLate = false

    /// What the chat's network allows.
    var rules: ChatRules { bridges.rules(for: chat) }

    @ObservationIgnored let room: Room
    @ObservationIgnored let timeline: Timeline
    @ObservationIgnored private let bridges: BridgeInfo
    @ObservationIgnored private let settings: ChatSettings
    @ObservationIgnored private var handle: TaskHandle?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var isLoadingHistory = false
    @ObservationIgnored private var isLoadingNewer = false
    @ObservationIgnored private var hasReachedLatest = false
    @ObservationIgnored private var requestedQuotes: Set<String> = []

    init(chat: Chat, room: Room, bridges: BridgeInfo, settings: ChatSettings, focusedEventId: String? = nil,
         filter: TimelineFilter = .all) async throws {
        self.chat = chat
        self.focusedEventId = focusedEventId
        self.room = room
        self.bridges = bridges
        self.settings = settings
        timeline = try await room.timelineWithConfiguration(configuration: TimelineConfiguration(
            focus: focusedEventId.map {
                .event(eventId: $0, numContextEvents: 40, threadMode: .automatic(hideThreadedEvents: false))
            } ?? .live(hideThreadedEvents: false),
            filter: filter, internalIdPrefix: nil,
            dateDividerMode: .daily, trackReadReceipts: .messageLikeEvents, reportUtds: false))
        await observe()
        if let saved = try? await room.loadComposerDraft(threadRoot: nil) {
            draft.text = saved.plainText
            // What it says comes later. Until then, leaving doesn't lose it and sending works.
            if case .reply(let eventId) = saved.draftType { draft.reply(to: .unloaded(eventId, text: "Loading message…")) }
        }
    }

    /// Loads what can wait until the chat is on screen.
    func start() async {
        if rules.isBridged, rules.features == nil { Task { await bridges.update() } }
        if !chat.isDirect { Task { await loadPeople() } }
        Task { await loadReplyTarget() }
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

    /// Call when the latest message is on screen. The other person may see that you read it, unless you are incognito.
    func markRead() async {
        // Someone who isn't a contact yet shouldn't learn that you looked.
        guard focusedEventId == nil else { return }
        if rules.isBridged, await bridges.isRequest(chat.id) { return }
        // Without an answer nothing is sent: a public receipt must never stand in for a private one.
        try? await timeline.markAsRead(receiptType: settings.readsPrivately(chat.id) ? .readPrivate : .read)
        if chat.isMarkedUnread { try? await room.setUnreadFlag(newValue: false) }
    }

    /// Whether the server may look at pages that are linked to here. Their owner can tell when that happens, so not while
    /// you read in private, nor for someone who isn't a contact yet.
    func mayLoadLinkPreviews() async -> Bool {
        if rules.isBridged, await bridges.isRequest(chat.id) { return false }
        return await !settings.readsPrivately(chat.id)
    }

    func saveDraft() async {
        let text = draft.textToSave
        let isBlank = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let reply = draft.replyToSave
        if isBlank, reply == nil {
            try? await room.clearComposerDraft(threadRoot: nil)
        } else {
            let saved = ComposerDraft(plainText: isBlank ? "" : text, htmlText: nil,
                                      draftType: reply.map { .reply(eventId: $0) } ?? .newMessage, attachments: [])
            try? await room.saveComposerDraft(draft: saved, threadRoot: nil)
        }
    }

    /// Finds the message that a saved draft answers, which may be far up in the chat, or gone.
    private func loadReplyTarget() async {
        guard let eventId = draft.replyToSave else { return }
        if let message = messages.first(where: { $0.eventId == eventId }) { return draft.fillReply(with: message) }
        var target = Message.unloaded(eventId, text: "Original message")
        switch (try? await timeline.loadReplyDetails(eventIdStr: eventId))?.event() {
        case .ready(let content, let sender, let profile, let timestamp, _):
            target.senderId = sender
            target.senderName = profile.nameAndAvatar.name ?? sender
            target.isOwn = sender == room.ownUserId()
            target.date = Date(matrixTimestamp: timestamp)
            target.plainText = content.previewText
            target.content = content.isDeleted ? .deleted : .text(AttributedString(target.plainText))
        case .unavailable:
            target.content = .deleted
        case .pending, .error, .none:
            // Offline, for example. The reply can still be sent.
            break
        }
        draft.fillReply(with: target)
    }

    func show(_ error: Error) {
        if let error = error as? AccessError { missingAccess = error } else { errorMessage = friendlyMessage(for: error) }
    }

    // MARK: - People

    func loadPeople() async {
        people = .loading
        do { people = .loaded(try await room.people()) } catch { people = .failed }
    }

    /// The name and picture of someone who wrote or reacted.
    func person(_ id: String) -> Member {
        if id == room.ownUserId() { return Member(id: id, name: "You", isMe: true) }
        if case .loaded(let people) = people, let person = people.first(where: { $0.id == id }) { return person }
        if let message = messages.last(where: { $0.senderId == id }) {
            return Member(id: id, name: message.senderName, avatar: message.senderAvatar)
        }
        return chat.isDirect ? Member(id: id, name: chat.name, avatar: chat.avatar) : Member(id: id, name: id)
    }

    /// Everyone known to have read a message: up to it, or further. Someone who wrote later has read it too. The time is
    /// only known of those who stopped at this message.
    func readers(of message: Message) -> [Message.Reader] {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return message.readers }
        return Self.readers(ofFirst: messages[index...]).filter { !Network.isBridgeBot($0.id, for: room.ownUserId()) }
    }

    nonisolated static func readers(ofFirst messages: ArraySlice<Message>) -> [Message.Reader] {
        guard let first = messages.first else { return [] }
        var readers = first.readers
        var known = Set(readers.map(\.id) + [first.senderId])
        for message in messages.dropFirst() {
            let writer = message.isOwn ? [] : [message.senderId]
            for id in writer + message.readers.map(\.id) where known.insert(id).inserted { readers.append(Message.Reader(id: id)) }
        }
        return readers
    }

    /// True while a name follows an "@", in a group.
    var isMentioning: Bool { !chat.isDirect && draft.mentionQuery != nil }

    /// The people whose name fits what follows the "@".
    var mentionSuggestions: [Member] {
        guard !chat.isDirect, let query = draft.mentionQuery, case .loaded(let people) = people else { return [] }
        return people.filter { person in
            !person.isMe && (query.isEmpty || person.name.split(separator: " ").contains {
                $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil
            })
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
    func waitForAcceptance() async {
        for _ in 0..<20 where isRequest {
            await bridges.update()
            if isRequest { try? await Task.sleep(for: .seconds(1)) }
        }
    }

    // MARK: - Live updates

    private func observe() async {
        // Only the latest state matters, so a screen that is busy skips the ones in between.
        let (updates, continuation) = AsyncStream.makeStream(of: RowsListener.Update.self, bufferingPolicy: .bufferingNewest(1))
        handle = await timeline.addListener(listener: RowsListener(ownUserId: room.ownUserId(), continuation))
        updatesTask = Task { [weak self] in
            for await update in updates {
                guard let self else { return }
                rows = update.rows
                messages = update.messages
                revision += 1
                if latestRowId != rows.last?.id { latestRowId = rows.last?.id }
                loadMissingQuotes()
            }
        }
    }

    /// Replies can quote a message that isn't loaded. Ask for each one once.
    private func loadMissingQuotes() {
        for message in messages {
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

/// Keeps the timeline as rows. It works on the SDK's thread, one change at a time, so that reading a page of messages
/// never holds up the screen.
private final class RowsListener: TimelineListener, @unchecked Sendable {
    struct Update {
        let rows: [ConversationRow]
        let messages: [Message]
    }

    private let ownUserId: String
    private let continuation: AsyncStream<Update>.Continuation
    private var items: [ConversationRow.Item] = []
    private var rows: [ConversationRow]?

    init(ownUserId: String, _ continuation: AsyncStream<Update>.Continuation) {
        self.ownUserId = ownUserId
        self.continuation = continuation
    }

    func onUpdate(diff: [TimelineDiff]) {
        for change in diff { items.apply(ListChange(change, ownUserId: ownUserId)) }
        let rows = ConversationRow.rows(from: items)
        // Much of what the SDK reports, such as someone joining, isn't shown.
        guard rows != self.rows else { return }
        self.rows = rows
        continuation.yield(Update(rows: rows, messages: rows.compactMap(\.message)))
    }
}
