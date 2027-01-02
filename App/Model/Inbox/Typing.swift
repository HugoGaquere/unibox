import MatrixRustSDK

extension Room {
    /// The names of the people typing, as they change. Ends its subscription when no longer read.
    func typingNames() -> AsyncStream<[String]> {
        let (names, continuation) = AsyncStream.makeStream(of: [String].self)
        let (updates, listener) = AsyncStream.makeStream(of: [String].self)
        let handle = subscribeToTypingNotifications(listener: TypingListener(listener))
        let ownUserId = ownUserId()
        let task = Task {
            for await userIds in updates {
                var result: [String] = []
                for id in userIds where !Network.isBridgeBot(id, for: ownUserId) {
                    result.append((try? await memberDisplayName(userId: id)) ?? id)
                }
                continuation.yield(result)
            }
        }
        continuation.onTermination = { _ in
            handle.cancel()
            task.cancel()
        }
        return names
    }
}

private final class TypingListener: TypingNotificationsListener {
    private let continuation: AsyncStream<[String]>.Continuation
    init(_ continuation: AsyncStream<[String]>.Continuation) { self.continuation = continuation }
    func call(typingUserIds: [String]) { continuation.yield(typingUserIds) }
}
