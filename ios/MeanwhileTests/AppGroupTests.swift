import XCTest
import MeanwhileKit

final class AppGroupTests: XCTestCase {
    func testAppGroupContainerIsAvailableInTheHostApp() {
        XCTAssertTrue(AppGroup.isShared, "the app group entitlement is missing from the test host")
    }

    func testPlaceFileCacheLivesInTheSharedContainer() throws {
        let cache = AppGroup.placeFileCache()
        XCTAssertTrue(cache.directory.path.hasPrefix(AppGroup.containerURL.path))
        XCTAssertTrue(cache.directory.path.contains("Library/Caches"))
    }

    func testCoreCacheRoundTripsAFixtureThroughTheSharedContainer() throws {
        let place = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json"))
        let cache = AppGroup.placeFileCache()
        let fetchedAt = Date(timeIntervalSince1970: 1_764_428_400)
        try cache.store(place, fetchedAt: fetchedAt)
        defer { try? cache.remove(cityId: place.city.id) }
        let loaded = try XCTUnwrap(cache.load(cityId: place.city.id))
        XCTAssertEqual(loaded.place, place)
        XCTAssertEqual(loaded.fetchedAt, fetchedAt)
    }

    func testMeanwhileCoreIsReexported() {
        XCTAssertEqual(MeanwhileCore.version, "0.1.0")
    }
}
