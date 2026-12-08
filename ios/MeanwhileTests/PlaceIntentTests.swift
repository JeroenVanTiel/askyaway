// T106 (REQ-SYS-001): "What time is it at <place>?", "Is it a good time to call <place>?" and
// "Show <place>'s sky" answer from the on-device store and the cached place files only (offline), for
// the seeded fixture places and for a place without a cached place file.
import XCTest
import SwiftData
@testable import Meanwhile
import MeanwhileKit

@MainActor
final class PlaceIntentTests: XCTestCase {
    private var holder: ModelContainerHolder!
    private var data: PlaceIntentData!
    private var files: [String: PlaceFile] = [:]
    private var ids: [String: String] = [:]
    /// 15:40Z: 23:40 in Cebu, 16:40 in Kraków and Tromsø, 16:40 at home in Amsterdam.
    private var now: Date!

    private func fixture(_ name: String) throws -> PlaceFile {
        try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/\(name).json"))
    }

    private func city(_ file: PlaceFile) -> PlaceCity {
        let c = file.city
        return PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country, lat: c.lat, lon: c.lon, tz: c.tz)
    }

    override func setUp() async throws {
        holder = try ModelContainerHolder()
        let store = PlaceStore(container: holder.container)
        let cache = PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let settings = AppSettings(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
        settings.homeCity = PlaceCity(id: "2759794", name: "Amsterdam", admin1: "North Holland", country: "NL",
                                      lat: 52.37403, lon: 4.88969, tz: "Europe/Amsterdam")
        settings.temperatureUnit = .celsius
        let cebu = try fixture("cebu"), krakow = try fixture("krakow"), tromso = try fixture("tromso-polar-night")
        files = ["Mama": cebu, "Lena": krakow]
        try cache.store(cebu, fetchedAt: cebu.generatedAt)
        try cache.store(krakow, fetchedAt: krakow.generatedAt)
        // Opa's city has no cached place file.
        for (name, file) in [("Mama", cebu), ("Lena", krakow), ("Opa", tromso)] {
            ids[name] = try store.add(name: name, city: city(file)).id.uuidString
        }
        now = cebu.generatedAt.addingTimeInterval(40 * 60)
        let fixed = now!
        data = PlaceIntentData(container: holder.container, cache: cache, settings: settings, clock: { fixed })
    }

    private func expectedTemperature(_ name: String) throws -> String {
        let file = try XCTUnwrap(files[name])
        let entry = WidgetTimeline.entry(place: WidgetPlace(id: name, name: name, city: city(file)), file: file, at: now, premium: true)
        return TemperatureFormat.string(celsius: try XCTUnwrap(entry.frame?.tempC), unit: .celsius)
    }

    func testWhatTimeIsItAtAPlaceWithACachedFile() throws {
        let answer = try XCTUnwrap(data.time(placeID: ids["Mama"]!))
        XCTAssertEqual(answer.time, "23:40")
        XCTAssertEqual(answer.temperature, try expectedTemperature("Mama"))
        XCTAssertNotNil(answer.status)
        for part in ["Mama", "23:40", answer.temperature!, answer.status!] {
            XCTAssertTrue(answer.dialog.contains(part), "\(part) missing in: \(answer.dialog)")
        }
        XCTAssertEqual(try XCTUnwrap(data.time(placeID: ids["Lena"]!)).time, "16:40")
    }

    func testWhatTimeIsItWithoutACachedFileStillGivesTheLocalTime() throws {
        let answer = try XCTUnwrap(data.time(placeID: ids["Opa"]!))
        XCTAssertEqual(answer.time, "16:40")
        XCTAssertNil(answer.temperature)
        XCTAssertNil(answer.status)
        XCTAssertTrue(answer.dialog.contains("Opa") && answer.dialog.contains("16:40"), answer.dialog)
    }

    func testIsItAGoodTimeToCallFollowsTheCallBadge() throws {
        let mama = try XCTUnwrap(data.call(placeID: ids["Mama"]!))
        XCTAssertEqual(mama.badge, .late, "23:40 in Cebu is after Mama's waking window")
        XCTAssertFalse(mama.isGoodTime)
        XCTAssertTrue(mama.dialog.contains("Mama") || mama.dialog.contains(L10n.string("badge.late")), mama.dialog)

        let lena = try XCTUnwrap(data.call(placeID: ids["Lena"]!))
        XCTAssertEqual(lena.badge, .goodTime)
        XCTAssertTrue(lena.isGoodTime)

        let opa = try XCTUnwrap(data.call(placeID: ids["Opa"]!), "no cached file needed")
        XCTAssertEqual(opa.badge, .goodTime)
    }

    func testPerPlaceWakingWindowIsUsed() throws {
        let store = PlaceStore(container: holder.container)
        let lena = try XCTUnwrap(try store.places().first { $0.name == "Lena" })
        lena.wakingWindowOverride = WakingWindow(start: 18 * 60, end: 23 * 60)
        try store.save()
        let answer = try XCTUnwrap(data.call(placeID: ids["Lena"]!))
        XCTAssertEqual(answer.badge, .early)
        XCTAssertFalse(answer.isGoodTime)
    }

    func testShowSkyNamesThePlace() throws {
        let dialog = try XCTUnwrap(data.showSky(placeID: ids["Opa"]!))
        XCTAssertTrue(dialog.contains("Opa"), dialog)
    }

    func testUnknownPlaceHasNoAnswer() throws {
        XCTAssertNil(try data.time(placeID: UUID().uuidString))
        XCTAssertNil(try data.call(placeID: UUID().uuidString))
    }

    /// Nothing leaves the device: the intent sources never touch the network.
    func testIntentSourcesDoNotUseTheNetwork() throws {
        for dir in ["ios/MeanwhileKit/Intents", "ios/Meanwhile/Intents", "ios/Shared/Intents"] {
            let url = TestRepo.url(dir)
            let names = try FileManager.default.contentsOfDirectory(atPath: url.path).filter { $0.hasSuffix(".swift") }
            XCTAssertFalse(names.isEmpty, dir)
            for name in names {
                let source = try String(contentsOf: url.appendingPathComponent(name), encoding: .utf8)
                for banned in ["URLSession", "URLRequest", "HTTPClient", "PlaceFileService"] {
                    XCTAssertFalse(source.contains(banned), "\(dir)/\(name) uses \(banned)")
                }
            }
        }
    }
}
