import XCTest
import SwiftData
import SkyAwayKit

@MainActor
final class PlaceStoreTests: XCTestCase {
    private var store: PlaceStore!
    private let cebu = PlaceCity(id: "1717512", name: "Cebu City", admin1: "Central Visayas", country: "PH",
                                 lat: 10.3157, lon: 123.8854, tz: "Asia/Manila")
    private let krakow = PlaceCity(id: "3094802", name: "Kraków", admin1: "Lesser Poland", country: "PL",
                                   lat: 50.0614, lon: 19.9366, tz: "Europe/Warsaw")
    private let vancouver = PlaceCity(id: "6173331", name: "Vancouver", admin1: "British Columbia", country: "CA",
                                      lat: 49.2497, lon: -123.1193, tz: "America/Vancouver")

    override func setUp() async throws {
        store = try PlaceStore(container: PlaceStore.makeContainer(inMemory: true))
    }

    func testAddStoresAllFields() throws {
        let created = Date(timeIntervalSince1970: 1_764_430_800)
        let photo = Data([0x89, 0x50, 0x4E, 0x47])
        let place = try store.add(name: "Mama", city: cebu, photo: photo,
                                  wakingWindow: WakingWindow(start: 6 * 60, end: 22 * 60), now: created)
        let all = try store.places()
        XCTAssertEqual(all.count, 1)
        let stored = try XCTUnwrap(all.first)
        XCTAssertEqual(stored.id, place.id)
        XCTAssertEqual(stored.name, "Mama")
        XCTAssertEqual(stored.photo, photo)
        XCTAssertEqual(stored.cityId, "1717512")
        XCTAssertEqual(stored.city, cebu)
        XCTAssertEqual(stored.wakingWindowOverride, WakingWindow(start: 360, end: 1320))
        XCTAssertEqual(stored.order, 0)
        XCTAssertEqual(stored.createdAt, created)
    }

    func testWakingWindowFallsBackToTheDefault() throws {
        let place = try store.add(name: "Lena", city: krakow)
        XCTAssertNil(place.wakingWindowOverride)
        XCTAssertEqual(place.wakingWindow(default: .standard), WakingWindow(start: 7 * 60, end: 23 * 60))
        place.wakingWindowOverride = WakingWindow(start: 8 * 60, end: 22 * 60)
        try store.save()
        XCTAssertEqual(try store.places().first?.wakingWindow(default: .standard), WakingWindow(start: 480, end: 1320))
        place.wakingWindowOverride = nil
        try store.save()
        XCTAssertNil(try store.places().first?.wakingWindowOverride)
    }

    func testNewPlacesAppendInOrder() throws {
        try store.add(name: "Mama", city: cebu)
        try store.add(name: "Lena", city: krakow)
        try store.add(name: "Daan", city: vancouver)
        XCTAssertEqual(try store.places().map(\.name), ["Mama", "Lena", "Daan"])
        XCTAssertEqual(try store.places().map(\.order), [0, 1, 2])
    }

    func testUpdateRenamesAndChangesCity() throws {
        let place = try store.add(name: "Mama", city: cebu)
        place.name = "Mum"
        place.city = krakow
        try store.save()
        let stored = try XCTUnwrap(try store.places().first)
        XCTAssertEqual(stored.name, "Mum")
        XCTAssertEqual(stored.cityId, "3094802")
        XCTAssertEqual(stored.city.tz, "Europe/Warsaw")
    }

    func testDeleteRemovesAndCompactsOrder() throws {
        try store.add(name: "Mama", city: cebu)
        let lena = try store.add(name: "Lena", city: krakow)
        try store.add(name: "Daan", city: vancouver)
        try store.delete(lena)
        XCTAssertEqual(try store.places().map(\.name), ["Mama", "Daan"])
        XCTAssertEqual(try store.places().map(\.order), [0, 1])
    }

    func testMoveReordersLikeAListEditor() throws {
        try store.add(name: "Mama", city: cebu)
        try store.add(name: "Lena", city: krakow)
        try store.add(name: "Daan", city: vancouver)
        try store.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        XCTAssertEqual(try store.places().map(\.name), ["Daan", "Mama", "Lena"])
        try store.move(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        XCTAssertEqual(try store.places().map(\.name), ["Mama", "Lena", "Daan"])
        XCTAssertEqual(try store.places().map(\.order), [0, 1, 2])
    }

    func testPlacesSurviveReopeningTheStoreFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Places.store")
        do {
            let first = try PlaceStore(container: PlaceStore.makeContainer(url: url))
            try first.add(name: "Mama", city: cebu)
        }
        let second = try PlaceStore(container: PlaceStore.makeContainer(url: url))
        XCTAssertEqual(try second.places().map(\.name), ["Mama"])
    }

    // REQ-PLC-004: on the device and in the OS backup only.

    func testStoreIsLocalOnlyWithNoCloudSync() throws {
        let config = PlaceStore.configuration(url: AppGroup.placeStoreURL)
        XCTAssertNil(config.cloudKitContainerIdentifier)
        XCTAssertEqual(config.url, AppGroup.placeStoreURL)
    }

    func testSharedStoreIsInTheAppGroupAndIncludedInBackup() throws {
        _ = try PlaceStore.makeContainer()
        let url = AppGroup.placeStoreURL
        XCTAssertTrue(url.path.hasPrefix(AppGroup.containerURL.path))
        XCTAssertTrue(url.path.contains("Library/Application Support"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let values = try url.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, false)
    }

    func testPlaceCityFromSearchResult() {
        let result = CityResult(id: 6173331, name: "Vancouver", admin1: "British Columbia", country: "CA",
                                lat: 49.2497, lon: -123.1193, tz: "America/Vancouver", population: 600000, land: .coast)
        var expected = vancouver
        expected.land = .coast
        XCTAssertEqual(PlaceCity(result), expected, "the search result's land is kept for the sky")
    }
}
