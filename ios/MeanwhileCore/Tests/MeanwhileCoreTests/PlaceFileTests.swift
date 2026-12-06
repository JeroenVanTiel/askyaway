import Foundation
import XCTest
@testable import MeanwhileCore

/// Place-file models, cache, freshness rules (REQ-SKY-004) and the request builder (REQ-PLC-004).
/// The network is a fake: these tests never touch URLSession.
final class PlaceFileTests: XCTestCase {
    // MARK: Helpers

    static let sampleNames = ["cebu", "krakow", "tromso-polar-night"]

    func sample(_ name: String) throws -> Data { try TestSupport.data("fixtures/place-files/\(name).json") }

    func decodeSample(_ name: String) throws -> PlaceFile {
        try JSONDecoder().decode(PlaceFile.self, from: sample(name))
    }

    func date(_ iso: String) -> Date { Date(timeIntervalSince1970: parseISO8601Millis(iso)! / 1000) }

    final class FakeHTTP: HTTPClient {
        var requests: [HTTPRequest] = []
        var responses: [Result<HTTPResponse, Error>] = []
        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            requests.append(request)
            return try responses.removeFirst().get()
        }
    }

    struct Offline: Error {}

    var cacheDir: URL!
    let base = URL(string: "https://data.example.invalid")!

    override func setUpWithError() throws {
        cacheDir = FileManager.default.temporaryDirectory.appendingPathComponent("meanwhile-test-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: cacheDir)
    }

    func makeService(_ http: FakeHTTP, now: Date) -> PlaceFileService {
        PlaceFileService(baseURL: base, http: http, cache: PlaceFileCache(directory: cacheDir), clock: { now })
    }

    func ok(_ name: String) throws -> Result<HTTPResponse, Error> {
        .success(HTTPResponse(status: 200, body: try sample(name)))
    }

    // MARK: Models

    func testAllSamplePlaceFilesDecode() throws {
        let dir = TestSupport.url("fixtures/place-files")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".json") }
        XCTAssertEqual(files.count, 3)
        for f in files {
            let place = try JSONDecoder().decode(PlaceFile.self, from: Data(contentsOf: dir.appendingPathComponent(f)))
            XCTAssertEqual(place.v, 1, f)
            XCTAssertFalse(place.city.id.isEmpty, f)
            XCTAssertGreaterThanOrEqual(place.hourly.count, 48, f)
            XCTAssertFalse(place.sun.isEmpty, f)
        }
    }

    func testCebuFieldsAreDecoded() throws {
        let p = try decodeSample("cebu")
        XCTAssertEqual(p.city.id, "1717512")
        XCTAssertEqual(p.city.name, "Cebu City")
        XCTAssertEqual(p.city.country, "PH")
        XCTAssertEqual(p.city.admin1, "Central Visayas")
        XCTAssertEqual(p.city.tz, "Asia/Manila")
        XCTAssertEqual(p.generatedAt, date("2026-11-29T15:00:00Z"))
        XCTAssertEqual(p.source, "open-meteo")
        XCTAssertEqual(p.now.tempC, 25.3, accuracy: 1e-9)
        XCTAssertEqual(p.now.wmoCode, 2)
        XCTAssertEqual(p.now.cloudCover, 55)
        XCTAssertFalse(p.now.isDay)
        XCTAssertEqual(p.now.summaryKey, "wx.partly_cloudy.none.night")
        XCTAssertEqual(p.now.windGustKmh, 24)
        XCTAssertNil(p.now.snowfallCm)
        XCTAssertEqual(p.hourly[0].t, "2026-11-29T15:00:00Z")
    }

    func testPolarNightHasNullSunTimesAndPolarFlag() throws {
        let p = try decodeSample("tromso-polar-night")
        XCTAssertTrue(p.sun.contains { $0.sunrise == nil && $0.sunset == nil && $0.polar == "night" })
    }

    func testEncodeThenDecodeIsLossless() throws {
        for name in Self.sampleNames {
            let p = try decodeSample(name)
            let again = try JSONDecoder().decode(PlaceFile.self, from: JSONEncoder().encode(p))
            XCTAssertEqual(again, p, name)
        }
    }

    func testMomentDataKeepsNumbersAndBooleansApart() throws {
        let json = #"{"a":1,"b":0,"c":true,"d":0.4,"e":"x","f":null,"g":[1,false]}"#
        let v = try JSONDecoder().decode([String: JSONValue].self, from: Data(json.utf8))
        XCTAssertEqual(v["a"], .number(1))
        XCTAssertEqual(v["b"], .number(0))
        XCTAssertEqual(v["c"], .bool(true))
        XCTAssertEqual(v["d"], .number(0.4))
        XCTAssertEqual(v["f"], .null)
        XCTAssertEqual(v["g"], .array([.number(1), .bool(false)]))
        let krakow = try decodeSample("krakow")
        XCTAssertEqual(krakow.moments.first?.data?["snowfall_cm"], .number(0.4))
    }

    func testInvalidGeneratedAtFailsDecoding() throws {
        var json = try XCTUnwrap(String(data: sample("cebu"), encoding: .utf8))
        json = json.replacingOccurrences(of: "\"generated_at\": \"2026-11-29T15:00:00Z\"", with: "\"generated_at\": \"yesterday\"")
        XCTAssertThrowsError(try JSONDecoder().decode(PlaceFile.self, from: Data(json.utf8)))
    }

    // MARK: Freshness policy (REQ-SKY-004)

    let policy = FetchPolicy()

    func testRefetchesWhenThereIsNoCache() {
        XCTAssertTrue(policy.shouldRefetch(cityId: "1", fetchedAt: nil, now: Date(), trigger: .scheduled))
    }

    func testRefetchesOnlyWhenCacheIsOlderThanThreeHours() {
        let now = date("2026-11-29T18:00:00Z")
        XCTAssertFalse(policy.shouldRefetch(cityId: "1", fetchedAt: now.addingTimeInterval(-2 * 3600 - 59 * 60), now: now, trigger: .scheduled))
        XCTAssertFalse(policy.shouldRefetch(cityId: "1", fetchedAt: now.addingTimeInterval(-3 * 3600), now: now, trigger: .scheduled))
        XCTAssertTrue(policy.shouldRefetch(cityId: "1", fetchedAt: now.addingTimeInterval(-3 * 3600 - 1), now: now, trigger: .scheduled))
    }

    func testRefetchesOnForegroundEvenWhenFresh() {
        let now = date("2026-11-29T18:00:00Z")
        XCTAssertTrue(policy.shouldRefetch(cityId: "1", fetchedAt: now.addingTimeInterval(-60), now: now, trigger: .foreground))
    }

    func testRefetchesOnPushOnlyForThatCity() {
        let now = date("2026-11-29T18:00:00Z")
        let fresh = now.addingTimeInterval(-60)
        XCTAssertTrue(policy.shouldRefetch(cityId: "1717512", fetchedAt: fresh, now: now, trigger: .push(cityId: "1717512")))
        XCTAssertFalse(policy.shouldRefetch(cityId: "1717512", fetchedAt: fresh, now: now, trigger: .push(cityId: "3094802")))
    }

    func testStaleLabelAppearsAfterTwelveHours() {
        let now = date("2026-11-30T03:00:00Z")
        XCTAssertFalse(policy.isStale(generatedAt: now.addingTimeInterval(-12 * 3600), now: now))
        XCTAssertTrue(policy.isStale(generatedAt: now.addingTimeInterval(-12 * 3600 - 1), now: now))
        XCTAssertFalse(policy.isStale(generatedAt: now.addingTimeInterval(-3600), now: now))
    }

    // MARK: Request builder (no place data on the wire)

    func testRequestUrlContainsOnlyTheCityId() throws {
        let r = try PlaceFileRequest.make(baseURL: base, cityId: "1717512")
        XCTAssertEqual(r.url.absoluteString, "https://data.example.invalid/v1/places/1717512.json")
        XCTAssertNil(URLComponents(url: r.url, resolvingAgainstBaseURL: false)?.query)
        XCTAssertNil(r.url.fragment)
        XCTAssertEqual(r.method, "GET")
        XCTAssertEqual(r.headers, ["Accept": "application/json"])
    }

    func testRequestRejectsAnythingButDigits() {
        for bad in ["", "abc", "1717512?lat=10.3&lon=123.9", "17/17", "-1", "12 3"] {
            XCTAssertThrowsError(try PlaceFileRequest.make(baseURL: base, cityId: bad), bad)
        }
    }

    func testRequestKeepsABasePathPrefix() throws {
        let r = try PlaceFileRequest.make(baseURL: URL(string: "https://example.invalid/api/")!, cityId: "5")
        XCTAssertEqual(r.url.absoluteString, "https://example.invalid/api/v1/places/5.json")
    }

    // MARK: Cache

    func testCacheRoundTripsAcrossInstances() throws {
        let place = try decodeSample("krakow")
        let at = date("2026-11-29T16:00:00Z")
        try PlaceFileCache(directory: cacheDir).store(place, fetchedAt: at)
        let loaded = try XCTUnwrap(try PlaceFileCache(directory: cacheDir).load(cityId: place.city.id))
        XCTAssertEqual(loaded.place, place)
        XCTAssertEqual(loaded.fetchedAt, at)
        XCTAssertNil(try PlaceFileCache(directory: cacheDir).load(cityId: "999"))
    }

    func testCacheTreatsCorruptFileAsMissing() throws {
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: cacheDir.appendingPathComponent("1717512.json"))
        XCTAssertNil(try PlaceFileCache(directory: cacheDir).load(cityId: "1717512"))
    }

    // MARK: Service

    func testColdCacheFetchesStoresAndSendsOnlyTheCityIdUrl() async throws {
        let http = FakeHTTP()
        http.responses = [try ok("cebu")]
        let now = date("2026-11-29T15:30:00Z")
        let result = try await makeService(http, now: now).place(cityId: "1717512", trigger: .scheduled)
        XCTAssertEqual(result.origin, .network)
        XCTAssertEqual(result.place.city.id, "1717512")
        XCTAssertFalse(result.isStale)
        XCTAssertEqual(http.requests.map(\.url.absoluteString), ["https://data.example.invalid/v1/places/1717512.json"])
        XCTAssertNotNil(try PlaceFileCache(directory: cacheDir).load(cityId: "1717512"))
    }

    func testFreshCacheIsServedWithoutANetworkRequest() async throws {
        let http = FakeHTTP()
        http.responses = [try ok("cebu")]
        _ = try await makeService(http, now: date("2026-11-29T15:30:00Z")).place(cityId: "1717512", trigger: .scheduled)
        let again = try await makeService(http, now: date("2026-11-29T18:00:00Z")).place(cityId: "1717512", trigger: .scheduled)
        XCTAssertEqual(again.origin, .cache)
        XCTAssertEqual(http.requests.count, 1)
    }

    func testCacheOlderThanThreeHoursIsRefetched() async throws {
        let http = FakeHTTP()
        http.responses = [try ok("cebu"), try ok("cebu")]
        _ = try await makeService(http, now: date("2026-11-29T15:30:00Z")).place(cityId: "1717512", trigger: .scheduled)
        let again = try await makeService(http, now: date("2026-11-29T18:31:00Z")).place(cityId: "1717512", trigger: .scheduled)
        XCTAssertEqual(again.origin, .network)
        XCTAssertEqual(http.requests.count, 2)
    }

    func testForegroundAndMatchingPushRefetchFreshCache() async throws {
        let http = FakeHTTP()
        http.responses = [try ok("cebu"), try ok("cebu"), try ok("cebu")]
        let now = date("2026-11-29T15:30:00Z")
        let svc = makeService(http, now: now)
        _ = try await svc.place(cityId: "1717512", trigger: .scheduled)
        _ = try await svc.place(cityId: "1717512", trigger: .foreground)
        _ = try await svc.place(cityId: "1717512", trigger: .push(cityId: "1717512"))
        _ = try await svc.place(cityId: "1717512", trigger: .push(cityId: "3094802"))
        XCTAssertEqual(http.requests.count, 3)
    }

    func testOfflineFallsBackToCacheAndLabelsStaleAfterTwelveHours() async throws {
        let http = FakeHTTP()
        http.responses = [try ok("cebu"), .failure(Offline())]
        _ = try await makeService(http, now: date("2026-11-29T15:30:00Z")).place(cityId: "1717512", trigger: .scheduled)
        let later = try await makeService(http, now: date("2026-11-30T04:00:00Z")).place(cityId: "1717512", trigger: .foreground)
        XCTAssertEqual(later.origin, .cache)
        XCTAssertTrue(later.isStale, "generated_at is 13h old")
    }

    func testOfflineWithoutCacheThrows() async throws {
        let http = FakeHTTP()
        http.responses = [.failure(Offline())]
        do {
            _ = try await makeService(http, now: Date()).place(cityId: "1717512", trigger: .scheduled)
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error is Offline)
        }
    }

    func testNon200AndMismatchedCityAreRejected() async throws {
        let http = FakeHTTP()
        http.responses = [.success(HTTPResponse(status: 503, body: Data())), try ok("krakow")]
        let svc = makeService(http, now: date("2026-11-29T15:30:00Z"))
        do {
            _ = try await svc.place(cityId: "1717512", trigger: .scheduled)
            XCTFail("expected an error for 503")
        } catch {
            XCTAssertEqual(error as? PlaceFileError, .httpStatus(503))
        }
        do {
            _ = try await svc.place(cityId: "1717512", trigger: .scheduled)
            XCTFail("expected an error for a mismatched city")
        } catch {
            XCTAssertEqual(error as? PlaceFileError, .cityMismatch(requested: "1717512", received: "3094802"))
        }
    }
}
