import XCTest

/// Design T5 (DR-7, DR-13, DR-31): Ate it -> Logged bar -> Undo; "Something else" and "Log food"; tap a logged item ->
/// Save and Delete; swipe to delete then Undo. Runs EZFeedDev on the made-up day at 12:30, when 2 items are logged
/// (yoghurt and oatcakes at breakfast).
@MainActor
final class LoggingUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = ["-sampleData", "day", "-clock", "2026-12-08T12:30"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Eat now"].waitForExistence(timeout: 15))
    }

    /// The rows of Today's "Eaten" list: each ends in its time and grams. The time follows the phone's own setting:
    /// "08:00" on a UK phone, "8:00 AM" on GitHub's US one.
    private var eaten: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label MATCHES %@", ".*\\d:\\d\\d.* · [\\d,]+ g"))
    }

    private func button(_ words: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func openToday(rows: Int) {
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.staticTexts["Eaten"].waitForExistence(timeout: 5))
        XCTAssertEqual(eaten.count, rows)
    }

    func test_dr7_ateItShowsTheLoggedBarAndUndoTakesItAway() {
        app.buttons["Ate it"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Change amount"].exists)
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForNonExistence(timeout: 3))
        openToday(rows: 2)
    }

    func test_dr7_theLoggedBarGoesAfterFiveSeconds() {
        app.buttons["Ate it"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Undo"].waitForNonExistence(timeout: 8))
        openToday(rows: 3)
    }

    /// DR-31: other ideas are one tap away, and one more tap logs one.
    func test_dr31_somethingElseLogsAnotherIdea() {
        app.buttons["Something else"].tap()
        XCTAssertTrue(button("Ate it: ").waitForExistence(timeout: 5))
        button("Ate it: ").tap()
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Undo"].exists)
        openToday(rows: 3)
    }

    /// CEO T5: one tap on a Recent food adds one entry. The sheet stays open for the next food.
    func test_ceo4_oneTapOnRecentAddsOneEntry() {
        app.buttons["Log food"].tap()
        XCTAssertTrue(app.buttons["Type it"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Scan"].exists)
        let recent = button("Oatcakes")
        XCTAssertTrue(recent.exists)
        recent.tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5))
        openToday(rows: 3)
    }

    func test_dr13_aLoggedItemOpensWithSaveAndDelete() {
        openToday(rows: 2)
        button("Yogurt").tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Delete"].exists)
    }

    func test_dr13_aSwipeDeleteCanBeUndone() {
        openToday(rows: 2)
        let row = button("Yogurt")
        row.swipeLeft()
        // A full swipe deletes at once; a short one shows the button. DX19 (R24): the Undo bar lasts 5 seconds, and a
        // tap on it as it leaves does nothing. So the test looks for Undo first and taps it at once: no fixed wait
        // for a "Delete" button that a full swipe never shows.
        let undo = app.buttons["Undo"]
        if !undo.waitForExistence(timeout: 1.5) { app.buttons["Delete"].tap() }
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        undo.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(undo.waitForNonExistence(timeout: 8))
        XCTAssertEqual(eaten.count, 2)
    }

    /// DR-40 (R18): the arrows beside Today's date show a past day, and come back to today.
    func test_dr40_todaysArrowsShowAPastDayAndComeBack() {
        openToday(rows: 2)
        XCTAssertTrue(app.staticTexts["Tuesday 8 December"].exists)
        XCTAssertFalse(app.buttons["Day after"].isEnabled)
        app.buttons["Day before"].tap()
        // Monday 7 December has no made-up food.
        XCTAssertTrue(app.staticTexts["Monday"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Monday 7 December"].exists)
        XCTAssertTrue(app.staticTexts["Not logged"].waitForExistence(timeout: 5))
        XCTAssertEqual(eaten.count, 0)
        for _ in 1...5 { app.buttons["Day before"].tap() }
        XCTAssertTrue(app.staticTexts["Wednesday 2 December"].waitForExistence(timeout: 5))
        // 6 days back is the furthest.
        XCTAssertFalse(app.buttons["Day before"].isEnabled)
        for _ in 1...6 { app.buttons["Day after"].tap() }
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: 5))
        XCTAssertEqual(eaten.count, 2)
    }

    /// DR-40 (R19): "Log food" has the search box itself; a result opens Check and log.
    func test_dr40_logFoodSearchOpensCheckAndLog() {
        app.buttons["Log food"].tap()
        let field = app.textFields["Search foods"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("oatcake")
        // The results take the place of the tiles.
        XCTAssertTrue(app.buttons["Type it"].waitForNonExistence(timeout: 5))
        let found = button("Oatcakes")
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        found.tap()
        XCTAssertTrue(app.buttons["Log it"].waitForExistence(timeout: 5))
        app.buttons["Log it"].tap()
        // The sheet stays open, with its own bar and the tiles again.
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Type it"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5))
        openToday(rows: 3)
    }

    /// DR-31: what is low opens all vitamins; the person opens Me, and its pages go back one at a time.
    func test_dr31_todayOpensTheVitaminsAndMe() {
        openToday(rows: 2)
        button("Low: ").tap()
        XCTAssertTrue(app.staticTexts["Vitamins and salt"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Me"].waitForExistence(timeout: 5))
        app.buttons["Me"].tap()
        // DR-39: "Food rules" has both lists; "My foods" is on Recipes.
        XCTAssertFalse(button("My foods").exists)
        for (row, sign) in [("Goal", "Eat better"), ("Daily targets", "Energy"), ("About me", "Height"),
                            ("Eating times", "First meal"), ("Food rules", "Not keen on"), ("Settings", "AI use")] {
            XCTAssertTrue(button(row).waitForExistence(timeout: 5), row)
            button(row).tap()
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", sign))
                .firstMatch.waitForExistence(timeout: 5), "\(row): \(sign)")
            app.navigationBars.buttons.firstMatch.tap()
        }
    }
}
