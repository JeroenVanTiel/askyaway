import XCTest
import SwiftUI
@testable import SkyAway
import SkyAwayKit

/// Sky panel (REQ-SKY-001, REQ-SKY-002, REQ-SKY-004, NFR-005): model rules and a snapshot per sky
/// fixture (fixtures/sky), rendered as a static frame.
final class SkyPanelTests: XCTestCase {
    struct FixturePlace {
        var fixture: String
        var name: String
        var city: PlaceCity
        var tempC: Double
        var summaryKey: String
    }

    static func city(_ name: String, _ country: String, _ lat: Double, _ lon: Double, _ tz: String) -> PlaceCity {
        PlaceCity(id: "1", name: name, admin1: nil, country: country, lat: lat, lon: lon, tz: tz)
    }

    /// One person per fixture; coordinates and time come from the fixture inputs.
    static let places: [FixturePlace] = [
        .init(fixture: "amsterdam_overcast_day", name: "Sam", city: city("Amsterdam", "NL", 0, 0, "Europe/Amsterdam"), tempC: 8, summaryKey: "wx.overcast.none.day"),
        .init(fixture: "cebu_night_rain", name: "Mama", city: city("Cebu", "PH", 0, 0, "Asia/Manila"), tempC: 27, summaryKey: "wx.rain.moderate.night"),
        .init(fixture: "dubai_golden_hour", name: "Omar", city: city("Dubai", "AE", 0, 0, "Asia/Dubai"), tempC: 29, summaryKey: "wx.clear.none.day"),
        .init(fixture: "krakow_dusk_snow", name: "Lena", city: city("Kraków", "PL", 0, 0, "Europe/Warsaw"), tempC: -1, summaryKey: "wx.snow.light.night"),
        .init(fixture: "lagos_heavy_rain_day", name: "Tunde", city: city("Lagos", "NG", 0, 0, "Africa/Lagos"), tempC: 26, summaryKey: "wx.rain.heavy.day"),
        .init(fixture: "paramaribo_noon_clear", name: "Opa", city: city("Paramaribo", "SR", 0, 0, "America/Paramaribo"), tempC: 31, summaryKey: "wx.clear.none.day"),
        .init(fixture: "quito_equator_noon", name: "Lucía", city: city("Quito", "EC", 0, 0, "America/Guayaquil"), tempC: 19, summaryKey: "wx.partly_cloudy.none.day"),
        .init(fixture: "reykjavik_civil_twilight", name: "Anna", city: city("Reykjavík", "IS", 0, 0, "Atlantic/Reykjavik"), tempC: 1, summaryKey: "wx.overcast.none.day"),
        .init(fixture: "sydney_clear_night_full_moon", name: "Jack", city: city("Sydney", "AU", 0, 0, "Australia/Sydney"), tempC: 21, summaryKey: "wx.clear.none.night"),
        .init(fixture: "tromso_midnight_sun", name: "Ingrid", city: city("Tromsø", "NO", 0, 0, "Europe/Oslo"), tempC: 12, summaryKey: "wx.clear.none.day"),
        .init(fixture: "tromso_polar_night", name: "Ole", city: city("Tromsø", "NO", 0, 0, "Europe/Oslo"), tempC: -4, summaryKey: "wx.overcast.none.night"),
        .init(fixture: "vancouver_sunrise_fog", name: "Daan", city: city("Vancouver", "CA", 0, 0, "America/Vancouver"), tempC: 6, summaryKey: "wx.fog.none.day"),
        // Sky art v3 fixtures: wind gusts, a storm night, a thunderstorm and desert heat.
        .init(fixture: "amsterdam_windy_day", name: "Sam", city: city("Amsterdam", "NL", 0, 0, "Europe/Amsterdam"), tempC: 14, summaryKey: "wx.partly_cloudy.none.day"),
        .init(fixture: "wellington_storm_night", name: "Mere", city: city("Wellington", "NZ", 0, 0, "Pacific/Auckland"), tempC: 9, summaryKey: "wx.rain.moderate.night"),
        .init(fixture: "darwin_thunderstorm_gusts", name: "Kylie", city: city("Darwin", "AU", 0, 0, "Australia/Darwin"), tempC: 29, summaryKey: "wx.thunderstorm.none.day"),
        .init(fixture: "phoenix_heat_afternoon", name: "Rosa", city: city("Phoenix", "US", 0, 0, "America/Phoenix"), tempC: 43, summaryKey: "wx.clear.none.day"),
    ]

    static let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!

