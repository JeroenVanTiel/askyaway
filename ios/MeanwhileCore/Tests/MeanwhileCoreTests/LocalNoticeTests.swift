// T103: awake reminders (REQ-DAY-006) and time-difference change notices (REQ-DAY-007), planned on
// the device from the OS time-zone database. 2027 change dates: Europe 28 Mar and 31 Oct (01:00Z),
// US 14 Mar (07:00Z) and 7 Nov (06:00Z), Sydney 4 Apr (Apr 3 16:00Z) and 3 Oct (Oct 2 16:00Z).
import XCTest
@testable import MeanwhileCore

final class AwakePlannerTests: XCTestCase {
    private let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
    private let cebu = TimeZone(identifier: "Asia/Manila")!
    private let newYork = TimeZone(identifier: "America/New_York")!
    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    private func homeClock(_ date: Date, _ tz: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let c = cal.dateComponents([.month, .day, .hour, .minute], from: date)
        return String(format: "%02d-%02d %02d:%02d", c.month!, c.day!, c.hour!, c.minute!)
    }

    func testOneReminderPerDayAtTheCallWindowStartAcrossSpringForward() {
        // Cebu wakes at 00:00 Amsterdam time, so the window opens when home wakes at 07:00.
        let plan = AwakePlanner.plan(placeId: "mama", now: date("2027-03-26T12:00:00Z"), home: amsterdam,
                                     homeHours: .standard, place: cebu, placeHours: .standard)
        XCTAssertEqual(Array(plan.prefix(3).map(\.fireDate)),
                       [date("2027-03-27T06:00:00Z"), date("2027-03-28T05:00:00Z"), date("2027-03-29T05:00:00Z")])
        XCTAssertEqual(plan.count, AwakePlanner.days, "one per day for the planning horizon; today's window already opened")
        XCTAssertEqual(Set(plan.map(\.homeDate)).count, plan.count, "at most one per place per day")
        XCTAssertTrue(plan.allSatisfy { homeClock($0.fireDate, amsterdam).hasSuffix("07:00") })
        XCTAssertEqual(plan.first?.id, "awake.mama.2027-03-27")
        XCTAssertTrue(plan.allSatisfy { $0.id.hasPrefix(AwakePlanner.identifierPrefix(placeId: "mama")) })
    }

    func testFallBackKeepsSevenOClockHomeTime() {
        let plan = AwakePlanner.plan(placeId: "mama", now: date("2027-10-29T12:00:00Z"), home: amsterdam,
                                     homeHours: .standard, place: cebu, placeHours: .standard)
        XCTAssertEqual(Array(plan.prefix(3).map(\.fireDate)),
                       [date("2027-10-30T05:00:00Z"), date("2027-10-31T06:00:00Z"), date("2027-11-01T06:00:00Z")])
    }

    func testPlaceWakingDecidesTheTimeAndFollowsBothChangeDates() {
        // New York wakes at 13:00 Amsterdam time, 12:00 between the US (14 Mar) and EU (28 Mar) changes.
        let plan = AwakePlanner.plan(placeId: "lena", now: date("2027-03-12T00:00:00Z"), home: amsterdam,
                                     homeHours: .standard, place: newYork, placeHours: .standard, days: 20)
        let byDate = Dictionary(uniqueKeysWithValues: plan.map { ($0.homeDate, homeClock($0.fireDate, amsterdam)) })
        XCTAssertEqual(byDate["2027-03-13"], "03-13 13:00")
        XCTAssertEqual(byDate["2027-03-15"], "03-15 12:00")
        XCTAssertEqual(byDate["2027-03-27"], "03-27 12:00")
        XCTAssertEqual(byDate["2027-03-29"], "03-29 13:00")
    }

    func testNeverInsideTheHomeSleepingHours() {
        let zones = ["Asia/Manila", "America/New_York", "Australia/Sydney", "America/Los_Angeles", "Asia/Kolkata",
                     "Pacific/Auckland", "America/Paramaribo"].map { TimeZone(identifier: $0)! }
        let homes = [WakingHours.standard, WakingHours(start: 9 * 60, end: 17 * 60), WakingHours(start: 10 * 60, end: 2 * 60)]
        let places = [WakingHours.standard, WakingHours(start: 22 * 60, end: 2 * 60), WakingHours(start: 5 * 60, end: 21 * 60)]
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = amsterdam
        for now in [date("2027-03-25T09:00:00Z"), date("2027-10-28T09:00:00Z")] {
            for zone in zones { for home in homes { for place in places {
                let plan = AwakePlanner.plan(placeId: "p", now: now, home: amsterdam, homeHours: home, place: zone, placeHours: place)
                XCTAssertEqual(Set(plan.map(\.homeDate)).count, plan.count, "\(zone.identifier) duplicate day")
                for reminder in plan {
                    XCTAssertGreaterThan(reminder.fireDate, now)
                    let c = cal.dateComponents([.hour, .minute], from: reminder.fireDate)
                    XCTAssertTrue(home.contains(minute: c.hour! * 60 + c.minute!),
                                  "\(zone.identifier) \(home) \(place): \(reminder.fireDate) is in the home sleeping hours")
                }
            } } }
        }
    }

    func testNoSharedWakingHoursMeansNoReminder() {
        // Home 08:00–16:00, place 08:00–16:00 at +12h: never both awake.
        let auckland = TimeZone(identifier: "Pacific/Auckland")!
        let plan = AwakePlanner.plan(placeId: "p", now: date("2027-06-01T00:00:00Z"), home: amsterdam,
                                     homeHours: WakingHours(start: 480, end: 960), place: auckland,
                                     placeHours: WakingHours(start: 480, end: 960))
        XCTAssertEqual(plan, [])
    }
}

