import Foundation
import MatrixRustSDK

/// Someone in a chat.
struct Member: Identifiable, Hashable {
    let id: String
    var name: String
    var avatar: Media?
    var isMe = false
}

extension Room {
    /// Everyone in the chat except the bridge's bot, yourself first.
    func people() async throws -> [Member] {
        let ownUserId = ownUserId()
        let iterator = try await members()
        var people: [Member] = []
        while let chunk = iterator.nextChunk(chunkSize: 200), !chunk.isEmpty {
            for member in chunk {
                guard case .join = member.membership, !member.isServiceMember, !Network.isBridgeBot(member.userId, for: ownUserId) else { continue }
                people.append(Member(id: member.userId, name: member.displayName ?? member.userId,
                                     avatar: member.avatarUrl.map(Media.init(avatarUrl:)), isMe: member.userId == ownUserId))
            }
        }
        return people.sorted { a, b in
            a.isMe == b.isMe ? a.name.localizedStandardCompare(b.name) == .orderedAscending : a.isMe
        }
    }
}

/// A person named in a message. Shown as "@Name".
struct Mention: Equatable {
    var userId: String
    var name: String
    var token: String { "@\(name)" }

    /// The names in `text` that stand for these people, in order.
    static func ranges(of mentions: [Mention], in text: String) -> [(range: Range<String.Index>, mention: Mention)] {
        // "@Anna" must not be taken for "@Ann".
        let mentions = mentions.sorted { $0.token.count > $1.token.count }
        var result: [(range: Range<String.Index>, mention: Mention)] = []
        var start = text.startIndex
        while let at = text[start...].firstIndex(of: "@") {
            let found = mentions.first { mention in
                guard text[at...].hasPrefix(mention.token) else { return false }
                let end = text.index(at, offsetBy: mention.token.count)
                return end == text.endIndex || !(text[end].isLetter || text[end].isNumber)
            }
            if let found {
                let end = text.index(at, offsetBy: found.token.count)
                result.append((at..<end, found))
                start = end
            } else {
                start = text.index(after: at)
            }
        }
        return result
    }

    /// The message as HTML, with a link for each person, which is how Matrix and the bridges recognise them.
    static func html(_ text: String, mentions: [Mention]) -> String {
        func escaped(_ part: Substring) -> String {
            String(part).replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
                .replacing("\n", with: "<br>")
        }
        var html = ""
        var start = text.startIndex
        for (range, mention) in ranges(of: mentions, in: text) {
            html += escaped(text[start..<range.lowerBound])
            html += "<a href=\"https://matrix.to/#/\(mention.userId)\">\(escaped(mention.name[...]))</a>"
            start = range.upperBound
        }
        return html + escaped(text[start...])
    }
}

/// A link to a person or a chat inside a message's HTML.
struct MatrixLink: Equatable {
    var id: String
    var text: String

    static func all(in html: some StringProtocol) -> [MatrixLink] {
        String(html).matches(of: ##/<a [^>]*href="https://matrix\.to/#/([^"?]+)[^"]*"[^>]*>(.*?)</a>/##).map { match in
            MatrixLink(id: match.1.removingPercentEncoding ?? String(match.1), text: unescaped(match.2))
        }
    }

    private static func unescaped(_ html: Substring) -> String {
        String(html).replacing("&lt;", with: "<").replacing("&gt;", with: ">").replacing("&quot;", with: "\"")
            .replacing("&#39;", with: "'").replacing("&#x27;", with: "'").replacing("&nbsp;", with: " ")
            .replacing("&amp;", with: "&")
    }
}