    static func fixtureTime(_ name: String) throws -> Date {
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: TestRepo.data("fixtures/sky/\(name).json")) as? [String: Any])
        let inputs = try XCTUnwrap(json["inputs"] as? [String: Any])
        let ms = try XCTUnwrap(parseISO8601Millis(inputs["time_utc"] as! String))
        return Date(timeIntervalSince1970: ms / 1000)
    }

    static func model(_ p: FixturePlace, unit: TemperatureUnit = .celsius) throws -> SkyPanelModel {
        let now = try fixtureTime(p.fixture)
        let badge = CallWindow.badge(now: now, home: amsterdam, homeHours: .standard, place: p.city.timeZone, placeHours: .standard)
        return SkyPanelModel.make(name: p.name, city: p.city, now: now, sky: try SkyRendererTests.fixtureSky(p.fixture),
                                  tempC: p.tempC, summaryKey: p.summaryKey, generatedAt: now, unit: unit, badge: badge,
                                  locale: Locale(identifier: "en"))
    }

    static func panel(_ model: SkyPanelModel) -> some View {
        SkyPanel(model: model, animated: false)
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 16)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.background)
    }

    // MARK: Model

    func testEveryFixturePlaceHasAPanel() {
        XCTAssertEqual(Set(Self.places.map(\.fixture)), Set(SkyRendererTests.fixtureNames))
    }

    func testCebuPanelMatchesTheUIExample() throws {
        let m = try Self.model(Self.places[1])
        XCTAssertEqual(m.time, "23:40")
        XCTAssertEqual(m.temperature, "27°")
        XCTAssertEqual(m.summary, "Rainy tonight")
        XCTAssertEqual(m.badge, .late)
        XCTAssertEqual(m.accessibilityLabel, "Mama, Cebu, 23:40, 27 degrees Celsius, Rainy tonight")
    }

    func testNegativeAndFahrenheit() throws {
        let krakow = try Self.model(Self.places[3])
        XCTAssertEqual(krakow.temperature, "\u{2212}1°")
        let f = try Self.model(Self.places[5], unit: .fahrenheit)
        XCTAssertEqual(f.temperature, "88°")
        XCTAssertTrue(f.accessibilityLabel.contains("88 degrees Fahrenheit"), f.accessibilityLabel)
    }

    func testStatusLineComesFromSummaryKey() throws {
        for p in Self.places {
            XCTAssertEqual(try Self.model(p).summary, L10n.string(p.summaryKey), p.fixture)
        }
        let city = Self.places[0].city
        let unknown = SkyPanelModel.make(name: "X", city: city, now: Date(), sky: try SkyRendererTests.fixtureSky("amsterdam_overcast_day"),
                                         tempC: nil, summaryKey: "wx.unknown.none.day", generatedAt: nil, unit: .celsius, badge: .none)
        XCTAssertEqual(unknown.summary, "", "an unknown key shows no status line, never the raw key")
        XCTAssertNil(unknown.temperature)
        XCTAssertEqual(unknown.accessibilityLabel, "X, Amsterdam, \(unknown.time)")
    }

    func testStaleAfterTwelveHours() throws {
        let file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json"))
        let city = PlaceCity(id: file.city.id, name: file.city.name, admin1: file.city.admin1, country: file.city.country,
                             lat: file.city.lat, lon: file.city.lon, tz: file.city.tz)
        func make(_ hours: Double) -> SkyPanelModel {
            SkyPanelModel.make(name: "Mama", city: city, file: file, now: file.generatedAt.addingTimeInterval(hours * 3600),
                               unit: .celsius, homeTimeZone: Self.amsterdam, homeHours: .standard, placeHours: .standard)
        }
        XCTAssertFalse(make(11.9).isStale)
        XCTAssertTrue(make(12.5).isStale)
        // The label's key is not in docs/strings yet (S09 blocker): nothing is rendered until it is.
        XCTAssertEqual(make(12.5).staleLabel, Copy.optional(Copy.Keys.staleLabel, ["hours": "12"]))
        XCTAssertNil(make(11.9).staleLabel)
    }

    func testPlaceFileDrivesSkyTemperatureAndStatus() throws {
        let file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/krakow.json"))
        let city = PlaceCity(id: file.city.id, name: file.city.name, admin1: file.city.admin1, country: file.city.country,
                             lat: file.city.lat, lon: file.city.lon, tz: file.city.tz)
        let m = SkyPanelModel.make(name: "Lena", city: city, file: file, now: file.generatedAt, unit: .celsius,
                                   homeTimeZone: Self.amsterdam, homeHours: .standard, placeHours: .standard)
        XCTAssertEqual(m.time, "16:00")
        XCTAssertEqual(m.temperature, TemperatureFormat.string(celsius: file.hourly[0].tempC, unit: .celsius))
        XCTAssertEqual(m.summary, L10n.string("wx.snow.light.night"))
        XCTAssertEqual(m.badge, .goodTime)
        XCTAssertEqual(m.sky, try PlaceSky.sky(for: file, at: file.generatedAt))
    }

    func testNoPlaceFileYetShowsAClearSkyAndNoTemperature() {
        let city = Self.places[1].city
        let m = SkyPanelModel.make(name: "Mama", city: PlaceCity(id: "1717512", name: "Cebu City", admin1: nil, country: "PH",
                                                                  lat: 10.3157, lon: 123.8854, tz: city.tz),
                                   file: nil, now: Date(timeIntervalSince1970: 1_764_430_800), unit: .celsius,
                                   homeTimeZone: Self.amsterdam, homeHours: .standard, placeHours: .standard)
        XCTAssertNil(m.temperature)
        XCTAssertEqual(m.summary, "")
        XCTAssertFalse(m.sky.overlays.contains(.rain))
    }

    // MARK: Snapshots (REQ-SKY-001)

    @MainActor
    func testSnapshotPerSkyFixture() throws {
        for p in Self.places {
            assertSnapshot(Self.panel(try Self.model(p)), size: CGSize(width: 390, height: 300), named: "panel_\(p.fixture)")
        }
    }
}
