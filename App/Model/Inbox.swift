import Foundation
import MatrixRustSDK
import Observation
import os

/// The live chat list of a signed-in account, and the actions on its chats.
@MainActor
@Observable
final class Inbox {
    enum Connection { case connecting, online, offline }

    private(set) var chats: [Chat] = []
    private(set) var hasLoaded = false
    private(set) var connection: Connection = .connecting
    /// Your own name and picture.
    private(set) var me: Member?

    /// The chats where bridges report trouble, kept open to notice it.
    private var bridgeConversations: [Network: Conversation] = [:]

    @ObservationIgnored let media: MediaLoader
    @ObservationIgnored let search: MessageSearch
    @ObservationIgnored private var indexing: TaskHandle?
    @ObservationIgnored let bridges: BridgeInfo
    /// The chats already covered by a request to `bridges`.
    @ObservationIgnored private var describedChats: Set<String> = []
    @ObservationIgnored private let account: MatrixAccount
    @ObservationIgnored private let syncService: SyncService
    @ObservationIgnored private let roomList: RoomList
    @ObservationIgnored private let notifications: NotificationSettings
    @ObservationIgnored private var controller: RoomListDynamicEntriesController?
    /// False while the app is in the background, where syncing has to stop.
    @ObservationIgnored private var wantsSync = false
    @ObservationIgnored private var restart: Task<Void, Never>?
    @ObservationIgnored private var runningSince = Date.distantPast
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var isWatchingBridges = false
    @ObservationIgnored private var hasNewChats = false
    private static let log = Logger(subsystem: "io.github.hugogaquere.unibox", category: "sync")
    // Dropping a handle ends its subscription, so they are kept for as long as the inbox lives.
    @ObservationIgnored private var handles: [TaskHandle] = []
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    init(account: MatrixAccount) async throws {
        self.account = account
        media = MediaLoader(client: account.client)
        search = MessageSearch(client: account.client, ownUserId: account.stored.userId)
        bridges = BridgeInfo(homeserver: account.stored.homeserverUrl, accessToken: account.stored.accessToken, cache: account.bridgeCache)
        notifications = await account.client.getNotificationSettings()
        // Unread counts only cover the messages that were synced, so ask for more than the latest one.
        syncService = try await account.client.syncService().withOfflineMode().withRoomListTimelineLimit(limit: 20).finish()
        roomList = try await syncService.roomListService().allRooms()
        observeChats()
        observeLoading()
        observeConnection()
        tasks.append(Task { [weak self] in await self?.loadProfile() })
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

    func chat(_ id: String) -> Chat? { chats.first { $0.id == id } }

    func bridgeChat(for network: Network) -> Chat? { chats.first { $0.isBridgeChat && $0.network == network } }

    // MARK: - Syncing

    func resume() async {
        wantsSync = true
        await syncService.start()
        // The app may have gone to the background in the meantime.
        if !wantsSync { await syncService.stop() }
    }

    func pause() async {
        wantsSync = false
        restart?.cancel()
        await syncService.stop()
        if wantsSync { await syncService.start() }
    }

    /// The SDK waits out a lost connection by itself, but stays stopped after any other error.
    private func syncStopped() {
        guard wantsSync else { return }
        // Short runs in a row mean trouble that won't go away at once.
        failures = Date.now.timeIntervalSince(runningSince) > 30 ? 0 : failures + 1
        later(min(30, pow(2, Double(failures)))) { inbox in
            // Does nothing when it is already running again.
            await inbox.syncService.start()
        }
    }

    private func later(_ seconds: Double, _ action: @escaping (Inbox) async -> Void) {
        restart?.cancel()
        restart = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled, self.wantsSync else { return }
            Self.log.notice("Restarting the sync")
            await action(self)
        }
    }

    func close() async {
        wantsSync = false
        restart?.cancel()
        await syncService.stop()
        handles.forEach { $0.cancel() }
        tasks.forEach { $0.cancel() }
        indexing?.cancel()
        for conversation in bridgeConversations.values { conversation.stop() }
    }

