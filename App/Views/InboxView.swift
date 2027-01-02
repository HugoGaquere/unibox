import SwiftUI

enum Route: Hashable {
    case chat(String)
    case message(chatId: String, eventId: String)
    case network(Network)
    case unread, archived, invitations
}

struct InboxView: View {
    let inbox: Inbox
    let account: MatrixAccount

    @State private var path: [Route] = []
    @State private var network: Network?
    @State private var folder = InboxSections.Folder.inbox
    @State private var search = ""
    @State private var isSearching = false
    @State private var showsSettings = false
    @State private var lastArchived: Chat?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// More unread chats than this move behind "See all", so Recent stays in reach.
    private static let unreadPreview = 4

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if isSearching { searchScreen } else { list }
            }
            .navigationTitle(isSearching ? "Search" : folder == .favourites ? "Favourites" : "Inbox")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar { toolbar }
            .searchable(text: $search, isPresented: $isSearching, prompt: "Search")
            .navigationDestination(for: Route.self, destination: destination)
        }
        .tint(Theme.action)
        .environment(\.mediaLoader, inbox.media)
        .sheet(isPresented: $showsSettings) {
            SettingsView(inbox: inbox, account: account) { chat in
                showsSettings = false
                path = [.chat(chat.id)]
            }
        }
    }

    private var list: some View {
        let sections = InboxSections(chats: inbox.chats, folder: folder, network: network)
        return List {
            if inbox.connection == .offline {
                WarningCard(title: "You're offline", detail: "Showing saved messages. New ones will arrive when you reconnect.")
                    .plainRow()
            } else {
                networkWarning
            }
            if folder == .inbox, !inbox.invites.isEmpty {
                Button { path.append(.invitations) } label: {
                    DisclosureRow(title: "Invitations (\(inbox.invites.count))")
                }
                .plainRow()
            }
            if !sections.unread.isEmpty {
                SectionTitle("Unread")
                rows(Array(sections.unread.prefix(Self.unreadPreview)))
                if sections.unread.count > Self.unreadPreview {
                    Button { path.append(.unread) } label: {
                        DisclosureRow(title: "See all \(sections.unread.count) unread chats")
                    }
                    .plainRow()
                }
            }
            if !sections.recent.isEmpty {
                SectionTitle("Recent")
                rows(sections.recent)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .overlay { emptyState(isEmpty: sections.isEmpty) }
        .overlay(alignment: .bottom) { undoBar }
        .modifier(TopBar { filterBar })
    }

    /// One warning however many networks have trouble.
    @ViewBuilder private var networkWarning: some View {
        let problems = inbox.problems
        if problems.count == 1, let (network, problem) = problems.first {
            Button { path.append(.network(network)) } label: {
                WarningCard(title: problem.title(network), detail: problem.detail, opensMore: true)
            }
            .buttonStyle(.plain)
            .plainRow()
        } else if problems.count > 1 {
            Button { showsSettings = true } label: {
                WarningCard(title: "\(problems.count) networks need attention",
                            detail: problems.map { $0.network.title }.formatted(.list(type: .and)), opensMore: true)
            }
            .buttonStyle(.plain)
            .plainRow()
        }
    }

    private var searchScreen: some View {
        SearchResults(text: search.trimmingCharacters(in: .whitespaces), chats: searchResults, network: network, inbox: inbox,
                      onOpen: { path.append($0) }, onClear: { search = "" })
            .background(Theme.canvas)
            .modifier(TopBar { filterBar })
    }

    private func rows(_ chats: [Chat]) -> some View {
        ForEach(chats) { chat in
            ChatRow(chat: chat, inbox: inbox, onArchive: { archive(chat) }) { path.append(.chat(chat.id)) }
        }
    }

    private var searchResults: [Chat] {
        inbox.chats.filter { chat in
            !chat.isInvite && !chat.isBridgeChat && (network == nil || chat.network == network)
                && (search.isEmpty || chat.name.localizedStandardContains(search.trimmingCharacters(in: .whitespaces)))
        }
    }

    @ViewBuilder private func destination(_ route: Route) -> some View {
        switch route {
        case .chat(let id):
            ConversationScreen(inbox: inbox, chatId: id) { path.append(.network($0)) }
        case .message(let chatId, let eventId):
            ConversationScreen(inbox: inbox, chatId: chatId, focusedEventId: eventId) { path.append(.network($0)) }
        case .network(let network):
            NetworkScreen(network: network, inbox: inbox) { path.append(.chat($0.id)) }
        case .unread:
            let unread = InboxSections(chats: inbox.chats, folder: folder, network: network).unread
            ChatListScreen(title: "Unread", chats: unread, empty: "No unread chats", inbox: inbox, path: $path)
        case .archived:
            let archived = InboxSections(chats: inbox.chats, folder: .archived, network: network)
            ChatListScreen(title: "Archived", chats: archived.unread + archived.recent, empty: "No archived chats",
                           inbox: inbox, path: $path)
        case .invitations:
            InvitationsScreen(inbox: inbox)
        }
    }

    // MARK: - Bars

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if inbox.connection == .connecting, inbox.hasLoaded {
                ProgressView().accessibilityLabel("Connecting")
            }
            Menu {
                Picker("Show", selection: $folder) {
                    Label("Inbox", systemImage: "tray").tag(InboxSections.Folder.inbox)
                    Label("Favourites", systemImage: "star").tag(InboxSections.Folder.favourites)
                }
                Button("Archived", systemImage: "archivebox") { path.append(.archived) }
            } label: {
                Label("Filter", systemImage: "line.3.horizontal.decrease")
            }
            Button("Settings", systemImage: "person.crop.circle") { showsSettings = true }
        }
    }

    @ViewBuilder private var filterBar: some View {
        if inbox.networks.count > 1 {
            if typeSize.isAccessibilitySize {
                Picker("Network", selection: $network) {
                    Text("All networks").tag(Network?.none)
                    ForEach(inbox.networks) { Text($0.title).tag(Network?.some($0)) }
                }
                .pickerStyle(.menu)
                .padding(.vertical, 4)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        chip("All", value: nil)
                        ForEach(inbox.networks) { chip($0.title, value: $0) }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func chip(_ title: String, value: Network?) -> some View {
        let isSelected = network == value
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { network = value }
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .foregroundStyle(isSelected ? Theme.canvas : Theme.label)
                .background(isSelected ? Theme.label : Theme.incoming, in: .capsule)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private func emptyState(isEmpty: Bool) -> some View {
        if !inbox.hasLoaded {
            if inbox.connection != .offline {
                VStack(spacing: 10) {
                    PipLogo().padding(.bottom, 10)
                    Text("Syncing chats").font(.title.bold())
                    Text("Recent chats will appear first. Older messages may take longer.")
                        .foregroundStyle(Theme.secondary)
                    ProgressView().padding(.top, 14)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 44)
            }
        } else if isEmpty {
            ContentUnavailableView {
                Label(folder == .favourites ? "No favourites" : "No chats", systemImage: folder == .favourites ? "star" : "tray")
            } description: {
                Text(folder == .favourites ? "Touch and hold a chat to add it here." : "New conversations will appear here.")
            } actions: {
                if network != nil { Button("Show all networks") { network = nil } }
            }
        }
    }

    private func archive(_ chat: Chat) {
        Task {
            await inbox.setArchived(chat, true)
            withAnimation { lastArchived = chat }
            try? await Task.sleep(for: .seconds(5))
            if lastArchived == chat { withAnimation { lastArchived = nil } }
        }
    }

    @ViewBuilder private var undoBar: some View {
        if let chat = lastArchived {
            HStack {
                Text("Archived").foregroundStyle(Theme.canvas)
                Spacer()
                Button("Undo") {
                    withAnimation { lastArchived = nil }
                    Task { await inbox.setArchived(chat, false) }
                }
                .bold()
                .foregroundStyle(Theme.canvas)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 48)
            .background(Theme.label, in: .capsule)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// Pins a bar above a list. iOS 26 blends it into the navigation bar; earlier versions need a background.
private struct TopBar<Bar: View>: ViewModifier {
    @ViewBuilder let bar: Bar

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.safeAreaBar(edge: .top) { bar }
        } else {
            content.safeAreaInset(edge: .top, spacing: 0) { bar.frame(maxWidth: .infinity).background(Theme.canvas) }
        }
    }
}

private struct SectionTitle: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.title3.bold())
            .foregroundStyle(Theme.label)
            .padding(.top, 10)
            .accessibilityAddTraits(.isHeader)
            .plainRow()
    }
}

private struct DisclosureRow: View {
    let title: String

    var body: some View {
        HStack {
            Text(title).font(.body.weight(.medium))
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).accessibilityHidden(true)
        }
        .foregroundStyle(Theme.action)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}

extension View {
    /// A list row without separator or system background.
    func plainRow() -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 4, trailing: 20))
    }
}

private struct ChatListScreen: View {
    let title: String
    let chats: [Chat]
    let empty: String
    let inbox: Inbox
    @Binding var path: [Route]

    var body: some View {
        List(chats) { chat in
            ChatRow(chat: chat, inbox: inbox, onArchive: { Task { await inbox.setArchived(chat, true) } }) {
                path.append(.chat(chat.id))
            }
        }
        .listStyle(.plain)
        .overlay { if chats.isEmpty { ContentUnavailableView(empty, systemImage: "tray") } }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct InvitationsScreen: View {
    let inbox: Inbox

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
                    Button("Accept") { Task { await inbox.accept(chat) } }.buttonStyle(.borderedProminent)
                    Button("Decline", role: .destructive) { Task { await inbox.decline(chat) } }.buttonStyle(.bordered)
                }
            }
            .padding(.vertical, 6)
        }
        .listStyle(.plain)
        .overlay { if inbox.invites.isEmpty { ContentUnavailableView("No invitations", systemImage: "envelope") } }
        .navigationTitle("Invitations")
        .navigationBarTitleDisplayMode(.inline)
    }
}
