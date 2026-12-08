// T105 (REQ-SKY-005): the small and medium widgets in StandBy (iPhone on its side while charging) and in
// StandBy night mode. StandBy shows the widget large on black with the sky full-bleed (the container
// background is not removable); night mode renders it monochrome red (vibrant), which these snapshots
// emulate by mapping luminance to red, as the system does. Manual device check: docs/qa-checklist.md.
import SwiftUI
import XCTest
import MeanwhileKit

@MainActor
final class WidgetStandByTests: XCTestCase {
    /// StandBy shows a small widget at about twice its home-screen size; the layout is the same.
    static let small = CGSize(width: 170, height: 170)
    static let medium = CGSize(width: 364, height: 170)

    private func fixture(_ name: String) throws -> PlaceFile {
        try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/\(name).json"))
    }

    private func entry(_ fixtureName: String, _ name: String, after: TimeInterval = 40 * 60) throws -> WidgetEntryModel {
        let file = try fixture(fixtureName)
        let c = file.city
        let place = WidgetPlace(id: name, name: name, city: PlaceCity(id: c.id, name: c.name, admin1: c.admin1,
                                                                    country: c.country, lat: c.lat, lon: c.lon, tz: c.tz))
        return WidgetTimeline.entry(place: place, file: file, at: file.generatedAt.addingTimeInterval(after), premium: true)
    }

    /// StandBy: black surround, widget corners, sky full-bleed.
    private func standBy<V: View>(_ model: WidgetEntryModel, night: Bool, _ view: V) -> some View {
        ZStack {
            WidgetSkyBackground(model: model, shape: .wide, home: nil, style: night ? .night : .standard)
            view
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(4)
        .background(Color.black)
    }

    /// What the system does in night mode: luminance becomes red intensity.
    private func vibrantRed<V: View>(_ view: V) -> some View {
        view.grayscale(1).colorMultiply(Color(red: 1, green: 0.12, blue: 0.08))
    }

    func testStandBySmallAndMedium() throws {
        let cebu = try entry("cebu", "Mama")
        assertSnapshot(standBy(cebu, night: false, SmallWidgetView(content: WidgetContent(model: cebu, unit: .celsius))),
                       size: Self.small, named: "widget-standby-small-cebu")
        let krakow = try entry("krakow", "Lena")
        assertSnapshot(standBy(krakow, night: false, MediumWidgetView(content: WidgetContent(model: krakow, unit: .celsius))),
                       size: Self.medium, named: "widget-standby-medium-krakow")
    }

    func testStandByNightMode() throws {
        let cebu = try entry("cebu", "Mama")
        assertSnapshot(vibrantRed(standBy(cebu, night: true, SmallWidgetView(content: WidgetContent(model: cebu, unit: .celsius)))),
                       size: Self.small, named: "widget-standby-night-small-cebu")
        let krakow = try entry("krakow", "Lena")
        assertSnapshot(vibrantRed(standBy(krakow, night: true, MediumWidgetView(content: WidgetContent(model: krakow, unit: .celsius)))),
                       size: Self.medium, named: "widget-standby-night-medium-krakow")
    }

    /// NFR-005: in night mode the sky behind the white text stays dark enough for 4.5:1 at any hour,
    /// including a bright midday sky (relative luminance <= 0.183 against white).
    func testNightSkyKeepsTextContrast() throws {
        for fixture in ["cebu", "krakow", "tromso-polar-night"] {
            for hours in stride(from: 0.0, to: 24, by: 3) {
                let model = try entry(fixture, "X", after: hours * 3600)
                let image = try XCTUnwrap(SnapshotRenderer.image(
                    WidgetSkyBackground(model: model, shape: .wide, home: nil, style: .night), size: Self.medium))
                let p95 = try XCTUnwrap(luminancePercentile(image, 0.95))
                XCTAssertLessThanOrEqual(p95, 0.183, "\(fixture) +\(hours)h: sky too bright for white text in night mode")
            }
        }
    }

    func testStandardStyleIsUnchanged() throws {
        // The default style keeps the existing home-screen rendering (widget-small-cebu stays valid).
        let model = try entry("cebu", "Mama")
        let a = SnapshotRenderer.image(WidgetSkyBackground(model: model, shape: .wide, home: nil), size: Self.small)?.pngData()
        let b = SnapshotRenderer.image(WidgetSkyBackground(model: model, shape: .wide, home: nil, style: .standard),
                                       size: Self.small)?.pngData()
        XCTAssertEqual(a, b)
    }

    private func luminancePercentile(_ image: UIImage, _ p: Double) -> Double? {
        guard let (bytes, w, h) = image.rgbaBytes() else { return nil }
        func lin(_ v: UInt8) -> Double {
            let c = Double(v) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        var values: [Double] = []
        values.reserveCapacity(w * h / 4)
        for y in stride(from: 0, to: h, by: 2) {
            for x in stride(from: 0, to: w, by: 2) {
                let i = (y * w + x) * 4
                values.append(0.2126 * lin(bytes[i]) + 0.7152 * lin(bytes[i + 1]) + 0.0722 * lin(bytes[i + 2]))
            }
        }
        values.sort()
        return values[min(values.count - 1, Int(Double(values.count) * p))]
    }
}