    // MARK: - Network health

    /// Trouble a bridge reported and that hasn't been resolved since.
    func problem(with network: Network) -> NetworkProblem? {
        guard let conversation = bridgeConversations[network],
              let problem = NetworkProblem.latest(in: conversation.messages) else { return nil }
        // A bridge that restarts may not announce its recovery, but a new message proves it.
        let isReceiving = chats.contains { chat in
            chat.network == network && !chat.isBridgeChat && !chat.isLatestOwn && (chat.date ?? .distantPast) > problem.date
        }
        return isReceiving ? nil : problem
    }

    var problems: [(network: Network, problem: NetworkProblem)] {
        networks.compactMap { network in problem(with: network).map { (network, $0) } }
    }

    private func watchBridges() async {
        // A bridge's chat may arrive while the others are being opened, so look again afterwards.
        hasNewChats = true
        guard !isWatchingBridges else { return }
        isWatchingBridges = true
        defer { isWatchingBridges = false }
        while hasNewChats {
            hasNewChats = false
            for network in Network.allCases where bridgeConversations[network] == nil {
                guard let chat = bridgeChat(for: network), let room = try? roomList.room(roomId: chat.id),
                      let conversation = try? await Conversation(chat: chat, room: room, bridges: bridges) else { continue }
                bridgeConversations[network] = conversation
                await conversation.loadHistory()
            }
        }
    }

    // MARK: - People

    /// Sends a command to a network's bridge bot. Nil when there was no answer.
    func ask(_ command: String, on network: Network) async -> BotReply? {
        try? await bridgeConversations[network]?.ask(command)
    }

    /// Networks where a person can be looked up.
    var searchableNetworks: [Network] { Network.allCases.filter { bridgeConversations[$0] != nil } }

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

    // MARK: - Typing

    /// The people typing in a chat, as it changes. Ends its subscription when no longer read.
    func typing(in chatId: String) -> AsyncStream<[String]> {
        let (names, continuation) = AsyncStream.makeStream(of: [String].self)
        guard let room = try? roomList.room(roomId: chatId) else {
            continuation.finish()
            return names
        }
        let (updates, listener) = AsyncStream.makeStream(of: [String].self)
        let handle = room.subscribeToTypingNotifications(listener: TypingListener(listener))
        let task = Task {
            for await userIds in updates {
                var result: [String] = []
                for id in userIds where !Network.isBridgeBot(id) {
                    result.append((try? await room.memberDisplayName(userId: id)) ?? id)
                }
                continuation.yield(result)
            }
        }
        continuation.onTermination = { _ in
            handle.cancel()
            task.cancel()
        }
        return names
    }

    // MARK: - Search

    /// True while older messages are still being fetched for search.
    var isIndexing: Bool { indexing.map { !$0.isFinished() } ?? true }

    // MARK: - Actions

    /// `eventId` opens the chat around an older message instead of at the latest one.
    func openConversation(_ chat: Chat, at eventId: String? = nil) async throws -> Conversation {
        let room = try roomList.room(roomId: chat.id)
        try? await syncService.roomListService().setRoomSubscriptions(roomIds: [chat.id])
        return try await Conversation(chat: chat, room: room, bridges: bridges, focusedEventId: eventId)
    }

    /// Only the messages of some kinds. Call `stop()` when done: unlike a chat, it has no draft or read state to save.
    func openMessages(of types: [RoomMessageEventMessageType], in chat: Chat) async throws -> Conversation {
        let room = try roomList.room(roomId: chat.id)
        return try await Conversation(chat: chat, room: room, bridges: bridges, filter: .onlyMessage(types: types))
    }

    /// A chat to send copies to, without showing it.
    func openTarget(_ chat: Chat) async throws -> Conversation {
        try await Conversation(chat: chat, room: roomList.room(roomId: chat.id), bridges: bridges)
    }

