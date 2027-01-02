import SwiftUI

struct InboxSettingsScreen: View {
    var body: some View {
        Form {
            NavigationLink("Swipe actions") { SwipeActionsScreen() }
        }
        .navigationTitle("Inbox")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Two actions for each side of a chat in the inbox.
private struct SwipeActionsScreen: View {
    @AppStorage(SwipeActions.key) private var swipes = SwipeActions.standard
    @Environment(Router.self) private var router

    var body: some View {
        Form {
            side("Swipe right", \.right)
            side("Swipe left", \.left)
            Section {
                Button("Restore defaults") {
                    let previous = swipes
                    swipes = .standard
                    router.offerUndo("Defaults restored") { swipes = previous }
                }
                .disabled(swipes == .standard)
            } footer: {
                Text("The first action sits at the outer edge.").foregroundStyle(Theme.secondary)
            }
        }
        .navigationTitle("Swipe actions")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func side(_ title: String, _ side: WritableKeyPath<SwipeActions, SwipeActions.Side>) -> some View {
        Section(title) {
            slot(.first, of: title, side)
            slot(.second, of: title, side)
            Toggle("Allow full swipe", isOn: Binding { swipes[keyPath: side].allowsFullSwipe } set: { swipes[keyPath: side].allowsFullSwipe = $0 })
                .tint(.green)
                .accessibilityLabel("\(title), allow full swipe")
        }
        .headerProminence(.increased)
    }

    private func slot(_ slot: SwipeActions.Slot, of title: String, _ side: WritableKeyPath<SwipeActions, SwipeActions.Side>) -> some View {
        let name = swipes[keyPath: side][slot]?.name ?? "None"
        return NavigationLink { SwipeActionPicker(title: title, side: side, slot: slot) } label: {
            LabeledContent(slot.rawValue.capitalized) { Text(name).foregroundStyle(Theme.secondary) }
        }
        .accessibilityLabel("\(title), \(slot.rawValue) action, \(name)")
    }
}

private struct SwipeActionPicker: View {
    let title: String
    let side: WritableKeyPath<SwipeActions, SwipeActions.Side>
    let slot: SwipeActions.Slot

    @AppStorage(SwipeActions.key) private var swipes = SwipeActions.standard
    @Environment(\.dismiss) private var dismiss

    private var taken: ChatAction? { swipes[keyPath: side][slot == .first ? .second : .first] }

    var body: some View {
        Form {
            Section {
                choice(nil)
                ForEach(ChatAction.allCases.filter { $0 != taken }) { choice($0) }
            } footer: {
                if let taken {
                    Text("\(taken.name) is already the \(slot == .first ? "second" : "first") action.").foregroundStyle(Theme.secondary)
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func choice(_ action: ChatAction?) -> some View {
        ChoiceRow(title: action?.name ?? "None", isSelected: swipes[keyPath: side][slot] == action) {
            swipes[keyPath: side].set(slot, to: action)
            dismiss()
        }
    }
}
