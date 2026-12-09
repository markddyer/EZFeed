import XCTest

/// Design T7 (DR-11): the first-day kitchen list. Type the kitchen, see the foods found, Add, the scan loop, Done,
/// then "Open Today". Runs EZFeedDev with no foods yet and the recorded AI answers (no real AI call, no cost).
@MainActor
final class KitchenUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.resetAuthorizationStatus(for: .camera)
        app.launchArguments = ["-sampleData", "kitchen", "-aiRecorded", "-clock", "2026-12-08T08:30"]
        app.launch()
    }

    /// The simulator may ask for the camera when the scan loop opens; either answer is fine here.
    private func dismissCameraQuestion() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        if alert.waitForExistence(timeout: 2) {
            let allow = alert.buttons.matching(identifier: "Allow").firstMatch
            (allow.exists ? allow : alert.buttons.firstMatch).tap()
        }
    }

    func test_dt7_kitchenListAddsFourteenFoodsThenOpensToday() {
        let box = app.descendants(matching: .any)["kitchenWords"]
        XCTAssertTrue(box.waitForExistence(timeout: 15))
        box.tap()
        box.typeText("yoghurt, apples, cheddar, oatcakes")
        app.buttons["Find foods"].tap()

        XCTAssertTrue(app.staticTexts["14 foods found"].waitForExistence(timeout: 10))
        app.buttons["Add"].tap()

        dismissCameraQuestion()
        XCTAssertTrue(app.staticTexts["0 scanned"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        XCTAssertTrue(app.staticTexts["14 foods. Ideas ready."].waitForExistence(timeout: 5))
        app.buttons["Open Today"].tap()
        XCTAssertTrue(app.buttons["Scan"].waitForExistence(timeout: 5))
    }

    /// DR-11: every step has Skip; skipping all of it still reaches Today.
    func test_dt7_skipAtEveryStepReachesToday() {
        XCTAssertTrue(app.descendants(matching: .any)["kitchenWords"].waitForExistence(timeout: 15))
        app.buttons["Skip"].tap()
        dismissCameraQuestion()
        XCTAssertTrue(app.staticTexts["0 scanned"].waitForExistence(timeout: 5))
        app.buttons["Skip"].tap()
        XCTAssertTrue(app.buttons["Open Today"].waitForExistence(timeout: 5))
        app.buttons["Open Today"].tap()
        XCTAssertTrue(app.buttons["Scan"].waitForExistence(timeout: 5))
    }
}
