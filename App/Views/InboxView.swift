import SwiftUI

struct InboxView: View {
    let inbox: Inbox
    let account: MatrixAccount

    @State private var filter: Network?
    @State private var search = ""
    @State private var showsAccount = false

    private var visibleChats: [Chat] {
        inbox.chats.filter { chat in
            (filter == nil || chat.network == filter)
                && (search.isEmpty || chat.name.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(visibleChats) { chat in
                    ChatRow(chat: chat)
                        .onAppear { if chat.id == inbox.chats.last?.id { inbox.loadMore() } }
                }
            }
            .listStyle(.plain)
            .overlay { emptyState }
            .safeAreaInset(edge: .top, spacing: 0) {
                FilterBar(networks: inbox.networks, selection: $filter)
            }
            .searchable(text: $search, prompt: "Search chats")
            .navigationTitle("Inbox")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    switch inbox.connection {
                    case .connecting: ProgressView()
                    case .offline: Image(systemName: "wifi.slash").accessibilityLabel("Offline")
                    case .online: EmptyView()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Account", systemImage: "person.crop.circle") { showsAccount = true }
                }
            }
            .sheet(isPresented: $showsAccount) { AccountView(account: account) }
        }
    }

    @ViewBuilder private var emptyState: some View {
        if visibleChats.isEmpty {
            if !search.isEmpty {
                ContentUnavailableView.search(text: search)
            } else if !inbox.hasLoaded {
                ProgressView("Loading chats")
            }
        }
    }
}

private struct FilterBar: View {
    let networks: [Network]
    @Binding var selection: Network?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip("All", color: .accentColor, value: nil)
                ForEach(networks) { chip($0.title, color: $0.color, value: $0) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .background(.bar)
    }

    private func chip(_ title: String, color: Color, value: Network?) -> some View {
        let isSelected = selection == value
        return Button { selection = value } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(isSelected ? color : Color(.secondarySystemFill), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ChatRow: View {
    let chat: Chat

    var body: some View {
        HStack(spacing: 12) {
            Text(initials)
                .font(.headline)
                .foregroundStyle(chat.network.color)
                .frame(width: 48, height: 48)
                .background(chat.network.color.opacity(0.15), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(chat.name)
                        .font(.body.weight(chat.isUnread ? .semibold : .regular))
                        .lineLimit(1)
                    Spacer()
                    if let date = chat.date {
                        Text(date, format: dateFormat(date)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(chat.preview).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    if chat.isUnread {
                        Text(chat.unreadCount > 0 ? "\(chat.unreadCount)" : " ")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.accentColor, in: .capsule)
                            .accessibilityLabel("\(chat.unreadCount) unread")
                    }
                }
                Text(chat.network.title).font(.caption2).foregroundStyle(chat.network.color)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var initials: String {
        let letters = chat.name.split(separator: " ").prefix(2).compactMap(\.first)
        return String(letters).uppercased()
    }

    private func dateFormat(_ date: Date) -> Date.FormatStyle {
        Calendar.current.isDateInToday(date)
            ? .dateTime.hour().minute()
            : .dateTime.day().month(.abbreviated)
    }
}

private struct AccountView: View {
    let account: MatrixAccount
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                LabeledContent("Account", value: account.stored.userId)
                LabeledContent("Server", value: account.stored.homeserverUrl)
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                Button("Sign out", role: .destructive) {
                    dismiss()
                    Task { await model.signOut() }
                }
            }
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium])
    }
}

extension Network {
    var color: Color {
        switch self {
        case .whatsapp: Color(red: 0.07, green: 0.60, blue: 0.33)
        case .instagram: Color(red: 0.84, green: 0.19, blue: 0.47)
        case .messenger: Color(red: 0.10, green: 0.47, blue: 0.95)
        case .telegram: Color(red: 0.13, green: 0.58, blue: 0.80)
        case .signal: Color(red: 0.29, green: 0.40, blue: 0.87)
        case .matrix: Color.gray
        }
    }
}
