import SwiftUI

/// Finds someone on one network and opens a chat with them.
struct NewChatSheet: View {
    let inbox: Inbox
    /// The network the inbox is filtered by.
    let network: Network?
    let onOpen: (Route) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search: PersonSearch?

    var body: some View {
        NavigationStack {
            Group {
                if let search {
                    PersonSearchForm(search: search, inbox: inbox, onOpen: onOpen)
                } else {
                    networkList
                }
            }
            .navigationTitle("New chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() }.tint(Theme.label) } }
            .navigationDestination(for: FoundPerson.self) { person in
                if let search { StartChatScreen(person: person, search: search, inbox: inbox, onOpen: onOpen, onCheckInbox: { dismiss() }) }
            }
        }
        .tint(Theme.action)
        .environment(\.mediaLoader, inbox.media)
        .onAppear {
            if search == nil, let network, inbox.searchableNetworks.contains(network) { search = PersonSearch(network: network, inbox: inbox) }
        }
    }

    private var networkList: some View {
        Form {
            Section {
                ForEach(inbox.searchableNetworks) { network in
                    Button { search = PersonSearch(network: network, inbox: inbox) } label: {
                        HStack {
                            Text(network.title).foregroundStyle(Theme.label)
                            Spacer()
                            Text(network == .whatsapp ? "Phone number" : "Name or username").foregroundStyle(Theme.secondary)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Choose a network")
            } footer: {
                Text("Pip sends your search to the bridge for the network you choose.").foregroundStyle(Theme.secondary)
            }
            .headerProminence(.increased)
        }
        .overlay {
            if inbox.searchableNetworks.isEmpty {
                ContentUnavailableView("No networks found", systemImage: "link",
                                       description: Text("Pip looks people up through the bridges on your server."))
            }
        }
    }
}

private struct PersonSearchForm: View {
    @Bindable var search: PersonSearch
    let inbox: Inbox
    let onOpen: (Route) -> Void

    @FocusState private var isTyping: Bool

    private var network: String { search.network.title }

    var body: some View {
        Form {
            Section {
                Picker("Network", selection: $search.network) {
                    ForEach(inbox.searchableNetworks) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .tint(Theme.secondary)
            }
            if let problem = inbox.problem(with: search.network), problem.kind == .signedOut {
                Section {
                    Button { onOpen(.network(search.network)) } label: {
                        WarningCard(title: problem.title(search.network), detail: problem.detail, opensMore: true)
                    }
                    .buttonStyle(.plain)
                    .cardRow()
                } footer: {
                    Text("Choose another network or reconnect \(network) to start a chat.").foregroundStyle(Theme.secondary)
                }
            } else {
                input
                results
            }
        }
        .overlay { if search.state == .found([]) { noMatch } }
    }

    private var input: some View {
        Section {
            if search.usesPhoneNumber {
                LabeledContent("Phone") {
                    TextField("Phone", text: $search.text, prompt: Text("+1 202 555 0143").foregroundStyle(Theme.secondary))
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        .multilineTextAlignment(.trailing)
                        .focused($isTyping)
                        .accessibilityIdentifier("person-search")
                }
                if let problem = search.inputProblem { Text(problem).font(.subheadline).foregroundStyle(Theme.destructive) }
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary).accessibilityHidden(true)
                    TextField("Name or username", text: $search.text, prompt: Text("Name or username").foregroundStyle(Theme.secondary))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .focused($isTyping)
                        .onSubmit(submit)
                        .accessibilityIdentifier("person-search")
                    if !search.text.isEmpty {
                        Button("Clear search", systemImage: "xmark") { search.text = "" }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.secondary)
                    }
                }
            }
        } footer: {
            if search.state == .idle {
                Text(search.usesPhoneNumber ? "Include the country code. Pip sends this number to your \(network) bridge."
                                            : "Search by name or username through your \(network) bridge.").foregroundStyle(Theme.secondary)
            }
        }
    }

    @ViewBuilder private var results: some View {
        switch search.state {
        case .idle:
            Button(action: submit) { PrimaryLabel(title: search.usesPhoneNumber ? "Find chat" : "Search") }
                .primaryAction()
                .disabled(search.text.trimmingCharacters(in: .whitespaces).isEmpty)
                .cardRow()
        case .searching, .opening:
            VStack(spacing: 14) {
                ProgressView()
                Text(search.state == .opening ? "Opening chat…" : "Searching \(network)…").font(.title3.bold())
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
            .cardRow()
        case .found(let people):
            if !people.isEmpty {
                Section {
                    ForEach(people) { person in
                        if let chat = search.existingChat(with: person) {
                            // Nothing to confirm: you already talk to them.
                            Button { onOpen(.chat(chat.id)) } label: { PersonRow(person: person, search: search, inbox: inbox, opensMore: true) }
                                .buttonStyle(.plain)
                        } else {
                            NavigationLink(value: person) { PersonRow(person: person, search: search, inbox: inbox) }
                        }
                    }
                } header: {
                    Text("On \(network)")
                } footer: {
                    Text(people.count == 1 ? "You'll send messages to this \(network) account." : "Choose an account to open a chat.").foregroundStyle(Theme.secondary)
                }
                .headerProminence(.increased)
            }
        case .noAnswer:
            trouble("No answer from \(network)", "Your search timed out. Try again or check the bridge chat.")
        case .failed(let text):
            trouble("\(network) couldn't search", text)
        case .unconfirmed:
            trouble("Chat not confirmed", "Check your chats before trying again.")
        }
    }

    @ViewBuilder private func trouble(_ title: String, _ detail: String) -> some View {
        WarningCard(title: title, detail: detail).cardRow()
        Section {
            Button(action: submit) { PrimaryLabel(title: "Try again") }.primaryAction().cardRow()
            if let chat = inbox.bridgeChat(for: search.network) {
                Button("Open bridge chat") { onOpen(.chat(chat.id)) }
                    .bold()
                    .foregroundStyle(Theme.action)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .cardRow()
            }
        }
    }

    private var noMatch: some View {
        ContentUnavailableView("No match found", systemImage: "magnifyingglass",
                               description: Text(search.usesPhoneNumber ? "Check the number. They may not use \(network)."
                                                                        : "Check the name or try another network."))
    }

    private func submit() {
        isTyping = false
        Task { await search.search() }
    }
}

private struct PersonRow: View {
    let person: FoundPerson
    let search: PersonSearch
    let inbox: Inbox
    var opensMore = false
    @State private var picture: Media?

    var body: some View {
        HStack(spacing: 14) {
            Avatar(name: person.name, media: picture, tint: search.network.color, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name).font(.headline).foregroundStyle(Theme.label)
                Text([Network.phoneNumber(of: person.id), search.network.title].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(Theme.secondary)
            }
            if opensMore {
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
        .task { picture = await inbox.picture(of: person.id) }
    }
}

/// A last check of who it is, before the chat is created on the network.
private struct StartChatScreen: View {
    let person: FoundPerson
    let search: PersonSearch
    let inbox: Inbox
    let onOpen: (Route) -> Void
    let onCheckInbox: () -> Void

    var body: some View {
        Form {
            Section {
                PersonRow(person: person, search: search, inbox: inbox)
                switch search.state {
                case .opening:
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Opening chat…")
                    }
                case .unconfirmed:
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Chat not confirmed").font(.headline)
                        Text("Check your chats before trying again.").font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                    Button("Check inbox", action: onCheckInbox).bold().foregroundStyle(Theme.action)
                case .failed(let text):
                    Text(text).foregroundStyle(Theme.destructive)
                    startButton("Try again")
                default:
                    startButton(search.existingChat(with: person) == nil ? "Start chat" : "Open existing chat")
                }
            } footer: {
                Text("You'll send messages to this \(search.network.title) account.").foregroundStyle(Theme.secondary)
            }
        }
        .navigationTitle("Start a chat")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startButton(_ title: String) -> some View {
        Button(title) { Task { if let id = await search.open(person) { onOpen(.chat(id)) } } }
            .foregroundStyle(Theme.action)
    }
}

private extension View {
    /// A form row that draws its own shape.
    func cardRow() -> some View {
        listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
    }
}
