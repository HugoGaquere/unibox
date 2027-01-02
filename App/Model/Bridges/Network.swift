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

    /// The badge on a chat's picture.
    var shortTitle: String {
        switch self {
        case .whatsapp: "WA"
        case .instagram: "IG"
        case .messenger: "Msg"
        case .telegram: "TG"
        case .signal: "SG"
        case .matrix: "MX"
        }
    }

    /// Works out the network from the people in a chat. Bridges name their bot `@whatsappbot:server`
    /// and the contacts they mirror `@whatsapp_<id>:server`. Anyone can pick such a name on another server, so only
    /// accounts on your own server count.
    static func detect(userIds: [String], for ownUserId: String) -> Network {
        for userId in userIds where server(of: userId) == server(of: ownUserId) {
            guard let localpart = localpart(of: userId) else { continue }
            for network in allCases where network != .matrix {
                if localpart == "\(network.rawValue)bot" || localpart.hasPrefix("\(network.rawValue)_") {
                    return network
                }
            }
        }
        return .matrix
    }

    /// True for the bot that runs a bridge on your own server, as opposed to a contact it mirrors.
    static func isBridgeBot(_ userId: String, for ownUserId: String) -> Bool {
        guard let localpart = localpart(of: userId), server(of: userId) == server(of: ownUserId) else { return false }
        return allCases.contains { $0 != .matrix && localpart == "\($0.rawValue)bot" }
    }

    /// The number behind a WhatsApp contact, such as "+12025550143". Some contacts only have an internal identifier.
    static func phoneNumber(of userId: String) -> String? {
        let prefix = "\(Network.whatsapp.rawValue)_"
        guard let localpart = localpart(of: userId), localpart.hasPrefix(prefix) else { return nil }
        let number = localpart.dropFirst(prefix.count)
        return number.count >= 7 && number.allSatisfy { $0.isASCII && $0.isNumber } ? "+\(number)" : nil
    }

    /// Opens the network's own app, at a person when that is possible.
    func appURL(contactId: String? = nil) -> URL? {
        switch self {
        case .whatsapp:
            let number = contactId.flatMap(Self.phoneNumber)?.dropFirst()
            return URL(string: number.map { "whatsapp://send?phone=\($0)" } ?? "whatsapp://")
        case .instagram: return URL(string: "instagram://app")
        case .messenger: return URL(string: "fb-messenger://")
        case .telegram: return URL(string: "tg://")
        case .signal: return URL(string: "sgnl://")
        case .matrix: return nil
        }
    }

    private static func localpart(of userId: String) -> Substring? {
        userId.hasPrefix("@") ? userId.dropFirst().prefix { $0 != ":" } : nil
    }

    /// Everything after the first colon: a port belongs to the server's name.
    private static func server(of userId: String) -> Substring? {
        userId.firstIndex(of: ":").map { userId[userId.index(after: $0)...] }
    }
}
