import SwiftUI

/// A swipe or menu button for an action on a chat.
struct ChatActionButton: View {
    let action: ChatAction
    let chat: Chat
    let inbox: Inbox
    let router: Router

    var body: some View {
        Button(action.title(for: chat), systemImage: action.symbol(for: chat)) { Task { await run() } }
    }

    private func run() async {
        switch action {
        case .snooze:
            router.snoozing = chat
        case .lowPriority, .archive:
            // The chat leaves the list, so say where it went and offer a way back.
            if await inbox.perform(action, on: chat) {
                if let title = movedTitle { router.offerUndo(title) { await inbox.move(chat, to: chat.place) } }
            } else {
                router.failure = Router.Failure(title: "Couldn't move \(chat.name)", detail: stayedText) { await run() }
            }
        case .read, .favourite, .mute:
            await inbox.perform(action, on: chat)
        }
    }

    private var movedTitle: String? {
        switch action {
        case .lowPriority: chat.isLowPriority ? "Moved to Inbox" : "Moved to Low Priority"
        case .archive where !chat.isArchived: "Archived"
        default: nil
        }
    }

    private var stayedText: String {
        switch chat.place {
        case .inbox: "The chat is still in your inbox."
        case .lowPriority: "The chat is still in Low Priority."
        case .archive: "The chat is still in Archived."
        }
    }
}

extension ChatAction {
    /// Behind a swiped row.
    var tint: Color {
        switch self {
        case .read: Theme.action
        case .favourite: .orange
        case .mute: .gray
        case .snooze: .purple
        case .lowPriority: .teal
        case .archive: .indigo
        }
    }
}
