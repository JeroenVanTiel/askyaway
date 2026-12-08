// Bug fix: captions must match the sky that is drawn. The place file's `now.summary_key` only holds
// near `generated_at`; later the key comes from the nearest hour and the sun, as in the widget.
import XCTest
@testable import Meanwhile
import MeanwhileKit

final class WeatherCaptionTests: XCTestCase {
    private func cebu() throws -> PlaceFile {
        try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json"))
    }

    /// cebu.json: generated 15:00Z (23:00 in Cebu) with a night key. 00:53Z is 08:53 in Cebu, sun up,
    /// nearest hour 01:00Z has WMO 2 (partly cloudy).
    func testStaleNightKeyBecomesADayCaptionWhenTheSunIsUp() throws {
        let file = try cebu()
        XCTAssertEqual(file.now.summaryKey, "wx.partly_cloudy.none.night")
        let now = file.generatedAt.addingTimeInterval(9 * 3600 + 53 * 60)
        let c = file.city
        let city = PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country, lat: c.lat, lon: c.lon, tz: c.tz)
        let panel = SkyPanelModel.make(name: "Mama", city: city, file: file, now: now, unit: .celsius,
                                       homeTimeZone: TimeZone(identifier: "Europe/Amsterdam")!, homeHours: .standard,
                                       placeHours: .standard)
        XCTAssertEqual(panel.time, "08:53")
        XCTAssertEqual(panel.summary, L10n.string("wx.partly_cloudy.none.day"))
        XCTAssertNotEqual(panel.summary, L10n.string("wx.partly_cloudy.none.night"))
    }

    func testFreshFileKeepsItsOwnKey() throws {
        let file = try cebu()
        XCTAssertEqual(WeatherSummary.key(for: file, at: file.generatedAt.addingTimeInterval(10 * 60)),
                       "wx.partly_cloudy.none.night")
    }
}
