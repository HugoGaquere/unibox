import Foundation
import Observation

/// Someone a bridge found on its network.
struct FoundPerson: Identifiable, Hashable {
    /// Their Matrix ID, which the bridge also accepts to start a chat.
    let id: String
    var name: String
    /// The chat you already have with them.
    var chatId: String?
}

/// What a bridge's bot answers to the commands Pip sends. The texts come from mautrix.
enum BotReply: Equatable {
    case people([FoundPerson])
    /// `person` is who the bot says it is with.
    case chat(id: String, person: FoundPerson?)
    case signedOut
    case failed(String)

    /// Nil for anything that isn't an answer.
    init?(text: String, html: String?) {
        if text.hasPrefix("Search results:") || text.hasPrefix("Found ") {
            let html = html ?? ""
            let parts = html.contains("<li>") ? html.split(separator: "<li>").dropFirst().map(String.init) : [html]
            self = .people(parts.compactMap { part in
                let links = MatrixLink.all(in: part)
                guard let person = links.first(where: { $0.id.hasPrefix("@") }) else { return nil }
                return FoundPerson(id: person.id, name: person.text, chatId: links.first { $0.id.hasPrefix("!") }?.id)
            })
        } else if text.hasPrefix("Created chat with ") || text.hasPrefix("You already have a direct chat with ") {
            let links = MatrixLink.all(in: html ?? "")
            guard let chat = links.last(where: { $0.id.hasPrefix("!") }) else {
                self = .failed(text)
                return
            }
            self = .chat(id: chat.id, person: links.first { $0.id.hasPrefix("@") }.map { FoundPerson(id: $0.id, name: $0.text) })
        } else if text.hasPrefix("You're not logged in") {
            self = .signedOut
        } else if text.contains("is not on WhatsApp") || (text.hasPrefix("Identifier ") && text.hasSuffix("not found")) {
            self = .people([])
        } else if text.hasPrefix("Failed to ") || text.hasPrefix("This bridge does not support") {
            self = .failed(text)
        } else {
            return nil
        }
    }

    /// Whether this can be the answer to a search. A late answer to an earlier command may still arrive.
    var answersSearch: Bool { if case .chat = self { false } else { true } }

    /// Whether this can be the answer to starting a chat with someone. Networks know some people under two identifiers,
    /// so the same name will do.
    func answersStart(with wanted: FoundPerson) -> Bool {
        switch self {
        case .people: false
        case .chat(_, let person): person.map { $0.id == wanted.id || $0.name == wanted.name } ?? true
        case .signedOut, .failed: true
        }
    }
}

/// Finds a person on one network through its bridge, and starts a chat with them.
@MainActor
@Observable
final class PersonSearch {
    enum State: Equatable {
        case idle, searching, opening, noAnswer
        case found([FoundPerson])
        case failed(String)
        /// The bridge didn't confirm the chat, which may exist all the same.
        case unconfirmed
    }

    private(set) var state = State.idle
    var network: Network { didSet { if network != oldValue { reset() } } }
    var text = "" { didSet { if text != oldValue { clearResults() } } }
    /// Why the text can't be looked up.
    private(set) var inputProblem: String?

    @ObservationIgnored private let inbox: Inbox
    /// Answers to an earlier search are ignored.
    @ObservationIgnored private var attempt = 0

    init(network: Network, inbox: Inbox) {
        self.network = network
        self.inbox = inbox
    }

    var usesPhoneNumber: Bool { network == .whatsapp }

    func search() async {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, state != .searching else { return }
        let command: String
        if usesPhoneNumber {
            guard let number = Self.phoneNumber(query) else {
                inputProblem = "Add a country code, such as +1."
                return
            }
            command = "resolve-identifier \(number)"
        } else {
            command = "search \(query.hasPrefix("@") ? String(query.dropFirst()) : query)"
        }
        attempt += 1
        let current = attempt
        state = .searching
        let reply = await inbox.ask(command, on: network) { $0.answersSearch }
        guard current == attempt else { return }
        state = switch reply {
        case .people(let people): .found(people)
        case .signedOut: .failed("\(network.title) is signed out. Reconnect it first.")
        case .failed(let text): .failed(text)
        case .chat, .none: .noAnswer
        }
    }

    func existingChat(with person: FoundPerson) -> Chat? {
        person.chatId.flatMap(inbox.chat) ?? inbox.directChat(with: person.id)
    }

    /// The chat with this person, created if needed. Nil when that didn't work, which `state` explains.
    func open(_ person: FoundPerson) async -> String? {
        if let chat = existingChat(with: person) { return chat.id }
        guard state != .opening else { return nil }
        attempt += 1
        let current = attempt
        state = .opening
        let reply = await inbox.ask("start-chat \(person.id)", on: network) { $0.answersStart(with: person) }
        guard current == attempt else { return nil }
        switch reply {
        case .chat(let id, _):
            if await inbox.waitForChat(id) { return id }
            state = .unconfirmed
        case .signedOut: state = .failed("\(network.title) is signed out. Reconnect it first.")
        case .failed(let text): state = .failed(text)
        case .people, .none: state = .unconfirmed
        }
        return nil
    }

    private func clearResults() {
        attempt += 1
        state = .idle
        inputProblem = nil
    }

    private func reset() {
        text = ""
        clearResults()
    }

    /// "+12025550143" from however it was typed, or nil without a country code.
    nonisolated static func phoneNumber(_ text: String) -> String? {
        var text = text.filter { !" ()-./\u{00A0}".contains($0) }
        if text.hasPrefix("00") { text = "+" + text.dropFirst(2) }
        guard text.hasPrefix("+") else { return nil }
        let digits = text.dropFirst()
        return (7...15).contains(digits.count) && digits.allSatisfy { $0.isASCII && $0.isNumber } ? text : nil
    }
}
