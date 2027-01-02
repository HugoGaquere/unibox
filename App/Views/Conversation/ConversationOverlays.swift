import Observation
import QuickLook
import SwiftUI

/// What a message can open over its conversation: dialogs, sheets and viewers. One object, so that a new message action
/// doesn't need another binding through every view in between.
@MainActor
@Observable
final class ConversationOverlays {
    var messageToDelete: Message?
    var photo: OpenedPhoto?
    /// A video or file to show in the system viewer.
    var file: URL?
    var reactions: ReactionSheet?
    /// The message whose readers are listed.
    var readers: Message?
    var forwarding: Forwarding?
    /// The languages voice messages can be transcribed from.
    var showsLanguages = false
    /// Plays shared Reels in their message.
    let reels = InlinePlayer()
    /// Increases each time the keyboard should come up.
    private(set) var writingRequests = 0

    @ObservationIgnored private let conversation: Conversation
    @ObservationIgnored private let inbox: Inbox
    @ObservationIgnored private let router: Router

    init(conversation: Conversation, inbox: Inbox, router: Router) {
        self.conversation = conversation
        self.inbox = inbox
        self.router = router
    }

    func reply(to message: Message) {
        conversation.draft.reply(to: message)
        // The draft may already be a reply, to another message.
        writingRequests += 1
    }

    func forward(_ messages: [Message]) {
        forwarding = Forwarding(messages: messages, source: conversation, inbox: inbox)
    }

    /// Opens a shared post in its own app, or in the browser without it.
    func open(_ post: SharedPost) { UIApplication.shared.open(post.url) }

    /// Opens the chat in the network's own app.
    func openNetworkApp() { router.openApp(of: conversation.chat.network, contactId: conversation.chat.contactId) }

    /// A person's name opens their details. Other links open as usual.
    func open(_ link: URL) -> OpenURLAction.Result {
        guard link.scheme == Message.personScheme,
              let id = link.absoluteString.dropFirst(Message.personScheme.count + 1).removingPercentEncoding else { return .systemAction }
        if case .loaded(let people) = conversation.people, let person = people.first(where: { $0.id == id }) {
            if person.isMe { router.showsSettings = true } else { router.open(.member(person, chatId: conversation.chat.id)) }
        }
        return .handled
    }
}

/// Shows the overlays.
struct OverlayPresenter: ViewModifier {
    @Bindable var overlays: ConversationOverlays
    let conversation: Conversation
    let inbox: Inbox

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Delete this message?", isPresented: isPresent($overlays.messageToDelete), titleVisibility: .visible,
                                presenting: overlays.messageToDelete) { message in
                Button("Delete for everyone", role: .destructive) {
                    overlays.messageToDelete = nil
                    Task { await conversation.delete(message) }
                }
                Button("Cancel", role: .cancel) { overlays.messageToDelete = nil }
            }
            .fullScreenCover(item: $overlays.photo) { ImageViewer(photo: $0) }
            .quickLookPreview($overlays.file)
            .sheet(item: $overlays.forwarding) { forwarding in
                ForwardSheet(forwarding: forwarding, inbox: inbox, source: conversation.chat) { conversation.selection = nil }
            }
            .sheet(isPresented: $overlays.showsLanguages) { SpokenLanguageSheet() }
            .sheet(item: $overlays.readers) { ReadersSheet(conversation: conversation, inbox: inbox, message: $0) }
            .sheet(item: $overlays.reactions) { sheet in
                switch sheet {
                case .pick(let message):
                    ReactionPicker { emoji in Task { await conversation.toggleReaction(emoji, on: message) } }
                case .people(let message):
                    ReactionPeople(conversation: conversation, inbox: inbox, message: message)
                }
            }
    }
}
