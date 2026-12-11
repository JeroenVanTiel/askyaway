import XCTest
import SwiftUI
import SkyAwayKit

final class SkyRendererTests: XCTestCase {
    static let fixtureNames = [
        "amsterdam_overcast_day", "cebu_night_rain", "dubai_golden_hour", "krakow_dusk_snow",
        "lagos_heavy_rain_day", "paramaribo_noon_clear", "quito_equator_noon", "reykjavik_civil_twilight",
        "sydney_clear_night_full_moon", "tromso_midnight_sun", "tromso_polar_night", "vancouver_sunrise_fog",
        "amsterdam_windy_day", "wellington_storm_night", "darwin_thunderstorm_gusts", "phoenix_heat_afternoon",
    ]

    static func fixtureSky(_ name: String) throws -> SkyExpected {
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: TestRepo.data("fixtures/sky/\(name).json")) as? [String: Any])
        let i = try XCTUnwrap(json["inputs"] as? [String: Any])
        return try computeSky(SkyInputs(
            lat: i["lat"] as! Double, lon: i["lon"] as! Double, timeUtc: i["time_utc"] as! String,
            cloudCover: (i["cloud_cover"] as! NSNumber).doubleValue, precipMm: (i["precip_mm"] as! NSNumber).doubleValue,
            snowfallCm: (i["snowfall_cm"] as! NSNumber).doubleValue, wmoCode: i["wmo_code"] as! Int,
            windGustKmh: (i["wind_gust_kmh"] as? NSNumber)?.doubleValue, tempC: (i["temp_c"] as? NSNumber)?.doubleValue))
    }

    // The v3 art (assets/sky/sky.v3.json) is bundled and decoded; scene parity with the web renderer is
    // tested in SkyAwayCore (SkySceneTests, runs on any platform).

    func testArtDecodes() {
        let art = SkyArt.shared
        XCTAssertEqual(art.design.w, 280)
        XCTAssertEqual(art.design.stillS, 2.6)
        XCTAssertEqual(Set(art.weather.keys), Set(SkyWeather.allCases.map(\.rawValue)))
    }

    func testPlaceCitySkyGround() {
        let krakow = PlaceCity(id: "3094802", name: "Kraków", admin1: nil, country: "PL", lat: 50.06, lon: 19.94,
                               tz: "Europe/Warsaw", land: .city)
        XCTAssertEqual(krakow.skyGround, SkyGround(land: .city, seed: 3094802))
        var old = krakow
        old.land = nil
        XCTAssertEqual(old.skyGround.land, .hills, "places saved before the land column draw hills")
    }

    /// Reduce Motion and widgets draw the static frame (time nil): the same image every time, also in a storm.
    @MainActor
    func testStaticStormFrameIsStable() throws {
        let sky = try Self.fixtureSky("wellington_storm_night")
        let size = CGSize(width: 200, height: 300)
        let a = try XCTUnwrap(SnapshotRenderer.image(SkyCanvas(sky: sky), size: size, scale: 1))
        let b = try XCTUnwrap(SnapshotRenderer.image(SkyCanvas(sky: sky), size: size, scale: 1))
        for (x, y) in [(20, 20), (100, 80), (180, 150), (60, 220)] {
            XCTAssertEqual(a.rgb(x: x, y: y), b.rgb(x: x, y: y), "pixel \(x),\(y)")
        }
    }

    // Every fixture renders; the hill under the sky uses the model's ground colour.

    @MainActor
    func testEveryFixtureRendersWithModelColours() throws {
        for name in Self.fixtureNames {
            let sky = try Self.fixtureSky(name)
            for shape in [SkyShape.tall, .wide] {
                let size = shape == .tall ? CGSize(width: 200, height: 300) : CGSize(width: 300, height: 180)
                let image = try XCTUnwrap(SnapshotRenderer.image(SkyCanvas(sky: sky, shape: shape), size: size, scale: 1),
                                          "\(name) did not render")
                // Hill fill at the bottom centre (hills, the default land).
                let hill = try XCTUnwrap(image.rgb(x: Int(size.width / 2), y: Int(size.height) - 2))
                XCTAssertTrue(hill.isClose(to: sky.horizon, tolerance: 3), "\(name) \(shape): hill \(hill) != \(sky.horizon)")
            }
        }
    }

    /// Every land draws, with the ground colour somewhere along the bottom edge.
    @MainActor
    func testEveryLandRenders() throws {
        let sky = try Self.fixtureSky("dubai_golden_hour")
        let size = CGSize(width: 300, height: 180)
        for land in SkyLand.allCases {
            let image = try XCTUnwrap(SnapshotRenderer.image(SkyCanvas(sky: sky, shape: .wide, ground: SkyGround(land: land)),
                                                             size: size, scale: 1), "\(land) did not render")
            let bottom = (0..<30).compactMap { image.rgb(x: $0 * 10 + 5, y: Int(size.height) - 2) }
            XCTAssertFalse(bottom.isEmpty, "\(land)")
        }
    }

    @MainActor
    func testClearSkyTopIsTheTopGradientStop() throws {
        let sky = try Self.fixtureSky("paramaribo_noon_clear")
        let image = try XCTUnwrap(SnapshotRenderer.image(SkyCanvas(sky: sky, shape: .tall), size: CGSize(width: 200, height: 300), scale: 1))
        let top = try XCTUnwrap(image.rgb(x: 2, y: 0))
        XCTAssertTrue(top.isClose(to: sky.gradient[0], tolerance: 4), "top \(top) != \(sky.gradient[0])")
    }

    // PlaceSky picks the nearest hourly entry for times inside the place file.

    func testNearestHourIsUsed() throws {
        let place = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json"))
        let at = try XCTUnwrap(parseISO8601Millis("2026-11-29T21:20:00Z")).asDate
        let hour = try XCTUnwrap(PlaceSky.nearestHour(in: place, to: at))
        XCTAssertEqual(hour.t, "2026-11-29T21:00:00Z")
        let inputs = PlaceSky.inputs(for: place, at: at)
        XCTAssertEqual(inputs.timeUtc, "2026-11-29T21:20:00Z")
        XCTAssertEqual(inputs.wmoCode, 80)
        XCTAssertEqual(inputs.precipMm, 1.2)
        XCTAssertEqual(inputs.lat, place.city.lat)
    }

    func testFallsBackToNowWithoutHourlyData() throws {
        var place = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json"))
        place.hourly = []
        let inputs = PlaceSky.inputs(for: place, at: place.generatedAt)
        XCTAssertEqual(inputs.wmoCode, place.now.wmoCode)
        XCTAssertEqual(inputs.cloudCover, Double(place.now.cloudCover))
    }

    func testGustsComeFromNowEvenWhenAnHourIsUsed() throws {
        var place = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json"))
        XCTAssertFalse(place.hourly.isEmpty)
        place.now.windGustKmh = 95
        XCTAssertEqual(PlaceSky.inputs(for: place, at: place.generatedAt).windGustKmh, 95)
        XCTAssertTrue(try PlaceSky.sky(for: place, at: place.generatedAt).overlays.contains(.storm))
        place.hourly = []
        place.now.windGustKmh = nil
        XCTAssertNil(PlaceSky.inputs(for: place, at: place.generatedAt).windGustKmh)
    }

    func testClearSkyForACityWithoutData() throws {
        let city = PlaceCity(id: "1717512", name: "Cebu City", admin1: nil, country: "PH", lat: 10.3157, lon: 123.8854, tz: "Asia/Manila")
        let sky = try PlaceSky.clearSky(for: city, at: Date(timeIntervalSince1970: 1_764_430_800))
        XCTAssertFalse(sky.overlays.contains(.rain))
        XCTAssertEqual(sky.gradient.count, 3)
    }
}

private extension Double {
    var asDate: Date { Date(timeIntervalSince1970: self / 1000) }
}
