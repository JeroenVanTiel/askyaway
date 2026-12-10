// T113 (REQ-PLC-006): the place photo in the small and medium widgets and StandBy, not on the lock
// screen. Lock-screen families render exactly as without a photo.
import SwiftUI
import XCTest
import MeanwhileKit

@MainActor
final class WidgetPhotoTests: XCTestCase {
    static let small = CGSize(width: 170, height: 170)
    static let medium = CGSize(width: 364, height: 170)
    static let rectangular = CGSize(width: 172, height: 76)
    static let photo = PlacePhoto.downscaled(TestPhoto.jpeg())!

    private func entry(_ fixtureName: String, _ name: String, photo: Data? = WidgetPhotoTests.photo) throws -> WidgetEntryModel {
        let file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/\(fixtureName).json"))
        let c = file.city
        let place = WidgetPlace(id: name, name: name, city: PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country,
                                                                    lat: c.lat, lon: c.lon, tz: c.tz), photo: photo)
        return WidgetTimeline.entry(place: place, file: file, at: file.generatedAt.addingTimeInterval(40 * 60), premium: true)
    }

    private func home<V: View>(_ model: WidgetEntryModel, _ view: V, style: WidgetStyle = .standard,
                               photoScale: CGFloat = 1) -> some View {
        ZStack {
            WidgetSkyBackground(model: model, shape: .wide, home: nil, style: style, photoScale: photoScale)
            view
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(Color(white: 0.93))
    }

    func testSmallAndMediumWithAPhoto() throws {
        let cebu = try entry("cebu", "Mama")
        assertSnapshot(home(cebu, SmallWidgetView(content: WidgetContent(model: cebu, unit: .celsius)),
                            photoScale: SkyPhotoLayer.smallWidgetScale),
                       size: Self.small, named: "photo-widget-small-cebu")
        let krakow = try entry("krakow", "Lena")
        assertSnapshot(home(krakow, MediumWidgetView(content: WidgetContent(model: krakow, unit: .celsius))),
                       size: Self.medium, named: "photo-widget-medium-krakow")
    }

    func testStandByNightModeHidesThePhoto() throws {
        // The red night rendering turns the photo into a murky blob (owner review 2026-12-11): the
        // night widget is exactly the no-photo one.
        let cebu = try entry("cebu", "Mama")
        let view = home(cebu, SmallWidgetView(content: WidgetContent(model: cebu, unit: .celsius)), style: .night,
                        photoScale: SkyPhotoLayer.smallWidgetScale)
            .grayscale(1).colorMultiply(Color(red: 1, green: 0.12, blue: 0.08))
        assertSnapshot(view, size: Self.small, named: "photo-widget-standby-night-small-cebu")
        XCTAssertNil(WidgetSkyBackground(model: cebu, style: .night).photo)
        XCTAssertNotNil(WidgetSkyBackground(model: cebu, style: .standard).photo)
    }

    func testTheSmallWindowIsAFifthSmallerThanTheMediumOne() {
        let medium = SkyPhotoLayer.diameter(forSkyHeight: 170)
        XCTAssertEqual(medium, 51)
        XCTAssertEqual((medium * SkyPhotoLayer.smallWidgetScale).rounded(), 41)
    }

    func testRightToLeftPutsThePhotoOnTheLeadingSide() throws {
        let cebu = try entry("cebu", "Mama")
        assertSnapshot(home(cebu, MediumWidgetView(content: WidgetContent(model: cebu, unit: .celsius))),
                       size: Self.medium, named: "photo-widget-medium-rtl", layoutDirection: .rightToLeft)
    }

    func testTheLockScreenNeverShowsThePhoto() throws {
        // Same reference as WidgetSnapshotTests.testRectangular, which has no photo.
        let cebu = try entry("cebu", "Mama")
        let view = ZStack {
            Color(white: 0.09)
            RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.2))
            RectangularWidgetView(content: WidgetContent(model: cebu, unit: .celsius))
        }
        .foregroundStyle(.white)
        assertSnapshot(view, size: Self.rectangular, named: "widget-rectangular-cebu")
    }

    func testWithoutAPhotoTheSmallWidgetIsUnchanged() throws {
        let cebu = try entry("cebu", "Mama", photo: nil)
        assertSnapshot(home(cebu, SmallWidgetView(content: WidgetContent(model: cebu, unit: .celsius))),
                       size: Self.small, named: "widget-small-cebu")
    }

    func testPickersDoNotLoadPhotos() throws {
        let container = try PlaceStore.makeContainer(inMemory: true)
        let store = PlaceStore(container: container)
        let c = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json")).city
        let place = try store.add(name: "Mama", city: PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country,
                                                                lat: c.lat, lon: c.lon, tz: c.tz), photo: Self.photo)
        XCTAssertNil(try WidgetPlaces.all(in: container).first?.photo, "the place pickers never carry image data")
        XCTAssertEqual(try WidgetPlaces.resolve(id: place.id.uuidString, in: container)?.photo, Self.photo)
    }
}
