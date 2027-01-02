import SwiftUI

/// Chats by name, then messages by content.
struct SearchResults: View {
    let text: String
    let chats: [Chat]
    let network: Network?
    let inbox: Inbox
    let onOpen: (Route) -> Void
    let onClear: () -> Void

    private var search: MessageSearch { inbox.search }

    private var hits: [MessageSearch.Hit] {
        search.hits.filter { hit in
            guard let chat = inbox.chat(hit.chatId) else { return false }
            return !chat.isBridgeChat && !inbox.bridges.requests.contains(chat.id) && (network == nil || chat.network == network)
        }
    }

    var body: some View {
        List {
            if text.isEmpty {
                title("Recent chats")
                ForEach(chats.prefix(8)) { row($0) }
                note("Search chats and messages saved on this iPhone.")
            } else {
                if !chats.isEmpty {
                    title("Chats")
                    ForEach(chats) { row($0) }
                }
                if !hits.isEmpty {
                    title("Messages")
                    ForEach(hits) { hit in
                        if let chat = inbox.chat(hit.chatId) {
                            messageRow(hit, chat)
                                .onAppear { if hit.id == hits.last?.id { Task { await search.loadMore() } } }
                        }
                    }
                }
                if !(chats.isEmpty && hits.isEmpty) {
                    if search.hasFailed {
                        Button("Can’t search messages. Try again") { Task { await search.search(text) } }.plainRow()
                    } else {
                        note(inbox.isIndexing ? "Indexing messages on this iPhone… Older messages may be missing."
                                              : "Older messages may be missing.")
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.immediately)
        .overlay { if !text.isEmpty, chats.isEmpty, hits.isEmpty { emptyState } }
        .task(id: text) {
            // Wait for a pause in typing.
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled { await search.search(text) }
        }
    }

    @ViewBuilder private var emptyState: some View {
        if search.hasFailed {
            ContentUnavailableView {
                Label("Can’t search messages", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Your chats are still searchable.")
            } actions: {
                Button("Try again") { Task { await search.search(text) } }.buttonStyle(.borderedProminent).foregroundStyle(Theme.onAction)
            }
        } else if search.isSearching {
            ProgressView()
        } else if inbox.isIndexing {
            VStack(spacing: 8) {
                ProgressView()
                Text("Preparing search…").font(.title2.bold())
                Text("You can search chats while Pip indexes saved messages.").foregroundStyle(Theme.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 44)
        } else {
            ContentUnavailableView {
                Label("No matches", systemImage: "magnifyingglass")
            } description: {
                Text("No matches in saved messages. Older messages may be missing.")
            } actions: {
                Button("Clear search", action: onClear).buttonStyle(.borderedProminent).foregroundStyle(Theme.onAction)
            }
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.title3.bold()).padding(.top, 10).accessibilityAddTraits(.isHeader).plainRow()
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Theme.secondary).plainRow()
    }

    private func row(_ chat: Chat) -> some View {
        Button { onOpen(.chat(chat.id)) } label: {
            HStack(spacing: 14) {
                Avatar(name: chat.name, media: chat.avatar, tint: chat.network.color, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(highlighted(chat.name, text)).font(.headline).foregroundStyle(Theme.label)
                    Text(chat.network.title).font(.footnote).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.secondary).accessibilityHidden(true)
            }
            .frame(minHeight: 58)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
    }

    private func messageRow(_ hit: MessageSearch.Hit, _ chat: Chat) -> some View {
        Button { onOpen(.message(chatId: hit.chatId, eventId: hit.eventId)) } label: {
            HStack(alignment: .top, spacing: 14) {
                Avatar(name: chat.name, media: chat.avatar, tint: chat.network.color, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(chat.name).font(.headline).foregroundStyle(Theme.label).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(ChatRow.timeText(hit.date)).font(.footnote).foregroundStyle(Theme.secondary)
                    }
                    Text(highlighted((hit.isOwn ? "You: " : chat.isDirect ? "" : "\(hit.sender): ") + excerpt(hit.text, around: text), text))
                        .font(.subheadline).foregroundStyle(Theme.label).lineLimit(2)
                    Text(chat.network.title).font(.caption.weight(.semibold)).foregroundStyle(chat.network.color)
                }
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .accessibilityHint("Open message")
    }
}

/// Marks each place where one of the words in `query` appears.
func highlighted(_ text: String, _ query: String) -> AttributedString {
    var result = AttributedString(text)
    for word in MessageSearch.words(in: query) {
        var start = text.startIndex
        while let range = text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive], range: start..<text.endIndex),
              !range.isEmpty {
            if let lower = AttributedString.Index(range.lowerBound, within: result),
               let upper = AttributedString.Index(range.upperBound, within: result) {
                result[lower..<upper].backgroundColor = Theme.match
                result[lower..<upper].foregroundColor = Theme.matchText
            }
            start = range.upperBound
        }
    }
    return result
}

/// The part of a long message that contains the first match.
func excerpt(_ text: String, around query: String) -> String {
    let text = text.replacingOccurrences(of: "\n", with: " ")
    let matches = MessageSearch.words(in: query).compactMap { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) }
    guard let match = matches.map(\.lowerBound).min(), text.distance(from: text.startIndex, to: match) > 50 else { return text }
    return "…" + text[text.index(match, offsetBy: -30)...]
}
