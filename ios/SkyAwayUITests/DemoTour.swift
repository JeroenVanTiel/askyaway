import XCTest
import os

/// The owner's demo video (S17 review). Skipped unless MW_DEMO=1 (xcodebuild: TEST_RUNNER_MW_DEMO=1),
/// so it never runs in the normal suite or on CI. A host script records the simulator and follows the
/// "DEMO_" log lines: DEMO_START/DEMO_END bound the recording, DEMO_CHAPTER marks chapters and
/// the storm moment comes from the app's -deliverTestMoment path.
final class DemoTour: XCTestCase {
    private let log = Logger(subsystem: "app.askyaway.ios.uitests", category: "demo")
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let english = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["MW_DEMO"] == "1", "demo recording only")
        continueAfterFailure = true
    }

    private func mark(_ event: String) { log.notice("DEMO_\(event, privacy: .public)") }
    private func pause(_ seconds: Double = 2.5) { Thread.sleep(forTimeInterval: seconds) }
    private func slowType(_ field: XCUIElement, _ text: String) {
        for ch in text { field.typeText(String(ch)); Thread.sleep(forTimeInterval: 0.18) }
    }
    private func allowNotificationsIfAsked() {
        let alert = springboard.alerts.firstMatch
        if alert.waitForExistence(timeout: 2) {
            pause(1.5)
            alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
        }
    }
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, max: Int = 8) {
        for _ in 0..<max where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
    }

    func testDemo() {
        let app = XCUIApplication()

        // 0. The icon on the home screen (fresh installs land on a later page).
        XCUIDevice.shared.press(.home)
        pause(1)
        let icon = springboard.icons.matching(NSPredicate(format: "label CONTAINS[c] 'Sky Away'")).firstMatch
        for _ in 0..<2 where !(icon.exists && icon.isHittable) { springboard.swipeLeft(); pause(1) }
        XCTAssertTrue(icon.exists && icon.isHittable, "home-screen icon")
        if icon.exists { log.notice("DEMO_ICON \(icon.label, privacy: .public)") }
        mark("START")
        mark("CHAPTER Home screen")
        pause(3)

        // 1. First run.
        app.launchArguments = ["-resetStore"] + english
        app.launch()
        XCTAssertTrue(app.staticTexts["onb.title"].waitForExistence(timeout: 30))
        mark("CHAPTER First run: add a person")
        pause(3)
        app.textFields["onb.name"].tap()
        slowType(app.textFields["onb.name"], "Daan")
        pause(1)
        app.textFields["onb.city"].tap()
        slowType(app.textFields["onb.city"], "Vancou")
        let result = app.buttons["onb.result"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        pause(2)
        result.tap()
        pause(3)
        app.buttons["onb.cta"].tap()
        if app.buttons["widget.later"].waitForExistence(timeout: 10) {
            pause(3)
            app.buttons["widget.later"].tap()
        }
        XCTAssertTrue(app.descendants(matching: .any)["panel"].firstMatch.waitForExistence(timeout: 15))
        pause(3.5)
        app.terminate()

        // 2. Several people, one with a photo.
        app.launchArguments = ["-resetStore", "-seedFixtures", "-seedPhoto", "-systemNotifications"] + english
        app.launch()
        let panel = app.descendants(matching: .any).matching(identifier: "panel").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 20))
        mark("CHAPTER Main screen: several people, one with a photo")
        allowNotificationsIfAsked()
        pause(3.5)
        app.swipeUp(velocity: .slow)
        pause(2.5)
        app.swipeDown(velocity: .slow)
        pause(1.5)

        // 3. Their day.
        mark("CHAPTER Their day: next 24 hours, call window, coming up")
        panel.tap()
        XCTAssertTrue(app.descendants(matching: .any)["theirday.header"].waitForExistence(timeout: 10))
        pause(3.5)
        app.swipeUp(velocity: .slow)
        pause(3)
        app.swipeUp(velocity: .slow)
        pause(3)
        app.swipeUp(velocity: .slow)
        pause(3)
        app.navigationBars.buttons.firstMatch.tap()
        pause(1.5)

        app.terminate()

        // 4. A storm moment for Lena in Kraków. `simctl push` refuses a content-available-only payload
        // ("no user visible content"), so the app's debug path feeds the same push-payload.v1 data
        // to handlePush a few seconds after launch; the app then builds the notification as for a push.
        app.launchArguments = ["-seedFixtures", "-seedPhoto", "-systemNotifications", "-deliverTestMoment",
                               "-testMomentCity", "3094802", "-testMomentType", "storm", "-testMomentDelay", "4"] + english
        app.launch()
        XCTAssertTrue(panel.waitForExistence(timeout: 20))
        mark("CHAPTER A moment: storm notification and sky card")
        allowNotificationsIfAsked()
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] 'storm'")).firstMatch
        allowNotificationsIfAsked()
        if banner.waitForExistence(timeout: 25) {
            pause(2.5)
            banner.tap()
        } else {
            XCTFail("no storm banner")
        }
        let send = app.buttons["card.send"]
        if send.waitForExistence(timeout: 10) {
            pause(4)
            app.swipeUp(velocity: .slow)
            pause(2.5)
            send.tap()
            pause(4)
            // Close the share sheet without sending.
            let close = app.buttons.matching(NSPredicate(format: "label IN {'Close', 'Cancel'}")).firstMatch
            if close.waitForExistence(timeout: 3) { close.tap() } else { app.swipeDown(velocity: .fast) }
            pause(1.5)
            if app.buttons["card.close"].waitForExistence(timeout: 3) { app.buttons["card.close"].tap() }
        }
        pause(1.5)
        app.terminate()

        // 5. Paywall on free tier.
        app.launchArguments = ["-resetStore", "-seedFixtures", "-free"] + english
        app.launch()
        XCTAssertTrue(app.buttons["main.add"].waitForExistence(timeout: 20))
        mark("CHAPTER Paywall: adding a person on free tier")
        pause(2.5)
        app.buttons["main.add"].tap()
        pause(5)
        app.swipeUp(velocity: .slow)
        pause(3.5)
        let closePaywall = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pay.close' OR label == 'Close' OR label == 'Not now'")).firstMatch
        if closePaywall.exists { closePaywall.tap() } else { app.swipeDown(velocity: .fast) }
        pause(1)
        app.terminate()

        // 6. Settings.
        app.launchArguments = ["-resetStore", "-seedFixtures", "-seedPhoto"] + english
        app.launch()
        XCTAssertTrue(app.buttons["main.settings"].waitForExistence(timeout: 20))
        mark("CHAPTER Settings: people, rename, photo, delete, notifications, About")
        pause(1.5)
        app.buttons["main.settings"].tap()
        let rows = app.buttons.matching(identifier: "set.place.row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        pause(3)
        rows.element(boundBy: 1).tap()
        let nameField = app.textFields["set.place.name"]
        if nameField.waitForExistence(timeout: 5) {
            pause(2)
            nameField.tap()
            let old = (nameField.value as? String) ?? ""
            for _ in old { nameField.typeText(XCUIKeyboardKey.delete.rawValue); Thread.sleep(forTimeInterval: 0.08) }
            slowType(nameField, "Lena K")
            nameField.typeText("\n")
            pause(2.5)
        }
        app.navigationBars.buttons.firstMatch.tap()
        pause(2)
        rows.firstMatch.tap()
        let pick = app.buttons["set.photo.pick"]
        scrollTo(pick, in: app)
        pause(3.5)
        app.navigationBars.buttons.firstMatch.tap()
        pause(1.5)
        rows.element(boundBy: 2).swipeLeft()
        pause(2)
        app.buttons["set.place.swipe.delete"].firstMatch.tap()
        pause(3.5)
        let cancel = app.buttons["set.place.delete.cancel"]
        if cancel.exists && cancel.isHittable { cancel.tap() } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        }
        pause(1.5)
        let note = app.staticTexts["set.warnings_note"].firstMatch
        scrollTo(note, in: app)
        pause(3.5)
        let about = app.buttons["set.about"]
        scrollTo(about, in: app)
        pause(1.5)
        about.tap()
        pause(3)
        app.swipeUp(velocity: .slow)
        pause(3)
        mark("END")
    }
}
