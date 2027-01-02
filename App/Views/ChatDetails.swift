import SwiftUI

/// About one chat: its settings in Pip, the people in it and the network it comes from.
struct ChatDetailsScreen: View {
    let inbox: Inbox
    let chatId: String

    @Environment(Router.self) private var router
    @State private var people = Conversation.People.loading
    /// What the switch shows while the server hasn't answered yet.
    @State private var pendingFavourite: Bool?
    @State private var couldNotSave = false

    private static let previewCount = 3

    var body: some View {
        List {
            if let chat = inbox.chat(chatId) {
                DetailsHeader(name: chat.name, media: chat.avatar, network: chat.network, subtitle: subtitle(chat))
                settings(chat)
                if !chat.isDirect { members(chat) }
                if chat.network != .matrix { network(chat) }
            }
        }
        .navigationTitle("Chat details")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func subtitle(_ chat: Chat) -> String {
        guard let number = chat.contactId.flatMap(Network.phoneNumber) else { return chat.subtitle }
        return "\(chat.network.title) · \(number)"
    }

    private func settings(_ chat: Chat) -> some View {
        Section {
            Toggle(isOn: Binding { pendingFavourite ?? chat.isFavourite } set: { setFavourite(chat, $0) }) {
                Label("Favourite", systemImage: "star.fill")
            }
            .tint(.green)
            if couldNotSave {
                Text("Couldn't save favourite. Try again.").font(.subheadline).foregroundStyle(Theme.destructive)
            }
            NavigationLink(value: Route.mute(chatId: chat.id)) {
                LabeledContent { Text(chat.isMuted ? "Until turned off" : "Off").foregroundStyle(Theme.secondary) } label: { Label("Mute", systemImage: "bell.slash") }
            }
            if !inbox.bridges.requests.contains(chat.id) {
                NavigationLink(value: Route.sharedMedia(chatId: chat.id)) { Label("Shared media", systemImage: "photo") }
            }
        } footer: {
            if chat.network != .matrix { Text("Favourites, mute and archive apply in Pip only.").foregroundStyle(Theme.secondary) }
        }
    }

    private func setFavourite(_ chat: Chat, _ value: Bool) {
        pendingFavourite = value
        couldNotSave = false
        Task {
            couldNotSave = await !inbox.setFavourite(chat, value)
            pendingFavourite = nil
        }
    }

    private func members(_ chat: Chat) -> some View {
        Section("Members") {
            switch people {
            case .loading:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Loading members…")
                }
            case .failed:
                MembersFailed { Task { await load() } }
            case .loaded(let people):
                ForEach(people.prefix(Self.previewCount)) { MemberLink(person: $0, chat: chat) }
                if people.count > Self.previewCount {
                    NavigationLink(value: Route.members(chatId: chat.id)) {
                        Text("See all \(people.count)").foregroundStyle(Theme.action)
                    }
                }
            }
        }
        .headerProminence(.increased)
    }

    private func network(_ chat: Chat) -> some View {
        Section {
            NavigationLink(value: Route.network(chat.network)) {
                LabeledContent { Text(chat.network.title).foregroundStyle(Theme.secondary) } label: { Label("Network", systemImage: "link") }
            }
            Button("Open in \(chat.network.title)") { router.openApp(of: chat.network, contactId: chat.contactId) }
                .foregroundStyle(Theme.action)
        } footer: {
            Text("The bridge on your Matrix server decrypts messages to relay them to \(chat.network.title).").foregroundStyle(Theme.secondary)
        }
    }

    private func load() async {
        if case .loaded = people {} else { people = .loading }
        do { people = .loaded(try await inbox.people(in: chatId)) } catch { people = .failed }
    }
}

/// The picture and name at the top of a details screen.
private struct DetailsHeader: View {
    let name: String
    let media: Media?
    let network: Network
    let subtitle: String

    var body: some View {
        VStack(spacing: 6) {
            Avatar(name: name, media: media, tint: network.color, size: 88).padding(.bottom, 6)
            Text(name).font(.title2.bold()).foregroundStyle(Theme.label)
            Text(subtitle).font(.subheadline).foregroundStyle(network.color)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct MembersFailed: View {
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Couldn't load members").font(.headline)
            Text("Check your connection.").font(.subheadline).foregroundStyle(Theme.secondary)
            Button("Try again", action: onRetry).buttonStyle(.plain).bold().foregroundStyle(Theme.action).frame(minHeight: 44)
        }
    }
}

/// Opens someone's details, or your account when it is you.
private struct MemberLink: View {
    let person: Member
    let chat: Chat
    @Environment(Router.self) private var router

