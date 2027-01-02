import SwiftUI
import XCTest
@testable import Unibox

/// Runs against the throwaway Synapse that `ci/start_synapse.sh` starts and fills.
@MainActor
final class ServerTests: XCTestCase {
    private func signIn(_ user: String = "demo", password: String? = nil) async throws -> MatrixAccount {
        guard let server = ProcessInfo.processInfo.environment["UNIBOX_TEST_SERVER"] else {
            throw XCTSkip("UNIBOX_TEST_SERVER is not set")
        }
        return try await MatrixAccount.signIn(server: server, username: user, password: password ?? "\(user)-password")
    }

    private func wait(_ what: String, seconds: Double = 30, until condition: () -> Bool) async throws {
        let deadline = Date.now.addingTimeInterval(seconds)
        while !condition() {
            guard Date.now < deadline else { return XCTFail("Timed out waiting for: \(what)") }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    private func messages(_ conversation: Conversation) -> [Message] {
        conversation.rows.compactMap { if case .message(let message, _, _) = $0 { message } else { nil } }
    }

    private func open(_ name: String, in inbox: Inbox) async throws -> Conversation {
        try await wait("\(name) in the list") { inbox.chats.contains { $0.name == name } }
        let chat = try XCTUnwrap(inbox.chats.first { $0.name == name })
        let conversation = try await inbox.openConversation(chat)
        await conversation.start()
        return conversation
    }

    func testSignInLoadsChatsAndSessionRestores() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        try await wait("all chats") { inbox.chats.count >= 12 && inbox.chats.allSatisfy { !$0.preview.isEmpty } }
        try await wait("unread count") { inbox.chats.first { $0.name == "Alice Martin" }?.unreadCount == 2 }

        try await wait("message requests") { inbox.requests.contains { $0.name == "Alex Reed" } }
        XCTAssertFalse(inbox.acceptedChats.contains { $0.name == "Alex Reed" })

        // Other tests start chats with June Park and accept the request from Lee Ng.
        let visible = inbox.acceptedChats.filter { !$0.isBridgeChat && !["June Park", "Lee Ng"].contains($0.name) }
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: visible.map { ($0.name, $0.network) }),
                       ["Alice Martin": .whatsapp, "Lea Petit": .whatsapp, "Tom Weber": .whatsapp,
                        "Studio Nord": .instagram, "Nina Roy": .instagram, "Weekend hike": .messenger, "Sam": .matrix])
        let alice = try XCTUnwrap(inbox.chats.first { $0.name == "Alice Martin" })
        XCTAssertEqual(alice.preview, "See you at eight!")
        XCTAssertTrue(alice.isDirect)
        let hike = try XCTUnwrap(inbox.chats.first { $0.name == "Weekend hike" })
        XCTAssertEqual(hike.subtitle, "Messenger · 3 people")
        XCTAssertNotNil(inbox.bridgeChat(for: .whatsapp))
        let avatar = await inbox.media.image(try XCTUnwrap(alice.avatar), size: 96)
        XCTAssertNotNil(avatar)
        await inbox.close()

