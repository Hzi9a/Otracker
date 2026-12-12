import XCTest

final class OtrackerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testLaunchesToSetupScreen() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(
            app.staticTexts["OTRACKER"].waitForExistence(timeout: 20),
            "The setup screen did not appear"
        )
        XCTAssertTrue(app.buttons["CONNECT"].exists, "The connect button is missing")
    }
}
