import Foundation

/// The five reactions within easy reach, as the user arranged them.
struct QuickReactions: Equatable, RawRepresentable {
    static let key = "quickReactions"
    static let doubleTapKey = "doubleTapToReact"
    static let standard = QuickReactions(favourites: ["❤️", "👍", "😂", "😮", "😢"], doubleTap: "❤️")
    static let suggestions = ["🔥", "🎉", "🙌", "😄", "👀", "✨", "💙", "👏", "🙏", "😍", "💯", "🤔"]

    private(set) var favourites: [String]
    /// What a double tap adds.
    var doubleTap: String

    init(favourites: [String], doubleTap: String) {
        self.favourites = favourites
        self.doubleTap = doubleTap
    }

    /// Stored as one line: the double-tap reaction, then the favourites.
    init?(rawValue: String) {
        let parts = rawValue.split(separator: " ").map(String.init)
        guard parts.count == 6, parts.allSatisfy(\.isOneEmoji) else { return nil }
        self.init(favourites: Array(parts.dropFirst()), doubleTap: parts[0])
    }

    var rawValue: String { ([doubleTap] + favourites).joined(separator: " ") }

    /// Puts an emoji in a place. One that is already a favourite changes places instead of appearing twice.
    mutating func replace(at index: Int, with emoji: String) {
        guard favourites.indices.contains(index) else { return }
        if let other = favourites.firstIndex(of: emoji) { favourites.swapAt(index, other) } else { favourites[index] = emoji }
    }

    mutating func move(_ emoji: String, to index: Int) {
        guard let old = favourites.firstIndex(of: emoji), favourites.indices.contains(index) else { return }
        favourites.insert(favourites.remove(at: old), at: index)
    }
}

extension String {
    /// True for a single emoji, including those made of several parts, such as flags and families.
    var isOneEmoji: Bool {
        guard count == 1, let character = first, let scalar = character.unicodeScalars.first else { return false }
        return scalar.properties.isEmojiPresentation
            || (scalar.properties.isEmoji && character.unicodeScalars.contains { $0.value == 0xFE0F || $0.value == 0x20E3 })
            || (scalar.properties.isEmojiModifierBase && character.unicodeScalars.count > 1)
    }
}
