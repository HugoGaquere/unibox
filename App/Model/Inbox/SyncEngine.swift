import Foundation
import MatrixRustSDK
import Observation
import os

/// Keeps the account in step with the server, and starts again after trouble.
@MainActor
@Observable
final class SyncEngine {
    enum Connection { case connecting, online, offline }

    private(set) var connection = Connection.connecting

    /// Called each time the connection is made, before waiting messages go out.
    @ObservationIgnored var onConnect: () -> Void = {}

    @ObservationIgnored private let client: Client
    @ObservationIgnored private let service: SyncService
    /// False while the app is in the background, where syncing has to stop.
    @ObservationIgnored private var wantsSync = false
    @ObservationIgnored private var hasAnswer = false
    @ObservationIgnored private var restart: Task<Void, Never>?
    @ObservationIgnored private var watchdog: Task<Void, Never>?
    @ObservationIgnored private var runningSince = Date.distantPast
    @ObservationIgnored private var failures = 0
    // Dropping the handle ends the subscription.
    @ObservationIgnored private var handle: TaskHandle?
    @ObservationIgnored private var states: Task<Void, Never>?

    static let log = Logger(subsystem: "io.github.hugogaquere.unibox", category: "sync")

    init(client: Client) async throws {
        self.client = client
        // Unread counts only cover the messages that were synced, so ask for more than the latest one.
        service = try await client.syncService().withOfflineMode().withRoomListTimelineLimit(limit: 20).finish()
        observe()
    }

    func allRooms() async throws -> RoomList { try await service.roomListService().allRooms() }

    /// Asks the server for everything about the chat on screen.
    func follow(_ chatId: String) async {
        try? await service.roomListService().setRoomSubscriptions(roomIds: [chatId])
    }

    func resume() async {
        wantsSync = true
        await service.start()
        // The app may have gone to the background in the meantime.
        if !wantsSync { await service.stop() }
    }

    func pause() async {
        wantsSync = false
        cancelTimers()
        await service.stop()
        if wantsSync { await service.start() }
    }

    func close() async {
        wantsSync = false
        cancelTimers()
        await service.stop()
        handle?.cancel()
        states?.cancel()
    }

    /// Call when the server has described the account, so that there is nothing left to wait for.
    func receivedAnswer() {
        hasAnswer = true
        watchdog?.cancel()
    }

    // MARK: - Trouble

    private func cancelTimers() {
        restart?.cancel()
        watchdog?.cancel()
    }

    /// The SDK waits out a lost connection by itself, but stays stopped after any other error.
    private func stopped() {
        guard wantsSync else { return }
        // Short runs in a row mean trouble that won't go away at once.
        failures = Date.now.timeIntervalSince(runningSince) > 30 ? 0 : failures + 1
        restart?.cancel()
        restart = after(min(30, pow(2, Double(failures)))) { service in
            // Does nothing when it is already running again.
            await service.start()
        }
    }

    private func after(_ seconds: Double, _ action: @escaping (SyncService) async -> Void) -> Task<Void, Never> {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled, self.wantsSync else { return }
            Self.log.notice("Restarting the sync")
            await action(self.service)
        }
    }

    private func observe() {
        let (updates, continuation) = AsyncStream.makeStream(of: SyncServiceState.self)
        handle = service.state(listener: StateListener(continuation))
        states = Task { [weak self] in
            for await state in updates {
                Self.log.notice("Sync is \(String(describing: state), privacy: .public)")
                guard let self else { return }
                switch state {
                case .running:
                    connection = .online
                    runningSince = .now
                    watchdog?.cancel()
                    // Nothing at all after this long means that the first answer got lost.
                    // Stopping is enough: `stopped` starts it again.
                    if !hasAnswer { watchdog = after(40) { await $0.stop() } }
                    onConnect()
                    // A lost connection pauses sending; this lets waiting messages go out.
                    await client.enableAllSendQueues(enable: true)
                case .offline:
                    connection = .offline
                case .error:
                    connection = .offline
                    stopped()
                case .idle, .terminated:
                    connection = .connecting
                    stopped()
                }
            }
        }
    }
}

private final class StateListener: SyncServiceStateObserver {
    private let continuation: AsyncStream<SyncServiceState>.Continuation
    init(_ continuation: AsyncStream<SyncServiceState>.Continuation) { self.continuation = continuation }
    func onUpdate(state: SyncServiceState) { continuation.yield(state) }
}
