import Foundation
import XCTest
@testable import SkyAwayCore

/// Call window (REQ-DAY-002) and call badge (REQ-DAY-003). Every case injects `now` and both time
/// zones; nothing reads the device clock or zone.
final class CallWindowTests: XCTestCase {
    let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
    let cebu = TimeZone(identifier: "Asia/Manila")!
    let standard = WakingHours(start: 7 * 60, end: 23 * 60)

    func date(_ iso: String) -> Date { Date(timeIntervalSince1970: parseISO8601Millis(iso)! / 1000) }

    /// "HH:mm–HH:mm yyyy-MM-dd" of an interval in `tz` (the start date), for readable assertions.
    func wall(_ interval: DateInterval, _ tz: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        func hm(_ d: Date) -> String {
            let c = cal.dateComponents([.hour, .minute], from: d)
            return String(format: "%02d:%02d", c.hour!, c.minute!)
        }
        let day = cal.dateComponents([.year, .month, .day], from: interval.start)
        return String(format: "%@–%@ %04d-%02d-%02d", hm(interval.start), hm(interval.end), day.year!, day.month!, day.day!)
    }

    func window(_ now: String, home: TimeZone? = nil, homeHours: WakingHours? = nil,
                place: TimeZone? = nil, placeHours: WakingHours? = nil) -> CallWindowResult {
        CallWindow.compute(now: date(now), home: home ?? amsterdam, homeHours: homeHours ?? standard,
                           place: place ?? cebu, placeHours: placeHours ?? standard)
    }

    // MARK: Call window

    func testAmsterdamCebuReference() throws {
        let result = window("2026-11-29T16:40:00+01:00")
        guard case .window(let w) = result else { return XCTFail("expected a window, got \(result)") }
        XCTAssertEqual(wall(w, amsterdam), "07:00–16:00 2026-11-30")
        XCTAssertEqual(w.start, date("2026-11-30T07:00:00+01:00"))
        XCTAssertEqual(w.end, date("2026-11-30T16:00:00+01:00"))
    }

    func testInsideTheWindowStartsNow() throws {
        let result = window("2026-11-30T10:00:00+01:00")
        guard case .window(let w) = result else { return XCTFail("expected a window, got \(result)") }
        XCTAssertEqual(wall(w, amsterdam), "10:00–16:00 2026-11-30")
    }

    func testWindowIsClippedToTheNext24Hours() throws {
        // 06:00 home: the overlap that starts at 07:00 runs to 16:00, well inside 24 h.
        let early = window("2026-11-30T06:00:00+01:00")
        guard case .window(let w) = early else { return XCTFail("expected a window, got \(early)") }
        XCTAssertEqual(wall(w, amsterdam), "07:00–16:00 2026-11-30")
        // 20:00 home on 11-29: next overlap starts at 07:00 on 11-30, well inside the horizon.
        guard case .window(let w2) = window("2026-11-29T20:00:00+01:00") else { return XCTFail() }
        XCTAssertLessThanOrEqual(w2.end, date("2026-11-30T20:00:00+01:00"))
    }

    func testNoOverlapEverHasNoNextWindow() {
        // Home 07:00–12:00 Amsterdam; place 07:00–12:00 Cebu is 00:00–05:00 Amsterdam.
        let morning = WakingHours(start: 7 * 60, end: 12 * 60)
        XCTAssertEqual(window("2026-11-29T16:40:00+01:00", homeHours: morning, placeHours: morning), .noOverlap(next: nil))
    }

    func testNoOverlapTodayReturnsTheNextOverlapAfterADSTShift() throws {
        // Home 07:00–08:00 Amsterdam; place 13:00–14:00 Cebu. Before 2027-03-28 that is
        // 06:00–07:00 Amsterdam (touching, no overlap); from 2027-03-28 (CEST) it is 07:00–08:00.
        let result = window("2027-03-26T12:00:00+01:00",
                            homeHours: WakingHours(start: 7 * 60, end: 8 * 60),
                            placeHours: WakingHours(start: 13 * 60, end: 14 * 60))
        guard case .noOverlap(let next?) = result else { return XCTFail("expected no overlap with a next one, got \(result)") }
        XCTAssertEqual(wall(next, amsterdam), "07:00–08:00 2027-03-28")
        XCTAssertEqual(next.start, date("2027-03-28T05:00:00Z"))
    }

    // MARK: Europe DST (last Sunday of March and October)

    func testSpringForward20270328() throws {
        // Amsterdam moves to UTC+2: Cebu is 6 h ahead, so the window ends an hour later in home time.
        let result = window("2027-03-27T20:00:00+01:00")
        guard case .window(let w) = result else { return XCTFail("expected a window, got \(result)") }
        XCTAssertEqual(wall(w, amsterdam), "07:00–17:00 2027-03-28")
        XCTAssertEqual(w.duration, 10 * 3600)
    }

