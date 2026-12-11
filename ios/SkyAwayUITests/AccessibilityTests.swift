import XCTest

/// NFR-005 on the running app: every sky panel is one accessibility element with the label
/// "Name, City, HH:mm, N degrees, summary"; the main screen and Their day stay usable at
/// accessibility XXXL; Settings and About are reachable.
final class AccessibilityTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-seedFixtures"] + extra
        app.launch()
        return app
    }

    func testEverySkyPanelHasALabel() {
        let app = launch()
        let panels = app.descendants(matching: .any).matching(identifier: "panel")
        XCTAssertTrue(panels.firstMatch.waitForExistence(timeout: UITimeout.element))
        let pattern = try! NSRegularExpression(pattern: "^[^,]+, [^,]+, \\d{2}:\\d{2}, [^,]*degree[^,]*, .+$")
        var seen = 0
        for i in 0..<panels.count {
            let label = panels.element(boundBy: i).label
            XCTAssertNotNil(pattern.firstMatch(in: label, range: NSRange(label.startIndex..., in: label)), label)
            seen += 1
        }
        XCTAssertEqual(seen, 3, "the three seeded places")
    }

    func testAccessibilityXXXLMainAndTheirDay() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let panel = app.descendants(matching: .any).matching(identifier: "panel").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: UITimeout.element))
        XCTAssertTrue(panel.isHittable)
        panel.tap()
        let header = app.descendants(matching: .any)["theirday.header"]
        XCTAssertTrue(header.waitForExistence(timeout: UITimeout.element))
        XCTAssertTrue(header.label.contains(", "), header.label)
        XCTAssertGreaterThanOrEqual(app.descendants(matching: .any).matching(identifier: "theirday.tile").count, 4)
    }

    func testSettingsAndAboutAreReachable() {
        let app = launch()
        let settings = app.buttons["main.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: UITimeout.element))
        XCTAssertEqual(settings.label, "Settings")
        settings.tap()
        let about = app.buttons["set.about"]
        // About sits below the notification toggles; scroll until it is on screen.
        for _ in 0..<6 where !(about.exists && about.isHittable) { app.swipeUp() }
        XCTAssertTrue(about.waitForExistence(timeout: UITimeout.element))
        about.tap()
        for name in ["Open-Meteo", "MET Norway", "GeoNames", "Nager.Date"] {
            XCTAssertTrue(app.descendants(matching: .any)["about.\(name)"].waitForExistence(timeout: UITimeout.element), name)
        }
    }
}
