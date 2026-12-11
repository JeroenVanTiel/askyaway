import Foundation
import XCTest
@testable import SkyAwayCore

/// Conformance of the Swift sky model with /fixtures/sky/*.json (sky-fixture.v1).
final class SkyFixtureTests: XCTestCase {
    struct Fixture: Decodable {
        struct Tolerance: Decodable {
            let angleDeg: Double
            let colourChannel: Int
            let minutes: Double
            enum CodingKeys: String, CodingKey {
                case angleDeg = "angle_deg", colourChannel = "colour_channel", minutes
            }
        }
        struct Inputs: Decodable {
            let lat: Double
            let lon: Double
            let timeUtc: String
            let cloudCover: Double
            let precipMm: Double
            let snowfallCm: Double
            let wmoCode: Int
            let windGustKmh: Double?
            let tempC: Double?
            enum CodingKeys: String, CodingKey {
                case lat, lon, timeUtc = "time_utc", cloudCover = "cloud_cover"
                case precipMm = "precip_mm", snowfallCm = "snowfall_cm", wmoCode = "wmo_code"
                case windGustKmh = "wind_gust_kmh", tempC = "temp_c"
            }
        }
        struct Expected: Decodable {
            let sunAltitudeDeg: Double
            let sunAzimuthDeg: Double
            let moonAltitudeDeg: Double
            let moonAzimuthDeg: Double
            let moonPhase: Double
            let gradient: [String]
            let horizon: String
            let overlays: [String]
            let weather: String
            let light: String
            let cloud: String
            let cloudGrey: String
            let fog: String
            let sunX: Double?
            let moonX: Double?
            let sunriseUtc: String?
            let sunsetUtc: String?
            enum CodingKeys: String, CodingKey {
                case sunAltitudeDeg = "sun_altitude_deg", sunAzimuthDeg = "sun_azimuth_deg"
                case moonAltitudeDeg = "moon_altitude_deg", moonAzimuthDeg = "moon_azimuth_deg", moonPhase = "moon_phase"
                case gradient, horizon, overlays, weather, light, cloud, cloudGrey = "cloud_grey", fog
                case sunX = "sun_x", moonX = "moon_x"
                case sunriseUtc = "sunrise_utc", sunsetUtc = "sunset_utc"
            }
        }
        let name: String
        let inputs: Inputs
        let expected: Expected
        let tolerance: Tolerance
    }

