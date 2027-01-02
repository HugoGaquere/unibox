import Foundation

/// Trouble with a network, as last reported by its bridge. Bridges only post a message when something goes wrong or
/// recovers, so no problem means "none reported", not "connected".
struct NetworkProblem: Equatable {
    enum Kind { case signedOut, interrupted, unknown }

    var kind: Kind
    var date: Date

    /// Nil for other messages. The outer value tells a recovery (`.some(nil)`) from an unrelated message (`nil`).
    static func parse(_ text: String, date: Date) -> NetworkProblem?? {
        guard let match = text.firstMatch(of: #/^State update for .+?: `?([A-Z_]+)`?/#) else { return nil }
        switch match.1 {
        case "CONNECTED": return .some(nil)
        case "BAD_CREDENTIALS", "LOGGED_OUT": return .some(NetworkProblem(kind: .signedOut, date: date))
        case "TRANSIENT_DISCONNECT": return .some(NetworkProblem(kind: .interrupted, date: date))
        case "UNKNOWN_ERROR": return .some(NetworkProblem(kind: .unknown, date: date))
        default: return nil
        }
    }

    /// The problem that still stands after these messages from a bridge's own chat, oldest first.
    static func latest(in messages: [Message], botIs isBot: (String) -> Bool = Network.isBridgeBot) -> NetworkProblem? {
        for message in messages.reversed() where isBot(message.senderId) {
            if let report = parse(message.plainText, date: message.date) { return report }
        }
        return nil
    }

    func title(_ network: Network) -> String {
        switch kind {
        case .signedOut: "\(network.title) needs attention"
        case .interrupted: "\(network.title) disconnected"
        case .unknown: "\(network.title) reported a problem"
        }
    }

    var detail: String {
        switch kind {
        case .signedOut: "Messages have stopped. Reconnect"
        case .interrupted: "Messages may be delayed. View details."
        case .unknown: "Open the bridge chat for details."
        }
    }
}
