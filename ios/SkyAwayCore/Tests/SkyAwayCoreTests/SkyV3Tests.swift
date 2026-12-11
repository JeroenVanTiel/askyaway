import XCTest
@testable import SkyAwayCore

/// Sky art v3 palettes, weather type and colours (decision 10 in docs/sky-model.md). Mirrors the
/// v3 blocks of packages/sky-model/test/sky.test.ts.
final class SkyV3Tests: XCTestCase {
    private func state(sunAltitude: Double = 30, cloudCover: Double = 0, precipMm: Double = 0, snowfallCm: Double = 0,
                       wmoCode: Int = 0, windGustKmh: Double = 0, tempC: Double? = nil) -> SkyState {
        SkyState(lat: 50, sunAltitude: sunAltitude, sunAzimuth: 180, moonAltitude: -20, moonAzimuth: 180,
                 cloudCover: cloudCover, precipMm: precipMm, snowfallCm: snowfallCm, wmoCode: wmoCode,
                 windGustKmh: windGustKmh, tempC: tempC)
    }
    private func weather(_ s: SkyState) -> SkyWeather { skyFromState(s).weather }

    func testAnchorsAndInterpolation() {
        XCTAssertEqual(skyFromState(state(sunAltitude: -10)).gradient, ["#0C1127", "#151D3C", "#222B4E"])
        XCTAssertEqual(skyFromState(state(sunAltitude: 0)).horizon, "#3E4A63")
        XCTAssertEqual(skyFromState(state(sunAltitude: 8)).gradient, ["#3F5E9C", "#C48A84", "#F3C493"])
        XCTAssertEqual(skyFromState(state(sunAltitude: 90)).gradient, ["#2069BC", "#4A96DD", "#8BC1EC"])
        let mid = skyFromState(state(sunAltitude: 4))
        XCTAssertEqual(mid.gradient, ["#4D6496", "#B1888E", "#D8AF99"])
        XCTAssertEqual(mid.horizon, "#454253")
    }

    func testLightIsTheNearestAnchor() {
        XCTAssertEqual([-30, -5, -4.9, 4, 4.1, 14, 14.1].map { lightAt($0) },
                       [.night, .night, .twilight, .twilight, .golden, .golden, .day])
    }

    func testWeatherType() {
        XCTAssertEqual([0, 29, 30, 69, 70, 89, 90].map { weather(state(cloudCover: $0)) },
                       [.clear, .clear, .partly, .partly, .cloudy, .cloudy, .overcast])
        XCTAssertEqual(weather(state(precipMm: 0.3, wmoCode: 53)), .drizzle)
        XCTAssertEqual(weather(state(precipMm: 1, wmoCode: 63)), .rain)
        XCTAssertEqual(weather(state(precipMm: 1, wmoCode: 82)), .downpour)
        XCTAssertEqual(weather(state(precipMm: 4, wmoCode: 63)), .downpour)
        XCTAssertEqual(weather(state(precipMm: 1, wmoCode: 63, windGustKmh: 60)), .rainwind)
        XCTAssertEqual(weather(state(snowfallCm: 1, wmoCode: 73)), .snow)
        XCTAssertEqual(weather(state(precipMm: 2, snowfallCm: 1, wmoCode: 63)), .sleet)
        XCTAssertEqual(weather(state(snowfallCm: 1, wmoCode: 75)), .blizzard)
        XCTAssertEqual(weather(state(snowfallCm: 1, wmoCode: 73, windGustKmh: 50)), .blizzard)
        XCTAssertEqual(weather(state(snowfallCm: 1, wmoCode: 95, windGustKmh: 120)), .thunder)
        XCTAssertEqual(weather(state(wmoCode: 96)), .hail)
        XCTAssertEqual(weather(state(precipMm: 3, wmoCode: 63, windGustKmh: 90)), .storm)
        XCTAssertEqual(weather(state(precipMm: 1, wmoCode: 66)), .freezing)
        XCTAssertEqual(weather(state(wmoCode: 45)), .fog)
        XCTAssertEqual(weather(state(tempC: 35)), .heat)
        XCTAssertEqual(weather(state(tempC: 34.9)), .clear)
        XCTAssertEqual(weather(state(cloudCover: 70, tempC: 40)), .cloudy)
        XCTAssertEqual(weather(state(windGustKmh: 50)), .windy)
        XCTAssertEqual(weather(state(windGustKmh: 50, tempC: 36)), .heat)
    }

    func testWeatherColours() {
        let partly = skyFromState(state(cloudCover: 50))
        XCTAssertEqual([partly.cloud, partly.cloudGrey, partly.fog], ["#F7FBFE", "#7F8A9C", "#F4F2F2"])
        let rain = skyFromState(state(precipMm: 1, wmoCode: 63))
        XCTAssertEqual(rain.gradient, ["#355F93", "#5885B2", "#89ABC6"])
        XCTAssertEqual([rain.horizon, rain.cloud], ["#3A6750", "#B5BBC5"])
        let fog = skyFromState(state(wmoCode: 45))
        XCTAssertEqual(fog.gradient, ["#6689B7", "#9AB9D8", "#C7D8E8"])
        XCTAssertEqual(fog.horizon, "#38684F")
        XCTAssertEqual(skyFromState(state(tempC: 38)).gradient, ["#2069BC", "#62A3E2", "#C7D9E0"])
        XCTAssertEqual(skyFromState(state(snowfallCm: 1, wmoCode: 73)).horizon, "#DCE4EC")
        XCTAssertEqual(skyFromState(state(sunAltitude: -30, snowfallCm: 1, wmoCode: 73)).horizon, "#7D86A0")
    }
}
