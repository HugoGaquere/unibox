import XCTest
@testable import Unibox

final class UnitTests: XCTestCase {
    func testDetectsNetworkFromBridgedContactsAndBots() {
        XCTAssertEqual(Network.detect(userIds: ["@me:example.org", "@whatsapp_123:example.org"]), .whatsapp)
        XCTAssertEqual(Network.detect(userIds: ["@instagrambot:example.org"]), .instagram)
        XCTAssertEqual(Network.detect(userIds: ["@messenger_42:example.org"]), .messenger)
        XCTAssertTrue(Network.isBridgeBot("@whatsappbot:example.org"))
        XCTAssertFalse(Network.isBridgeBot("@whatsapp_123:example.org"))
    }

    func testOrdinaryUsersAreNotMistakenForBridges() {
        XCTAssertEqual(Network.detect(userIds: []), .matrix)
        XCTAssertEqual(Network.detect(userIds: ["@signalman:example.org", "@bob:whatsapp_.org"]), .matrix)
    }

    func testListChanges() {
        var list = [1, 2, 3]
        let steps: [(ListChange<Int>, [Int])] = [
            (.append([4, 5]), [1, 2, 3, 4, 5]),
            (.pushFront(0), [0, 1, 2, 3, 4, 5]),
            (.set(1, 9), [0, 9, 2, 3, 4, 5]),
            (.remove(0), [9, 2, 3, 4, 5]),
            (.insert(5, 6), [9, 2, 3, 4, 5, 6]),
            (.truncate(3), [9, 2, 3]),
            (.popFront, [2, 3]),
            (.popBack, [2]),
            (.pushBack(7), [2, 7]),
            (.remove(5), [2, 7]),
            (.reset([8]), [8]),
            (.clear, []),
            (.popFront, []),
        ]
        for (change, expected) in steps {
            list.apply(change)
            XCTAssertEqual(list, expected)
        }
    }

    // MARK: - Inbox

    private func chat(_ id: String, _ network: Network = .whatsapp, unread: Int = 0) -> Chat {
        Chat(id: id, name: id, network: network, preview: "", date: nil, unreadCount: unread)
    }

    func testInboxShowsEachChatOnceWithUnreadFirst() {
        var muted = chat("muted", unread: 5); muted.isMuted = true
        var reminder = chat("reminder"); reminder.isMarkedUnread = true
        var archived = chat("archived", unread: 1); archived.isArchived = true
        var invite = chat("invite", unread: 1); invite.isInvite = true
        var bot = chat("bot", unread: 1); bot.isBridgeChat = true
        var star = chat("star", .instagram); star.isFavourite = true
        let chats = [chat("read"), muted, chat("new", unread: 2), reminder, archived, invite, bot, star]

        let inbox = InboxSections(chats: chats)
        XCTAssertEqual(inbox.unread.map(\.id), ["new", "reminder"])
        XCTAssertEqual(inbox.recent.map(\.id), ["read", "muted", "star"])
        XCTAssertEqual(InboxSections(chats: chats, network: .instagram).recent.map(\.id), ["star"])
        XCTAssertEqual(InboxSections(chats: chats, folder: .favourites).recent.map(\.id), ["star"])
        XCTAssertEqual(InboxSections(chats: chats, folder: .archived).unread.map(\.id), ["archived"])
    }

    // MARK: - What each network allows

    func testRulesFollowWhatTheBridgeAnnounces() throws {
        let json = #"{"reply":2,"reaction":1,"edit":2,"edit_max_age":900,"delete":-1,"max_text_length":1000,"file":{"m.image":{}}}"#
        let features = try JSONDecoder().decode(RoomFeatures.self, from: Data(json.utf8))
        let rules = ChatRules(isBridged: true, features: features)
        let now = Date.now
        XCTAssertTrue(rules.canReply)
        XCTAssertTrue(rules.canReact)
        XCTAssertTrue(rules.canEdit(sentAt: now.addingTimeInterval(-60), now: now))
        XCTAssertFalse(rules.canEdit(sentAt: now.addingTimeInterval(-901), now: now))
        XCTAssertFalse(rules.canDelete(sentAt: now, now: now))
        XCTAssertEqual(rules.maxTextLength, 1000)
    }

