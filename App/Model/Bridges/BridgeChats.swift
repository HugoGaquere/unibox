import Foundation
import Observation

/// The chats with the bridges' own bots, kept open: bridges report trouble there, and take commands.
@MainActor
@Observable
final class BridgeChats {
    private var conversations: [Network: Conversation] = [:]
    @ObservationIgnored private var latestQuestion: [Network: Task<BotReply?, Never>] = [:]
    @ObservationIgnored private var isWatching = false
    @ObservationIgnored private var hasNewChats = false

    /// Networks whose bot can be asked something.
    var networks: [Network] { Network.allCases.filter { conversations[$0] != nil } }

    /// Opens the chats that aren't yet. `open` returns nil for a network without one.
    func watch(open: (Network) async -> Conversation?) async {
        // A bridge's chat may arrive while the others are being opened, so look again afterwards.
        hasNewChats = true
        guard !isWatching else { return }
        isWatching = true
        defer { isWatching = false }
        while hasNewChats {
            hasNewChats = false
            for network in Network.allCases where conversations[network] == nil {
                guard let conversation = await open(network) else { continue }
                conversations[network] = conversation
                await conversation.loadHistory()
            }
        }
    }

    /// The trouble a bridge last reported, unless it also reported that it was over.
    func reportedProblem(with network: Network) -> NetworkProblem? {
        guard let conversation = conversations[network] else { return nil }
        let ownUserId = conversation.room.ownUserId()
        return NetworkProblem.latest(in: conversation.messages) { Network.isBridgeBot($0, for: ownUserId) }
    }

    /// Sends a command to a network's bot. Nil when there was no answer that fits. A bot doesn't say which command it
    /// answers, so they go one at a time.
    func ask(_ command: String, on network: Network, accepting fits: @escaping (BotReply) -> Bool) async -> BotReply? {
        guard let conversation = conversations[network] else { return nil }
        let previous = latestQuestion[network]
        let question = Task {
            _ = await previous?.value
            return try? await conversation.ask(command, accepting: fits)
        }
        latestQuestion[network] = question
        return await question.value
    }

    func close() {
        for conversation in conversations.values { conversation.stop() }
    }
}
