import Foundation
import Observation

/// What is being written in a chat: the text, the people it names, and the message it answers or changes.
@MainActor
@Observable
final class MessageDraft {
    enum Mode: Equatable {
        case new
        case reply(Message)
        case edit(Message)

        var isEdit: Bool { if case .edit = self { true } else { false } }
        /// What the message box is about, whatever becomes known of that message meanwhile.
        var target: String? {
            switch self {
            case .new: nil
            case .reply(let message): "reply \(message.eventId ?? message.id)"
            case .edit(let message): "edit \(message.id)"
            }
        }
    }

    /// A draft on its way out.
    struct Content {
        var text: String
        var mentions: [Mention]
        var mode: Mode
    }

    var text = ""
    /// People named in the text.
    private(set) var mentions: [Mention] = []
    private(set) var mode = Mode.new
    /// What the message box held before an edit started.
    @ObservationIgnored private var beforeEdit: (text: String, mentions: [Mention], mode: Mode) = ("", [], .new)

    private var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isBlank: Bool { trimmedText.isEmpty }
    /// What to keep for later. An unfinished edit isn't.
    var textToSave: String { mode.isEdit ? beforeEdit.text : text }

    /// The message to remember as being answered.
    var replyToSave: String? {
        if case .reply(let message) = mode.isEdit ? beforeEdit.mode : mode { message.eventId } else { nil }
    }

    func reply(to message: Message) {
        endEdit()
        mode = .reply(message)
    }

    func edit(_ message: Message) {
        if !mode.isEdit { beforeEdit = (text, mentions, mode) }
        mode = .edit(message)
        mentions = message.mentions
        text = message.plainText
    }

    /// What the answered message says, once that is known. Nothing happens when the reply is over by then.
    func fillReply(with message: Message) {
        func filled(_ mode: Mode) -> Mode {
            if case .reply(let current) = mode, current.eventId == message.eventId { .reply(message) } else { mode }
        }
        mode = filled(mode)
        beforeEdit.mode = filled(beforeEdit.mode)
    }

    /// Stops replying, or brings back what was there before an edit.
    func cancelMode() {
        if mode.isEdit { endEdit() } else { mode = .new }
    }

    private func endEdit() {
        if mode.isEdit { (text, mentions, mode) = beforeEdit }
    }

    /// Empties the message box, and returns what was in it.
    func take() -> Content {
        let content = Content(text: trimmedText, mentions: mentions, mode: mode)
        if !mode.isEdit { (text, mentions) = ("", []) }
        cancelMode()
        return content
    }

    /// Never lose what was typed: call when it couldn't be sent.
    func putBack(_ content: Content) {
        (text, mentions, mode) = (content.text, content.mentions, content.mode)
    }

    /// Something else, such as a photo, went out as the reply.
    func finishReply() { mode = .new }

    // MARK: - Mentions

    /// What follows an "@" at the end of the text. Nil when no name is being typed.
    var mentionQuery: String? {
        text.firstMatch(of: #/(?:^|\s)@([^\s@]*)$/#).map { String($0.1) }
    }

    func insertMention(_ person: Member) {
        guard let query = mentionQuery else { return }
        let mention = Mention(userId: person.id, name: person.name)
        text.removeLast(query.count + 1)
        text += mention.token + " "
        if !mentions.contains(mention) { mentions.append(mention) }
    }

    /// Call after each change of the text. Deleting the last letter of a name deletes the whole name.
    func removeBrokenMentions(before old: String) {
        guard !mentions.isEmpty else { return }
        let kept = Mention.ranges(of: mentions, in: text).map(\.mention)
        for mention in mentions where !kept.contains(mention) {
            mentions.removeAll { $0 == mention }
            if old.count == text.count + 1, let range = Mention.ranges(of: [mention], in: old).last?.range {
                let shortened = old.replacingCharacters(in: range, with: mention.token.dropLast())
                if shortened == text { text = old.replacingCharacters(in: range, with: "") }
            }
        }
    }
}
