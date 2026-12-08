import XCTest

/// Design T5 (DR-7, DR-13): Ate it -> Logged bar -> Undo; tap a logged item -> Save and Delete; swipe to delete then
/// Undo. Runs EZFeedDev on the made-up day at 12:30, when 2 items are logged (yoghurt and oatcakes at breakfast).
@MainActor
final class LoggingUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = ["-sampleData", "day", "-openScreen", "today", "-clock", "2026-12-08T12:30"]
        app.launch()
    }

    func eatenLine(_ count: Int) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(count) eaten")).firstMatch
    }

    func test_dr7_ateItShowsTheLoggedBarAndUndoTakesItAway() {
        XCTAssertTrue(eatenLine(2).waitForExistence(timeout: 15))
        app.buttons["Ate it"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Change amount"].exists)
        XCTAssertTrue(eatenLine(3).exists)
        app.buttons["Undo"].tap()
        XCTAssertTrue(eatenLine(2).waitForExistence(timeout: 3))
    }

    /// CEO T5: one tap on a Recent food adds one entry.
    func test_ceo4_oneTapOnRecentAddsOneEntry() {
        XCTAssertTrue(eatenLine(2).waitForExistence(timeout: 15))
        let chip = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT (label BEGINSWITH %@)",
                                                    "Oatcakes", "2 eaten")).firstMatch
        XCTAssertTrue(chip.exists)
        chip.tap()
        XCTAssertTrue(eatenLine(3).waitForExistence(timeout: 3))
    }

    func test_dr7_theLoggedBarGoesAfterFiveSeconds() {
        XCTAssertTrue(eatenLine(2).waitForExistence(timeout: 15))
        app.buttons["Ate it"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3))
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["Undo"])
        wait(for: [gone], timeout: 8)
        XCTAssertTrue(eatenLine(3).exists)
    }

    func test_dr13_aLoggedItemOpensWithSaveAndDelete() {
        XCTAssertTrue(eatenLine(2).waitForExistence(timeout: 15))
        eatenLine(2).tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Yogurt")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        row.tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Delete"].exists)
    }

    func test_dr13_aSwipeDeleteCanBeUndone() {
        XCTAssertTrue(eatenLine(2).waitForExistence(timeout: 15))
        eatenLine(2).tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Yogurt")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        row.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3))
        XCTAssertFalse(row.exists)
        app.buttons["Undo"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 3))
    }
}
