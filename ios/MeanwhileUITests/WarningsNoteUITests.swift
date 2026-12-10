import XCTest

/// T118 (REQ-MOM-006): the "for information only" note under the notification toggles and in About,
/// at the default size, at accessibility XXXL and right to left.
final class WarningsNoteUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func check(_ extra: [String]) {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-seedFixtures"] + extra
        app.launch()
        let settings = app.buttons["main.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: UITimeout.element))
        settings.tap()

        let note = app.staticTexts["set.warnings_note"].firstMatch
        for _ in 0..<10 where !(note.exists && note.isHittable) { app.swipeUp() }
        XCTAssertTrue(note.waitForExistence(timeout: UITimeout.element), "under the notification toggles")
        XCTAssertTrue(note.label.contains("for information only"), note.label)
        XCTAssertFalse(note.label.contains("{"), "{app} is filled in")

        let about = app.buttons["set.about"]
        for _ in 0..<6 where !(about.exists && about.isHittable) { app.swipeUp() }
        about.tap()
        let aboutNote = app.staticTexts["set.warnings_note"].firstMatch
        for _ in 0..<6 where !(aboutNote.exists && aboutNote.isHittable) { app.swipeUp() }
        XCTAssertTrue(aboutNote.waitForExistence(timeout: UITimeout.element), "in About")
        XCTAssertFalse(aboutNote.label.contains("{"), aboutNote.label)
    }

    func testDefaultSize() { check([]) }

    func testAccessibilityXXXL() {
        check(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
    }

    func testRightToLeft() {
        check(["-AppleTextDirection", "YES", "-NSForceRightToLeftWritingDirection", "YES"])
    }
}
