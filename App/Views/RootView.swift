import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.phase {
        case .launching:
            ProgressView()
        case .signedOut:
            SignInView()
        case .signedIn(let account, let inbox):
            InboxView(inbox: inbox, account: account)
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't open your inbox", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") { Task { await model.restore() } }
                    .buttonStyle(.borderedProminent).foregroundStyle(Theme.onAction)
                Button("Sign out", role: .destructive) { Task { await model.signOut() } }
            }
        }
    }
}
