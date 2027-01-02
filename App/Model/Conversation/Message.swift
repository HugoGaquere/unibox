import Foundation
import MatrixRustSDK

/// One message as the conversation shows it.
struct Message: Identifiable, Equatable {
    enum Content: Equatable {
        case text(AttributedString)
        case image(Media, aspectRatio: Double, caption: String?)
        case video(RemoteFile, thumbnail: Media?, aspectRatio: Double, duration: TimeInterval?, caption: String?)
        /// `waveform` holds values from 0 to 1, and may be empty.
        case voice(RemoteFile, duration: TimeInterval, waveform: [Float])
        case file(RemoteFile, size: Int?, caption: String?)
        /// Something the app can name but not open yet.
        case attachment(symbol: String, title: String)
        /// Posted by a bridge, for example when it couldn't pass a message on.
        case bridgeNotice(String)
        /// Something only the network's own app can show, such as a photo that can be viewed once.
        case unsupported(String)
        /// Something that happened in the chat, such as a new name.
        case event(String)
        case deleted
    }

    enum SendState: Equatable { case received, sending, sent, failed }

    struct Quote: Equatable {
        var eventId: String
        var author: String?
        var excerpt: String?
    }

    struct Reaction: Equatable, Identifiable {
        var key: String
        var count: Int
        var isMine: Bool
        /// Everyone who reacted, in order.
        var senderIds: [String] = []
        var id: String { key }
    }

    /// Someone whose latest read message this is.
    struct Reader: Equatable, Identifiable {
        let id: String
        /// When they read it. Not every network tells.
        var date: Date?
    }

    let id: String
    var reference: EventOrTransactionId
    var senderId: String
    var senderName: String
    var senderAvatar: Media?
    var isOwn: Bool
    var date: Date
    var content: Content
    var plainText: String
    /// The formatted version of the text, when there is one.
    var html: String?
    /// Set when this is a Reel, post or story shared from Instagram or Facebook.
    var post: SharedPost?
    /// What the bridge sent along about the first link in the text.
    var attachedPreview: LinkPreview?
    /// The people named in the text.
    var mentions: [Mention] = []
    var quote: Quote?
    var reactions: [Reaction] = []
    var isEdited = false
    var sendState: SendState = .received
    /// The others who have read up to here and not further, the first one first. WhatsApp only tells for your own messages.
    var readers: [Reader] = []
    var isEditable = false
    var canBeRepliedTo = false

    var eventId: String? {
        if case .eventId(let id) = reference { id } else { nil }
    }

    /// When someone last read your own message.
    var readAt: Date? { isOwn ? readers.compactMap(\.date).max() : nil }

    /// Names a voice message for the player and its transcript. The event's own ID stays the same when the chat is opened
    /// again, so the bubble still knows that it is playing.
    var voiceId: String { eventId ?? id }
}

