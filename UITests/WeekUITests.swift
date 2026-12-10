import XCTest

/// Design T8 (Week tab) and T10: the made-up week on Wednesday 9 December 2026 at 08:30, with its plan made by itself
/// (E59). Swap on Today, the shopping list, and the recipe page's two buttons.
@MainActor
final class WeekUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws { continueAfterFailure = false }

    private func open(_ screen: String, sample: String = "week", clock: String = "2026-12-09T08:30") {
        app.launchArguments = ["-sampleData", sample, "-openScreen", screen, "-clock", clock]
        app.launch()
    }

    private func label(startingWith text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    /// Scrolls up until the element can be tapped.
    private func reach(_ element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
    }

    func test_dr3_theWeekShowsItsPlanAndADayOpens() {
        open("week")
        XCTAssertTrue(app.staticTexts["This week · 7 to 13 December"].waitForExistence(timeout: 30))
        XCTAssertTrue(label(startingWith: "Meets ").waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["No plan yet."].exists)
        let friday = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Fri")).firstMatch
        reach(friday)
        friday.tap()
        XCTAssertTrue(app.navigationBars["Friday 11 December"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Swap"].firstMatch.exists)
        // A coming day has nothing to tick off.
        XCTAssertFalse(app.buttons["Ate it"].exists)
    }

    func test_dr10_noPlanYetThenMakeThisWeeksPlan() {
        open("week", sample: "day", clock: "2026-12-08T12:30")
        XCTAssertTrue(app.staticTexts["No plan yet."].waitForExistence(timeout: 15))
        app.buttons["Make this week's plan"].tap()
        XCTAssertTrue(label(startingWith: "Meets ").waitForExistence(timeout: 60))
        XCTAssertFalse(app.staticTexts["No plan yet."].exists)
    }

    func test_dr24_swapShowsThreeChoicesThenALineWithUndo() {
        open("today")
        XCTAssertTrue(app.staticTexts["Today's plan"].waitForExistence(timeout: 30))
        let swap = app.buttons["Swap"].firstMatch
        reach(swap)
        swap.tap()
        XCTAssertTrue(app.buttons["Pick from my foods"].waitForExistence(timeout: 5))
        let choices = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", " g · ", "kcal"))
        XCTAssertEqual(choices.count, 3)
        choices.firstMatch.tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 30))
        app.buttons["Undo"].firstMatch.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["Undo"])
        wait(for: [gone], timeout: 10)
    }

    func test_n14_theShoppingListTicksALine() {
        open("week")
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Shopping list (")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        let before = button.label
        button.tap()
        XCTAssertTrue(app.navigationBars["Shopping list"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add to Reminders"].exists)
        app.cells.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertNotEqual(button.label, before)
    }

    func test_e1_cookTodayThenCookedItThenAteIt() {
        open("recipe", clock: "2026-12-09T17:00")
        XCTAssertTrue(app.buttons["Cook today"].waitForExistence(timeout: 30))
        app.buttons["Cook today"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 30))
        app.tabBars.buttons["Today"].tap()
        let cooked = app.buttons["Cooked it"]
        XCTAssertTrue(app.staticTexts["Today's plan"].waitForExistence(timeout: 5))
        reach(cooked)
        cooked.tap()
        XCTAssertTrue(app.buttons["Froze it"].waitForExistence(timeout: 5) || app.buttons["Ate it"].exists)
        XCTAssertFalse(app.buttons["Cooked it"].exists)
    }
}