    static func loadFixtures() throws -> [Fixture] {
        let dir = TestSupport.url("fixtures/sky")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasSuffix(".json") }.sorted()
        return try files.map { try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: dir.appendingPathComponent($0))) }
    }

    private func isoDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    private func channels(_ hex: String) -> [Int] {
        let h = hex.dropFirst()
        return stride(from: 0, to: 6, by: 2).map { i in
            let a = h.index(h.startIndex, offsetBy: i)
            return Int(h[a..<h.index(a, offsetBy: 2)], radix: 16)!
        }
    }

    private func assertColour(_ got: String, _ want: String, _ tol: Int, _ what: String) {
        for (g, w) in zip(channels(got), channels(want)) {
            XCTAssertLessThanOrEqual(abs(g - w), tol, "\(what): got \(got), want \(want)")
        }
    }

    /// The 12 cases of spec 8.4 plus the wind and storm cases (spec 0.2.5) and heat (spec 0.2.6).
    func testAllSixteenFixturesAreLoaded() throws {
        let names = try Self.loadFixtures().map(\.name)
        XCTAssertEqual(names.count, 16)
        for name in ["amsterdam_windy_day", "wellington_storm_night", "darwin_thunderstorm_gusts", "phoenix_heat_afternoon"] {
            XCTAssertTrue(names.contains(name), name)
        }
    }

    /// The port should be far tighter than the contract tolerances; this records the actual maxima.
    func testDeviationsAreFarInsideTolerance() throws {
        var maxAngle = 0.0, maxPhase = 0.0, maxSunX = 0.0, maxColour = 0, maxEventSeconds = 0.0
        for fx in try Self.loadFixtures() {
            let i = fx.inputs
            let got = try computeSky(SkyInputs(
                lat: i.lat, lon: i.lon, timeUtc: i.timeUtc, cloudCover: i.cloudCover,
                precipMm: i.precipMm, snowfallCm: i.snowfallCm, wmoCode: i.wmoCode, windGustKmh: i.windGustKmh,
                tempC: i.tempC))
            let w = fx.expected
            maxAngle = max(maxAngle, abs(got.sunAltitudeDeg - w.sunAltitudeDeg), abs(got.sunAzimuthDeg - w.sunAzimuthDeg),
                           abs(got.moonAltitudeDeg - w.moonAltitudeDeg))
            maxPhase = max(maxPhase, abs(got.moonPhase - w.moonPhase))
            if let g = got.sunX, let x = w.sunX { maxSunX = max(maxSunX, abs(g - x)) }
            for (g, x) in zip(got.gradient + [got.horizon], w.gradient + [w.horizon]) {
                for (a, b) in zip(channels(g), channels(x)) { maxColour = max(maxColour, abs(a - b)) }
            }
            for (g, x) in [(got.sunriseUtc, w.sunriseUtc), (got.sunsetUtc, w.sunsetUtc)] {
                if let g = g, let x = x, let gd = isoDate(g), let xd = isoDate(x) {
                    maxEventSeconds = max(maxEventSeconds, abs(gd.timeIntervalSince(xd)))
                }
            }
        }
        print("SKY MAX DEVIATION angle_deg=\(maxAngle) moon_phase=\(maxPhase) sun_x=\(maxSunX) colour_channel=\(maxColour) event_seconds=\(maxEventSeconds)")
        XCTAssertLessThanOrEqual(maxAngle, 0.0011)
        XCTAssertLessThanOrEqual(maxPhase, 0.0011)
        XCTAssertLessThanOrEqual(maxColour, 1)
        XCTAssertLessThanOrEqual(maxEventSeconds, 1)
    }

    func testSkyModelMatchesEveryFixture() throws {
        for fx in try Self.loadFixtures() {
            let i = fx.inputs
            let got = try computeSky(SkyInputs(
                lat: i.lat, lon: i.lon, timeUtc: i.timeUtc, cloudCover: i.cloudCover,
                precipMm: i.precipMm, snowfallCm: i.snowfallCm, wmoCode: i.wmoCode, windGustKmh: i.windGustKmh,
                tempC: i.tempC))
            let want = fx.expected
            let t = fx.tolerance
            let n = fx.name
            XCTAssertEqual(got.sunAltitudeDeg, want.sunAltitudeDeg, accuracy: t.angleDeg, "\(n) sun altitude")
            XCTAssertEqual(got.sunAzimuthDeg, want.sunAzimuthDeg, accuracy: t.angleDeg, "\(n) sun azimuth")
            XCTAssertEqual(got.moonAltitudeDeg, want.moonAltitudeDeg, accuracy: t.angleDeg, "\(n) moon altitude")
            XCTAssertEqual(got.moonAzimuthDeg, want.moonAzimuthDeg, accuracy: t.angleDeg, "\(n) moon azimuth")
            XCTAssertEqual(got.moonPhase, want.moonPhase, accuracy: 0.0005, "\(n) moon phase")
            for k in 0..<3 { assertColour(got.gradient[k], want.gradient[k], t.colourChannel, "\(n) gradient[\(k)]") }
            assertColour(got.horizon, want.horizon, t.colourChannel, "\(n) horizon")
            XCTAssertEqual(got.overlays.map(\.rawValue), want.overlays, "\(n) overlays")
            XCTAssertEqual(got.weather.rawValue, want.weather, "\(n) weather")
            XCTAssertEqual(got.light.rawValue, want.light, "\(n) light")
            assertColour(got.cloud, want.cloud, t.colourChannel, "\(n) cloud")
            assertColour(got.cloudGrey, want.cloudGrey, t.colourChannel, "\(n) cloud_grey")
            assertColour(got.fog, want.fog, t.colourChannel, "\(n) fog")
            XCTAssertEqual(got.sunX == nil, want.sunX == nil, "\(n) sun_x presence")
            if let g = got.sunX, let w = want.sunX { XCTAssertEqual(g, w, accuracy: 0.0005, "\(n) sun_x") }
            XCTAssertEqual(got.moonX == nil, want.moonX == nil, "\(n) moon_x presence")
            if let g = got.moonX, let w = want.moonX { XCTAssertEqual(g, w, accuracy: 0.0005, "\(n) moon_x") }
            let events = [(got.sunriseUtc, want.sunriseUtc, "sunrise"), (got.sunsetUtc, want.sunsetUtc, "sunset")]
            for (g, w, label) in events {
                XCTAssertEqual(g == nil, w == nil, "\(n) \(label) presence")
                if let g = g, let w = w {
                    if let gd = isoDate(g), let wd = isoDate(w) {
                        XCTAssertLessThanOrEqual(abs(gd.timeIntervalSince(wd)) / 60, t.minutes, "\(n) \(label): \(g) vs \(w)")
                    } else {
                        XCTFail("\(n) \(label): unparseable \(g) / \(w)")
                    }
                }
            }
        }
    }
}
