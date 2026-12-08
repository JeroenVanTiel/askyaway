import XCTest
import SwiftUI
@testable import Meanwhile
import MeanwhileKit

/// NFR-005 and NFR-007 layout checks as snapshots: Dynamic Type at accessibility XXXL (about 200%)
/// keeps time and temperature whole (the panel grows instead), and right-to-left layout mirrors the
/// chrome while time axes stay left to right. Every panel has a spoken label.
final class AccessibilityLayoutTests: XCTestCase {
    /// accessibility3 is iOS "Accessibility XXXL" body size (about 200% of the default).
    static let xxxl = DynamicTypeSize.accessibility3

    @MainActor
    func testPanelsGrowAtAccessibilityXXXLInsteadOfTruncating() throws {
        let model = try SkyPanelTests.model(SkyPanelTests.places[1])
        let width: CGFloat = 390
        func height(_ size: DynamicTypeSize) -> CGFloat {
            let host = UIHostingController(rootView: SkyPanel(model: model, animated: false)
                .padding(.horizontal, Theme.gutter)
                .environment(\.dynamicTypeSize, size))
            return host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
        }
        XCTAssertGreaterThan(height(Self.xxxl), height(.large) + 40, "text below the sky grows with Dynamic Type")
        for p in [SkyPanelTests.places[1], SkyPanelTests.places[3]] {
            assertSnapshot(SkyPanelTests.panel(try SkyPanelTests.model(p)), size: CGSize(width: 390, height: 560),
                           named: "panel_xxxl_\(p.fixture)", dynamicType: Self.xxxl)
        }
    }

    @MainActor
    func testTheirDayAtAccessibilityXXXL() throws {
        let view = TheirDayContent(day: try TheirDayTests.model(), animated: false)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.background)
        assertSnapshot(view, size: CGSize(width: 390, height: 2000), named: "theirday_xxxl", dynamicType: Self.xxxl)
    }

    @MainActor
    func testRightToLeftLayout() throws {
        assertSnapshot(SkyPanelTests.panel(try SkyPanelTests.model(SkyPanelTests.places[1])), size: CGSize(width: 390, height: 300),
                       named: "panel_rtl", layoutDirection: .rightToLeft)
        let view = TheirDayContent(day: try TheirDayTests.model(), animated: false)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.background)
        assertSnapshot(view, size: CGSize(width: 390, height: 1100), named: "theirday_rtl", layoutDirection: .rightToLeft)
    }

    func testEveryFixturePanelHasASpokenLabel() throws {
        for p in SkyPanelTests.places {
            let m = try SkyPanelTests.model(p)
            let parts = m.accessibilityLabel.components(separatedBy: ", ")
            XCTAssertEqual(parts.count, 5, m.accessibilityLabel)
            XCTAssertEqual(parts[0], p.name)
            XCTAssertEqual(parts[1], p.city.name)
            XCTAssertEqual(parts[2], m.time)
            XCTAssertTrue(parts[3].contains("degree"), parts[3])
            XCTAssertEqual(parts[4], m.summary)
        }
    }
}