    func testFallBack20271031() throws {
        // Amsterdam moves back to UTC+1: Cebu is 7 h ahead again.
        let result = window("2027-10-30T20:00:00+02:00")
        guard case .window(let w) = result else { return XCTFail("expected a window, got \(result)") }
        XCTAssertEqual(wall(w, amsterdam), "07:00–16:00 2027-10-31")
        XCTAssertEqual(w.duration, 9 * 3600)
    }

    func testDayBeforeFallBackStillUsesSummerTime() throws {
        guard case .window(let w) = window("2027-10-29T20:00:00+02:00") else { return XCTFail() }
        XCTAssertEqual(wall(w, amsterdam), "07:00–17:00 2027-10-30")
    }

    func testPlaceSideDSTWithHomeInCebu() throws {
        // Home Cebu, place Amsterdam; on 2027-03-28 the place's 07:00 is 13:00 Cebu (was 14:00).
        let result = window("2027-03-28T08:00:00+08:00", home: cebu, place: amsterdam)
        guard case .window(let w) = result else { return XCTFail("expected a window, got \(result)") }
        XCTAssertEqual(wall(w, cebu), "13:00–23:00 2027-03-28")
    }

    func testWindowEdgeInsideTheSpringForwardGap() throws {
        // 02:30 does not exist in Amsterdam on 2027-03-28; the window starts when the clock reaches 03:00.
        let result = window("2027-03-28T01:00:00+01:00", home: amsterdam, homeHours: WakingHours(start: 0, end: 24 * 60),
                            place: amsterdam, placeHours: WakingHours(start: 2 * 60 + 30, end: 10 * 60))
        guard case .window(let w) = result else { return XCTFail("expected a window, got \(result)") }
        XCTAssertEqual(w.start, date("2027-03-28T03:00:00+02:00"))
        XCTAssertEqual(wall(w, amsterdam), "03:00–10:00 2027-03-28")
    }

    func testWindowCrossingMidnight() throws {
        // Place 10:00–02:00 Cebu; home 07:00–23:00 Amsterdam. At 16:40 home (23:40 Cebu) both are awake.
        let result = window("2026-11-29T16:40:00+01:00", placeHours: WakingHours(start: 10 * 60, end: 2 * 60))
        guard case .window(let w) = result else { return XCTFail("expected a window, got \(result)") }
        XCTAssertEqual(wall(w, amsterdam), "16:40–19:00 2026-11-29")
    }

    // MARK: Badge (REQ-DAY-003), table-driven

    struct BadgeCase {
        var now: String
        var homeHours: WakingHours
        var placeHours: WakingHours
        var expected: CallBadge
        var note: String
    }

    func testBadgeTable() {
        let s = standard
        let cases: [BadgeCase] = [
            .init(now: "2026-11-29T16:40:00+01:00", homeHours: s, placeHours: s, expected: .late, note: "23:40 Cebu, after 23:00"),
            .init(now: "2026-11-30T10:00:00+01:00", homeHours: s, placeHours: s, expected: .goodTime, note: "17:00 Cebu, both awake"),
            .init(now: "2026-11-30T07:00:00+01:00", homeHours: s, placeHours: s, expected: .goodTime, note: "window start is inclusive"),
            .init(now: "2026-11-30T16:00:00+01:00", homeHours: s, placeHours: s, expected: .late, note: "window end is exclusive (23:00 Cebu)"),
            .init(now: "2026-11-29T23:30:00+01:00", homeHours: s, placeHours: s, expected: .early, note: "06:30 Cebu, before 07:00"),
            .init(now: "2026-11-29T19:30:00+01:00", homeHours: s, placeHours: s, expected: .late, note: "02:30 Cebu, first half of the night"),
            .init(now: "2026-11-29T21:00:00+01:00", homeHours: s, placeHours: s, expected: .early, note: "04:00 Cebu, second half of the night"),
            .init(now: "2026-11-30T02:00:00+01:00", homeHours: s, placeHours: s, expected: .none, note: "09:00 Cebu but home is asleep"),
            // Edited waking windows.
            .init(now: "2026-11-29T22:00:00+01:00", homeHours: s, placeHours: WakingHours(start: 5 * 60, end: 21 * 60),
                  expected: .goodTime, note: "05:00 Cebu with a 05:00 start"),
            .init(now: "2026-11-30T08:00:00+01:00", homeHours: s, placeHours: WakingHours(start: 16 * 60, end: 23 * 60),
                  expected: .early, note: "15:00 Cebu with a 16:00 start"),
            .init(now: "2026-11-30T08:00:00+01:00", homeHours: s, placeHours: WakingHours(start: 7 * 60, end: 14 * 60),
                  expected: .late, note: "15:00 Cebu with a 14:00 end"),
            .init(now: "2026-11-29T23:30:00+01:00", homeHours: WakingHours(start: 6 * 60, end: 24 * 60),
                  placeHours: WakingHours(start: 6 * 60, end: 23 * 60), expected: .goodTime, note: "home to midnight, 06:30 Cebu"),
            .init(now: "2026-11-30T06:30:00+01:00", homeHours: WakingHours(start: 6 * 60, end: 22 * 60),
                  placeHours: s, expected: .goodTime, note: "earlier home start"),
            // A place window that crosses midnight (10:00–02:00 Cebu).
            .init(now: "2026-11-29T18:00:00+01:00", homeHours: s, placeHours: WakingHours(start: 10 * 60, end: 2 * 60),
                  expected: .goodTime, note: "01:00 Cebu, inside a window that crosses midnight"),
            .init(now: "2026-11-29T20:00:00+01:00", homeHours: s, placeHours: WakingHours(start: 10 * 60, end: 2 * 60),
                  expected: .late, note: "03:00 Cebu, just after 02:00"),
            .init(now: "2026-11-30T01:00:00+01:00", homeHours: WakingHours(start: 0, end: 24 * 60),
                  placeHours: WakingHours(start: 10 * 60, end: 2 * 60), expected: .early, note: "08:00 Cebu, before 10:00"),
        ]
        for c in cases {
            let badge = CallWindow.badge(now: date(c.now), home: amsterdam, homeHours: c.homeHours,
                                         place: cebu, placeHours: c.placeHours)
            XCTAssertEqual(badge, c.expected, "\(c.now): \(c.note)")
        }
    }

