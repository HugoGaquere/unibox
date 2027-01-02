import Foundation
import MatrixRustSDK
import Observation

/// Copies messages to other chats, and keeps track of what arrived.
@MainActor
@Observable
final class Forwarding {
    enum Progress: Equatable { case waiting, sending, sent, failed, unconfirmed }

    /// Oldest first, which is also the order they are sent in.
    let messages: [Message]
    private(set) var progress: [String: Progress] = [:]
    private(set) var isWorking = false

    @ObservationIgnored private let source: Conversation
    @ObservationIgnored private let inbox: Inbox
    /// How many messages each chat already got, so that trying again sends none of them twice.
    @ObservationIgnored private var delivered: [String: Int] = [:]

    init(messages: [Message], source: Conversation, inbox: Inbox) {
        self.messages = messages
        self.source = source
        self.inbox = inbox
    }

    var canRetry: Bool { !isWorking && progress.values.contains(.failed) }

    /// Sends to every chat that didn't get everything yet.
    func send(to chats: [Chat]) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        let pending = chats.filter { progress[$0.id] == nil || progress[$0.id] == .failed }
        for chat in pending { progress[chat.id] = .waiting }
        let contents: [RoomMessageEventContentWithoutRelation]
        do { contents = try await source.copies(of: messages) } catch {
            for chat in pending { progress[chat.id] = .failed }
            return
        }
        for chat in pending {
            progress[chat.id] = .sending
            progress[chat.id] = await send(contents, to: chat)
        }
    }

    private func send(_ contents: [RoomMessageEventContentWithoutRelation], to chat: Chat) async -> Progress {
        guard let target = try? await inbox.openTarget(chat) else { return .failed }
        defer { target.stop() }
        for content in contents.dropFirst(delivered[chat.id] ?? 0) {
            switch await target.deliver(content) {
            case .sent: delivered[chat.id, default: 0] += 1
            case let other: return other
            }
        }
        return .sent
    }

    /// Why a chat can't take these messages, or nil when it can.
    static func problem(_ messages: [Message], rules: ChatRules) -> String? {
        for message in messages {
            switch message.content {
            case .text:
                if let limit = rules.maxTextLength, message.plainText.count > limit { return "Text is too long" }
            case .image: if !rules.canSend("m.image") { return "Can't receive photos" }
            case .video: if !rules.canSend("m.video") { return "Can't receive videos" }
            case .voice: if !rules.canSend(ChatRules.voice) { return "Can't receive voice messages" }
            case .file(let file, _, _):
                let type = file.mimeType.hasPrefix("audio/") ? "m.audio" : "m.file"
                if !rules.canSend(type) { return "Can't receive this file" }
            default: return "Can't receive this message"
            }
        }
        return nil
    }
}

extension Message {
    /// Whether the message is something Pip can send again.
    var canBeForwarded: Bool {
        guard eventId != nil else { return false }
        return switch content {
        case .text, .image, .video, .voice, .file: true
        case .attachment, .bridgeNotice, .unsupported, .event, .deleted: false
        }
    }
}

extension Inbox {
    /// Chats that messages can be forwarded to.
    var forwardTargets: [Chat] { acceptedChats.filter { !$0.isInvite && !$0.isBridgeChat } }
}
