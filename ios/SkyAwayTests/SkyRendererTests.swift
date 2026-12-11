import XCTest
import SwiftUI
import SkyAwayKit

final class SkyRendererTests: XCTestCase {
    static let fixtureNames = [
        "amsterdam_overcast_day", "cebu_night_rain", "dubai_golden_hour", "krakow_dusk_snow",
        "lagos_heavy_rain_day", "paramaribo_noon_clear", "quito_equator_noon", "reykjavik_civil_twilight",
        "sydney_clear_night_full_moon", "tromso_midnight_sun", "tromso_polar_night", "vancouver_sunrise_fog",
        "amsterdam_windy_day", "wellington_storm_night", "darwin_thunderstorm_gusts",
    ]

    static func fixtureSky(_ name: String) throws -> SkyExpected {
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: TestRepo.data("fixtures/sky/\(name).json")) as? [String: Any])
        let i = try XCTUnwrap(json["inputs"] as? [String: Any])
        return try computeSky(SkyInputs(
            lat: i["lat"] as! Double, lon: i["lon"] as! Double, timeUtc: i["time_utc"] as! String,
            cloudCover: (i["cloud_cover"] as! NSNumber).doubleValue, precipMm: (i["precip_mm"] as! NSNumber).doubleValue,
            snowfallCm: (i["snowfall_cm"] as! NSNumber).doubleValue, wmoCode: i["wmo_code"] as! Int,
            windGustKmh: (i["wind_gust_kmh"] as? NSNumber)?.doubleValue))
    }

    // Shared assets (assets/sky) are bundled and decoded.

    func testAssetsDecode() {
        let assets = SkyAssets.shared
        XCTAssertEqual(assets.hill.boxW, 100)
        XCTAssertEqual(assets.hill.height, 0.22)
        XCTAssertEqual(assets.clouds.layouts["clouds_light"]?.count, 2)
        XCTAssertEqual(assets.clouds.layoutsWide["clouds_heavy"]?.count, 2)
        XCTAssertEqual(assets.clouds.tones["bright"]?.day, 0.88)
        XCTAssertNotNil(assets.clouds.shapes["cumulus_low"])
    }

    // Geometry matches web/src/lib/sky-svg.ts (hillSurface, bodyCentreY).

    func testHillSurfaceMatchesTheWebRenderer() {
        XCTAssertEqual(SkyGeometry.hillSurface(0.5), 0.15, accuracy: 1e-6)
        XCTAssertEqual(SkyGeometry.hillSurface(0), 0.6, accuracy: 1e-6)
        XCTAssertEqual(SkyGeometry.hillSurface(1), 0.6, accuracy: 1e-6)
        XCTAssertEqual(SkyGeometry.hillSurface(0.25), SkyGeometry.hillSurface(0.75), accuracy: 1e-9)
    }

    func testBodySitsOnTheHillAtZeroAndRisesToTheZenith() {
        let g = SkyGeometry.tall
        XCTAssertEqual(g.horizonY, 600 - 0.22 * 600 + 0.6 * 0.22 * 600, accuracy: 1e-9)
        let ground = g.hillTop + 0.15 * g.hillH
        XCTAssertEqual(g.bodyCentreY(altitude: 0, x: 0.5), ground, accuracy: 1e-6)
        XCTAssertEqual(g.bodyCentreY(altitude: -10, x: 0.5), ground, accuracy: 1e-6)
        XCTAssertEqual(g.bodyCentreY(altitude: 90, x: 0.5), 110, accuracy: 1e-6)
        XCTAssertEqual(SkyGeometry.wide.zenithY, 60)
    }

    func testSvgPathParserReadsMLCZ() {
        let path = SVGPath.parse("M 0 12 C 25 0 75 0 100 12 L 100 20 L 0 20 Z")
        let box = path.boundingRect
        XCTAssertEqual(box.minX, 0, accuracy: 1e-6)
        XCTAssertEqual(box.maxX, 100, accuracy: 1e-6)
        XCTAssertEqual(box.maxY, 20, accuracy: 1e-6)
    }

    func testSeededRandomMatchesMulberry32() {
        var rng = SkyRandom(seed: 0x5eed)
        let first = rng.next()
        XCTAssertTrue((0..<1).contains(first))
        var again = SkyRandom(seed: 0x5eed)
        XCTAssertEqual(again.next(), first)
    }

    func testHexColours() {
        XCTAssertEqual(SkyColor.towardsWhite("#000000", 0.5), "#808080")
        XCTAssertEqual(SkyColor.towardsWhite("#466B69", 0), "#466B69")
        XCTAssertEqual(SkyColor.towardsWhite("#466B69", 1), "#FFFFFF")
    }

    // Wind and storm (sky v3 rules; web/src/lib/sky-svg.ts `AIR`).

    func testAirComesFromTheModelOverlays() throws {
        XCTAssertEqual(SkyAir.of([.sun, .clouds_light]), .calm)
        XCTAssertEqual(SkyAir.of([.sun, .clouds_light, .wind]), .wind)
        XCTAssertEqual(SkyAir.of([.clouds_heavy, .rain, .storm]), .storm)
        XCTAssertEqual(SkyAir.of(try Self.fixtureSky("amsterdam_windy_day").overlays), .wind)
        XCTAssertEqual(SkyAir.of(try Self.fixtureSky("wellington_storm_night").overlays), .storm)
        XCTAssertEqual(SkyAir.of(try Self.fixtureSky("darwin_thunderstorm_gusts").overlays), .wind)
    }

    func testMixMatchesTheWebRenderer() {
        XCTAssertEqual(SkyColor.mix("#FFFFFF", "#2A2F3A", 0), "#FFFFFF")
        XCTAssertEqual(SkyColor.mix("#FFFFFF", "#2A2F3A", 1), "#2A2F3A")
        XCTAssertEqual(SkyColor.mix("#FFFFFF", "#2A2F3A", 0.55), "#8A8D93") // JS: Math.round per channel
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

    // Every fixture renders; sky top and hill use the model's colours.

    @MainActor
    func testEveryFixtureRendersWithModelColours() throws {
        for name in Self.fixtureNames {
            let sky = try Self.fixtureSky(name)
            for shape in [SkyShape.tall, .wide] {
                let size = shape == .tall ? CGSize(width: 200, height: 300) : CGSize(width: 300, height: 180)
                let image = try XCTUnwrap(SnapshotRenderer.image(SkyCanvas(sky: sky, shape: shape), size: size, scale: 1),
                                          "\(name) did not render")
                // Hill fill at the bottom centre.
                let hill = try XCTUnwrap(image.rgb(x: Int(size.width / 2), y: Int(size.height) - 2))
                XCTAssertTrue(hill.isClose(to: sky.horizon, tolerance: 3), "\(name) \(shape): hill \(hill) != \(sky.horizon)")
            }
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
