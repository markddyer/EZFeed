import XCTest

/// Build step 7: "New this week" and Me > Weekly hunt, on made-up ideas. Nothing is sent and no key is real.
@MainActor
final class HuntUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws { continueAfterFailure = false }

    private func open(_ screen: String, sample: String) {
        app.launchArguments = ["-sampleData", sample, "-openScreen", screen, "-clock", "2026-12-08T12:30"]
        app.launch()
    }

    /// DR-4, E19, E16.
    func test_dr4_copyStartsACopyAndACopiedOneOpens() {
        open("food", sample: "week")
        XCTAssertTrue(app.staticTexts["New this week"].waitForExistence(timeout: 15))
        app.buttons["Copy Made-up chicken traybake"].tap()
        // Sample mode downloads nothing: the copy started by itself and says so.
        XCTAssertTrue(app.staticTexts["Site blocked the copy."].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()

        let soup = app.buttons["Open Made-up red lentil soup"]
        XCTAssertTrue(soup.waitForExistence(timeout: 5))
        for _ in 0..<4 where !soup.isHittable { app.swipeUp(velocity: .slow) }
        soup.tap()
        XCTAssertTrue(app.staticTexts["Per serving"].waitForExistence(timeout: 5))
    }

    /// Owner, 11 December 2026: a look at an idea before it is copied.
    func test_n13_anIdeaOpensAPreviewWithCopy() {
        open("food", sample: "week")
        let idea = app.buttons["Preview Made-up chicken traybake"]
        XCTAssertTrue(idea.waitForExistence(timeout: 15))
        idea.tap()
        XCTAssertTrue(app.staticTexts["500 g new potatoes, halved"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Serves 4"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(idea.waitForExistence(timeout: 5))

        // Sample mode downloads nothing, so an idea with no page says so.
        let eggs = app.buttons["Preview Made-up baked eggs with peppers"]
        for _ in 0..<4 where !eggs.isHittable { app.swipeUp(velocity: .slow) }
        eggs.tap()
        XCTAssertTrue(app.staticTexts["Can't show this page."].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()

        for _ in 0..<4 where !idea.isHittable { app.swipeDown(velocity: .slow) }
        idea.tap()
        app.buttons["Copy recipe"].tap()
        // The copy started by itself, in the same sheet.
        XCTAssertTrue(app.staticTexts["Site blocked the copy."].waitForExistence(timeout: 5))
    }

    /// Owner, 11 December 2026: a food on "Not keen on" hides its idea, with no new hunt.
    func test_n13_notKeenOnHidesAnIdea() {
        open("food", sample: "week")
        XCTAssertTrue(app.buttons["Copy Made-up bean chilli"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Me"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Not keen on'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        for _ in 0..<10 where !row.isHittable { app.swipeUp() }
        row.tap()
        let field = app.textFields["Food or ingredient"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("beans\n")
        XCTAssertTrue(app.staticTexts["beans"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Food"].tap()
        XCTAssertTrue(app.staticTexts["4 new this week"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Copy Made-up bean chilli"].exists)
        XCTAssertTrue(app.buttons["Copy Made-up chicken traybake"].exists)
    }

    /// N13 route 2: on with a key, off again. A bad key is not kept.
    func test_n13_theHuntTurnsOnWithAKeyAndOffAgain() {
        open("me", sample: "day")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Weekly hunt'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        for _ in 0..<10 where !row.isHittable { app.swipeUp() }
        row.tap()
        let field = app.secureTextFields["Anthropic key"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Turn on"].isEnabled)
        field.tap()
        field.typeText("wrong\n")
        app.buttons["Turn on"].tap()
        XCTAssertTrue(app.staticTexts["Key not accepted."].waitForExistence(timeout: 5))
        field.tap()
        field.typeText("sk-ant-made-up\n")
        app.buttons["Turn on"].tap()
        XCTAssertTrue(app.staticTexts["Sunday 16:00"].waitForExistence(timeout: 5))
        XCTAssertFalse(field.exists)
        app.buttons["Turn off"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
    }
}
