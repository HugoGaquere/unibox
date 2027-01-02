import Foundation
import MatrixRustSDK
import Observation

/// Finds text in the messages saved on this iPhone, in every chat.
@MainActor
@Observable
final class MessageSearch {
    struct Hit: Identifiable, Equatable {
        var chatId: String
        var eventId: String
        var sender: String
        var isOwn: Bool
        var text: String
        var date: Date
        var id: String { eventId }
    }

    private(set) var hits: [Hit] = []
    private(set) var isSearching = false
    private(set) var hasFailed = false

    @ObservationIgnored private let service: SearchService
    @ObservationIgnored private let ownUserId: String
    @ObservationIgnored private var handle: TaskHandle?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init(client: Client, ownUserId: String) {
        service = client.searchService()
        self.ownUserId = ownUserId
    }

    /// Call again with the same text to retry.
    func search(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        hasFailed = false
        isSearching = !text.isEmpty
        if handle == nil { await observe() }
        do {
            try await service.setQuery(query: Self.query(text))
        } catch {
            // Typing the next letter replaces the search in progress.
            guard !Task.isCancelled else { return }
            hasFailed = !text.isEmpty
        }
        if !Task.isCancelled { isSearching = false }
    }

    /// Messages must contain every word, or a word that starts with it. Left to itself, the index takes punctuation for
    /// commands and accepts messages with any one of the words.
    nonisolated static func query(_ text: String) -> String {
        // It only knows ranges of words, so this asks for the word up to the same word followed by a very late letter.
        words(in: text).map { "+body:[\($0) TO \($0)\u{2FA1D}]" }.joined(separator: " ")
    }

    /// Splits text the way the index does.
    nonisolated static func words(in text: String) -> [String] {
        text.lowercased().precomposedStringWithCanonicalMapping.unicodeScalars
            .split { !$0.properties.isAlphabetic && $0.properties.numericType == nil }
            .map { String(String.UnicodeScalarView($0)) }
    }

    func loadMore() async { try? await service.paginate() }

    private func observe() async {
        let (updates, continuation) = AsyncStream.makeStream(of: [SearchServiceResultsUpdate].self)
        handle = await service.subscribeToResults(listener: ResultsListener(continuation))
        let ownUserId = ownUserId
        updatesTask = Task { [weak self] in
            for await batch in updates {
                guard let self else { return }
                var hits = self.hits
                for update in batch { hits.apply(ListChange(update, ownUserId: ownUserId)) }
                self.hits = hits
            }
        }
    }

    deinit {
        handle?.cancel()
        updatesTask?.cancel()
    }
}

private extension ListChange where Element == MessageSearch.Hit {
    init(_ update: SearchServiceResultsUpdate, ownUserId: String) {
        func hit(_ result: SearchServiceResult) -> MessageSearch.Hit {
            switch result {
            case .message(let roomId, let message):
                MessageSearch.Hit(chatId: roomId, eventId: message.eventId,
                                  sender: message.senderProfile.nameAndAvatar.name ?? message.sender,
                                  isOwn: message.sender == ownUserId, text: message.content.previewText,
                                  date: Date(matrixTimestamp: message.timestamp))
            }
        }
        switch update {
        case .append(let values): self = .append(values.map(hit))
        case .clear: self = .clear
        case .pushFront(let value): self = .pushFront(hit(value))
        case .pushBack(let value): self = .pushBack(hit(value))
        case .popFront: self = .popFront
        case .popBack: self = .popBack
        case .insert(let index, let value): self = .insert(Int(index), hit(value))
        case .set(let index, let value): self = .set(Int(index), hit(value))
        case .remove(let index): self = .remove(Int(index))
        case .truncate(let length): self = .truncate(Int(length))
        case .reset(let values): self = .reset(values.map(hit))
        }
    }
}

private final class ResultsListener: SearchServiceResultsListener {
    private let continuation: AsyncStream<[SearchServiceResultsUpdate]>.Continuation
    init(_ continuation: AsyncStream<[SearchServiceResultsUpdate]>.Continuation) { self.continuation = continuation }
    func onUpdate(updates: [SearchServiceResultsUpdate]) { continuation.yield(updates) }
}
