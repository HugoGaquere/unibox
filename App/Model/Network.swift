import Foundation

/// The messaging network a chat comes from.
enum Network: String, CaseIterable, Identifiable, Hashable {
    case whatsapp, instagram, messenger, telegram, signal, matrix

    var id: String { rawValue }

    var title: String {
        switch self {
        case .whatsapp: "WhatsApp"
        case .instagram: "Instagram"
        case .messenger: "Messenger"
        case .telegram: "Telegram"
        case .signal: "Signal"
        case .matrix: "Matrix"
        }
    }

    /// Works out the network from the people in a chat. Bridges name their bot `@whatsappbot:server`
    /// and the contacts they mirror `@whatsapp_<id>:server`.
    static func detect(userIds: [String]) -> Network {
        for userId in userIds {
            guard userId.hasPrefix("@") else { continue }
            let localpart = userId.dropFirst().prefix { $0 != ":" }
            for network in allCases where network != .matrix {
                if localpart == "\(network.rawValue)bot" || localpart.hasPrefix("\(network.rawValue)_") {
                    return network
                }
            }
        }
        return .matrix
    }
}
