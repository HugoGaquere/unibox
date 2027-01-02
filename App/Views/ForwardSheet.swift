import SwiftUI

extension Forwarding: Identifiable {}

/// Chooses chats, shows what goes where, then sends.
struct ForwardSheet: View {
    let forwarding: Forwarding
    let inbox: Inbox
    /// The chat the messages come from.
    let source: Chat
    /// Called once the messages are on their way.
    let onSend: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var network: Network?
    @State private var chosen: [Chat] = []
    @State private var showsReview = false

    private var chats: [Chat] {
        let name = search.trimmingCharacters(in: .whitespaces)
        return inbox.forwardTargets.filter { chat in
            chat.id != source.id && (network == nil || chat.network == network)
                && (name.isEmpty || chat.name.localizedStandardContains(name))
        }
    }

    var body: some View {
        let chats = chats
        NavigationStack {
            List {
                Section {
                    ForEach(chats) { row($0) }
                } footer: {
                    if !chats.isEmpty { Text("Only chats that can receive every selected item are available.").foregroundStyle(Theme.secondary) }
                }
            }
            .overlay {
                if chats.isEmpty {
                    ContentUnavailableView {
                        Label("No matching chats", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try another name.")
                    } actions: {
                        Button("Clear search") { (search, network) = ("", nil) }
                    }
                }
            }
            .modifier(EdgeBar(edge: .top, background: Color(.systemGroupedBackground)) {
                NetworkFilter(networks: inbox.networks, selection: $network, inset: 16)
            })
            .modifier(EdgeBar(edge: .bottom) {
                Button { showsReview = true } label: {
                    PrimaryLabel(title: chosen.isEmpty ? "Choose chats" : "Review · \(count(chosen.count, "chat"))")
                }
                .primaryAction()
                .disabled(chosen.isEmpty)
                .padding(16)
            })
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search chats")
            .navigationTitle("Forward to")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() }.tint(Theme.label) } }
            .navigationDestination(isPresented: $showsReview) {
                ForwardReview(forwarding: forwarding, chats: chosen, source: source, onSend: onSend) { dismiss() }
            }
        }
        .tint(Theme.action)
        .environment(\.mediaLoader, inbox.media)
        .interactiveDismissDisabled(forwarding.isWorking)
    }

    private func row(_ chat: Chat) -> some View {
        let problem = Forwarding.problem(forwarding.messages, rules: inbox.bridges.rules(for: chat))
        let isChosen = chosen.contains { $0.id == chat.id }
        return Button {
            if isChosen { chosen.removeAll { $0.id == chat.id } } else { chosen.append(chat) }
        } label: {
            HStack(spacing: 14) {
                ForwardTarget(chat: chat, detail: problem.map { "\(chat.network.title) · \($0)" } ?? chat.network.title)
                if problem == nil {
                    Image(systemName: isChosen ? "checkmark.circle.fill" : "circle").font(.title2)
                        .foregroundStyle(isChosen ? Theme.onAction : Theme.secondary, Theme.action)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(problem != nil)
        .opacity(problem == nil ? 1 : 0.55)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

private func count(_ number: Int, _ noun: String) -> String { "\(number) \(noun)\(number == 1 ? "" : "s")" }

private struct ForwardTarget: View {
    let chat: Chat
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Avatar(name: chat.name, media: chat.avatar, tint: chat.network.color, size: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(chat.name).font(.headline).foregroundStyle(Theme.label)
                Text(detail).font(.subheadline).foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 50)
        .accessibilityElement(children: .combine)
    }
}

private struct ForwardReview: View {
    let forwarding: Forwarding
    let chats: [Chat]
    let source: Chat
    let onSend: () -> Void
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router

    private var hasStarted: Bool { !forwarding.progress.isEmpty }

    var body: some View {
        Form {
            Section(count(forwarding.messages.count, "message")) {
                ForEach(forwarding.messages) { message in
                    HStack(spacing: 12) {
                        if case .image(let media, _, _) = message.content {
                            RemoteImage(media: media, size: 192) { Theme.incoming }
                                .frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 10))
                        } else if let symbol = message.content.symbol {
                            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.action).frame(width: 30)
                        }
                        Text(message.plainText).lineLimit(3)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .headerProminence(.increased)
            Section {
                ForEach(chats) { chat in
                    if hasStarted { result(chat) } else {
                        Button { dismiss() } label: {
                            HStack {
                                ForwardTarget(chat: chat, detail: chat.network.title)
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                                    .accessibilityHidden(true)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Changes the selection")
                    }
                }
                if forwarding.canRetry { Button("Retry failed messages", action: send) }
            } header: {
                Text(count(chats.count, "chat"))
            } footer: {
                if !hasStarted { Text(note).foregroundStyle(Theme.secondary) }
            }
            .headerProminence(.increased)
            Section {
                Button(action: hasStarted ? onDone : send) {
                    PrimaryLabel(title: hasStarted && !forwarding.isWorking ? "Done" : "Forward to \(count(chats.count, "chat"))",
                                 isBusy: forwarding.isWorking)
                }
                .primaryAction()
                .disabled(forwarding.isWorking)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .navigationTitle(hasStarted ? "Forward" : "Review")
        .navigationBarTitleDisplayMode(.inline)
        // Going back would offer chats that already have the messages.
        .navigationBarBackButtonHidden(hasStarted)
    }

    private var note: String {
        let leaves = source.network != .matrix && chats.contains { $0.network != source.network }
        return "\(leaves ? "These copies will leave \(source.network.title). " : "")The original sender may not be shown."
    }

    @ViewBuilder private func result(_ chat: Chat) -> some View {
        let progress = forwarding.progress[chat.id]
        LabeledContent {
            switch progress {
            case .sent: Text("Sent to server").foregroundStyle(Theme.secondary)
            case .failed: Text("Failed to send").foregroundStyle(Theme.destructive)
            case .unconfirmed: Text("Not confirmed").foregroundStyle(Theme.warningText)
            case .sending: ProgressView()
            case .waiting, nil: Text("Waiting")
            }
        } label: {
            Text(chat.name)
        }
        .accessibilityElement(children: .combine)
        if progress == .unconfirmed {
            VStack(alignment: .leading, spacing: 4) {
                Text("Check the chat before sending again.").font(.subheadline).foregroundStyle(Theme.secondary)
                Button("Open chat") {
                    onDone()
                    router.open(.chat(chat.id))
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private func send() {
        Task {
            await forwarding.send(to: chats)
            let failed = forwarding.progress.values.contains { $0 != .sent }
            AccessibilityNotification.Announcement(failed ? "Some messages failed to send"
                : "\(count(forwarding.messages.count, "message")) to \(count(chats.count, "chat")) sent").post()
            onSend()
        }
    }
}

private extension Message.Content {
    var symbol: String? {
        switch self {
        case .video: "video"
        case .voice: "waveform"
        case .file: "doc"
        default: nil
        }
    }
}
