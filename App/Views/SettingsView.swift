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
                        NavigationLink {
                            NetworkScreen(network: network, inbox: inbox, onOpenChat: onOpenChat)
                        } label: {
                            LabeledContent(network.title) {
                                if inbox.connection == .offline {
                                    Text("Status unavailable")
                                } else if inbox.problem(with: network) != nil {
                                    Label("Needs attention", systemImage: "exclamationmark.triangle").foregroundStyle(Theme.warningText)
                                } else {
                                    Text("No problems reported")
                                }
                            }
                        }
                    }
                } header: {
                    Text("Networks")
                } footer: {
                    Text("Favourites, mute and archive apply in Pip only.")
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
            .confirmationDialog("Sign out of Pip?", isPresented: $confirmsSignOut, titleVisibility: .visible) {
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
}
