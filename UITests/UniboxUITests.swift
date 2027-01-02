import XCTest

/// Uses the real app on the throwaway server, and keeps a screenshot of each screen.
final class UniboxUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        XCUIDevice.shared.appearance = .light
    }

    private func launch(textSize: String? = nil, isDark: Bool = false, transcript: String? = nil) throws {
        let environment = ProcessInfo.processInfo.environment
        guard let server = environment["UNIBOX_TEST_SERVER"] else { throw XCTSkip("UNIBOX_TEST_SERVER is not set") }
        app.launchEnvironment = ["UNIBOX_DEMO_SERVER": server, "UNIBOX_DEMO_USER": "demo", "UNIBOX_DEMO_PASSWORD": "demo-password"]
        if let transcript { app.launchEnvironment["UNIBOX_DEMO_TRANSCRIPT"] = transcript }
        app.launchArguments = []
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
        // Pip's own setting, because the simulator doesn't always follow a change of the system's.
        if isDark { app.launchArguments += ["-appearance", "dark"] }
        app.launch()
        // Large text leaves room for only one or two chats.
        XCTAssertTrue((textSize == nil ? chat("Alice Martin") : text(containing: "Instagram needs attention")).waitForExistence(timeout: 90))
        // Rows move until every chat and the warning about Instagram are there, and a tap could miss.
        XCTAssertTrue(text(containing: "Instagram needs attention").waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1)
    }

    private func chat(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// A chat's row, scrolled clear of the search bar and the edge of the screen, where iOS keeps touches for itself.
    private func row(_ name: String) -> XCUIElement {
        let row = chat(name)
        _ = row.waitForExistence(timeout: 5)
        for _ in 0..<8 {
            if row.exists, row.frame.maxY <= app.frame.height - 120 { break }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -200)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        return row
    }

    private func text(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func capture(_ name: String) {
        Thread.sleep(forTimeInterval: 1.5)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Touches and holds something until its menu shows. A busy simulator may get to the touch only after it has ended.
    /// Pip's log tells when that happened, and nothing else may come of it.
    private func hold(_ element: XCUIElement, for item: XCUIElement) {
        element.press(forDuration: 1.2)
        if item.waitForExistence(timeout: 5) { return }
        print("The long press was missed")
        capture("missed-long-press")
        XCTAssertTrue(element.isHittable, "The long press opened something else")
        element.press(forDuration: 1.2)
        XCTAssertTrue(item.waitForExistence(timeout: 5))
    }

    // MARK: - The test server

    /// Asks the server as one of its users.
    @discardableResult
    private func call(_ method: String, _ path: String, token: String? = nil, _ body: [String: Any]? = nil) throws -> [String: Any] {
        let server = try XCTUnwrap(ProcessInfo.processInfo.environment["UNIBOX_TEST_SERVER"])
        var request = URLRequest(url: try XCTUnwrap(URL(string: "\(server)/_matrix/client/v3/\(path)")))
        request.httpMethod = method
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        var result: Result<[String: Any], Error> = .success([:])
        let answered = expectation(description: path)
        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error { result = .failure(error) }
            if let data, let answer = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { result = .success(answer) }
            answered.fulfill()
        }.resume()
        wait(for: [answered], timeout: 20)
        return try result.get()
    }

    private func signIn(_ user: String) throws -> String {
        let answer = try call("POST", "login", ["type": "m.login.password", "password": "\(user)-password",
                                                "identifier": ["type": "m.id.user", "user": user]])
        return try XCTUnwrap(answer["access_token"] as? String)
    }

    /// What Pip keeps in the account about chats. Tests share a server, so each starts without any.
    private static let chatSettings = "user/%40demo%3Alocalhost/account_data/io.github.hugogaquere.unibox.chats"

    private func forgetChatSettings() throws {
        guard ProcessInfo.processInfo.environment["UNIBOX_TEST_SERVER"] != nil else { throw XCTSkip("UNIBOX_TEST_SERVER is not set") }
        try call("PUT", Self.chatSettings, token: signIn("demo"), [:])
    }

    private func button(_ start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    private func back() { app.navigationBars.buttons.firstMatch.tap() }

    // MARK: - Tests

    func testLowPriority() throws {
        try forgetChatSettings()
        try launch()
        hold(row("Weekend hike"), for: app.buttons["Low Priority"])
        capture("row-menu")
        app.buttons["Low Priority"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 10))
        XCTAssertTrue(chat("Weekend hike").waitForNonExistence(timeout: 5))
        capture("low-priority-moved")

        app.buttons["Filter"].tap()
        XCTAssertTrue(app.buttons["Low Priority"].waitForExistence(timeout: 5))
        capture("folders")
        app.buttons["Low Priority"].tap()
        XCTAssertTrue(app.navigationBars["Low Priority"].waitForExistence(timeout: 5))
        XCTAssertTrue(chat("Weekend hike").waitForExistence(timeout: 5))
        capture("low-priority")
        back()

        // Only someone who needs you brings it back, until you have read it.
        let token = try signIn("messenger_2")
        let rooms = try XCTUnwrap(call("GET", "joined_rooms", token: token)["joined_rooms"] as? [String])
        let room = try XCTUnwrap(rooms.first?.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        try call("PUT", "rooms/\(room)/send/m.room.message/\(UUID().uuidString)", token: token, ["msgtype": "m.text", "body": "Anyone for coffee?"])
        XCTAssertFalse(chat("Weekend hike").waitForExistence(timeout: 4))
        try call("PUT", "rooms/\(room)/send/m.room.message/\(UUID().uuidString)", token: token,
                 ["msgtype": "m.text", "body": "Demo, can you bring mugs?", "m.mentions": ["user_ids": ["@demo:localhost"]]])
        XCTAssertTrue(chat("Weekend hike").waitForExistence(timeout: 20))
        capture("low-priority-mention")
        row("Weekend hike").tap()
        XCTAssertTrue(text(containing: "can you bring mugs?").waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        back()
        XCTAssertTrue(chat("Weekend hike").waitForNonExistence(timeout: 20))

        app.buttons["Filter"].tap()
        app.buttons["Low Priority"].tap()
        hold(row("Weekend hike"), for: app.buttons["Move to Inbox"])
        app.buttons["Move to Inbox"].tap()
        XCTAssertTrue(app.staticTexts["No low priority chats"].waitForExistence(timeout: 10))
        capture("low-priority-empty")
        back()
        XCTAssertTrue(chat("Weekend hike").waitForExistence(timeout: 10))
    }

    func testSnooze() throws {
        try forgetChatSettings()
        try launch()
        row("Studio Nord").tap()
        XCTAssertTrue(app.navigationBars.buttons["More"].waitForExistence(timeout: 20))
        app.navigationBars.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Snooze"].waitForExistence(timeout: 5))
        app.buttons["Snooze"].tap()
        XCTAssertTrue(button("Tomorrow").waitForExistence(timeout: 5))
        capture("snooze")
        button("Tomorrow").tap()
        XCTAssertTrue(app.navigationBars["Snooze until"].waitForExistence(timeout: 5))
        capture("snooze-time")
        // The back button is also labelled "Snooze".
        app.navigationBars["Snooze until"].buttons["confirm-snooze"].tap()
        // The system only asks the first time.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssertTrue(app.navigationBars["Snooze until"].waitForNonExistence(timeout: 10))
        back()
        XCTAssertTrue(app.buttons["Filter"].waitForExistence(timeout: 10))
        XCTAssertTrue(chat("Studio Nord").waitForNonExistence(timeout: 10))

        app.buttons["Filter"].tap()
        XCTAssertTrue(app.buttons["Snoozed"].waitForExistence(timeout: 5))
        app.buttons["Snoozed"].tap()
        let snoozedRow = button("Studio Nord snoozed until Tomorrow")
        XCTAssertTrue(snoozedRow.waitForExistence(timeout: 10))
        capture("snoozed")
        snoozedRow.tap()
        XCTAssertTrue(app.buttons["Change time"].waitForExistence(timeout: 5))
        capture("snoozed-menu")
        app.buttons["Change time"].tap()
        XCTAssertTrue(app.navigationBars["Snooze until"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()

        // As if it was tomorrow.
        let token = try signIn("demo")
        var settings = try call("GET", Self.chatSettings, token: token)
        var snoozed = try XCTUnwrap(settings["snoozed"] as? [String: [String: Any]])
        for id in snoozed.keys { snoozed[id]?["end"] = Int(Date.now.timeIntervalSince1970 * 1000) - 60_000 }
        settings["snoozed"] = snoozed
        try call("PUT", Self.chatSettings, token: token, settings)
        try launch()
        XCTAssertTrue(text(containing: "Snooze ended").waitForExistence(timeout: 20))
        capture("snooze-ended")
        row("Studio Nord").tap()
        XCTAssertTrue(text(containing: "Thanks for the photos").waitForExistence(timeout: 20))
        back()
        XCTAssertTrue(text(containing: "Snooze ended").waitForNonExistence(timeout: 10))
        XCTAssertTrue(chat("Studio Nord").exists)
    }

    func testIncognito() throws {
        try forgetChatSettings()
        defer { try? forgetChatSettings() }
        try launch()
        app.buttons["Settings"].tap()
        button("Privacy").tap()
        let toggle = app.switches["Incognito"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        // The switch itself, because the rest of its row may not react.
        (toggle.switches.firstMatch.exists ? toggle.switches.firstMatch : toggle).tap()
        XCTAssertEqual(toggle.value as? String, "1")
        capture("privacy")
        // The inbox navigation bar is also in the accessibility tree, behind the sheet.
        app.navigationBars["Privacy"].buttons.firstMatch.tap()
        app.navigationBars["Settings"].buttons["Close"].tap()

        row("Alice Martin").tap()
        XCTAssertTrue(app.buttons["Change"].waitForExistence(timeout: 20))
        capture("incognito")
        app.buttons["More"].tap()
        XCTAssertTrue(text(containing: "Chat details").waitForExistence(timeout: 5))
        capture("incognito-menu")
        app.buttons["Chat details"].tap()
        XCTAssertTrue(app.navigationBars["Chat details"].waitForExistence(timeout: 5))
        back()
        XCTAssertTrue(app.buttons["Change"].waitForExistence(timeout: 5))
        app.buttons["Change"].tap()
        XCTAssertTrue(app.buttons["Use app setting"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Use app setting"].isSelected)
        app.buttons["Send read receipts"].tap()
        XCTAssertTrue(app.buttons["Send read receipts"].isSelected)
        capture("read-receipts")
        back()
        XCTAssertTrue(app.descendants(matching: .any)["composer"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Change"].waitForNonExistence(timeout: 5))
    }

    func testOpenInIncognito() throws {
        try forgetChatSettings()
        defer { try? forgetChatSettings() }
        try launch()
        hold(row("Alice Martin"), for: app.buttons["Open in Incognito"])
        capture("open-in-incognito")
        app.buttons["Open in Incognito"].tap()
        XCTAssertTrue(app.buttons["Change"].waitForExistence(timeout: 20))
        app.buttons["Change"].tap()
        XCTAssertTrue(text(containing: "for this visit only").waitForExistence(timeout: 5))
        capture("incognito-once")
        back()
        back()
        // Only that visit was private.
        row("Alice Martin").tap()
        XCTAssertTrue(app.descendants(matching: .any)["composer"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Change"].waitForNonExistence(timeout: 5))
    }

    func testLinkPreviews() throws {
        try launch()
        row("Sam").tap()
        XCTAssertTrue(button("Open localhost, Six walks near the lake").waitForExistence(timeout: 20))
        XCTAssertTrue(button("Open example.org, Trains to the lake").exists)
        capture("link-previews")
        back()
        app.buttons["Settings"].tap()
        button("Writing").tap()
        XCTAssertTrue(app.switches["Link previews"].waitForExistence(timeout: 5))
        capture("writing")
    }

    func testReels() throws {
        try launch()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Nina")
        XCTAssertTrue(button("Nina Roy").waitForExistence(timeout: 10))
        button("Nina Roy").tap()
        XCTAssertTrue(app.buttons["Play reel"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Open in Instagram"].firstMatch.exists)
        capture("reel")
        app.buttons["Play reel"].tap()
        XCTAssertTrue(app.buttons["Pause reel"].waitForExistence(timeout: 20))
        capture("reel-playing")
        app.buttons["Pause reel"].tap()
        XCTAssertTrue(app.buttons["Play reel"].waitForExistence(timeout: 5))
        hold(app.buttons["Play reel"], for: app.buttons["Forward"])
        capture("reel-actions")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.1)).tap()
        XCTAssertTrue(app.buttons["Forward"].waitForNonExistence(timeout: 5))

        // Out of sight it stops.
        app.buttons["Play reel"].tap()
        XCTAssertTrue(app.buttons["Pause reel"].waitForExistence(timeout: 20))
        // The test Instagram bridge is signed out, so scroll up into history without sending anything.
        let oldest = text(containing: "Trail number 1,")
        for _ in 0..<6 {
            if oldest.exists && oldest.isHittable { break }
            app.tables["messages"].swipeDown(velocity: .fast)
        }
        XCTAssertTrue(oldest.isHittable)
        XCTAssertFalse(app.buttons["Pause reel"].exists && app.buttons["Pause reel"].isHittable)
        capture("reel-out-of-sight")
        app.buttons["Latest messages"].tap()
        XCTAssertTrue(app.buttons["Play reel"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Play reel"].isHittable)
    }

    func testTranscript() throws {
        try launch(transcript: "Let\u{2019}s take the early train. We can meet at the station at eight.")
        row("Studio Nord").tap()
        XCTAssertTrue(app.buttons["Play voice message"].waitForExistence(timeout: 20))
        app.buttons["Play voice message"].tap()
        XCTAssertTrue(app.buttons["Transcribe"].waitForExistence(timeout: 10))
        app.buttons["Pause"].tap()
        capture("transcribe")
        app.buttons["Transcribe"].tap()
        XCTAssertTrue(text(containing: "Transcribing").waitForExistence(timeout: 5))
        XCTAssertTrue(text(containing: "We can meet at the station").waitForExistence(timeout: 20))
        capture("transcript")
        app.buttons["Hide transcript"].tap()
        XCTAssertTrue(app.buttons["Transcribe"].waitForExistence(timeout: 5))

        back()
        app.buttons["Stop"].tap()
        app.buttons["Settings"].tap()
        button("Voice and media").tap()
        XCTAssertTrue(button("Spoken language").waitForExistence(timeout: 5))
        capture("voice-settings")
        button("Spoken language").tap()
        XCTAssertTrue(button("French").waitForExistence(timeout: 10))
        button("French").tap()
        XCTAssertTrue(button("French").isSelected)
        capture("spoken-language")
        button("English").tap()
    }

    func testReadAndWrite() throws {
        try launch()
        capture("inbox")
        XCTAssertFalse(chat("WhatsApp bridge bot").exists)

        row("Alice Martin").tap()
        XCTAssertTrue(text(containing: "See you at eight!").waitForExistence(timeout: 20))
        capture("chat")

        hold(text(containing: "See you at eight!"), for: app.buttons["Reply"])
        capture("message-actions")
        app.buttons["Reply"].tap()

        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.tap()
        composer.typeText("I'll bring the coffee")
        capture("reply")
        app.buttons["Send"].tap()
        XCTAssertTrue(text(containing: "You, replying to Alice Martin, I'll bring the coffee").waitForExistence(timeout: 10))
        XCTAssertTrue(text(containing: "Sent to server").waitForExistence(timeout: 10))
        capture("sent")

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(text(containing: "You: I'll bring the coffee").waitForExistence(timeout: 10))
        capture("inbox-after")
    }

    func testOldMessagesStayInPlaceWhileScrolling() throws {
        try launch()
        row("Tom Weber").tap()
        let table = app.tables["messages"]
        XCTAssertTrue(table.waitForExistence(timeout: 20))
        capture("long-chat")
        // Rows exist for VoiceOver before they are on screen, so check that they can be touched.
        let first = text(containing: "Message number 1,")
        for _ in 0..<30 where !(first.exists && first.isHittable) { table.swipeDown(velocity: .fast) }
        XCTAssertTrue(first.isHittable)
        capture("oldest-messages")
        app.buttons["Latest messages"].tap()
        let latest = text(containing: "Message number 120,")
        XCTAssertTrue(latest.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(latest.isHittable)
        XCTAssertFalse(app.buttons["Latest messages"].exists)
        // Messages sent one after the other stay close together.
        XCTAssertEqual(latest.frame.minY - text(containing: "Message number 119,").frame.maxY, 3, accuracy: 1)
    }

    func testOtherScreens() throws {
        try launch()
        row("Weekend hike").tap()
        XCTAssertTrue(text(containing: "But I can bring lunch").waitForExistence(timeout: 20))
        capture("group")
        app.navigationBars.buttons.firstMatch.tap()

        hold(row("Studio Nord"), for: app.buttons["Archive"])
        capture("chat-actions")
        app.buttons["Favourite"].tap()

        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        capture("settings")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Storage")).firstMatch.tap()
        XCTAssertTrue(text(containing: "Used on this iPhone").waitForExistence(timeout: 10))
        capture("storage")
        app.navigationBars["Storage"].buttons.firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Appearance")).firstMatch.tap()
        app.buttons["Dark"].tap()
        capture("appearance-dark")
        app.buttons["System"].tap()
        app.navigationBars["Appearance"].buttons.firstMatch.tap()
        app.buttons["Close"].tap()

        try launch(isDark: true)
        capture("inbox-dark")
        row("Alice Martin").tap()
        XCTAssertTrue(text(containing: "See you at eight!").waitForExistence(timeout: 20))
        capture("chat-dark")
        hold(text(containing: "See you at eight!"), for: app.buttons["Reply"])
        capture("message-actions-dark")
        app.buttons["Reply"].tap()
        XCTAssertTrue(app.buttons["Cancel reply"].waitForExistence(timeout: 5))
        capture("reply-dark")
        app.buttons["Cancel reply"].tap()
        app.buttons["chat-header"].tap()
        XCTAssertTrue(app.navigationBars["Chat details"].waitForExistence(timeout: 5))
        capture("details-dark")
    }

    func testSwipeToArchiveAndUndo() throws {
        try launch()
        row("Studio Nord").swipeLeft()
        XCTAssertTrue(app.buttons["Archive"].waitForExistence(timeout: 5))
        capture("swipe-actions")
        app.buttons["Archive"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 10))
        XCTAssertTrue(chat("Studio Nord").waitForNonExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(chat("Studio Nord").waitForExistence(timeout: 10))

        app.buttons["Settings"].tap()
        button("Inbox").tap()
        button("Swipe actions").tap()
        XCTAssertTrue(button("Swipe left, first action, Archive").waitForExistence(timeout: 5))
        capture("swipe-settings")
        button("Swipe left, second action, Mute").tap()
        XCTAssertTrue(app.buttons["Favourite"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Archive"].exists)
        capture("swipe-picker")
        app.buttons["Favourite"].tap()
        XCTAssertTrue(button("Swipe left, second action, Favourite").waitForExistence(timeout: 5))
        app.buttons["Restore defaults"].tap()
        XCTAssertTrue(button("Swipe left, second action, Mute").waitForExistence(timeout: 5))
    }

    func testAppIcon() {
        // The icon arrives a moment after the app is installed.
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icon = springboard.icons["Pip"].firstMatch
        for _ in 0..<4 where !(icon.exists && icon.isHittable) { springboard.swipeLeft() }
        XCTAssertTrue(icon.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "home-screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testSignInScreen() {
        app.launchEnvironment = ["UNIBOX_DEMO_SIGNED_OUT": "1"]
        app.launch()
        XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Sign in"].isEnabled)
        capture("sign-in")
    }

    func testMedia() throws {
        try launch()
        row("Studio Nord").tap()
        XCTAssertTrue(app.buttons["Play video"].waitForExistence(timeout: 20))
        capture("media")
        app.buttons["Play voice message"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        capture("voice-playing")
        XCTAssertTrue(app.buttons["Play voice message"].waitForExistence(timeout: 10))

        text(containing: "opening-hours.txt").firstMatch.tap()
        XCTAssertTrue(text(containing: "Opening hours: 9 to 18").waitForExistence(timeout: 60))
        capture("file")
        // The system's file viewer names its button differently from one version to the next.
        let close = app.buttons.matching(NSPredicate(format: "label IN {'Done', 'Close', 'done', 'close'}")).firstMatch
        if close.waitForExistence(timeout: 5) { close.tap() } else {
            print("File viewer buttons:", app.buttons.allElementsBoundByIndex.map(\.label))
            app.swipeDown(velocity: .fast)
        }

        app.buttons["Add photos or files"].tap()
        XCTAssertTrue(app.buttons["Photos and videos"].waitForExistence(timeout: 5))
        capture("attach-menu")
    }

    func testPhotoViewer() throws {
        try launch()
        row("Alice Martin").tap()
        let photo = app.buttons["Photo"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        photo.tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 20))
        capture("photo")
        let picture = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo from'")).firstMatch
        picture.doubleTap()
        XCTAssertTrue(app.buttons["Fit to screen"].waitForExistence(timeout: 5))
        capture("photo-zoomed")
        app.buttons["Fit to screen"].tap()
        XCTAssertTrue(app.buttons["Zoom in"].waitForExistence(timeout: 5))
        picture.swipeDown()
        XCTAssertTrue(app.buttons["Zoom in"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(photo.isHittable)
    }

    func testForward() throws {
        try launch()
        row("Alice Martin").tap()
        let message = text(containing: "Still up for a hike on Sunday?")
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        hold(message, for: app.buttons["Select messages"])
        app.buttons["Select messages"].tap()
        XCTAssertTrue(app.buttons["Forward 1 message"].waitForExistence(timeout: 5))
        text(containing: "Absolutely. Where to?").tap()
        XCTAssertTrue(app.buttons["Forward 2 messages"].waitForExistence(timeout: 5))
        capture("select-messages")
        app.buttons["Forward 2 messages"].tap()
        XCTAssertTrue(app.navigationBars["Forward to"].waitForExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lea Petit'")).firstMatch.tap()
        capture("forward-to")
        app.buttons["Review · 1 chat"].tap()
        XCTAssertTrue(app.buttons["Forward to 1 chat"].waitForExistence(timeout: 5))
        capture("forward-review")
        app.buttons["Forward to 1 chat"].tap()
        XCTAssertTrue(text(containing: "Sent to server").waitForExistence(timeout: 30))
        capture("forward-sent")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["composer"].firstMatch.waitForExistence(timeout: 5))
    }

    func testSwipeToReplyAndReactions() throws {
        try launch()
        row("Alice Martin").tap()
        let message = text(containing: "See you at eight!")
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)

        // A short swipe does nothing, a longer one replies.
        func swipe(_ distance: CGFloat) {
            let start = message.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: distance, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        swipe(35)
        XCTAssertFalse(app.buttons["Cancel reply"].waitForExistence(timeout: 2))
        swipe(110)
        XCTAssertTrue(app.buttons["Cancel reply"].waitForExistence(timeout: 5))
        capture("swiped-to-reply")
        app.buttons["Cancel reply"].tap()

        message.doubleTap()
        let heart = app.buttons["❤️, 1"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10))
        capture("double-tapped")
        heart.tap()
        XCTAssertTrue(text(containing: "Who reacted").waitForExistence(timeout: 5))
        capture("who-reacted")
        text(containing: "Tap to remove").tap()
        XCTAssertTrue(heart.waitForNonExistence(timeout: 10))

        // Choosing a reaction closes the menu.
        hold(message, for: app.buttons["More reactions"])
        app.buttons["👍"].firstMatch.tap()
        XCTAssertTrue(app.buttons["More reactions"].waitForNonExistence(timeout: 5))
        let thumb = app.buttons["👍, 1"]
        XCTAssertTrue(thumb.waitForExistence(timeout: 10))
        capture("reaction-from-menu")
        thumb.tap()
        XCTAssertTrue(text(containing: "Who reacted").waitForExistence(timeout: 5))
        text(containing: "Tap to remove").tap()
        XCTAssertTrue(thumb.waitForNonExistence(timeout: 10))

        hold(message, for: app.buttons["More reactions"])
        app.buttons["More reactions"].tap()
        XCTAssertTrue(app.buttons["🎉"].waitForExistence(timeout: 5))
        capture("more-reactions")
        app.buttons["🎉"].tap()
        XCTAssertTrue(app.buttons["🎉, 1"].waitForExistence(timeout: 10))

        // The way back from the screen's edge still works.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 10))
        app.buttons["Settings"].tap()
        app.buttons["Writing"].tap()
        app.buttons["Quick reactions"].tap()
        XCTAssertTrue(app.buttons["🔥"].waitForExistence(timeout: 5))
        app.buttons["🔥"].tap()
        XCTAssertTrue(app.buttons["🔥, favourite 1"].waitForExistence(timeout: 5))
        capture("quick-reactions")
        app.buttons["Restore defaults"].tap()
        XCTAssertTrue(app.buttons["❤️, favourite 1"].waitForExistence(timeout: 5))
        capture("quick-reactions-restored")
    }

    func testDraftsRememberTheReply() throws {
        try launch()
        row("Alice Martin").tap()
        let message = text(containing: "See you at eight!")
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        hold(message, for: app.buttons["Reply"])
        app.buttons["Reply"].tap()
        XCTAssertTrue(app.buttons["Cancel reply"].waitForExistence(timeout: 5))
        back()
        // A reply without text is kept as well.
        XCTAssertTrue(text(containing: "Draft: Reply").waitForExistence(timeout: 10))
        capture("draft-reply-inbox")
        row("Alice Martin").tap()
        XCTAssertTrue(app.buttons["Cancel reply"].waitForExistence(timeout: 20))
        capture("draft-reply")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        app.buttons["Cancel reply"].tap()
        back()
        XCTAssertTrue(text(containing: "Draft: Reply").waitForNonExistence(timeout: 10))
    }

    func testQuotesAndReaders() throws {
        try launch()
        let (demo, chloe, marc) = (try signIn("demo"), try signIn("messenger_1"), try signIn("messenger_2"))
        func encoded(_ id: String) throws -> String { try XCTUnwrap(id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)) }
        let rooms = try XCTUnwrap(call("GET", "joined_rooms", token: marc)["joined_rooms"] as? [String])
        let room = try encoded(XCTUnwrap(rooms.first))
        func send(_ text: String, as token: String, answering eventId: String? = nil) throws -> String {
            var content: [String: Any] = ["msgtype": "m.text", "body": text]
            if let eventId { content["m.relates_to"] = ["m.in_reply_to": ["event_id": eventId]] }
            let answer = try call("PUT", "rooms/\(room)/send/m.room.message/\(UUID().uuidString)", token: token, content)
            return try XCTUnwrap(answer["event_id"] as? String)
        }
        func read(_ eventId: String, as token: String) throws {
            try call("POST", "rooms/\(room)/receipt/m.read/\(encoded(eventId))", token: token, [:])
        }

        let question = try send("Which trail do we take on Saturday?", as: marc)
        let answer = try send("The long one", as: demo, answering: question)
        try read(answer, as: marc)
        try read(answer, as: chloe)
        row("Weekend hike").tap()
        let both = app.buttons["Read by Marc and Chloe"]
        XCTAssertTrue(both.waitForExistence(timeout: 20))
        capture("readers-group")
        both.tap()
        XCTAssertTrue(app.navigationBars["Read by"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Marc'")).firstMatch.exists)
        capture("readers-list")
        app.navigationBars["Read by"].buttons["Close"].tap()

        // Each photo moves along with its person, also to what someone else wrote.
        let last = try send("Then I'll bring the good map and something to eat", as: chloe, answering: answer)
        try read(last, as: marc)
        XCTAssertTrue(app.buttons["Read by Marc"].waitForExistence(timeout: 20))
        XCTAssertTrue(both.waitForNonExistence(timeout: 5))
        capture("quotes")

        try launch(isDark: true)
        row("Weekend hike").tap()
        XCTAssertTrue(app.buttons["Read by Marc"].waitForExistence(timeout: 20))
        capture("quotes-dark")
    }

    func testVoicePlayerFollowsYou() throws {
        try launch()
        row("Studio Nord").tap()
        XCTAssertTrue(app.buttons["Play voice message"].waitForExistence(timeout: 20))
        app.buttons["Play voice message"].tap()
        XCTAssertTrue(app.buttons["Playback speed"].waitForExistence(timeout: 10))
        app.buttons["Pause"].tap()
        app.buttons["Playback speed"].tap()
        XCTAssertEqual(app.buttons["Playback speed"].value as? String, "1.5×")
        // Tapping the middle of the waveform goes there.
        let position = app.descendants(matching: .any)["Playback position"].firstMatch
        position.tap()
        XCTAssertTrue((position.value as? String)?.hasPrefix("2 of 4") == true, "\(position.value ?? "")")
        capture("voice-position")

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10))
        capture("mini-player")
        text(containing: "Voice message ·").tap()
        XCTAssertTrue(position.waitForExistence(timeout: 20))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Playback speed"].tap()
        app.buttons["Playback speed"].tap()
        app.buttons["Stop"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForNonExistence(timeout: 5))
    }

    func testSearchAndNetworkWarning() throws {
        try launch()
        let warning = text(containing: "Instagram needs attention")
        XCTAssertTrue(warning.waitForExistence(timeout: 20))
        warning.tap()
        XCTAssertTrue(text(containing: "Sign-in needed").waitForExistence(timeout: 5))
        capture("network")
        app.navigationBars.buttons.firstMatch.tap()

        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        capture("search-start")
        field.typeText("lake")
        let hit = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Found this lake")).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 30))
        capture("search")
        hit.tap()
        XCTAssertTrue(app.buttons["Latest messages"].waitForExistence(timeout: 20))
        capture("search-hit")
        app.buttons["Latest messages"].tap()
        XCTAssertTrue(text(containing: "See you at eight!").waitForExistence(timeout: 20))
    }

    /// The message box is made of three separate shapes that line up, as drawn in design/GLASS.md.
    func testMessageBox() throws {
        try launch()
        row("Alice Martin").tap()
        XCTAssertTrue(text(containing: "See you at eight!").waitForExistence(timeout: 20))
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        capture("keyboard-empty")
        let (add, mic, keyboard) = (app.buttons["Add photos or files"].frame, app.buttons["Record voice message"].frame, app.keyboards.firstMatch.frame)
        print("Message box:", add, composer.frame, mic, keyboard)
        XCTAssertEqual(add.width, 48, accuracy: 1)
        XCTAssertEqual(add.height, 48, accuracy: 1)
        XCTAssertEqual(mic.width, 48, accuracy: 1)
        XCTAssertEqual(add.minX, 16, accuracy: 1)
        XCTAssertEqual(mic.maxX, app.frame.width - 16, accuracy: 1)
        XCTAssertEqual(add.maxY, mic.maxY, accuracy: 1)
        XCTAssertTrue(text(containing: "See you at eight!").isHittable)

        composer.typeText("One\nTwo\nThree\nFour\nFive\nSix\nSeven")
        capture("keyboard-six-lines")
        XCTAssertEqual(app.buttons["Send"].frame.maxY, add.maxY, accuracy: 1)

        // Messages pass behind the controls and the title.
        app.tables["messages"].swipeDown(velocity: .slow)
        capture("scrolled")
    }

    func testStartAChat() throws {
        try launch()
        app.buttons["New chat"].tap()
        XCTAssertTrue(app.navigationBars["New chat"].waitForExistence(timeout: 5))
        capture("new-chat")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "WhatsApp, Phone")).firstMatch.tap()
        let field = app.textFields["person-search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("2025550143")
        app.buttons["Find chat"].tap()
        XCTAssertTrue(text(containing: "Add a country code").waitForExistence(timeout: 5))
        capture("new-chat-number")
        app.buttons["Close"].tap()

        app.buttons["New chat"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Messenger, Name")).firstMatch.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("June\n")
        let person = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "June Palmer")).firstMatch
        XCTAssertTrue(person.waitForExistence(timeout: 25))
        capture("new-chat-found")
        person.tap()
        XCTAssertTrue(app.buttons["Start chat"].waitForExistence(timeout: 5))
        capture("new-chat-start")
        app.buttons["Start chat"].tap()
        XCTAssertTrue(text(containing: "Say hello to June").waitForExistence(timeout: 40))
        capture("new-chat-empty")
    }

    func testDetails() throws {
        try launch()
        row("Weekend hike").tap()
        XCTAssertTrue(text(containing: "But I can bring lunch").waitForExistence(timeout: 20))
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        composer.tap()
        composer.typeText("Thanks @")
        let suggestion = app.buttons["Mention Marc"]
        XCTAssertTrue(suggestion.waitForExistence(timeout: 20))
        capture("mention")
        suggestion.tap()
        XCTAssertEqual(composer.value as? String, "Thanks @Marc ")
        app.buttons["Send"].tap()

        app.descendants(matching: .any)["chat-header"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Chat details"].waitForExistence(timeout: 5))
        XCTAssertTrue(text(containing: "Chloe").waitForExistence(timeout: 20))
        capture("details")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Mute")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Until turned off"].waitForExistence(timeout: 5))
        capture("mute")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Chloe")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Message Chloe"].waitForExistence(timeout: 5))
        capture("member")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Chat details"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        // The conversation is still live after other screens were on top of it.
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.tap()
        composer.typeText("Still here")
        app.buttons["Send"].tap()
        XCTAssertTrue(text(containing: "You, Still here").waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()

        row("Studio Nord").tap()
        XCTAssertTrue(app.buttons["Open in Instagram"].waitForExistence(timeout: 20))
        app.descendants(matching: .any)["chat-header"].firstMatch.tap()
        app.buttons["Shared media"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Video,")).firstMatch.waitForExistence(timeout: 20))
        capture("shared-media")
        app.buttons["Files"].tap()
        XCTAssertTrue(text(containing: "opening-hours.txt").waitForExistence(timeout: 20))
        capture("shared-files")
    }

    func testMessageRequest() throws {
        try launch()
        let entry = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Message requests")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        XCTAssertFalse(chat("Alex Reed").exists)
        entry.tap()
        let request = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Message request from Alex Reed")).firstMatch
        XCTAssertTrue(request.waitForExistence(timeout: 5))
        capture("requests")
        request.tap()
        XCTAssertTrue(app.buttons["Accept"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.descendants(matching: .any)["composer"].exists)
        capture("request")
        app.buttons["Hide in Pip"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 10))
        capture("request-hidden")
        app.buttons["Undo"].tap()
        XCTAssertTrue(request.waitForExistence(timeout: 10))

        // Without a request waiting, the inbox doesn't mention them. Hidden ones are in the filter menu.
        request.tap()
        XCTAssertTrue(app.buttons["Hide in Pip"].waitForExistence(timeout: 20))
        app.buttons["Hide in Pip"].tap()
        XCTAssertTrue(app.staticTexts["No message requests"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Filter"].waitForExistence(timeout: 10))
        XCTAssertFalse(entry.exists)
        capture("inbox-no-requests")
        app.buttons["Filter"].tap()
        XCTAssertTrue(app.buttons["Hidden requests"].waitForExistence(timeout: 5))
        capture("filter-menu")
        app.buttons["Hidden requests"].tap()
        XCTAssertTrue(app.buttons["Move back to requests"].waitForExistence(timeout: 10))
        app.buttons["Move back to requests"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        entry.tap()

        XCTAssertTrue(request.waitForExistence(timeout: 10))
        request.tap()
        XCTAssertTrue(app.buttons["Accept"].waitForExistence(timeout: 20))
        app.buttons["Accept"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["composer"].firstMatch.waitForExistence(timeout: 25))
        capture("request-accepted")
    }

    func testLargeText() throws {
        try launch(textSize: "UICTContentSizeCategoryAccessibilityXL")
        capture("inbox-large-text")
        for _ in 0..<12 where !chat("Alice Martin").exists || chat("Alice Martin").frame.midY > app.frame.height * 0.7 {
            app.collectionViews.firstMatch.swipeUp(velocity: .slow)
        }
        capture("inbox-large-text-scrolled")
        row("Alice Martin").tap()
        XCTAssertTrue(text(containing: "See you at eight!").waitForExistence(timeout: 20))
        capture("chat-large-text")
        app.buttons["chat-header"].tap()
        XCTAssertTrue(app.navigationBars["Chat details"].waitForExistence(timeout: 5))
        capture("details-large-text")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["chat-header"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        capture("settings-large-text")
    }
}
