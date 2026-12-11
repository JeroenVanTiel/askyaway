// T071: snapshot per widget family, rendered at the family's point size on iPhone 18 Pro
// (small 170x170, medium 364x170, accessoryRectangular 172x76, accessoryCircular 76x76).
// Home-screen families draw the sky as the container background; lock-screen families are shown
// on a dark backdrop like the UI example (the system draws AccessoryWidgetBackground there).
import SwiftUI
import XCTest
import SkyAwayKit

@MainActor
final class WidgetSnapshotTests: XCTestCase {
    static let small = CGSize(width: 170, height: 170)
    static let medium = CGSize(width: 364, height: 170)
    static let rectangular = CGSize(width: 172, height: 76)
    static let circular = CGSize(width: 76, height: 76)

    private func fixture(_ name: String) throws -> PlaceFile {
        try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/\(name).json"))
    }

    private func place(_ file: PlaceFile, _ name: String) -> WidgetPlace {
        let c = file.city
        return WidgetPlace(id: name, name: name, city: PlaceCity(id: c.id, name: c.name, admin1: c.admin1,
                                                                  country: c.country, lat: c.lat, lon: c.lon, tz: c.tz))
    }

    /// 15:40Z: 23:40 in Cebu, 16:40 in Kraków, 16:40 in Tromsø (as in the UI example).
    private func entry(_ fixtureName: String, _ name: String, premium: Bool = true) throws -> WidgetEntryModel {
        let file = try fixture(fixtureName)
        return WidgetTimeline.entry(place: place(file, name), file: file,
                                    at: file.generatedAt.addingTimeInterval(40 * 60), premium: premium)
    }

    private func home<V: View>(_ model: WidgetEntryModel, _ view: V) -> some View {
        ZStack {
            WidgetSkyBackground(model: model, shape: .wide, home: nil)
            view
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(Color(white: 0.93))
    }

    private func lock<V: View>(_ view: V, circle: Bool) -> some View {
        ZStack {
            Color(white: 0.09)
            Group {
                if circle { Circle().fill(Color(white: 0.2)) } else { RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.2)) }
            }
            view
        }
        .foregroundStyle(.white)
    }

    func testSmall() throws {
        let model = try entry("cebu", "Mama")
        XCTAssertEqual(model.localTime, "23:40")
        assertSnapshot(home(model, SmallWidgetView(content: WidgetContent(model: model, unit: .celsius))),
                       size: Self.small, named: "widget-small-cebu")
    }

    func testMediumWithMoment() throws {
        let model = try entry("krakow", "Lena")
        XCTAssertEqual(model.frame?.moment?.key, "moment.first_snow.title")
        assertSnapshot(home(model, MediumWidgetView(content: WidgetContent(model: model, unit: .celsius))),
                       size: Self.medium, named: "widget-medium-krakow")
    }

    func testRectangular() throws {
        let model = try entry("cebu", "Mama")
        assertSnapshot(lock(RectangularWidgetView(content: WidgetContent(model: model, unit: .celsius)), circle: false),
                       size: Self.rectangular, named: "widget-rectangular-cebu")
    }

    func testCircular() throws {
        let model = try entry("tromso-polar-night", "Daan")
        assertSnapshot(lock(CircularWidgetView(content: WidgetContent(model: model, unit: .celsius)), circle: true),
                       size: Self.circular, named: "widget-circular-tromso")
    }

    func testLockScreenWithoutPremiumShowsALockAndWhereToUnlock() throws {
        let model = try entry("cebu", "Mama", premium: false)
        let content = WidgetContent(model: model, unit: .celsius)
        XCTAssertEqual(content.lockedText, "Unlock in A\u{00A0}Sky\u{00A0}Away")
        assertSnapshot(lock(RectangularWidgetView(content: content), circle: false),
                       size: Self.rectangular, named: "widget-rectangular-locked")
        assertSnapshot(lock(CircularWidgetView(content: content), circle: true),
                       size: Self.circular, named: "widget-circular-locked")
        // Home-screen families are not premium-gated.
        assertSnapshot(home(model, SmallWidgetView(content: WidgetContent(model: model, unit: .celsius))),
                       size: Self.small, named: "widget-small-cebu")
    }

    func testEmptyStateInvitesYouToAddSomeone() throws {
        let file = try fixture("cebu")
        let model = WidgetTimeline.entry(place: nil, file: nil, at: file.generatedAt.addingTimeInterval(40 * 60), premium: true)
        let content = WidgetContent(model: model, unit: .celsius)
        XCTAssertEqual(content.emptyText, "Add someone in A\u{00A0}Sky\u{00A0}Away")
        func empty<V: View>(_ view: V) -> some View {
            ZStack {
                WidgetSkyBackground(model: model, shape: .wide, home: place(file, "Mama").city)
                view
            }
        }
        assertSnapshot(empty(SmallWidgetView(content: content)), size: Self.small, named: "widget-small-empty")
        assertSnapshot(empty(MediumWidgetView(content: content)), size: Self.medium, named: "widget-medium-empty")
        assertSnapshot(lock(RectangularWidgetView(content: content), circle: false),
                       size: Self.rectangular, named: "widget-rectangular-empty")
        assertSnapshot(lock(CircularWidgetView(content: content), circle: true),
                       size: Self.circular, named: "widget-circular-empty")
    }

    func testFahrenheitAndAccessibilityLabel() throws {
        let model = try entry("cebu", "Mama")
        let content = WidgetContent(model: model, unit: .fahrenheit)
        let temp = try XCTUnwrap(model.frame?.tempC)
        XCTAssertEqual(content.temperature, TemperatureFormat.string(celsius: temp, unit: .fahrenheit))
        let summary = try XCTUnwrap(model.frame?.summaryKey)
        XCTAssertEqual(content.accessibilityLabel,
                       "Mama, Cebu City, 23:40, \(content.temperature!), \(L10n.string(summary))")
    }
}
