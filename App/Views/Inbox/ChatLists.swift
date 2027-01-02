import SwiftUI

/// A part of the inbox on a screen of its own, such as the archive.
struct ChatListScreen: View {
    let title: String
    let chats: [Chat]
    let empty: String
    let inbox: Inbox

    var body: some View {
        List(chats) { ChatRow(chat: $0, inbox: inbox) }
        .listStyle(.plain)
        .overlay { if chats.isEmpty { ContentUnavailableView(empty, systemImage: "tray") } }
        .modifier(UndoBar())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct InvitationsScreen: View {
    let inbox: Inbox
    @Environment(Router.self) private var router
    @State private var declining: Chat?

    var body: some View {
        List(inbox.invites) { chat in
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Avatar(name: chat.name, media: chat.avatar, tint: chat.network.color, size: 44)
                    VStack(alignment: .leading) {
                        Text(chat.name).font(.headline)
                        Text(chat.network.title).font(.subheadline).foregroundStyle(chat.network.color)
                    }
                }
                HStack {
                    Button("Accept") { accept(chat) }.buttonStyle(.borderedProminent).foregroundStyle(Theme.onAction)
                    Button("Decline", role: .destructive) { declining = chat }.buttonStyle(.bordered)
                }
            }
            .padding(.vertical, 6)
        }
        .listStyle(.plain)
        .overlay { if inbox.invites.isEmpty { ContentUnavailableView("No invitations", systemImage: "envelope") } }
        .confirmationDialog("Decline this invitation?", isPresented: isPresent($declining), titleVisibility: .visible, presenting: declining) { chat in
            Button("Decline", role: .destructive) { Task { await inbox.decline(chat) } }
        } message: { chat in
            Text("You won't join \(chat.name) unless you're invited again.")
        }
        .navigationTitle("Invitations")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func accept(_ chat: Chat) {
        Task {
            await inbox.accept(chat)
            if await inbox.waitForChat(chat.id) { router.open(.chat(chat.id)) }
        }
    }
}
