import XCTest

/// Screenshots for the owner's review of S17 (photo in their sky, People, delete confirmation, photo
/// controls). Skipped unless MW_SCREENSHOTS=1 (xcodebuild: TEST_RUNNER_MW_SCREENSHOTS=1), so it
/// never runs in the normal suite or on CI. Export with `xcrun xcresulttool export attachments`.
final class ReviewScreenshotTour: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["MW_SCREENSHOTS"] == "1", "review screenshots only")
        continueAfterFailure = false
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTour() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-seedFixtures", "-seedPhoto"]
        app.launch()
        let panel = app.descendants(matching: .any).matching(identifier: "panel").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: UITimeout.element))
        sleep(1)
        shot(app, "01-main-panel-with-photo")

        panel.tap()
        XCTAssertTrue(app.descendants(matching: .any)["theirday.header"].waitForExistence(timeout: UITimeout.element))
        sleep(1)
        shot(app, "02-their-day-with-photo")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["main.settings"].tap()
        let rows = app.buttons.matching(identifier: "set.place.row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: UITimeout.element))
        shot(app, "03-settings-people")
        rows.firstMatch.swipeLeft()
        XCTAssertTrue(app.buttons["set.place.swipe.delete"].firstMatch.waitForExistence(timeout: UITimeout.element))
        shot(app, "04-people-swipe-to-delete")
        app.buttons["set.place.swipe.delete"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "set.place.delete.confirm").firstMatch.waitForExistence(timeout: UITimeout.element))
        sleep(1)
        shot(app, "05-delete-confirmation")
        let cancel = app.buttons["set.place.delete.cancel"]
        if cancel.exists && cancel.isHittable { cancel.tap() } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        }

        rows.firstMatch.tap()
        let pick = app.buttons["set.photo.pick"]
        for _ in 0..<4 where !(pick.exists && pick.isHittable) { app.swipeUp() }
        XCTAssertTrue(pick.waitForExistence(timeout: UITimeout.element))
        shot(app, "06-place-settings-photo-controls")
        app.buttons["set.photo.remove"].tap()
        XCTAssertTrue(app.buttons["set.photo.remove.confirm"].firstMatch.waitForExistence(timeout: UITimeout.element))
        sleep(1)
        shot(app, "07-remove-photo-confirmation")
    }
}
