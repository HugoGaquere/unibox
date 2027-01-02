import SwiftUI

struct PrivacyScreen: View {
    let inbox: Inbox

    var body: some View {
        Form {
            IncognitoSection(settings: inbox.settings)
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Whether others see that you read their messages, in chats without a choice of their own.
private struct IncognitoSection: View {
    let settings: ChatSettings
    @State private var hasFailed = false

    var body: some View {
        Section {
            Toggle("Incognito", isOn: Binding { settings.isIncognito } set: { value in
                Task { hasFailed = await !settings.setIncognito(value) }
            })
            .tint(.green)
        } footer: {
            Text("Pip clears your unread count privately. Replying can still mark messages as read on the other app.")
                .foregroundStyle(Theme.secondary)
        }
        .alert("Couldn't change Incognito", isPresented: $hasFailed) {
            Button("OK") {}
        } message: {
            Text("Your server couldn't be reached, so nothing has changed.")
        }
    }
}

/// The same choice for one chat.
struct ReadReceiptsScreen: View {
    let settings: ChatSettings
    let chatId: String
    @State private var hasFailed = false

    var body: some View {
        let choice = settings.incognitoChoice(for: chatId)
        let isOnce = settings.isIncognitoOnce(chatId)
        Form {
            Section {
                row("Use app setting", nil, isSelected: !isOnce && choice == nil)
                row("Incognito", true, isSelected: !isOnce && choice == true)
                row("Send read receipts", false, isSelected: !isOnce && choice == false)
            } footer: {
                Text(isOnce ? "Incognito is on for this visit only. Choose one of these to decide for the next ones too."
                    : choice == nil ? "The app setting is in Settings, under Privacy. Incognito is \(settings.isIncognito ? "on" : "off")."
                    : "This chat overrides your app setting. Turning receipts back on may reveal earlier reads.")
                    .foregroundStyle(Theme.secondary)
            }
        }
        .navigationTitle("Read receipts")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't change Incognito", isPresented: $hasFailed) {
            Button("OK") {}
        } message: {
            Text("Your server couldn't be reached, so nothing has changed.")
        }
    }

    private func row(_ title: String, _ value: Bool?, isSelected: Bool) -> some View {
        ChoiceRow(title: title, isSelected: isSelected) {
            Task { hasFailed = await !settings.setIncognito(chatId, value) }
        }
    }
}