extension Message {
    /// Returns nil for events a messaging app doesn't show, such as membership changes.
    init?(_ event: EventTimelineItem, id: String, ownUserId: String) {
        guard case .msgLike(let messageLike) = event.content else { return nil }
        self.id = id
        reference = event.eventOrTransactionId
        senderId = event.sender
        let profile = event.senderProfile.nameAndAvatar
        senderName = profile.name ?? event.sender
        senderAvatar = profile.avatar
        isOwn = event.isOwn
        date = Date(matrixTimestamp: event.timestamp)
        isEditable = event.isEditable
        canBeRepliedTo = event.canBeRepliedTo
        plainText = messageLike.kind.previewText

        switch messageLike.kind {
        case .message(let message):
            isEdited = message.isEdited
            switch message.msgType {
            case .image(let image):
                let media = Media(image.source)
                var ratio = 4.0 / 3
                if let width = image.info?.width, let height = image.info?.height, width > 0, height > 0 {
                    ratio = Double(width) / Double(height)
                }
                post = SharedPost(captionHTML: image.formattedCaption?.body)
                let caption = post.map(\.caption) ?? image.caption
                content = .image(media, aspectRatio: ratio, caption: caption)
                plainText = caption ?? post?.kind.title ?? "Photo"
            case .video(let video):
                var ratio = 16.0 / 9
                if let width = video.info?.width, let height = video.info?.height, width > 0, height > 0 {
                    ratio = Double(width) / Double(height)
                }
                post = SharedPost(captionHTML: video.formattedCaption?.body)
                let caption = post.map(\.caption) ?? video.caption
                content = .video(RemoteFile(media: Media(video.source), name: video.filename, mimeType: video.info?.mimetype ?? "video/mp4"),
                                 thumbnail: video.info?.thumbnailSource.map(Media.init), aspectRatio: ratio,
                                 duration: video.info?.duration, caption: caption)
                plainText = caption ?? post?.kind.title ?? "Video"
            case .audio(let audio):
                let file = RemoteFile(media: Media(audio.source), name: audio.filename, mimeType: audio.info?.mimetype ?? "audio/ogg")
                if audio.voice != nil {
                    content = .voice(file, duration: audio.audio?.duration ?? audio.info?.duration ?? 0,
                                     waveform: audio.audio?.waveform.map { min(Float($0) / 1024, 1) } ?? [])
                } else {
                    content = .file(file, size: audio.info?.size.map { Int($0) }, caption: audio.caption)
                }
            case .file(let file):
                content = .file(RemoteFile(media: Media(file.source), name: file.filename,
                                           mimeType: file.info?.mimetype ?? "application/octet-stream"),
                                size: file.info?.size.map { Int($0) }, caption: file.caption)
            case .location:
                content = .attachment(symbol: "mappin.and.ellipse", title: "Location")
            case .notice(let notice) where Network.isBridgeBot(event.sender, for: ownUserId):
                content = .bridgeNotice(message.body)
                html = notice.formatted?.body
            case .notice:
                content = Self.needsNativeApp(message.body) ? .unsupported(message.body) : .event(message.body)
            case .text(let text):
                html = text.formatted?.body
                post = SharedPost(text: message.body)
                mentions = MatrixLink.all(in: html ?? "").filter { $0.id.hasPrefix("@") }.map { link in
                    Mention(userId: link.id, name: link.text.hasPrefix("@") ? String(link.text.dropFirst()) : link.text)
                }
                content = .text(Self.linked(message.body, mentions: mentions))
                if let link = previewedLink {
                    let previews = LinkPreview.attached(to: event.lazyProvider.debugInfo().originalJson)
                    attachedPreview = previews[link.absoluteString] ?? previews.first { message.body.contains($0.key) && URL(string: $0.key) == link }?.value
                }
            default:
                content = .text(Self.linked(message.body))
            }
        case .sticker(_, let info, let source):
            content = .image(Media(source), aspectRatio: Double(info.width ?? 1) / Double(max(info.height ?? 1, 1)), caption: nil)
        case .redacted:
            content = .deleted
        case .unableToDecrypt:
            content = .attachment(symbol: "lock", title: "Waiting for this message")
        default:
            content = .attachment(symbol: "questionmark.circle", title: plainText)
        }

        if let reply = messageLike.inReplyTo {
            quote = Quote(eventId: reply.eventId())
            if case .ready(let content, let sender, let profile, _, _) = reply.event() {
                quote?.author = sender == ownUserId ? "You" : profile.nameAndAvatar.name ?? sender
                quote?.excerpt = content.previewText
            }
        }

        reactions = event.reactions.map { reaction in
            Reaction(key: reaction.key, count: reaction.senders.count,
                     isMine: reaction.senders.contains { $0.senderId == ownUserId },
                     senderIds: reaction.senders.map(\.senderId))
        }

        if event.isOwn {
            switch event.localSendState {
            case .notSentYet: sendState = .sending
            case .sendingFailed(_, let isRecoverable): sendState = isRecoverable ? .sending : .failed
            case .sent, .none: sendState = .sent
            }
        }
        // Whoever wrote a message has read it, which goes without saying.
        readers = event.readReceipts
            .filter { $0.key != ownUserId && $0.key != event.sender && !Network.isBridgeBot($0.key, for: ownUserId) }
            .map { Reader(id: $0.key, date: $0.value.timestamp.map(Date.init(matrixTimestamp:))) }
            .sorted { ($0.date ?? .distantPast, $0.id) < ($1.date ?? .distantPast, $1.id) }
    }

