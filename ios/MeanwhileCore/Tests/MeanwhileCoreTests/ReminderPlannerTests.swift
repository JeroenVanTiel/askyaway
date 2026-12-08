// T076: important-day reminders 3 days before and on the day, 09:00 home time (REQ-DAY-005).
import XCTest
@testable import MeanwhileCore

final class ReminderPlannerTests: XCTestCase {
    private let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    private func fixture(_ name: String) throws -> PlaceFile {
        try JSONDecoder().decode(PlaceFile.self, from: TestSupport.data("fixtures/place-files/\(name).json"))
    }

    func testSchedulesThreeDaysBeforeAndOnTheDayAtNineHomeTime() throws {
        let file = try fixture("krakow") // 2026-12-06 important_day St. Nicholas; the rest are public holidays
        let reminders = ReminderPlanner.plan(placeId: "lena", days: file.days, homeTimeZone: amsterdam,
                                             now: date("2026-11-29T15:00:00Z"))
        XCTAssertEqual(reminders.map(\.fireDate), [date("2026-12-03T08:00:00Z"), date("2026-12-06T08:00:00Z")])
        XCTAssertEqual(reminders.map(\.daysBefore), [3, 0])
        XCTAssertEqual(Set(reminders.map(\.nameKey)), ["day.saint_nicholas"])
    }

    func testNineIsInTheHomeTimeZoneNotThePlaces() throws {
        let file = try fixture("tromso-polar-night") // 2026-12-24 important_day Christmas Eve
        let manila = TimeZone(identifier: "Asia/Manila")!
        let reminders = ReminderPlanner.plan(placeId: "opa", days: file.days, homeTimeZone: manila,
                                             now: date("2026-11-29T15:00:00Z"))
        XCTAssertEqual(reminders.map(\.fireDate), [date("2026-12-21T01:00:00Z"), date("2026-12-24T01:00:00Z")])
    }

    func testPublicHolidaysAndPastTimesAreSkipped() throws {
        let file = try fixture("cebu") // public holidays only
        XCTAssertTrue(ReminderPlanner.plan(placeId: "mama", days: file.days, homeTimeZone: amsterdam,
                                           now: date("2026-11-29T15:00:00Z")).isEmpty)
        let krakow = try fixture("krakow")
        let late = ReminderPlanner.plan(placeId: "lena", days: krakow.days, homeTimeZone: amsterdam,
                                        now: date("2026-12-04T10:00:00Z"))
        XCTAssertEqual(late.map(\.daysBefore), [0])
    }

    func testIdentifiersAreStableSoARefreshReplacesThem() throws {
        let file = try fixture("krakow")
        let a = ReminderPlanner.plan(placeId: "lena", days: file.days, homeTimeZone: amsterdam, now: date("2026-11-29T15:00:00Z"))
        let b = ReminderPlanner.plan(placeId: "lena", days: file.days, homeTimeZone: amsterdam, now: date("2026-11-30T15:00:00Z"))
        XCTAssertEqual(a.map(\.id), b.map(\.id))
        XCTAssertEqual(a.map(\.id), ["reminder.lena.2026-12-06.3", "reminder.lena.2026-12-06.0"])
        XCTAssertTrue(a.allSatisfy { $0.id.hasPrefix(ReminderPlanner.identifierPrefix(placeId: "lena")) })
    }
}
