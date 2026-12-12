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

    func testHomeAndSessionSidebar() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-otracker-ui-test"]
        app.launch()

        XCTAssertTrue(
            app.staticTexts["What are we building?"].waitForExistence(timeout: 20),
            "The new chat screen did not appear"
        )

        app.buttons["Sessions"].tap()
        XCTAssertTrue(
            app.buttons["NEW CHAT"].waitForExistence(timeout: 5),
            "The session sidebar did not appear"
        )
        app.buttons["Close sessions"].tap()
    }
}
