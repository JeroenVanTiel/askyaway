// T113 (REQ-PLC-006): snapshots with a place photo. The window sits on the hill in the bottom
// trailing corner of the sky; time, temperature and status stay legible, also at accessibility XXXL
// and right to left. The no-photo snapshots elsewhere are unchanged.
import XCTest
import SwiftUI
@testable import Meanwhile
import MeanwhileKit

@MainActor
final class PhotoSnapshotTests: XCTestCase {
    static let photo = PlacePhoto.downscaled(TestPhoto.jpeg())!

    private func panel(_ index: Int) throws -> some View {
        var model = try SkyPanelTests.model(SkyPanelTests.places[index])
        model.photo = Self.photo
        return SkyPanelTests.panel(model)
    }

    private func theirDay() throws -> some View {
        TheirDayContent(day: try TheirDayTests.model().with(photo: Self.photo), animated: false)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.background)
    }

    func testPanelWithAPhoto() throws {
        assertSnapshot(try panel(1), size: CGSize(width: 390, height: 300), named: "photo_panel_cebu_night_rain")
        assertSnapshot(try panel(2), size: CGSize(width: 390, height: 300), named: "photo_panel_dubai_golden_hour")
    }

    func testTheirDayWithAPhoto() throws {
        assertSnapshot(try theirDay(), size: CGSize(width: 390, height: 1100), named: "photo_theirday_cebu")
    }

    func testPhotoRightToLeft() throws {
        assertSnapshot(try panel(1), size: CGSize(width: 390, height: 300), named: "photo_panel_rtl",
                       layoutDirection: .rightToLeft)
        assertSnapshot(try theirDay(), size: CGSize(width: 390, height: 1100), named: "photo_theirday_rtl",
                       layoutDirection: .rightToLeft)
    }

    func testPhotoAtAccessibilityXXXL() throws {
        assertSnapshot(try panel(1), size: CGSize(width: 390, height: 560), named: "photo_panel_xxxl",
                       dynamicType: AccessibilityLayoutTests.xxxl)
        assertSnapshot(try theirDay(), size: CGSize(width: 390, height: 2000), named: "photo_theirday_xxxl",
                       dynamicType: AccessibilityLayoutTests.xxxl)
    }

    func testWithoutAPhotoThePanelMatchesTheExistingSnapshot() throws {
        var model = try SkyPanelTests.model(SkyPanelTests.places[1])
        model.photo = nil
        // Same __Snapshots__ folder as SkyPanelTests: compares with its committed reference.
        assertSnapshot(SkyPanelTests.panel(model), size: CGSize(width: 390, height: 300), named: "panel_cebu_night_rain")
    }
}
