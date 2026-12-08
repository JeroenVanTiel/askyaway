// T110 (REQ-LOC-001): right-to-left snapshots for ar of the widget families with pseudo-localised
// strings (TestSupport/PseudoLocale.swift) until reviewed translations exist.
import SwiftUI
import XCTest
import MeanwhileKit

@MainActor
final class WidgetRTLTests: XCTestCase {
    private let ar = Locale(identifier: "ar")

    override func setUp() {
        L10n.pseudo = PseudoLocale.arabic
    }

    override func tearDown() {
        L10n.pseudo = nil
    }

    private func entry(_ fixture: String, _ name: String) throws -> WidgetEntryModel {
        let file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/\(fixture).json"))
        let c = file.city
        let place = WidgetPlace(id: name, name: name, city: PlaceCity(id: c.id, name: c.name, admin1: c.admin1,
                                                                    country: c.country, lat: c.lat, lon: c.lon, tz: c.tz))
        return WidgetTimeline.entry(place: place, file: file, at: file.generatedAt.addingTimeInterval(40 * 60), premium: true)
    }

    private func home<V: View>(_ model: WidgetEntryModel, _ view: V) -> some View {
        ZStack {
            WidgetSkyBackground(model: model, shape: .wide, home: nil)
            view
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(Color(white: 0.93))
    }

    func testHomeScreenWidgetsRightToLeft() throws {
        let cebu = try entry("cebu", "Mama")
        assertSnapshot(home(cebu, SmallWidgetView(content: WidgetContent(model: cebu, unit: .celsius))),
                       size: WidgetSnapshotTests.small, named: "ar_widget_small_rtl", layoutDirection: .rightToLeft, locale: ar)
        let krakow = try entry("krakow", "Lena")
        assertSnapshot(home(krakow, MediumWidgetView(content: WidgetContent(model: krakow, unit: .celsius))),
                       size: WidgetSnapshotTests.medium, named: "ar_widget_medium_rtl", layoutDirection: .rightToLeft, locale: ar)
    }

    func testLockScreenWidgetRightToLeft() throws {
        let cebu = try entry("cebu", "Mama")
        let view = ZStack {
            Color(white: 0.09)
            RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.2))
            RectangularWidgetView(content: WidgetContent(model: cebu, unit: .celsius))
        }
        .foregroundStyle(.white)
        assertSnapshot(view, size: WidgetSnapshotTests.rectangular, named: "ar_widget_rectangular_rtl",
                       layoutDirection: .rightToLeft, locale: ar)
    }
}
