import SwiftUI

struct InboxView: View {
    let inbox: Inbox
    let account: MatrixAccount

    @State private var router = Router()
    @State private var network: Network?
    @State private var folder = InboxSections.Folder.inbox
    @State private var search = ""
    @State private var isSearching = false
    @State private var showsNewChat = false
    /// True once connecting takes long enough to mention.
    @State private var isSlowToConnect = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// More unread chats than this move behind "See all", so Recent stays in reach.
    private static let unreadPreview = 4

    var body: some View {
        NavigationStack(path: $router.path) {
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
        .environment(router)
        .environment(\.mediaLoader, inbox.media)
        .sheet(isPresented: $router.showsSettings) {
            SettingsView(inbox: inbox, account: account) { router.open(.chat($0.id)) }.environment(router)
        }
        .sheet(isPresented: $showsNewChat) {
            NewChatSheet(inbox: inbox, network: network) { route in
                showsNewChat = false
                router.open(route)
            }
        }
        .alert("Can't open \(router.missingApp?.title ?? "")", isPresented: isPresent($router.missingApp)) {
            Button("OK") { router.missingApp = nil }
        } message: {
            Text("Check that \(router.missingApp?.title ?? "") is installed.")
        }
        .onChange(of: inbox.connection) { old, new in
            if old != .offline, new == .offline { AccessibilityNotification.Announcement("You're offline").post() }
        }
        .onChange(of: inbox.problems.map { $0.network }) { old, new in
            for network in old where !new.contains(network) {
                AccessibilityNotification.Announcement("\(network.title) reconnected").post()
            }
        }
        .task(id: inbox.connection) {
            isSlowToConnect = false
            guard inbox.connection == .connecting else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { isSlowToConnect = true }
        }
    }

    private var list: some View {
        let sections = InboxSections(chats: inbox.acceptedChats, folder: folder, network: network)
        return List {
            if inbox.connection == .offline {
                WarningCard(title: "You're offline", detail: "Showing saved messages. New ones will arrive when you reconnect.")
                    .plainRow()
            } else {
                if isSlowToConnect, inbox.hasLoaded {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Connecting…").font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                    .plainRow()
                }
                networkWarning
            }
            if folder == .inbox {
                let requests = inbox.requests.filter { network == nil || $0.network == network }
                if !requests.isEmpty || !inbox.hiddenRequests.isEmpty {
                    CountRow(title: "Message requests", symbol: "person", count: requests.count) { router.open(.requests) }
                }
                if !inbox.invites.isEmpty {
                    CountRow(title: "Invitations", symbol: "envelope", count: inbox.invites.count) { router.open(.invitations) }
                }
            }
            if !sections.unread.isEmpty {
                SectionTitle("Unread")
                rows(Array(sections.unread.prefix(Self.unreadPreview)))
                if sections.unread.count > Self.unreadPreview {
                    Button { router.open(.unread) } label: {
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
        .modifier(UndoBar())
        .modifier(EdgeBar(edge: .top, background: Theme.canvas) {
            VStack(spacing: 4) {
                filterBar
                MiniPlayer { router.open($0) }.padding(.horizontal, 16).padding(.bottom, 6)
            }
        })
    }

    /// One warning however many networks have trouble.
    @ViewBuilder private var networkWarning: some View {
        let problems = inbox.problems
        if problems.count == 1, let (network, problem) = problems.first {
            Button { router.open(.network(network)) } label: {
                WarningCard(title: problem.title(network), detail: problem.detail, opensMore: true)
            }
            .buttonStyle(.plain)
            .plainRow()
        } else if problems.count > 1 {
            Button { router.showsSettings = true } label: {
                WarningCard(title: "\(problems.count) networks need attention",
                            detail: problems.map { $0.network.title }.formatted(.list(type: .and)), opensMore: true)
            }
            .buttonStyle(.plain)
            .plainRow()
        }
    }

    private var searchScreen: some View {
        SearchResults(text: search.trimmingCharacters(in: .whitespaces), chats: searchResults, network: network, inbox: inbox,
                      onOpen: { router.open($0) }, onClear: { search = "" })
            .background(Theme.canvas)
            .modifier(EdgeBar(edge: .top, background: Theme.canvas) { filterBar })
    }

    private func rows(_ chats: [Chat]) -> some View {
        ForEach(chats) { chat in
            ChatRow(chat: chat, inbox: inbox, onArchive: { archive(chat) }) { router.open(.chat(chat.id)) }
        }
    }

    private var searchResults: [Chat] {
        inbox.acceptedChats.filter { chat in
            !chat.isInvite && !chat.isBridgeChat && (network == nil || chat.network == network)
                && (search.isEmpty || chat.name.localizedStandardContains(search.trimmingCharacters(in: .whitespaces)))
        }
    }

    @ViewBuilder private func destination(_ route: Route) -> some View {
        switch route {
        case .chat(let id):
            ConversationScreen(inbox: inbox, chatId: id)
        case .message(let chatId, let eventId):
            ConversationScreen(inbox: inbox, chatId: chatId, focusedEventId: eventId)
        case .details(let chatId):
            ChatDetailsScreen(inbox: inbox, chatId: chatId)
        case .mute(let chatId):
            MuteScreen(inbox: inbox, chatId: chatId)
        case .members(let chatId):
            MembersScreen(inbox: inbox, chatId: chatId)
        case .member(let person, let chatId):
            MemberScreen(inbox: inbox, person: person, chatId: chatId)
        case .sharedMedia(let chatId):
            SharedMediaScreen(inbox: inbox, chatId: chatId)
        case .network(let network):
            NetworkScreen(network: network, inbox: inbox) { router.open(.chat($0.id)) }
        case .unread:
            let unread = InboxSections(chats: inbox.acceptedChats, folder: folder, network: network).unread
            ChatListScreen(title: "Unread", chats: unread, empty: "No unread chats", inbox: inbox)
        case .archived:
            let archived = InboxSections(chats: inbox.acceptedChats, folder: .archived, network: network)
            ChatListScreen(title: "Archived", chats: archived.unread + archived.recent, empty: "No archived chats",
                           inbox: inbox)
        case .invitations:
            InvitationsScreen(inbox: inbox)
        case .requests:
            RequestsScreen(inbox: inbox)
        case .hiddenRequests:
            HiddenRequestsScreen(inbox: inbox)
        }
    }

    // MARK: - Bars

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Picker("Show", selection: $folder) {
                    Label("Inbox", systemImage: "tray").tag(InboxSections.Folder.inbox)
                    Label("Favourites", systemImage: "star").tag(InboxSections.Folder.favourites)
                }
                Button("Archived", systemImage: "archivebox") { router.open(.archived) }
            } label: {
                Label("Filter", systemImage: "line.3.horizontal.decrease")
            }
            .tint(Theme.label)
        }
        if #available(iOS 26, *) {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { router.showsSettings = true } label: {
                if let me = inbox.me, me.avatar != nil {
                    Avatar(name: me.name, media: me.avatar, size: 32)
                } else {
                    Image(systemName: "person.crop.circle")
                }
            }
            .tint(Theme.label)
            .accessibilityLabel("Settings")
        }
        if #available(iOS 26, *) {
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
            if !isSearching {
                ToolbarSpacer(.fixed, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) { newChatButton.buttonStyle(.glassProminent) }
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) { newChatButton }
        }
    }

    private var newChatButton: some View {
        Button("New chat", systemImage: "square.and.pencil") { showsNewChat = true }.tint(Theme.action)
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
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { network = value }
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
            guard await inbox.setArchived(chat, true) else { return }
            router.offerUndo("Archived") { await inbox.setArchived(chat, false) }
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

/// A way to chats that wait outside the lists.
private struct CountRow: View {
    let title: String
    let symbol: String
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Theme.action).frame(width: 24).accessibilityHidden(true)
                Text(title).foregroundStyle(Theme.label)
                Spacer()
                if count > 0 { Text("\(count)").foregroundStyle(Theme.secondary) }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .plainRow()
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
    @Environment(Router.self) private var router

    var body: some View {
        List(chats) { chat in
            ChatRow(chat: chat, inbox: inbox, onArchive: { Task { await inbox.setArchived(chat, true) } }) {
                router.open(.chat(chat.id))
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
