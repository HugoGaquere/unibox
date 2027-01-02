/// What swiping a chat in the inbox does, as the user arranged it.
struct SwipeActions: Equatable, RawRepresentable {
    static let key = "swipeActions"
    static let standard = SwipeActions(right: Side(first: .read, allowsFullSwipe: true),
                                       left: Side(first: .archive, second: .mute, allowsFullSwipe: false))

    struct Side: Equatable {
        /// At the edge of the screen. A full swipe runs it.
        private(set) var first: ChatAction?
        private(set) var second: ChatAction?
        var allowsFullSwipe: Bool

        init(first: ChatAction? = nil, second: ChatAction? = nil, allowsFullSwipe: Bool) {
            self.first = first ?? second
            self.second = first == nil || first == second ? nil : second
            self.allowsFullSwipe = allowsFullSwipe
        }

        /// From the edge inwards.
        var actions: [ChatAction] { [first, second].compactMap { $0 } }

        /// Without a first action, the second one takes its place.
        mutating func set(_ slot: Slot, to action: ChatAction?) {
            self = switch slot {
            case .first: Side(first: action, second: second, allowsFullSwipe: allowsFullSwipe)
            case .second: Side(first: first, second: action, allowsFullSwipe: allowsFullSwipe)
            }
        }

        subscript(slot: Slot) -> ChatAction? { slot == .first ? first : second }
    }

    enum Slot: String { case first, second }

    var right: Side
    var left: Side

    init(right: Side, left: Side) {
        self.right = right
        self.left = left
    }

    /// Stored as one line, such as "read,none,full;archive,mute,button".
    init?(rawValue: String) {
        let sides = rawValue.split(separator: ";").compactMap { Side(stored: $0) }
        guard sides.count == 2 else { return nil }
        self.init(right: sides[0], left: sides[1])
    }

    var rawValue: String { "\(right.stored);\(left.stored)" }
}

private extension SwipeActions.Side {
    init?(stored: Substring) {
        let parts = stored.split(separator: ",").map(String.init)
        guard parts.count == 3 else { return nil }
        // An action this version doesn't know counts as none.
        self.init(first: ChatAction(rawValue: parts[0]), second: ChatAction(rawValue: parts[1]), allowsFullSwipe: parts[2] == "full")
    }

    var stored: String {
        [first?.rawValue ?? "none", second?.rawValue ?? "none", allowsFullSwipe ? "full" : "button"].joined(separator: ",")
    }
}
