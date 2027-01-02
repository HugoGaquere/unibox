import SwiftUI

/// People who wrote first and wait for you to accept, as their network holds them back.
struct RequestsScreen: View {
    let inbox: Inbox

    var body: some View {
        let requests = inbox.requests
        List {
            if !requests.isEmpty {
                Section {
                    ForEach(requests) { chat in NavigationLink(value: Route.chat(chat.id)) { ContactLabel(chat: chat) } }
                } footer: {
                    Text("Open a request to review it before accepting.").foregroundStyle(Theme.secondary)
                }
            }
            if !inbox.hiddenRequests.isEmpty {
                Section {
                    NavigationLink(value: Route.hiddenRequests) {
                        LabeledContent("Hidden in Pip") { Text("\(inbox.hiddenRequests.count)").foregroundStyle(Theme.secondary) }
                    }
                }
            }
        }
        .overlay {
            if requests.isEmpty {
                ContentUnavailableView("No message requests", systemImage: "person", description: Text("New requests will appear here."))
            }
        }
        .modifier(UndoBar())
        .navigationTitle("Message requests")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct HiddenRequestsScreen: View {
    let inbox: Inbox

    var body: some View {
        List(inbox.hiddenRequests) { chat in
            Section {
                NavigationLink(value: Route.chat(chat.id)) { ContactLabel(chat: chat) }
                Button("Move back to requests") { Task { await inbox.setArchived(chat, false) } }
                    .foregroundStyle(Theme.action)
            } footer: {
                Text("The request is still on \(chat.network.title).").foregroundStyle(Theme.secondary)
            }
        }
        .overlay { if inbox.hiddenRequests.isEmpty { ContentUnavailableView("No hidden requests", systemImage: "person") } }
        .navigationTitle("Hidden in Pip")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ContactLabel: View {
    let chat: Chat

    var body: some View {
        HStack(spacing: 14) {
            Avatar(name: chat.name, media: chat.avatar, tint: chat.network.color, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(chat.name).font(.headline).foregroundStyle(Theme.label)
                Text(chat.network.title).font(.subheadline).foregroundStyle(Theme.secondary)
            }
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Message request from \(chat.name) on \(chat.network.title). Pending")
    }
}

/// What you can do about a request, in place of the message box or above it.
struct RequestPanel: View {
    let conversation: Conversation
    let inbox: Inbox
    let onHide: () -> Void

    @Environment(Router.self) private var router

    private var network: String { conversation.chat.network.title }
    private var isHidden: Bool { inbox.chat(conversation.chat.id)?.isArchived ?? false }
    private var hasDraft: Bool { !conversation.draft.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch (conversation.acceptance, conversation.requestAnswer) {
            case (.inProgress, _):
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Accepting request…")
                }
                .frame(minHeight: 44)
            case (.failed, _):
                text("Couldn't accept request", hasDraft ? "Your reply is saved." : "It's still waiting on \(network).")
                actions { Button("Try again") { Task { await conversation.acceptRequest() } } }
            case (.pending, .button):
                text("Message request", "Accept to reply to \(conversation.chat.name). Hiding keeps the request on \(network).")
                actions { Button("Accept") { Task { await conversation.acceptRequest() } } }
            case (.pending, .reply):
                text("Replying accepts this request", "The request stays on \(network) if hidden.")
                actions { EmptyView() }
            case (.pending, .nativeAppOnly):
                text("Review on \(network)", "Pip can't accept this request.")
                actions { Button("Open in \(network)") { router.openApp(of: conversation.chat.network, contactId: conversation.chat.contactId) } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(Theme.incoming, in: .rect(cornerRadius: 20))
    }

    private func text(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).foregroundStyle(Theme.label)
            Text(detail).font(.subheadline).foregroundStyle(Theme.secondary)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    private func actions(@ViewBuilder main: () -> some View) -> some View {
        HStack {
            if isHidden {
                Button("Move back to requests") { Task { await inbox.setArchived(conversation.chat, false) } }
            } else {
                Button("Hide in Pip", action: onHide)
            }
            Spacer()
            main()
        }
        .buttonStyle(.plain)
        .font(.body.weight(.semibold))
        .foregroundStyle(Theme.action)
        .frame(minHeight: 44)
    }
}
