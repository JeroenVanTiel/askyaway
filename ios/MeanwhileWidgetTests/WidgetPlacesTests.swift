// T070: the widget's place picker lists stored places by display name, from the local store only.
import SwiftData
import XCTest
import MeanwhileKit

@MainActor
final class WidgetPlacesTests: XCTestCase {
    private let cebu = PlaceCity(id: "1717512", name: "Cebu City", admin1: "Central Visayas", country: "PH",
                                 lat: 10.3157, lon: 123.8854, tz: "Asia/Manila")
    private let krakow = PlaceCity(id: "3094802", name: "Kraków", admin1: "Lesser Poland", country: "PL",
                                   lat: 50.0614, lon: 19.9366, tz: "Europe/Warsaw")

    private func store() throws -> PlaceStore {
        PlaceStore(container: try PlaceStore.makeContainer(inMemory: true))
    }

    func testListsStoredPlacesByDisplayNameInOrder() throws {
        let store = try store()
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        try store.add(name: "Mama", city: cebu, now: t)
        try store.add(name: "Lena", city: krakow, now: t.addingTimeInterval(1))
        try store.move(fromOffsets: [1], toOffset: 0)

        let places = try WidgetPlaces.all(in: store.container)
        XCTAssertEqual(places.map(\.name), ["Lena", "Mama"])
        XCTAssertEqual(places.first?.city, krakow)
        XCTAssertEqual(places.first?.id, try store.places().first?.id.uuidString)
    }

    func testFindsPlacesByIdAndText() throws {
        let store = try store()
        let mama = try store.add(name: "Mama", city: cebu)
        try store.add(name: "Lena", city: krakow)
        let container = store.container

        XCTAssertEqual(try WidgetPlaces.places(ids: [mama.id.uuidString, "missing"], in: container).map(\.name), ["Mama"])
        XCTAssertEqual(try WidgetPlaces.places(matching: "mam", in: container).map(\.name), ["Mama"])
        XCTAssertEqual(try WidgetPlaces.places(matching: "krakow", in: container).map(\.name), ["Lena"])
        XCTAssertEqual(try WidgetPlaces.places(matching: " ", in: container).count, 2)
    }

    func testResolveFallsBackToTheFirstPlace() throws {
        let store = try store()
        XCTAssertNil(try WidgetPlaces.resolve(id: nil, in: store.container), "no places: empty state")
        let mama = try store.add(name: "Mama", city: cebu)
        let lena = try store.add(name: "Lena", city: krakow)
        XCTAssertEqual(try WidgetPlaces.resolve(id: lena.id.uuidString, in: store.container)?.name, "Lena")
        XCTAssertEqual(try WidgetPlaces.resolve(id: nil, in: store.container)?.name, "Mama")
        // A renamed place shows its new name; a deleted one falls back to the first place.
        lena.name = "Lena K."
        try store.save()
        XCTAssertEqual(try WidgetPlaces.resolve(id: lena.id.uuidString, in: store.container)?.name, "Lena K.")
        let lenaID = lena.id.uuidString
        try store.delete(lena)
        XCTAssertEqual(try WidgetPlaces.resolve(id: lenaID, in: store.container)?.id, mama.id.uuidString)
    }

    /// Names never leave the device: the widget's sources have no networking code at all.
    func testWidgetSourcesDoNotUseTheNetwork() throws {
        let folders = ["ios/MeanwhileWidget", "ios/MeanwhileKit/Widget"]
        let banned = ["URLSession", "URLRequest", "NWConnection", "PlaceFileService", "http://", "https://"]
        var checked = 0
        for folder in folders {
            let dir = TestRepo.url(folder)
            let files = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
            for file in files {
                let text = try String(contentsOf: file, encoding: .utf8)
                for word in banned {
                    XCTAssertFalse(text.contains(word), "\(file.lastPathComponent) mentions \(word)")
                }
                checked += 1
            }
        }
        XCTAssertGreaterThanOrEqual(checked, 4)
    }

    /// The picker's copy comes from the extension's own bundle (App Intents requires `bundle: .main`
    /// below iOS 27.2): the widget catalog must be the generated MeanwhileKit catalog, not a copy.
    func testWidgetStringCatalogIsTheGeneratedCatalog() throws {
        let link = TestRepo.url("ios/MeanwhileWidget/Localizable.xcstrings")
        let target = try FileManager.default.destinationOfSymbolicLink(atPath: link.path)
        XCTAssertEqual(target, "../MeanwhileKit/Localizable.xcstrings")
        XCTAssertTrue(L10n.has("onb.name_label"))
        XCTAssertTrue(L10n.has("web.brand"))
    }
}
