import Foundation
import XCTest
@testable import MeanwhileCore

/// Their day helpers (REQ-DAY-001, REQ-DAY-004).
final class TheirDayTests: XCTestCase {
    func date(_ iso: String) -> Date { Date(timeIntervalSince1970: parseISO8601Millis(iso)! / 1000) }

    func placeFile(_ name: String) throws -> PlaceFile {
        try JSONDecoder().decode(PlaceFile.self, from: TestSupport.data("fixtures/place-files/\(name).json"))
    }

    // MARK: Daylight band

    func testCebuBandFromTheReferenceMoment() throws {
        let file = try placeFile("cebu")
        let now = date("2026-11-29T15:40:00Z") // 23:40 in Cebu
        let band = DaylightBand.make(from: now, lat: file.city.lat, lon: file.city.lon)
        XCTAssertNil(band.polar)
        XCTAssertEqual(band.segments.map(\.isDay), [false, true, false])
        XCTAssertEqual(band.segments.first?.start, now)
        XCTAssertEqual(band.segments.last?.end, now.addingTimeInterval(86400))
        // Sunrise and sunset match the place file (pipeline sun model) within 2 minutes.
        let sun = try XCTUnwrap(file.sun.first { $0.date == "2026-11-30" })
        let rise = try XCTUnwrap(band.firstSunrise), set = try XCTUnwrap(band.firstSunset)
        XCTAssertEqual(rise.timeIntervalSince1970, date(sun.sunrise!).timeIntervalSince1970, accuracy: 120)
        XCTAssertEqual(set.timeIntervalSince1970, date(sun.sunset!).timeIntervalSince1970, accuracy: 120)
    }

    func testBandMatchesTheSkyFixtureSunTimes() throws {
        // cebu_night_rain expected sunrise_utc 2026-11-28T21:45:17Z is the day before; the next
        // sunrise is about 24 h later.
        let band = DaylightBand.make(from: date("2026-11-29T15:40:00Z"), lat: 10.3157, lon: 123.8854)
        XCTAssertEqual(band.firstSunrise!.timeIntervalSince(date("2026-11-28T21:45:17Z")), 86400, accuracy: 120)
    }

    func testDaytimeStartsInADaySegment() {
        let band = DaylightBand.make(from: date("2026-11-30T03:00:00Z"), lat: 10.3157, lon: 123.8854) // 11:00 Cebu
        XCTAssertEqual(band.segments.first?.isDay, true)
        XCTAssertEqual(band.events.count, 2)
        if case .sunset = band.events[0] {} else { XCTFail("first event should be the sunset") }
    }

    func testPolarNightAndMidnightSun() {
        let night = DaylightBand.make(from: date("2026-12-20T11:00:00Z"), lat: 69.6496, lon: 18.957)
        XCTAssertEqual(night.polar, .night)
        XCTAssertEqual(night.segments.map(\.isDay), [false])
        XCTAssertTrue(night.events.isEmpty)
        let day = DaylightBand.make(from: date("2026-06-21T22:00:00Z"), lat: 69.6496, lon: 18.957)
        XCTAssertEqual(day.polar, .day)
        XCTAssertEqual(day.segments.map(\.isDay), [true])
    }

    func testFraction() {
        let now = date("2026-11-29T15:40:00Z")
        let band = DaylightBand.make(from: now, lat: 10.3157, lon: 123.8854)
        XCTAssertEqual(band.fraction(now), 0)
        XCTAssertEqual(band.fraction(now.addingTimeInterval(6 * 3600)), 0.25, accuracy: 1e-9)
        XCTAssertEqual(band.fraction(now.addingTimeInterval(48 * 3600)), 1)
    }

    // MARK: Forecast tiles

    func testTilesAreSixHoursApartOnWholeLocalHours() {
        let manila = TimeZone(identifier: "Asia/Manila")!
        let times = ForecastTiles.times(now: date("2026-11-29T15:40:00Z"), timeZone: manila)
        XCTAssertEqual(times.map { PlaceSkyTimes.local($0, manila) }, ["02:00", "08:00", "14:00", "20:00"])
        // A zone with a half-hour offset keeps whole local hours.
        let kolkata = TimeZone(identifier: "Asia/Kolkata")!
        let india = ForecastTiles.times(now: date("2026-11-29T15:40:00Z"), timeZone: kolkata)
        XCTAssertTrue(india.allSatisfy { PlaceSkyTimes.local($0, kolkata).hasSuffix(":00") })
    }

    // MARK: Coming up

    func testNextThreeWithinSixtyDays() throws {
        let file = try placeFile("cebu")
        let manila = TimeZone(identifier: "Asia/Manila")!
        let next = ComingUp.next(file.days, now: date("2026-11-29T15:40:00Z"), timeZone: manila)
        XCTAssertEqual(next.map(\.nameKey), ["day.bonifacio_day", "day.immaculate_conception", "day.christmas_day"])
    }

    func testTodayCountsAndSixtyDaysIsTheLimit() throws {
        let file = try placeFile("cebu")
        let manila = TimeZone(identifier: "Asia/Manila")!
        // 2026-11-30 10:00 in Cebu: Bonifacio Day is today and still listed.
        XCTAssertEqual(ComingUp.next(file.days, now: date("2026-11-30T02:00:00Z"), timeZone: manila).first?.nameKey,
                       "day.bonifacio_day")
        // From 2026-11-05, only days up to 2027-01-04 count: New Year's Day is in, nothing later.
        let all = ComingUp.next(file.days, now: date("2026-11-05T02:00:00Z"), timeZone: manila, limit: 10)
        XCTAssertEqual(all.last?.nameKey, "day.new_years_day")
        let later = ComingUp.next(file.days, now: date("2026-10-01T02:00:00Z"), timeZone: manila, limit: 10)
        // From 2026-10-01 the limit is 2026-11-30: Bonifacio Day is the last day in range.
        XCTAssertEqual(later.map(\.nameKey), ["day.bonifacio_day"])
        XCTAssertTrue(ComingUp.next([], now: Date(), timeZone: manila).isEmpty)
    }
}

enum PlaceSkyTimes {
    static func local(_ d: Date, _ tz: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let c = cal.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour!, c.minute!)
    }
}
