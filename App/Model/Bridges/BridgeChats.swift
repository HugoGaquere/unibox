import Foundation
import Observation

/// The chats with the bridges' own bots, kept open: bridges report trouble there, and take commands.
@MainActor
@Observable
final class BridgeChats {
    private var conversations: [Network: Conversation] = [:]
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
        conversations[network].flatMap { NetworkProblem.latest(in: $0.messages) }
    }

    /// Sends a command to a network's bot. Nil when there was no answer.
    func ask(_ command: String, on network: Network) async -> BotReply? {
        try? await conversations[network]?.ask(command)
    }

    func close() {
        for conversation in conversations.values { conversation.stop() }
    }
}