    func toggleRead(_ chat: Chat) async {
        await perform(chat) { room in
            if chat.isUnread {
                try await room.markAsRead(receiptType: .read)
                try await room.setUnreadFlag(newValue: false)
            } else {
                try await room.setUnreadFlag(newValue: true)
            }
        }
    }

    /// Returns false when the server didn't accept the change.
    @discardableResult
    func setFavourite(_ chat: Chat, _ value: Bool) async -> Bool {
        await perform(chat) { try await $0.setIsFavourite(isFavourite: value, tagOrder: nil) }
    }

    /// Returns false when the server didn't accept the change.
    @discardableResult
    func setArchived(_ chat: Chat, _ value: Bool) async -> Bool {
        await perform(chat) { try await $0.setIsLowPriority(isLowPriority: value, tagOrder: nil) }
    }

    /// Returns false when the server didn't accept the change.
    @discardableResult
    func setMuted(_ chat: Chat, _ value: Bool) async -> Bool {
        let settings = notifications
        return await perform(chat) { _ in
            if value {
                try await settings.setRoomNotificationMode(roomId: chat.id, mode: .mute)
            } else {
                try await settings.restoreDefaultRoomNotificationMode(roomId: chat.id)
            }
        }
    }

    func accept(_ chat: Chat) async { await perform(chat) { try await $0.join() } }
    func decline(_ chat: Chat) async { await perform(chat) { try await $0.leave() } }

    /// Reads one chat again, for changes the server doesn't announce as a list update.
    func refresh(_ id: String) async {
        guard let room = try? roomList.room(roomId: id) else { return }
        let chat = await Chat(room: room, notifications: notifications)
        if let index = chats.firstIndex(where: { $0.id == id }) { chats[index] = chat }
    }

    @discardableResult
    private func perform(_ chat: Chat, _ action: (Room) async throws -> Void) async -> Bool {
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
                self.chats = chats
                if !chats.isEmpty, !self.hasLoaded {
                    self.hasLoaded = true
                    self.restart?.cancel()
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
                    Self.log.notice("The server announced \(count.map(Int.init) ?? -1) chats")
                    if count == 0 { self?.hasLoaded = true }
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

    private func observeConnection() {
        let (states, continuation) = AsyncStream.makeStream(of: SyncServiceState.self)
        handles.append(syncService.state(listener: StateListener(continuation)))
        tasks.append(Task { [weak self] in
            for await state in states {
                Self.log.notice("Sync is \(String(describing: state), privacy: .public)")
                switch state {
                case .running:
                    self?.connection = .online
                    self?.runningSince = .now
                    // Nothing at all after this long means that the first answer got lost.
                    // Stopping is enough: `syncStopped` starts it again.
                    if let self, !self.hasLoaded { self.later(40) { await $0.syncService.stop() } }
                    if let self, self.indexing == nil {
                        self.indexing = self.account.client.runSearchBackfill(strategy: .foreground)
                    }
                    if let bridges = self?.bridges { Task { await bridges.update() } }
                    if let self, self.me == nil { Task { await self.loadProfile() } }
                    // A lost connection pauses sending; this lets waiting messages go out.
                    await self?.account.client.enableAllSendQueues(enable: true)
                case .offline: self?.connection = .offline
                case .error:
                    self?.connection = .offline
                    self?.syncStopped()
                case .idle, .terminated:
                    self?.connection = .connecting
                    self?.syncStopped()
                }
            }
        })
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

private final class StateListener: SyncServiceStateObserver {
    private let continuation: AsyncStream<SyncServiceState>.Continuation
    init(_ continuation: AsyncStream<SyncServiceState>.Continuation) { self.continuation = continuation }
    func onUpdate(state: SyncServiceState) { continuation.yield(state) }
}

private final class TypingListener: TypingNotificationsListener {
    private let continuation: AsyncStream<[String]>.Continuation
    init(_ continuation: AsyncStream<[String]>.Continuation) { self.continuation = continuation }
    func call(typingUserIds: [String]) { continuation.yield(typingUserIds) }
}
