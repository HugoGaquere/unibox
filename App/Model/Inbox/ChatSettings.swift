import Foundation
import Observation

/// What the user arranged about chats that Matrix has no place for: low priority, snoozing and reading in private.
@MainActor
@Observable
final class ChatSettings {
    static let eventType = "io.github.hugogaquere.unibox.chats"

    /// Called when chats have to be marked again.
    @ObservationIgnored var onChange: () -> Void = {}

    private struct PrivateVisit {
        let chatId: String
        var hasBegun = false
    }

    private let record: AccountRecord<SavedChatSettings>
    private var privateVisit: PrivateVisit?
    @ObservationIgnored private var nextEnd: Task<Void, Never>?
    @ObservationIgnored private var alerts: Task<Void, Never>?

    init(account: StoredSession, cache: URL?) {
        record = AccountRecord(type: Self.eventType, empty: SavedChatSettings(), account: account, cache: cache)
        record.onChange = { [weak self] in self?.refresh() }
        waitForNextEnd()
    }

    /// Asks the server what changed elsewhere.
    func load() async {
        await record.load()
        updateAlerts()
    }

    /// Call when time may have passed unnoticed, such as after the app was in the background.
    func refresh() {
        onChange()
        waitForNextEnd()
        updateAlerts()
    }

    func close() {
        nextEnd?.cancel()
        onChange = {}
    }

    /// The chat with what is arranged for it.
    func marked(_ chat: Chat, now: Date = .now) -> Chat {
        var chat = chat
        chat.isLowPriority = record.value.lowPriority.contains(chat.id)
        let end = record.value.snoozed[chat.id]?.date
        chat.snoozedUntil = end.flatMap { $0 > now ? $0 : nil }
        chat.snoozeEnded = end.flatMap { $0 <= now ? $0 : nil }
        return chat
    }

    // MARK: - Low priority

    /// Returns false when the server didn't accept the change.
    func setLowPriority(_ chatId: String, _ value: Bool) async -> Bool {
        await record.change { if value { $0.lowPriority.insert(chatId) } else { $0.lowPriority.remove(chatId) } }
    }

    // MARK: - Snoozing

    func snooze(of chatId: String) -> SavedChatSettings.Snooze? { record.value.snoozed[chatId] }

    /// Returns false when the server didn't accept the change. Without a snooze the chat comes back.
    func setSnooze(_ chatId: String, _ snooze: SavedChatSettings.Snooze?) async -> Bool {
        await record.change { $0.snoozed[chatId] = snooze }
    }

    private func waitForNextEnd() {
        nextEnd?.cancel()
        guard let next = record.value.snoozed.values.map(\.date).filter({ $0 > .now }).min() else { return }
        nextEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(next.timeIntervalSinceNow + 0.1))
            if !Task.isCancelled { self?.refresh() }
        }
    }

    private func updateAlerts() {
        let snoozed = record.value.snoozed
        let previous = alerts
        alerts = Task {
            await previous?.value
            await SnoozeAlerts.update(for: snoozed)
        }
    }

    // MARK: - Incognito

    /// What applies to chats without a choice of their own.
    var isIncognito: Bool { record.value.isIncognito }

    /// The choice made for one chat, or nil when it follows the app.
    func incognitoChoice(for chatId: String) -> Bool? { record.value.incognito[chatId] }

    func isIncognito(_ chatId: String) -> Bool { isIncognitoOnce(chatId) || (incognitoChoice(for: chatId) ?? isIncognito) }

    /// Whether only this visit to the chat is private.
    func isIncognitoOnce(_ chatId: String) -> Bool { privateVisit?.chatId == chatId }

    /// Makes the next visit to a chat private, and only that one. Call before opening it.
    func visitPrivately(_ chatId: String) { privateVisit = PrivateVisit(chatId: chatId) }

    /// Call whenever a chat opens. Going to one of its messages is still the same visit.
    func beginVisit(to chatId: String, at eventId: String?) {
        guard let visit = privateVisit else { return }
        if visit.chatId != chatId || (visit.hasBegun && eventId == nil) { privateVisit = nil } else { privateVisit?.hasBegun = true }
    }

    /// Returns false when the server didn't accept the change.
    func setIncognito(_ value: Bool) async -> Bool { await record.change { $0.isIncognito = value } }

    /// Returns false when the server didn't accept the change. Nil follows the app.
    func setIncognito(_ chatId: String, _ choice: Bool?) async -> Bool {
        guard await record.change({ $0.incognito[chatId] = choice }) else { return false }
        if isIncognitoOnce(chatId) { privateVisit = nil }
        return true
    }

    /// Whether to keep to yourself that you read a chat. Also as long as your choice isn't known, because a read receipt
    /// can't be taken back.
    func readsPrivately(_ chatId: String) async -> Bool {
        if !record.isKnown { await record.load() }
        return !record.isKnown || isIncognito(chatId)
    }
}

/// How `ChatSettings` are stored in the Matrix account. Matrix only allows whole numbers.
struct SavedChatSettings: Codable, Equatable, Sendable {
    struct Snooze: Codable, Equatable, Sendable {
        /// In milliseconds since 1970.
        var end: Int
        /// Whether to send a notification at that moment.
        var alerts: Bool

        init(until date: Date, alerts: Bool) {
            end = Int(date.timeIntervalSince1970 * 1000)
            self.alerts = alerts
        }

        var date: Date { Date(timeIntervalSince1970: TimeInterval(end) / 1000) }
    }

    var lowPriority: Set<String> = []
    var snoozed: [String: Snooze] = [:]
    var isIncognito = false
    /// Chats that don't follow `isIncognito`.
    var incognito: [String: Bool] = [:]

    init() {}

    /// Something missing or unreadable doesn't take the rest with it.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        lowPriority = (try? saved.decode(Set<String>.self, forKey: .lowPriority)) ?? []
        snoozed = (try? saved.decode([String: Snooze].self, forKey: .snoozed)) ?? [:]
        isIncognito = (try? saved.decode(Bool.self, forKey: .isIncognito)) ?? false
        incognito = (try? saved.decode([String: Bool].self, forKey: .incognito)) ?? [:]
    }
}
