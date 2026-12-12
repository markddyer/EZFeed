import XCTest

/// Build step 6 by tapping: "Type it" with a typed meal (DR-7, E39, N12) and "Ideas from my fridge" (Part 7).
/// Recorded AI answers: no real AI call, no cost.
@MainActor
final class MealUITests: XCTestCase {
    let app = XCUIApplication()

    private func launch(recorded: Bool = true, _ sample: String = "day", clock: String = "2026-12-08T12:30") {
        continueAfterFailure = false
        app.launchArguments = ["-sampleData", sample, "-clock", clock] + (recorded ? ["-aiRecorded"] : [])
        app.launch()
    }

    private func type(_ words: String) {
        XCTAssertTrue(app.buttons["Log food"].waitForExistence(timeout: 15))
        app.buttons["Log food"].tap()
        XCTAssertTrue(app.buttons["Type it"].waitForExistence(timeout: 5))
        app.buttons["Type it"].tap()
        let box = app.searchFields.firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        box.tap()
        box.typeText(words)
        XCTAssertTrue(app.buttons["Read this meal"].waitForExistence(timeout: 5))
        app.buttons["Read this meal"].tap()
    }

    private func button(_ start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    func test_dr7_aTypedSandwichIsCheckedThenLoggedWithOneUndo() {
        launch()
        type("tuna sandwich")
        XCTAssertTrue(button("Bread").waitForExistence(timeout: 10))
        XCTAssertTrue(button("Tuna").exists)
        XCTAssertTrue(button("Mayonnaise").exists)
        // Back keeps the words; nothing waits on Today.
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Read this meal"].waitForExistence(timeout: 5))
        app.buttons["Read this meal"].tap()
        XCTAssertTrue(button("Mayonnaise").waitForExistence(timeout: 10))
        // E39: one item opens, and can go.
        button("Mayonnaise").tap()
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 5))
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.buttons["Log all"].waitForExistence(timeout: 5))
        XCTAssertFalse(button("Mayonnaise").exists)
        app.buttons["Log all"].tap()
        XCTAssertTrue(app.staticTexts["Logged: 2 items"].waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["Logged: 2 items"].waitForNonExistence(timeout: 5))
    }

    func test_e39_anItemWithNoFoodHoldsTheMealBack() {
        launch()
        type("a zorblatt and an apple")
        XCTAssertTrue(app.buttons["Log all"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Log all"].isEnabled)
        button("Zorblatt").tap()
        let box = app.textFields["Foods"]
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        box.tap()
        box.typeText("hummus")
        XCTAssertTrue(button("Houmous").waitForExistence(timeout: 5))
        button("Houmous").tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Log all"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Log all"].isEnabled)
    }

    /// N12, E30: with no AI the meal waits on Today's list, and the card on Eat says it is not counted.
    func test_n12_aMealWithNoSignalWaitsOnToday() {
        launch(recorded: false)
        type("tuna sandwich")
        XCTAssertTrue(app.buttons["Pick foods"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["1 meal not read yet."].waitForExistence(timeout: 5))
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(button("Tuna sandwich").waitForExistence(timeout: 5))
        button("Tuna sandwich").tap()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        // Undo stays 5 seconds (DR-7), so it is tapped first. CI, 12 December 2026: on GitHub's machines checking the
        // row first took 13 seconds, and Undo had gone.
        app.buttons["Undo"].tap()
        XCTAssertTrue(button("Tuna sandwich").waitForExistence(timeout: 5))
        app.tabBars.buttons["Eat"].tap()
        XCTAssertTrue(app.staticTexts["1 meal not read yet."].waitForExistence(timeout: 5))
        // Delete with no Undo: the waiting meal goes.
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(button("Tuna sandwich").waitForExistence(timeout: 5))
        button("Tuna sandwich").tap()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        XCTAssertTrue(button("Tuna sandwich").waitForNonExistence(timeout: 10))
    }

    func test_part7_theFridgeGivesIdeasToLog() {
        launch()
        XCTAssertTrue(app.buttons["Something else"].waitForExistence(timeout: 15))
        app.buttons["Something else"].tap()
        let link = app.buttons["Ideas from my fridge"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        XCTAssertTrue(app.staticTexts["8 foods found"].waitForExistence(timeout: 10))
        XCTAssertTrue(button("Ate it:").waitForExistence(timeout: 5))
        button("Ate it:").tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5))
    }
}
