import XCTest

/// T077 (REQ-MOM-004): no notification prompt during onboarding; the prompt appears only when the
/// first moment is ready to deliver. The simulator remembers the answer, so the prompt is expected
/// only when the app reports the status was still undetermined.
final class NotificationPermissionUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testPromptWaitsForTheFirstMoment() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore"]
        app.launch()

        XCTAssertTrue(app.staticTexts["onb.title"].waitForExistence(timeout: UITimeout.element))
        app.textFields["onb.name"].tap()
        app.textFields["onb.name"].typeText("Lena")
        app.textFields["onb.city"].tap()
        app.textFields["onb.city"].typeText("Krak")
        let result = app.buttons["onb.result"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: UITimeout.element))
        result.tap()
        app.buttons["onb.cta"].tap()
        XCTAssertTrue(app.buttons["widget.later"].waitForExistence(timeout: UITimeout.element))
        app.buttons["widget.later"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["panel"].firstMatch.waitForExistence(timeout: UITimeout.element))
        XCTAssertEqual(springboard.alerts.count, 0, "no prompt during onboarding")
        app.terminate()

        // A moment arrives for Lena's city.
        app.launchArguments = ["-deliverTestMoment"]
        app.launch()
        let probe = app.descendants(matching: .any)["debug.notificationStatus"]
        XCTAssertTrue(probe.waitForExistence(timeout: UITimeout.element))
        let deadline = Date().addingTimeInterval(UITimeout.element)
        while probe.label == "pending" && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
        let before = probe.label
        if before == "notDetermined" {
            let alert = springboard.alerts.firstMatch
            XCTAssertTrue(alert.waitForExistence(timeout: UITimeout.element), "prompt when the first moment is ready")
            let allow = alert.buttons.element(boundBy: alert.buttons.count - 1)
            allow.tap()
        } else {
            XCTAssertNotEqual(before, "pending")
            XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 3), "already answered: no second prompt")
        }
    }
}