final class OffsetChangeTests: XCTestCase {
    private let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    private func zone(_ id: String) -> TimeZone { TimeZone(identifier: id)! }
    private let hour = 3600

    func testCebuHasNoDaylightSavingSoOnlyTheHomeChangesCount() {
        let changes = OffsetChangePlanner.changes(home: amsterdam, place: zone("Asia/Manila"),
                                                  from: date("2027-01-01T00:00:00Z"), until: date("2028-01-01T00:00:00Z"))
        XCTAssertEqual(changes.map(\.at), [date("2027-03-28T01:00:00Z"), date("2027-10-31T01:00:00Z")])
        XCTAssertEqual(changes.map(\.oldOffset), [7 * hour, 6 * hour])
        XCTAssertEqual(changes.map(\.newOffset), [6 * hour, 7 * hour])
    }

    func testNewYorkChangesOnOtherDatesSoTheGapMovesFourTimes() {
        let changes = OffsetChangePlanner.changes(home: amsterdam, place: zone("America/New_York"),
                                                  from: date("2027-01-01T00:00:00Z"), until: date("2028-01-01T00:00:00Z"))
        XCTAssertEqual(changes.map(\.at), [date("2027-03-14T07:00:00Z"), date("2027-03-28T01:00:00Z"),
                                           date("2027-10-31T01:00:00Z"), date("2027-11-07T06:00:00Z")])
        XCTAssertEqual(changes.map(\.newOffset), [-5 * hour, -6 * hour, -5 * hour, -6 * hour])
    }

    func testSydneyIsInTheOtherHemisphere() {
        let changes = OffsetChangePlanner.changes(home: amsterdam, place: zone("Australia/Sydney"),
                                                  from: date("2027-01-01T00:00:00Z"), until: date("2028-01-01T00:00:00Z"))
        XCTAssertEqual(changes.map(\.at), [date("2027-03-28T01:00:00Z"), date("2027-04-03T16:00:00Z"),
                                           date("2027-10-02T16:00:00Z"), date("2027-10-31T01:00:00Z")])
        XCTAssertEqual(changes.map(\.oldOffset), [10 * hour, 9 * hour, 8 * hour, 9 * hour])
        XCTAssertEqual(changes.map(\.newOffset), [9 * hour, 8 * hour, 9 * hour, 10 * hour])
    }

    func testSameZoneNeverChanges() {
        XCTAssertEqual(OffsetChangePlanner.changes(home: amsterdam, place: zone("Europe/Berlin"),
                                                   from: date("2027-01-01T00:00:00Z"), until: date("2028-01-01T00:00:00Z")), [])
    }

    func testTheirDayLineShowsFromSevenDaysBefore() {
        let cebu = zone("Asia/Manila")
        XCTAssertNil(OffsetChangePlanner.upcoming(home: amsterdam, place: cebu, now: date("2027-03-21T00:59:00Z")))
        let line = OffsetChangePlanner.upcoming(home: amsterdam, place: cebu, now: date("2027-03-21T01:00:00Z"))
        XCTAssertEqual(line?.at, date("2027-03-28T01:00:00Z"))
        XCTAssertEqual(line?.newOffset, 6 * hour)
        XCTAssertNotNil(OffsetChangePlanner.upcoming(home: amsterdam, place: cebu, now: date("2027-03-28T00:59:00Z")))
        XCTAssertNil(OffsetChangePlanner.upcoming(home: amsterdam, place: cebu, now: date("2027-03-28T01:00:00Z")))
    }

    func testOneNoticeTwoDaysBeforeAtNineHomeTime() {
        let notices = OffsetChangePlanner.notices(placeId: "mama", home: amsterdam, place: zone("Asia/Manila"),
                                                  now: date("2027-01-01T00:00:00Z"), horizonDays: 365)
        XCTAssertEqual(notices.map(\.fireDate), [date("2027-03-26T08:00:00Z"), date("2027-10-29T07:00:00Z")])
        XCTAssertEqual(notices.map(\.id), ["offset.mama.2027-03-28", "offset.mama.2027-10-31"])
        XCTAssertTrue(notices.allSatisfy { $0.id.hasPrefix(OffsetChangePlanner.identifierPrefix(placeId: "mama")) })
    }

    func testNoticeDayIsTheHomeDayOfTheChange() {
        // Sydney's April change happens on Saturday evening in Amsterdam, so the notice is on Thursday.
        let notices = OffsetChangePlanner.notices(placeId: "opa", home: amsterdam, place: zone("Australia/Sydney"),
                                                  now: date("2027-03-01T00:00:00Z"), horizonDays: 60)
        XCTAssertEqual(notices.map(\.fireDate), [date("2027-03-26T08:00:00Z"), date("2027-04-01T07:00:00Z")])
        XCTAssertEqual(notices.map(\.homeDate), ["2027-03-28", "2027-04-03"])
    }

    func testNewYorkNoticesAndPastNoticesAreSkipped() {
        let notices = OffsetChangePlanner.notices(placeId: "lena", home: amsterdam, place: zone("America/New_York"),
                                                  now: date("2027-03-12T09:00:00Z"), horizonDays: 300)
        // The 14 March notice (12 March 08:00Z) is already past.
        XCTAssertEqual(notices.map(\.fireDate), [date("2027-03-26T08:00:00Z"), date("2027-10-29T07:00:00Z"),
                                                 date("2027-11-05T08:00:00Z")])
    }
}
