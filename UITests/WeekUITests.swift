import XCTest

/// Design T8 and T10 (DR-31: the Plan and Shopping tabs): the made-up week on Wednesday 9 December 2026 at 08:30, with its plan made by itself
/// (E59). Swap, the shopping list, and the recipe page's two buttons.
@MainActor
final class WeekUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws { continueAfterFailure = false }

    private func open(_ screen: String, sample: String = "week", clock: String = "2026-12-09T08:30") {
        app.launchArguments = ["-sampleData", sample, "-openScreen", screen, "-clock", clock]
        app.launch()
    }

    private func button(startingWith text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    /// Scrolls up until the element can be tapped.
    private func reach(_ element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
    }

    func test_dr3_thePlanShowsADayAndTheWeeksTargets() {
        open("plan")
        XCTAssertTrue(app.staticTexts["7 to 13 December"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["Wednesday"].waitForExistence(timeout: 30))
        XCTAssertTrue(button(startingWith: "Swap").waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["No plan yet."].exists)
        app.buttons["Friday 11 December"].tap()
        XCTAssertTrue(app.staticTexts["Friday"].waitForExistence(timeout: 5))
        // A meal opens with its foods. A coming day has nothing to tick off.
        button(startingWith: "Lunch").tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Ate it"].exists)
        app.buttons["Close"].tap()

        app.buttons["More"].tap()
        app.buttons["Week's targets"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Meets '")).firstMatch
            .waitForExistence(timeout: 5))
    }

    func test_dr10_noPlanYetThenMakeThisWeeksPlan() {
        open("plan", sample: "day", clock: "2026-12-08T12:30")
        XCTAssertTrue(app.staticTexts["No plan yet."].waitForExistence(timeout: 15))
        app.buttons["Make this week's plan"].tap()
        XCTAssertTrue(button(startingWith: "Swap").waitForExistence(timeout: 60))
        XCTAssertFalse(app.staticTexts["No plan yet."].exists)
    }

    func test_dr24_swapShowsThreeChoicesThenALineWithUndo() {
        open("plan")
        let swap = button(startingWith: "Swap")
        XCTAssertTrue(swap.waitForExistence(timeout: 30))
        swap.tap()
        // A meal of more than one food asks which one first.
        let pick = app.buttons["Pick from my foods"]
        if !pick.waitForExistence(timeout: 2) { app.collectionViews.buttons.firstMatch.tap() }
        XCTAssertTrue(pick.waitForExistence(timeout: 5))
        let choices = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", " g · ", "kcal"))
        XCTAssertEqual(choices.count, 3)
        choices.firstMatch.tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 30))
        app.buttons["Undo"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Undo"].waitForNonExistence(timeout: 10))
    }

    /// DR-31: Eat shows the plan's meal, one tap logs it, and Plan ticks it. The made-up week plans itself as it opens,
    /// which takes a while on GitHub's machines: lunch must be planned before Eat can show it.
    func test_dr31_eatShowsThePlannedMealAndPlanTicksIt() {
        open("plan", clock: "2026-12-09T12:30")
        XCTAssertTrue(app.buttons["Swap lunch"].waitForExistence(timeout: 30))
        app.tabBars.buttons["Eat"].tap()
        XCTAssertTrue(app.staticTexts["Lunch"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Ate it"].waitForExistence(timeout: 5))
        app.buttons["Ate it"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Plan"].tap()
        XCTAssertTrue(button(startingWith: "Lunch").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Swap dinner"].exists)
        XCTAssertTrue(app.buttons["Swap lunch"].waitForNonExistence(timeout: 5))
    }

    func test_n14_theShoppingListTicksALine() {
        open("shopping")
        let count = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' to buy'")).firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 30))
        let before = count.label
        button(startingWith: "Apples").tap()
        let changed = expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: count)
        wait(for: [changed], timeout: 5)
        XCTAssertTrue(button(startingWith: "Apples").isSelected)
        app.buttons["Share"].tap()
        XCTAssertTrue(app.buttons["Add to Reminders"].waitForExistence(timeout: 5))
    }

    func test_e1_cookTodayThenCookedItThenAteIt() {
        open("recipe", clock: "2026-12-09T17:00")
        XCTAssertTrue(app.buttons["Cook today"].waitForExistence(timeout: 30))
        app.buttons["Cook today"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 30))
        app.tabBars.buttons["Plan"].tap()
        XCTAssertTrue(button(startingWith: "Dinner").waitForExistence(timeout: 5))
        button(startingWith: "Dinner").tap()
        XCTAssertTrue(app.buttons["Cooked it"].waitForExistence(timeout: 5))
        app.buttons["Cooked it"].tap()
        XCTAssertTrue(app.buttons["Cooked it"].waitForNonExistence(timeout: 5))
        // Now it is food to eat.
        button(startingWith: "Dinner").tap()
        XCTAssertTrue(app.buttons["Ate it"].waitForExistence(timeout: 5))
    }
}
