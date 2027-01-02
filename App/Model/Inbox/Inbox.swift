import Foundation
import MatrixRustSDK
import Observation

/// The live chat list of a signed-in account, and what you can do with its chats.
@MainActor
@Observable
final class Inbox {
    private(set) var chats: [Chat] = []
    private(set) var hasLoaded = false
    /// Your own name and picture.
    private(set) var me: Member?

    let bridges: BridgeInfo
    let settings: ChatSettings
    let media: MediaLoader
    let search: MessageSearch

    private let sync: SyncEngine
    @ObservationIgnored private let account: MatrixAccount
    @ObservationIgnored private let bridgeChats = BridgeChats()
    @ObservationIgnored private let roomList: RoomList
    @ObservationIgnored private let notifications: NotificationSettings
    @ObservationIgnored private var controller: RoomListDynamicEntriesController?
    @ObservationIgnored private var indexing: TaskHandle?
    /// The chats already covered by a request to `bridges`.
    @ObservationIgnored private var describedChats: Set<String> = []
    /// Chats opened ahead of their screen, by chat and message.
    @ObservationIgnored private var prepared: [[String?]: Prepared] = [:]
    // Dropping a handle ends its subscription, so they are kept for as long as the inbox lives.
    @ObservationIgnored private var handles: [TaskHandle] = []
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    init(account: MatrixAccount) async throws {
        self.account = account
        media = MediaLoader(client: account.client)
        search = MessageSearch(client: account.client, ownUserId: account.stored.userId)
        bridges = BridgeInfo(homeserver: account.stored.homeserverUrl, accessToken: account.stored.accessToken, cache: account.bridgeCache)
        settings = ChatSettings(account: account.stored, cache: account.chatSettingsCache)
        notifications = await account.client.getNotificationSettings()
        sync = try await SyncEngine(client: account.client)
        roomList = try await sync.allRooms()
        settings.onChange = { [weak self] in self?.markChats() }
        observeChats()
        observeLoading()
        sync.onConnect = { [weak self] in self?.connected() }
        tasks.append(Task { [weak self] in await self?.loadProfile() })
    }

    var connection: SyncEngine.Connection { sync.connection }

    func resume() async {
        settings.refresh()
        await sync.resume()
    }
    func pause() async { await sync.pause() }

    func close() async {
        await sync.close()
        handles.forEach { $0.cancel() }
        tasks.forEach { $0.cancel() }
        indexing?.cancel()
        bridgeChats.close()
        settings.close()
    }

    private func connected() {
        if indexing == nil { indexing = account.client.runSearchBackfill(strategy: .foreground) }
        Task { await bridges.update() }
        Task { await settings.load() }
        if me == nil { Task { await loadProfile() } }
    }

    private func loadProfile() async {
        let id = account.stored.userId
        guard let profile = try? await account.client.getProfile(userId: id) else { return }
        me = Member(id: id, name: profile.displayName ?? id, avatar: profile.avatarUrl.map(Media.init(avatarUrl:)), isMe: true)
    }

    /// Networks to filter by, in a fixed order.
    var networks: [Network] {
        let present = Set(chats.lazy.filter { !$0.isInvite && !$0.isBridgeChat }.map(\.network))
        return Network.allCases.filter(present.contains)
    }

    var invites: [Chat] { chats.filter(\.isInvite) }

    /// Message requests, and those hidden in Pip. Hiding uses the same mark as archiving, so it follows the account.
    var requests: [Chat] { chats.filter { bridges.requests.contains($0.id) && !$0.isArchived && !$0.isInvite } }
    var hiddenRequests: [Chat] { chats.filter { bridges.requests.contains($0.id) && $0.isArchived } }

    /// Every chat that belongs in the inbox lists: requests wait elsewhere until they are accepted.
    var acceptedChats: [Chat] { chats.filter { !bridges.requests.contains($0.id) } }

    /// Snoozed chats, the first to come back first.
    var snoozedChats: [Chat] {
        acceptedChats.filter { $0.snoozedUntil != nil }.sorted { ($0.snoozedUntil ?? .distantFuture) < ($1.snoozedUntil ?? .distantFuture) }
    }

    func chat(_ id: String) -> Chat? { chats.first { $0.id == id } }

    func bridgeChat(for network: Network) -> Chat? { chats.first { $0.isBridgeChat && $0.network == network } }

    // MARK: - Network health