        try SessionStore.save(account.stored)
        let stored = try XCTUnwrap(SessionStore.load())
        XCTAssertEqual(stored, account.stored)
        let restored = try await MatrixAccount.restore(stored)
        let restoredInbox = try await Inbox(account: restored)
        await restoredInbox.resume()
        try await wait("chats after restoring") { restoredInbox.chats.count >= 12 }
        await restoredInbox.close()
        await restored.signOut()
        SessionStore.clear()
        XCTAssertNil(SessionStore.load())
    }

    /// When the local data can't be opened any more, signing out must still end the session and delete everything.
    func testSigningOutWithoutOpeningTheSession() async throws {
        let stored = try await signIn().stored
        let folder = URL.applicationSupportDirectory.appending(path: "Sessions/\(stored.storeId)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))
        let isEnded = await MatrixAccount.signOut(stored)
        XCTAssertTrue(isEnded)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        // The server no longer accepts it.
        let isEndedAgain = await MatrixAccount.signOut(stored)
        XCTAssertFalse(isEndedAgain)
    }

    func testWrongPasswordIsExplained() async throws {
        do {
            _ = try await signIn(password: "nope")
            XCTFail("Signing in should have failed")
        } catch let error where !(error is XCTSkip) {
            XCTAssertEqual(friendlyMessage(for: error), "Wrong username or password.")
        }
    }

    /// Two people really talk to each other through the server.
    func testConversation() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let mine = try await open("Lea Petit", in: inbox)
        try await wait("what the network allows") { mine.rules.features?.maxTextLength == 1000 }

        let leaAccount = try await signIn("whatsapp_2")
        let leaInbox = try await Inbox(account: leaAccount)
        await leaInbox.resume()
        let hers = try await open("Demo", in: leaInbox)

        mine.draft.text = "Hello Lea"
        await mine.send()
        XCTAssertEqual(mine.draft.text, "")
        try await wait("message sent") { self.messages(mine).last.map { $0.plainText == "Hello Lea" && $0.sendState == .sent && $0.eventId != nil } ?? false }
        try await wait("message received") { self.messages(hers).last?.plainText == "Hello Lea" }

        hers.draft.reply(to: try XCTUnwrap(messages(hers).last))
        hers.draft.text = "Hi!"
        await hers.send()
        try await wait("reply received") { self.messages(mine).last?.quote?.excerpt == "Hello Lea" }
        XCTAssertEqual(messages(mine).last?.quote?.author, "You")

        await mine.toggleReaction("👍", on: try XCTUnwrap(messages(mine).last))
        try await wait("reaction received") { self.messages(hers).last?.reactions.first?.key == "👍" }
        await hers.markRead()
        try await wait("read receipt") { self.messages(mine).contains { $0.isOwn && $0.readAt != nil } || self.messages(mine).last?.isOwn == false }

        let sent = try XCTUnwrap(messages(mine).last { $0.isOwn })
        XCTAssertTrue(mine.canEdit(sent))
        mine.draft.text = "unfinished"
        mine.draft.edit(sent)
        XCTAssertEqual(mine.draft.text, "Hello Lea")
        mine.draft.text = "Hello again"
        await mine.send()
        XCTAssertEqual(mine.draft.text, "unfinished")
        try await wait("edit received") { self.messages(hers).contains { $0.plainText == "Hello again" && $0.isEdited } }

        await mine.delete(try XCTUnwrap(messages(mine).last { $0.isOwn }))
        try await wait("deletion received") { self.messages(hers).contains { $0.content == .deleted } }

        mine.draft.text = String(repeating: "a", count: 1001)
        XCTAssertFalse(mine.canSend)
        mine.draft.text = "unfinished"
        await mine.close()
        let reopened = try await open("Lea Petit", in: inbox)
        XCTAssertEqual(reopened.draft.text, "unfinished")
        await inbox.refresh(reopened.chat.id)
        XCTAssertEqual(inbox.chat(reopened.chat.id)?.draft, "unfinished")

        for inbox in [inbox, leaInbox] { await inbox.close() }
        for account in [account, leaAccount] { await account.signOut() }
    }

    func testDraftsRememberTheReply() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()

        // The answered message is far up in the chat, and there is no text yet.
        let trails = try await open("Nina Roy", in: inbox)
        for _ in 0..<10 where !trails.hasAllHistory { await trails.loadHistory() }
        try await wait("the oldest message") { self.messages(trails).contains { $0.plainText == "Trail number 1" } }
        trails.draft.reply(to: try XCTUnwrap(messages(trails).first { $0.plainText == "Trail number 1" }))
        await trails.saveDraft()
        trails.stop()
        await inbox.refresh(trails.chat.id)
        XCTAssertEqual(inbox.chat(trails.chat.id)?.draft, "Reply")
        func answered(_ conversation: Conversation) -> Message? {
            if case .reply(let message) = conversation.draft.mode { message } else { nil }
        }
        let chat = try XCTUnwrap(inbox.chat(trails.chat.id))
        let reopened = try await inbox.openConversation(chat)
        // Leaving at once doesn't lose it.
        XCTAssertNotNil(answered(reopened))
        await reopened.start()
        try await wait("the answered message") { answered(reopened)?.plainText == "Trail number 1" }
        XCTAssertEqual(answered(reopened)?.senderName, "Nina Roy")
        reopened.draft.text = "Nice"
        XCTAssertTrue(reopened.canSend)
        reopened.draft.cancelMode()
        reopened.draft.text = ""
        await reopened.saveDraft()
        reopened.stop()
        await inbox.refresh(chat.id)
        XCTAssertNil(inbox.chat(chat.id)?.draft)

        // The answered message is deleted meanwhile.
        let leaAccount = try await signIn("whatsapp_2")
        let leaInbox = try await Inbox(account: leaAccount)
        await leaInbox.resume()
        let hers = try await open("Demo", in: leaInbox)
        let mine = try await open("Lea Petit", in: inbox)
        hers.draft.text = "Forget this"
        await hers.send()
        try await wait("her message") { self.messages(mine).last?.plainText == "Forget this" }
        mine.draft.reply(to: try XCTUnwrap(messages(mine).last))
        mine.draft.text = "Why?"
        await mine.saveDraft()
        mine.stop()
        try await wait("her message on the server") { self.messages(hers).last?.eventId != nil }
        await hers.delete(try XCTUnwrap(messages(hers).last))
        try await wait("the deletion") { self.messages(hers).last?.content == .deleted }
        let later = try await open("Lea Petit", in: inbox)
        XCTAssertEqual(later.draft.text, "Why?")
        try await wait("the missing message") { later.isReplyTargetDeleted }
        XCTAssertFalse(later.canSend)
        later.draft.cancelMode()
        XCTAssertTrue(later.canSend)
        later.draft.text = ""
        await later.close()

        for inbox in [inbox, leaInbox] { await inbox.close() }
        for account in [account, leaAccount] { await account.signOut() }
    }

    /// Moves a message of a real chat on the screen, and looks where its bubble is.
    func testTheMessageFollowsTheFinger() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let conversation = try await open("Lea Petit", in: inbox)
        let message = try XCTUnwrap(messages(conversation).first { $0.plainText == "Are you there?" })
        let view = ConversationView(conversation: conversation, inbox: inbox, router: Router(), onShowLatest: {}, onHide: {})
            .environment(VoicePlayer()).environment(Transcripts()).environment(Router())
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        func table(in view: UIView) -> UITableView? {
            (view as? UITableView) ?? view.subviews.lazy.compactMap { table(in: $0) }.first
        }
        try await wait("the messages") { table(in: window)?.numberOfSections == 1 && table(in: window)?.visibleCells.isEmpty == false }
        let list = try XCTUnwrap(table(in: window))
        let swipe = try XCTUnwrap(list.delegate as? RowSwiping).swiped
        try await Task.sleep(for: .seconds(1))
        let index = IndexPath(row: try XCTUnwrap(conversation.rows.reversed().map(\.id).firstIndex(of: message.id)), section: 0)
        list.scrollToRow(at: index, at: .middle, animated: false)
        try await Task.sleep(for: .milliseconds(300))

        func picture(_ name: String) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
            return image
        }
        /// Where the grey of the bubble starts, halfway down the message.
        func bubbleStart(_ image: UIImage) throws -> CGFloat {
            let row = list.convert(list.rectForRow(at: index), to: window)
            let pixels = try XCTUnwrap(image.cgImage)
            var line = [UInt8](repeating: 0, count: pixels.width * 4)
            let context = try XCTUnwrap(CGContext(data: &line, width: pixels.width, height: 1, bitsPerComponent: 8, bytesPerRow: pixels.width * 4,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            // The context's origin is at the bottom left. Below the middle, the row may have space above the bubble.
            let y = Int(row.midY) + 2
            context.draw(pixels, in: CGRect(x: 0, y: y - pixels.height + 1, width: pixels.width, height: pixels.height))
            let start = (0..<pixels.width).first { x in
                abs(Int(line[x * 4]) - 0xEE) < 4 && abs(Int(line[x * 4 + 1]) - 0xEE) < 4 && abs(Int(line[x * 4 + 2]) - 0xF2) < 4
            }
            return CGFloat(try XCTUnwrap(start, "No bubble at \(row)"))
        }

        let atRest = try bubbleStart(picture("swipe-start"))
        swipe.begin(message.id)
        swipe.move(to: 40)
        try await Task.sleep(for: .milliseconds(200))
        // The list may lay its rows out again at any time.
        list.setNeedsLayout()
        list.visibleCells.forEach { $0.setNeedsLayout() }
        window.layoutIfNeeded()
        XCTAssertEqual(try bubbleStart(picture("swipe-short")) - atRest, 40, accuracy: 2)
        swipe.move(to: 66)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(try bubbleStart(picture("swipe-far")) - atRest, 58, accuracy: 2)
        swipe.end()
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(try bubbleStart(picture("swipe-end")), atRest, accuracy: 1)

        window.isHidden = true
        window.rootViewController = nil
        conversation.stop()
        await inbox.close()
        await account.signOut()
    }

    func testPhotosFilesAndVoiceMessages() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let mine = try await open("Tom Weber", in: inbox)
        let samAccount = try await signIn("sam")
        let samInbox = try await Inbox(account: samAccount)
        await samInbox.resume()
        let direct = try await open("Sam", in: inbox)
        let his = try await open("Demo", in: samInbox)
        let loader = MediaLoader(client: samAccount.client)

        // A bridged chat refuses what its network would drop, before anything is sent.
        let large = URL.temporaryDirectory.appending(path: "large-\(UUID().uuidString).bin")
        try Data(count: 1_000_001).write(to: large)
        await mine.send([try Attachment.file(large)], caption: "")
        XCTAssertNotNil(mine.errorMessage)

        let picture = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).pngData { _ in }
        let note = URL.temporaryDirectory.appending(path: "note.txt")
        try Data("Buy bread".utf8).write(to: note)
        await direct.send([try Attachment.image(picture), try Attachment.file(note)], caption: " Two things ")
        XCTAssertNil(direct.errorMessage)
        try await wait("photo and file received") { self.messages(his).suffix(2).map(\.content.kind) == ["image", "file"] }
        guard case .image(_, let ratio, let caption) = messages(his).suffix(2).first?.content,
              case .file(let file, let size, nil) = messages(his).last?.content else { return XCTFail("Wrong content") }
        XCTAssertEqual(ratio, 1.5, accuracy: 0.01)
        XCTAssertEqual(caption, "Two things")
        XCTAssertEqual(size, 9)
        let downloaded = try await loader.download(file)
        XCTAssertEqual(downloaded.lastPathComponent, "note.txt")
        XCTAssertEqual(try String(contentsOf: downloaded, encoding: .utf8), "Buy bread")

        let source = try XCTUnwrap(Bundle(for: ServerTests.self).url(forResource: "voice", withExtension: "ogg"))
        let recording = URL.temporaryDirectory.appending(path: "voice-\(UUID().uuidString).ogg")
        try FileManager.default.copyItem(at: source, to: recording)
        let isSent = await direct.send(VoiceRecorder.Recording(url: recording, mimeType: "audio/ogg; codecs=opus", duration: 4,
                                                               waveform: [0, 0.5, 1]))
        XCTAssertTrue(isSent)
        try await wait("voice message received") { self.messages(his).last?.content.kind == "voice" }
        guard case .voice(let voice, let duration, let waveform) = messages(his).last?.content else { return XCTFail("Wrong content") }
        XCTAssertEqual(voice.mimeType, "audio/ogg; codecs=opus")
        XCTAssertEqual(duration, 4, accuracy: 0.01)
        XCTAssertEqual(waveform.count, 3)
        XCTAssertEqual(try XCTUnwrap(waveform.last), 1, accuracy: 0.01)
        let playable = try await loader.playable(voice)
        XCTAssertEqual(playable.pathExtension, "caf")

        for inbox in [inbox, samInbox] { await inbox.close() }
        for account in [account, samAccount] { await account.signOut() }
    }

    func testForwarding() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let studio = try await open("Studio Nord", in: inbox)
        try await wait("messages to forward") { self.messages(studio).count { $0.canBeForwarded } >= 4 }
        XCTAssertFalse(messages(studio).contains { $0.content.kind == "unsupported" && $0.canBeForwarded })
        let samAccount = try await signIn("sam")
        let samInbox = try await Inbox(account: samAccount)
        await samInbox.resume()
        let his = try await open("Demo", in: samInbox)

        let chosen = Array(messages(studio).filter(\.canBeForwarded).suffix(3))
        XCTAssertEqual(chosen.map(\.content.kind), ["voice", "file", "text"])
        let sam = try XCTUnwrap(inbox.forwardTargets.first { $0.name == "Sam" })
        let forwarding = Forwarding(messages: chosen, source: studio, inbox: inbox)
        await forwarding.send(to: [sam])
        XCTAssertEqual(forwarding.progress, [sam.id: .sent])
        try await wait("copies received, in order") { self.messages(his).suffix(3).map(\.content.kind) == ["voice", "file", "text"] }
        XCTAssertEqual(messages(his).last?.plainText, chosen.last?.plainText)
        // Sending again does nothing for a chat that has everything.
        let count = messages(his).count
        await forwarding.send(to: [sam])
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(messages(his).count, count)
        // The copy of a voice message still plays.
        guard case .voice(let voice, _, _) = messages(his).suffix(3).first?.content else { return XCTFail("Wrong content") }
        _ = try await MediaLoader(client: samAccount.client).playable(voice)

        for inbox in [inbox, samInbox] { await inbox.close() }
        for account in [account, samAccount] { await account.signOut() }
    }

    func testNetworkTroubleAndRecovery() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        try await wait("Instagram trouble") { inbox.problem(with: .instagram)?.kind == .signedOut }
        XCTAssertNil(inbox.problem(with: .whatsapp))
        XCTAssertEqual(inbox.problems.map(\.network), [.instagram])

        let botAccount = try await signIn("instagrambot")
        let botInbox = try await Inbox(account: botAccount)
        await botInbox.resume()
        let chat = try await open("Demo", in: botInbox)
        chat.draft.text = "State update for demo: `CONNECTED`"
        await chat.send()
        try await wait("recovery") { inbox.problem(with: .instagram) == nil }
        // Leave the server as the interface tests expect it.
        chat.draft.text = "State update for demo: `BAD_CREDENTIALS`"
        await chat.send()
        try await wait("trouble again") { inbox.problem(with: .instagram) != nil }

        for inbox in [inbox, botInbox] { await inbox.close() }
        for account in [account, botAccount] { await account.signOut() }
    }

    func testTyping() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let mine = try await open("Lea Petit", in: inbox)
        let leaAccount = try await signIn("whatsapp_2")
        var typing: [String] = []
        let task = Task { for await names in inbox.typing(in: mine.chat.id) { typing = names } }
        try await setTyping(true, leaAccount, in: mine.chat.id)
        try await wait("typing") { typing == ["Lea Petit"] }
        try await setTyping(false, leaAccount, in: mine.chat.id)
        try await wait("typing stopped") { typing.isEmpty }
        task.cancel()

        await inbox.close()
        for account in [account, leaAccount] { await account.signOut() }
    }

    func testStartingAChat() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        try await wait("bridge chats") { inbox.searchableNetworks.contains(.whatsapp) && inbox.searchableNetworks.contains(.messenger) }

        let search = PersonSearch(network: .messenger, inbox: inbox)
        search.text = "june"
        await search.search()
        guard case .found(let people) = search.state else { return XCTFail("Unexpected state: \(search.state)") }
        XCTAssertEqual(people.map(\.name), ["June Park", "June Palmer"])
        search.text = "nobody"
        XCTAssertEqual(search.state, .idle)
        await search.search()
        XCTAssertEqual(search.state, .found([]))

        search.network = .whatsapp
        XCTAssertEqual(search.text, "")
        search.text = "202 555 0143"
        await search.search()
        XCTAssertNotNil(search.inputProblem)
        search.text = "+1 (202) 555-0143"
        await search.search()
        guard case .found(let found) = search.state, let june = found.first else { return XCTFail("Unexpected state: \(search.state)") }
        let opened = await search.open(june)
        let id = try XCTUnwrap(opened)
        try await wait("the new chat's details") { inbox.chat(id)?.contactId == june.id }
        XCTAssertEqual(inbox.chat(id)?.network, .whatsapp)
        XCTAssertEqual(search.existingChat(with: june)?.id, id)

        await inbox.close()
        await account.signOut()
    }

    func testAcceptingAMessageRequest() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        try await wait("the request") { inbox.requests.contains { $0.name == "Lee Ng" } }
        let request = try await open("Lee Ng", in: inbox)
        XCTAssertTrue(request.isRequest)
        XCTAssertEqual(request.requestAnswer, .button)

        await inbox.setArchived(request.chat, true)
        try await wait("hidden") { inbox.hiddenRequests.contains { $0.name == "Lee Ng" } && !inbox.requests.contains { $0.name == "Lee Ng" } }
        await inbox.setArchived(request.chat, false)
        try await wait("back") { inbox.requests.contains { $0.name == "Lee Ng" } }

        await request.acceptRequest()
        XCTAssertEqual(request.acceptance, .pending)
        XCTAssertFalse(request.isRequest)
        XCTAssertTrue(inbox.acceptedChats.contains { $0.name == "Lee Ng" })
        await inbox.close()
        await account.signOut()
    }

    func testPeopleAndMentionsInAGroup() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let mine = try await open("Weekend hike", in: inbox)
        let people = try await inbox.people(in: mine.chat.id)
        XCTAssertEqual(people.map(\.name), ["Demo", "Chloe", "Marc"])
        XCTAssertEqual(people.map(\.isMe), [true, false, false])
        try await wait("people for suggestions") { mine.people == .loaded(people) }
        XCTAssertTrue(messages(mine).contains { $0.plainText == "@Demo can you drive?" && $0.mentions.map(\.name) == ["Demo"] })

        let chloeAccount = try await signIn("messenger_1")
        let chloeInbox = try await Inbox(account: chloeAccount)
        await chloeInbox.resume()
        let hers = try await open("Weekend hike", in: chloeInbox)

        mine.draft.text = "Thanks @chl"
        XCTAssertEqual(mine.mentionSuggestions.map(\.name), ["Chloe"])
        mine.draft.insertMention(try XCTUnwrap(mine.mentionSuggestions.first))
        XCTAssertEqual(mine.draft.text, "Thanks @Chloe ")
        mine.draft.text += "& co"
        await mine.send()
        try await wait("the mention") { self.messages(hers).last?.mentions.first?.userId == "@messenger_1:localhost" }
        XCTAssertEqual(messages(hers).last?.plainText, "Thanks @Chloe & co")

        for inbox in [inbox, chloeInbox] { await inbox.close() }
        for account in [account, chloeAccount] { await account.signOut() }
    }

    /// Asks the server directly: tests can't link the SDK's own types, and the app doesn't send this.
    private func setTyping(_ isTyping: Bool, _ account: MatrixAccount, in chatId: String) async throws {
        func escaped(_ id: String) -> String { id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id }
        let base = account.stored.homeserverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let path = "/_matrix/client/v3/rooms/\(escaped(chatId))/typing/\(escaped(account.stored.userId))"
        var request = URLRequest(url: try XCTUnwrap(URL(string: base + path)))
        request.httpMethod = "PUT"
        request.setValue("Bearer \(account.stored.accessToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = Data(#"{"typing": \#(isTyping), "timeout": 30000}"#.utf8)
        let (_, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
    }

    func testSearchFindsAndOpensOldMessages() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let chat = try await open("Tom Weber", in: inbox)
        for _ in 0..<12 where messages(chat).count < 120 {
            await chat.loadHistory()
            try await Task.sleep(for: .milliseconds(200))
        }
        // Indexing runs in the background, so ask again until it has caught up.
        for _ in 0..<30 where !inbox.search.hits.contains(where: { $0.text == "Message number 17" }) {
            await inbox.search.search("number 17")
            try await Task.sleep(for: .milliseconds(300))
        }
        XCTAssertFalse(inbox.search.hasFailed)
        let hit = try XCTUnwrap(inbox.search.hits.first { $0.text == "Message number 17" })
        XCTAssertEqual(hit.chatId, chat.chat.id)
        XCTAssertFalse(inbox.search.hits.contains { $0.text == "Message number 120" })
        await inbox.search.search("trai: \"lak")
        try await wait("the start of words") { inbox.search.hits.contains { $0.text == "Found this lake near the trail." } }
        await inbox.search.search("")
        try await wait("cleared results") { inbox.search.hits.isEmpty }

        let old = try await inbox.openConversation(chat.chat, at: hit.eventId)
        try await wait("messages around the hit") { self.messages(old).contains { $0.eventId == hit.eventId } }
        XCTAssertFalse(messages(old).contains { $0.plainText == "Message number 120" })
        for _ in 0..<12 where !messages(old).contains(where: { $0.plainText == "Message number 120" }) {
            await old.loadNewer()
            try await Task.sleep(for: .milliseconds(200))
        }
        XCTAssertTrue(messages(old).contains { $0.plainText == "Message number 120" })

        await inbox.close()
        await account.signOut()
    }

    func testLowPriorityIsKeptInTheAccount() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        try await wait("Lea in the list") { inbox.chats.contains { $0.name == "Lea Petit" } }
        var lea: Chat { inbox.chats.first { $0.name == "Lea Petit" }! }
        func ids(_ folder: InboxSections.Folder) -> Set<String> {
            let sections = InboxSections(chats: inbox.acceptedChats, folder: folder)
            return Set((sections.unread + sections.recent).map(\.id))
        }

        let isMoved = await inbox.perform(.lowPriority, on: lea)
        XCTAssertTrue(isMoved)
        XCTAssertEqual(lea.place, .lowPriority)
        XCTAssertTrue(ids(.lowPriority).contains(lea.id))
        XCTAssertFalse(ids(.inbox).contains(lea.id))
        XCTAssertFalse(ids(.archived).contains(lea.id))

        // It follows the account, and the archive takes its place.
        let second = try await signIn()
        let secondInbox = try await Inbox(account: second)
        await secondInbox.resume()
        try await wait("low priority elsewhere") { secondInbox.chats.contains { $0.name == "Lea Petit" && $0.isLowPriority } }
        let before = lea
        await inbox.setArchived(lea, true)
        try await wait("archived") { lea.place == .archive && !lea.isLowPriority }
        await inbox.move(before, to: before.place)
        try await wait("back in low priority") { lea.place == .lowPriority }
        await inbox.perform(.lowPriority, on: lea)
        try await wait("back in the inbox") { lea.place == .inbox }

        for inbox in [inbox, secondInbox] { await inbox.close() }
        for account in [account, second] { await account.signOut() }
    }

    func testSnoozedChatsComeBack() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        try await wait("Lea in the list") { inbox.chats.contains { $0.name == "Lea Petit" } }
        var lea: Chat { inbox.chats.first { $0.name == "Lea Petit" }! }

        await inbox.snooze(lea, until: .now.addingTimeInterval(4), alerts: true)
        XCTAssertNotNil(lea.snoozedUntil)
        XCTAssertEqual(inbox.snoozedChats.map(\.id), [lea.id])
        XCTAssertFalse(InboxSections(chats: inbox.acceptedChats).unread.contains(lea))
        try await wait("the end of the snooze") { lea.snoozeEnded != nil }
        XCTAssertEqual(InboxSections(chats: inbox.acceptedChats).unread.first?.id, lea.id)
        XCTAssertTrue(inbox.snoozedChats.isEmpty)

        let conversation = try await open("Lea Petit", in: inbox)
        try await wait("an ordinary chat again") { lea.snoozeEnded == nil }
        await conversation.close()
        await inbox.close()
        await account.signOut()
    }

    func testLinkPreviews() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let sam = try await open("Sam", in: inbox)
        try await wait("the links") { self.messages(sam).count { $0.previewedLink != nil } >= 2 }
        let links = messages(sam).filter { $0.previewedLink != nil }
        XCTAssertEqual(links.compactMap(\.attachedPreview?.title), ["Trains to the lake"])

        let page = try XCTUnwrap(links.first { $0.attachedPreview == nil }?.previewedLink)
        let loader = MediaLoader(client: account.client)
        let mayLoad = await sam.mayLoadLinkPreviews()
        XCTAssertTrue(mayLoad)
        let loaded = await loader.preview(of: page)
        let preview = try XCTUnwrap(loaded)
        XCTAssertEqual(preview.title, "Six walks near the lake")
        XCTAssertEqual(preview.summary, "A guide to the quiet trails above the water.")
        XCTAssertEqual(loader.cachedPreview(of: page), preview)
        let source = try XCTUnwrap(preview.picture)
        let picture = await loader.image(source, size: 900)
        XCTAssertNotNil(picture)

        // The owner of a page could tell that you read the message.
        inbox.settings.visitPrivately(sam.chat.id)
        let mayLoadPrivately = await sam.mayLoadLinkPreviews()
        XCTAssertFalse(mayLoadPrivately)
        await sam.close()
        await inbox.close()
        await account.signOut()
    }

    func testIncognitoReadsWithoutTellingAnyone() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let mine = try await open("Lea Petit", in: inbox)
        let leaAccount = try await signIn("whatsapp_2")
        let leaInbox = try await Inbox(account: leaAccount)
        await leaInbox.resume()
        let hers = try await open("Demo", in: leaInbox)
        func isRead(_ text: String) -> Bool { messages(hers).contains { $0.plainText == text && $0.readAt != nil } }

        let isSaved = await inbox.settings.setIncognito(mine.chat.id, true)
        XCTAssertTrue(isSaved)
        hers.draft.text = "Just for you"
        await hers.send()
        try await wait("the message") { self.messages(mine).last?.plainText == "Just for you" }
        try await wait("an unread chat") { inbox.chat(mine.chat.id)?.isUnread == true }
        await mine.markRead()
        try await wait("a read chat") { inbox.chat(mine.chat.id)?.isUnread == false }
        try await Task.sleep(for: .seconds(2))
        XCTAssertFalse(isRead("Just for you"))

        // Without a choice of its own, the chat follows the app.
        await inbox.settings.setIncognito(mine.chat.id, nil)
        XCTAssertFalse(inbox.settings.isIncognito(mine.chat.id))
        hers.draft.text = "For everyone"
        await hers.send()
        try await wait("the next message") { self.messages(mine).last?.plainText == "For everyone" }
        await mine.markRead()
        try await wait("a read receipt") { isRead("For everyone") }

        // One private visit, which going to one of the chat's messages doesn't end. The next visit does.
        inbox.settings.visitPrivately(mine.chat.id)
        await inbox.prepareConversation(mine.chat.id)
        let visit = try await open("Lea Petit", in: inbox)
        inbox.settings.beginVisit(to: mine.chat.id, at: "$message")
        XCTAssertTrue(inbox.settings.isIncognito(mine.chat.id))
        hers.draft.text = "This once"
        await hers.send()
        try await wait("the last message") { self.messages(visit).last?.plainText == "This once" }
        await visit.markRead()
        try await wait("a read chat again") { inbox.chat(mine.chat.id)?.isUnread == false }
        try await Task.sleep(for: .seconds(2))
        XCTAssertFalse(isRead("This once"))
        await visit.close()
        inbox.settings.beginVisit(to: mine.chat.id, at: nil)
        XCTAssertFalse(inbox.settings.isIncognito(mine.chat.id))

        for inbox in [inbox, leaInbox] { await inbox.close() }
        for account in [account, leaAccount] { await account.signOut() }
    }

    func testSharedReels() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let nina = try await open("Nina Roy", in: inbox)
        func message(_ name: String) -> Message? { messages(nina).first { $0.post?.url.path().contains(name) == true } }
        try await wait("both reels") { message("Abc123") != nil && message("Def456") != nil }
        let (preview, reel) = (try XCTUnwrap(message("Def456")), try XCTUnwrap(message("Abc123")))
        XCTAssertEqual(preview.content.kind, "image")
        XCTAssertEqual(preview.plainText, "@northtrails\nSunrise above the clouds")
        XCTAssertEqual(reel.plainText, "Reel")
        XCTAssertEqual(reel.post?.url.absoluteString, "https://www.instagram.com/reel/Abc123/?id=1")

        guard case .video(let file, _, _, _, let caption) = reel.content else { return XCTFail("Wrong content") }
        XCTAssertNil(caption)
        let player = InlinePlayer()
        await player.toggle(reel.id, mimeType: file.mimeType) { try await inbox.media.download(file) }
        XCTAssertNil(player.failedId)
        try await wait("the reel playing") { player.progress > 0 }
        player.pause(unlessIn: [reel.id])
        XCTAssertTrue(player.isPlaying)
        player.pause(unlessIn: [preview.id])
        XCTAssertFalse(player.isPlaying)
        player.stop()

        await inbox.close()
        await account.signOut()
    }

    func testHistoryLoadsCompletely() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        let conversation = try await open("Tom Weber", in: inbox)
        for _ in 0..<12 where messages(conversation).count < 120 {
            await conversation.loadHistory()
            try await Task.sleep(for: .milliseconds(200))
        }
        XCTAssertEqual(messages(conversation).map(\.plainText), (1...120).map { "Message number \($0)" })
        await inbox.close()
        await account.signOut()
    }

    func testChatActions() async throws {
        let account = try await signIn()
        let inbox = try await Inbox(account: account)
        await inbox.resume()
        try await wait("Sam in the list") { inbox.chats.contains { $0.name == "Sam" && $0.isUnread } }
        var sam: Chat { inbox.chats.first { $0.name == "Sam" }! }

        await inbox.perform(.read, on: sam)
        try await wait("read") { !sam.isUnread }
        await inbox.perform(.read, on: sam)
        try await wait("marked as unread") { sam.isMarkedUnread }
        await inbox.setFavourite(sam, true)
        try await wait("favourite") { sam.isFavourite }
        await inbox.setArchived(sam, true)
        try await wait("archived") { sam.isArchived }
        await inbox.setMuted(sam, true)
        try await wait("muted") { sam.isMuted }
        await inbox.setMuted(sam, false)
        try await wait("unmuted") { !sam.isMuted }

        await inbox.close()
        await account.signOut()
    }
}

private extension Message.Content {
    var kind: String { String(describing: self).prefix { $0 != "(" }.description }
}
