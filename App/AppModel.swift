import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    enum Phase {
        case launching
        case signedOut
        case signedIn(MatrixAccount, Inbox)
        case failed(String)
    }

    private(set) var phase: Phase = .launching
    /// Set when signing out worked here, but the server couldn't be told.
    var hasSessionLeftOnServer = false
    /// Kept here rather than in a screen, so that anything that leads into the app can open a chat.
    let router = Router()
    /// Keeps playing while you move through the app.
    let player = VoicePlayer()
    let transcripts = Transcripts()
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var notifications: NotificationResponder?
    /// A chat whose notification was tapped, until there is an inbox to open it in.
    @ObservationIgnored private var tappedChat: String?

    init() {
        // Here, because the system hands over a tap that started the app before any screen exists.
        notifications = NotificationResponder { [weak self] chatId in
            self?.tappedChat = chatId
            self?.openTappedChat()
        }
    }

    private func openTappedChat() {
        guard let chatId = tappedChat, case .signedIn(_, let inbox) = phase else { return }
        tappedChat = nil
        Task { if await inbox.waitForChat(chatId) { router.open(.chat(chatId)) } }
    }

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        Attachment.deleteLeftovers()
        #if DEBUG
        // Lets CI open the real inbox for a screenshot. Not compiled into the app you install.
        let environment = ProcessInfo.processInfo.environment
        if environment["UNIBOX_DEMO_SIGNED_OUT"] != nil { SessionStore.clear() }
        if let server = environment["UNIBOX_DEMO_SERVER"], let user = environment["UNIBOX_DEMO_USER"],
           let password = environment["UNIBOX_DEMO_PASSWORD"] {
            do { try await signIn(server: server, username: user, password: password) }
            catch { phase = .failed(friendlyMessage(for: error)) }
            return
        }
        #endif
        await restore()
    }

    func restore() async {
        guard let stored = SessionStore.load() else {
            phase = .signedOut
            return
        }
        phase = .launching
        do {
            try await open(MatrixAccount.restore(stored))
        } catch {
            phase = .failed(friendlyMessage(for: error))
        }
    }

    func signIn(server: String, username: String, password: String) async throws {
        let account = try await MatrixAccount.signIn(server: server, username: username, password: password)
        do {
            try SessionStore.save(account.stored)
            try await open(account)
        } catch {
            SessionStore.clear()
            await account.signOut()
            throw error
        }
    }

    func signOut() async {
        player.stop()
        transcripts.clear()
        var isEnded = true
        if case .signedIn(let account, let inbox) = phase {
            phase = .launching
            await inbox.close()
            isEnded = await account.signOut()
        } else if let stored = SessionStore.load() {
            phase = .launching
            isEnded = await MatrixAccount.signOut(stored)
        }
        SessionStore.clear()
        tappedChat = nil
        await SnoozeAlerts.update(for: [:])
        router.reset()
        hasSessionLeftOnServer = !isEnded
        phase = .signedOut
    }

    /// Deletes downloaded pictures and files, then opens the inbox again. Messages and drafts stay.
    func clearMedia() async {
        guard case .signedIn(let account, let inbox) = phase else { return }
        player.stop()
        router.reset()
        phase = .launching
        await inbox.close()
        account.deleteMedia()
        do { try await open(MatrixAccount.restore(account.stored)) } catch { phase = .failed(friendlyMessage(for: error)) }
    }

    func scenePhaseChanged(isActive: Bool, isBackground: Bool) {
        guard case .signedIn(_, let inbox) = phase else { return }
        if isActive { Task { await inbox.resume() } }
        if isBackground { Task { await inbox.pause() } }
    }

    private func open(_ account: MatrixAccount) async throws {
        let inbox = try await Inbox(account: account)
        phase = .signedIn(account, inbox)
        openTappedChat()
        await inbox.resume()
    }
}
