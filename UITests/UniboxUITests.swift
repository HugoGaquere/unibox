import XCTest

/// Uses the real app on the throwaway server, and keeps a screenshot of each screen.
final class UniboxUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        XCUIDevice.shared.appearance = .light
    }

    private func launch(textSize: String? = nil) throws {
        let environment = ProcessInfo.processInfo.environment
        guard let server = environment["UNIBOX_TEST_SERVER"] else { throw XCTSkip("UNIBOX_TEST_SERVER is not set") }
        app.launchEnvironment = ["UNIBOX_DEMO_SERVER": server, "UNIBOX_DEMO_USER": "demo", "UNIBOX_DEMO_PASSWORD": "demo-password"]
        if let textSize { app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launch()
        XCTAssertTrue(chat("Alice Martin").waitForExistence(timeout: 60))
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
        app.buttons["Close"].tap()

        // A running app doesn't always follow the change.
        app.terminate()
        XCUIDevice.shared.appearance = .dark
        try launch()
        capture("inbox-dark")
        chat("Alice Martin").tap()
        XCTAssertTrue(text(containing: "See you at eight!").waitForExistence(timeout: 20))
        capture("chat-dark")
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
        XCTAssertTrue(text(containing: "Opening hours: 9 to 18").waitForExistence(timeout: 20))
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

    func testLargeText() throws {
        try launch(textSize: "UICTContentSizeCategoryAccessibilityXL")
        capture("inbox-large-text")
        chat("Alice Martin").tap()
        XCTAssertTrue(text(containing: "See you at eight!").waitForExistence(timeout: 20))
        capture("chat-large-text")
    }
}
