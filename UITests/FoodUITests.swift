import XCTest

/// Owner, 10 December 2026: a scanned food's name can be edited in the app. The made-up day has one scanned packet.
@MainActor
final class FoodUITests: XCTestCase {
    let app = XCUIApplication()
    let packName = "Made-up Kitchen No. 7 400g"

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = ["-sampleData", "day", "-openScreen", "recipes", "-clock", "2026-12-08T12:30"]
        app.launch()
        // DR-39: My foods opens from the Recipes tab, under "My recipes".
        XCTAssertTrue(row("My foods").waitForExistence(timeout: 15))
        for _ in 0..<8 where !row("My foods").isHittable { app.swipeUp(velocity: .slow) }
        row("My foods").tap()
    }

    private func row(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    func test_owner_aScannedFoodGetsANewNameAndItsPackNameBack() {
        XCTAssertTrue(row(packName).waitForExistence(timeout: 15))
        for _ in 0..<8 where !row(packName).isHittable { app.swipeUp(velocity: .slow) }
        row(packName).tap()

        app.buttons["Edit name"].tap()
        let field = app.textFields["Name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Use pack name"].exists)
        app.buttons["Clear"].tap()
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        field.typeText("Beef lasagne")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Beef lasagne"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts[packName].exists)

        // The list has the new name too.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(row("Beef lasagne").waitForExistence(timeout: 5))
        XCTAssertFalse(row(packName).exists)
        for _ in 0..<8 where !row("Beef lasagne").isHittable { app.swipeUp(velocity: .slow) }
        row("Beef lasagne").tap()

        app.buttons["Edit name"].tap()
        app.buttons["Use pack name"].tap()
        XCTAssertTrue(app.staticTexts[packName].waitForExistence(timeout: 5))
    }

    /// The UK food table's foods have no pencil.
    func test_owner_onlyAScannedFoodHasAPencil() {
        XCTAssertTrue(row("Yogurt").waitForExistence(timeout: 15))
        row("Yogurt").tap()
        XCTAssertTrue(app.buttons["Log it"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Edit name"].exists)
    }
}