    func testBadgeAcrossDST() {
        // 2027-03-28 07:30 CEST = 13:30 Cebu: both awake (in winter time it would also be awake).
        XCTAssertEqual(CallWindow.badge(now: date("2027-03-28T07:30:00+02:00"), home: amsterdam, homeHours: standard,
                                        place: cebu, placeHours: standard), .goodTime)
        // 2027-10-31 16:30 CET = 23:30 Cebu: late (in summer time it would be 22:30, good).
        XCTAssertEqual(CallWindow.badge(now: date("2027-10-31T16:30:00+01:00"), home: amsterdam, homeHours: standard,
                                        place: cebu, placeHours: standard), .late)
        XCTAssertEqual(CallWindow.badge(now: date("2027-10-30T16:30:00+02:00"), home: amsterdam, homeHours: standard,
                                        place: cebu, placeHours: standard), .goodTime)
    }

    func testBadgeStringKeys() {
        XCTAssertEqual(CallBadge.goodTime.stringKey, "badge.good_time")
        XCTAssertEqual(CallBadge.early.stringKey, "badge.early")
        XCTAssertEqual(CallBadge.late.stringKey, "badge.late")
        XCTAssertNil(CallBadge.none.stringKey)
    }

    func testAllDayWindowIsAlwaysAwake() {
        let allDay = WakingHours(start: 0, end: 24 * 60)
        XCTAssertTrue(allDay.contains(minute: 0))
        XCTAssertTrue(allDay.contains(minute: 1439))
        XCTAssertEqual(WakingHours(start: 420, end: 420), WakingHours(start: 420, end: 420))
        XCTAssertTrue(WakingHours(start: 420, end: 420).contains(minute: 100), "start == end means all day")
    }
}

/// Plan a call: the status for a dragged moment and the half-hour snap.
final class PlanCallTests: XCTestCase {
    let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
    let cebu = TimeZone(identifier: "Asia/Manila")!
    let standard = WakingHours(start: 7 * 60, end: 23 * 60)

    func date(_ iso: String) -> Date { Date(timeIntervalSince1970: parseISO8601Millis(iso)! / 1000) }

    func key(_ iso: String) -> String {
        CallWindow.planStatusKey(at: date(iso), home: amsterdam, homeHours: standard, place: cebu, placeHours: standard)
    }

    func testStatuses() {
        XCTAssertEqual(key("2026-11-30T09:00:00+01:00"), "badge.good_time")   // 16:00 in Cebu
        XCTAssertEqual(key("2026-11-30T18:00:00+01:00"), "badge.late")        // 01:00 in Cebu
        XCTAssertEqual(key("2026-11-30T22:00:00+01:00"), "badge.early")       // 05:00 in Cebu
        XCTAssertEqual(key("2026-11-30T04:00:00+01:00"), "plan.you_asleep")   // 11:00 in Cebu
    }

    func testSnapToHalfHour() {
        XCTAssertEqual(CallWindow.snap(date("2026-11-30T09:14:00+01:00")), date("2026-11-30T09:00:00+01:00"))
        XCTAssertEqual(CallWindow.snap(date("2026-11-30T09:16:00+01:00")), date("2026-11-30T09:30:00+01:00"))
        XCTAssertEqual(CallWindow.snap(date("2026-11-30T09:50:00+05:30")), date("2026-11-30T10:00:00+05:30"))
    }
}
