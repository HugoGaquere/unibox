import Observation
import SwiftUI
import UIKit

enum Route: Hashable {
    case chat(String)
    case message(chatId: String, eventId: String)
    case details(chatId: String)
    case mute(chatId: String)
    case members(chatId: String)
    case member(Member, chatId: String)
    case sharedMedia(chatId: String)
    case network(Network)
    case unread, archived, invitations, requests, hiddenRequests
}

/// Where the user is in the app, and what any screen can ask for.
@MainActor
@Observable
final class Router {
    struct Undo: Identifiable {
        let id = UUID()
        let title: String
        let action: () async -> Void
    }

    var path: [Route] = []
    var showsSettings = false
    /// A network whose own app couldn't be opened.
    var missingApp: Network?
    private(set) var undo: Undo?

    /// Goes to a screen, or back to it when it is already open.
    func open(_ route: Route) {
        showsSettings = false
        if let index = path.firstIndex(of: route) {
            path.removeSubrange((index + 1)...)
        } else {
            path.append(route)
        }
    }

    /// Back to the inbox, for example for another account.
    func reset() {
        path = []
        showsSettings = false
        undo = nil
    }

    func close(_ route: Route) {
        if let index = path.firstIndex(of: route) { path.removeSubrange(index...) }
    }

    func openApp(of network: Network, contactId: String? = nil) {
        guard let url = network.appURL(contactId: contactId) else { return }
        Task { if await !UIApplication.shared.open(url) { missingApp = network } }
    }

    /// Lets the user take back what was just done, for five seconds.
    func offerUndo(_ title: String, action: @escaping () async -> Void) {
        let undo = Undo(title: title, action: action)
        withAnimation { self.undo = undo }
        AccessibilityNotification.Announcement(title).post()
        Task {
            try? await Task.sleep(for: .seconds(5))
            if self.undo?.id == undo.id { withAnimation { self.undo = nil } }
        }
    }

    func performUndo() {
        guard let undo else { return }
        withAnimation { self.undo = nil }
        Task { await undo.action() }
    }
}

/// Shows the offer to take back the latest action above the bottom edge.
struct UndoBar: ViewModifier {
    @Environment(Router.self) private var router

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let undo = router.undo {
                HStack {
                    Text(undo.title).foregroundStyle(Theme.label)
                    Spacer()
                    Button("Undo") { router.performUndo() }
                        .bold()
                        .foregroundStyle(Theme.action)
                        .frame(minHeight: 48)
                }
                .padding(.horizontal, 20)
                .glass(in: Capsule())
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
                .transition(.opacity)
            }
        }
    }
}
