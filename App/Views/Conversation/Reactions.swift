import SwiftUI
import UIKit

/// What a chat shows about reactions, on top of the messages.
enum ReactionSheet: Identifiable {
    case pick(Message)
    case people(Message)

    var id: String {
        switch self {
        case .pick(let message): "pick \(message.id)"
        case .people(let message): "people \(message.id)"
        }
    }
}

/// Any emoji for one message, with the emoji keyboard open.
struct ReactionPicker: View {
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isTyping = true

    var body: some View {
        NavigationStack {
            Form {
                Section { EmojiGrid(selected: nil, onPick: pick) }
                Section { MoreEmojiButton(isTyping: $isTyping, onPick: pick) }
            }
            .navigationTitle("React")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() }.tint(Theme.label) } }
        }
        .tint(Theme.action)
        .presentationDetents([.medium, .large])
    }

    private func pick(_ emoji: String) {
        onPick(emoji)
        dismiss()
    }
}

/// Who reacted, and with what. Tapping your own reaction removes it.
struct ReactionPeople: View {
    let conversation: Conversation
    let inbox: Inbox
    let message: Message
    @Environment(\.dismiss) private var dismiss

    private struct Entry: Identifiable {
        let person: Member
        let emoji: String
        var id: String { "\(person.id) \(emoji)" }
    }

    /// Follows the message while the list is open.
    private var current: Message { conversation.messages.first { $0.id == message.id } ?? message }

    private var entries: [Entry] {
        current.reactions.flatMap { reaction in
            reaction.senderIds.map { Entry(person: conversation.person($0), emoji: reaction.key) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Who reacted") {
                    ForEach(entries) { entry in
                        if entry.person.isMe, conversation.canReact(to: current) {
                            Button { Task { await conversation.toggleReaction(entry.emoji, on: current) } } label: { row(entry) }
                                .buttonStyle(.plain)
                        } else {
                            row(entry)
                        }
                    }
                }
            }
            .navigationTitle("Reactions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() }.tint(Theme.label) } }
        }
        .tint(Theme.action)
        .environment(\.mediaLoader, inbox.media)
        .presentationDetents([.medium, .large])
        .onChange(of: entries.isEmpty) { _, isEmpty in if isEmpty { dismiss() } }
    }

