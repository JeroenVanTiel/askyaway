import XCTest
@testable import SkyAwayCore

/// Wind and storm (spec 8.3, spec 0.2.5; decision 9 in docs/sky-model.md). Mirrors the
/// "wind and storm" block of packages/sky-model/test/sky.test.ts.
final class SkyWindTests: XCTestCase {
    private func state(sunAltitude: Double = 30, moonAltitude: Double = -20, cloudCover: Double = 0,
                       precipMm: Double = 0, wmoCode: Int = 0, windGustKmh: Double = 0) -> SkyState {
        SkyState(lat: 50, sunAltitude: sunAltitude, sunAzimuth: 180, moonAltitude: moonAltitude, moonAzimuth: 180,
                 cloudCover: cloudCover, precipMm: precipMm, snowfallCm: 0, wmoCode: wmoCode, windGustKmh: windGustKmh)
    }

    private func overlays(_ s: SkyState) -> [Overlay] { skyFromState(s).overlays }

    func testGustsBelowFiftyAddNothingFiftyToNinetyAddWind() {
        XCTAssertEqual(overlays(state(windGustKmh: 49.9)), [.sun])
        XCTAssertEqual(overlays(state(windGustKmh: 50)), [.sun, .wind])
        XCTAssertEqual(overlays(state(cloudCover: 50, windGustKmh: 89.9)), [.sun, .clouds_light, .wind])
        let calm = skyFromState(state()), windy = skyFromState(state(windGustKmh: 60))
        XCTAssertEqual(windy.gradient, calm.gradient)
        XCTAssertEqual(windy.horizon, calm.horizon)
    }

    func testNinetyAndUpAddStormAndHeavyCloudNeverWind() {
        XCTAssertEqual(overlays(state(windGustKmh: 90)), [.clouds_heavy, .storm])
        XCTAssertEqual(overlays(state(cloudCover: 90, precipMm: 4, windGustKmh: 130)), [.clouds_heavy, .rain, .storm])
    }

    func testStormCloudsReplaceLightClouds() {
        XCTAssertEqual(overlays(state(cloudCover: 50, windGustKmh: 95)), [.clouds_heavy, .storm])
    }

    func testStormHidesSunMoonAndStars() {
        XCTAssertNil(skyFromState(state(windGustKmh: 90)).sunX)
        let night = skyFromState(state(sunAltitude: -30, moonAltitude: 30, windGustKmh: 100))
        XCTAssertEqual(night.overlays, [.clouds_heavy, .storm])
        XCTAssertNil(night.moonX)
    }

    func testStormChangesOverlaysOnlyNotColours() {
        let calm = skyFromState(state(cloudCover: 90, precipMm: 1))
        let storm = skyFromState(state(cloudCover: 90, precipMm: 1, windGustKmh: 120))
        XCTAssertEqual(storm.gradient, calm.gradient)
        XCTAssertEqual(storm.horizon, calm.horizon)
        XCTAssertEqual(skyFromState(state(windGustKmh: 120)).gradient, skyFromState(state()).gradient)
    }

    func testThunderstormWinsStormGustsOnlyAddWind() {
        for code in [95, 96, 99] {
            XCTAssertEqual(overlays(state(cloudCover: 90, precipMm: 5, wmoCode: code, windGustKmh: 120)),
                           [.clouds_heavy, .rain, .wind], "wmo \(code)")
        }
        XCTAssertEqual(overlays(state(cloudCover: 90, wmoCode: 95, windGustKmh: 60)), [.clouds_heavy, .wind])
        XCTAssertEqual(overlays(state(cloudCover: 90, wmoCode: 95, windGustKmh: 40)), [.clouds_heavy])
        XCTAssertEqual(overlays(state(wmoCode: 94, windGustKmh: 120)), [.clouds_heavy, .storm])
    }

    func testMissingGustIsCalm() throws {
        func inputs(_ gust: Double?) -> SkyInputs {
            SkyInputs(lat: 52.37, lon: 4.9, timeUtc: "2026-10-15T11:30:00Z", cloudCover: 10,
                      precipMm: 0, snowfallCm: 0, wmoCode: 1, windGustKmh: gust)
        }
        XCTAssertEqual(try computeSky(inputs(nil)), try computeSky(inputs(0)))
        XCTAssertEqual(try computeSky(inputs(70)).overlays, [.sun, .wind])
        XCTAssertEqual(try computeSky(inputs(90)).overlays, [.clouds_heavy, .storm])
    }

    func testOverlayOrderEndsWithWindAndStorm() {
        XCTAssertEqual(Overlay.allCases.map(\.rawValue),
                       ["sun", "moon", "stars", "clouds_light", "clouds_heavy", "rain", "snow", "fog", "wind", "storm"])
    }
}
