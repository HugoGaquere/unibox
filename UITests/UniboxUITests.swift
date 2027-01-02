import XCTest

/// Uses the real app on the throwaway server, and keeps a screenshot of each screen.
final class UniboxUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        XCUIDevice.shared.appearance = .light
    }

    private func launch(textSize: String? = nil, isDark: Bool = false) throws {
        let environment = ProcessInfo.processInfo.environment
        guard let server = environment["UNIBOX_TEST_SERVER"] else { throw XCTSkip("UNIBOX_TEST_SERVER is not set") }
        app.launchEnvironment = ["UNIBOX_DEMO_SERVER": server, "UNIBOX_DEMO_USER": "demo", "UNIBOX_DEMO_PASSWORD": "demo-password"]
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

    func testReadAndWrite() throws {
        try launch()
        capture("inbox")
        XCTAssertFalse(chat("WhatsApp bridge bot").exists)

        chat("Alice Martin").tap()
        XCTAssertTrue(text(containing: "See you at eight!").waitForExistence(timeout: 20))
        capture("chat")

        text(containing: "See you at eight!").press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5))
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
        chat("Tom Weber").tap()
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
    }

    func testOtherScreens() throws {
        try launch()
        chat("Weekend hike").tap()
        XCTAssertTrue(text(containing: "But I can bring lunch").waitForExistence(timeout: 20))
        capture("group")
        app.navigationBars.buttons.firstMatch.tap()

        chat("Studio Nord").press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Archive"].waitForExistence(timeout: 5))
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
        chat("Alice Martin").tap()
        XCTAssertTrue(text(containing: "See you at eight!").waitForExistence(timeout: 20))
        capture("chat-dark")
        text(containing: "See you at eight!").press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5))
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
        chat("Studio Nord").swipeLeft()
        XCTAssertTrue(app.buttons["Archive"].waitForExistence(timeout: 5))
        capture("swipe-actions")
        app.buttons["Archive"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 10))
        XCTAssertTrue(chat("Studio Nord").waitForNonExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(chat("Studio Nord").waitForExistence(timeout: 10))

        func button(_ start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }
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
        chat("Studio Nord").tap()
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
        chat("Alice Martin").tap()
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
        chat("Alice Martin").tap()
        let message = text(containing: "Still up for a hike on Sunday?")
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        message.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Select messages"].waitForExistence(timeout: 5))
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
        chat("Alice Martin").tap()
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

        message.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["More reactions"].waitForExistence(timeout: 5))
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

    func testVoicePlayerFollowsYou() throws {
        try launch()
        chat("Studio Nord").tap()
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
        chat("Alice Martin").tap()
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
        chat("Weekend hike").tap()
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

        chat("Studio Nord").tap()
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
        chat("Alice Martin").tap()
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