    /// Stands for a message of which only the ID is known.
    static func unloaded(_ eventId: String, text: String) -> Message {
        Message(id: eventId, reference: .eventId(eventId: eventId), senderId: "", senderName: "Reply", isOwn: false,
                date: .distantPast, content: .text(AttributedString(text)), plainText: text)
    }

    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Bridges describe what they can't pass on in a sentence that names the app, or says what went wrong.
    static func needsNativeApp(_ notice: String) -> Bool {
        notice.contains(#/\b(app|call|decrypt(ing)?|unsupported|unrecognized|unknown message|view once)\b/#.ignoresCase())
    }

    /// What to call something Pip can't show: the first sentence of the bridge's own text.
    static func unsupportedTitle(_ notice: String) -> String {
        let end = notice.firstRange(of: #/[.!?](\s|$)/#)?.lowerBound ?? notice.endIndex
        return String(notice[..<end])
    }

    /// Web addresses in the text.
    var links: [URL] {
        guard case .text(let text) = content else { return [] }
        return text.runs.compactMap { $0.link }.filter { $0.scheme == "https" || $0.scheme == "http" }
    }

    /// The link to show a preview of. Shared posts have a card of their own.
    var previewedLink: URL? { post == nil ? links.first : nil }

    /// The link behind a person's name, which opens their details.
    static let personScheme = "pip-person"

    static func linked(_ text: String, mentions: [Mention] = []) -> AttributedString {
        var result = AttributedString(text)
        let matches = linkDetector?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
        for match in matches {
            guard let url = match.url, let range = Range(match.range, in: text),
                  let start = AttributedString.Index(range.lowerBound, within: result),
                  let end = AttributedString.Index(range.upperBound, within: result) else { continue }
            result[start..<end].link = url
            result[start..<end].underlineStyle = .single
        }
        for (range, mention) in Mention.ranges(of: mentions, in: text) {
            guard let start = AttributedString.Index(range.lowerBound, within: result),
                  let end = AttributedString.Index(range.upperBound, within: result),
                  let id = mention.userId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { continue }
            result[start..<end].link = URL(string: "\(personScheme):\(id)")
            result[start..<end].underlineStyle = .single
            result[start..<end].inlinePresentationIntent = .stronglyEmphasized
        }
        return result
    }
}

extension ProfileDetails {
    var nameAndAvatar: (name: String?, avatar: Media?) {
        if case .ready(let name, _, let avatarUrl, _, _) = self {
            (name, avatarUrl.map(Media.init(avatarUrl:)))
        } else {
            (nil, nil)
        }
    }
}

extension String {
    /// "June" from "June Park".
    var firstWord: String { split(separator: " ").first.map(String.init) ?? self }
}

extension TimeInterval {
    /// "0:18"
    var clock: String { Duration.seconds(self).formatted(.time(pattern: .minuteSecond)) }
}

/// One row of a conversation, oldest first.
enum ConversationRow: Identifiable, Equatable {
    case day(id: String, date: Date)
    case unread(id: String, count: Int)
    /// `startsRun` and `endsRun` group neighbouring messages from the same person.
    case message(Message, startsRun: Bool, endsRun: Bool)

    var id: String {
        switch self {
        case .day(let id, _), .unread(let id, _): id
        case .message(let message, _, _): message.id
        }
    }

    var message: Message? { if case .message(let message, _, _) = self { message } else { nil } }

    enum Item: Equatable {
        case day(id: String, date: Date)
        case unread(id: String)
        case message(Message)
        case hidden
    }

    static func rows(from items: [Item]) -> [ConversationRow] {
        let visible = items.filter { $0 != .hidden }
        return visible.enumerated().compactMap { index, item in
            switch item {
            case .hidden: return nil
            case .day(let id, let date):
                // A day whose events are all hidden needs no heading.
                guard let next = visible[safe: index + 1] else { return nil }
                if case .day = next { return nil }
                // The heading also tells when the first message of the day was sent.
                if case .message(let message) = next { return .day(id: id, date: message.date) }
                return .day(id: id, date: date)
            case .unread(let id):
                let count = visible[(index + 1)...].count { if case .message(let message) = $0 { !message.isOwn } else { false } }
                return count > 0 ? .unread(id: id, count: count) : nil
            case .message(let message):
                return .message(message,
                                startsRun: !continues(from: visible[safe: index - 1], to: item),
                                endsRun: !continues(from: item, to: visible[safe: index + 1]))
            }
        }
    }

    private static func continues(from first: Item?, to second: Item?) -> Bool {
        guard case .message(let a) = first, case .message(let b) = second else { return false }
        return a.senderId == b.senderId && b.date.timeIntervalSince(a.date) < 300
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
