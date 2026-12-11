import XCTest
@testable import SkyAway

/// "today" / "tomorrow" must follow the injected clock only, never the real time of day or the
/// device's own time zone, so the Their day snapshots match at any hour on any machine.
final class RelativeDayTests: XCTestCase {
    private var savedZone: TimeZone!

    override func setUp() {
        super.setUp()
        savedZone = NSTimeZone.default
    }

    override func tearDown() {
        NSTimeZone.default = savedZone
        super.tearDown()
    }

    func testWordFollowsTheInjectedClockInEveryDeviceZone() throws {
        let en = Locale(identifier: "en_US")
        let now = Date(timeIntervalSince1970: 1_795_966_800) // 2026-11-29T15:40:00Z
        // The device zones sit far apart so that, at any real hour, some of them are on another
        // calendar day than the home zone.
        let deviceZones = ["Pacific/Kiritimati", "Pacific/Pago_Pago", "America/Los_Angeles", "Asia/Manila"]
        let homeZones = ["Europe/Amsterdam", "Asia/Manila", "Pacific/Kiritimati", "Pacific/Pago_Pago"]
        for device in deviceZones {
            NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: device))
            for homeID in homeZones {
                let home = try XCTUnwrap(TimeZone(identifier: homeID))
                var cal = Calendar(identifier: .gregorian)
                cal.timeZone = home
                let noonToday = try XCTUnwrap(cal.date(bySettingHour: 12, minute: 0, second: 0, of: now))
                let context = "device \(device), home \(homeID)"
                XCTAssertEqual(Formatting.relativeDay(noonToday, now: now, home, locale: en), "today", context)
                XCTAssertEqual(Formatting.relativeDay(noonToday.addingTimeInterval(86_400), now: now, home, locale: en),
                               "tomorrow", context)
                XCTAssertEqual(Formatting.relativeDay(noonToday.addingTimeInterval(-86_400), now: now, home, locale: en),
                               "yesterday", context)
            }
        }
    }
}
