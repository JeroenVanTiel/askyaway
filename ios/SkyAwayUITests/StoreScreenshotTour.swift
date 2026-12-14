import XCTest
import os

/// App Store screenshots on a 6.9" iPhone. Skipped unless MW_STORE=1 (xcodebuild:
/// TEST_RUNNER_MW_STORE=1), so it never runs in the normal suite or on CI. The host script sets the
/// simulator's appearance, language and status bar; MW_DEMO_LANG=nl runs the app in Dutch and
/// MW_STORE_PEOPLE / MW_STORE_NOW override the seeded people and the pinned clock. Export with
/// `xcrun xcresulttool export attachments`.
final class StoreScreenshotTour: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private var language: [String] {
        env["MW_DEMO_LANG"] == "nl" ? ["-AppleLanguages", "(nl)", "-AppleLocale", "nl_NL"]
                                    : ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }
    /// 09:41 in Amsterdam (the demo's home city), matching the status bar.
    private var now: String { env["MW_STORE_NOW"] ?? "2026-12-14T08:41:00Z" }
    private var people: String { env["MW_STORE_PEOPLE"] ?? "Ibrahim,Mama,Opa,Kenji,Jack" }
    private var seeded: [String] {
        ["-resetStore", "-seedDemoWorld", "-demoNow", now, "-demoPeople", people] + language
    }

    override func setUpWithError() throws {
        try XCTSkipUnless(env["MW_STORE"] == "1", "store screenshots only")
        continueAfterFailure = true
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2.5)   // let the sky settle
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func slowType(_ field: XCUIElement, _ text: String) {
        for _ in 0..<6 where !((field.value(forKey: "hasKeyboardFocus") as? Bool) ?? false) {
            field.tap(); Thread.sleep(forTimeInterval: 0.7)
        }
        field.typeText(text)
    }

    /// Main screen, Their day, Send this sky.
    func testSkies() {
        let app = XCUIApplication()
        app.launchArguments = seeded
        app.launch()
        let panel = app.descendants(matching: .any).matching(identifier: "panel").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 40))
        shot("main")
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)),
                   withVelocity: XCUIGestureVelocity(600), thenHoldForDuration: 0.5)
        shot("main-scrolled")
        for _ in 0..<3 { app.swipeDown(velocity: .fast) }

        let who = env["MW_STORE_THEIRDAY"] ?? "Mama"
        let target = app.descendants(matching: .any).matching(identifier: "panel")
            .matching(NSPredicate(format: "label BEGINSWITH %@", who)).firstMatch
        (target.exists ? target : panel).tap()
        XCTAssertTrue(app.descendants(matching: .any)["theirday.header"].waitForExistence(timeout: 10))
        shot("theirday")
        app.swipeUp(velocity: .slow)
        shot("theirday-scrolled")

        let send = app.buttons["theirday.sendSky"]
        for _ in 0..<4 where !(send.exists && send.isHittable) { app.swipeUp() }
        send.tap()
        XCTAssertTrue(app.buttons["card.send"].waitForExistence(timeout: 10))
        shot("skycard")
    }

    /// Onboarding with a name and a chosen city, then the widget prompt.
    func testOnboarding() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore"] + language
        app.launch()
        XCTAssertTrue(app.staticTexts["onb.title"].waitForExistence(timeout: 60))
        shot("onboarding-empty")
        slowType(app.textFields["onb.name"], "Lena")
        slowType(app.textFields["onb.city"], "Kraków")
        let result = app.buttons["onb.result"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 15))
        shot("onboarding-search")
        result.tap()
        Thread.sleep(forTimeInterval: 1)
        if app.keyboards.firstMatch.exists { app.staticTexts["onb.title"].tap() }
        shot("onboarding-filled")
        app.buttons["onb.cta"].tap()
        if app.buttons["widget.later"].waitForExistence(timeout: 15) { shot("widget-prompt") }
    }

    /// The medium widget on the home screen. The widget follows the real clock (WidgetKit has no
    /// pinned time), so the host script runs this with MW_STORE_NOW close to the real time.
    func testWidget() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let nl = env["MW_DEMO_LANG"] == "nl"
        let app = XCUIApplication()
        app.launchArguments = seeded
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "panel").firstMatch.waitForExistence(timeout: 40))
        Thread.sleep(forTimeInterval: 2)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 1.6)
        Thread.sleep(forTimeInterval: 1.5)
        let edit = springboard.buttons[nl ? "Wijzig" : "Edit"]
        let addWidget = springboard.buttons[nl ? "Voeg widget toe" : "Add Widget"]
        if !addWidget.exists && edit.exists { edit.tap(); Thread.sleep(forTimeInterval: 1) }
        XCTAssertTrue(addWidget.waitForExistence(timeout: 4))
        addWidget.tap()
        Thread.sleep(forTimeInterval: 2)
        let row = springboard.descendants(matching: .any).matching(NSPredicate(format: "label == 'A Sky Away' AND elementType != %d",
                                         XCUIElement.ElementType.icon.rawValue)).firstMatch
        // A fresh install's widgets reach the gallery after a while: close it and look again.
        for attempt in 0..<6 {
            let search = springboard.searchFields.firstMatch
            if search.waitForExistence(timeout: 5) { search.tap(); search.typeText("Sky Away"); Thread.sleep(forTimeInterval: 1.5) }
            if row.exists || attempt == 5 { break }
            springboard.buttons[nl ? "sluit" : "close"].firstMatch.tap()
            Thread.sleep(forTimeInterval: 10)
            if !addWidget.exists && edit.exists { edit.tap(); Thread.sleep(forTimeInterval: 1) }
            addWidget.tap()
            Thread.sleep(forTimeInterval: 2)
        }
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        Thread.sleep(forTimeInterval: 2.5)
        springboard.swipeLeft()   // small → medium
        Thread.sleep(forTimeInterval: 2)
        springboard.buttons.matching(NSPredicate(format: "label CONTAINS %@", nl ? "Voeg widget toe" : "Add Widget")).firstMatch.tap()
        Thread.sleep(forTimeInterval: 2)
        let done = springboard.buttons[nl ? "Gereed" : "Done"]
        if done.exists { done.tap() }
        Thread.sleep(forTimeInterval: 12)   // WidgetKit loads the timeline
        shot("widget-home")
    }

    /// The App Store preview: skies animating, Their day, Send this sky. The host script records the
    /// simulator and keeps what lies between the "STORE_START" and "STORE_END" log lines.
    func testPreviewVideo() {
        let log = Logger(subsystem: "app.askyaway.ios.uitests", category: "store")
        func pause(_ s: Double) { Thread.sleep(forTimeInterval: s) }
        func glide(_ app: XCUIApplication, up: Bool) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.8 : 0.3))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.3 : 0.8))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: XCUIGestureVelocity(900), thenHoldForDuration: 0.3)
        }
        let app = XCUIApplication()
        app.launchArguments = seeded
        app.launch()
        let panel = app.descendants(matching: .any).matching(identifier: "panel").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 40))
        pause(3)
        log.notice("STORE_START")
        pause(4)
        glide(app, up: true); pause(2.5)
        glide(app, up: false); pause(1.2)
        let mama = app.descendants(matching: .any).matching(identifier: "panel")
            .matching(NSPredicate(format: "label BEGINSWITH 'Mama'")).firstMatch
        (mama.exists ? mama : panel).tap()
        XCTAssertTrue(app.descendants(matching: .any)["theirday.header"].waitForExistence(timeout: 10))
        pause(3)
        glide(app, up: true); pause(2)
        let send = app.buttons["theirday.sendSky"]
        for _ in 0..<3 where !(send.exists && send.isHittable) { glide(app, up: true); pause(0.5) }
        send.tap()
        XCTAssertTrue(app.buttons["card.send"].waitForExistence(timeout: 10))
        pause(4)
        log.notice("STORE_END")
        pause(1)
    }
}
