import Foundation

/// A Reel, post or story that someone shared from Instagram or Facebook. The bridges pass it on as a video when they can
/// get it, and otherwise as a picture or just a link, with the address in the caption.
struct SharedPost: Equatable {
    enum Kind: Equatable {
        case reel, post, story

        var title: String {
            switch self {
            case .reel: "Reel"
            case .post: "Post"
            case .story: "Story"
            }
        }

        var symbol: String {
            switch self {
            case .reel: "play.rectangle"
            case .post: "square.text.square"
            case .story: "circle.dashed"
            }
        }
    }

    let kind: Kind
    let url: URL
    /// What the bridge wrote with it, without the address.
    var caption: String?

    /// The app that can show it.
    var appName: String { Self.site(of: url) ?? "Instagram" }

    /// From the formatted caption of a picture or video. A link the sender typed doesn't count.
    init?(captionHTML html: String?) {
        guard let html, html.contains("instagram.com") || html.contains("facebook.com") else { return nil }
        let links = html.matches(of: #/<a [^>]*href="([^"]+)"/#).lazy.compactMap { URL(string: String($0.1).htmlUnescaped) }
        guard let found = links.compactMap({ url in Self.kind(of: url).map { (kind: $0, url: url) } }).first else { return nil }
        kind = found.kind
        url = found.url
        let text = html.replacing(#/<br\s*/?>|</?(p|div|blockquote|li)[^>]*>/#, with: "\n").replacing(#/<[^>]*>/#, with: "").htmlUnescaped
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        let caption = lines.filter { !$0.isEmpty && !Self.isAddress($0) }.joined(separator: "\n")
        self.caption = caption.isEmpty ? nil : caption
    }

    /// From a message that is nothing but the address.
    init?(text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("https://"), !text.contains(where: \.isWhitespace),
              let url = URL(string: text), let kind = Self.kind(of: url) else { return nil }
        self.kind = kind
        self.url = url
    }

    private static func isAddress(_ line: String) -> Bool {
        !line.contains(" ") && URL(string: line.hasPrefix("http") ? line : "https://\(line)").flatMap(site) != nil
    }

    private static func site(of url: URL) -> String? {
        guard url.scheme == "https" || url.scheme == "http", let host = url.host()?.lowercased() else { return nil }
        for (domain, name) in [("instagram.com", "Instagram"), ("facebook.com", "Facebook")] where host == domain || host.hasSuffix(".\(domain)") {
            return name
        }
        return nil
    }

    /// Such as /reel/abc, /someone/reel/abc or /share/r/abc.
    private static func kind(of url: URL) -> Kind? {
        guard site(of: url) != nil else { return nil }
        let path = url.pathComponents.filter { $0 != "/" }
        for (part, next) in zip(path, path.dropFirst()).prefix(2) {
            switch part {
            case "reel", "reels": return .reel
            case "p", "tv": return .post
            case "stories": return .story
            case "share" where path.count > 2: return ["r", "v", "reel"].contains(next) ? .reel : .post
            default: continue
            }
        }
        return nil
    }
}

extension String {
    /// Text from HTML, with its characters as they are.
    var htmlUnescaped: String {
        replacing("&lt;", with: "<").replacing("&gt;", with: ">").replacing("&quot;", with: "\"").replacing("&#34;", with: "\"")
            .replacing("&#39;", with: "'").replacing("&#x27;", with: "'").replacing("&nbsp;", with: " ")
            .replacing("&amp;", with: "&")
    }
}
