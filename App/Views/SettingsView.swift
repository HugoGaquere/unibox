import SwiftUI

struct SettingsView: View {
    let inbox: Inbox
    let account: MatrixAccount
    let onOpenChat: (Chat) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsSignOut = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Account") {
                    LabeledContent("Signed in as", value: account.stored.userId)
                    LabeledContent("Server", value: account.stored.homeserverUrl)
                }
                Section {
                    ForEach(inbox.networks.filter { $0 != .matrix }) { network in
                        NavigationLink(network.title) { networkPage(network) }
                    }
                } header: {
                    Text("Networks")
                } footer: {
                    Text("Favourites, mute and archive apply in Unibox only.")
                }
                Section {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                    Button("Sign out", role: .destructive) { confirmsSignOut = true }
                        .foregroundStyle(Theme.destructive)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() } } }
            .confirmationDialog("Sign out of Unibox?", isPresented: $confirmsSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) {
                    dismiss()
                    Task { await model.signOut() }
                }
            } message: {
                Text("This removes saved messages and drafts from this iPhone. Your chats stay on your server.")
            }
        }
        .tint(Theme.action)
    }

    private func networkPage(_ network: Network) -> some View {
        Form {
            Section {
                if let chat = inbox.bridgeChat(for: network) {
                    Button("Open bridge chat") { onOpenChat(chat) }
                } else {
                    Text("No bridge chat found").foregroundStyle(Theme.secondary)
                }
            } footer: {
                Text("If \(network.title) messages stop arriving, the bridge may have been signed out. It explains what happened, and lets you sign in again, in its own chat.")
            }
            Section("Privacy") {
                Text("The bridge on your server decrypts \(network.title) messages to pass them on. Whoever runs the server can read them.")
                    .font(.subheadline)
            }
        }
        .navigationTitle(network.title)
    }
}
