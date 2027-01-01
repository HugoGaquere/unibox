import Foundation
import MatrixRustSDK
import Observation

/// The live chat list of a signed-in account.
@MainActor
@Observable
final class Inbox {
    enum Connection { case connecting, online, offline }

    private(set) var chats: [Chat] = []
    private(set) var hasLoaded = false
    private(set) var connection: Connection = .connecting

    @ObservationIgnored private let syncService: SyncService
    @ObservationIgnored private let roomList: RoomList
    @ObservationIgnored private var controller: RoomListDynamicEntriesController?
    // Dropping a handle ends its subscription, so they are kept for as long as the inbox lives.
    @ObservationIgnored private var handles: [TaskHandle] = []
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    init(client: Client) async throws {
        syncService = try await client.syncService().withOfflineMode().finish()
        roomList = try await syncService.roomListService().allRooms()
        observeChats()
        observeConnection()
    }

    /// Networks that have at least one chat, in a fixed order.
    var networks: [Network] {
        let present = Set(chats.map(\.network))
        return Network.allCases.filter(present.contains)
    }

    func resume() async { await syncService.start() }
    func pause() async { await syncService.stop() }
    func loadMore() { controller?.addOnePage() }

    func close() async {
        await syncService.stop()
        handles.forEach { $0.cancel() }
        tasks.forEach { $0.cancel() }
    }

    private func observeChats() {
        // The SDK calls back on its own threads. The stream keeps the changes in order.
        let (updates, continuation) = AsyncStream.makeStream(of: [RoomListEntriesUpdate].self)
        let entries = roomList.entriesWithDynamicAdapters(pageSize: 100, listener: EntriesListener(continuation))
        let controller = entries.controller()
        self.controller = controller
        handles.append(entries.entriesStream())
        _ = controller.setFilter(kind: .all(filters: [.nonSpace, .nonLeft, .deduplicateVersions]))

        tasks.append(Task { [weak self] in
            for await batch in updates {
                var changes: [ListChange<Chat>] = []
                for update in batch { changes.append(await ListChange(update)) }
                guard let self else { return }
                var chats = self.chats
                changes.forEach { chats.apply($0) }
                self.chats = chats
                if !chats.isEmpty { self.hasLoaded = true }
            }
        })
    }

    private func observeConnection() {
        let (states, continuation) = AsyncStream.makeStream(of: SyncServiceState.self)
        handles.append(syncService.state(listener: StateListener(continuation)))
        tasks.append(Task { [weak self] in
            for await state in states {
                switch state {
                case .running: self?.connection = .online
                case .offline, .error: self?.connection = .offline
                case .idle, .terminated: self?.connection = .connecting
                }
            }
        })
    }
}

private extension ListChange where Element == Chat {
    init(_ update: RoomListEntriesUpdate) async {
        switch update {
        case .append(let rooms): self = .append(await Self.chats(rooms))
        case .clear: self = .clear
        case .pushFront(let room): self = .pushFront(await Chat(room: room))
        case .pushBack(let room): self = .pushBack(await Chat(room: room))
        case .popFront: self = .popFront
        case .popBack: self = .popBack
        case .insert(let index, let room): self = .insert(Int(index), await Chat(room: room))
        case .set(let index, let room): self = .set(Int(index), await Chat(room: room))
        case .remove(let index): self = .remove(Int(index))
        case .truncate(let length): self = .truncate(Int(length))
        case .reset(let rooms): self = .reset(await Self.chats(rooms))
        }
    }

    static func chats(_ rooms: [Room]) async -> [Chat] {
        var chats: [Chat] = []
        for room in rooms { chats.append(await Chat(room: room)) }
        return chats
    }
}

private final class EntriesListener: RoomListEntriesListener {
    private let continuation: AsyncStream<[RoomListEntriesUpdate]>.Continuation
    init(_ continuation: AsyncStream<[RoomListEntriesUpdate]>.Continuation) { self.continuation = continuation }
    func onUpdate(roomEntriesUpdate: [RoomListEntriesUpdate]) { continuation.yield(roomEntriesUpdate) }
}

private final class StateListener: SyncServiceStateObserver {
    private let continuation: AsyncStream<SyncServiceState>.Continuation
    init(_ continuation: AsyncStream<SyncServiceState>.Continuation) { self.continuation = continuation }
    func onUpdate(state: SyncServiceState) { continuation.yield(state) }
}
