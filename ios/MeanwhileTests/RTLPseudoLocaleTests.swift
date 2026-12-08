// T110 (REQ-LOC-001): right-to-left snapshots for ar of the main screen and Their day with
// pseudo-localised strings (PseudoLocale), until reviewed translations exist. The widgets are in
// MeanwhileWidgetTests/WidgetRTLTests.swift.
import XCTest
import SwiftUI
@testable import Meanwhile
import MeanwhileKit

@MainActor
final class RTLPseudoLocaleTests: XCTestCase {
    private let ar = Locale(identifier: "ar")

    override func setUp() {
        L10n.pseudo = PseudoLocale.arabic
    }

    override func tearDown() {
        L10n.pseudo = nil
    }

    func testPseudoStringsAreArabicScriptAndKeepPlaceholders() {
        let text = L10n.string("onb.preview_caption", ["city": "Cebu City"])
        XCTAssertTrue(text.contains("Cebu City"), text)
        let rest = text.replacingOccurrences(of: "Cebu City", with: "")
        XCTAssertNil(rest.rangeOfCharacter(from: .init(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")), rest)
        XCTAssertEqual(L10n.string("does.not.exist"), "does.not.exist", "unknown keys are not pseudo-localised")
    }

    func testMainScreenRightToLeft() throws {
        let now = try SkyPanelTests.fixtureTime(SkyPanelTests.places[1].fixture)
        let first = try SkyPanelTests.model(SkyPanelTests.places[1])
        let second = try SkyPanelTests.model(SkyPanelTests.places[3])
        let view = VStack(alignment: .leading, spacing: 28) {
            MainHeader(now: now, homeTimeZone: SkyPanelTests.amsterdam) {}
            SkyPanel(model: first, animated: false)
            SkyPanel(model: second, animated: false)
            AddSomeoneButton {}
        }
        .padding(.horizontal, Theme.gutter)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        assertSnapshot(view, size: CGSize(width: 390, height: 1000), named: "ar_main_rtl", layoutDirection: .rightToLeft, locale: ar)
    }

    func testTheirDayRightToLeft() throws {
        let view = TheirDayContent(day: try TheirDayTests.model(), animated: false)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.background)
        assertSnapshot(view, size: CGSize(width: 390, height: 1100), named: "ar_theirday_rtl", layoutDirection: .rightToLeft, locale: ar)
    }
}
