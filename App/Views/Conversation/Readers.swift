import SwiftUI

/// Small photos of the people who have read up to a message, and not further.
struct ReaderPhotos: View {
    let message: Message
    let conversation: Conversation
    let onTap: () -> Void

    /// More people than this become a number.
    static let limit = 5
    @ScaledMetric(relativeTo: .caption) private var size = 18.0

    var body: some View {
        let people = message.readers.prefix(Self.limit).map { conversation.person($0.id) }
        let more = message.readers.count - people.count
        Button(action: onTap) {
            HStack(spacing: 4) {
                HStack(spacing: -size * 0.28) {
                    ForEach(people) { person in
                        Avatar(name: person.name, media: person.avatar, tint: conversation.chat.network.color, size: size)
                            // Each photo stands out from the one it covers, also one that is only initials on a light tint.
                            .background(Theme.conversation, in: .circle)
                            .padding(1.5)
                            .background(Theme.conversation, in: .circle)
                    }
                }
                if more > 0 { Text("+\(more)").font(.caption).foregroundStyle(Theme.secondary) }
            }
            .contentShape(.rect.inset(by: -10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.spoken(people.map(\.name), more: more))
        .accessibilityHint("Shows who has read this message")
    }

    /// "Read by Chloe and Marc", or "Read by Chloe, Marc, and 12 others".
    static func spoken(_ names: [String], more: Int) -> String {
        let others = more > 0 ? [more == 1 ? "1 other" : "\(more) others"] : []
        return "Read by \((names + others).formatted(.list(type: .and)))"
    }
}

/// Everyone known to have read a message.
struct ReadersSheet: View {
    let conversation: Conversation
    let inbox: Inbox
    let message: Message
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(conversation.readers(of: message)) { reader in
                    let person = conversation.person(reader.id)
                    HStack(spacing: 14) {
                        Avatar(name: person.name, media: person.avatar, tint: conversation.chat.network.color, size: 42)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(person.name).font(.headline).foregroundStyle(Theme.label)
                            if let date = reader.date { Text(date.dayAndTime).font(.subheadline).foregroundStyle(Theme.secondary) }
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 50)
                    .accessibilityElement(children: .combine)
                }
            }
            .navigationTitle("Read by")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() }.tint(Theme.label) } }
        }
        .tint(Theme.action)
        .environment(\.mediaLoader, inbox.media)
        .presentationDetents([.medium, .large])
    }
}
