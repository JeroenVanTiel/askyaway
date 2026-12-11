// T113 (REQ-PLC-006, REQ-PLC-004): the place photo is stored downscaled on the device only, shown as a
// round window on the hill in their sky, removed with confirmation (every surface returns to the
// no-photo look) and deleted with its place. It never reaches a request or the sky card.
import XCTest
import SwiftUI
import ImageIO
@testable import SkyAway
import SkyAwayKit

@MainActor
final class PlacePhotoTests: XCTestCase {
    private var http: FixtureHTTP!
    private var cache: PlaceFileCache!
    private var model: AppModel!

    override func setUp() async throws {
        http = FixtureHTTP(files: [:])
        cache = PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        model = try makeModel(store: PlaceStore(container: PlaceStore.makeContainer(inMemory: true)))
    }

    private func makeModel(store: PlaceStore) throws -> AppModel {
        let m = AppModel(store: store, settings: AppSettings(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!),
                         cache: cache, http: http, push: RecordingPushTransport(),
                         notificationCenter: InMemoryNotificationCenter(status: .authorized))
        m.isPremium = true
        return m
    }

    private func cebu() throws -> PlaceCity {
        let file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json"))
        try cache.store(file, fetchedAt: file.generatedAt)
        let c = file.city
        return PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country, lat: c.lat, lon: c.lon, tz: c.tz)
    }

    private func pixelSize(_ data: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return CGSize(width: w, height: h)
    }

    // MARK: Storage

    func testPhotosAreStoredAsJPEGWithTheLongSideAt512Pixels() throws {
        let portrait = try XCTUnwrap(PlacePhoto.downscaled(TestPhoto.jpeg(width: 1200, height: 1600)))
        XCTAssertEqual(pixelSize(portrait), CGSize(width: 384, height: 512))
        XCTAssertEqual(Array(portrait.prefix(2)), [0xFF, 0xD8], "JPEG")
        let landscape = try XCTUnwrap(PlacePhoto.downscaled(TestPhoto.jpeg(width: 3000, height: 1000)))
        XCTAssertEqual(pixelSize(landscape), CGSize(width: 512, height: 171))
    }

    func testSmallPhotosAreNotEnlarged() throws {
        let small = try XCTUnwrap(PlacePhoto.downscaled(TestPhoto.jpeg(width: 300, height: 200)))
        XCTAssertEqual(pixelSize(small), CGSize(width: 300, height: 200))
    }

    func testDataThatIsNotAnImageIsRejected() {
        XCTAssertNil(PlacePhoto.downscaled(Data("not an image".utf8)))
    }

    func testAddingAPhotoStoresItDownscaledReloadsTheWidgetsAndMakesNoRequest() async throws {
        let mama = try model.addPlace(name: "Mama", city: try cebu())
        await model.settle()
        let requests = http.requests.count
        let reloads = WidgetReloader.reloadCount

        try await model.setPhoto(TestPhoto.jpeg(), for: mama)

        let stored = try XCTUnwrap(mama.photo)
        XCTAssertEqual(pixelSize(stored), CGSize(width: 384, height: 512))
        XCTAssertEqual(try model.store.places().first?.photo, stored)
        XCTAssertGreaterThan(WidgetReloader.reloadCount, reloads, "widgets reload with the photo")
        XCTAssertEqual(try WidgetPlaces.resolve(id: mama.id.uuidString, in: model.store.container)?.photo, stored)
        XCTAssertEqual(model.panelModel(for: mama, now: Date()).photo, stored)
        await model.settle()
        XCTAssertEqual(http.requests.count, requests, "the photo never causes a request")
    }

    func testANewPhotoReplacesTheOldOne() async throws {
        let mama = try model.addPlace(name: "Mama", city: try cebu())
        try await model.setPhoto(TestPhoto.jpeg(width: 1200, height: 1600), for: mama)
        try await model.setPhoto(TestPhoto.jpeg(width: 1600, height: 1200), for: mama)
        XCTAssertEqual(mama.photo.flatMap(pixelSize), CGSize(width: 512, height: 384))
    }

    func testAnUnreadablePickIsReportedAndKeepsTheCurrentPhoto() async throws {
        let mama = try model.addPlace(name: "Mama", city: try cebu())
        try await model.setPhoto(TestPhoto.jpeg(), for: mama)
        let current = mama.photo
        do {
            try await model.setPhoto(Data("nope".utf8), for: mama)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? PlacePhoto.Failure, .unreadable)
        }
        XCTAssertEqual(mama.photo, current)
    }

    // MARK: Removal

    func testRemovingThePhotoDeletesTheDataAndReturnsEverySurfaceToTheNoPhotoLook() async throws {
        let mama = try model.addPlace(name: "Mama", city: try cebu())
        try await model.setPhoto(TestPhoto.jpeg(), for: mama)
        let reloads = WidgetReloader.reloadCount

        try model.removePhoto(for: mama)

        XCTAssertNil(mama.photo)
        XCTAssertNil(try model.store.places().first?.photo)
        XCTAssertNil(try WidgetPlaces.resolve(id: mama.id.uuidString, in: model.store.container)?.photo)
        XCTAssertNil(model.panelModel(for: mama, now: Date()).photo)
        XCTAssertGreaterThan(WidgetReloader.reloadCount, reloads)
    }

    func testDeletingAPlaceDeletesItsPhotoFromTheDevice() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = dir.appendingPathComponent("places.store")
        let store = PlaceStore(container: try PlaceStore.makeContainer(url: url))
        model = try makeModel(store: store)
        let mama = try model.addPlace(name: "Mama", city: try cebu())
        // A large pick is still stored downscaled; external storage keeps big blobs next to the store.
        try await model.setPhoto(TestPhoto.jpeg(width: 4000, height: 3000), for: mama)
        XCTAssertNotNil(mama.photo)

        model.requestDeletion(of: mama)
        try model.confirmDeletion()

        let reopened = try PlaceStore(container: PlaceStore.makeContainer(url: url))
        XCTAssertTrue(try reopened.places().isEmpty)
        let leftovers = (FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.path.contains("_EXTERNAL_DATA/") }
        XCTAssertEqual(leftovers, [], "no image file is left behind")
    }

    // MARK: Where it shows

    func testTheSkyCardNeverCarriesThePhoto() async throws {
        let mama = try model.addPlace(name: "Mama", city: try cebu())
        try await model.setPhoto(TestPhoto.jpeg(), for: mama)
        let card = SkyCardModel.make(type: "storm", place: mama, file: model.file(for: mama), now: Date(), unit: .celsius)
        let mirror = Mirror(reflecting: card)
        XCTAssertFalse(mirror.children.contains { $0.value is Data }, "the card has no image data")
    }

    func testThePhotoWindowIsSizedFromTheSkyAndSitsOnTheHill() {
        XCTAssertEqual(SkyPhotoLayer.diameter(forSkyHeight: 171), 51, accuracy: 0.5)
        XCTAssertEqual(SkyPhotoLayer.diameter(forSkyHeight: 60), 32, "never smaller than 32 pt")
        XCTAssertEqual(SkyPhotoLayer.diameter(forSkyHeight: 600), 72, "never larger than 72 pt")
        let height: CGFloat = 200
        let d = SkyPhotoLayer.diameter(forSkyHeight: height)
        let bottom = height - SkyPhotoLayer.bottomInset(forSkyHeight: height)
        // The hills arc where the window sits (bottom trailing, about 85% across a wide card).
        let wide = SkyShape.wide.height
        let hillTop = height * SkyScene.groundY(art: .shared, shape: .wide, x: 0.85 * SkyScene.width) / wide
        XCTAssertGreaterThan(bottom, hillTop, "the window's lower edge is on the hill")
        XCTAssertLessThan(bottom - d, hillTop, "and most of it is in the sky")
    }
}
