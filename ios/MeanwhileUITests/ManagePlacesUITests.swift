import XCTest

/// T111 and T115 on the running app: swipe to delete in Settings > People asks first (cancel keeps
/// the place, confirm removes it), and the paywall links to the Terms of Use and the privacy policy.
final class ManagePlacesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-seedFixtures"] + extra
        app.launch()
        return app
    }

    private func openSettings(_ app: XCUIApplication) {
        let settings = app.buttons["main.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: UITimeout.element))
        settings.tap()
    }

    func testSwipeToDeleteAsksFirst() {
        let app = launch()
        openSettings(app)
        let rows = app.buttons.matching(identifier: "set.place.row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: UITimeout.element))
        XCTAssertEqual(rows.count, 3, "the three seeded places")
        let first = rows.firstMatch
        let name = first.label

        // Cancel keeps the place.
        first.swipeLeft()
        app.buttons["set.place.swipe.delete"].firstMatch.tap()
        let confirm = app.buttons.matching(identifier: "set.place.delete.confirm").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: UITimeout.element))
        // iOS shows Cancel in some layouts; otherwise tapping outside dismisses (also a cancel).
        let cancel = app.buttons["set.place.delete.cancel"]
        if cancel.exists && cancel.isHittable {
            cancel.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        }
        XCTAssertFalse(confirm.waitForExistence(timeout: 3))
        XCTAssertEqual(rows.count, 3, "cancelling changes nothing")

        // Confirm removes it.
        rows.firstMatch.swipeLeft()
        app.buttons["set.place.swipe.delete"].firstMatch.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: UITimeout.element))
        confirm.tap()
        let gone = NSPredicate(format: "count == 2")
        expectation(for: gone, evaluatedWith: rows)
        waitForExpectations(timeout: UITimeout.element)
        XCTAssertFalse(rows.allElementsBoundByIndex.contains { $0.label == name })
    }

    func testPaywallLinksToTheTermsOfUseAndThePrivacyPolicy() {
        let app = launch(["-free"])
        let add = app.buttons["main.add"]
        for _ in 0..<4 where !(add.exists && add.isHittable) { app.swipeUp() }
        XCTAssertTrue(add.waitForExistence(timeout: UITimeout.element))
        add.tap()
        XCTAssertTrue(app.descendants(matching: .any)["paywall"].waitForExistence(timeout: UITimeout.element))
        let terms = app.descendants(matching: .any)["pay.terms_of_use"]
        let privacy = app.descendants(matching: .any)["pay.privacy"]
        for _ in 0..<4 where !(terms.exists && terms.isHittable) { app.swipeUp() }
        XCTAssertTrue(terms.waitForExistence(timeout: UITimeout.element))
        XCTAssertTrue(privacy.exists)
        XCTAssertEqual(terms.label, "Terms of Use")
        XCTAssertEqual(privacy.label, "Privacy policy")
        XCTAssertTrue(terms.isHittable, "reachable, also with VoiceOver (a link element)")
    }
}
