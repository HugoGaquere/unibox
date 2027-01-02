import SwiftUI

/// What is known about one network, and how to get it working again.
struct NetworkScreen: View {
    let network: Network
    let inbox: Inbox
    let onOpenChat: (Chat) -> Void

    private var problem: NetworkProblem? { inbox.problem(with: network) }
    private var isSignedOut: Bool { problem?.kind == .signedOut }

    var body: some View {
        List {
            if let problem {
                WarningCard(title: isSignedOut ? "Sign-in needed" : problem.title(network),
                            detail: isSignedOut ? "\(network.title) messages have stopped." : problem.detail)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section {
                if problem == nil {
                    LabeledContent("Status") {
                        Text(inbox.connection == .offline ? "Unavailable" : "No problems reported").foregroundStyle(Theme.secondary)
                    }
                }
                if network == .whatsapp, isSignedOut {
                    NavigationLink("Reconnect") { LinkWhatsAppScreen(bridgeChat: bridgeChat, onOpenChat: onOpenChat) }
                }
                if let bridgeChat {
                    Button("Open bridge chat", systemImage: "arrowshape.turn.up.left") { onOpenChat(bridgeChat) }
                } else {
                    Text("No bridge chat found").foregroundStyle(Theme.secondary)
                }
            } footer: {
                if isSignedOut {
                    Text("Follow the instructions from your \(network.title) bridge to sign in again. Your saved chats are still available.").foregroundStyle(Theme.secondary)
                } else {
                    Text("Pip shows issues reported by the bridge. Short interruptions may go unnoticed.").foregroundStyle(Theme.secondary)
                }
            }
            Section("How messages travel") {
                Text("The \(network.title) bridge on your Matrix server decrypts messages to relay them between networks.")
                    .font(.subheadline)
            }
            .headerProminence(.increased)
        }
        .navigationTitle(network.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var bridgeChat: Chat? { inbox.bridgeChat(for: network) }
}

/// WhatsApp signs in with a code that the phone itself must scan, so it has to be shown on another screen.
private struct LinkWhatsAppScreen: View {
    let bridgeChat: Chat?
    let onOpenChat: (Chat) -> Void

    private static let steps = [
        "Open your bridge chat in a Matrix client on another screen.",
        "Send “login” to the WhatsApp bridge there to get a QR code.",
        "On this iPhone, open WhatsApp → Settings → Linked Devices → Link a Device. Scan the code.",
        "Return to Pip when the bridge confirms your sign-in.",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Link WhatsApp").font(.largeTitle.bold())
                Text("Use a second screen to display the QR code for your phone.").foregroundStyle(Theme.secondary)
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Image(systemName: "\(index + 1).circle.fill").font(.title2).foregroundStyle(Theme.action)
                        Text(step)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let bridgeChat {
                    Button { onOpenChat(bridgeChat) } label: {
                        PrimaryLabel(title: "Open bridge chat")
                    }
                    .primaryAction()
                }
            }
            .padding(24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Reconnect")
        .navigationBarTitleDisplayMode(.inline)
    }
}
