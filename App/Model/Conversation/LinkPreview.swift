import Foundation

/// The title, text and picture of a web page that someone sent a link to. Comes with the message when the bridge passes it
/// on, and otherwise from the Matrix server, so that the page never sees this iPhone.
struct LinkPreview: Equatable, Sendable {
    static let key = "linkPreviews"

    let title: String?
    var summary: String?
    var picture: Media?
    var aspectRatio = 1.91

    /// From what the page says about itself, as Synapse and the bridges pass it on. Nil when that leaves nothing to show.
    init?(_ properties: [String: Any]) {
        func text(_ name: String) -> String? {
            let text = (properties[name] as? String)?.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return text?.isEmpty == false ? text : nil
        }
        title = text("og:title") ?? text("og:site_name")
        summary = text("og:description")
        let width = Self.number(properties["og:image:width"]), height = Self.number(properties["og:image:height"])
        // Anything smaller is an icon. An encrypted picture comes with a key instead of this address alone.
        if let address = text("og:image"), address.hasPrefix("mxc://"), properties["beeper:image:encryption"] == nil, (width ?? 200) >= 200 {
            picture = Media(avatarUrl: address)
            if let width, let height, height > 0 { aspectRatio = width / height }
        }
        if title == nil, picture == nil { return nil }
    }

    /// From the answer of the Matrix server.
    init?(json: String) {
        guard let properties = Self.object(json) else { return nil }
        self.init(properties)
    }

    /// The previews that came with a message, by the address as it is written there.
    static func attached(to eventJSON: String?) -> [String: LinkPreview] {
        guard let eventJSON, eventJSON.contains("com.beeper.linkpreviews"), let content = object(eventJSON)?["content"] as? [String: Any],
              let previews = content["com.beeper.linkpreviews"] as? [[String: Any]] else { return [:] }
        return previews.reduce(into: [:]) { result, properties in
            guard let address = (properties["matched_url"] ?? properties["og:url"]) as? String else { return }
            result[address] = LinkPreview(properties)
        }
    }

    private static func object(_ json: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }

    /// Pages write sizes as numbers or as text.
    private static func number(_ value: Any?) -> Double? {
        (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap(Double.init)
    }
}
