import XCTest

/// REQ-ONB-001, REQ-ONB-002, REQ-PLC-001: from a fresh install, a name and a city lead to a live
/// preview and "Show their sky" with no account and no OS permission dialog, then the widget
/// explainer with "Later", then the main screen with the new sky panel.
final class OnboardingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testFreshInstallToFirstSkyWithoutPermissionDialogs() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

        XCTAssertTrue(app.staticTexts["onb.title"].waitForExistence(timeout: UITimeout.element))
        XCTAssertEqual(app.staticTexts["onb.title"].label, "Who do you miss?")
        XCTAssertFalse(app.buttons["onb.cta"].isEnabled, "CTA waits for a name and a city")

        let name = app.textFields["onb.name"]
        name.tap()
        name.typeText("Daan")

        let city = app.textFields["onb.city"]
        city.tap()
        city.typeText("Vanc")
        let firstResult = app.buttons["onb.result"].firstMatch
        XCTAssertTrue(firstResult.waitForExistence(timeout: UITimeout.element), "on-device search shows results")
        XCTAssertTrue(firstResult.label.hasPrefix("Vancouver"), firstResult.label)
        firstResult.tap()

        let preview = app.descendants(matching: .any)["onb.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: UITimeout.element), "live preview of the chosen city")
        XCTAssertTrue(preview.label.contains("Vancouver"), preview.label)

        let cta = app.buttons["onb.cta"]
        XCTAssertTrue(cta.isEnabled)
        XCTAssertEqual(cta.label, "Show their sky")
        cta.tap()

        XCTAssertTrue(app.buttons["widget.later"].waitForExistence(timeout: UITimeout.element), "widget explainer follows the first place")
        XCTAssertEqual(app.buttons["widget.later"].label, "Later")
        app.buttons["widget.later"].tap()

        let panel = app.descendants(matching: .any)["panel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: UITimeout.element))
        XCTAssertTrue(panel.label.hasPrefix("Daan, Vancouver, "), panel.label)

        // No permission prompt at any point (location, notifications, tracking, ...).
        XCTAssertEqual(app.alerts.count, 0)
        XCTAssertEqual(springboard.alerts.count, 0)
    }
}