    /// Each bridge files its announcement under its own name.
    func testFeaturesAreFoundWhateverTheBridgeIsCalled() throws {
        let json = #"""
            {"pos": "1/s2", "lists": {}, "rooms": {
              "!a:x": {"required_state": [{"type": "com.beeper.room_features", "state_key": "x/whatsapp", "content": {"reply": 2}}]},
              "!b:x": {"required_state": [{"type": "com.beeper.room_features", "state_key": "x/meta", "content": {"reply": "odd"}},
                                          {"type": "m.room.name", "state_key": "", "content": {}}]},
              "!c:x": {"bump_stamp": 4}}}
            """#
        let changes = try JSONDecoder().decode(BridgeInfo.Changes.self, from: Data(json.utf8))
        XCTAssertEqual(changes.pos, "1/s2")
        XCTAssertEqual(changes.rooms?["!a:x"]?.requiredState?.first?.features?.reply, 2)
        XCTAssertEqual(changes.rooms?["!b:x"]?.requiredState?.compactMap(\.features).count, 0)
    }

    func testUnknownBridgesGetPlainTextAndMatrixGetsEverything() {
        let unknown = ChatRules(isBridged: true, features: nil)
        XCTAssertFalse(unknown.canReply || unknown.canReact || unknown.canEdit(sentAt: .now) || unknown.canDelete(sentAt: .now))
        let matrix = ChatRules(isBridged: false, features: nil)
        XCTAssertTrue(matrix.canReply && matrix.canReact && matrix.canEdit(sentAt: .distantPast) && matrix.canDelete(sentAt: .distantPast))
    }

    // MARK: - Conversation rows

    private func message(_ id: String, from sender: String, at seconds: TimeInterval, isOwn: Bool = false) -> ConversationRow.Item {
        .message(Message(id: id, reference: .eventId(eventId: id), senderId: sender, senderName: sender, isOwn: isOwn,
                         date: Date(timeIntervalSince1970: seconds), content: .text(AttributedString(id)), plainText: id))
    }

    func testRowsGroupMessagesAndCountNewOnes() {
        let rows = ConversationRow.rows(from: [
            .day(id: "empty day", date: .now), .hidden,
            .day(id: "day", date: .now),
            message("1", from: "a", at: 0), .hidden, message("2", from: "a", at: 10),
            message("3", from: "a", at: 1000),
            .unread(id: "marker"),
            message("4", from: "a", at: 1001), message("5", from: "me", at: 1002, isOwn: true),
        ])
        XCTAssertEqual(rows.map(\.id), ["day", "1", "2", "3", "marker", "4", "5"])
        let runs = rows.compactMap { row -> String? in
            guard case .message(_, let starts, let ends) = row else { return nil }
            return (starts ? "s" : "-") + (ends ? "e" : "-")
        }
        XCTAssertEqual(runs, ["s-", "-e", "se", "se", "se"])
        XCTAssertEqual(rows[4], .unread(id: "marker", count: 1))
    }

    func testNothingNewMeansNoDivider() {
        let rows = ConversationRow.rows(from: [message("1", from: "a", at: 0), .unread(id: "marker"),
                                               message("2", from: "me", at: 1, isOwn: true)])
        XCTAssertEqual(rows.map(\.id), ["1", "2"])
    }

    func testLinksAreTappable() {
        let text = Message.linked("See https://example.org/a and 👍 more")
        XCTAssertEqual(text.runs.compactMap(\.link), [URL(string: "https://example.org/a")!])
        XCTAssertEqual(String(text.characters), "See https://example.org/a and 👍 more")
    }
}
