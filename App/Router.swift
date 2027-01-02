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
    /// Whether this chat's reading stays private.
    case readReceipts(chatId: String)
    case unread, lowPriority, snoozed, archived, invitations, requests, hiddenRequests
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

    /// Something that didn't work, and can be tried again.
    struct Failure {
        let title: String
        let detail: String
        let retry: () async -> Void
    }

    var path: [Route] = []
    var showsSettings = false
    /// A network whose own app couldn't be opened.
    var missingApp: Network?
    /// The chat to choose a time for.
    var snoozing: Chat?
    var failure: Failure?
    private(set) var undo: Undo?
    /// Gets a screen's content ready, so that it is complete when it slides in.
    @ObservationIgnored var prepare: ((Route) async -> Void)?
    @ObservationIgnored private var isPreparing = false

    /// Goes to a screen, or back to it when it is already open.
    func open(_ route: Route) {
        showsSettings = false
        if let index = path.firstIndex(of: route) {
            path.removeSubrange((index + 1)...)
        } else if let prepare {
            // A second tap meanwhile would open two screens.
            guard !isPreparing else { return }
            isPreparing = true
            Task {
                // Something that takes longer appears on the screen once it is ready.
                await wait(for: { await prepare(route) }, atMost: .milliseconds(250))
                isPreparing = false
                path.append(route)
            }
        } else {
            path.append(route)
        }
    }

    /// Returns when the work is done or the time is up. The work goes on either way.
    private func wait(for work: @escaping () async -> Void, atMost limit: Duration) async {
        let (ends, end) = AsyncStream.makeStream(of: Void.self)
        Task { await work(); end.finish() }
        Task { try? await Task.sleep(for: limit); end.finish() }
        for await _ in ends {}
    }

    /// Back to the inbox, for example for another account.
    func reset() {
        path = []
        showsSettings = false
        snoozing = nil
        failure = nil
        undo = nil
        prepare = nil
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
