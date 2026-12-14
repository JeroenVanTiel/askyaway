import XCTest

/// REQ-DAY-008: "Send this sky" on Their day opens the sky card for that place, without the
/// "A moment" eyebrow.
final class SendThisSkyUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testSendThisSkyOpensTheCardWithoutAMoment() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-seedFixtures"]
        app.launch()
        let panel = app.descendants(matching: .any).matching(identifier: "panel").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: UITimeout.element))
        panel.tap()

        let send = app.buttons["theirday.sendSky"]
        XCTAssertTrue(send.waitForExistence(timeout: UITimeout.element))
        for _ in 0..<6 where !send.isHittable { app.swipeUp() }
        XCTAssertEqual(send.label, "Send this sky")
        send.tap()

        let headline = app.staticTexts["card.headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: UITimeout.element))
        XCTAssertTrue(headline.label.hasPrefix("The sky where "), headline.label)
        XCTAssertTrue(headline.label.hasSuffix(" is now"), headline.label)
        XCTAssertFalse(app.staticTexts["A moment"].exists, "no eyebrow without a moment")
        XCTAssertTrue(app.buttons["card.close"].exists)
    }
}
