import XCTest
import os

/// The owner's full feature demo (every landscape, many weathers). Skipped unless MW_WORLDDEMO=1
/// (xcodebuild: TEST_RUNNER_MW_WORLDDEMO=1), so it never runs in the normal suite or on CI. The app's
/// DEBUG `-seedDemoWorld` seeds made-up people with pinned weather; a host script records the
/// simulator and follows the "DEMO_" log lines (START, CHAPTER, END).
final class WorldDemoTour: XCTestCase {
    private let log = Logger(subsystem: "app.askyaway.ios.uitests", category: "demo")
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    /// The app's language: English, or Dutch with MW_DEMO_LANG=nl (xcodebuild: TEST_RUNNER_MW_DEMO_LANG=nl).
    /// Set the simulator itself to the same language for the home screen, widget and lock screen chapters.
    private let language = ProcessInfo.processInfo.environment["MW_DEMO_LANG"] == "nl"
        ? ["-AppleLanguages", "(nl)", "-AppleLocale", "nl_NL"]
        : ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    /// SpringBoard's own widget-editing buttons have no identifiers, so those steps match their labels
    /// in the simulator's language. Prefixes where iOS puts soft hyphens in the Dutch labels.
    private struct SystemLabels {
        let edit, done, addWidget, editHomeScreen, close, grabberPrefix, rectangularPrefix, circularPrefix: String
    }
    private let system = ProcessInfo.processInfo.environment["MW_DEMO_LANG"] == "nl"
        ? SystemLabels(edit: "Wijzig", done: "Gereed", addWidget: "Voeg widget toe", editHomeScreen: "Wijzig beginscherm",
                       close: "sluit", grabberPrefix: "Handgreep", rectangularPrefix: "Widget, Rechthoek",
                       circularPrefix: "Widget, Cirkel")
        : SystemLabels(edit: "Edit", done: "Done", addWidget: "Add Widget", editHomeScreen: "Edit Home Screen",
                       close: "close", grabberPrefix: "Sheet Grabber", rectangularPrefix: "Widget, Rectangular",
                       circularPrefix: "Widget, Circular")

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["MW_WORLDDEMO"] == "1", "demo recording only")
        continueAfterFailure = true
    }

    private func mark(_ event: String) { log.notice("DEMO_\(event, privacy: .public)") }
    private func pause(_ seconds: Double = 2.5) { Thread.sleep(forTimeInterval: seconds) }
    private func slowType(_ field: XCUIElement, _ text: String) {
        // A fresh simulator can take a moment to give the field keyboard focus.
        for _ in 0..<6 where !((field.value(forKey: "hasKeyboardFocus") as? Bool) ?? false) {
            field.tap(); pause(0.7)
        }
        for ch in text { field.typeText(String(ch)); Thread.sleep(forTimeInterval: 0.15) }
    }
    private func allowNotificationsIfAsked() {
        let alert = springboard.alerts.firstMatch
        if alert.waitForExistence(timeout: 2) {
            pause(1)
            alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
        }
    }
    private func at(_ element: XCUIElement, _ x: Double, _ y: Double) -> XCUICoordinate {
        element.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }
    /// A slow, even scroll of about half a screen.
    private func glide(_ app: XCUIApplication, up: Bool = true) {
        let from = at(app, 0.5, up ? 0.85 : 0.2), to = at(app, 0.5, up ? 0.2 : 0.85)
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: XCUIGestureVelocity(1100), thenHoldForDuration: 0.2)
    }
    private func toTop(_ app: XCUIApplication) {
        for _ in 0..<4 { app.swipeDown(velocity: .fast) }
    }

    /// Adds the rectangular and circular widgets to the lock screen and shows the result. Named
    /// elements only: the iOS 27 editor puts the widget row near the bottom, and the app sheet's close
    /// button only goes back to the app list, so the sheet is dragged away before Done.
    private func lockScreenWidgets() {
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        pause(1.5)
        XCUIDevice.shared.press(.home)
        pause(2)
        at(springboard, 0.5, 0.45).press(forDuration: 1.8)
        pause(2)
        let customize = springboard.buttons["posterboard-customize-button"]
        if customize.waitForExistence(timeout: 4) { customize.tap(); pause(2.5) }
        let reticle = springboard.buttons.matching(identifier: "grouped-widgets-reticle-view").firstMatch
        if reticle.waitForExistence(timeout: 4) { reticle.tap() }
        pause(2.5)
        let appCell = springboard.cells["A Sky Away"].firstMatch
        if appCell.waitForExistence(timeout: 4) { appCell.tap() }
        pause(2.5)
        for family in [system.rectangularPrefix, system.circularPrefix] {
            let tile = springboard.buttons.matching(NSPredicate(format: "value BEGINSWITH %@", family)).firstMatch
            if tile.waitForExistence(timeout: 3) { tile.tap() }
            pause(1.8)
        }
        if springboard.buttons[system.close].exists { springboard.buttons[system.close].tap() }
        pause(1.5)
        let grabber = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", system.grabberPrefix)).firstMatch
        if grabber.exists {
            grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: at(springboard, 0.5, 0.98))
        }
        pause(2)
        let done = springboard.buttons["editing-done"].firstMatch
        if done.waitForExistence(timeout: 3) { done.tap() }
        pause(2)
        XCUIDevice.shared.press(.home)   // leave the wallpaper picker
        pause(1.5)
        // WidgetKit loads the new widgets' timelines in the background; the wait is cut from the video.
        mark("CUT")
        pause(15)
        mark("KEEP")
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        pause(1.5)
        XCUIDevice.shared.press(.home)   // wake to the lock screen with the widgets
        pause(6)
        XCUIDevice.shared.press(.home)
        pause(1)
    }

    /// Re-records the lock screen chapter on its own, for splicing into the full demo.
    func testLockScreenChapter() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-seedDemoWorld"] + language
        mark("CUT")
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "panel").firstMatch.waitForExistence(timeout: 40))
        pause(3)
        XCUIDevice.shared.press(.home)
        pause(1)
        mark("START")
        mark("KEEP")
        mark("CHAPTER Lock screen widgets")
        lockScreenWidgets()
        mark("END")
    }

    func testWorldDemo() {
        let app = XCUIApplication()
        let panel = app.descendants(matching: .any).matching(identifier: "panel").firstMatch
        let result = app.buttons["onb.result"].firstMatch

        // Warm-up, not recorded: the first launch after install is slow.
        app.launchArguments = ["-resetStore"] + language
        mark("CUT")
        app.launch()
        _ = app.staticTexts["onb.title"].waitForExistence(timeout: 60)
        app.terminate()

        // 0. Icon.
        XCUIDevice.shared.press(.home)
        pause(1)
        mark("START")
        mark("CHAPTER Home screen")
        pause(1.5)

        // 1. First run: add a person through city search.
        app.launchArguments = ["-resetStore"] + language
        mark("CUT")
        app.launch()
        XCTAssertTrue(app.staticTexts["onb.title"].waitForExistence(timeout: 30))
        mark("KEEP")
        mark("CHAPTER First run: add a person by city search")
        pause(1)
        app.textFields["onb.name"].tap()
        slowType(app.textFields["onb.name"], "Sam")
        app.textFields["onb.city"].tap()
        slowType(app.textFields["onb.city"], "Siena")
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        pause(1)
        result.tap()
        pause(2)
        app.buttons["onb.cta"].tap()
        if app.buttons["widget.later"].waitForExistence(timeout: 10) {
            pause(1.5)
            app.buttons["widget.later"].tap()
        }
        XCTAssertTrue(panel.waitForExistence(timeout: 15))
        mark("KEEP")
        pause(2)
        app.terminate()

        // 2. The world: fifteen people, every landscape, pinned weathers.
        app.launchArguments = ["-resetStore", "-seedDemoWorld"] + language
        mark("CUT")
        app.launch()
        XCTAssertTrue(panel.waitForExistence(timeout: 20))
        mark("KEEP")
        mark("CHAPTER Main screen: fifteen places, five landscapes, many weathers")
        pause(2.5)
        for _ in 0..<8 { glide(app); pause(1.9) }

        // 3. Adding someone from the main screen (at the end of the list).
        let add = app.buttons["main.add"]
        for _ in 0..<6 where !(add.exists && add.isHittable) { app.swipeUp(velocity: .fast) }
        mark("CHAPTER Adding someone from the main screen")
        add.tap()
        let name = app.textFields["onb.name"]
        if name.waitForExistence(timeout: 8) {
            pause(1)
            name.tap(); slowType(name, "Opa")
            app.textFields["onb.city"].tap(); slowType(app.textFields["onb.city"], "Wellingt")
            if result.waitForExistence(timeout: 10) { pause(1); result.tap() }
            pause(2)
            let cta = app.buttons["onb.cta"]
            if cta.exists { cta.tap() }
            pause(2.5)
        } else {
            XCTFail("no add form")
        }
        toTop(app)
        pause(1)

        // 4. Their day for Mama (Cebu City, holidays), then a golden-hour and a snowy place.
        mark("CHAPTER Their day: 3:2 header, daylight, call window, next 24 hours, coming up")
        panel.tap()
        XCTAssertTrue(app.descendants(matching: .any)["theirday.header"].waitForExistence(timeout: 10))
        pause(3)
        for _ in 0..<3 { glide(app); pause(2.2) }
        app.navigationBars.buttons.firstMatch.tap()
        pause(1)
        for who in ["Opa · Tromsø"] {
            let card = app.descendants(matching: .any).matching(identifier: "panel")
                .matching(NSPredicate(format: "label CONTAINS %@", who.components(separatedBy: " ·").first!)).firstMatch
            for _ in 0..<10 where !(card.exists && card.isHittable) { glide(app) }
            guard card.exists else { continue }
            card.tap()
            pause(2.5)
            glide(app); pause(1.8)
            app.navigationBars.buttons.firstMatch.tap()
            pause(1)
        }
        app.terminate()

        // 5. A moment for Lena in Kraków, as a notification and a sky card.
        app.launchArguments = ["-seedDemoWorld", "-systemNotifications", "-deliverTestMoment",
                               "-testMomentCity", "3094802", "-testMomentType", "storm", "-testMomentDelay", "4"] + language
        mark("CUT")
        app.launch()
        XCTAssertTrue(panel.waitForExistence(timeout: 20))
        mark("KEEP")
        mark("CHAPTER A moment: notification and sky card")
        allowNotificationsIfAsked()
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] 'Lena'")).firstMatch
        mark("CUT")
        let deadline = Date().addingTimeInterval(40)
        while Date() < deadline && !banner.exists {
            let alert = springboard.alerts.firstMatch
            if alert.exists { pause(1); alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
            pause(0.5)
        }
        mark("KEEP")
        if banner.exists {
            pause(2)
            banner.tap()
            if app.buttons["card.send"].waitForExistence(timeout: 10) {
                pause(3.5)
                app.swipeUp(velocity: .slow)
                pause(2)
                if app.buttons["card.close"].exists { app.buttons["card.close"].tap() } else { app.swipeDown(velocity: .fast) }
            }
        } else {
            XCTFail("no moment banner")
        }
        pause(1)

        // 6. Settings.
        mark("CHAPTER Settings")
        toTop(app)
        app.buttons["main.settings"].tap()
        XCTAssertTrue(app.buttons.matching(identifier: "set.place.row").firstMatch.waitForExistence(timeout: 10))
        pause(2)
        glide(app); pause(1.5)
        let about = app.buttons["set.about"]
        for _ in 0..<6 where !(about.exists && about.isHittable) { glide(app) }
        if about.exists { about.tap(); pause(2.5) }
        app.terminate()

        // 7. Widgets: home screen and lock screen.
        mark("CHAPTER Home screen widget")
        XCUIDevice.shared.press(.home)
        pause(1)
        springboard.swipeRight()   // the Today view: a long press there lands on no icon
        pause(1)
        at(springboard, 0.5, 0.6).press(forDuration: 1.6)
        pause(1.5)
        let addWidget = springboard.buttons[system.addWidget]
        // The press may land on a widget there: its menu offers Edit Home Screen.
        let editHome = springboard.descendants(matching: .any).matching(NSPredicate(format: "label == %@", system.editHomeScreen)).firstMatch
        if !addWidget.exists && editHome.exists { editHome.tap(); pause(1) }
        if !addWidget.exists && springboard.buttons[system.edit].exists { springboard.buttons[system.edit].tap(); pause(1) }
        if addWidget.waitForExistence(timeout: 3) { addWidget.tap() }
        pause(2)
        let search = springboard.searchFields.firstMatch
        if search.waitForExistence(timeout: 5) { search.tap(); slowType(search, "Sky Away"); pause(1) }
        let row = springboard.descendants(matching: .any).matching(NSPredicate(format: "label == 'A Sky Away' AND elementType != %d",
                                         XCUIElement.ElementType.icon.rawValue)).firstMatch
        if row.waitForExistence(timeout: 5) { row.tap() }
        pause(2.5)
        springboard.swipeLeft(); pause(2)
        springboard.swipeRight(); pause(1)
        springboard.buttons.matching(NSPredicate(format: "label CONTAINS %@", system.addWidget)).firstMatch.tap()
        pause(2)
        if springboard.buttons[system.done].exists { springboard.buttons[system.done].tap() }
        pause(3)

        mark("CHAPTER Lock screen widgets")
        lockScreenWidgets()

        // 8. Large text.
        app.launchArguments = ["-seedDemoWorld", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXL"] + language
        mark("CUT")
        app.launch()
        XCTAssertTrue(panel.waitForExistence(timeout: 20))
        mark("KEEP")
        mark("CHAPTER Accessibility: large text")
        pause(2.5)
        glide(app); pause(1.8)
        toTop(app)
        pause(1)
        panel.tap()
        pause(3.5)
        glide(app); pause(2.5)
        mark("END")
    }
}
