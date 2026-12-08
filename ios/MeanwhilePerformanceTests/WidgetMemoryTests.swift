import SwiftUI
import XCTest
import MeanwhileKit

/// REQ-SKY-003 (T072) proxy: the widget extension must stay well inside its ~30 MB memory limit.
/// This measures the extra physical footprint of the extension's work (a full 24 h timeline plan
/// and one render of every family at @3x) inside this test process. It is a proxy: the real check
/// is the extension's footprint in Xcode's memory gauge or Instruments on an iPhone 12, and the
/// "reloads per 24 h" half of T072 still needs a device left on for a day.
@MainActor
final class WidgetMemoryTests: XCTestCase {
    static let budgetMB: Double = 30

    private func place(_ file: PlaceFile, _ name: String) -> WidgetPlace {
        let c = file.city
        return WidgetPlace(id: name, name: name, city: PlaceCity(id: c.id, name: c.name, admin1: c.admin1,
                                                                  country: c.country, lat: c.lat, lon: c.lon, tz: c.tz))
    }

    private func render<V: View>(_ view: V, _ size: CGSize) -> CGImage? {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 3
        return renderer.cgImage
    }

    func testTimelineAndRenderStayWithinBudget() throws {
        let before = PerfSupport.footprint()
        var peak = before
        var images: [CGImage] = []
        for (fixture, name) in [("cebu", "Mama"), ("krakow", "Lena"), ("tromso-polar-night", "Opa")] {
            let file = try PerfSupport.placeFile(fixture)
            let plan = WidgetTimeline.plan(place: place(file, name), file: file, now: file.generatedAt, premium: true)
            XCTAssertFalse(plan.entries.isEmpty)
            peak = max(peak, PerfSupport.footprint())
            let model = try XCTUnwrap(plan.entries.first)
            let content = WidgetContent(model: model, unit: .celsius)
            let views: [(AnyView, CGSize)] = [
                (AnyView(ZStack { WidgetSkyBackground(model: model); SmallWidgetView(content: content) }), CGSize(width: 170, height: 170)),
                (AnyView(ZStack { WidgetSkyBackground(model: model); MediumWidgetView(content: content) }), CGSize(width: 364, height: 170)),
                (AnyView(RectangularWidgetView(content: content)), CGSize(width: 172, height: 76)),
                (AnyView(CircularWidgetView(content: content)), CGSize(width: 76, height: 76)),
            ]
            for (view, size) in views {
                if let image = render(view, size) { images.append(image) }
                peak = max(peak, PerfSupport.footprint())
            }
        }
        XCTAssertEqual(images.count, 12)
        let deltaMB = Double(peak &- before) / 1_048_576
        let report = PerfReport(name: "T072 widget work footprint delta", unit: "MB", samples: [deltaMB])
        report.attach(to: self)
        XCTAssertLessThan(deltaMB, Self.budgetMB, report.summary)
    }

    /// Xcode's memory metric for one timeline build, for the xcresult report on device clouds.
    func testTimelineMemoryMetric() throws {
        let file = try PerfSupport.placeFile("cebu")
        let widgetPlace = place(file, "Mama")
        measure(metrics: [XCTMemoryMetric(), XCTClockMetric()]) {
            _ = WidgetTimeline.plan(place: widgetPlace, file: file, now: file.generatedAt, premium: true)
        }
    }
}