    /// Trouble a bridge reported and that hasn't been resolved since.
    func problem(with network: Network) -> NetworkProblem? {
        guard let problem = bridgeChats.reportedProblem(with: network) else { return nil }
        // A bridge that restarts may not announce its recovery, but a new message proves it.
        let isReceiving = chats.contains { chat in
            chat.network == network && !chat.isBridgeChat && !chat.isLatestOwn && (chat.date ?? .distantPast) > problem.date
        }
        return isReceiving ? nil : problem
    }

    var problems: [(network: Network, problem: NetworkProblem)] {
        networks.compactMap { network in problem(with: network).map { (network, $0) } }
    }

    // MARK: - People

    /// Sends a command to a network's bridge bot. Nil when there was no answer that fits.
    func ask(_ command: String, on network: Network, accepting fits: @escaping (BotReply) -> Bool) async -> BotReply? {
        await bridgeChats.ask(command, on: network, accepting: fits)
    }

    /// Networks where a person can be looked up.
    var searchableNetworks: [Network] { bridgeChats.networks }

    /// Waits for a chat the bridge just created, and accepts it if it came as an invitation.
    func waitForChat(_ id: String, seconds: Double = 15) async -> Bool {
        let deadline = Date.now.addingTimeInterval(seconds)
        while Date.now < deadline {
            if let chat = chat(id) {
                if !chat.isInvite { return true }
                await accept(chat)
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return false
    }

    func people(in chatId: String) async throws -> [Member] { try await roomList.room(roomId: chatId).people() }

    /// The picture of someone you may not have a chat with.
    func picture(of userId: String) async -> Media? {
        (try? await account.client.getProfile(userId: userId))?.avatarUrl.map(Media.init(avatarUrl:))
    }

    /// The one-to-one chat you already have with someone.
    func directChat(with userId: String) -> Chat? { chats.first { $0.contactId == userId } }

    // MARK: - Search

    /// True while older messages are still being fetched for search.
    var isIndexing: Bool { indexing.map { !$0.isFinished() } ?? true }

    // MARK: - Actions

    private final class Prepared {
        let task: Task<Conversation, Error>
        var conversation: Conversation?
        init(_ task: Task<Conversation, Error>) { self.task = task }
    }

    /// Starts opening a chat whose screen is about to appear, and returns once it is open. The screen must follow, and
    /// take it with `openConversation`.
    func prepareConversation(_ chatId: String, at eventId: String? = nil) async {
        settings.beginVisit(to: chatId, at: eventId)
        guard prepared[[chatId, eventId]] == nil, let chat = chat(chatId) else { return }
        let opening = Prepared(Task { try await open(chat, at: eventId) })
        prepared[[chatId, eventId]] = opening
        opening.conversation = try? await opening.task.value
    }

    /// The prepared chat, if it is open already.
    func preparedConversation(_ chatId: String, at eventId: String? = nil) -> Conversation? {
        prepared[[chatId, eventId]]?.conversation
    }

    /// Call when the screen showing it has appeared.
    func releasePrepared(_ conversation: Conversation) {
        prepared = prepared.filter { $0.value.conversation !== conversation }
    }

    /// `eventId` opens the chat around an older message instead of at the latest one.
    func openConversation(_ chat: Chat, at eventId: String? = nil) async throws -> Conversation {
        if let opening = prepared.removeValue(forKey: [chat.id, eventId]) { return try await opening.task.value }
        return try await open(chat, at: eventId)
    }

    private func open(_ chat: Chat, at eventId: String?) async throws -> Conversation {
        let conversation = try await Conversation(chat: chat, room: roomList.room(roomId: chat.id), bridges: bridges, settings: settings, focusedEventId: eventId)
        // What is on this iPhone can be shown meanwhile.
        Task { await sync.follow(chat.id) }
        endReturn(of: chat)
        return conversation
    }

    /// Only the messages of some kinds. Call `stop()` when done: unlike a chat, it has no draft or read state to save.
    func openMessages(of types: [RoomMessageEventMessageType], in chat: Chat) async throws -> Conversation {
        let room = try roomList.room(roomId: chat.id)
        return try await Conversation(chat: chat, room: room, bridges: bridges, settings: settings, filter: .onlyMessage(types: types))
    }

    /// A chat to send copies to, without showing it.
    func openTarget(_ chat: Chat) async throws -> Conversation {
        try await Conversation(chat: chat, room: roomList.room(roomId: chat.id), bridges: bridges, settings: settings)
    }

    /// Returns false when the server didn't accept the change.
    @discardableResult
    func setRead(_ chat: Chat, _ value: Bool) async -> Bool {
        if value { endReturn(of: chat) }
        let isPrivate = await settings.readsPrivately(chat.id)
        return await change(chat) { room in
            if value { try await room.markAsRead(receiptType: isPrivate ? .readPrivate : .read) }
            try await room.setUnreadFlag(newValue: !value)
        }
    }

    /// Returns false when the server didn't accept the change.
    @discardableResult
    func setFavourite(_ chat: Chat, _ value: Bool) async -> Bool {
        await change(chat) { try await $0.setIsFavourite(isFavourite: value, tagOrder: nil) }
    }

    /// Returns false when the server didn't accept the change.
    @discardableResult
    func setArchived(_ chat: Chat, _ value: Bool) async -> Bool { await move(chat, to: value ? .archive : .inbox) }

    /// Returns false when the server didn't accept the change.
    @discardableResult
    func move(_ chat: Chat, to place: Chat.Place) async -> Bool {
        endReturn(of: chat)
        let hadLowPriority = self.chat(chat.id)?.isLowPriority ?? chat.isLowPriority
        // First into the new place, so that a chat never gets lost in between.
        if place == .lowPriority { guard await settings.setLowPriority(chat.id, true) else { return false } }
        // The archive is what Matrix calls low priority, so that other apps treat it the same. Pip's own low priority isn't.
        guard await change(chat, { try await $0.setIsLowPriority(isLowPriority: place == .archive, tagOrder: nil) }) else { return false }
        if place != .lowPriority, hadLowPriority { return await settings.setLowPriority(chat.id, false) }
        return true
    }

    /// Hides a chat until a moment. Without one it comes back now. Returns false when the server didn't accept the change.
    @discardableResult
    func snooze(_ chat: Chat, until date: Date?, alerts: Bool = false) async -> Bool {
        await settings.setSnooze(chat.id, date.map { .init(until: $0, alerts: alerts) })
    }

    /// A chat that came back goes to its usual place once you have looked at it.
    private func endReturn(of chat: Chat) {
        guard self.chat(chat.id)?.snoozeEnded != nil else { return }
        Task { await settings.setSnooze(chat.id, nil) }
    }

    /// Returns false when the server didn't accept the change.
    @discardableResult
    func setMuted(_ chat: Chat, _ value: Bool) async -> Bool {
        let settings = notifications
        return await change(chat) { _ in
            if value {
                try await settings.setRoomNotificationMode(roomId: chat.id, mode: .mute)
            } else {
                try await settings.restoreDefaultRoomNotificationMode(roomId: chat.id)
            }
        }
    }

    func accept(_ chat: Chat) async { await change(chat) { try await $0.join() } }
    func decline(_ chat: Chat) async { await change(chat) { try await $0.leave() } }

    /// Reads one chat again, for changes the server doesn't announce as a list update.
    func refresh(_ id: String) async {
        guard let room = try? roomList.room(roomId: id) else { return }
        let chat = await Chat(room: room, notifications: notifications)
        if let index = chats.firstIndex(where: { $0.id == id }) { chats[index] = marked([chat])[0] }
    }

    @discardableResult
    private func change(_ chat: Chat, _ action: (Room) async throws -> Void) async -> Bool {
        guard let room = try? roomList.room(roomId: chat.id) else { return false }
        let succeeded: Bool
        do {
            try await action(room)
            succeeded = true
        } catch {
            succeeded = false
        }
        await refresh(chat.id)
        return succeeded
    }

    /// Puts on each chat what only Pip knows about it.
    private func marked(_ chats: [Chat]) -> [Chat] {
        let mentioned = Set(self.chats.lazy.filter { $0.mentionsMe && $0.unreadCount > 0 }.map(\.id))
        return chats.map { chat in
            var chat = settings.marked(chat)
            // The SDK only looks at the latest message of a muted chat. Someone who named you before that still did.
            if chat.unreadCount > 0, mentioned.contains(chat.id) { chat.mentionsMe = true }
            return chat
        }
    }

    private func markChats() {
        let updated = marked(chats)
        if updated != chats { chats = updated }
    }

    // MARK: - Live updates

    private func observeChats() {
        // The SDK calls back on its own threads. The stream keeps the changes in order.
        let (updates, continuation) = AsyncStream.makeStream(of: [RoomListEntriesUpdate].self)
        // Unread chats come first whatever their age, so the whole list is loaded, not just a page.
        let entries = roomList.entriesWithDynamicAdapters(pageSize: 1000, listener: EntriesListener(continuation))
        let controller = entries.controller()
        self.controller = controller
        handles.append(entries.entriesStream())
        _ = controller.setFilter(kind: .all(filters: [.nonSpace, .nonLeft, .deduplicateVersions]))

        tasks.append(Task { [weak self, notifications] in
            for await batch in updates {
                var changes: [ListChange<Chat>] = []
                for update in batch { changes.append(await ListChange(update, notifications)) }
                guard let self else { return }
                var chats = self.chats
                changes.forEach { chats.apply($0) }
                self.chats = self.marked(chats)
                if !chats.isEmpty, !self.hasLoaded {
                    self.hasLoaded = true
                    self.sync.receivedAnswer()
                }
                self.describeNewChats()
                // Separately, because it waits for the server and would hold up the list.
                Task { await self.watchBridges() }
            }
        })
    }

    /// An account without any chats has nothing to wait for.
    private func observeLoading() {
        let (states, continuation) = AsyncStream.makeStream(of: RoomListLoadingState.self)
        guard let loading = try? roomList.loadingState(listener: LoadingListener(continuation)) else { return }
        handles.append(loading.stateStream)
        continuation.yield(loading.state)
        tasks.append(Task { [weak self] in
            for await state in states {
                if case .loaded(let count) = state {
                    SyncEngine.log.notice("The server announced \(count.map(Int.init) ?? -1) chats")
                    guard count == 0, let self else { continue }
                    hasLoaded = true
                    sync.receivedAnswer()
                }
            }
        })
    }

    private func describeNewChats() {
        let ids = Set(chats.map(\.id))
        guard !ids.isSubset(of: describedChats) else { return }
        describedChats = ids
        Task { await bridges.update() }
    }

    private func watchBridges() async {
        await bridgeChats.watch { network in
            guard let chat = bridgeChat(for: network), let room = try? roomList.room(roomId: chat.id) else { return nil }
            return try? await Conversation(chat: chat, room: room, bridges: bridges, settings: settings)
        }
    }

    /// The people typing in a chat, as it changes. Ends its subscription when no longer read.
    func typing(in chatId: String) -> AsyncStream<[String]> {
        (try? roomList.room(roomId: chatId))?.typingNames() ?? AsyncStream { $0.finish() }
    }
}

private extension ListChange where Element == Chat {
    init(_ update: RoomListEntriesUpdate, _ notifications: NotificationSettings) async {
        switch update {
        case .append(let rooms): self = .append(await Self.chats(rooms, notifications))
        case .clear: self = .clear
        case .pushFront(let room): self = .pushFront(await Chat(room: room, notifications: notifications))
        case .pushBack(let room): self = .pushBack(await Chat(room: room, notifications: notifications))
        case .popFront: self = .popFront
        case .popBack: self = .popBack
        case .insert(let index, let room): self = .insert(Int(index), await Chat(room: room, notifications: notifications))
        case .set(let index, let room): self = .set(Int(index), await Chat(room: room, notifications: notifications))
        case .remove(let index): self = .remove(Int(index))
        case .truncate(let length): self = .truncate(Int(length))
        case .reset(let rooms): self = .reset(await Self.chats(rooms, notifications))
        }
    }

    static func chats(_ rooms: [Room], _ notifications: NotificationSettings) async -> [Chat] {
        await withTaskGroup(of: (Int, Chat).self) { group in
            for (index, room) in rooms.enumerated() {
                group.addTask { (index, await Chat(room: room, notifications: notifications)) }
            }
            var chats: [(Int, Chat)] = []
            for await chat in group { chats.append(chat) }
            return chats.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }
}

private final class EntriesListener: RoomListEntriesListener {
    private let continuation: AsyncStream<[RoomListEntriesUpdate]>.Continuation
    init(_ continuation: AsyncStream<[RoomListEntriesUpdate]>.Continuation) { self.continuation = continuation }
    func onUpdate(roomEntriesUpdate: [RoomListEntriesUpdate]) { continuation.yield(roomEntriesUpdate) }
}

private final class LoadingListener: RoomListLoadingStateListener {
    private let continuation: AsyncStream<RoomListLoadingState>.Continuation
    init(_ continuation: AsyncStream<RoomListLoadingState>.Continuation) { self.continuation = continuation }
    func onUpdate(state: RoomListLoadingState) { continuation.yield(state) }
}
