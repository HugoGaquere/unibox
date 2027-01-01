import XCTest
@testable import Unibox

/// Runs against the throwaway Synapse that `ci/start_synapse.sh` starts and fills.
@MainActor
final class ServerTests: XCTestCase {
    private func server() throws -> String {
        guard let server = ProcessInfo.processInfo.environment["UNIBOX_TEST_SERVER"] else {
            throw XCTSkip("UNIBOX_TEST_SERVER is not set")
        }
        return server
    }

    private func loadChats(_ inbox: Inbox) async throws -> [Chat] {
        await inbox.resume()
        for _ in 0..<150 {
            if inbox.chats.count == 4, inbox.chats.allSatisfy({ !$0.preview.isEmpty }) { break }
            try await Task.sleep(for: .milliseconds(200))
        }
        return inbox.chats
    }

    func testSignInLoadsChatsAndSessionRestores() async throws {
        let account = try await MatrixAccount.signIn(server: server(), username: "demo", password: "demo-password")
        let inbox = try await Inbox(client: account.client)
        let chats = try await loadChats(inbox)
        let networks = Dictionary(uniqueKeysWithValues: chats.map { ($0.name, $0.network) })
        XCTAssertEqual(networks, ["Alice Martin": .whatsapp, "Studio Nord": .instagram,
                                  "Weekend hike": .messenger, "Sam": .matrix])
        XCTAssertEqual(chats.first { $0.name == "Alice Martin" }?.preview, "See you at eight!")
        XCTAssertEqual(inbox.networks, [.whatsapp, .instagram, .messenger, .matrix])
        await inbox.close()

        try SessionStore.save(account.stored)
        let stored = try XCTUnwrap(SessionStore.load())
        XCTAssertEqual(stored, account.stored)
        let restored = try await MatrixAccount.restore(stored)
        let restoredInbox = try await Inbox(client: restored.client)
        let restoredChats = try await loadChats(restoredInbox)
        XCTAssertEqual(restoredChats.count, 4)
        await restoredInbox.close()
        await restored.signOut()
        SessionStore.clear()
        XCTAssertNil(SessionStore.load())
    }

    func testWrongPasswordIsExplained() async throws {
        do {
            _ = try await MatrixAccount.signIn(server: server(), username: "demo", password: "nope")
            XCTFail("Signing in should have failed")
        } catch let error where !(error is XCTSkip) {
            XCTAssertEqual(friendlyMessage(for: error), "Wrong username or password.")
        }
    }
}