    private func row(_ entry: Entry) -> some View {
        HStack(spacing: 14) {
            Avatar(name: entry.person.isMe ? inbox.me?.name ?? "You" : entry.person.name,
                   media: entry.person.isMe ? inbox.me?.avatar : entry.person.avatar,
                   tint: conversation.chat.network.color, size: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.person.name).font(.headline).foregroundStyle(Theme.label)
                Text(entry.person.isMe && conversation.canReact(to: current) ? "Tap to remove" : conversation.chat.name)
                    .font(.subheadline).foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Text(entry.emoji).font(.title2)
        }
        .frame(minHeight: 50)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Settings

struct WritingScreen: View {
    @AppStorage(LinkPreview.key) private var showsLinkPreviews = true

    var body: some View {
        Form {
            NavigationLink("Quick reactions") { QuickReactionsScreen() }
            Section {
                Toggle("Link previews", isOn: $showsLinkPreviews).tint(.green)
            } footer: {
                Text("Your server looks at the page, so the website doesn't see your iPhone. Pip doesn't ask it to in Incognito.")
                    .foregroundStyle(Theme.secondary)
            }
        }
        .navigationTitle("Writing")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct QuickReactionsScreen: View {
    @AppStorage(QuickReactions.key) private var reactions = QuickReactions.standard
    @AppStorage(QuickReactions.doubleTapKey) private var reactsToDoubleTap = true
    @State private var selected = 0
    @State private var isTyping = false
    @Environment(Router.self) private var router

    var body: some View {
        Form {
            Section {
                Toggle("Double-tap to react", isOn: $reactsToDoubleTap).tint(.green)
                NavigationLink { DefaultReactionScreen() } label: {
                    LabeledContent("Default reaction") { Text(reactions.doubleTap) }
                }
            }
            Section {
                HStack(spacing: 0) {
                    ForEach(Array(reactions.favourites.enumerated()), id: \.element) { index, emoji in slot(emoji, at: index) }
                    Button { isTyping = true } label: {
                        Image(systemName: "plus").font(.title3).foregroundStyle(Theme.label)
                            .frame(maxWidth: .infinity, minHeight: 52).contentShape(.rect)
                    }
                    .accessibilityLabel("More emoji")
                }
                .buttonStyle(.plain)
            } header: {
                Text("Favourites")
            } footer: {
                Text("Drag to reorder. Tap a reaction to replace it.").foregroundStyle(Theme.secondary)
            }
            .headerProminence(.increased)
            Section("Choose a reaction") {
                EmojiGrid(selected: nil, onPick: replace)
                MoreEmojiButton(isTyping: $isTyping, onPick: replace)
            }
            .headerProminence(.increased)
            Section {
                Button("Restore defaults") {
                    let previous = (reactions, reactsToDoubleTap)
                    (reactions, reactsToDoubleTap) = (.standard, true)
                    router.offerUndo("Defaults restored") { (reactions, reactsToDoubleTap) = previous }
                }
                .disabled(reactions == .standard && reactsToDoubleTap)
            }
        }
        .navigationTitle("Quick reactions")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func slot(_ emoji: String, at index: Int) -> some View {
        Button { selected = index } label: {
            Text(emoji).font(.title)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(index == selected ? Theme.incoming : .clear, in: .circle)
                .contentShape(.rect)
        }
        .draggable(emoji)
        .dropDestination(for: String.self) { items, _ in
            guard let moved = items.first, reactions.favourites.contains(moved) else { return false }
            reactions.move(moved, to: index)
            selected = index
            return true
        }
        .accessibilityLabel("\(emoji), favourite \(index + 1)")
        .accessibilityAddTraits(index == selected ? .isSelected : [])
        .accessibilityActions {
            if index > 0 { Button("Move earlier") { reactions.move(emoji, to: index - 1) } }
            if index < reactions.favourites.count - 1 { Button("Move later") { reactions.move(emoji, to: index + 1) } }
        }
    }

    private func replace(_ emoji: String) { reactions.replace(at: selected, with: emoji) }
}

private struct DefaultReactionScreen: View {
    @AppStorage(QuickReactions.key) private var reactions = QuickReactions.standard
    @State private var isTyping = false

    var body: some View {
        Form {
            Text(reactions.doubleTap).font(.system(size: 64)).frame(maxWidth: .infinity).listRowBackground(Color.clear)
            Section("Choose a reaction") {
                EmojiGrid(emoji: reactions.favourites + QuickReactions.suggestions.filter { !reactions.favourites.contains($0) },
                          selected: reactions.doubleTap) { reactions.doubleTap = $0 }
                MoreEmojiButton(isTyping: $isTyping) { reactions.doubleTap = $0 }
            }
            .headerProminence(.increased)
        }
        .navigationTitle("Default reaction")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Choosing an emoji

private struct EmojiGrid: View {
    var emoji = QuickReactions.suggestions
    let selected: String?
    let onPick: (String) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 6), spacing: 6) {
            ForEach(emoji, id: \.self) { emoji in
                Button { onPick(emoji) } label: {
                    Text(emoji).font(.title)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(emoji == selected ? Theme.incoming : .clear, in: .circle)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(emoji == selected ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// Opens the emoji keyboard for everything that isn't in the grid.
private struct MoreEmojiButton: View {
    @Binding var isTyping: Bool
    let onPick: (String) -> Void

    var body: some View {
        Button { isTyping = true } label: {
            Text("More emoji").frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .foregroundStyle(Theme.action)
        .background { EmojiField(isTyping: $isTyping, onPick: onPick).frame(width: 1, height: 1).opacity(0.02).accessibilityHidden(true) }
    }
}

/// An invisible text field that only takes one emoji.
private struct EmojiField: UIViewRepresentable {
    @Binding var isTyping: Bool
    let onPick: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.delegate = context.coordinator
        field.tintColor = .clear
        field.autocorrectionType = .no
        return field
    }

    func updateUIView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        field.wantsKeyboard = isTyping
        guard field.window != nil, field.isFirstResponder != isTyping else { return }
        // The keyboard can't change while SwiftUI is updating this view.
        Task { _ = field.wantsKeyboard ? field.becomeFirstResponder() : field.resignFirstResponder() }
    }

    final class Field: UITextField {
        var wantsKeyboard = false

        override var textInputContextIdentifier: String? { "emoji" }
        override var textInputMode: UITextInputMode? {
            UITextInputMode.activeInputModes.first { $0.primaryLanguage == "emoji" } ?? super.textInputMode
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil, wantsKeyboard { Task { _ = self.becomeFirstResponder() } }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: EmojiField
        init(_ parent: EmojiField) { self.parent = parent }

        func textField(_ field: UITextField, shouldChangeCharactersIn range: NSRange, replacementString text: String) -> Bool {
            if text.isOneEmoji {
                parent.onPick(text)
                field.resignFirstResponder()
            }
            return false
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool { field.resignFirstResponder() }

        func textFieldDidEndEditing(_ field: UITextField) { if parent.isTyping { parent.isTyping = false } }
    }
}