    var body: some View {
        Button {
            if person.isMe { router.showsSettings = true } else { router.open(.member(person, chatId: chat.id)) }
        } label: {
            HStack(spacing: 14) {
                Avatar(name: person.name, media: person.avatar, tint: chat.network.color, size: 42)
                VStack(alignment: .leading, spacing: 1) {
                    Text(person.name).font(.headline).foregroundStyle(Theme.label)
                    if person.isMe { Text("You").font(.subheadline).foregroundStyle(Theme.secondary) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 56 }
    }
}

struct MembersScreen: View {
    let inbox: Inbox
    let chatId: String

    @State private var people = Conversation.People.loading
    @State private var search = ""

    private var matches: [Member] {
        guard case .loaded(let people) = people else { return [] }
        return search.isEmpty ? people : people.filter { $0.name.localizedStandardContains(search) }
    }

    var body: some View {
        List {
            if case .failed = people { MembersFailed { Task { await load() } } }
            if let chat = inbox.chat(chatId) { ForEach(matches) { MemberLink(person: $0, chat: chat) } }
        }
        .overlay {
            switch people {
            case .loading:
                ProgressView("Loading members…")
            case .loaded where matches.isEmpty:
                ContentUnavailableView {
                    Label("No matching members", systemImage: "magnifyingglass")
                } description: {
                    Text("Try another name.")
                } actions: {
                    Button("Clear search") { search = "" }
                }
            default:
                EmptyView()
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search members")
        .navigationTitle("Members")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        do { people = .loaded(try await inbox.people(in: chatId)) } catch { people = .failed }
    }
}

struct MemberScreen: View {
    let inbox: Inbox
    let person: Member
    let chatId: String

    @Environment(Router.self) private var router
    @State private var search: PersonSearch?

    var body: some View {
        List {
            if let chat = inbox.chat(chatId) {
                DetailsHeader(name: person.name, media: person.avatar, network: chat.network,
                              subtitle: "\(chat.network.title) · \(Network.phoneNumber(of: person.id) ?? chat.name)")
                if chat.network != .matrix {
                    Section {
                        if canMessage(on: chat.network) {
                            Button { message(on: chat.network) } label: {
                                HStack {
                                    Text("Message \(person.name.firstWord)")
                                    if search?.state == .opening {
                                        Spacer()
                                        ProgressView()
                                    }
                                }
                            }
                            .disabled(search?.state == .opening)
                        }
                        Button("Open in \(chat.network.title)") { router.openApp(of: chat.network, contactId: person.id) }
                    } footer: {
                        if let failure { Text(failure).foregroundStyle(Theme.destructive) }
                    }
                    .foregroundStyle(Theme.action)
                }
            }
        }
        .navigationTitle("Member")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var failure: String? {
        switch search?.state {
        case .failed(let text): text
        case .unconfirmed: "The chat wasn't confirmed. Check your chats before trying again."
        default: nil
        }
    }

    private func canMessage(on network: Network) -> Bool {
        inbox.directChat(with: person.id) != nil || inbox.searchableNetworks.contains(network)
    }

    private func message(on network: Network) {
        let search = PersonSearch(network: network, inbox: inbox)
        self.search = search
        Task {
            if let id = await search.open(FoundPerson(id: person.id, name: person.name)) { router.open(.chat(id)) }
        }
    }
}

struct MuteScreen: View {
    let inbox: Inbox
    let chatId: String

    @State private var pending: Bool?
    @State private var couldNotSave = false

    var body: some View {
        List {
            if let chat = inbox.chat(chatId) {
                Section {
                    choice("Off", false, chat)
                    choice("Until turned off", true, chat)
                    if couldNotSave {
                        Text("Couldn't save changes. Try again.").font(.subheadline).foregroundStyle(Theme.destructive)
                    }
                } footer: {
                    Text("Muted chats stay in Recent with a grey dot for unread messages.").foregroundStyle(Theme.secondary)
                }
            }
        }
        .navigationTitle("Mute")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func choice(_ title: String, _ value: Bool, _ chat: Chat) -> some View {
        let isSelected = (pending ?? chat.isMuted) == value
        return Button {
            guard !isSelected else { return }
            pending = value
            couldNotSave = false
            Task {
                couldNotSave = await !inbox.setMuted(chat, value)
                pending = nil
            }
        } label: {
            HStack {
                Text(title).foregroundStyle(isSelected ? Theme.action : Theme.label)
                Spacer()
                if isSelected { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.action).accessibilityHidden(true) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
