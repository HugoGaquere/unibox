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

/// Chats that stay out of the inbox until someone names or answers you.
struct LowPriorityScreen: View {
    let inbox: Inbox
    @State private var network: Network?

    var body: some View {
        let chats = InboxSections(chats: inbox.acceptedChats, folder: .lowPriority, network: network).recent
        List {
            if !chats.isEmpty {
                SectionTitle("Recent")
                ForEach(chats) { ChatRow(chat: $0, inbox: inbox) }
                Text("Mentions and direct replies also appear in Unread until you read them.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                    .padding(.top, 8)
                    .plainRow()
            }
        }
        .listStyle(.plain)
        .overlay {
            if chats.isEmpty {
                ContentUnavailableView {
                    Label("No low priority chats", systemImage: "tray.and.arrow.down")
                } description: {
                    Text("Touch and hold a chat to move it here.")
                } actions: {
                    if network != nil { Button("Show all networks") { network = nil } }
                }
            }
        }
        .modifier(UndoBar())
        .modifier(EdgeBar(edge: .top, background: Theme.canvas) { NetworkFilter(networks: inbox.networks, selection: $network) })
        .navigationTitle("Low Priority")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Chats that are away until a chosen time.
struct SnoozedScreen: View {
    let inbox: Inbox
    @Environment(Router.self) private var router

    var body: some View {
        let chats = inbox.snoozedChats
        List(chats) { chat in
            Menu {
                Button("Change time", systemImage: "clock") { router.snoozing = chat }
                Button("End snooze", systemImage: "tray.and.arrow.up") { end(chat) }
            } label: {
                row(chat)
            }
            .tint(Theme.label)
            .accessibilityLabel("\(chat.name) snoozed until \(chat.snoozedUntil?.dayAtTime() ?? ""), \(chat.network.title)")
        }
        .listStyle(.insetGrouped)
        .overlay {
            if chats.isEmpty {
                ContentUnavailableView("No snoozed chats", systemImage: "clock", description: Text("Touch and hold a chat to snooze it."))
            }
        }
        .modifier(UndoBar())
        .navigationTitle("Snoozed")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ chat: Chat) -> some View {
        HStack(spacing: 12) {
            Avatar(name: chat.name, media: chat.avatar, tint: chat.network.color, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(chat.name).font(.headline).foregroundStyle(Theme.label)
                Text("\(chat.snoozedUntil?.dayAtTime() ?? "") · \(chat.network.title)").font(.subheadline).foregroundStyle(Theme.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "ellipsis").foregroundStyle(Theme.action).accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }

    private func end(_ chat: Chat) {
        let snooze = inbox.settings.snooze(of: chat.id)
        Task {
            if await inbox.snooze(chat, until: nil) {
                router.offerUndo("Snooze ended") { await inbox.snooze(chat, until: snooze?.date, alerts: snooze?.alerts ?? false) }
            } else {
                router.failure = Router.Failure(title: "Couldn't end the snooze", detail: "\(chat.name) is still snoozed.") { end(chat) }
            }
        }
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
