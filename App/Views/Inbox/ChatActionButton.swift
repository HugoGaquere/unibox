import SwiftUI

/// A swipe or menu button for an action on a chat.
struct ChatActionButton: View {
    let action: ChatAction
    let chat: Chat
    let inbox: Inbox
    let router: Router

    var body: some View {
        Button(action.title(for: chat), systemImage: action.symbol(for: chat)) {
            Task {
                guard await inbox.perform(action, on: chat) else { return }
                // The chat leaves the list, so offer a way back.
                if action == .archive, !chat.isArchived {
                    router.offerUndo("Archived") { await inbox.setArchived(chat, false) }
                }
            }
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
        case .archive: .indigo
        }
    }
}
