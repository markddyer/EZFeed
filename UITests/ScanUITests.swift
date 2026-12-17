import XCTest

/// ENG-T22 (DR-10): with the camera refused, Scan shows "Camera off." and "Open Settings", and nothing else.
@MainActor
final class ScanUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.resetAuthorizationStatus(for: .camera)
        app.launchArguments = ["-sampleData", "day", "-clock", "2026-12-08T12:30"]
        app.launch()
    }

    func test_engT22_cameraRefusedShowsCameraOff() {
        XCTAssertTrue(app.buttons["Log food"].waitForExistence(timeout: 15))
        app.buttons["Log food"].tap()
        let scan = app.buttons["Scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 5))
        scan.tap()

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let refuse = springboard.alerts.firstMatch.buttons.matching(identifier: "Don’t Allow").firstMatch
        let refuseStraight = springboard.alerts.firstMatch.buttons.matching(identifier: "Don't Allow").firstMatch
        XCTAssertTrue(springboard.alerts.firstMatch.waitForExistence(timeout: 5))
        (refuse.exists ? refuse : refuseStraight).tap()

        XCTAssertTrue(app.staticTexts["Camera off."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Open Settings"].exists)
        XCTAssertFalse(app.buttons["Label photo"].exists)
    }
}
