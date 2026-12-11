import XCTest
import SwiftUI
@testable import SkyAway
import SkyAwayKit

/// Their day (REQ-DAY-001, REQ-DAY-002, REQ-DAY-004) for Mama in Cebu, home Amsterdam, at the spec's
/// reference moment 2026-11-29T16:40+01:00.
final class TheirDayTests: XCTestCase {
    static let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!

    static func cebu() throws -> (PlaceFile, PlaceCity) {
        let file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json"))
        let c = file.city
        return (file, PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country, lat: c.lat, lon: c.lon, tz: c.tz))
    }

    static let now = Date(timeIntervalSince1970: parseISO8601Millis("2026-11-29T15:40:00Z")! / 1000)

    static func model(placeHours: WakingHours = .standard, file: Bool = true) throws -> TheirDayModel {
        let (f, city) = try cebu()
        return TheirDayModel.make(name: "Mama", city: city, file: file ? f : nil, now: now, unit: .celsius,
                                  homeTimeZone: amsterdam, homeHours: .standard, placeHours: placeHours,
                                  locale: Locale(identifier: "en_GB"))
    }

    func testHeader() throws {
        let m = try Self.model()
        XCTAssertEqual(m.name, "Mama")
        XCTAssertEqual(m.cityLine, "Cebu City, Philippines")
        XCTAssertEqual(m.time, "23:40")
        XCTAssertTrue(m.bottomLine.hasPrefix("Sunday \u{00B7} "), m.bottomLine)
        XCTAssertTrue(m.headerAccessibilityLabel.hasPrefix("Mama, Cebu City, 23:40, "), m.headerAccessibilityLabel)
    }

    func testTicksShowTheirTimeAboveAndYourTimeBelow() throws {
        let m = try Self.model()
        XCTAssertEqual(m.ticks.map(\.placeLabel), ["00:00", "06:00", "12:00", "18:00"])
        XCTAssertEqual(m.ticks.map(\.homeLabel), ["17:00", "23:00", "05:00", "11:00"])
        XCTAssertEqual(m.ticks[0].fraction, 20.0 / (24 * 60), accuracy: 1e-9)
    }

    func testSunriseAndSunsetFromTheSunModel() throws {
        let m = try Self.model()
        // Place file: sunrise 2026-11-29T21:46Z = 05:46, sunset 2026-11-30T09:21Z = 17:21 (±2 min).
        let rise = try XCTUnwrap(m.sunrise), set = try XCTUnwrap(m.sunset)
        XCTAssertTrue(["05:44", "05:45", "05:46", "05:47", "05:48"].contains(rise), rise)
        XCTAssertTrue(["17:19", "17:20", "17:21", "17:22", "17:23"].contains(set), set)
        XCTAssertEqual(m.band.segments.map(\.isDay), [false, true, false])
    }

    func testCallWindowLine() throws {
        let m = try Self.model()
        // 07:00–16:00 home time tomorrow: from 07:00 (fraction 14h20m/24h) to 16:00 (23h20m/24h).
        let span = try XCTUnwrap(m.callWindowSpan)
        XCTAssertEqual(span.lowerBound, (14 * 60 + 20) / 1440.0, accuracy: 1e-6)
        XCTAssertEqual(span.upperBound, (23 * 60 + 20) / 1440.0, accuracy: 1e-6)
        // UI example 3: "Good time to call: tomorrow 07:00–16:00".
        XCTAssertEqual(m.callLine, .sentence("Good time to call: tomorrow 07:00\u{2013}16:00"))
    }

    func testNoOverlapSaysSo() throws {
        // 07:00–08:00 Cebu is 00:00–01:00 Amsterdam, when home is asleep: never an overlap.
        let m = try Self.model(placeHours: WakingHours(start: 7 * 60, end: 8 * 60))
        XCTAssertNil(m.callWindowSpan)
        switch m.callLine {
        case .sentence(let text): XCTAssertEqual(text, "No shared waking hours today")
        case .titled(let title, let detail):
            // The next shared hours go on their own line, so each sentence fits on one line.
            XCTAssertEqual(title, "No shared waking hours today")
            XCTAssertTrue(detail.hasPrefix("Next shared hours:"), detail)
        case .none: XCTFail("no call line")
        }
    }

    func testFourTilesAtSixHourSteps() throws {
        let m = try Self.model()
        XCTAssertEqual(m.tiles.map(\.time), ["02:00", "08:00", "14:00", "20:00"])
        XCTAssertTrue(m.tiles.allSatisfy { $0.temperature != nil })
        XCTAssertTrue(m.tiles[0].accessibilityLabel.hasPrefix("02:00, "))
        XCTAssertEqual(try Self.model(file: false).tiles.compactMap(\.temperature), [])
    }

    func testComingUpThere() throws {
        let m = try Self.model()
        XCTAssertEqual(m.comingUpTitle, "Coming up there")
        XCTAssertEqual(m.comingUp.map(\.name), ["Bonifacio Day", "Feast of the Immaculate Conception", "Christmas Day"])
        XCTAssertEqual(m.comingUp.first?.dayLabel, "Mon 30 Nov")
    }

    @MainActor
    func testSnapshot() throws {
        let view = TheirDayContent(day: try Self.model(), animated: false)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.background)
        assertSnapshot(view, size: CGSize(width: 390, height: 1100), named: "theirday_cebu")
    }
}
