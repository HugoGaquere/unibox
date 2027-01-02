import Foundation
import Observation

/// Something Pip keeps in the user's own Matrix account, so that it is the same after signing in again.
///
/// A change shows at once, and is taken back when the server doesn't accept it. Changes are saved one after another, each
/// on top of what the server has by then, so that two iPhones don't undo each other's work.
@MainActor
@Observable
final class AccountRecord<Value: Codable & Equatable & Sendable> {
    private(set) var value: Value
    /// False as long as neither the server nor this iPhone could tell what was saved.
    private(set) var isKnown = false
    @ObservationIgnored var onChange: () -> Void = {}

    private struct Change {
        let id = UUID()
        let apply: (inout Value) -> Void
    }

    @ObservationIgnored private let empty: Value
    @ObservationIgnored private let request: URLRequest?
    /// Remembers the latest answer, for a start without a connection.
    @ObservationIgnored private let cache: URL?
    /// What the server has, without the changes still on their way.
    @ObservationIgnored private var saved: Value
    @ObservationIgnored private var changes: [Change] = []
    @ObservationIgnored private var latest: Task<Bool, Never>?

    init(type: String, empty: Value, account: StoredSession, cache: URL?) {
        self.empty = empty
        self.cache = cache
        let server = account.homeserverUrl.hasSuffix("/") ? String(account.homeserverUrl.dropLast()) : account.homeserverUrl
        let user = account.userId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        request = URL(string: "\(server)/_matrix/client/v3/user/\(user)/account_data/\(type)").map { url in
            var request = URLRequest(url: url, timeoutInterval: 15)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("Bearer \(account.accessToken)", forHTTPHeaderField: "Authorization")
            return request
        }
        let known = cache.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
        saved = known ?? empty
        value = known ?? empty
        isKnown = known != nil
    }

    /// Asks the server. Returns false when it didn't answer.
    @discardableResult
    func load() async -> Bool {
        await next { [self] in
            guard let found = await fetch() else { return false }
            keep(found)
            return true
        }
    }

    /// Returns false when the server didn't accept the change, which is then taken back.
    @discardableResult
    func change(_ apply: @escaping (inout Value) -> Void) async -> Bool {
        let change = Change(apply: apply)
        changes.append(change)
        show()
        return await next { [self] in
            var isAccepted = false
            if var new = await fetch() {
                apply(&new)
                isAccepted = await put(new)
                changes.removeAll { $0.id == change.id }
                if isAccepted { keep(new) }
            } else {
                changes.removeAll { $0.id == change.id }
            }
            show()
            return isAccepted
        }
    }

    /// One after another.
    private func next(_ work: @escaping @MainActor () async -> Bool) async -> Bool {
        let previous = latest
        let task = Task {
            _ = await previous?.value
            return await work()
        }
        latest = task
        return await task.value
    }

    private func keep(_ value: Value) {
        if value != saved || !isKnown, let cache { try? JSONEncoder().encode(value).write(to: cache, options: .atomic) }
        saved = value
        if !isKnown { isKnown = true }
        show()
    }

    private func show() {
        let current = changes.reduce(into: saved) { value, change in change.apply(&value) }
        guard current != value else { return }
        value = current
        onChange()
    }

    /// Nil when the server didn't answer. Before the first change there is nothing to find.
    private func fetch() async -> Value? {
        guard let request, let (data, response) = try? await URLSession.shared.data(for: request) else { return nil }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return try? JSONDecoder().decode(Value.self, from: data)
        case 404: return empty
        default: return nil
        }
    }

    private func put(_ value: Value) async -> Bool {
        guard var request, let body = try? JSONEncoder().encode(value) else { return false }
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }
}
