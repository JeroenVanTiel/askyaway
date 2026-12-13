import XCTest

/// The M3 check-in (T085) on the main screen when day 7 is due: both questions, then thanks, then
/// the card goes away. Seeded launches are offline, so nothing is sent.
final class CheckInUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-seedFixtures", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()
        return app
    }

    func testDay7CheckInAsksBothQuestionsThenThanks() {
        let app = launch(["-checkIn", "-checkInDue", "day7"])
        let card = app.descendants(matching: .any)["checkin"]
        XCTAssertTrue(card.waitForExistence(timeout: UITimeout.element))
        XCTAssertTrue(app.descendants(matching: .any)["checkin.question.widget"].exists)
        app.buttons["checkin.yes"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["checkin.question.card"].waitForExistence(timeout: UITimeout.element))
        app.buttons["checkin.no"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["checkin.thanks"].waitForExistence(timeout: UITimeout.element))
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: card)
        waitForExpectations(timeout: UITimeout.element)
    }

    func testSkipEndsTheRound() {
        let app = launch(["-checkIn", "-checkInDue", "day7"])
        let card = app.descendants(matching: .any)["checkin"]
        XCTAssertTrue(card.waitForExistence(timeout: UITimeout.element))
        app.buttons["checkin.skip"].tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: card)
        waitForExpectations(timeout: UITimeout.element)
    }

    func testNotShownWithoutTheTestBuildFlag() {
        let app = launch(["-checkInDue", "day7"])
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "panel").firstMatch
            .waitForExistence(timeout: UITimeout.element))
        XCTAssertFalse(app.descendants(matching: .any)["checkin"].exists)
    }
}
